// The remaining Hammerspoon 2 pure pieces: proc.run's exit-code mapping (with
// hs.task.runAsync, the process boundary, replaced), the window picker's rows,
// and the SketchyBar reveal's poll step.
const assert = require("node:assert/strict")

async function main() {
    let count = 0

    // proc.run: runAsync resolves on exit 0 and rejects otherwise.
    let outcome
    globalThis.hs = {task: {runAsync: () => outcome()}}
    const {run} = require("../hammerspoon/proc.js")
    const reject = fields => () => Promise.reject(Object.assign(new Error(fields.message || "failed"), fields))

    outcome = () => Promise.resolve({exitCode: 0, stdout: "out", stderr: ""})
    assert.deepEqual(await run("/bin/x", []), {code: 0, stdout: "out", stderr: ""}, "success")
    outcome = reject({exitCode: 2, stdout: "", stderr: "already off", reason: "exit"})
    assert.deepEqual(await run("/bin/x", []), {code: 2, stdout: "", stderr: "already off"}, "exit code kept")
    outcome = reject({message: "no such file", reason: "launchFailed", exitCode: -1})
    assert.equal((await run("/bin/x", [])).code, -1, "launch failure")
    assert.equal((await run("/bin/x", [])).stderr, "no such file", "launch failure says why")
    outcome = reject({code: "ETIMEDOUT", reason: "timeout", exitCode: 15, stderr: ""})
    assert.equal((await run("/bin/x", [])).code, -1, "timeout is not an exit code")
    count += 5
    delete globalThis.hs

    // aerospace_windows.rowsFrom
    const {rowsFrom} = require("../hammerspoon/aerospace_windows.js")
    const rows = rowsFrom([
        {"window-id": 7, "app-name": "Safari", "app-bundle-id": "com.apple.Safari",
         "window-title": "Kafka docs", workspace: "2"},
        {"window-id": 8, "app-name": "Finder", "app-bundle-id": "", "window-title": "", workspace: null},
    ], id => "icon:" + id)
    assert.deepEqual(rows[0], {text: "Kafka docs", subText: "Safari · workspace 2", id: 7,
                               image: "icon:com.apple.Safari"}, "titled window row")
    assert.deepEqual(rows[1], {text: "Finder", subText: "Finder · workspace ?", id: 8},
                     "untitled window falls back to the app name, no icon")
    count += 2

    // sketchybar_reveal.step: y grows downward, the bar sits at the bottom.
    const {step} = require("../hammerspoon/sketchybar_reveal.js")
    const frame = {x: 0, y: 0, w: 2000, h: 1000}
    const hidden = {shown: false, leftAt: null}
    assert.equal(step(hidden, {x: 1000, y: 999}, frame, 480, 0).hide, false, "edge in span reveals")
    assert.equal(step(hidden, {x: 100, y: 999}, frame, 480, 0).hide, null, "edge outside span does not")
    assert.equal(step(hidden, {x: 1000, y: 990}, frame, 480, 0).hide, null, "above the edge does not")
    let s = {shown: true, leftAt: null}
    assert.equal(step(s, {x: 1000, y: 960}, frame, 480, 0).hide, null, "within the bar keeps it")
    let r = step(s, {x: 1000, y: 500}, frame, 480, 10)
    assert.equal(r.hide, null, "leaving starts the grace period")
    assert.equal(step(r.state, {x: 1000, y: 500}, frame, 480, 10.2).hide, null, "brush past does not hide")
    assert.equal(step(r.state, {x: 1000, y: 500}, frame, 480, 10.4).hide, true, "hides after the grace period")
    assert.equal(step(r.state, {x: 1000, y: 970}, frame, 480, 10.4).state.leftAt, null, "coming back cancels it")
    count += 8

    console.log(`PASS: ${count} Hammerspoon helper checks`)
}

main().catch(e => { console.error(e); process.exit(1) })
