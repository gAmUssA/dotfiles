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
    shut.controller.resumeNow(shut.runSync)
    assert.equal(shut.calls.join(","), "off!,on(sync)", "shutdown restores synchronously")
    assert.equal(shut.controller.ownsPause, false, "shutdown releases ownership")
    count++

    const shutNoop = harness([])
    shutNoop.controller.resumeNow(shutNoop.runSync)
    assert.equal(shutNoop.calls.length, 0, "shutdown without ownership runs nothing")
    count++

    const shutFail = harness([0, 1])
    await shutFail.controller.pause()
    shutFail.controller.resumeNow(shutFail.runSync)
    assert.equal(shutFail.errors.join(","), "resume", "failed shutdown restore is reported")
    count++

    console.log(`PASS: ${count} Keynote/AeroSpace controller scenarios`)
}

main().catch(e => { console.error(e); process.exit(1) })
