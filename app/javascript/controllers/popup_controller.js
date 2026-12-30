import { Controller } from "@hotwired/stimulus"

// Opens a link's page in a pop-up window, a <dialog> with the page in an iframe.
// Without JavaScript, the link opens the page as any link does.
//
// Example usage:
// <a href="/pages/info" data-controller="popup" data-action="popup#open">More info</a>
//
// To open the address which is typed in a text box, give the box's id:
// <a href="#" data-controller="popup" data-action="popup#open" data-popup-field-value="info_url">Test this URL</a>
export default class extends Controller {

  static values = { field: String }

  open(event) {
    // leave "open in a new tab" and the like to the browser
    if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return

    event.preventDefault()

    const address = this.address()
    if (address) this.show(address)
  }

  // The address to show, or null if there is none which may be shown.
  // Only web pages: a "javascript:" address in an iframe would run as this page.
  address() {
    const typed = this.hasFieldValue
    const text = (typed ? document.getElementById(this.fieldValue).value : this.element.getAttribute("href")) || ""
    if (text.trim() === "") return null

    let url
    try {
      url = new URL(text.trim(), document.baseURI)
    } catch {
      return null
    }

    return ["http:", "https:"].includes(url.protocol) ? url.href : null
  }

  show(address) {
    const name = this.element.textContent.trim()

    const dialog = document.createElement("dialog")
    dialog.className = "popup"
    dialog.setAttribute("aria-label", name)

    // first, so that it has the focus when the pop-up opens, and Escape works at once
    const button = document.createElement("button")
    button.type = "button"
    button.className = "popup__close"
    button.setAttribute("aria-label", "Close")
    button.textContent = "×"
    button.addEventListener("click", () => dialog.close())

    const frame = document.createElement("iframe")
    frame.className = "popup__frame"
    frame.title = name
    frame.addEventListener("load", () => this.closeOnEscape(dialog, frame))
    frame.src = address

    dialog.append(button, frame)
    this.closeOnClickOutside(dialog)
    dialog.addEventListener("close", () => dialog.remove())

    document.body.append(dialog)
    dialog.showModal()
  }

  // Keys pressed inside the iframe don't reach the dialog. This can only listen to
  // pages of this site: on another site's page, Escape does nothing.
  closeOnEscape(dialog, frame) {
    frame.contentDocument?.addEventListener("keydown", (event) => {
      // a select box, for one, uses Escape to close its own list
      if (event.key === "Escape" && !event.defaultPrevented) dialog.close()
    })
  }

  // A click on the backdrop has the dialog as its target. The press has to be out
  // there too, so that selecting text and letting go outside doesn't close it.
  closeOnClickOutside(dialog) {
    const outside = (event) => {
      if (event.target !== dialog) return false

      const box = dialog.getBoundingClientRect()
      return event.clientX < box.left || event.clientX > box.right ||
        event.clientY < box.top || event.clientY > box.bottom
    }
    let pressedOutside = false

    dialog.addEventListener("pointerdown", (event) => { pressedOutside = outside(event) })
    dialog.addEventListener("click", (event) => {
      if (pressedOutside && outside(event)) dialog.close()
    })
  }
}
