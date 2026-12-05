// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/home"
import { HouseSlideshow } from "./hooks/house_slideshow"
import { HouseCardCycle } from "./hooks/house_card_cycle"
import { HouseFinder } from "./hooks/house_finder"
import { OwnerKpiCarousel } from "./hooks/owner_kpi_carousel"
import { PropertyPhotoGallery } from "./hooks/property_photo_gallery"
import { PropertyShare } from "./hooks/property_share"
import { UnitPhotoGallery } from "./hooks/unit_photo_gallery"

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")

if ("serviceWorker" in navigator && window.isSecureContext) {
  navigator.serviceWorker
    .register("/service-worker.js", { updateViaCache: "none" })
    .then(registration => registration.update())
    .catch(error => {
      console.error("HOME service worker registration failed:", error)
    })
}

// Combine existing colocated hooks with the custom HouseSlideshow hook
const hooks = {
  ...colocatedHooks,
  HouseSlideshow: HouseSlideshow,
  HouseCardCycle: HouseCardCycle,
  HouseFinder: HouseFinder,
  OwnerKpiCarousel: OwnerKpiCarousel,
  PropertyPhotoGallery: PropertyPhotoGallery,
  PropertyShare: PropertyShare,
  UnitPhotoGallery: UnitPhotoGallery
}

const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: hooks
})

const setHomeLoading = visible => {
  const screen = document.getElementById("home-loading-screen")
  if (!screen) return

  screen.hidden = !visible
  screen.classList.toggle("is-hidden", !visible)
}

// The initial loader must not block the server-rendered page if the LiveView
// socket cannot connect. LiveView's connected binding hides it sooner when
// the socket is healthy.
const initialHomeLoadingFailsafe = window.setTimeout(() => setHomeLoading(false), 4000)
window.addEventListener("load", () => {
  window.clearTimeout(initialHomeLoadingFailsafe)
  setHomeLoading(false)
}, { once: true })

window.addEventListener("phx:page-loading-start", () => setHomeLoading(true))
window.addEventListener("phx:page-loading-stop", () => setHomeLoading(false))
liveSocket.getSocket().onOpen(() => setHomeLoading(false))

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}

