// Auto-hide for SketchyBar's workspace pill: show it while the pointer is at
// the bottom edge, hide it once the pointer leaves.
//
// WHY here and not in SketchyBar: a hidden bar has no window, so it cannot see
// the pointer arrive, and SketchyBar has no auto-hide of its own. The bar
// starts hidden (sketchybar/sketchybarrc); without Hammerspoon it stays hidden
// and AeroSpace's `1`-`4` still work.
//
// A 0.1 s poll of the pointer position, not a mouseMoved eventtap: an eventtap
// sits in the path of every mouse event system-wide, and a stalled callback
// stalls the pointer. The poll costs a position read per tick.

const {run} = require("./proc.js")

const SKETCHYBAR = "/opt/homebrew/bin/sketchybar"
const POLL_S = 0.1
const EDGE_PT = 2      // how close to the bottom edge counts as "at the edge"
const KEEP_PT = 48     // bar height 30 + y_offset 6 + slack while it is shown
const HIDE_AFTER = 0.4 // seconds outside before hiding, so a brush past doesn't flicker
const DEFAULT_MARGIN = 480

// Pure: one poll tick. state is {shown, leftAt}; returns the new state and
// whether to show (false) or hide (true) the bar, or null for no change.
// y grows downward from the top of the primary screen, as in Hammerspoon 1.
function step(state, pos, frame, margin, now) {
    const bottom = frame.y + frame.h
    const inSpan = pos.x >= frame.x + margin && pos.x <= frame.x + frame.w - margin
    if (!state.shown) {
        if (inSpan && pos.y >= bottom - EDGE_PT) return {state: {shown: true, leftAt: null}, hide: false}
        return {state, hide: null}
    }
    if (inSpan && pos.y >= bottom - KEEP_PT) return {state: {shown: true, leftAt: null}, hide: null}
    if (state.leftAt === null) return {state: {shown: true, leftAt: now}, hide: null}
    if (now - state.leftAt >= HIDE_AFTER) return {state: {shown: false, leftAt: null}, hide: true}
    return {state, hide: null}
}

// Hammerspoon glue (platform-bound; see hammerspoon/README.md).
function start() {
    if (!hs.fs.isFile(SKETCHYBAR)) {
        console.warn(`sketchybar_reveal: ${SKETCHYBAR} is not installed; not watching the pointer`)
        return
    }
    let state = {shown: false, leftAt: null}
    // The bar spans the screen minus `margin` on each side; read it from the
    // running bar so sketchybarrc stays the only place it is set.
    let margin = DEFAULT_MARGIN
    run(SKETCHYBAR, ["--query", "bar"]).then(r => {
        if (r.code !== 0) return console.warn("sketchybar_reveal: margin query failed: " + r.stderr)
        try {
            const m = Number(JSON.parse(r.stdout).margin)
            if (Number.isFinite(m)) margin = m
        } catch (e) {
            console.warn("sketchybar_reveal: margin query returned bad JSON: " + e.message)
        }
    })

    const set = hidden => run(SKETCHYBAR, ["--bar", "hidden=" + (hidden ? "on" : "off")]).then(r => {
        if (r.code !== 0) console.warn("sketchybar_reveal: " + r.stderr)
    })

    const tick = () => {
        const screen = hs.mouse.getCurrentScreen()
        if (!screen) return
        const next = step(state, hs.mouse.absolutePosition(), screen.fullFrame, margin,
                          hs.timer.secondsSinceEpoch())
        state = next.state
        if (next.hide !== null) set(next.hide)
    }

    set(true)
    module.exports.timer = hs.timer.doEvery(POLL_S, tick)
}

module.exports = {step, start}
