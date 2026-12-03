// Browser smoke test for a deployed convention. See README.md.
//
// The CI logs for this repo are public. Only print step names, fixed messages
// and HTTP statuses. Never print page content, URLs, form values or raw
// Playwright errors: those can contain passwords or staging data.
import { chromium } from "playwright";

const REQUIRED = [
  "SMOKE_BASE_URL", "SMOKE_BASIC_USERNAME", "SMOKE_BASIC_PASSWORD",
  "SMOKE_USER_EMAIL", "SMOKE_USER_PASSWORD", "SMOKE_ADMIN_EMAIL", "SMOKE_ADMIN_PASSWORD",
];
const missing = REQUIRED.filter((name) => !process.env[name]);
if (missing.length) {
  console.log(`Missing settings: ${missing.join(", ")}`);
  process.exit(2);
}

const env = process.env;
const base = new URL(env.SMOKE_BASE_URL);
const local = base.hostname.endsWith(".localhost");
if (base.protocol !== "https:" && !local) {
  console.log("SMOKE_BASE_URL must use https");
  process.exit(2);
}
// Raw errors are only ever shown for a local app.
const debug = local && env.SMOKE_DEBUG === "1";

const runId = `SMOKE-${Date.now().toString(36)}`;
const PNG = Buffer.from(
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==",
  "base64",
);

// An error whose message is a fixed string written here, so it is safe to print.
class SmokeError extends Error {}
const check = (condition, message) => {
  if (!condition) throw new SmokeError(message);
};

let failures = 0;
async function step(name, action) {
  try {
    await action();
    console.log(`PASS  ${name}`);
    return true;
  } catch (error) {
    failures += 1;
    const reason = error instanceof SmokeError ? error.message
      : error.name === "TimeoutError" ? "timed out waiting for the page"
      : "unexpected error";
    console.log(`FAIL  ${name}: ${reason}`);
    if (debug) console.log(error);
    return false;
  }
}

const url = (path) => new URL(path, base).href;
const pathOf = (page) => new URL(page.url()).pathname;

async function open(page, path) {
  const response = await page.goto(url(path));
  check(response.status() < 400, `HTTP ${response.status()}`);
}

// Opens a page and checks that we were not redirected away from it.
async function openAllowed(page, path) {
  await open(page, path);
  check(pathOf(page).startsWith(path), "redirected away from the page");
}

// Runs an action that loads a new page, and checks that nothing returned an error.
async function submit(page, action) {
  const [response] = await Promise.all([
    page.waitForResponse((r) => r.request().isNavigationRequest() && ![301, 302, 303].includes(r.status())),
    action(),
  ]);
  check(response.status() < 400, `HTTP ${response.status()}`);
  await page.waitForLoadState("load");
}

async function download(context, path, { pdf = false } = {}) {
  const response = await context.request.get(url(path));
  check(response.ok(), `HTTP ${response.status()}`);
  check(!new URL(response.url()).pathname.endsWith("/sign_in"), "redirected to sign in");
  const body = await response.body();
  check(body.length > 0, "the file is empty");
  check(!(response.headers()["content-type"] || "").includes("text/html"), "got a web page instead of a file");
  if (pdf) check(body.subarray(0, 5).toString() === "%PDF-", "the file is not a PDF");
}

async function signedIn(browser, email, password) {
  const context = await browser.newContext({
    httpCredentials: {
      username: env.SMOKE_BASIC_USERNAME, password: env.SMOKE_BASIC_PASSWORD, origin: base.origin,
    },
  });
  context.setDefaultTimeout(30_000);
  const page = await context.newPage();
  page.on("dialog", (dialog) => dialog.accept()); // "Are you sure?" on deletes
  await open(page, "/en/users/sign_in");
  await page.fill("#user_email", email);
  await page.fill("#user_password", password);
  await submit(page, () => page.click("#new_user [type=submit]"));
  await open(page, "/en/users/edit");
  check(pathOf(page) === "/en/users/edit", "sign-in was rejected");
  return { context, page };
}

async function accessChecks() {
  await step("Health check responds", async () => {
    const response = await fetch(url("/healthcheck"));
    check(response.status === 200, `HTTP ${response.status}`);
  });
  await step("Site refuses visitors without basic auth", async () => {
    const response = await fetch(url("/"), { redirect: "manual" });
    check(response.status === 401, `expected HTTP 401, got ${response.status}`);
  });
}

async function userChecks(browser) {
  let session;
  if (!await step("User: sign in", async () => {
    session = await signedIn(browser, env.SMOKE_USER_EMAIL, env.SMOKE_USER_PASSWORD);
  })) return;
  const { context, page } = session;

  if (await page.locator("a[href*='test_mode_role']").count()) {
    console.log("WARN  Test mode is on, so any signed-in user can give themselves admin roles");
  }

  for (const path of ["/en/convention_setup", "/en/permissions", "/admin"]) {
    await step(`User: is refused ${path}`, async () => {
      const response = await page.goto(url(path));
      check(response.status() < 500, `HTTP ${response.status()}`);
      check(response.status() >= 400 || !pathOf(page).startsWith(path), "the page was not refused");
    });
  }

  let registrant, userId;
  await step("User: create a registrant", async () => {
    const path = "/en/registrants/new";
    await open(page, `${path}?registrant_type=competitor&copy_from_previous=false`);
    check(pathOf(page) === path, "cannot register: is registration closed on this convention?");
    const form = page.locator("#tabs-new-registrant form");
    userId = new URL(await form.getAttribute("action"), base).searchParams.get("user_id");
    await form.locator("#registrant_first_name").fill("Smoke");
    await form.locator("#registrant_last_name").fill(runId);
    await form.locator("#registrant_birthday_1i").selectOption("1982");
    await form.locator("#registrant_birthday_2i").selectOption("5");
    await form.locator("#registrant_birthday_3i").selectOption("20");
    await form.locator("input[name='registrant[pronouns]']").nth(1).check();
    await form.locator("#registrant_gender_male").check();
    await submit(page, () => form.locator("[type=submit]").click());
    registrant = pathOf(page).match(/\/registrants\/([^/]+)\/build\//)?.[1];
    if (registrant === "building") registrant = undefined;
    check(registrant, "the registrant was not saved");
  });
  if (registrant) {
    const path = `/en/registrants/${registrant}`;
    await step("User: edit the registrant", async () => {
      await openAllowed(page, `${path}/build/add_name`);
      await page.fill("#registrant_first_name", "Edited");
      await submit(page, () => page.click("form:has(#registrant_first_name) [type=submit]"));
      await openAllowed(page, path);
      const text = await page.locator("#main").innerText();
      check(text.includes("Edited") && text.includes(runId), "the change was not saved");
      await openAllowed(page, `/en/users/${userId}/registrants`);
      check((await page.locator("#main").innerText()).includes(runId), "the registrant is not listed");
    });
    await step("User: registrant PDF (wkhtmltopdf)", () => download(context, `${path}.pdf`, { pdf: true }));
    await step("User: delete the registrant", async () => {
      await openAllowed(page, `${path}/build/add_name`);
      await submit(page, () => page.click(`a[data-method=delete][href$='/registrants/${registrant}']`));
      // Deleting hides the registrant, so check the user's list and not the record.
      await openAllowed(page, `/en/users/${userId}/registrants`);
      check(!(await page.locator("#main").innerText()).includes(runId), "the registrant is still listed");
    });
  }
  await context.close();
}

// Deletes the table row that contains this run's id.
async function deleteRow(page, path) {
  await openAllowed(page, path);
  const row = page.locator("tr", { hasText: runId });
  check(await row.count() === 1, "could not find the test record");
  await submit(page, () => row.locator("a[data-method=delete]").click());
  await openAllowed(page, path);
  check(await row.count() === 0, "the test record is still there");
}

async function adminChecks(browser) {
  let session;
  if (!await step("Admin: sign in", async () => {
    session = await signedIn(browser, env.SMOKE_ADMIN_EMAIL, env.SMOKE_ADMIN_PASSWORD);
  })) return;
  const { context, page } = session;

  for (const path of [
    "/en/convention_setup", "/en/convention_setup/costs", "/en/competition_setup", "/en/permissions",
    "/en/registrants/all", "/en/events/summary", "/en/payments/summary", "/en/export/index",
    "/en/event_configuration/cache", "/admin", "/sidekiq",
  ]) {
    await step(`Admin: open ${path}`, () => openAllowed(page, path));
  }
  await step("Admin: events spreadsheet", () => download(context, "/en/export/download_events"));
  await step("Admin: label ruler PDF (prawn)", () => download(context, "/en/label_test_prints/ruler", { pdf: true }));

  const categories = "/en/convention_setup/categories";
  if (await step("Admin: create a category", async () => {
    await openAllowed(page, categories);
    await page.fill("#category_name", runId);
    await submit(page, () => page.click("form:has(#category_name) [type=submit]"));
    await openAllowed(page, categories);
    check(await page.locator("tr", { hasText: runId }).count() === 1, "the category was not saved");
  })) {
    await step("Admin: delete the category", () => deleteRow(page, categories));
  }

  const pages = "/en/convention_setup/pages";
  if (await step("Admin: create a page (rich text editor)", async () => {
    await openAllowed(page, `${pages}/new`);
    await page.fill("#page_title", runId);
    await page.fill("#page_slug", runId.toLowerCase());
    await page.locator("trix-editor").click();
    await page.keyboard.type("Created by the smoke test");
    await submit(page, () => page.click("form:has(#page_title) [type=submit]"));
    await openAllowed(page, pages);
    check(await page.locator("tr", { hasText: runId }).count() === 1, "the page was not saved");
  })) {
    await step("Admin: upload, view and delete an image", async () => {
      const edit = await page.locator("tr", { hasText: runId }).locator("a[href$='/edit']").getAttribute("href");
      const images = new URL(edit, base).pathname.replace(/\/edit$/, "/images");
      await openAllowed(page, images);
      await page.fill("#page_image_name", runId);
      await page.setInputFiles("#page_image_file", { name: "smoke.png", mimeType: "image/png", buffer: PNG });
      await submit(page, () => page.click("form:has(#page_image_file) [type=submit]"));
      await openAllowed(page, images);
      const row = page.locator("tr", { hasText: runId });
      check(await row.count() === 1, "the image was not saved");
      const image = await context.request.get(new URL(await row.locator("a").first().getAttribute("href"), base).href);
      check(image.ok(), `the stored image returned HTTP ${image.status()}`);
      check((await image.body()).equals(PNG), "the stored image differs from the upload");
      await deleteRow(page, images);
    });
    await step("Admin: delete the page", () => deleteRow(page, pages));
  }
  await context.close();
}

console.log(`Run ${runId}`);
let browser;
try {
  await accessChecks();
  browser = await chromium.launch();
  await userChecks(browser);
  await adminChecks(browser);
} catch (error) {
  failures += 1;
  console.log("FAIL  The smoke test stopped early");
  if (debug) console.log(error);
} finally {
  await browser?.close();
}
console.log(failures ? `${failures} failed` : "All passed");
process.exitCode = failures ? 1 : 0;
