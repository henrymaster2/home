const OwnerKpiCarousel = {
  mounted() {
    this.intervalMs = Number.parseInt(this.el.dataset.interval, 10) || 6500;
    this.cards = this.getCards();
    this.index = 0;
    this.pauseReasons = new Set();
    this.resumeTimers = new Map();
    this.reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

    this.onPointerEnter = (event) => {
      if (event.pointerType === "mouse") this.pause("hover");
    };
    this.onPointerLeave = (event) => {
      if (event.pointerType === "mouse") this.resume("hover");
    };
    this.onPointerDown = (event) => {
      if (event.pointerType !== "touch") this.pause("pointer");
    };
    this.onPointerUp = (event) => {
      if (event.pointerType !== "touch") this.resumeAfter("pointer", 5000);
    };
    this.onPointerCancel = (event) => {
      if (event.pointerType !== "touch") this.resumeAfter("pointer", 5000);
    };
    this.onTouchStart = () => this.pause("touch");
    this.onTouchEnd = () => this.resumeAfter("touch", 5000);
    this.onWheel = () => this.pauseAfter("manual", 5000);
    this.onScroll = () => {
      if (this.programmaticScroll) return;
      this.index = this.closestCardIndex();
      this.pauseAfter("manual", 5000);
    };
    this.onScrollEnd = () => {
      this.programmaticScroll = false;
      this.index = this.closestCardIndex();
      clearTimeout(this.scrollEndTimer);
    };
    this.onVisibilityChange = () => {
      if (document.hidden) this.pause("hidden");
      else this.resume("hidden");
    };

    this.el.addEventListener("pointerenter", this.onPointerEnter);
    this.el.addEventListener("pointerleave", this.onPointerLeave);
    this.el.addEventListener("pointerdown", this.onPointerDown);
    this.el.addEventListener("pointerup", this.onPointerUp);
    this.el.addEventListener("pointercancel", this.onPointerCancel);
    this.el.addEventListener("touchstart", this.onTouchStart, {passive: true});
    this.el.addEventListener("touchend", this.onTouchEnd, {passive: true});
    this.el.addEventListener("touchcancel", this.onTouchEnd, {passive: true});
    this.el.addEventListener("wheel", this.onWheel, {passive: true});
    this.el.addEventListener("scroll", this.onScroll, {passive: true});
    this.el.addEventListener("scrollend", this.onScrollEnd);
    document.addEventListener("visibilitychange", this.onVisibilityChange);

    this.start();
  },

  updated() {
    this.cards = this.getCards();
    this.index = this.closestCardIndex();
    this.start();
  },

  destroyed() {
    clearInterval(this.interval);
    clearTimeout(this.scrollEndTimer);
    this.resumeTimers.forEach((timer) => clearTimeout(timer));
    this.el.removeEventListener("pointerenter", this.onPointerEnter);
    this.el.removeEventListener("pointerleave", this.onPointerLeave);
    this.el.removeEventListener("pointerdown", this.onPointerDown);
    this.el.removeEventListener("pointerup", this.onPointerUp);
    this.el.removeEventListener("pointercancel", this.onPointerCancel);
    this.el.removeEventListener("touchstart", this.onTouchStart);
    this.el.removeEventListener("touchend", this.onTouchEnd);
    this.el.removeEventListener("touchcancel", this.onTouchEnd);
    this.el.removeEventListener("wheel", this.onWheel);
    this.el.removeEventListener("scroll", this.onScroll);
    this.el.removeEventListener("scrollend", this.onScrollEnd);
    document.removeEventListener("visibilitychange", this.onVisibilityChange);
  },

  getCards() {
    return Array.from(this.el.querySelectorAll(".od-kpi-card"));
  },

  start() {
    if (this.reducedMotion || this.cards.length < 2 || this.pauseReasons.size > 0 || this.interval) return;

    this.interval = setInterval(() => this.advance(), this.intervalMs);
  },

  pause(reason) {
    const timer = this.resumeTimers.get(reason);
    if (timer) clearTimeout(timer);
    this.resumeTimers.delete(reason);
    this.pauseReasons.add(reason);
    if (reason === "pointer" || reason === "touch" || reason === "manual") {
      this.programmaticScroll = false;
    }
    clearInterval(this.interval);
    this.interval = null;
  },

  resume(reason) {
    const timer = this.resumeTimers.get(reason);
    if (timer) clearTimeout(timer);
    this.resumeTimers.delete(reason);
    this.pauseReasons.delete(reason);
    this.start();
  },

  resumeAfter(reason, delay) {
    const timer = this.resumeTimers.get(reason);
    if (timer) clearTimeout(timer);

    this.resumeTimers.set(reason, setTimeout(() => {
      this.resumeTimers.delete(reason);
      this.pauseReasons.delete(reason);
      this.start();
    }, delay));
  },

  pauseAfter(reason, delay) {
    this.pause(reason);
    this.resumeAfter(reason, delay);
  },

  advance() {
    this.cards = this.getCards();
    if (this.cards.length < 2) return;

    this.index = (this.index + 1) % this.cards.length;
    const trackRect = this.el.getBoundingClientRect();
    const cardRect = this.cards[this.index].getBoundingClientRect();

    this.programmaticScroll = true;
    this.el.scrollTo({
      left: this.el.scrollLeft + cardRect.left - trackRect.left,
      behavior: "smooth"
    });

    clearTimeout(this.scrollEndTimer);
    this.scrollEndTimer = setTimeout(() => {
      this.programmaticScroll = false;
    }, 1800);
  },

  closestCardIndex() {
    if (!this.cards?.length) return 0;

    const trackLeft = this.el.getBoundingClientRect().left;
    return this.cards.reduce((closest, card, index) => {
      const currentDistance = Math.abs(this.cards[closest].getBoundingClientRect().left - trackLeft);
      const distance = Math.abs(card.getBoundingClientRect().left - trackLeft);
      return distance < currentDistance ? index : closest;
    }, 0);
  }
};

export { OwnerKpiCarousel };
export default OwnerKpiCarousel;
