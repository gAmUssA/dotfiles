// Fuzzy window picker across every AeroSpace workspace (AERO mode + `w`).
//
// WHY: with float-by-default and nine workspaces, "where did that window go?"
// is the common question. alt-tab answers it per app; this answers it by
// window title too, so "the Kafka tab" or "the PR review" finds the exact
// window. Idea from the DevOps Toolbox AeroSpace video (`ff`: list-windows
// piped into fzf), done with hs.chooser instead so no terminal has to open.
//
// aerospace.toml opens hammerspoon2://aerospace-windows; choosing a row runs
// `aerospace focus --window-id`, which also switches to its workspace.

const {run} = require("./proc.js")

const AEROSPACE = "/opt/homebrew/bin/aerospace"
const FORMAT = "%{window-id} %{app-name} %{app-bundle-id} %{window-title} %{workspace}"

// Pure: aerospace list-windows JSON -> chooser rows. icon(bundleId) may be null.
function rowsFrom(list, icon) {
    return list.map(w => {
        const row = {
            text: w["window-title"] || w["app-name"],
            subText: `${w["app-name"]} · workspace ${w.workspace || "?"}`,
            id: w["window-id"],
        }
        const image = w["app-bundle-id"] ? icon(w["app-bundle-id"]) : null
        if (image) row.image = image
        return row
    })
}

let chooser = null

async function show() {
    const r = await run(AEROSPACE, ["list-windows", "--all", "--json", "--format", FORMAT])
    let list = null
    if (r.code === 0) {
        try { list = JSON.parse(r.stdout) } catch (e) { console.error("aerospace_windows: bad JSON: " + e.message) }
    }
    if (!Array.isArray(list)) {
        console.error(`aerospace_windows: list-windows failed (${r.code}): ${r.stderr}`)
        hs.ui.alert("AeroSpace is not running").duration(1).show()
        return
    }
    if (!chooser) {
        chooser = hs.chooser.create()
        chooser.searchSubText = true // match the app name and workspace too
        chooser.placeholder = "Window title, app or workspace"
        chooser.onSelect = async choice => {
            if (!choice) return
            const f = await run(AEROSPACE, ["focus", "--window-id", String(choice.id)])
            if (f.code !== 0) console.error("aerospace_windows: focus failed: " + f.stderr)
        }
    }
    chooser.setChoices(rowsFrom(list, id => HSImage.fromAppBundle(id)))
    chooser.query = ""
    chooser.show()
}

function start() {
    hs.urlevent.bind("aerospace-windows", () => { show() })
}

module.exports = {rowsFrom, show, start}
