-- Exercise the real bindings with the Rex API replaced at the app boundary.
local bindings, actions = {}, {}
local window = { window_id = "tab-1", label = "Work", layers = {} }
local view = { active_window_id = window.window_id, windows = { window } }
local source = { block_id = "base", label = "shell" }
local ctx = { block_id = source.block_id, session_id = "session", client_id = "mac" }
local cwd = "file://host/a%20b/project"
local opened, restored, choices = {}, {}, nil

rex = {
  action = function(a) actions[a.name] = a.run end,
  bind = function(key, name, args) bindings[key] = { name = name, args = args or {} } end,
  block = { call = function(_, method)
    if method == "pwd" then return { pwd = cwd } end
    assert(method == "process")
    return { foreground = { cwd = "/fallback" } }
  end },
  layout = { block = function(b) return { block = b } end },
  session = {
    view = function() return view end,
    new_layer = function(spec)
      local b = spec.layout.block
      b.block_id = "b" .. (#opened + 1)
      local layer = { layer_id = "l" .. (#opened + 1), kind = "floating", blocks = { b } }
      window.layers[#window.layers + 1] = layer
      opened[#opened + 1] = spec
      return layer
    end,
    set_layer_state = function(change)
      for _, l in ipairs(window.layers) do
        if l.layer_id == change.layer_id then
          l.state = change.state
          return true
        end
      end
      return nil, "unknown layer"
    end,
    focus_block = function(target)
      restored[#restored + 1] = target.block_id
      return true
    end,
  },
  ui = { pick = function(prompt)
    choices = prompt.items
    return choices[1].id
  end },
}

package.path = "rex/?.lua;" .. package.path
-- The optional, machine-local Trellis setup isn't part of the popup tests.
package.preload.trellis = function() return { setup = function() end } end
dofile("rex/init.lua")

local function press(key, id)
  local binding = assert(bindings["ctrl+space>" .. key], "missing key " .. key)
  ctx.block_id = id or source.block_id
  return assert(actions[binding.name], binding.name)(ctx, binding.args)
end

assert(bindings["ctrl+space>s"].name == "session.switch")
assert(bindings["ctrl+space>t"].name == "pane.rename")
assert(bindings["ctrl+space>ctrl+u"].name == "pane.resize")
assert(bindings["cmd+k"].name == "com.superlogical.terminal.clear")
assert(bindings["shift+cmd+k"].name == "session.switch")
window.layers[1] = { kind = "tiled", blocks = { source } }

local shell = press("enter")
assert(shell.blocks[1].label == "Shell · /a b/project")
assert(shell.blocks[1].options.cwd == "/a b/project")
assert(opened[1].focus)
cwd = "/elsewhere"
press("enter", shell.blocks[1].block_id)
assert(shell.state == "minimized" and #opened == 1)
cwd = "/a b/project"
press("enter")
assert(restored[1] == shell.blocks[1].block_id and #opened == 1)

cwd = "/other/project"
local other = press("enter")
assert(other.blocks[1].label == "Shell · /other/project")
local claude = press("y")
local git = press("g")
assert(claude.blocks[1].options.command[3] == "claude --continue || claude")
assert(git.blocks[1].options.command[3] == "lazygit")
assert(opened[4].bounds[3] == 0.9)
press("y", claude.blocks[1].block_id)
press("g", git.blocks[1].block_id)
assert(claude.state == "minimized" and git.state == "minimized")
press("g")
press("y")
assert(#opened == 4 and restored[2] == git.blocks[1].block_id and restored[3] == claude.blocks[1].block_id)
actions.restore_popup(ctx)
assert(#choices == 3 and restored[4] == shell.blocks[1].block_id)
local a, b = press("a"), press("a")
assert(a ~= b and a.blocks[1].options.command[3]:find("ask-picker.zsh", 1, true))
print("PASS: independent shell, Claude and Lazygit toggles, restore menu and one-shot AI picker")

cwd = nil
local fallback = press("enter")
assert(fallback.blocks[1].options.cwd == "/fallback")
cwd = "/raw/path%20name"
assert(press("enter").blocks[1].options.cwd == cwd)
local long = "/" .. string.rep("長", 70)
cwd = "/a" .. long
local first = press("enter").blocks[1].label
cwd = "/b" .. long
local second = press("enter").blocks[1].label
assert(#first <= 128 and #second <= 128 and first ~= second)
if utf8 then assert(utf8.len(first) and utf8.len(second)) end
print("PASS: process fallback, literal percent and distinct long Unicode paths")

local sesh = press("o").blocks[1].options
assert(table.concat(sesh.command, " ") == "sesh picker --icons --preview")
assert(sesh.env.SESH_REX_CLIENT == "mac")
local url = press("u", "requested").blocks[1].options
assert(url.command[#url.command] == "requested" and opened[#opened].focus == false)
print("PASS: Sesh receives the initiating client and the link picker keeps its source pane")
