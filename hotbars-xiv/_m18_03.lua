-- M18 bundled sources; generated from stage sources. Do not edit.
return {
["src.keys"]=[=[
-- Hotkeys for the bars: a modifier per bar plus one key row shared by all bars, unless a slot has a separate key
-- (any combination, or none). Defaults: bar 1 = 1..0, bar 2 = Ctrl+1..0, bar 3 = Alt+1..0.
-- The choices live in storage.account.keys (string keys only: saved tables
-- come back with text keys).

local M = {}

-- label -> key prefix, in the order the editor offers them.
M.MOD_LABELS = { "None", "Ctrl", "Alt", "Shift", "Ctrl+Alt", "Ctrl+Shift", "Alt+Shift" }
local MOD_PREFIX = {
  ["None"] = "",
  ["Ctrl"] = "ctrl+",
  ["Alt"] = "alt+",
  ["Shift"] = "shift+",
  ["Ctrl+Alt"] = "ctrl+alt+",
  ["Ctrl+Shift"] = "ctrl+shift+",
  ["Alt+Shift"] = "alt+shift+",
}
local MOD_SHORT = {
  ["None"] = "",
  ["Ctrl"] = "C",
  ["Alt"] = "A",
  ["Shift"] = "S",
  ["Ctrl+Alt"] = "CA",
  ["Ctrl+Shift"] = "CS",
  ["Alt+Shift"] = "AS",
}
local DEFAULT_MODS = { "None", "Ctrl", "Alt" }

M.ROW_LABELS = { "Number row (1-0, -, =)", "Function keys (F1-F12)", "Numpad (1-0, -, +)" }
local ROWS = {
  {
    keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" },
    hints = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" },
  },
  {
    keys = { "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "f10", "f11", "f12" },
    hints = { "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12" },
  },
  {
    keys = { "numpad1", "numpad2", "numpad3", "numpad4", "numpad5", "numpad6", "numpad7", "numpad8", "numpad9",
      "numpad0", "numpad-", "numpad+" },
    hints = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "+" },
  },
}

local bound = {}
local conflicts = {}

local function store()
  local s = storage.account
  if type(s.keys) ~= "table" then
    s.keys = {}
  end
  return s.keys
end

local function index_of(list, value)
  for i, v in ipairs(list) do
    if v == value then
      return i
    end
  end
  return nil
end
M.index_of = index_of

function M.get_mod(bar)
  local v = store()["bar" .. bar]
  if v and MOD_PREFIX[v] then
    return v
  end
  return DEFAULT_MODS[bar] or "None"
end

function M.set_mod(bar, label)
  if MOD_PREFIX[label] then
    store()["bar" .. bar] = label
  end
end

function M.get_row()
  local v = store().row
  if v and index_of(M.ROW_LABELS, v) then
    return v
  end
  return M.ROW_LABELS[1]
end

function M.set_row(label)
  if index_of(M.ROW_LABELS, label) then
    store().row = label
  end
end

function M.reset()
  storage.account.keys = nil
end

local function row()
  return ROWS[index_of(M.ROW_LABELS, M.get_row())]
end

-- A slot's key: a combination such as "ctrl+q", "" for none, nil when it takes the bar's.
function M.get_slot(bar, slot)
  local t = store().slots
  local v = type(t) == "table" and t[bar .. "." .. slot] or nil
  return type(v) == "string" and v or nil
end

function M.set_slot(bar, slot, combo)
  local s = store()
  if type(s.slots) ~= "table" then
    s.slots = {}
  end
  s.slots[bar .. "." .. slot] = combo
end

-- The bar's key for a slot, e.g. "ctrl+1".
function M.default_combo(bar, slot)
  return MOD_PREFIX[M.get_mod(bar)] .. (row().keys[slot] or "")
end

-- The key combination for a slot ("" when it has none).
function M.combo(bar, slot)
  return M.get_slot(bar, slot) or M.default_combo(bar, slot)
end

local SHORT_KEY = { pageup = "PgU", pagedown = "PgD", backspace = "BS", insert = "Ins", delete = "Del",
  escape = "Esc", space = "Spc", enter = "Ent", up = "Up", down = "Dn", left = "Lt", right = "Rt", home = "Hm",
  ["end"] = "End", tab = "Tab" }

-- Short text for a combination: "ctrl+q" is "CQ", "alt+numpad3" "AN3".
local function short(combo)
  local mods, key = "", combo
  while true do
    local m, rest = key:match("^(%a+)%+(.+)$")
    if m == "ctrl" then mods = mods .. "C"
    elseif m == "alt" then mods = mods .. "A"
    elseif m == "shift" then mods = mods .. "S"
    else break end
    key = rest
  end
  local n = key:match("^numpad(.+)$")
  key = n and ("N" .. n) or SHORT_KEY[key] or key:upper()
  return mods .. key
end

-- Short text for the slot's corner, e.g. "C1" or "AF3".
function M.hint(bar, slot)
  local own = M.get_slot(bar, slot)
  if own then
    return own == "" and "" or short(own)
  end
  return MOD_SHORT[M.get_mod(bar)] .. (row().hints[slot] or "")
end

-- The hint, or "no key".
function M.hint_or(bar, slot)
  local h = M.hint(bar, slot)
  return h ~= "" and h or "no key"
end

-- Drops the old binds and binds every slot to fire(bar, slot). A combination two
-- slots share is bound for the first only; the clash is listed by M.conflicts().
function M.bind_all(bars, slots, fire)
  for _, combo in ipairs(bound) do
    pcall(binds.unset, combo)
  end
  bound = {}
  conflicts = {}
  local seen = {}
  for b = 1, bars do
    for s = 1, slots do
      local combo = M.combo(b, s)
      if combo == "" then
        -- No key.
      elseif seen[combo] then
        conflicts[#conflicts + 1] = ("%s: bar %d slot %d is taken by bar %d slot %d"):format(
          combo, b, s, seen[combo][1], seen[combo][2])
      else
        seen[combo] = { b, s }
        local ok, err = pcall(binds.set, combo, function()
          fire(b, s)
        end)
        if ok then
          bound[#bound + 1] = combo
        else
          log.warn(("could not bind %s: %s"):format(combo, tostring(err)))
        end
      end
    end
  end
end

function M.conflicts()
  return conflicts
end

return M
]=],
["src.ghost"]=[=[
-- What follows the pointer while a slot or a palette tile is dragged: a see-through copy of it (its icon or its
-- label). It has no handler, so the slot under it still gets the drop.

local M = {}

local LAYER = 20
local BG = { 22, 26, 40, 170 }
local EDGE = { 240, 220, 150, 220 }

local size = 0
local active = false

local function place(x, y)
  return x - size / 2, y - size / 2
end

-- A drop rebuilds the bars (hud.clear), so an element may be gone by the time its drag ends.
local function set(id, fields)
  pcall(hud.set, id, fields)
end

-- Starts it at the pointer (x, y): `act` is the macro's first action ({kind, id}) or nil, `label` its text.
function M.start(x, y, s, act, label)
  local u = hud.screen().ui_scale
  size = s
  active = true
  local gx, gy = place(x, y)
  hud.rect("ghost", { x = gx, y = gy, w = size, h = size, round = 6 * u, colour = BG, layer = LAYER })
  hud.rect("ghost_f", { x = gx - 1, y = gy - 1, w = size + 2, h = size + 2, round = 7 * u, colour = EDGE,
    line = 1.5 * u, layer = LAYER })
  if act then
    local isz = math.floor(size * 0.7)
    hud.icon("ghost_i", { x = gx + (size - isz) / 2, y = gy + (size - isz) / 2, size = isz, kind = act.kind,
      id = act.id, layer = LAYER + 1 })
  else
    pcall(hud.remove, "ghost_i")
  end
  hud.text("ghost_t", { x = gx + size / 2, y = gy + size / 2 - 7 * u, text = act and "" or (label or ""),
    size = 0.75 * size / (52 * u), align = "center", colour = { 255, 255, 255 }, outline = { 0, 0, 0, 230 },
    layer = LAYER + 2 })
end

function M.move(x, y)
  if not active then return end
  local gx, gy = place(x, y)
  local isz = math.floor(size * 0.7)
  set("ghost", { x = gx, y = gy })
  set("ghost_f", { x = gx - 1, y = gy - 1 })
  set("ghost_i", { x = gx + (size - isz) / 2, y = gy + (size - isz) / 2 })
  set("ghost_t", { x = gx + size / 2, y = gy + size / 2 - 7 * hud.screen().ui_scale })
end

function M.stop()
  if not active then return end
  active = false
  for _, id in ipairs({ "ghost", "ghost_f", "ghost_i", "ghost_t" }) do
    pcall(hud.remove, id)
  end
end

-- Handles the drag events of an element: `look()` gives (size, act, label) when the drag starts; the element `id`
-- is dimmed (to `dim`, back to `colour`) while it is dragged.
function M.follow(e, id, colour, dim, look)
  if e.kind == "drag_start" then
    local s, act, label = look()
    M.start(e.x, e.y, s, act, label)
    set(id, { colour = dim })
  elseif e.kind == "drag" then
    -- Over one of our windows (drawn over the HUD) it hides: the window draws its copy.
    if e.window then
      M.move(-10000, -10000)
    else
      M.move(e.x, e.y)
    end
  elseif e.kind == "drag_end" then
    M.stop()
    set(id, { colour = colour })
  end
end

return M
]=],
["src.palette"]=[=[
-- The palette: the main job's library as tiles on the HUD, wherever the player drags it (its place kept per
-- character). Drag a tile onto a slot of the bars to put that macro there (the bars' window gets the drop); click one
-- to edit it. //hbx palette (or the manager's Palette button) shows and hides it for the session.

local data = require("src.data")
local actions = require("src.actions")
local ghost = require("src.ghost")

local M = {}

-- Set by init.lua: edit(id) opens the builder on an entry, drag_ended() when a tile's drag ends.
M.hooks = {}

-- The tile being dragged ({id, act, label}: here or in the manager's library), for the bars' window to draw over
-- itself (the HUD's ghost is under it); `last` the library id of the last one, for its drop (which may come after
-- the drag's end).
M.dragging = nil
M.last = nil

function M.start_drag(id, act, label)
  M.dragging = { id = id, act = act, label = label }
  M.last = id
end

function M.end_drag()
  M.dragging = nil
  if M.hooks.drag_ended then M.hooks.drag_ended() end
end

local COLS, ROWS = 8, 2
local open = false
local page = 1
local drawn = {}  -- the element ids shown now
local main = nil  -- the job whose library it shows
local moving = nil -- the panel's top left when a move of it started

local TILE_BG = { 10, 17, 24, 235 }
local TILE_DIM = { 10, 17, 24, 90 }
local TILE_EDGE = { 184, 139, 73, 205 }
local PANEL_BG = { 6, 10, 16, 200 }
local PANEL_EDGE = { 184, 139, 73, 120 }
local TITLE = { 232, 210, 156 }
local INK = { 236, 230, 214 }
local OUTLINE = { 0, 0, 0, 230 }

-- The library id a dragged element stands for, or nil.
function M.dragged_id(element_id)
  return element_id and tostring(element_id):match("^p_(.+)$")
end

function M.is_open() return open end

local function clear()
  for _, id in ipairs(drawn) do
    pcall(hud.remove, id)
  end
  drawn = {}
end

local function add(kind, id, spec)
  hud[kind](id, spec)
  drawn[#drawn + 1] = id
end

local function sizes()
  local u = hud.screen().ui_scale
  local tile = math.floor(settings.get("size") * 0.8 * u)
  local gap = math.floor(4 * u)
  local pad = math.floor(8 * u)
  local head = math.floor(20 * u)
  local w = COLS * tile + (COLS - 1) * gap + 2 * pad
  local h = head + ROWS * tile + (ROWS - 1) * gap + 2 * pad
  return u, tile, gap, pad, head, w, h
end

-- Its top left: where the player left it, kept inside the window; at first above the middle of the screen's foot.
local function place(w, h)
  local scr = hud.screen()
  local at = type(storage.character.hbx_palette) == "table" and storage.character.hbx_palette or {}
  local x = tonumber(at.x) or (scr.width - w) / 2
  local y = tonumber(at.y) or scr.height * 0.55
  return math.max(0, math.min(x, scr.width - w)), math.max(0, math.min(y, scr.height - h))
end

local function text_button(id, spec, fn)
  add("text", id, spec)
  hud.on(id, function(_, e)
    if e.kind == "click" then fn() end
  end)
end

function M.draw()
  clear()
  if not (open and main) then return end
  local u, tile, gap, pad, head, w, h = sizes()
  local x0, y0 = place(w, h)
  local items = data.library(main)
  local per = COLS * ROWS
  local pages = math.max(1, math.ceil(#items / per))
  page = math.min(page, pages)

  -- The panel: dragging it (anywhere but a tile) moves it.
  add("rect", "pal_f", { x = x0 - 1, y = y0 - 1, w = w + 2, h = h + 2, round = 8 * u, colour = PANEL_EDGE,
    line = 1.2 * u, layer = 0 })
  add("rect", "pal_bg", { x = x0, y = y0, w = w, h = h, round = 7 * u, colour = PANEL_BG, layer = 0 })
  hud.on("pal_bg", function(_, e)
    if e.kind == "drag_start" then
      moving = { x = x0, y = y0 }
    elseif e.kind == "drag" and moving then
      storage.character.hbx_palette = { x = moving.x + e.dx, y = moving.y + e.dy }
      M.draw()
    elseif e.kind == "drag_end" then
      moving = nil
      storage.save()
    end
  end)
  local title = #items == 0 and ("%s macros: none yet (//hbx, Library, New)"):format(main)
    or ("%s macros: drag one onto a slot"):format(main)
  add("text", "pal_title", { x = x0 + pad, y = y0 + 4 * u, text = title, size = 0.75, colour = TITLE,
    outline = OUTLINE, layer = 2 })
  local right = x0 + w - pad
  text_button("pal_close", { x = right, y = y0 + 3 * u, text = "x", size = 0.85, align = "right", colour = INK,
    outline = OUTLINE, layer = 2, tip = "Hide the palette" }, M.toggle)
  if pages > 1 then
    text_button("pal_next", { x = right - 22 * u, y = y0 + 3 * u, text = ">", size = 0.85, align = "right",
      colour = INK, outline = OUTLINE, layer = 2 }, function()
      page = page % pages + 1
      M.draw()
    end)
    add("text", "pal_page", { x = right - 38 * u, y = y0 + 4 * u, text = ("%d/%d"):format(page, pages), size = 0.75,
      align = "right", colour = INK, outline = OUTLINE, layer = 2 })
    text_button("pal_prev", { x = right - 76 * u, y = y0 + 3 * u, text = "<", size = 0.85, align = "right",
      colour = INK, outline = OUTLINE, layer = 2 }, function()
      page = (page - 2) % pages + 1
      M.draw()
    end)
  end

  local k = tile / (52 * u)
  local first = (page - 1) * per
  for n = 1, math.min(per, #items - first) do
    local it = items[first + n]
    local col, row = (n - 1) % COLS, (n - 1) // COLS
    local x = x0 + pad + col * (tile + gap)
    local y = y0 + head + pad + row * (tile + gap)
    local id = "p_" .. it.id
    local lines = data.entry_lines(it.entry)
    local name = it.entry.name or ""
    local label = data.display_label(it.entry)
    local macro = data.macro_of(main, it.id)
    if macro and macro.group then
      lines = {}
      for k, m in ipairs(macro.group) do lines[k] = ("%d. %s"):format(k, m.lines[1] or m.name) end
    end
    local act = macro and actions.of(macro)
    add("rect", id, { x = x, y = y, w = tile, h = tile, round = 6 * u, colour = TILE_BG, layer = 1,
      tip = { title = name, text = table.concat(lines, "\n") .. "\n\nDrag onto a slot; click to edit." } })
    add("rect", id .. "_f", { x = x, y = y, w = tile, h = tile, round = 6 * u, colour = TILE_EDGE, line = 1.2 * u,
      layer = 2 })
    hud.on(id, function(_, e)
      if e.kind == "click" and e.button == "left" then
        M.hooks.edit(it.id)
      else
        ghost.follow(e, id, TILE_BG, TILE_DIM, function()
          return math.floor(settings.get("size") * u), act, label
        end)
        if e.kind == "drag_start" then
          M.start_drag(it.id, act, label)
        elseif e.kind == "drag_end" then
          M.end_drag()
        end
      end
    end)
    if act then
      local isz = math.floor(tile * 0.62)
      add("icon", id .. "_i", { x = x + (tile - isz) / 2, y = y + 3 * u, size = isz, kind = act.kind, id = act.id,
        layer = 2 })
    end
    add("text", id .. "_t", { x = x + tile / 2, y = act and (y + tile - 14 * k * u) or (y + tile / 2 - 6 * u),
      text = label:match("^[^\n]*"), size = 0.65 * k, align = "center", colour = INK, outline = OUTLINE, layer = 4 })
  end
end

-- Shows the library of `job` (the current main job) when open.
function M.set_job(job)
  if job ~= main then page = 1 end
  main = job
  M.draw()
end

function M.toggle()
  open = not open
  M.draw()
end

return M
]=],
["src.style"]=[=[
-- Shared FFXIV-style palette and geometry for the XIV mod forks.
-- Copy this file (and tooltip.lua) into each fork's src/ folder: vana-client mods
-- cannot require files from another mod.

local M = {}

M.colour = {
  bg         = { 30, 30, 30, 235 },
  bg_soft    = { 41, 41, 41, 225 },
  bg_dim     = { 28, 28, 28, 160 },
  edge       = { 168, 139, 80, 235 },
  edge_dim   = { 90, 84, 70, 150 },
  text       = { 216, 214, 208, 255 },
  text_dim   = { 150, 148, 142, 255 },
  gold       = { 201, 164, 99, 255 },
  hp         = { 100, 200, 120, 255 },
  mp         = { 96, 150, 230, 255 },
  tp         = { 235, 185, 90, 255 },
  cast       = { 110, 200, 230, 255 },
  recast     = { 0, 0, 0, 175 },
  outline    = { 0, 0, 0, 210 },
}

M.tooltip = {
  pad   = 10,
  icon  = 38,
  gap   = 8,
  size  = 11,
  radius = 6,
  line  = 1.5,
  layer = 60,
}

M.slot = {
  size   = 40,
  gap    = 6,
  radius = 8,
  line   = 1.5,
}

M.font = "regular"

function M.scale()
  return hud.screen().ui_scale
end

function M.px(n)
  return math.floor(n * M.scale() + 0.5)
end

return M
]=]
}
