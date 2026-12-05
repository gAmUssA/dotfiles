-- Bring one block to the front in the Rex app on this Mac, for the
-- Hammerspoon agents menu (hammerspoon/agents.lua):
--
--   rex do ~/.config/rex/scripts/agents-focus.lua session_id=S block_id=B
--
-- session.focus_block makes the block's window active inside its session;
-- the app still shows whichever session it had, so session.select switches
-- it. That second step is a client action and needs Rex's Remote Control.
-- Raising the app window itself is left to the caller.

local sid, bid = rex.args.session_id, rex.args.block_id
if not (sid and bid) then
    error("usage: rex do agents-focus.lua session_id=SESSION block_id=BLOCK", 0)
end

-- error(msg, 0): the Hammerspoon alert shows msg without a file:line prefix.
local function must(what, res, err)
    if res == nil and err ~= nil then error(what .. ": " .. tostring(err), 0) end
    return res
end

must("session is gone; refresh the menu", rex.call("session.attach", {session_id = sid}))
must("pane is gone; refresh the menu",
     rex.call("session.focus_block", {session_id = sid, block_id = bid}))

local app
for _, c in ipairs(assert(rex.call("client.list")).clients or {}) do
    local info, who = c.info or {}, c.principal or {}
    if info.kind == "app" and info.platform == "macos" and who.transport == "unix"
        and c.connection_state == "connected" then
        app = c
        break
    end
end
if not app then
    error("no Rex app is connected on this Mac: open Rex, then try again", 0)
end

local view = must("cannot read the session", rex.call("session.view", {session_id = sid}))
must("Rex app refused (is its Remote Control setting on?)", rex.call("client.perform", {
    client_id = app.client_id, action = "session.select", session_id = sid,
    args = {session_id = sid, window_id = view.active_window_id},
}))
return {client_id = app.client_id, session_id = sid, window_id = view.active_window_id}
