// Keynote fullscreen can immediately disappear while AeroSpace manages windows.
// Pause for Keynote's whole lifetime, before its presentation windows appear.
// https://github.com/nikitabobko/AeroSpace/issues/804

const AEROSPACE = "/opt/homebrew/bin/aerospace"
const AEROSPACE_ID = "bobko.aerospace"
// Creator Studio uses com.apple.Keynote; the standalone app uses iWork.Keynote.
const KEYNOTE_IDS = ["com.apple.Keynote", "com.apple.iWork.Keynote"]
const SHUTDOWN_WAIT_S = 3
const RUN_TIMEOUT_S = 10
const NOOP_EXIT = 2 // AeroSpace's --fail-if-noop exit: already off

// run is the process boundary: (enable argument, fail-if-noop) -> Promise of
// {code, output}. Only a successful off transition gives us permission to
// restore on quit. Calls run one at a time, in order, so a launch and an
// activation arriving together cannot both pause. changed(owned) is told when
// ownership flips.
function newController(run, report, changed) {
    const controller = {ownsPause: false}
    let queue = Promise.resolve()
    let generation = 0   // bumped by forget(): results from before it are stale
    let inFlight = null  // "off" or "on" while a run is outstanding
    let closed = false   // set at shutdown: queued work must not run after it
    const serial = (action, step) => {
        queue = queue.then(step).catch(e => report(action, String(e)))
        return queue
    }
    const own = owned => {
        if (controller.ownsPause === owned) return
        controller.ownsPause = owned
        if (changed) changed(owned)
    }
    const call = async (value, failIfNoop) => {
        const gen = generation
        inFlight = value
        try {
            const result = await run(value, failIfNoop)
            return closed || gen !== generation ? null : result
        } finally {
            if (gen === generation) inFlight = null
        }
    }

    controller.pause = () => serial("pause", async () => {
        if (closed || controller.ownsPause) return
        const result = await call("off", true)
        if (!result) return
        if (result.code === 0) own(true)
        else if (result.code !== NOOP_EXIT) report("pause", result.output)
    })

    controller.resume = () => serial("resume", async () => {
        if (closed || !controller.ownsPause) return
        const result = await call("on", false)
        if (!result) return
        if (result.code === 0) own(false)
        else report("resume", result.output)
    })

    // hs.onShutdown must finish before it returns (tasks die right after it),
    // so the restore on reload/quit is synchronous. settle() blocks on a run
    // still in flight and returns its {code}, or null if it did not finish:
    // an off that already took effect is ours to undo, a no-op off is not.
    controller.resumeNow = (runSync, settle) => {
        closed = true
        if (inFlight === "off") {
            const settled = settle()
            if (!settled) {
                return report("resume", "a pause was still running at shutdown; "
                    + "run `aerospace enable on` if AeroSpace stays paused")
            }
            if (settled.code === 0) controller.ownsPause = true
        }
        if (!controller.ownsPause) return
        const {code, output} = runSync("on")
        if (code === 0) own(false)
        else report("resume", output)
    }

    // A relaunched AeroSpace starts enabled: the old process's pause is gone,
    // and so is any result still on its way back from it.
    controller.forget = () => {
        generation++
        inFlight = null // a call still running belongs to the dead process
        controller.ownsPause = false
    }

    return controller
}

function keynoteRunning() {
    return KEYNOTE_IDS.some(id => hs.application.matchingBundleID(id) !== null)
}

// Hammerspoon glue (platform-bound; see hammerspoon/README.md).
function start() {
    // Without AeroSpace (ds9, daystrom) every Keynote launch would alert.
    if (!hs.fs.isFile(AEROSPACE)) {
        console.warn(`keynote_aerospace: ${AEROSPACE} is not installed; not pausing it for Keynote`)
        return false
    }
    // Runs through an HSTask, not proc.run, so shutdown can block on a call
    // still in flight (settle) and read its exit code.
    let current = null
    const runAero = (value, failIfNoop) => new Promise(resolve => {
        let output = ""
        const args = failIfNoop ? ["enable", value, "--fail-if-noop"] : ["enable", value]
        const task = hs.task.create(AEROSPACE, args, (code, reason, error) => {
            if (current === task) current = null
            resolve({code: reason === "launchFailed" ? -1 : code, output: output + (error || "")})
        }, null, (_, data) => { output += data })
        current = task
        task.start()
        hs.timer.doAfter(RUN_TIMEOUT_S, () => { if (task.isRunning) task.terminate() })
    })
    const settle = () => {
        const task = current
        if (!task || !task.blockUntilExit(SHUTDOWN_WAIT_S)) return null
        return {code: task.terminationStatus ?? -1}
    }
    const runSync = value => {
        const task = hs.task.create(AEROSPACE, ["enable", value]).start()
        if (!task.blockUntilExit(SHUTDOWN_WAIT_S)) {
            task.terminate()
            return {code: -1, output: `aerospace enable ${value} did not finish in ${SHUTDOWN_WAIT_S}s`}
        }
        return {code: task.terminationStatus ?? -1, output: task.terminationReason || ""}
    }
    const report = (action, output) => {
        console.error(`Keynote: cannot ${action} AeroSpace: ${output}`)
        hs.ui.alert(`Cannot ${action} AeroSpace. Check Hammerspoon Console.`).duration(4).show()
    }
    const changed = owned => hs.ui.alert(owned
        ? "Keynote open — AeroSpace paused"
        : "Keynote closed — AeroSpace resumed").duration(2).show()

    const controller = newController(runAero, report, changed)
    module.exports.controller = controller
    const reconcile = () => keynoteRunning() ? controller.pause() : controller.resume()

    const isKeynote = app => app === null || KEYNOTE_IDS.includes(app.bundleID) || app.name === "Keynote"
    /** @type {HSApplicationEvent[]} */
    const events = ["didLaunch", "didTerminate", "didActivate"]
    for (const event of events) {
        // A terminated app may arrive as null; reconciling then is cheap and safe.
        hs.application.on(event, app => { if (isKeynote(app)) reconcile() })
    }
    hs.application.on("didLaunch", app => {
        if (app && app.bundleID === AEROSPACE_ID) {
            controller.forget()
            reconcile()
        }
    })

    // Reconcile on reload as well as launch. No persisted ownership can go stale.
    const previousShutdown = hs.onShutdown
    hs.onShutdown = reason => {
        controller.resumeNow(runSync, settle)
        if (previousShutdown) previousShutdown(reason)
    }
    reconcile()
    return true
}

module.exports = {newController, start}
