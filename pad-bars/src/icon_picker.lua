-- Picture picker, drawn on the HUD in the bars' own style so every action shows its native XI icon and its
-- FFXIV art side by side. It chooses display metadata only, never commands. The result handed back to the
-- editor is
--   { name, action_key, art = "xi" | "xiv", kind, id }   (kind and id are missing for an art-only action)
-- and Save in the editor commits it as the slot's `pbe_icon` (see src/art.lua for what `art` does).
--
-- A window cannot draw PNGs, so this is a panel of HUD elements. It takes the mouse (hud.on) and the
-- controller (input.on_pad, below); //padbars always closes it. It draws over the game and under windows,
-- which is why the editor closes while it is open (see init.lua). Every element id starts with "pk_" and is
-- tracked here, so the bars' own HUD elements are never touched.

local builder = require("src.builder")
local map = require("src.icon_map")

local M = { window = "icon_picker" }

local kinds = { "ma", "ja", "pet", "ws", "item" }
local labels = { "Spells", "Abilities", "Pet", "Weapon skills", "Items" }
local filters = { "All", "Has XIV art", "XI only" }
local ART_ONLY = "Art only"          -- category of FFXIV art that has no action of that name in the player's list
local LAYER = 40                     -- above the bars (layers 0..4)
local ROMAN = { i = true, ii = true, iii = true, iv = true, v = true, vi = true }

-- The bars' palette (init.lua).
local SLOT = { 22, 26, 40, 232 }
local SLOT_IDLE_EDGE = { 80, 84, 96, 160 }
local GOLD = { 196, 160, 86, 235 }
local CREAM = { 235, 220, 170 }
local TEXT = { 236, 236, 242 }
local DIM = { 150, 154, 168 }
local OUTLINE = { 0, 0, 0, 215 }

local REPEATING = { up = true, down = true, left = true, right = true, lt = true, rt = true }
local REPEAT_DELAY, REPEAT_RATE = 0.4, 0.09      -- seconds before a held button repeats, and between repeats
local held                                       -- { button, at } of the held repeating button

local ART_ROUND = 0.16               -- corner radius as a fraction of a box; the art PNGs are rounded to the same ratio
local ZONE_MAX = { tabs = 5, filter = 4, footer = 4 }   -- items the pad can reach in each non-list zone
local function fresh_state()
  return { kind = 1, filter = 1, category = 1, page = 1, cur = 1, art = "xiv", zone = "list", zi = 1 }
end
local state = fresh_state()
local callback
local is_open, finishing, pending = false, false, false
local ids = {}                       -- every HUD id this picker created
local cats = {}                      -- kind index -> { entries, categories }, rebuilt on each opening
local exists_cache = {}
local u = 1                          -- the UI scale while drawing
local hits = {}                      -- clickable rectangles in drawing order (the mouse fallback tests them topmost first)
local shown = { list = {}, first = 0, rows = {}, pages = 1, n = 1, panel = nil }   -- what the last draw put on screen

local function art_exists(path)
  local hit = exists_cache[path]
  if hit == nil then
    hit = fs.exists(path) and true or false
    exists_cache[path] = hit
  end
  return hit
end

-- "aero ii" -> "Aero II" (icon_map keys are lower case).
local function pretty(name)
  return (name:gsub("(%a)([%w']*)", function(a, b)
    local word = a .. b
    if ROMAN[word:lower()] then return word:upper() end
    return a:upper() .. b
  end))
end

-- The catalogue for one Type: the player's own XI actions (each with its FFXIV art when one is mapped and on
-- disk), then art whose action name is not in that list, under the "Art only" category.
local function build(k)
  local kind = kinds[k]
  local key_kind = kind == "pet" and "ja" or kind     -- pet commands share the "ja" art keys
  builder.reset_blue()
  local entries, have, names = {}, {}, {}
  for _, e in ipairs((builder.find(kind, ""))) do
    local key = key_kind .. "|" .. e.name:lower()
    local path = map[key]
    if path and not art_exists(path) then path = nil end
    have[key] = true
    entries[#entries + 1] = { name = e.name, key = key, icon = e.icon, art = path, category = e.category or "Other",
      tip = e.tip }
    names[e.category or "Other"] = true
  end
  local list = {}
  for name in pairs(names) do list[#list + 1] = name end
  table.sort(list)
  table.insert(list, 1, "All")
  if kind == "ma" or kind == "ja" or kind == "ws" then
    local prefix, extra = kind .. "|", {}
    for key, path in pairs(map) do
      if key:sub(1, #prefix) == prefix and not have[key] and art_exists(path) then
        extra[#extra + 1] = { name = pretty(key:sub(#prefix + 1)), key = key, art = path, category = ART_ONLY,
          tip = "FFXIV art only: no XI action with this name in your list." }
      end
    end
    table.sort(extra, function(a, b) return a.name < b.name end)
    if #extra > 0 then
      for _, e in ipairs(extra) do entries[#entries + 1] = e end
      list[#list + 1] = ART_ONLY
    end
  end
  return { entries = entries, categories = list }
end

local function catalog()
  if not cats[state.kind] then cats[state.kind] = build(state.kind) end
  return cats[state.kind]
end

-- The entries the current Show filter and Category let through. "All" leaves out the Art only entries.
local function visible()
  local cat = catalog()
  local name = cat.categories[state.category] or "All"
  local out = {}
  for _, e in ipairs(cat.entries) do
    local ok
    if name == "All" then ok = e.category ~= ART_ONLY else ok = e.category == name end
    if ok and state.filter == 2 and not e.art then ok = false end
    if ok and state.filter == 3 and e.art then ok = false end
    if ok then out[#out + 1] = e end
  end
  return out
end

-- ---- HUD helpers ----

local function put(kind, id, spec)
  spec.layer = spec.layer or LAYER
  hud[kind](id, spec)
  ids[id] = true
end

local function wipe()
  for id in pairs(ids) do hud.remove(id) end
  ids, hits = {}, {}
end

-- A clickable rectangle. The HUD handler is the normal path; the rectangle is also remembered so the mouse
-- filter below can still act when the HUD does not deliver the click.
local function on_click(id, x, y, w, h, fn)
  hud.on(id, function(_, e)
    if e.kind == "click" and not finishing then fn(e) end
  end)
  hits[#hits + 1] = { x = x, y = y, w = w, h = h, fn = fn }
end

-- What the buttons and the pad both do (the callers redraw).
local function set_kind(i) state.kind, state.category, state.page, state.cur = i, 1, 1, 1 end
local function set_filter(i) state.filter, state.page, state.cur = i, 1, 1 end
local function next_category(step)
  local count = #catalog().categories
  state.category = (state.category - 1 + step) % count + 1
  state.page, state.cur = 1, 1
end
local function turn_page(dir, step)
  state.page = math.max(1, math.min(shown.pages, state.page + dir * step))
  state.cur = 1
end

local draw

local function redraw()
  if pending or not is_open then return end
  pending = true
  timer.after(0, function()
    pending = false
    if not is_open then return end
    local ok, err = pcall(draw)
    if not ok then
      local done = callback
      M.close()
      chat.add("Pad Bars: the picture picker failed (" .. tostring(err) .. ").")
      if done then done("cancel") end
    end
  end)
end

local function finish(status, icon)
  if finishing then return end
  finishing = true
  local done = callback
  timer.after(0, function()
    M.close()
    if done then done(status, icon) end
  end)
end

local function pick(e, art)
  local result = { name = e.name, action_key = e.key, art = art }
  if e.icon then result.kind, result.id = e.icon.kind, e.icon.id end
  finish("pick", result)
end

local function both_of(e) return e ~= nil and e.icon ~= nil and e.art ~= nil end

-- A slot-style box (as the bars' slots): rounded fill and frame. `on` gives it the gold frame.
local function box(id, x, y, size, on, over)
  local rr = ART_ROUND * size
  put("rect", id, { x = x, y = y, w = size, h = size, round = rr, colour = SLOT, layer = LAYER + 1 })
  put("rect", id .. "_f", { x = x - 1, y = y - 1, w = size + 2, h = size + 2, round = rr + 1, line = 1.5 * u,
    colour = on and GOLD or SLOT_IDLE_EDGE, layer = over and LAYER + 3 or LAYER })
end

-- A labelled button in the same style. `fn(e)` runs on a click.
local function button(id, x, y, w, h, label, fn, o)
  o = o or {}
  put("rect", id, { x = x, y = y, w = w, h = h, round = 6 * u, colour = o.focus and { 74, 64, 40, 245 } or o.fill or SLOT,
    layer = LAYER + 1, tip = o.tip })
  put("rect", id .. "_f", { x = x - 1, y = y - 1, w = w + 2, h = h + 2, round = 7 * u, line = (o.focus and 3 or 1.5) * u,
    colour = (o.on or o.focus) and GOLD or SLOT_IDLE_EDGE, layer = o.focus and LAYER + 3 or LAYER })
  put("text", id .. "_t", { x = x + w / 2, y = y + (h - 16 * 0.8 * u) / 2, text = label, size = 0.8, align = "center",
    colour = (o.on or o.focus) and CREAM or TEXT, outline = OUTLINE, layer = LAYER + 3 })
  on_click(id, x, y, w, h, fn)
end

-- ---- Drawing ----

draw = function()
  wipe()
  local scr = hud.screen()
  u = scr.ui_scale
  local pw, pad, gap = math.floor(580 * u), math.floor(14 * u), math.floor(6 * u)
  local rowh, isz = math.floor(46 * u), math.floor(38 * u)
  local head, tabh, filh, colh, foot, hint = math.floor(36 * u), math.floor(34 * u), math.floor(36 * u),
    math.floor(20 * u), math.floor(44 * u), math.floor(20 * u)
  local avail = scr.height - math.floor(24 * u) - (head + tabh + filh + colh + foot + hint)
  local n = math.max(4, math.min(10, math.floor(avail / rowh)))
  local ph = head + tabh + filh + colh + n * rowh + foot + hint
  local px = math.floor((scr.width - pw) / 2)
  local py = math.max(math.floor(10 * u), math.floor((scr.height - ph) / 2))

  local cat = catalog()
  if state.category > #cat.categories then state.category = 1 end
  local list = visible()
  local pages = math.max(1, math.ceil(#list / n))
  state.page = math.max(1, math.min(pages, state.page))
  local first = (state.page - 1) * n
  local on_page = math.max(0, math.min(n, #list - first))
  state.cur = math.max(1, math.min(math.max(1, on_page), state.cur))
  local with_art = 0
  for _, e in ipairs(list) do if e.art then with_art = with_art + 1 end end
  shown = { list = list, first = first, rows = {}, pages = pages, n = n, panel = { x = px, y = py, w = pw, h = ph } }
  local zone, zi = state.zone, state.zi
  local cur = list[first + state.cur]
  -- Which picture the controller's A would use on the cursor row.
  if cur and not both_of(cur) then state.art = cur.icon and "xi" or "xiv" end

  -- Panel. Its background takes clicks (so they never reach the game); a right click on it cancels.
  put("rect", "pk_bg", { x = px, y = py, w = pw, h = ph, round = 6 * u, colour = SLOT })
  local function bg_click(e) if e.button == "right" then finish("cancel") end end
  hud.on("pk_bg", function(_, e)
    if e.kind == "click" and not finishing then bg_click(e) end
  end)
  hits[#hits + 1] = { x = px, y = py, w = pw, h = ph, fn = bg_click }
  put("rect", "pk_frame", { x = px - 1, y = py - 1, w = pw + 2, h = ph + 2, round = 7 * u, line = 1.5 * u,
    colour = GOLD, layer = LAYER })
  put("text", "pk_title", { x = px + pad, y = py + (head - 16 * 0.9 * u) / 2, text = "Choose HUD icon", size = 0.9,
    colour = CREAM, outline = OUTLINE, layer = LAYER + 3 })
  put("text", "pk_count", { x = px + pw - pad, y = py + (head - 16 * 0.75 * u) / 2, align = "right", size = 0.75,
    text = ("%d actions · %d with XIV art"):format(#list, with_art), colour = DIM, outline = OUTLINE,
    layer = LAYER + 3 })

  -- Type tabs.
  local tw = math.floor((pw - 2 * pad - 4 * gap) / 5)
  for i, label in ipairs(labels) do
    button("pk_tab" .. i, px + pad + (i - 1) * (tw + gap), py + head, tw, tabh - gap, label, function()
      set_kind(i)
      redraw()
    end, { on = i == state.kind, focus = zone == "tabs" and zi == i })
  end

  -- Show filter and category.
  local fy = py + head + tabh
  put("text", "pk_show", { x = px + pad, y = fy + (filh - 16 * 0.75 * u) / 2, text = "Show", size = 0.75,
    colour = DIM, outline = OUTLINE, layer = LAYER + 3 })
  local fx = px + pad + math.floor(42 * u)
  local fw = math.floor(94 * u)
  for i, label in ipairs(filters) do
    button("pk_f" .. i, fx + (i - 1) * (fw + gap), fy + gap / 2, fw, filh - gap, label, function()
      set_filter(i)
      redraw()
    end, { on = i == state.filter, focus = zone == "filter" and zi == i })
  end
  local cname = cat.categories[state.category] or "All"
  local cw = math.floor(176 * u)
  button("pk_cat", px + pw - pad - cw, fy + gap / 2, cw, filh - gap, "Category: " .. cname:sub(1, 16), function(e)
    next_category(e.button == "right" and -1 or 1)
    redraw()
  end, { tip = "Click for the next category, right click for the previous one.",
    focus = zone == "filter" and zi == 4 })

  -- Column headings.
  local cy = fy + filh
  local xi_x = px + pad
  local xiv_x = xi_x + isz + gap + math.floor(4 * u)
  local name_x = xiv_x + isz + math.floor(14 * u)
  put("text", "pk_h1", { x = xi_x + isz / 2, y = cy + (colh - 16 * 0.65 * u) / 2, text = "XI", size = 0.65,
    align = "center", colour = DIM, outline = OUTLINE, layer = LAYER + 3 })
  put("text", "pk_h2", { x = xiv_x + isz / 2, y = cy + (colh - 16 * 0.65 * u) / 2, text = "XIV", size = 0.65,
    align = "center", colour = DIM, outline = OUTLINE, layer = LAYER + 3 })
  put("text", "pk_h3", { x = name_x, y = cy + (colh - 16 * 0.65 * u) / 2, text = "ACTION", size = 0.65,
    colour = DIM, outline = OUTLINE, layer = LAYER + 3 })

  -- Rows.
  local ry0 = cy + colh
  for i = 1, on_page do
    local e = list[first + i]
    local ry = ry0 + (i - 1) * rowh
    local at_cursor = zone == "list" and i == state.cur
    local both = both_of(e)
    local rid = "pk_r" .. i
    shown.rows[i] = e
    put("rect", rid, { x = px + 3, y = ry, w = pw - 6, h = rowh - 2, round = 6 * u, layer = LAYER + 1,
      colour = at_cursor and { 196, 160, 86, 46 } or { 255, 255, 255, 8 },
      tip = e.tip and e.tip ~= "" and { title = e.name, text = e.tip } or nil })
    if at_cursor then
      put("rect", rid .. "_c", { x = px + 2, y = ry - 1, w = pw - 4, h = rowh, round = 7 * u, line = 1.5 * u,
        colour = GOLD, layer = LAYER })
    end
    local iy = ry + math.floor((rowh - 2 - isz) / 2)

    -- XI cell: the native icon centred in a slot box.
    local xi_on = at_cursor and both and state.art == "xi"
    box(rid .. "_xb", xi_x, iy, isz, xi_on)
    if e.icon then
      local nsz = math.floor(isz * 0.78)
      put("icon", rid .. "_xi", { x = xi_x + math.floor((isz - nsz) / 2 + 0.5), y = iy + math.floor((isz - nsz) / 2 + 0.5),
        kind = e.icon.kind, id = e.icon.id, size = nsz, layer = LAYER + 2 })
    end

    -- XIV cell: the art fills the whole slot box (a mapped file is checked for when the catalogue is built).
    local xiv_on = at_cursor and both and state.art == "xiv"
    box(rid .. "_vb", xiv_x, iy, isz, xiv_on, e.art ~= nil)     -- its frame is drawn over the art
    if e.art then
      -- The art sits inside the box, leaving a thin ring of its background (as on the bars).
      local inset = math.max(2, math.floor(isz * 0.06 + 0.5))
      pcall(put, "image", rid .. "_vi", { path = e.art, x = xiv_x + inset, y = iy + inset, w = isz - 2 * inset,
        h = isz - 2 * inset, layer = LAYER + 2 })
    end

    put("text", rid .. "_n", { x = name_x, y = ry + (rowh - 2 - 16 * 0.9 * u) / 2, text = e.name:sub(1, 30), size = 0.9,
      colour = TEXT, outline = OUTLINE, layer = LAYER + 3 })

    if at_cursor and both then
      -- Both pictures exist: choose which one the slot uses.
      local bw, bh = math.floor(76 * u), math.floor(28 * u)
      local by = ry + math.floor((rowh - 2 - bh) / 2)
      local rx = px + pw - pad
      button(rid .. "_bxi", rx - 2 * bw - gap, by, bw, bh, "XI icon", function() pick(e, "xi") end,
        { on = state.art == "xi" })
      button(rid .. "_bxv", rx - bw, by, bw, bh, "XIV art", function() pick(e, "xiv") end,
        { on = state.art == "xiv" })
    else
      local tag = both and "both" or (e.icon and "XI only" or "XIV only")
      put("text", rid .. "_g", { x = px + pw - pad, y = ry + (rowh - 2 - 16 * 0.75 * u) / 2, text = tag, size = 0.75,
        align = "right", colour = DIM, outline = OUTLINE, layer = LAYER + 3 })
    end

    on_click(rid, px + 3, ry, pw - 6, rowh - 2, function()
      if both then
        state.zone, state.cur, state.art = "list", i, "xiv"
        redraw()
      else
        pick(e, e.icon and "xi" or "xiv")      -- one picture only: nothing to choose
      end
    end)
  end
  if #list == 0 then
    put("text", "pk_none", { x = px + pw / 2, y = ry0 + math.floor(20 * u), align = "center", size = 0.9,
      text = "Nothing matches this filter.", colour = DIM, outline = OUTLINE, layer = LAYER + 3 })
  end

  -- Footer.
  local fty = py + ph - hint - foot + math.floor(8 * u)
  local bh = foot - math.floor(16 * u)
  local nb = math.floor(64 * u)
  local function turn(e, dir)
    turn_page(dir, e.button == "right" and 5 or 1)
    redraw()
  end
  button("pk_prev", px + pad, fty, nb, bh, "< Prev", function(e) turn(e, -1) end,
    { tip = "Right click goes back five pages.", focus = zone == "footer" and zi == 1 })
  put("text", "pk_page", { x = px + pad + nb + math.floor(52 * u), y = fty + (bh - 16 * 0.8 * u) / 2, align = "center",
    text = ("Page %d of %d"):format(state.page, pages), size = 0.8, colour = DIM, outline = OUTLINE,
    layer = LAYER + 3 })
  button("pk_next", px + pad + nb + math.floor(104 * u), fty, nb, bh, "Next >", function(e) turn(e, 1) end,
    { tip = "Right click goes forward five pages.", focus = zone == "footer" and zi == 2 })
  local cw2 = math.floor(76 * u)
  button("pk_cancel", px + pw - pad - cw2, fty, cw2, bh, "Cancel", function() finish("cancel") end,
    { focus = zone == "footer" and zi == 4 })
  local aw = math.floor(92 * u)
  button("pk_auto", px + pw - pad - cw2 - gap - aw, fty, aw, bh, "Automatic", function() finish("auto") end,
    { tip = "Let the slot pick its picture from the macro.", focus = zone == "footer" and zi == 3 })
  put("text", "pk_hint", { x = px + pw / 2, y = py + ph - hint + math.floor(2 * u), align = "center", size = 0.65,
    text = "Pad: D-pad move (up reaches Show / Type) · A use · B cancel · LB/RB type · LT/RT page · X show · Y category",
    colour = DIM, outline = OUTLINE, layer = LAYER + 3 })
end

-- ---- Controller ----
-- While the picker is open it takes the pad: D-pad up/down move the cursor (over page edges too), left/right
-- choose XI or XIV on a row that has both, A uses the choice, B cancels. The bars ignore the pad meanwhile.

local function cursor_entry() return shown.rows[state.cur] end

local function rows_on_page()
  local n = 0
  for i in pairs(shown.rows) do n = math.max(n, i) end
  return n
end

-- Up / down move through the zones: Type tabs, the Show / Category row, the list, and the footer buttons.
local function step_cursor(dir)
  local z, on_page = state.zone, rows_on_page()
  state.art = "xiv"
  if z == "list" then
    local want = state.cur + dir
    if want >= 1 and want <= on_page then
      state.cur = want
    elseif dir > 0 then
      if state.page < shown.pages then state.page, state.cur = state.page + 1, 1
      else state.zone, state.zi = "footer", 1 end
    else
      if state.page > 1 then state.page, state.cur = state.page - 1, shown.n
      else state.zone, state.zi = "filter", state.filter end
    end
  elseif z == "tabs" then
    if dir > 0 then state.zone, state.zi = "filter", state.filter end
  elseif z == "filter" then
    if dir < 0 then state.zone, state.zi = "tabs", state.kind
    elseif on_page > 0 then state.zone, state.cur = "list", 1
    else state.zone, state.zi = "footer", 1 end
  elseif z == "footer" then
    if dir < 0 then
      if on_page > 0 then state.zone, state.cur = "list", on_page
      else state.zone, state.zi = "filter", state.filter end
    end
  end
end

local function step_side(dir)
  local z = state.zone
  if z == "list" then
    local e = cursor_entry()
    if both_of(e) then state.art = dir < 0 and "xi" or "xiv" end
  else
    state.zi = math.max(1, math.min(ZONE_MAX[z], state.zi + dir))
  end
end

local function press_a()
  local z, zi = state.zone, state.zi
  if z == "list" then
    local e = cursor_entry()
    if e then pick(e, both_of(e) and state.art or (e.icon and "xi" or "xiv")) end
  elseif z == "tabs" then
    set_kind(zi)
  elseif z == "filter" then
    if zi <= #filters then set_filter(zi) else next_category(1) end
  elseif z == "footer" then
    if zi == 1 then turn_page(-1, 1)
    elseif zi == 2 then turn_page(1, 1)
    elseif zi == 3 then finish("auto")
    else finish("cancel") end
  end
end

local pad_actions = {
  up = function() step_cursor(-1) end,
  down = function() step_cursor(1) end,
  left = function() step_side(-1) end,
  right = function() step_side(1) end,
  a = press_a,
  b = function() finish("cancel") end,
  x = function() set_filter(state.filter % #filters + 1) end,
  y = function() next_category(1) end,
  lb = function() set_kind((state.kind - 2) % #kinds + 1) end,
  rb = function() set_kind(state.kind % #kinds + 1) end,
  lt = function() turn_page(-1, 1) end,
  rt = function() turn_page(1, 1) end,
}

input.on_pad(function(e)
  if not is_open or finishing then return nil end
  local act = pad_actions[e.button]
  if not act then return nil end
  if e.down then
    act()
    redraw()
    held = REPEATING[e.button] and { button = e.button, at = os.clock() + REPEAT_DELAY } or nil
  elseif held and held.button == e.button then
    held = nil
  end
  return true
end)

-- The pad sends a press and a release only, so a held button repeats here until it is released.
events.on("frame", function()
  if not held then return end
  if not is_open or finishing then held = nil return end
  local pad = input.pad()
  if pad and pad.buttons and pad.buttons[held.button] == false then held = nil return end
  local now = os.clock()
  if now >= held.at then
    pad_actions[held.button]()
    held.at = now + REPEAT_RATE
    redraw()
  end
end)

-- Mouse fallback. The HUD handlers above are the normal path; this filter tests the same rectangles itself so the
-- picker also works when the HUD does not deliver the click. A press the HUD already took (e.blocked) is left
-- alone, so nothing fires twice. Presses inside the panel never reach the game; the wheel turns the page.
local press
local function hit_at(x, y)
  for i = #hits, 1, -1 do
    local h = hits[i]
    if x >= h.x and x < h.x + h.w and y >= h.y and y < h.y + h.h then return h end
  end
  return nil
end

input.on_mouse(function(e)
  if not is_open or finishing then press = nil return nil end
  local p = shown.panel
  if not p then return nil end
  local inside = e.x >= p.x and e.x < p.x + p.w and e.y >= p.y and e.y < p.y + p.h
  if e.kind == "wheel" then
    if not inside or e.blocked then return nil end
    turn_page((e.delta or 0) > 0 and -1 or 1, 1)
    redraw()
    return true
  end
  if e.kind == "down" and (e.button == "left" or e.button == "right") then
    press = nil
    if not inside or e.blocked then return nil end
    press = { x = e.x, y = e.y, button = e.button, hit = hit_at(e.x, e.y) }
    return true
  end
  if e.kind == "up" and press and e.button == press.button then
    local started = press
    press = nil
    if e.blocked then return nil end
    local moved = math.abs(e.x - started.x) >= 4 or math.abs(e.y - started.y) >= 4
    if started.hit and not moved then started.hit.fn({ kind = "click", button = started.button, x = e.x, y = e.y }) end
    return true
  end
  return nil
end)

function M.is_open() return is_open end

-- `done(status, icon)`: "pick" with {name, action_key, art, kind, id}, "auto" (clear the pick) or "cancel".
function M.open(done)
  M.close()
  callback, finishing, pending, is_open, held = done, false, false, true, nil
  cats, exists_cache = {}, {}
  state = fresh_state()
  press = nil
  local ok, err = pcall(draw)
  if not ok then
    wipe()
    is_open, callback = false, nil
    chat.add("Pad Bars: the picture picker could not open (" .. tostring(err) .. ").")
    if done then done("cancel") end
    return
  end
  chat.add("Pad Bars: choosing a picture. Click, or D-pad + A to use, B to cancel. //padbars also closes it.")
end

function M.close()
  is_open, finishing, pending, callback, held, press = false, false, false, nil, nil, nil
  wipe()
end

return M
