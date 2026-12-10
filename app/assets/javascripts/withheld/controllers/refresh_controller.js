import { Controller } from "@hotwired/stimulus"
import { visit } from "@hotwired/turbo"

export default class extends Controller {
  connect() {
    this.timer = setInterval(() => visit(window.location.href, { action: "replace", shouldCacheSnapshot: false }), 3000)
  }

  disconnect() {
    clearInterval(this.timer)
  }
}
