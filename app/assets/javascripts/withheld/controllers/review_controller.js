import { Controller } from "@hotwired/stimulus"
import { visit } from "@hotwired/turbo"

const MIN_SIZE = 0.004
const NUDGE = 0.0025
const DRAG_THRESHOLD = 4
const TOUCH_REACH = 14
const NEW_BOX = { x: 0.4, y: 0.485, width: 0.2, height: 0.03 }
const APPLE = /Mac|iPhone|iPad|iPod|Vision/.test(navigator.userAgentData?.platform || navigator.platform || "")

const clamp = (value, min, max) => Math.min(Math.max(value, min), max)
const round = (value) => Math.round(value * 100000) / 100000
const requestOf = (form) => form.action + new URLSearchParams([ ...new FormData(form) ].filter(([ name ]) => name !== "authenticity_token"))
let notices = 0

export default class extends Controller {
  static targets = ["mark", "entry", "draft", "noticeTemplate", "drawButton", "previewButton", "key"]
  static values = { redactionsUrl: String, status: String }

  connect() {
    this.selectedId = null
    this.drawing = false
    this.previewing = false
    this.gesture = null
    this.nudged = null
    this.advance = null
    this.focusSelection = false
    this.saving = null
    this.afterSave = null
    this.sync()
  }

  disconnect() {
    this.flushNudge()
  }

  statusValueChanged(status, previous) {
    if (previous === "redacted" && status === "ready") {
      this.notify("The redacted PDF was discarded because a box changed. Apply again when you have finished.", "notice")
    }
  }

  rendered() {
    this.saving = null
    if (this.advance) {
      this.selectedId = this.nextAfterDecision(this.advance)
      this.advance = null
      this.focusSelection = true
    }
    this.sync()
    if (this.focusSelection) {
      this.focusSelection = false
      const mark = this.selectedMark
      if (mark) {
        mark.querySelector(".wh-box").focus({ preventScroll: true })
        this.revealMark(mark)
        this.revealEntry(mark.dataset.id)
      }
    }

    const held = this.afterSave
    this.afterSave = null
    if (held?.button.isConnected && requestOf(held.button.form) === held.request) held.button.click()
  }

  sync() {
    this.markTargets.forEach((mark) => this.place(mark))
    if (this.nudged) this.place(this.nudged.mark, this.nudged.rect)
    if (this.saving?.mark) this.place(this.saving.mark, this.saving.rect)
    this.element.classList.toggle("wh-saving", Boolean(this.saving))
    this.draftTargets.forEach((draft) => { draft.hidden = true })
    this.element.classList.toggle("wh-dragging", Boolean(this.gesture?.active))
    if (this.gesture?.active) this.renderGesture()
    if (APPLE) this.keyTargets.forEach((key) => { key.textContent = key.dataset.apple })
    if (this.selectedId && !this.selectedMark) this.selectedId = null

    this.element.classList.toggle("wh-drawing", this.drawing)
    this.element.classList.toggle("wh-previewing", this.previewing)
    this.drawButtonTarget.setAttribute("aria-pressed", this.drawing)
    this.previewButtonTarget.setAttribute("aria-pressed", this.previewing)

    this.markTargets.forEach((mark) => {
      const selected = mark.dataset.id === this.selectedId
      mark.classList.toggle("wh-selected", selected)
      mark.querySelector(".wh-box").setAttribute("aria-pressed", selected)
      mark.querySelector(".wh-popover").hidden = !selected
    })
    this.entryTargets.forEach((entry) => {
      const selected = entry.dataset.id === this.selectedId
      entry.classList.toggle("wh-selected", selected)
      entry.querySelector(".wh-entry-select").setAttribute("aria-current", selected)
    })
    this.reposition()
  }

  reposition() {
    const mark = this.selectedMark
    if (!mark) return

    const popover = mark.querySelector(".wh-popover")
    const sheet = mark.closest(".wh-sheet")
    const gap = mark.querySelector(".wh-handle").offsetHeight + 10
    const left = clamp(mark.offsetLeft, 0, Math.max(sheet.clientWidth - popover.offsetWidth, 0))
    const below = mark.offsetTop + mark.offsetHeight + gap + popover.offsetHeight <= sheet.clientHeight
    const fitsAbove = mark.offsetTop - gap - popover.offsetHeight >= 0

    popover.style.left = `${left - mark.offsetLeft}px`
    popover.style.top = below || !fitsAbove ? `${mark.offsetHeight + gap}px` : `${-gap - popover.offsetHeight}px`
  }

  selectFromPage(event) {
    if (this.dragged) return
    this.select(event.currentTarget.closest(".wh-mark").dataset.id)
    this.revealEntry(this.selectedId)
  }

  selectFromList(event) {
    this.select(event.currentTarget.closest(".wh-entry").dataset.id)
    this.revealMark(this.selectedMark)
  }

  sheetClick(event) {
    if (this.dragged || event.target.closest(".wh-mark")) return

    const near = this.touching && !this.previewing ? this.markNear(event) : null
    this.select(near?.dataset.id)
    if (near) this.revealEntry(this.selectedId)
  }

  markNear(event) {
    let nearest = null
    let reach = TOUCH_REACH
    event.currentTarget.querySelectorAll(".wh-mark").forEach((mark) => {
      const bounds = mark.getBoundingClientRect()
      const distance = Math.hypot(
        Math.max(bounds.left - event.clientX, 0, event.clientX - bounds.right),
        Math.max(bounds.top - event.clientY, 0, event.clientY - bounds.bottom)
      )
      if (distance < reach) {
        nearest = mark
        reach = distance
      }
    })
    return nearest
  }

  next() {
    this.step(1)
  }

  previous() {
    this.step(-1)
  }

  step(direction) {
    const marks = this.markTargets
    const count = marks.length
    let index = marks.findIndex((mark) => mark.dataset.id === this.selectedId)
    if (index < 0 && direction < 0) index = 0

    for (let offset = 1; offset <= count; offset++) {
      const mark = marks[(((index + offset * direction) % count) + count) % count]
      if (mark.dataset.status === "suggested") {
        this.select(mark.dataset.id)
        mark.querySelector(".wh-box").focus({ preventScroll: true })
        this.revealMark(mark)
        this.revealEntry(mark.dataset.id)
        return
      }
    }
  }

  select(id) {
    this.flushNudge()
    this.selectedId = id ? String(id) : null
    if (id) this.previewing = false
    this.sync()
  }

  toggleDraw() {
    this.drawing = !this.drawing
    if (this.drawing) this.previewing = false
    this.sync()
  }

  togglePreview() {
    this.flushNudge()
    this.previewing = !this.previewing
    if (this.previewing) {
      this.drawing = false
      this.selectedId = null
    }
    this.sync()
  }

  addBox(event) {
    this.flushNudge()
    if (this.saving) return

    this.create(event.currentTarget.dataset.page, NEW_BOX)
  }

  shortcut(event) {
    if (event.defaultPrevented || event.altKey || event.ctrlKey || event.metaKey) return
    if (event.target.closest("input, textarea, select, dialog")) return

    switch (event.key.toLowerCase()) {
      case "j": this.next(); break
      case "k": this.previous(); break
      case "a": this.act("accept"); break
      case "r": this.act("reject"); break
      case "delete":
      case "backspace": this.act("remove"); break
      case "d": this.toggleDraw(); break
      case "p": this.togglePreview(); break
      case "escape":
        this.cancelGesture()
        this.drawing = false
        this.previewing = false
        this.select(null)
        break
      default: return
    }
    event.preventDefault()
  }

  act(name) {
    this.selectedMark?.querySelector(`[data-shortcut="${name}"]`)?.click()
  }

  submitted(event) {
    const id = event.target.dataset.decision
    if (!id) return

    this.advance = {
      id,
      order: this.markTargets.map((mark) => mark.dataset.id),
      undecided: this.markFor(id)?.dataset.status === "suggested"
    }
  }

  nextAfterDecision({ id, order, undecided }) {
    const start = order.indexOf(id)
    const others = order.slice(start + 1).concat(order.slice(0, start))
    const suggestion = undecided && others.find((candidate) => this.markFor(candidate)?.dataset.status === "suggested")
    if (suggestion) return suggestion
    if (this.markFor(id)) return id
    return others.find((candidate) => this.markFor(candidate)) || null
  }

  holdWhileSaving(event) {
    this.flushNudge()
    if (!this.saving) return

    event.preventDefault()
    this.afterSave = event.submitter && { button: event.submitter, request: requestOf(event.target) }
  }

  requestFailed() {
    this.advance = null
    this.afterSave = null
    this.saving = null
    this.notify("The server could not be reached, so the change may not have been saved. Reload the page to see what was saved before you apply.")
    this.sync()
  }

  nudge(event) {
    const step = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[event.key]
    if (!step || event.altKey || event.ctrlKey || event.metaKey || this.previewing) return
    event.preventDefault()
    if (this.saving) return

    const mark = event.currentTarget.closest(".wh-mark")
    if (mark.dataset.id !== this.selectedId) this.select(mark.dataset.id)

    const rect = this.nudged?.mark === mark ? this.nudged.rect : this.rectOf(mark)
    const [dx, dy] = step.map((direction) => direction * NUDGE)
    if (event.shiftKey) {
      rect.width = clamp(rect.width + dx, MIN_SIZE, 1 - rect.x)
      rect.height = clamp(rect.height + dy, MIN_SIZE, 1 - rect.y)
    } else {
      rect.x = clamp(rect.x + dx, 0, 1 - rect.width)
      rect.y = clamp(rect.y + dy, 0, 1 - rect.height)
    }

    this.nudged = { mark, rect }
    this.place(mark, rect)
    this.reposition()
    clearTimeout(this.nudgeTimer)
    this.nudgeTimer = setTimeout(() => this.flushNudge(), 500)
  }

  flushNudge() {
    clearTimeout(this.nudgeTimer)
    if (!this.nudged) return

    const { mark, rect } = this.nudged
    this.nudged = null
    this.update(mark, rect)
  }

  preventDrag(event) {
    event.preventDefault()
  }

  pointerDown(event) {
    if (event.button !== 0 || event.target.closest(".wh-popover")) return

    this.flushNudge()
    if (this.saving) return

    const touch = event.pointerType === "touch"
    this.touching = touch
    if (this.previewing) return

    const sheet = event.currentTarget
    const mark = event.target.closest(".wh-mark")
    const handle = event.target.closest(".wh-handle")
    let gesture

    if (this.drawing || !mark) {
      if (!this.drawing && touch) return
      gesture = { type: "draw", origin: this.pointOn(sheet, event) }
    } else if (handle) {
      gesture = { type: "resize", mark, corner: handle.dataset.corner, start: this.rectOf(mark) }
    } else if (!touch || mark.dataset.id === this.selectedId) {
      gesture = { type: "move", mark, origin: this.pointOn(sheet, event), start: this.rectOf(mark) }
    } else {
      return
    }

    this.gesture = { ...gesture, sheet, pointerId: event.pointerId, clientX: event.clientX, clientY: event.clientY, active: false }
  }

  pointerMove(event) {
    const gesture = this.gesture
    if (!gesture || gesture.pointerId !== event.pointerId) return

    if (!gesture.active) {
      if (event.buttons === 0) {
        this.gesture = null
        return
      }
      if (Math.hypot(event.clientX - gesture.clientX, event.clientY - gesture.clientY) < DRAG_THRESHOLD) return

      gesture.active = true
      gesture.sheet.setPointerCapture(event.pointerId)
      this.element.classList.add("wh-dragging")
      if (gesture.mark && gesture.mark.dataset.id !== this.selectedId) this.select(gesture.mark.dataset.id)
    }

    const point = this.pointOn(gesture.sheet, event)
    if (gesture.type === "draw") {
      gesture.rect = this.rectBetween(gesture.origin, point)
    } else if (gesture.type === "move") {
      const { start, origin } = gesture
      gesture.rect = {
        ...start,
        x: clamp(start.x + point.x - origin.x, 0, 1 - start.width),
        y: clamp(start.y + point.y - origin.y, 0, 1 - start.height)
      }
    } else {
      gesture.rect = this.resized(gesture.start, gesture.corner, point)
    }
    this.renderGesture()
  }

  pointerUp(event) {
    const gesture = this.gesture
    if (!gesture || gesture.pointerId !== event.pointerId) return

    this.gesture = null
    if (!gesture.active) return

    this.dragged = true
    setTimeout(() => { this.dragged = false })
    this.drawing = false
    this.sync()
    const rect = gesture.rect
    if (gesture.type === "draw") {
      if (rect.width >= MIN_SIZE && rect.height >= MIN_SIZE) this.create(gesture.sheet.dataset.page, rect)
    } else {
      this.update(gesture.mark, rect)
    }
  }

  pointerCancel(event) {
    if (this.gesture?.pointerId === event.pointerId) this.cancelGesture()
  }

  cancelGesture() {
    if (!this.gesture) return

    this.gesture = null
    this.sync()
  }

  renderGesture() {
    const { type, mark, sheet, rect } = this.gesture
    if (type === "draw") {
      const draft = this.draftTargets.find((candidate) => sheet.contains(candidate))
      draft.hidden = false
      this.place(draft, rect)
    } else {
      this.place(mark, rect)
    }
  }

  create(pageNumber, rect) {
    this.save("POST", this.redactionsUrlValue, { redaction: { page_number: pageNumber, ...this.rounded(rect) } }, {
      saved: (redaction) => {
        this.selectedId = String(redaction.id)
        this.previewing = false
        this.focusSelection = true
      }
    })
  }

  update(mark, rect) {
    const saved = this.rectOf(mark)
    const next = this.rounded(rect)
    if (Object.keys(next).every((key) => next[key] === round(saved[key]))) {
      this.place(mark)
      return
    }
    this.save("PATCH", mark.dataset.url, { redaction: next }, { mark, rect: next })
  }

  async save(method, url, body, { mark, rect, saved } = {}) {
    if (this.saving) {
      this.sync()
      return
    }
    this.saving = { mark, rect }
    this.sync()

    try {
      const response = await fetch(url, {
        method,
        credentials: "same-origin",
        headers: {
          "Accept": "application/json",
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content || ""
        },
        body: JSON.stringify(body)
      })

      if (response.ok && !response.redirected) {
        saved?.(await response.json())
      } else {
        this.afterSave = null
        if (!response.redirected) this.notify(await this.errorMessage(response))
      }
      if (this.element.isConnected) visit(window.location.href, { action: "replace", shouldCacheSnapshot: false })
    } catch {
      this.requestFailed()
    }
  }

  async errorMessage(response) {
    let details = []
    try {
      const body = await response.json()
      details = body.errors || [body.error]
    } catch {
      details = []
    }
    details = details.filter(Boolean)
    return details.length ? `The change was not saved. ${details.join(". ")}.` : `The change was not saved. The server answered with an error (${response.status}).`
  }

  notify(message, kind = "alert") {
    const notice = this.noticeTemplateTarget.content.firstElementChild.cloneNode(true)
    notice.id = `wh-flash-client-${++notices}`
    notice.classList.replace("wh-flash-alert", `wh-flash-${kind}`)
    notice.querySelector(".wh-flash-message").textContent = message
    document.getElementById("wh-review-notices").append(notice)
  }

  revealMark(mark) {
    if (!mark) return

    const rect = mark.getBoundingClientRect()
    const dock = this.element.querySelector(".wh-dock")?.offsetHeight || 0
    const room = 110
    if (rect.top < 12 || rect.bottom + room > window.innerHeight - dock) {
      mark.scrollIntoView({ block: "center", behavior: this.scrollBehavior })
    }
  }

  revealEntry(id) {
    const entry = this.entryTargets.find((candidate) => candidate.dataset.id === id)
    const list = entry?.closest(".wh-entries")
    if (!list || list.scrollHeight <= list.clientHeight) return

    const top = entry.getBoundingClientRect().top - list.getBoundingClientRect().top + list.scrollTop
    if (top < list.scrollTop) {
      list.scrollTo({ top: top - 8, behavior: this.scrollBehavior })
    } else if (top + entry.offsetHeight > list.scrollTop + list.clientHeight) {
      list.scrollTo({ top: top + entry.offsetHeight - list.clientHeight + 8, behavior: this.scrollBehavior })
    }
  }

  place(element, rect = this.rectOf(element)) {
    element.style.left = `${rect.x * 100}%`
    element.style.top = `${rect.y * 100}%`
    element.style.width = `${rect.width * 100}%`
    element.style.height = `${rect.height * 100}%`
  }

  rectOf(mark) {
    const { x, y, width, height } = mark.dataset
    return { x: Number(x), y: Number(y), width: Number(width), height: Number(height) }
  }

  rounded({ x, y, width, height }) {
    return { x: round(x), y: round(y), width: round(width), height: round(height) }
  }

  pointOn(sheet, event) {
    const bounds = sheet.getBoundingClientRect()
    return {
      x: clamp((event.clientX - bounds.left) / bounds.width, 0, 1),
      y: clamp((event.clientY - bounds.top) / bounds.height, 0, 1)
    }
  }

  rectBetween(first, second) {
    return {
      x: Math.min(first.x, second.x),
      y: Math.min(first.y, second.y),
      width: Math.abs(first.x - second.x),
      height: Math.abs(first.y - second.y)
    }
  }

  resized(start, corner, point) {
    let left = start.x
    let top = start.y
    let right = start.x + start.width
    let bottom = start.y + start.height

    if (corner.includes("w")) left = Math.max(Math.min(point.x, right - MIN_SIZE), 0)
    if (corner.includes("e")) right = Math.min(Math.max(point.x, left + MIN_SIZE), 1)
    if (corner.includes("n")) top = Math.max(Math.min(point.y, bottom - MIN_SIZE), 0)
    if (corner.includes("s")) bottom = Math.min(Math.max(point.y, top + MIN_SIZE), 1)

    return { x: left, y: top, width: right - left, height: bottom - top }
  }

  markFor(id) {
    return this.markTargets.find((mark) => mark.dataset.id === id)
  }

  get selectedMark() {
    return this.selectedId ? this.markFor(this.selectedId) : null
  }

  get scrollBehavior() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth"
  }
}
