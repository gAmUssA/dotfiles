// Keynote fullscreen can immediately disappear while AeroSpace manages windows.
// Pause for Keynote's whole lifetime, before its presentation windows appear.
// https://github.com/nikitabobko/AeroSpace/issues/804

const {run} = require("./proc.js")

const AEROSPACE = "/opt/homebrew/bin/aerospace"
const AEROSPACE_ID = "bobko.aerospace"
// Creator Studio uses com.apple.Keynote; the standalone app uses iWork.Keynote.
const KEYNOTE_IDS = ["com.apple.Keynote", "com.apple.iWork.Keynote"]
const SHUTDOWN_WAIT_S = 3
const NOOP_EXIT = 2 // AeroSpace's --fail-if-noop exit: already off

// run is the process boundary: (enable argument, fail-if-noop) -> Promise of
// {code, output}. Only a successful off transition gives us permission to
// restore on quit. Calls run one at a time, in order, so a launch and an
// activation arriving together cannot both pause. changed(owned) is told when
// ownership flips.
function newController(run, report, changed) {
    const controller = {ownsPause: false}
    let queue = Promise.resolve()
    const serial = (action, step) => {
        queue = queue.then(step).catch(e => report(action, String(e)))
        return queue
    }
    const own = owned => {
        if (controller.ownsPause === owned) return
        controller.ownsPause = owned
        if (changed) changed(owned)
    }

    controller.pause = () => serial("pause", async () => {
        if (controller.ownsPause) return
        const {code, output} = await run("off", true)
        if (code === 0) own(true)
        else if (code !== NOOP_EXIT) report("pause", output)
    })

    controller.resume = () => serial("resume", async () => {
        if (!controller.ownsPause) return
        const {code, output} = await run("on", false)
        if (code === 0) own(false)
        else report("resume", output)
    })

    // hs.onShutdown must finish before it returns (tasks die right after it),
    // so the restore on reload/quit runs through a blocking runSync instead.
    controller.resumeNow = runSync => {
        if (!controller.ownsPause) return
        const {code, output} = runSync("on")
        if (code === 0) own(false)
        else report("resume", output)
    }

    // A relaunched AeroSpace starts enabled: the old process's pause is gone.
    controller.forget = () => { controller.ownsPause = false }

    return controller
}

function keynoteRunning() {
    return KEYNOTE_IDS.some(id => hs.application.matchingBundleID(id) !== null)
}

// Hammerspoon glue (platform-bound; see hammerspoon/README.md).
function start() {
    const runAero = async (value, failIfNoop) => {
        const r = await run(AEROSPACE, failIfNoop ? ["enable", value, "--fail-if-noop"] : ["enable", value])
        return {code: r.code, output: r.stdout + r.stderr}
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
        controller.resumeNow(runSync)
        if (previousShutdown) previousShutdown(reason)
    }
    reconcile()
}

module.exports = {newController, start}
