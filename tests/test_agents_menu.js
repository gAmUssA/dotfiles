// Drives hammerspoon/agents.js's pure functions with snapshots shaped like
// the output of `rex do rex/scripts/agents-list.lua --json` on a live server.
const M = require("../hammerspoon/agents.js")
let count = 0

function check(name, cond) {
    if (!cond) throw new Error("FAIL: " + name)
    count++
}

function status(state, app, pid, msg, at) {
    return {state, app, effective_app: app, msg,
            updated_at: at || "2026-12-05T10:00:00-05:00", owner: {pid}}
}

const snapshot = {schema_version: 1, sessions: [
    {session_id: "session:a", label: "timemytalk", active_window_id: "window:a2",
     windows: [
        {window_id: "window:a1", label: "lead", index: 1, focused_block_id: "block:lead"},
        {window_id: "window:a2", label: "team", index: 2, focused_block_id: "block:dev"},
        {window_id: "window:a3", label: "Window 22034175", index: 3, focused_block_id: "block:sh"},
     ],
     blocks: [
        {block_id: "block:lead", label: "shell", window_id: "window:a1",
         foreground: {pid: 10, argv0: "claude", cwd: "/p/tmm"},
         status: [status("blocked", "claude-code", 10, "approve MCP server?")], title: "TMM"},
        {block_id: "block:dev", label: "shell", window_id: "window:a2",
         foreground: {pid: 11, argv0: "-zsh", cwd: "/p/tmm"}, status: [], title: ""},
        {block_id: "block:arch", label: "architect", window_id: "window:a2",
         foreground: {pid: 12, argv0: "claude", cwd: "/p/tmm"}, status: [], title: ""},
        {block_id: "block:tester", label: "tester", window_id: "window:a2",
         foreground: {pid: 13, argv0: "node", script: "/opt/homebrew/bin/copilot", cwd: "/p/tmm"},
         status: [], title: "Standup Retro - GitHub Copilot"},
        {block_id: "block:sh", label: "shell", window_id: "window:a3",
         // The agent exited; its record outlived it under another pid.
         foreground: {pid: 14, argv0: "-zsh", cwd: "/p/tmm"},
         status: [status("done", "claude-code", 99, "stale")], title: ""},
     ]},
    {session_id: "session:b", label: "nanoclaw", active_window_id: "window:b1",
     windows: [{window_id: "window:b1", label: "codex", index: 1, focused_block_id: "block:codex"}],
     blocks: [
        {block_id: "block:codex", label: "shell", window_id: "window:b1",
         foreground: {pid: 20, argv0: "/opt/homebrew/lib/node_modules/@openai/codex/vendor/bin/codex",
                      cwd: "/p/nanoclaw"},
         status: [status("idle", "codex", 20, null, "2026-12-05T09:00:00-05:00"),
                  status("working", "codex", 20, "fixing CA mount", "2026-12-05T09:05:00-05:00")],
         title: "Fix CA mount | nanoclaw"},
     ]},
    {session_id: "session:c", label: "scratch", active_window_id: "window:c1",
     windows: [{window_id: "window:c1", label: "Window eebadd13", index: 1, focused_block_id: "block:c"}],
     blocks: [{block_id: "block:c", label: "shell", window_id: "window:c1",
               foreground: {pid: 30, argv0: "-zsh"}, status: []}]},
]}

const agents = M.agentsFrom(snapshot)
const byBlock = Object.fromEntries(agents.map(a => [a.blockId, a]))

check("four agents found", agents.length === 4)
check("claude-code status maps to claude", byBlock["block:lead"].kind === "claude")
check("reported state is used", byBlock["block:lead"].status === "blocked")
check("status message is shown", byBlock["block:lead"].msg === "approve MCP server?")
check("plain shell is not an agent", byBlock["block:dev"] === undefined)
check("argv0 match without status", byBlock["block:arch"].kind === "claude"
      && byBlock["block:arch"].status === null)
check("block label joins the tab name", byBlock["block:arch"].where === "team/architect")
check("node script resolves to copilot", byBlock["block:tester"].kind === "copilot")
check("title stands in for a missing message", byBlock["block:tester"].msg === "Standup Retro - GitHub Copilot")
check("record owned by another pid is ignored", byBlock["block:sh"] === undefined)
check("full argv0 path matches codex", byBlock["block:codex"].kind === "codex")
check("newest record wins", byBlock["block:codex"].status === "working"
      && byBlock["block:codex"].msg === "fixing CA mount")

function kindOf(fg) {
    const one = {sessions: [{session_id: "session:x", windows: [],
        blocks: [{block_id: "block:x", window_id: "window:x", foreground: fg, status: []}]}]}
    const found = M.agentsFrom(one)[0]
    return found ? found.kind : null
}
check("node without a script is not an agent", kindOf({pid: 1, argv0: "node"}) === null)
check("bun script with an extension resolves", kindOf({pid: 1, argv0: "bun", script: "/x/opencode.mjs"}) === "opencode")
check("a non-agent node script is not an agent", kindOf({pid: 1, argv0: "node", script: "/x/vite.js"}) === null)
check("login shell dash is stripped, shell is not an agent", kindOf({pid: 1, argv0: "-zsh"}) === null)

// Rex encodes an empty Lua table as {} rather than [] (seen live: status: {}).
const objectLists = {sessions: [
    {session_id: "session:o", label: "o", active_window_id: "window:o", windows: [
        {window_id: "window:o", label: "o", index: 1, focused_block_id: "block:o"}],
     blocks: [{block_id: "block:o", label: "shell", window_id: "window:o",
               foreground: {pid: 5, argv0: "claude"}, status: {}}]},
    {session_id: "session:e", label: "e", windows: {}, blocks: {}},
]}
const fromObjects = M.agentsFrom(objectLists)
check("an empty status object reads as no records", fromObjects.length === 1 && fromObjects[0].kind === "claude")
check("empty windows/blocks objects build a menu", M.buildMenu(objectLists, fromObjects, () => {}, () => {}).title === "🤖 1")
check("an empty sessions object means no agents", M.agentsFrom({sessions: {}}).length === 0)

const focused = []
const focus = (s, b) => focused.push(s + " " + b)
let refreshed = 0
const refresh = () => refreshed++
let audits = 0
const {items, title, tooltip} = M.buildMenu(snapshot, agents, focus, refresh, () => audits++)
check("title counts agents and flags blocked", title === "🤖 4 ❗")
check("tooltip counts waiting agents", tooltip === "4 agents, 1 waiting on you")

const find = (list, text) => list.find(it => it.title && it.title.includes(text))

const header = find(items, "timemytalk")
check("session header present", header && header.fn)
header.fn()
check("session header focuses the active window's pane", focused.at(-1) === "session:a block:dev")

const leadRow = find(items, "claude · lead")
check("agent row shows icon and message", leadRow && leadRow.title.includes("❗")
      && leadRow.title.includes("approve MCP server?"))
leadRow.fn()
check("agent row focuses its pane", focused.at(-1) === "session:a block:lead")

const order = items.filter(it => it.title.startsWith("   ")).map(it => it.title.split(" — ")[0].trim())
check("rows sort by tab index, then place", order.slice(0, 3).join("|")
      === "❗  claude · lead|claude · team/architect|copilot · team/tester")

check("sessions without agents get no header", find(items, "scratch") === undefined)
const sessions = find(items, "Sessions")
check("Sessions submenu lists every session", sessions && sessions.menu.length === 3)
const tabs = sessions.menu[0].menu
check("generated tab label shows its index", tabs[2].title === "3  tab 3")
check("active tab is checked", tabs[1].checked && !tabs[0].checked)
tabs[0].fn()
check("tab entry focuses that tab's pane", focused.at(-1) === "session:a block:lead")
find(items, "Refresh").fn()
check("Refresh item refreshes", refreshed === 1)
check("regular refresh does not scan transcripts", audits === 0)
find(items, "Check recovery").fn()
check("recovery can be checked on demand", audits === 1)
check("coverage shows totals", M.recoveryMessage({code: 0, stdout: "Claude 1/1\nCodex 2/2\n"})
    === "Recovery records\nClaude 1/1\nCodex 2/2")
check("gaps include actionable counts", M.recoveryMessage({code: 1, stdout: "Codex 1/2 — 1 missing\n"})
    === "Recovery gaps\nCodex 1/2 — 1 missing")
for (const result of [{code: -1, stdout: ""}, {code: 2, stdout: "partial"}, {code: 0, stdout: ""}]) {
    check("failed recovery check is unknown", M.recoveryMessage(result).includes("unavailable"))
}

const long = [{kind: "claude", status: "working", sessionId: "session:a", blockId: "block:lead",
               where: "lead", windowIndex: 1, msg: "é".repeat(30) + "🙂".repeat(50)}]
const row = find(M.buildMenu(snapshot, long, focus, refresh).items, "claude · lead")
const shown = row.title.split(" — ")[1]
check("long message is cut at 60 characters, never inside a surrogate pair",
      Array.from(shown).length === 61 && shown.endsWith("🙂…"))

const empty = M.buildMenu({sessions: []}, [], focus, refresh)
check("no agents shows a placeholder", empty.items[0].title === "No running agents" && empty.title === "🤖")
check("empty Sessions submenu is disabled", find(empty.items, "Sessions").disabled)

const candidates = M.rexCandidates("/Users/someone")
check("server copy comes first", candidates[0].startsWith("/Users/someone/Library/Application Support/"))
check("findRex falls through to the first installed copy",
      M.findRex(candidates, p => p === candidates[2]) === candidates[2])
check("findRex returns null when Rex is missing", M.findRex(candidates, () => false) === null)

console.log(`PASS: ${count} agents menu checks`)
