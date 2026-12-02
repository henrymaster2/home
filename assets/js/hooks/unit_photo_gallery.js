export const UnitPhotoGallery = {
  mounted() {
    this.activeIndex = Number.parseInt(this.el.dataset.selectedIndex, 10) || 0
    this.onScroll = () => {
      clearTimeout(this.scrollTimer)
      this.scrollTimer = setTimeout(() => {
        const index = Math.round(this.el.scrollLeft / this.el.clientWidth)

        if (index !== this.activeIndex) {
          this.activeIndex = index
          this.pushEvent("select_unit_photo", {index: String(index), source: "swipe"})
        }
      }, 120)
    }

    this.el.addEventListener("scroll", this.onScroll, {passive: true})
  },

  updated() {
    const index = Number.parseInt(this.el.dataset.selectedIndex, 10)

    if (Number.isInteger(index) && index !== this.activeIndex) {
      this.activeIndex = index
      this.el.scrollTo({
        left: index * this.el.clientWidth,
        behavior: window.matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth"
      })
    }
  },

  destroyed() {
    clearTimeout(this.scrollTimer)
    this.el.removeEventListener("scroll", this.onScroll)
  }
}
