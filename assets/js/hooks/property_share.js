export const PropertyShare = {
  mounted() {
    this.onClick = async event => {
      const button = event.target.closest("[data-share-action]")
      if (!button || !this.el.contains(button)) return

      event.preventDefault()
      const propertyId = this.el.dataset.propertyId
      const propertyTitle = this.el.dataset.propertyTitle || "Property on HOME"
      const city = this.el.dataset.propertyCity || ""
      const tab = this.el.dataset.activeTab || "rent"
      const url = new URL(window.location.href)
      url.search = ""
      url.searchParams.set("property_id", propertyId)
      url.searchParams.set("tab", tab)

      const shareData = {
        title: propertyTitle,
        text: `Check out ${propertyTitle}${city ? ` in ${city}` : ""} on HOME.`,
        url: url.toString()
      }

      if (button.dataset.shareAction === "copy") {
        try {
          if (!navigator.clipboard?.writeText) throw new Error("Clipboard unavailable")
          await navigator.clipboard.writeText(shareData.url)
          this.pushEvent("property_link_copied", {id: propertyId})
        } catch (error) {
          window.prompt("Copy this property link", shareData.url)
        }
        return
      }

      if (button.dataset.shareAction === "whatsapp") {
        const whatsappUrl = new URL("https://wa.me/")
        whatsappUrl.searchParams.set("text", `${shareData.text} ${shareData.url}`)
        window.open(whatsappUrl.toString(), "_blank", "noopener,noreferrer")
        return
      }

      if (button.dataset.shareAction === "native") {
        if (navigator.share) {
          try {
            await navigator.share(shareData)
          } catch (error) {
            if (error.name !== "AbortError") window.prompt("Copy this property link", shareData.url)
          }
        } else {
          try {
            await navigator.clipboard.writeText(shareData.url)
            this.pushEvent("property_link_copied", {id: propertyId})
          } catch (_error) {
            window.prompt("Copy this property link", shareData.url)
          }
        }
      }
    }

    this.el.addEventListener("click", this.onClick)
  },

  destroyed() {
    this.el.removeEventListener("click", this.onClick)
  }
}

export default PropertyShare
