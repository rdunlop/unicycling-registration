import { Controller } from "@hotwired/stimulus"

// Shows, on /styles, which versions of the shared libraries the browser is running
export default class extends Controller {
  static targets = ["jquery", "foundation", "sortable"]

  connect() {
    this.jqueryTarget.textContent = window.jQuery.fn.jquery
    this.foundationTarget.textContent = window.Foundation.version
    this.sortableTarget.textContent = window.Sortable.version
  }
}
