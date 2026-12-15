export const PropertyPhotoGallery = {
  mounted() {
    this.activeIndex = Number.parseInt(this.el.dataset.selectedIndex, 10) || 0
    this.scrollToActiveIndex("auto")

    this.onScroll = () => {
      clearTimeout(this.scrollTimer)
      this.scrollTimer = setTimeout(() => {
        const photoCount = Number.parseInt(this.el.dataset.photoCount, 10)

        if (!this.el.clientWidth || !photoCount) return

        const index = Math.max(
          0,
          Math.min(photoCount - 1, Math.round(this.el.scrollLeft / this.el.clientWidth))
        )

        if (index !== this.activeIndex) {
          this.activeIndex = index
          this.pushEvent("select_property_photo", {
            house_id: this.el.dataset.houseId,
            index: String(index)
          })
        }
      }, 120)
    }

    this.el.addEventListener("scroll", this.onScroll, {passive: true})
    this.onDoubleClick = event => {
      if (this.el.dataset.likeEnabled === "false" || event.target.closest("button")) return

      this.pushEvent("like_property", {id: this.el.dataset.houseId})
    }
    this.el.addEventListener("dblclick", this.onDoubleClick)
    this.resizeObserver = new ResizeObserver(() => {
      if (this.el.clientWidth > 0) this.scrollToActiveIndex("auto")
    })
    this.resizeObserver.observe(this.el)
  },

  updated() {
    const index = Number.parseInt(this.el.dataset.selectedIndex, 10)

    if (Number.isInteger(index) && index !== this.activeIndex) {
      this.activeIndex = index
      this.scrollToActiveIndex()
    }
  },

  scrollToActiveIndex(behavior = "smooth") {
    this.el.scrollTo({
      left: this.activeIndex * this.el.clientWidth,
      behavior: window.matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : behavior
    })
  },

  destroyed() {
    clearTimeout(this.scrollTimer)
    this.el.removeEventListener("scroll", this.onScroll)
    this.el.removeEventListener("dblclick", this.onDoubleClick)
    this.resizeObserver.disconnect()
  }
}
