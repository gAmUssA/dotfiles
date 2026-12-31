// Menu bar: every coding agent (claude, codex, grok, agy, pi, …) running in a
// Rex pane, grouped by session. Click an agent to jump to its pane, a session
// header to jump to that session, or pick any tab under "Sessions".
//
// Data comes from one `rex do rex/scripts/agents-list.lua` call per refresh,
// which returns every terminal block with its foreground process and the
// status the agent reports itself (OSC 7501: working, blocked, done, idle).
// Clicking runs rex/scripts/agents-focus.lua, which needs Rex's Remote
// Control, then raises the Rex app. (Those two scripts are Rex Lua, run by
// the Rex server; only this module moved to Hammerspoon 2's JavaScript.)
//
// Which block counts as an agent is decided here, in pure functions the test
// (tests/test_agents_menu.sh) drives under node, without Hammerspoon or Rex:
//   * a status record owned by the foreground pid names the agent (an owner
//     that is not the foreground program is a leftover and is ignored);
//   * otherwise argv[0] is matched against AGENT_NAMES; behind node/bun
//     (copilot reports no status) Rex's `script` field is matched instead.

const {run} = require("./proc.js")

const REFRESH_S = 3
const LIST_TIMEOUT_S = 10
const REX_BUNDLE_ID = "com.superlogical.rex"
const MSG_MAX = 60

// The CLI is on PATH only inside Rex terminals. The server's own copy comes
// first: it is the version that is running.
function rexCandidates(home) {
    return [
        home + "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex",
        "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex",
        "/Applications/Rex Beta.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex",
    ]
}

const AGENT_NAMES = new Set(["claude", "codex", "grok", "agy", "pi", "opencode", "copilot",
                             "gemini", "cursor-agent", "aider", "amp", "junie"])

// Status `app` names that differ from the command people type.
const APP_KIND = {"claude-code": "claude"}

const STATUS_ICON = {working: "◐", blocked: "❗", done: "✓", idle: "·"}

// Rex encodes an empty Lua table as {}, not [], so every list read goes
// through this.
function list(x) {
    return Array.isArray(x) ? x : []
}

function basename(p) {
    if (!p) return ""
    const m = p.match(/([^/]+)\/?$/)
    return m ? m[1] : p
}

// Counts code points, not UTF-16 units, so a cut never splits a character.
function truncate(s, n) {
    if (!s) return s
    const chars = Array.from(s)
    return chars.length <= n ? s : chars.slice(0, n).join("") + "…"
}

function findRex(candidates, exists) {
    return candidates.find(p => exists(p)) || null
}

function isRuntime(argv0) {
    const c = basename(argv0).replace(/^-/, "")
    return c === "node" || c === "bun"
}

function ownStatus(block) {
    const fg = block.foreground
    let best = null
    for (const r of list(block.status)) {
        const owner = r.owner && r.owner.pid
        if (!(fg && fg.pid && owner) || owner === fg.pid) {
            if (!best || (r.updated_at || "") > (best.updated_at || "")) best = r
        }
    }
    return best
}

function tabName(w) {
    if (!w) return "?"
    if (w.label && !/^Window [0-9a-fA-F]+$/.test(w.label)) return w.label
    return "tab " + w.index
}

function agentsFrom(snapshot) {
    const agents = []
    for (const s of list(snapshot.sessions)) {
        const windows = new Map(list(s.windows).map(w => [w.window_id, w]))
        for (const b of list(s.blocks)) {
            const fg = b.foreground
            const rec = ownStatus(b)
            let kind = null
            if (rec) {
                const app = rec.effective_app || rec.app
                kind = app ? (APP_KIND[app] || app) : null
            }
            if (!kind && fg) {
                // Behind node/bun the agent is the script Rex reports.
                const c = basename(isRuntime(fg.argv0) ? fg.script : fg.argv0)
                    .replace(/^-/, "").replace(/\.[cm]?js$/, "")
                if (AGENT_NAMES.has(c)) kind = c
            }
            if (!kind) continue
            const w = windows.get(b.window_id)
            let where = tabName(w)
            if (b.label && b.label !== "shell" && b.label !== where) where += "/" + b.label
            const msg = rec && rec.msg ? rec.msg : b.title
            agents.push({
                kind, status: rec ? rec.state : null, msg,
                session: s.label || s.session_id, where,
                cwd: fg ? fg.cwd : null, sessionId: s.session_id, blockId: b.block_id,
                windowIndex: w ? w.index : Infinity,
            })
        }
    }
    return agents
}

// focus(sessionId, blockId) is called when a row is clicked; refresh() by the
// Refresh item.
function buildMenu(snapshot, agents, focus, refresh, checkRecovery) {
    let blocked = 0
    const bySession = new Map()
    for (const a of agents) {
        if (a.status === "blocked") blocked++
        if (!bySession.has(a.sessionId)) bySession.set(a.sessionId, [])
        bySession.get(a.sessionId).push(a)
    }

    const items = []
    if (agents.length === 0) items.push({title: "No running agents", disabled: true})

    const sessionsMenu = []
    for (const s of list(snapshot.sessions)) {
        const active = list(s.windows).find(w => w.window_id === s.active_window_id)
        const jumpSession = () => {
            if (active && active.focused_block_id) focus(s.session_id, active.focused_block_id)
        }

        const rows = bySession.get(s.session_id)
        if (rows) {
            rows.sort((x, y) => x.windowIndex !== y.windowIndex
                ? x.windowIndex - y.windowIndex
                : (x.where < y.where ? -1 : x.where > y.where ? 1 : 0))
            if (items.length > 0) items.push({title: "-"})
            items.push({title: s.label || s.session_id, fn: jumpSession})
            for (const a of rows) {
                let label = `   ${STATUS_ICON[a.status] || " "}  ${a.kind} · ${a.where}`
                if (a.msg) label += " — " + truncate(a.msg, MSG_MAX)
                items.push({
                    title: label,
                    tooltip: `${a.cwd || "?"}\n${a.msg || ""}`,
                    fn: () => focus(a.sessionId, a.blockId),
                })
            }
        }

        const tabs = list(s.windows).map(w => ({
            title: `${w.index}  ${tabName(w)}`,
            checked: w.window_id === s.active_window_id,
            fn: () => { if (w.focused_block_id) focus(s.session_id, w.focused_block_id) },
        }))
        sessionsMenu.push({title: s.label || s.session_id, menu: tabs, fn: jumpSession})
    }

    items.push({title: "-"})
    items.push({title: "Sessions", menu: sessionsMenu, disabled: sessionsMenu.length === 0})
    items.push({title: "Check recovery…", fn: checkRecovery})
    items.push({title: "Refresh", fn: () => refresh()})

    const title = agents.length === 0 ? "🤖" : `🤖 ${agents.length}${blocked > 0 ? " ❗" : ""}`
    const tooltip = `${agents.length} agent${agents.length === 1 ? "" : "s"}, ${blocked} waiting on you`
    return {items, title, tooltip}
}

function firstLine(s) {
    const m = (s || "").match(/[^\n]+/)
    return m ? m[0] : "unknown error"
}

function recoveryMessage(result) {
    const text = result.stdout.trim()
    if (!text || (result.code !== 0 && result.code !== 1)) {
        return "Recovery check unavailable. Run reconcile-check.sh in Rex."
    }
    return (result.code === 0 ? "Recovery records" : "Recovery gaps") + "\n" + text
}

// Hammerspoon glue (platform-bound; see hammerspoon/README.md).
function start() {
    const home = hs.fs.homeDirectory()
    const listScript = home + "/.config/rex/scripts/agents-list.lua"
    const focusScript = home + "/.config/rex/scripts/agents-focus.lua"
    const recoveryScript = home + "/.config/rex/scripts/recovery.py"
    const candidates = rexCandidates(home)
    const exists = p => hs.fs.isFile(p)
    const menu = hs.menubar.create()
    let cachedItems = [{title: "Loading…", disabled: true}]
    let busy = false

    const show = (items, title, tooltip) => {
        cachedItems = items
        module.exports.items = items // read from the Console: require("./agents.js").items
        menu.title = title
        menu.setTooltip(tooltip)
    }

    const focus = async (sessionId, blockId) => {
        const rex = findRex(candidates, exists)
        if (!rex) return hs.ui.alert("Rex CLI not found").duration(1.4).show()
        const r = await run(rex, ["--autostart=false", "do", focusScript,
                                  "session_id=" + sessionId, "block_id=" + blockId])
        if (r.code !== 0) {
            hs.ui.alert("Rex: " + firstLine(r.stderr)).duration(3).show()
            console.error("agents: focus failed: " + r.stderr)
            return
        }
        await hs.application.launchOrFocus(REX_BUNDLE_ID)
    }

    // Checking open files and the Codex database belongs off the three-second timer.
    const checkRecovery = async () => {
        const rex = findRex(candidates, exists)
        if (!rex) return hs.ui.alert("Rex CLI not found").duration(1.4).show()
        const result = await run("/usr/bin/env", [
            "PATH=/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin", "/opt/homebrew/bin/uv",
            "run", "--no-project", "--no-python-downloads", "--python", ">=3.11",
            recoveryScript, "--rex", rex,
        ], LIST_TIMEOUT_S)
        hs.ui.alert(recoveryMessage(result)).duration(6).show()
    }

    const refresh = async () => {
        if (busy) return
        const rex = findRex(candidates, exists)
        if (!rex) return show([{title: "Rex is not installed", disabled: true}], "🤖", "Rex CLI not found")
        busy = true
        try {
            // --autostart=false: a menu refresh must never start a Rex server.
            const r = await run(rex, ["--autostart=false", "do", listScript, "--json"], LIST_TIMEOUT_S)
            let snapshot = null
            if (r.code === 0) {
                try { snapshot = JSON.parse(r.stdout) } catch (e) { r.stderr = "bad JSON from rex: " + e.message }
            }
            if (!snapshot) {
                console.error(`agents: list failed (${r.code}): ${r.stderr}`)
                return show([{title: "Rex: " + firstLine(r.stderr), disabled: true}], "🤖", "Rex is not reachable")
            }
            const m = buildMenu(snapshot, agentsFrom(snapshot), focus, refresh, checkRecovery)
            show(m.items, m.title, m.tooltip)
        } catch (e) {
            console.error("agents: refresh failed: " + (e && e.stack ? e.stack : e))
            show([{title: "Agents menu error: " + firstLine(String(e)), disabled: true}], "🤖", "See Hammerspoon Console")
        } finally {
            busy = false
        }
    }

    // macOS doesn't redraw an open NSMenu, so return the cache and refresh
    // behind it; the timer keeps the cache at most one tick stale.
    menu.setMenu(() => {
        refresh()
        return cachedItems
    })

    module.exports.menu = menu
    module.exports.refresh = refresh
    module.exports.timer = hs.timer.doEvery(REFRESH_S, refresh)
    refresh()
}

module.exports = {STATUS_ICON, rexCandidates, findRex, agentsFrom, buildMenu, recoveryMessage, truncate, start}
