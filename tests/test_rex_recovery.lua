-- Exercise session targeting with a simulated Rex server.
local procs = {
    a = {name = "codex", pid = 12, cwd = "/work"},
    b = {name = "claude", pid = 24, cwd = "/work"},
    c = {name = "grok-1.0-test", pid = 36, cwd = "/work"},
    d = {name = "node", script = "/bin/opencode.js", pid = 48, cwd = "/work"},
    e = {name = "zsh", pid = 60},
}
local records = {
    a = {},
    b = {{chosen = true, trusted = true, program = "claude", owner = {pid = 24},
          command = {"claude", "PRIVATE"}, env = {HIDDEN = true}}},
    c = {{chosen = true, trusted = false, program = "grok", owner = {pid = 36}}},
    d = {{chosen = true, trusted = true, program = "opencode", owner = {pid = 47}}},
}
local function call(method, args)
    if method == "session.attach_all" then return {} end
    if method == "session.list" then
        return {sessions = {{session_id = "one"}, {session_id = "two"}}}
    end
    local sid = args.session_id
    assert(sid == "one" or sid == "two")
    if method == "session.list_blocks" then
        local blocks = {}
        for _, id in ipairs(sid == "one" and {"a", "c"} or {"b", "d", "e"}) do
            blocks[#blocks + 1] = {creator_name = "com.superlogical.terminal",
                                  placement = "placed", block_id = id}
        end
        return {blocks = blocks}
    end
    local b = args.block_id
    assert(method == "block.method")
    assert(sid == ((b == "a" or b == "c") and "one" or "two"))
    if args.method == "process" then
        return {foreground = procs[b], ancestors = {{name = "zsh", pid = 8}}}
    end
    assert(args.method == "program_resume_records" and b ~= "e")
    if not records[b] then return nil, "unsupported" end
    return {records = records[b]}
end
rex = {call = call}
local function collect()
    local data = dofile("rex/scripts/recovery.lua")
    assert(data.schema_version == 1 and #data.panes == 4)
    local byID = {}
    for _, p in ipairs(data.panes) do
        assert(not p.command and not p.env and not p.records)
        byID[p.block_id] = p
    end
    return byID
end
local panes = collect()
assert(panes.a.agent == "codex" and panes.a.native == "none" and panes.a.shell_pid == 8)
assert(panes.b.agent == "claude" and panes.b.native == "trusted")
assert(panes.c.agent == "grok" and panes.c.native == "none")
assert(panes.d.agent == "opencode" and panes.d.native == "unknown")
records.a = nil
assert(collect().a.native == "unknown")
print("PASS: recovery checks the owning session and PID and excludes command data")
