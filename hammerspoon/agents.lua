-- Menu bar: every coding agent (claude, codex, grok, agy, pi, …) running in a
-- Rex pane, grouped by session. Click an agent to jump to its pane, a session
-- header to jump to that session, or pick any tab under "Sessions".
--
-- Data comes from one `rex do rex/scripts/agents-list.lua` call per refresh,
-- which returns every terminal block with its foreground process and the
-- status the agent reports itself (OSC 7501: working, blocked, done, idle).
-- That replaces the tmux module's `ps` + ppid walk, and status is the agent's
-- own word rather than a guess. Clicking runs rex/scripts/agents-focus.lua,
-- which needs Rex's Remote Control, then raises the Rex app.
--
-- Which block counts as an agent is decided here, in pure functions the test
-- (tests/test_agents_menu.sh) drives without Hammerspoon or a Rex server:
--   * a status record owned by the foreground pid names the agent (an owner
--     that is not the foreground program is a leftover and is ignored);
--   * otherwise argv[0] is matched against AGENT_NAMES; behind node/bun
--     (copilot reports no status) Rex's `script` field is matched instead.
--
-- hs.task gotchas kept from claude_sessions.lua:
--   * a nil callback gets the task garbage-collected before it runs;
--   * output over ~64 KB is dropped without a streamCallback, so stdout is
--     accumulated through one.

local M = {}

local REFRESH_S = 3
local HOME = os.getenv("HOME") or ""
local LIST_SCRIPT = HOME .. "/.config/rex/scripts/agents-list.lua"
local FOCUS_SCRIPT = HOME .. "/.config/rex/scripts/agents-focus.lua"
local REX_BUNDLE_ID = "com.superlogical.rex"
local MSG_MAX = 60

-- The CLI is on PATH only inside Rex terminals. The server's own copy comes
-- first: it is the version that is running.
M.REX_CANDIDATES = {
    HOME .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex",
    "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex",
    "/Applications/Rex Beta.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex",
}

local AGENT_NAMES = {}
for _, n in ipairs({"claude", "codex", "grok", "agy", "pi", "opencode", "copilot",
                    "gemini", "cursor-agent", "aider", "amp", "junie"}) do
    AGENT_NAMES[n] = true
end

-- Status `app` names that differ from the command people type.
local APP_KIND = {["claude-code"] = "claude"}

M.STATUS_ICON = {working = "◐", blocked = "❗", done = "✓", idle = "·"}

------------------------------------------------------------------------------
-- pure: snapshot -> agents -> menu
------------------------------------------------------------------------------

local function basename(p)
    if not p or p == "" then return "" end
    return p:match("([^/]+)/?$") or p
end

local function truncate(s, n)
    if not s or utf8.len(s) == nil or utf8.len(s) <= n then return s end
    return s:sub(1, utf8.offset(s, n) - 1) .. "…"
end

function M.findRex(exists)
    for _, p in ipairs(M.REX_CANDIDATES) do
        if exists(p) then return p end
    end
end

local function isRuntime(argv0)
    local c = basename(argv0):gsub("^%-", "")
    return c == "node" or c == "bun"
end

local function ownStatus(block)
    local fg, best = block.foreground, nil
    for _, r in ipairs(block.status or {}) do
        local owner = r.owner and r.owner.pid
        if not (fg and fg.pid and owner) or owner == fg.pid then
            if not best or (r.updated_at or "") > (best.updated_at or "") then best = r end
        end
    end
    return best
end

local function tabName(w)
    if not w then return "?" end
    if w.label and w.label ~= "" and not w.label:match("^Window %x+$") then return w.label end
    return "tab " .. tostring(w.index)
end

function M.agentsFrom(snapshot)
    local agents = {}
    for _, s in ipairs(snapshot.sessions or {}) do
        local windows = {}
        for _, w in ipairs(s.windows or {}) do windows[w.window_id] = w end
        for _, b in ipairs(s.blocks or {}) do
            local fg, rec = b.foreground, ownStatus(b)
            local kind
            if rec then
                local app = rec.effective_app or rec.app
                kind = app and (APP_KIND[app] or app)
            end
            if not kind and fg then
                -- Behind node/bun the agent is the script Rex reports.
                local c = basename(isRuntime(fg.argv0) and fg.script or fg.argv0)
                c = c:gsub("^%-", ""):gsub("%.[cm]?js$", "")
                if AGENT_NAMES[c] then kind = c end
            end
            if kind then
                local w = windows[b.window_id]
                local where = tabName(w)
                if b.label and b.label ~= "" and b.label ~= "shell" and b.label ~= where then
                    where = where .. "/" .. b.label
                end
                local msg = rec and rec.msg
                if not msg or msg == "" then msg = b.title end
                agents[#agents + 1] = {
                    kind = kind, status = rec and rec.state, msg = msg,
                    session = s.label or s.session_id, where = where,
                    cwd = fg and fg.cwd, sessionId = s.session_id, blockId = b.block_id,
                    windowIndex = w and w.index or math.huge,
                }
            end
        end
    end
    return agents
end

-- focus(sessionId, blockId) is called when a row is clicked.
function M.buildMenu(snapshot, agents, focus)
    local blocked, bySession = 0, {}
    for _, a in ipairs(agents) do
        if a.status == "blocked" then blocked = blocked + 1 end
        bySession[a.sessionId] = bySession[a.sessionId] or {}
        table.insert(bySession[a.sessionId], a)
    end

    local items = {}
    if #agents == 0 then
        items[#items + 1] = {title = "No running agents", disabled = true}
    end

    local sessionsMenu = {}
    for _, s in ipairs(snapshot.sessions or {}) do
        local active
        for _, w in ipairs(s.windows or {}) do
            if w.window_id == s.active_window_id then active = w end
        end
        local function jumpSession()
            if active and active.focused_block_id then focus(s.session_id, active.focused_block_id) end
        end

        local list = bySession[s.session_id]
        if list then
            table.sort(list, function(x, y)
                if x.windowIndex ~= y.windowIndex then return x.windowIndex < y.windowIndex end
                return x.where < y.where
            end)
            if #items > 0 then items[#items + 1] = {title = "-"} end
            items[#items + 1] = {title = s.label or s.session_id, fn = jumpSession}
            for _, a in ipairs(list) do
                local label = ("   %s  %s · %s"):format(M.STATUS_ICON[a.status] or " ", a.kind, a.where)
                if a.msg and a.msg ~= "" then label = label .. " — " .. truncate(a.msg, MSG_MAX) end
                items[#items + 1] = {
                    title = label,
                    tooltip = ("%s\n%s"):format(a.cwd or "?", a.msg or ""),
                    fn = function() focus(a.sessionId, a.blockId) end,
                }
            end
        end

        local tabs = {}
        for _, w in ipairs(s.windows or {}) do
            tabs[#tabs + 1] = {
                title = ("%d  %s"):format(w.index, tabName(w)),
                checked = w.window_id == s.active_window_id,
                fn = function()
                    if w.focused_block_id then focus(s.session_id, w.focused_block_id) end
                end,
            }
        end
        sessionsMenu[#sessionsMenu + 1] = {title = s.label or s.session_id, menu = tabs, fn = jumpSession}
    end

    items[#items + 1] = {title = "-"}
    items[#items + 1] = {title = "Sessions", menu = sessionsMenu, disabled = #sessionsMenu == 0}
    items[#items + 1] = {title = "Refresh", fn = function() M.refresh() end}

    local title = #agents == 0 and "🤖" or ("🤖 " .. #agents .. (blocked > 0 and " ❗" or ""))
    local tooltip = ("%d agent%s, %d waiting on you"):format(#agents, #agents == 1 and "" or "s", blocked)
    return items, title, tooltip
end

------------------------------------------------------------------------------
-- Hammerspoon glue (platform-bound; see hammerspoon/README.md)
------------------------------------------------------------------------------

local function run(bin, args, callback)
    local out, err = {}, {}
    -- With a streamCallback, hs.task may still hand the last chunk to the
    -- termination callback instead, so append what that one receives.
    local task = hs.task.new(bin, function(code, o, e)
        if o then out[#out + 1] = o end
        if e then err[#err + 1] = e end
        callback(code, table.concat(out), table.concat(err))
    end, function(_, o, e)
        if o then out[#out + 1] = o end
        if e then err[#err + 1] = e end
        return true
    end, args)
    if not (task and task:start()) then callback(-1, "", "could not start " .. bin) end
end

local function firstLine(s)
    return (s or ""):match("[^\n]+") or "unknown error"
end

function M.start()
    local menu = hs.menubar.new()
    local cachedItems = {{title = "Loading…", disabled = true}}
    local busy = false

    local function exists(p) return hs.fs.attributes(p, "mode") == "file" end

    local function show(items, title, tooltip)
        cachedItems = items
        M.items = items -- read from the Console: hs.inspect(package.loaded.agents.items)
        menu:setTitle(title)
        menu:setTooltip(tooltip)
    end

    local function focus(sessionId, blockId)
        local rex = M.findRex(exists)
        if not rex then return hs.alert.show("Rex CLI not found", 1.4) end
        run(rex, {"--autostart=false", "do", FOCUS_SCRIPT,
                  "session_id=" .. sessionId, "block_id=" .. blockId}, function(code, _, err)
            if code ~= 0 then
                hs.alert.show("Rex: " .. firstLine(err), 3)
                print("agents: focus failed: " .. err)
                return
            end
            hs.application.launchOrFocusByBundleID(REX_BUNDLE_ID)
        end)
    end

    function M.refresh()
        if busy then return end
        local rex = M.findRex(exists)
        if not rex then
            return show({{title = "Rex is not installed", disabled = true}}, "🤖", "Rex CLI not found")
        end
        busy = true
        -- --autostart=false: a menu refresh must never start a Rex server.
        run(rex, {"--autostart=false", "do", LIST_SCRIPT, "--json"}, function(code, out, err)
            local snapshot = code == 0 and hs.json.decode(out) or nil
            if not snapshot then
                busy = false
                print("agents: list failed (" .. code .. "): " .. err)
                return show({{title = "Rex: " .. firstLine(err), disabled = true}}, "🤖", "Rex is not reachable")
            end
            busy = false
            show(M.buildMenu(snapshot, M.agentsFrom(snapshot), focus))
        end)
    end

    -- macOS doesn't redraw an open NSMenu, so return the cache and refresh
    -- behind it; the timer keeps the cache at most one tick stale.
    menu:setMenu(function()
        M.refresh()
        return cachedItems
    end)

    M.menu = menu
    M.refresh()
    M.timer = hs.timer.doEvery(REFRESH_S, function() M.refresh() end)
end

if hs then M.start() end
return M
