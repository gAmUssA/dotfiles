// Fullscreen-ish HUD naming the AeroSpace command that just ran.
//
// WHY: learning a tiling WM is mostly "which key did that?". AeroSpace has no
// on-screen feedback of its own, so each binding in aerospace/aerospace.toml
// also fires aerospace-hud.sh, which opens
//   hammerspoon2://aerospace-hud?msg=<action>&key=<chord>
// and this module draws it. Delete the exec-and-forget halves of those bindings
// once the keys are in your fingers; nothing else depends on this.
//
// A URL event is used rather than the `hs2` CLI so no command-line tool install
// is required, and `open -g` keeps focus where it is.

const W = 640
const H = 150
const SHOW_FADE_S = 0.08
const VISIBLE_S = 1.1
const HIDE_FADE_S = 0.25

// hs.canvas takes {red, green, blue, alpha} colours only.
const BACKGROUND = {red: 0, green: 0, blue: 0, alpha: 0.78}
const TEXT = {red: 1, green: 1, blue: 1, alpha: 1}
const KEY_TEXT = {red: 1, green: 1, blue: 1, alpha: 0.6}

let canvas = null
let hideTimer = null

function dismiss() {
    if (hideTimer) { hideTimer.stop(); hideTimer = null }
    if (canvas) { canvas.destroy(); canvas = null }
}

function show(msg, key) {
    dismiss()
    if (!msg) return

    // Draw on the screen the pointer is on: with two monitors, the HUD should
    // appear where you are looking, not always on the main display.
    const screen = hs.mouse.getCurrentScreen() || hs.screen.main()
    const f = screen.fullFrame

    canvas = hs.canvas.create({x: f.x + (f.w - W) / 2, y: f.y + (f.h - H) / 2, w: W, h: H})
    /** @type {HSCanvasElement[]} */
    const elements = [
        {type: "rectangle", action: "fill", fillColor: BACKGROUND, roundedRectRadii: 18},
        {type: "text", text: msg, textSize: 46, textColor: TEXT, textAlignment: "center",
         frame: {x: 0, y: key ? 26 : 46, w: W, h: 60}},
    ]
    if (key) {
        elements.push({type: "text", text: key, textSize: 20, textColor: KEY_TEXT,
                       textAlignment: "center", frame: {x: 0, y: 92, w: W, h: 32}})
    }
    canvas.appendElements(elements)
    canvas.levelValue(hs.canvas.windowLevels.overlay)
    canvas.behavior("canJoinAllSpaces")
    canvas.show(SHOW_FADE_S)

    const shown = canvas
    hideTimer = hs.timer.doAfter(VISIBLE_S, () => {
        hideTimer = null
        if (canvas === shown) { canvas = null; shown.destroy(HIDE_FADE_S) }
    })
}

function start() {
    // hammerspoon2://aerospace-hud?msg=Focus%20left&key=Hyper%2Bh
    hs.urlevent.bind("aerospace-hud", (_, params) => show(params.msg, params.key))
}

module.exports = {show, start}
