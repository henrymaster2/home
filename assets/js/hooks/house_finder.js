const HouseFinder = {
  mounted() {
    this.init()

    // HouseFinder is reused by several LiveViews. Only the public property
    // browser owns this navigation state and its corresponding server events.
    if (this.el.querySelector("#cinematic-scroll")) {
      const savedState = this.readBrowseState()
      const hadAppHistoryState = window.history.state?.homeFinder
      const shareParams = new URLSearchParams(window.location.search)
      const sharedPropertyId = Number.parseInt(shareParams.get("property_id"), 10)
      const sharedTab = shareParams.get("tab")
      const hasSharedProperty = Number.isInteger(sharedPropertyId) && sharedPropertyId > 0
      let initialState = hasSharedProperty
        ? {
            homeFinder: true,
            view: "house",
            house_id: sharedPropertyId,
            active_tab: ["airbnb", "rent", "buy"].includes(sharedTab) ? sharedTab : "rent",
            search_query: ""
          }
        : hadAppHistoryState
          ? window.history.state
          : savedState || { homeFinder: true, view: "feed", active_tab: "rent", search_query: "" }

      if (!hadAppHistoryState) {
        initialState = { ...initialState, rootBase: initialState.view === "feed" }
      }

      window.history.replaceState(initialState, "")
      if (!window.history.state?.rootGuard && initialState.rootBase) {
        window.history.pushState({ ...initialState, rootGuard: true }, "")
      }
      this.lastHistoryState = window.history.state
      this.saveBrowseState(initialState)

      // A LiveView socket starts with fresh assigns after a reload. Restore the
      // last browser view into those assigns once the hook reconnects.
      this.pushEvent("restore_ui_history", initialState)

      this.onHistoryPop = event => {
        const state = event.state?.homeFinder ? event.state : { homeFinder: true, view: "feed" }

        if (this.allowAppExit) {
          this.allowAppExit = false
          this.lastHistoryState = state
          return
        }

        if (
          this.lastHistoryState?.rootGuard &&
          state.homeFinder &&
          state.view === "feed"
        ) {
          const guardState = {
            ...state,
            active_tab: this.lastHistoryState.active_tab || state.active_tab,
            search_query: this.lastHistoryState.search_query ?? state.search_query ?? "",
            rootGuard: true
          }
          window.history.pushState(guardState, "")
          this.lastHistoryState = guardState
          this.saveBrowseState(guardState)
          this.pushEvent("confirm_app_exit", {})
          return
        }

        this.lastHistoryState = state
        this.saveBrowseState(state)
        this.pushEvent("restore_ui_history", state)
      }

      window.addEventListener("popstate", this.onHistoryPop)

      this.onOutsideSearchPointer = event => {
        const searchControl = this.el.querySelector("#search-control")
        const searchForm = this.el.querySelector("#property-search-form")

        if (searchForm && searchControl && !searchControl.contains(event.target)) {
          this.pushEvent("close_search", {})
        }
      }

      document.addEventListener("pointerdown", this.onOutsideSearchPointer)

      this.handleEvent("push_ui_history", state => {
        const current = window.history.state
        const { replace = false, ...viewState } = state
        const next = {
          homeFinder: true,
          active_tab: current?.active_tab || "rent",
          search_query: current?.search_query || "",
          ...viewState
        }
        const unchanged = current?.homeFinder && Object.entries(next).every(([key, value]) => current[key] === value)

        if (!unchanged) {
          if (replace) window.history.replaceState(next, "")
          else window.history.pushState(next, "")
          this.lastHistoryState = next
          this.saveBrowseState(next)
        }
      })

      this.handleEvent("persist_ui_context", context => {
        const next = { ...window.history.state, homeFinder: true, ...context }
        window.history.replaceState(next, "")
        this.lastHistoryState = next
        this.saveBrowseState(next)
      })

      this.handleEvent("close_unit_history", () => {
        if (window.history.state?.homeFinder && window.history.state.view === "unit") {
          window.history.back()
        }
      })

      this.handleEvent("leave_app_history", () => {
        const leaveByHistory = () => {
          this.allowAppExit = true
          window.history.go(-2)
        }

        const isInstalledApp =
          window.matchMedia("(display-mode: standalone)").matches || navigator.standalone === true

        if (isInstalledApp) {
          window.close()
          window.setTimeout(() => {
            if (!document.hidden) leaveByHistory()
          }, 150)
        } else {
          leaveByHistory()
        }
      })

      this.handleEvent("scroll_to_house", ({ id }) => {
        requestAnimationFrame(() => {
          const section = this.el.querySelector(`[data-house-id="${id}"]`)
          section?.scrollIntoView({ behavior: "smooth", block: "start" })
        })
      })
    }

    // -------------------------
    // Global theme
    // -------------------------
    const savedTheme = localStorage.getItem("theme")

    if (savedTheme === "dark" || savedTheme === "light") {
      this.applyTheme(savedTheme)
      this.pushEvent("restore_theme", { theme: savedTheme })
    }

    this.handleEvent("set_global_theme", ({ theme }) => {
      if (theme !== "dark" && theme !== "light") return

      localStorage.setItem("theme", theme)
      this.applyTheme(theme)
    })

    // -------------------------
    // Clipboard
    // -------------------------
    this.handleEvent("copy-to-clipboard", async ({ text }) => {
      try {
        // HTTPS / secure context
        if (navigator.clipboard && window.isSecureContext) {
          await navigator.clipboard.writeText(text)
          console.log("✅ Copied!")
          return
        }

        // HTTP / mobile fallback
        const textarea = document.createElement("textarea")

        textarea.value = text
        textarea.style.position = "fixed"
        textarea.style.left = "-9999px"
        textarea.style.top = "0"
        textarea.style.opacity = "0"

        document.body.appendChild(textarea)

        textarea.focus()
        textarea.select()
        textarea.setSelectionRange(0, textarea.value.length)

        const success = document.execCommand("copy")

        textarea.remove()

        if (success) {
          console.log("✅ Copied with fallback")
        } else {
          console.error("❌ Fallback copy failed")
        }
      } catch (err) {
        console.error("❌ Copy failed:", err)
      }
    })
  },

  updated() {
    this.cleanup()
    this.init()
  },

  destroyed() {
    this.cleanup()
    if (this.onHistoryPop) window.removeEventListener("popstate", this.onHistoryPop)
    if (this.onOutsideSearchPointer) {
      document.removeEventListener("pointerdown", this.onOutsideSearchPointer)
    }
  },

  applyTheme(theme) {
    document.documentElement.dataset.theme = theme
  },

  readBrowseState() {
    try {
      const saved = JSON.parse(sessionStorage.getItem("homeFinderBrowseState"))
      return saved?.homeFinder ? saved : null
    } catch (_error) {
      return null
    }
  },

  saveBrowseState(state) {
    try {
      sessionStorage.setItem("homeFinderBrowseState", JSON.stringify(state))
    } catch (_error) {
      // Browsing still works when session storage is unavailable.
    }
  },

  init() {
    this.container = this.el.querySelector("#cinematic-scroll")
    this.sections = Array.from(
      this.el.querySelectorAll(".house-section")
    )

    this.heroSlides = Array.from(
      this.el.querySelectorAll(".holo-slide")
    )

    this.heroIndex = 0

    if (this.container) {
      this.onScroll = () => this.handleScroll()

      this.container.addEventListener(
        "scroll",
        this.onScroll,
        { passive: true }
      )
    }

    if (this.heroSlides.length > 1) {
      this.heroTimer = window.setInterval(
        () => this.advanceHeroSlide(),
        4000
      )
    }
  },

  handleScroll() {
    this.sections.forEach(section => {
      section.toggleAttribute(
        "data-active-section",
        this.isMostlyVisible(section)
      )
    })
  },

  isMostlyVisible(section) {
    const sectionBox = section.getBoundingClientRect()
    const containerBox = this.container.getBoundingClientRect()

    const visibleTop = Math.max(
      sectionBox.top,
      containerBox.top
    )

    const visibleBottom = Math.min(
      sectionBox.bottom,
      containerBox.bottom
    )

    const visibleHeight = Math.max(
      0,
      visibleBottom - visibleTop
    )

    return visibleHeight >= sectionBox.height * 0.5
  },

  advanceHeroSlide() {
    this.heroSlides[this.heroIndex]
      .classList.remove("active")

    this.heroIndex =
      (this.heroIndex + 1) % this.heroSlides.length

    this.heroSlides[this.heroIndex]
      .classList.add("active")
  },

  cleanup() {
    if (this.container && this.onScroll) {
      this.container.removeEventListener(
        "scroll",
        this.onScroll
      )
    }

    if (this.heroTimer) {
      window.clearInterval(this.heroTimer)
    }

    this.onScroll = null
    this.heroTimer = null
  }
}

export { HouseFinder }
export default HouseFinder
