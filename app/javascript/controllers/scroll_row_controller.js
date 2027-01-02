import { Controller } from "@hotwired/stimulus"

// A row of links that scrolls sideways where it is wider than the screen (the
// Bezirk's pages on a phone). Starts at the current link, and marks the sides
// with more to scroll to, which the stylesheet fades out.
export default class extends Controller {
  connect() {
    this.showCurrent()
    this.mark()
    this.resizeObserver = new ResizeObserver(() => this.mark())
    this.resizeObserver.observe(this.element)
  }

  disconnect() {
    this.resizeObserver.disconnect()
  }

  showCurrent() {
    const link = this.element.querySelector("[aria-current]")
    if (!link) return

    const row = this.element
    const offset = link.getBoundingClientRect().left - row.getBoundingClientRect().left
    row.scrollLeft += offset - (row.clientWidth - link.offsetWidth) / 2
  }

  mark() {
    const { scrollLeft, scrollWidth, clientWidth } = this.element
    this.element.classList.toggle("more-before", scrollLeft > 1)
    this.element.classList.toggle("more-after", scrollLeft + clientWidth < scrollWidth - 1)
  }
}
