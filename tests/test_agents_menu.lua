-- Drives hammerspoon/agents.lua's pure functions with snapshots shaped like
-- the output of `rex do rex/scripts/agents-list.lua --json` on a live server.
local M = dofile("hammerspoon/agents.lua")
local count = 0

local function check(name, cond)
    if not cond then error("FAIL: " .. name, 2) end
    count = count + 1
end

local function status(state, app, pid, msg, at)
    return {state = state, app = app, effective_app = app, msg = msg,
            updated_at = at or "2026-12-05T10:00:00-05:00", owner = {pid = pid}}
end

local snapshot = {schema_version = 1, sessions = {
    {session_id = "session:a", label = "timemytalk", active_window_id = "window:a2",
     windows = {
        {window_id = "window:a1", label = "lead", index = 1, focused_block_id = "block:lead"},
        {window_id = "window:a2", label = "team", index = 2, focused_block_id = "block:dev"},
        {window_id = "window:a3", label = "Window 22034175", index = 3, focused_block_id = "block:sh"},
     },
     blocks = {
        {block_id = "block:lead", label = "shell", window_id = "window:a1",
         foreground = {pid = 10, argv0 = "claude", cwd = "/p/tmm"},
         status = {status("blocked", "claude-code", 10, "approve MCP server?")}, title = "TMM"},
        {block_id = "block:dev", label = "shell", window_id = "window:a2",
         foreground = {pid = 11, argv0 = "-zsh", cwd = "/p/tmm"}, status = {}, title = ""},
        {block_id = "block:arch", label = "architect", window_id = "window:a2",
         foreground = {pid = 12, argv0 = "claude", cwd = "/p/tmm"}, status = {}, title = ""},
        {block_id = "block:tester", label = "tester", window_id = "window:a2",
         foreground = {pid = 13, argv0 = "node", script = "/opt/homebrew/bin/copilot", cwd = "/p/tmm"},
         status = {},
         title = "Standup Retro - GitHub Copilot"},
        {block_id = "block:sh", label = "shell", window_id = "window:a3",
         -- The agent exited; its record outlived it under another pid.
         foreground = {pid = 14, argv0 = "-zsh", cwd = "/p/tmm"},
         status = {status("done", "claude-code", 99, "stale")}, title = ""},
     }},
    {session_id = "session:b", label = "nanoclaw", active_window_id = "window:b1",
     windows = {{window_id = "window:b1", label = "codex", index = 1, focused_block_id = "block:codex"}},
     blocks = {
        {block_id = "block:codex", label = "shell", window_id = "window:b1",
         foreground = {pid = 20, argv0 = "/opt/homebrew/lib/node_modules/@openai/codex/vendor/bin/codex",
                       cwd = "/p/nanoclaw"},
         status = {status("idle", "codex", 20, nil, "2026-12-05T09:00:00-05:00"),
                   status("working", "codex", 20, "fixing CA mount", "2026-12-05T09:05:00-05:00")},
         title = "Fix CA mount | nanoclaw"},
     }},
    {session_id = "session:c", label = "scratch", active_window_id = "window:c1",
     windows = {{window_id = "window:c1", label = "Window eebadd13", index = 1, focused_block_id = "block:c"}},
     blocks = {{block_id = "block:c", label = "shell", window_id = "window:c1",
                foreground = {pid = 30, argv0 = "-zsh"}, status = {}}}},
}}

local agents = M.agentsFrom(snapshot)
local byBlock = {}
for _, a in ipairs(agents) do byBlock[a.blockId] = a end

check("four agents found", #agents == 4)
check("claude-code status maps to claude", byBlock["block:lead"].kind == "claude")
check("reported state is used", byBlock["block:lead"].status == "blocked")
check("status message is shown", byBlock["block:lead"].msg == "approve MCP server?")
check("plain shell is not an agent", byBlock["block:dev"] == nil)
check("argv0 match without status", byBlock["block:arch"].kind == "claude"
      and byBlock["block:arch"].status == nil)
check("block label joins the tab name", byBlock["block:arch"].where == "team/architect")
check("node script resolves to copilot", byBlock["block:tester"].kind == "copilot")
check("title stands in for a missing message", byBlock["block:tester"].msg == "Standup Retro - GitHub Copilot")
check("record owned by another pid is ignored", byBlock["block:sh"] == nil)
check("full argv0 path matches codex", byBlock["block:codex"].kind == "codex")
check("newest record wins", byBlock["block:codex"].status == "working"
      and byBlock["block:codex"].msg == "fixing CA mount")

local function kindOf(fg)
    local one = {sessions = {{session_id = "session:x", windows = {},
        blocks = {{block_id = "block:x", window_id = "window:x", foreground = fg, status = {}}}}}}
    local found = M.agentsFrom(one)[1]
    return found and found.kind
end
check("node without a script is not an agent", kindOf({pid = 1, argv0 = "node"}) == nil)
check("bun script with an extension resolves", kindOf({pid = 1, argv0 = "bun", script = "/x/opencode.mjs"}) == "opencode")
check("a non-agent node script is not an agent", kindOf({pid = 1, argv0 = "node", script = "/x/vite.js"}) == nil)
check("login shell dash is stripped, shell is not an agent", kindOf({pid = 1, argv0 = "-zsh"}) == nil)

local focused = {}
local function focus(s, b) focused[#focused + 1] = s .. " " .. b end
local items, title, tooltip = M.buildMenu(snapshot, agents, focus)
check("title counts agents and flags blocked", title == "🤖 4 ❗")
check("tooltip counts waiting agents", tooltip == "4 agents, 1 waiting on you")

local function find(list, pattern)
    for _, it in ipairs(list) do
        if it.title and it.title:find(pattern, 1, true) then return it end
    end
end

local header = find(items, "timemytalk")
check("session header present", header and header.fn)
header.fn()
check("session header focuses the active window's pane", focused[#focused] == "session:a block:dev")

local leadRow = find(items, "claude · lead")
check("agent row shows icon and message", leadRow and leadRow.title:find("❗", 1, true)
      and leadRow.title:find("approve MCP server?", 1, true))
leadRow.fn()
check("agent row focuses its pane", focused[#focused] == "session:a block:lead")

check("sessions without agents get no header", find(items, "scratch") == nil)
local sessions = find(items, "Sessions")
check("Sessions submenu lists every session", sessions and #sessions.menu == 3)
local tabs = sessions.menu[1].menu
check("generated tab label shows its index", tabs[3].title == "3  tab 3")
check("active tab is checked", tabs[2].checked and not tabs[1].checked)
tabs[1].fn()
check("tab entry focuses that tab's pane", focused[#focused] == "session:a block:lead")

local long = {{kind = "claude", status = "working", sessionId = "session:a", blockId = "block:lead",
               where = "lead", windowIndex = 1, msg = string.rep("é", 80)}}
local longItems = M.buildMenu(snapshot, long, focus)
local row = find(longItems, "claude · lead")
check("long message is truncated on a character boundary",
      utf8.len(row.title) and row.title:sub(-3) == "…")

local emptyItems, emptyTitle = M.buildMenu({sessions = {}}, {}, focus)
check("no agents shows a placeholder", emptyItems[1].title == "No running agents" and emptyTitle == "🤖")
check("empty Sessions submenu is disabled", find(emptyItems, "Sessions").disabled)

local seen = {}
local function exists(p) seen[#seen + 1] = p; return p == M.REX_CANDIDATES[3] end
check("findRex falls through to the first installed copy", M.findRex(exists) == M.REX_CANDIDATES[3])
check("findRex returns nil when Rex is missing", M.findRex(function() return false end) == nil)

print("PASS: " .. count .. " agents menu checks")
