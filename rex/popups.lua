-- Floating panes belong to a Rex session. The layer itself keeps the process
-- and its label alive across config reloads and client disconnects.
local terminal = "com.superlogical.terminal"

local function pane_cwd(id)
  local r = id and rex.block.call(terminal, "pwd", { block_id = id })
  if r and r.pwd and r.pwd ~= "" then
    if not r.pwd:match("^file://") then return r.pwd end
    local path = r.pwd:gsub("^file://[^/]*", "")
    return (path:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
  end
  local p = id and rex.block.call(terminal, "process", { block_id = id })
  if p then
    return (p.foreground and p.foreground.cwd) or (p.child and p.child.cwd) or p.home
  end
end

local function open(ctx, size, label, options, focus)
  local margin = (1 - size) / 2
  local layer, err = rex.session.new_layer{
    session_id = ctx.session_id, bounds = { margin, margin, size, size },
    focus = focus, layout = rex.layout.block{
      flavor = terminal .. ".shell", label = label, options = options,
    },
  }
  if err then error(err, 0) end
  return layer
end

-- A basename alone collides across checkouts. Keep the full directory unless
-- it would overflow Rex's 128-character label limit or contains control bytes.
local function project_label(prefix, cwd)
  local home = os.getenv("HOME")
  local path = cwd
  if home and cwd:sub(1, #home + 1) == home .. "/" then path = "~" .. cwd:sub(#home + 1) end
  if #prefix + #path <= 128 and not path:find("%c") and not path:find("%s$") then
    return prefix .. path
  end
  local hash = 5381
  for i = 1, #cwd do hash = (hash * 33 + cwd:byte(i)) % 4294967296 end
  local tail = path:sub(-88):gsub("^[\128-\191]+", ""):gsub("%c", " ")
  return prefix .. "…" .. tail .. string.format(" [%08x]", hash)
end

local function toggle(ctx, prefix, label)
  local view = assert(rex.session.view{ session_id = ctx.session_id })
  local found
  for _, window in ipairs(view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      if layer.kind == "floating" then
        for _, block in ipairs(layer.blocks or {}) do
          -- The shell may have changed directories since it was opened.
          if block.block_id == ctx.block_id and block.label:sub(1, #prefix) == prefix then
            assert(rex.session.set_layer_state{
              session_id = ctx.session_id, layer_id = layer.layer_id, state = "minimized",
            })
            return true
          end
          if block.label == label then found = block.block_id end
        end
      end
    end
  end
  if not found then return false end
  -- Focusing also restores the layer and selects its tab.
  assert(rex.session.focus_block{ session_id = ctx.session_id, block_id = found })
  return true
end

rex.action{
  name = "popup",
  title = "Open Floating Pane Here",
  description = "Run a program here. A named toggle reuses its pane in this directory.",
  args = { command = "string?", size = "number?", toggle = "string?" },
  run = function(ctx, args)
    local options = { cwd = pane_cwd(ctx.block_id) }
    local label
    if args.toggle then
      if not options.cwd then error("Focus a terminal with a working directory first", 0) end
      local prefix = args.toggle .. " · "
      label = project_label(prefix, options.cwd)
      if toggle(ctx, prefix, label) then return end
    end
    if args.command and args.command ~= "" then
      options.command = { "/bin/zsh", "-lic", args.command }
    end
    return open(ctx, args.size or 0.8, label, options, true)
  end,
}

rex.action{
  name = "restore_popup",
  title = "Restore Minimized Pane…",
  run = function(ctx)
    local view = assert(rex.session.view{ session_id = ctx.session_id })
    local items = {}
    for _, window in ipairs(view.windows or {}) do
      for _, layer in ipairs(window.layers or {}) do
        if layer.state == "minimized" then
          for _, block in ipairs(layer.blocks or {}) do
            table.insert(items, { id = block.block_id, title = block.label, subtitle = window.label })
          end
        end
      end
    end
    if #items == 0 then error("No minimized panes in this session", 0) end
    local id, why = rex.ui.pick{ title = "Restore Minimized Pane", items = items }
    if id then
      assert(rex.session.focus_block{ session_id = ctx.session_id, block_id = id })
    elseif why ~= "cancelled" then
      error("Cannot show minimized panes (" .. tostring(why) .. ")", 0)
    end
  end,
}

rex.action{
  name = "sesh_picker",
  title = "Switch Session with Sesh",
  run = function(ctx)
    return open(ctx, 0.8, "Sesh", {
      cwd = pane_cwd(ctx.block_id),
      command = { "sesh", "picker", "--icons", "--preview" },
      env = { SESH_REX_CLIENT = ctx.client_id or "" },
    }, true)
  end,
}

rex.action{
  name = "sesh_url",
  title = "Open URL from Pane",
  run = function(ctx)
    -- Sesh reads the focused tiled pane. Let the helper collect links
    -- before the picker takes focus, even when a split is active.
    return open(ctx, 0.8, "Pane links", {
      cwd = pane_cwd(ctx.block_id),
      command = { "/bin/zsh", "-c", [[exec ~/.config/rex/scripts/pick-url.sh "$1"]], "pick-url", ctx.block_id },
    }, false)
  end,
}
