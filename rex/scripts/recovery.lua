-- One local snapshot for recovery.py. Rex resume commands and environments
-- can contain credentials, so reduce each record to a verdict here.
local function agent(fg)
    local name = fg.name
    if name == "node" or name == "bun" then
        name = (fg.script or ""):match("[^/]+$") or ""
        name = name:gsub("%.[cm]?js$", "")
    end
    if name and name:match("^grok%-%d") then return "grok" end
    if name == "codex" or name == "claude" or name == "opencode" or name == "grok" then
        return name
    end
end

local function native(report, kind, pid)
    if not report or type(report.records) ~= "table" then return "unknown" end
    for _, rec in ipairs(report.records) do
        if rec.chosen and rec.trusted then
            if rec.program == kind and rec.owner and rec.owner.pid == pid then return "trusted" end
            return "unknown"
        end
    end
    return "none"
end

local panes = {}
assert(rex.call("session.attach_all", {event_scope = "session"}))
for _, s in ipairs(assert(rex.call("session.list")).sessions or {}) do
    local sid = s.session_id
    local listed = assert(rex.call("session.list_blocks", {session_id = sid}))
    for _, b in ipairs(listed.blocks or {}) do
        if b.creator_name == "com.superlogical.terminal" and b.placement == "placed" then
            local function call(method)
                return rex.call("block.method", {session_id = sid, block_id = b.block_id, method = method})
            end
            local proc = assert(call("process"))
            local fg = proc.foreground
            local kind = fg and agent(fg)
            if kind then
                local parent = (proc.ancestors or {})[1]
                panes[#panes + 1] = {
                    session_id = sid, block_id = b.block_id, agent = kind, pid = fg.pid,
                    cwd = fg.cwd, shell_pid = parent and parent.name == "zsh" and parent.pid or nil,
                    native = native(call("program_resume_records"), kind, fg.pid),
                }
            end
        end
    end
end
return {schema_version = 1, panes = panes}
