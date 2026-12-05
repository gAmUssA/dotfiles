-- Snapshot of every terminal block on this Rex server, for the Hammerspoon
-- agents menu (hammerspoon/agents.lua):
--
--   rex do ~/.config/rex/scripts/agents-list.lua --json
--
-- One server round trip replaces the tmux module's three `ps` walks. Deciding
-- which block holds an agent is left to the caller, which can be tested
-- without a server; this script only reads.
--
-- A block can vanish between list_blocks and the calls on it, so per-block
-- failures leave that field out instead of failing the whole snapshot.

local TERMINAL = "com.superlogical.terminal"

assert(rex.call("session.attach_all", {event_scope = "session"}))

local function call(sid, bid, method)
    local res = rex.call("block.method", {session_id = sid, block_id = bid, method = method})
    return res
end

local sessions = {}
for _, s in ipairs(assert(rex.call("session.list")).sessions or {}) do
    local view = rex.call("session.view", {session_id = s.session_id})
    local listed = rex.call("session.list_blocks", {session_id = s.session_id})
    if view and listed then
        local windows = {}
        for i, w in ipairs(view.windows or {}) do
            windows[#windows + 1] = {window_id = w.window_id, label = w.label, index = i,
                                     focused_block_id = w.focused_block_id}
        end
        local blocks = {}
        for _, b in ipairs(listed.blocks or {}) do
            if b.creator_name == TERMINAL and b.placement == "placed" then
                local proc = call(s.session_id, b.block_id, "process") or {}
                local status = call(s.session_id, b.block_id, "program_status") or {}
                local title = call(s.session_id, b.block_id, "title") or {}
                blocks[#blocks + 1] = {
                    block_id = b.block_id, label = b.label, window_id = b.window_id,
                    foreground = proc.foreground, status = status.records,
                    title = title.title,
                }
            end
        end
        sessions[#sessions + 1] = {session_id = s.session_id, label = s.label,
            active_window_id = view.active_window_id, windows = windows, blocks = blocks}
    end
end
return {schema_version = 1, sessions = sessions}
