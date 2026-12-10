// ~/.config/Hammerspoon2/init.js → dotfiles/hammerspoon/init.js
// Entry point for Hammerspoon 2. Starts the modules, keeps the Wi-Fi watcher,
// and logs any module errors to /tmp/hammerspoon.log so we can debug from
// outside Hammerspoon (`hs2` works too once hs.ipc is started).

// The hs2 CLI reaches the app over XPC only after this call; v2 no longer
// starts it on its own.
hs.ipc.start()

const LOG_PATH = "/tmp/hammerspoon.log"
const HOME = hs.fs.homeDirectory()

function stamp() {
    const d = new Date()
    const p = n => String(n).padStart(2, "0")
    return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`
}

function logLine(msg) {
    hs.fs.append(LOG_PATH, `${stamp()}  ${msg}\n`)
    console.log(msg) // also lands in the Hammerspoon Console
}

// Truncate the log on each load so we always see only this run.
hs.fs.write(LOG_PATH, "")
logLine("=== init.js starting ===")

// Every piece below runs isolated, so one failure (no Wi-Fi hardware makes
// hs.wifi.on throw, for one) is logged and the rest still start.
function safely(name, fn) {
    try {
        fn()
        logLine("loaded: " + name)
    } catch (e) {
        logLine(`FAILED ${name}: ${e && e.stack ? e.stack : e}`)
    }
}

// Live-reload on any .js change. Watch both the config dir and the dotfiles
// source dir (FSEvents reports changes against the real path, not the symlink).
safely("reload watchers", () => {
    for (const dir of [hs.appinfo.configDir, HOME + "/projects/dotfiles/hammerspoon"]) {
        hs.fs.createPathWatcher(dir)
            .setCallback(paths => { if (paths.some(p => p.endsWith(".js"))) hs.reload() })
            .start()
    }
})

// Wi-Fi join/leave notifications. Both need a one-time grant: notifications to
// appear at all, Location for the network name (without it currentNetwork()
// is null and every change would read as a disconnect).
safely("wifi watcher", () => {
    const ask = (what, request, fix) => request().then(
        ok => { if (!ok) logLine(`${what} not granted: ${fix}`) },
        e => logLine(`${what} not granted (${e && e.message ? e.message : e}): ${fix}`))
    ask("Notifications", () => hs.permissions.requestNotifications(),
        "turn on Hammerspoon 2 in System Settings > Notifications")
    ask("Location", () => hs.permissions.requestLocation(),
        "turn on Hammerspoon 2 in System Settings > Privacy & Security > Location Services")
    hs.wifi.on("ssidChange", () => {
        const net = hs.wifi.currentNetwork()
        if (net) hs.notify.show("Connected to WiFi", net)
        else hs.notify.show("WiFi disconnected", "")
    })
})

for (const name of ["agents", "aerospace_hud", "aerospace_windows", "keynote_aerospace", "sketchybar_reveal"]) {
    safely(name, () => require(`./${name}.js`).start())
}

logLine("=== init.js done ===")
hs.ui.alert("Hammerspoon config loaded").duration(0.6).show()
