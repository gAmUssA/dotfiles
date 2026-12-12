// Drives the Keynote/AeroSpace controller through its process boundary: run
// replies with scripted exit codes, and report/changed record what it saw.
const assert = require("node:assert/strict")
const module_ = require("../hammerspoon/keynote_aerospace.js")

function harness(replies) {
    const calls = [], errors = [], flips = []
    const reply = () => {
        const code = replies[calls.length - 1]
        if (code === undefined) throw new Error("unexpected command")
        if (code === "throw") throw new Error("spawn failed")
        return {code, output: "process output"}
    }
    const run = async (value, failIfNoop) => { calls.push(value + (failIfNoop ? "!" : "")); return reply() }
    const runSync = value => { calls.push(value + "(sync)"); return reply() }
    const controller = module_.newController(run, action => errors.push(action), owned => flips.push(owned))
    return {controller, calls, errors, flips, runSync}
}

const scenarios = [
    ["launch, activation, quit", [0, 0], async c => {
        await Promise.all([c.pause(), c.pause()]) // launch and activation together
        await c.resume(); await c.resume()
    }, "off!,on", "", false, [true, false]],
    ["manual pause stays paused", [2], async c => { await c.pause(); await c.resume() }, "off!", "", false, []],
    ["failed pause never enables", [1], async c => { await c.pause(); await c.resume() }, "off!", "pause", false, []],
    ["missing binary never enables", [-1], async c => { await c.pause(); await c.resume() }, "off!", "pause", false, []],
    ["failed restore retains ownership for retry", [0, 1, 0], async c => {
        await c.pause(); await c.resume()
        assert.equal(c.ownsPause, true)
        await c.resume()
    }, "off!,on,on", "resume", false, [true, false]],
    ["reload restores then reacquires", [0, 0, 0], async c => {
        await c.pause(); await c.resume(); await c.pause()
    }, "off!,on,off!", "", true, [true, false, true]],
    ["a throwing run is reported and does not wedge the queue", ["throw", 0], async c => {
        await c.pause(); await c.pause()
    }, "off!,off!", "pause", true, [true]],
    ["relaunched AeroSpace is not ours to restore", [0], async c => {
        await c.pause(); c.forget(); await c.resume()
    }, "off!", "", false, [true]],
]

async function main() {
    let count = 0
    for (const [name, replies, exercise, calls, errors, owned, flips] of scenarios) {
        const h = harness(replies)
        await exercise(h.controller)
        assert.equal(h.calls.join(","), calls, name + ": commands")
        assert.equal(h.errors.join(","), errors, name + ": failures")
        assert.equal(h.controller.ownsPause, owned, name + ": ownership")
        assert.deepEqual(h.flips, flips, name + ": change notices")
        count++
    }

    // Shutdown: the restore must complete synchronously, before teardown.
    const shut = harness([0, 0])
    await shut.controller.pause()
    shut.controller.resumeNow(shut.runSync, () => null)
    assert.equal(shut.calls.join(","), "off!,on(sync)", "shutdown restores synchronously")
    assert.equal(shut.controller.ownsPause, false, "shutdown releases ownership")
    count++

    const shutNoop = harness([])
    shutNoop.controller.resumeNow(shutNoop.runSync, () => null)
    assert.equal(shutNoop.calls.length, 0, "shutdown without ownership runs nothing")
    count++

    const shutFail = harness([0, 1])
    await shutFail.controller.pause()
    shutFail.controller.resumeNow(shutFail.runSync, () => null)
    assert.equal(shutFail.errors.join(","), "resume", "failed shutdown restore is reported")
    count++

    // Races: a run that has not answered yet; pending[] holds each call's resolver.
    function racing() {
        const calls = [], errors = [], pending = []
        const run = (value, failIfNoop) => {
            calls.push(value + (failIfNoop ? "!" : ""))
            return new Promise(resolve => pending.push(code => resolve({code, output: "process output"})))
        }
        const runSync = value => { calls.push(value + "(sync)"); return {code: 0, output: ""} }
        const controller = module_.newController(run, action => errors.push(action), () => {})
        return {controller, calls, errors, pending, runSync}
    }
    const tick = () => new Promise(resolve => setImmediate(resolve))

    // Shutdown lands after `enable off` took effect but before its reply.
    const offDone = racing()
    offDone.controller.pause()
    await tick()
    offDone.controller.resumeNow(offDone.runSync, () => ({code: 0}))
    assert.equal(offDone.calls.join(","), "off!,on(sync)", "an off that took effect is restored at shutdown")
    assert.equal(offDone.controller.ownsPause, false, "and ownership is released")
    offDone.pending[0](0)
    offDone.controller.pause()
    await tick(); await tick()
    assert.equal(offDone.calls.join(","), "off!,on(sync)", "nothing runs after shutdown")
    count++

    // The in-flight off was a no-op: AeroSpace was paused by hand.
    const offNoop = racing()
    offNoop.controller.pause()
    await tick()
    offNoop.controller.resumeNow(offNoop.runSync, () => ({code: 2}))
    assert.equal(offNoop.calls.join(","), "off!", "a manual pause is not undone at shutdown")
    count++

    // The in-flight off never finished: say so rather than guess.
    const offHung = racing()
    offHung.controller.pause()
    await tick()
    offHung.controller.resumeNow(offHung.runSync, () => null)
    assert.equal(offHung.calls.join(","), "off!", "an unsettled off runs nothing more")
    assert.equal(offHung.errors.join(","), "resume", "an unsettled off is reported")
    count++

    // AeroSpace relaunches while the old process's off is still answering.
    const relaunch = racing()
    const first = relaunch.controller.pause()
    await tick()
    relaunch.controller.forget()
    const second = relaunch.controller.pause()
    relaunch.pending[0](0) // the dead process's reply
    await first
    assert.equal(relaunch.controller.ownsPause, false, "a stale off result does not claim the new process")
    await tick()
    relaunch.pending[1](0)
    await second
    assert.equal(relaunch.calls.join(","), "off!,off!", "the new process gets its own pause")
    assert.equal(relaunch.controller.ownsPause, true, "and that pause is owned")
    count++

    // ...and Hammerspoon reloads before the dead process's off answers: its
    // success is not ours to undo on the new process.
    const relaunchThenReload = racing()
    relaunchThenReload.controller.pause()
    await tick()
    relaunchThenReload.controller.forget()
    relaunchThenReload.controller.resumeNow(relaunchThenReload.runSync, () => ({code: 0}))
    assert.equal(relaunchThenReload.calls.join(","), "off!", "shutdown after a relaunch does not enable the new process")
    assert.equal(relaunchThenReload.errors.length, 0, "and reports nothing")
    count++

    // start() against a fake `hs`, the platform boundary: with no aerospace
    // binary it registers nothing, so Keynote launches cannot alert.
    const warnings = [], listeners = []
    const realWarn = console.warn
    console.warn = msg => warnings.push(msg)
    try {
        global.hs = {fs: {isFile: () => false}} // no hs.application: touching it throws
        assert.equal(module_.start(), false, "without AeroSpace the module does not start")
        assert.equal(warnings.length, 1, "and says why once")
        assert.match(warnings[0], /aerospace is not installed/)
        count++

        global.hs = {
            fs: {isFile: path => path === "/opt/homebrew/bin/aerospace"},
            application: {on: event => listeners.push(event), matchingBundleID: () => null},
            onShutdown: null,
        }
        assert.equal(module_.start(), true, "with AeroSpace the module starts")
        assert.equal(listeners.join(","), "didLaunch,didTerminate,didActivate,didLaunch", "and watches Keynote and AeroSpace")
        assert.equal(typeof global.hs.onShutdown, "function", "and restores on shutdown")
        count++
    } finally {
        console.warn = realWarn
        delete global.hs
    }

    console.log(`PASS: ${count} Keynote/AeroSpace controller scenarios`)
}

main().catch(e => { console.error(e); process.exit(1) })
