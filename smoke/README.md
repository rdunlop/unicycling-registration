# Staging smoke test

A browser test that checks that a deployed convention works: signing in, registering, admin
pages, file uploads, PDFs and spreadsheets. It uses two accounts: a normal user and a `super_admin`.

It creates records named `SMOKE-<run id>` and deletes them again. Deleting a registrant only hides
it, so each run leaves one hidden registrant. It never makes payments, sends bulk email, changes
other users, or changes records that it did not create.

## Run it locally

    smoke/run-local                 # starts the app with its own empty database, then runs the test
    SMOKE_DEBUG=1 smoke/run-local   # also prints full errors
    smoke/run-local down            # removes the containers and their database

Port 3000 must be free.

## In CI

`.github/workflows/staging-smoke.yml` runs after each merge to main. It waits for CircleCI's
`deploy_staging` job, then tests https://regtest.unicycling-software.com. You can also start it by
hand from the Actions tab, on the main branch.

It does not block the production approval in CircleCI, so check the result before you approve.
It tests whatever is on staging at that moment: if two merges overlap, that may be the other one.

The secrets are in the `staging-smoke` GitHub environment, which must allow only the `main` branch.
When you update Playwright, change the version in `package.json`, `package-lock.json`,
`docker-compose.local.yml` and the workflow together.

## Logging rules

The CI logs of this repo are public. `smoke.js` prints only step names, fixed messages and HTTP
statuses. Do not print page content, form values or raw Playwright errors, and do not save
screenshots or traces: they can contain passwords and session cookies. `SMOKE_DEBUG` is ignored
unless the host ends in `.localhost`.

## Settings

`SMOKE_BASE_URL`, `SMOKE_BASIC_USERNAME`, `SMOKE_BASIC_PASSWORD`, `SMOKE_USER_EMAIL`,
`SMOKE_USER_PASSWORD`, `SMOKE_ADMIN_EMAIL`, `SMOKE_ADMIN_PASSWORD`. In CI, all except the base URL
are secrets.

The convention must have registration open and test mode off.
