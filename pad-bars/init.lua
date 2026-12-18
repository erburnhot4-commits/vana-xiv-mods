-- Controller crossbars: two paired single bars or one chord bar. The legacy
-- LT/RT macro tables are retained as the L2/R2 tables, per main job.

local actions = require("src.actions")
local runner = require("src.runner")
local art = require("src.art")

local SETS = {
  { key = "l1", store = "l1", setting = "l1_mask", label = "L1" },
  { key = "r1", store = "r1", setting = "r1_mask", label = "R1" },
  { key = "l2", store = "lt", setting = "l2_mask", label = "L2" },
  { key = "r2", store = "rt", setting = "r2_mask", label = "R2" },
  { key = "l1r1", store = "l1r1", setting = "l1r1_mask", label = "L1+R1" },
  { key = "l2r2", store = "l2r2", setting = "l2r2_mask", label = "L2+R2" },
}
local MASKS = { "l1", "r1", "l2", "r2", "l1r1", "l2r2" }
local MASK_LABELS = { l1 = "L1", r1 = "R1", l2 = "L2", r2 = "R2", l1r1 = "L1+R1", l2r2 = "L2+R2" }
local BUTTONS = { "up", "right", "down", "left", "y", "b", "a", "x" }
local LABELS = { up = "Up", right = "Right", down = "Down", left = "Left", y = "Y", b = "B", a = "A", x = "X" }
local MODIFIERS = { lb = true, rb = true, lt = true, rt = true }
local SLOT = {}
for i, b in ipairs(BUTTONS) do SLOT[b] = i end

local ART_ROUND = 0.16   -- slot corner radius as a fraction of its size; the art PNGs are rounded to the same ratio
local ART_INSET = 0.06   -- art is drawn this fraction of the slot smaller on each side, so a thin ring of the slot's own
                         -- background shows between the art and the frame (raise for a thicker ring, 0 for none)
-- A soft glow behind a held bar's slot names: a baked, heavily feathered elliptical PNG, drawn to the
-- name's measured width (blue = electric-blue light, black = a dark halo, off = none). Each PNG keeps a
-- transparent margin all round (SHADOW_FILL), so its fade always ends inside the image and no edge of the
-- picture is ever visible.
local SHADOW_PATH = { blue = "img/ui/name_glow_blue.png", black = "img/ui/name_glow_black.png" }
local SHADOW_WIDTH = 2.4    -- the visible glow's width as a multiple of the name's measured width
local SHADOW_HEIGHT = 1.9   -- the visible glow's height as a multiple of the name's line height
local SHADOW_MIN = 3.6      -- its least visible width, as a multiple of that line height, for short names
local SHADOW_FILL = 0.70    -- the fraction of each PNG the visible ellipse spans; the rest is padding
local shadow_glows          -- { {text = id, glow = id, h = line height, gh = drawn height} }: fitted from hud.bounds
local shown = {}     -- id -> {action, x, y, size} for the recast shades
local last_sig
-- The picture picker and the saved-sets window load on first use; they are only needed by the editor.
local icon_picker, sets_ui

-- Every HUD element the bars create is tracked here so the bars can be cleared without hud.clear(), which
-- would also remove the icon picker's elements (and their click handlers).
local bar_ids = {}
local bar = {}
for _, kind in ipairs({ "text", "rect", "image", "icon" }) do
  bar[kind] = function(id, spec)
    bar_ids[id] = true
    hud[kind](id, spec)
  end
end
local function clear_bars()
  for id in pairs(bar_ids) do hud.remove(id) end
  bar_ids = {}
end

-- ---- Macros: storage.account.bars[job][set][button] = {name, lines} ----
-- L2 and R2 deliberately keep the stock storage keys "lt" and "rt".

local function job()
  local p = game.player()
  return p and p.main_job and res.job(p.main_job)
end

local function set_of(j, side, create)
  local s = storage.account
  s.bars = s.bars or {}
  if not s.bars[j] then
    if not create then return nil end
    s.bars[j] = {}
  end
  if not s.bars[j][side] then
    if not create then return nil end
    s.bars[j][side] = {}
  end
  return s.bars[j][side]
end

local function macro(store, button)
  local j = job()
  local set = j and set_of(j, store, false)
  return set and set[button]
end

-- ---- Activation masks ----

local function held_mask(p)
  if not p.connected then return nil end
  local b = p.buttons
  local l1, r1, l2, r2 = b.lb, b.rb, b.lt, b.rt
  -- Only the six declared masks are eligible. Mixed shoulder/trigger chords
  -- remain outside the bars' input ownership.
  if (l1 or r1) and (l2 or r2) then return "mixed" end
  if l1 and r1 then return "l1r1" end
  if l1 then return "l1" end
  if r1 then return "r1" end
  if l2 and r2 then return "l2r2" end
  if l2 then return "l2" end
  if r2 then return "r2" end
  return nil
end

local function assignments()
  local counts, owners = {}, {}
  for _, set in ipairs(SETS) do
    local mask = settings.get(set.setting)
    if mask and mask ~= "disabled" then
      counts[mask] = (counts[mask] or 0) + 1
      owners[mask] = set
    end
  end
  local result = {}
  for _, mask in ipairs(MASKS) do
    if counts[mask] == 1 then
      result[mask] = { set = owners[mask] }
    elseif counts[mask] and counts[mask] > 1 then
      result[mask] = { duplicate = true }
    end
  end
  return result
end

local function selected_set(mask, assignment)
  local entry = assignment[mask]
  return entry and entry.set or nil, entry and entry.duplicate or false
end

-- ---- Using a slot ----

input.on_pad(function(e)
  -- The icon picker takes the pad while it is open; the bars do not act (or run macros) meanwhile.
  if icon_picker and icon_picker.is_open() then return nil end
  local pad = input.pad()
  if not settings.get("on") or not pad.connected then return nil end
  -- A previous filter may already own this button. Do not fire a second macro
  -- for the same press; leave the existing capture untouched.
  if e.blocked then return nil end
  if MODIFIERS[e.button] then return true end
  if not SLOT[e.button] then return nil end
  local mask = held_mask(pad)
  if not mask or mask == "mixed" then return nil end
  if e.down then
    local set = selected_set(mask, assignments())
    local m = set and macro(set.store, e.button)
    if m then timer.after(0, function() runner.run_checked(m) end) end
  end
  return true
end)

-- ---- The bars ----

local function opts()
  local scr = hud.screen()
  local u = scr.ui_scale
  return scr, u, math.floor(settings.get("size") * u)
end

-- Above the chat window at its full height by default; Screen Bottom lets the
-- user place the bars against the display edge independently of chat geometry.
local function chat_rect()
  local c = ui.native.rect("chat")
  c = c and (c.room or c)
  if not c or type(c.x) ~= "number" or type(c.y) ~= "number" or type(c.w) ~= "number" then return nil end
  return c
end

local function floor_y(scr, x0, w, anchor, chat)
  if anchor == "chat" and chat and chat.x < x0 + w and chat.x + chat.w > x0 and chat.y < scr.height then
    return chat.y
  end
  return scr.height
end

local function macro_name(m)
  local n = (m.name or ""):match("^%s*(.-)%s*$")
  if n == "" then n = (m.lines[1] or ""):match('"([^"]+)"') or (m.lines[1] or "") end
  return n
end
local function label_of(m) return macro_name(m):sub(1, 9) end
-- The name drawn below a held slot, outside its icon window.
local function slot_name(m) return macro_name(m):sub(1, 10) end

local function draw()
  local pad = input.pad()
  local on = settings.get("on") and pad.connected and job()
  if not on then
    if last_sig then clear_bars() end
    last_sig = nil
    shown = {}
    shadow_glows = nil
    return
  end
  local scr, u, size = opts()
  local active = held_mask(pad)
  local shadow = SHADOW_PATH[settings.get("name_shadow") or "blue"]   -- the glow's PNG, or nil when off
  -- Names under the icons only while a bar is held. "mixed" (a shoulder and a trigger at once) is not
  -- one of the bars, so it shows none. Both bars of a pair are drawn, so both show their names.
  local show_names = active ~= nil and active ~= "mixed"
  local display_masks
  if active == "l2" or active == "r2" then
    display_masks = { "l2", "r2" }
  elseif active == "l1r1" then
    display_masks = { "l1r1" }
  elseif active == "l2r2" then
    display_masks = { "l2r2" }
  else
    -- At rest, keep the shoulder pair (L1/R1) visible; pressing either shoulder keeps
    -- that same paired layout, pressing a trigger switches to the L2/R2 pair, and the
    -- chords use their one bar.
    display_masks = { "l1", "r1" }
  end
  local assigned = assignments()
  local sig_parts = { job(), tostring(active), scr.width, scr.height, u, size, settings.get("offset_y"),
    tostring(shadow) }
  local anchor = settings.get("bottom_anchor") == "screen" and "screen" or "chat"
  local chat = anchor == "chat" and chat_rect() or nil
  sig_parts[#sig_parts + 1] = anchor
  if anchor == "chat" and chat then
    sig_parts[#sig_parts + 1] = table.concat({ tostring(chat.x), tostring(chat.y), tostring(chat.w),
      tostring(chat.h or "") }, ",")
  end
  for _, mask in ipairs(display_masks) do
    local set, duplicate = selected_set(mask, assigned)
    sig_parts[#sig_parts + 1] = mask .. ":" .. (set and set.key or (duplicate and "duplicate" or "disabled"))
    for _, b in ipairs(BUTTONS) do
      local m = set and macro(set.store, b)
      sig_parts[#sig_parts + 1] = m and ((m.name or "") .. "\n" .. table.concat(m.lines, "|") .. "\n" .. art.sig(m)) or "-"
    end
  end
  local sig = table.concat(sig_parts, ";")
  if sig ~= last_sig then
    last_sig = sig
    clear_bars()
    shown = {}
    shadow_glows = nil
    local gap = math.floor(size * 0.15)
    local d = size + gap          -- a diamond's arm
    local dw = 2 * d + size       -- a diamond's width
    local side_w = 2 * dw + 2 * gap
    local between = 6 * gap
    -- Every view shares the idle four-diamond canvas. Chords occupy exactly
    -- diamonds 2 and 3, rather than recentering a narrower two-diamond group.
    local total = 2 * side_w + between
    local x0 = math.floor((scr.width - total) / 2)
    local name_size = 0.66 * size / (46 * u)                     -- the name under a slot
    local name_h = math.ceil(16 * name_size * u)
    local name_gap = math.floor(3 * u)                           -- between the icon window and its name
    local glow_h = math.ceil(name_h * SHADOW_HEIGHT / SHADOW_FILL)
    -- Room for the bottom slot's name, and for the glow's transparent margin above and below it.
    local name_extra = math.floor(2 * u)
    if shadow then name_extra = math.max(name_extra, math.ceil((glow_h - name_h) / 2) + math.floor(u)) end
    local h = 2 * d + size + name_gap + name_h + name_extra
    local frame_margin = 1
    local heading_margin = 18 * u
    local desired_y = floor_y(scr, x0, total, anchor, chat) - settings.get("offset_y") * u - h - frame_margin
    local max_y = math.max(0, scr.height - h - frame_margin)
    local min_y = math.min(heading_margin, max_y)
    local y0 = math.max(min_y, math.min(desired_y, max_y))
    local spots = { up = { 1, 0 }, right = { 2, 1 }, down = { 1, 2 }, left = { 0, 1 } }
    local chord = active == "l1r1" or active == "l2r2"
    for si, mask in ipairs(display_masks) do
      local bases = chord and { dw + 2 * gap, side_w + between } or
        { (si - 1) * (side_w + between), (si - 1) * (side_w + between) + dw + 2 * gap }
      local set, duplicate = selected_set(mask, assigned)
      local lit = active == nil or active == mask
      local title = MASK_LABELS[mask] .. (duplicate and " — duplicate; inactive" or "")
      local title_x = chord and (x0 + total / 2) or
        (x0 + (si - 1) * (side_w + between) + side_w / 2)
      bar.text(mask .. "_t", { x = title_x, y = y0 - heading_margin, text = title, size = 0.8, align = "center",
        colour = lit and { 235, 220, 170 } or { 140, 140, 150 }, outline = { 0, 0, 0, 200 } })
      for di = 1, 2 do
        local dx = x0 + bases[di]
        for k = 1, 4 do
          local b = BUTTONS[(di - 1) * 4 + k]
          local pos = spots[BUTTONS[k]]
          local x, y = dx + pos[1] * d, y0 + pos[2] * d
          local id = mask .. "_" .. b
          local m = set and macro(set.store, b)
          local act = m and actions.of(m)
          local path = m and art.path(m)                                 -- FFXIV-style art, when mapped
          local native = m and m.icon_style ~= "text" and art.icon(m, act) or nil  -- native XI icon
          -- Slot and frame exactly as in builder.1; only the action picture is new.
          local rr = ART_ROUND * size                                    -- corner radius, same ratio as the baked art
          bar.rect(id, { x = x, y = y, w = size, h = size, round = rr, layer = 1,
            colour = m and (lit and { 22, 26, 40, 225 } or { 22, 26, 40, 150 }) or { 14, 16, 24, lit and 150 or 90 },
            tip = m and { title = m.name ~= "" and m.name or label_of(m), text = table.concat(m.lines, "\n") } or nil })
          -- The frame is drawn over FFXIV art (layer 3) so the art sits inside it; without art it stays behind.
          bar.rect(id .. "_f", { x = x - 1, y = y - 1, w = size + 2, h = size + 2, round = rr + 1, line = 1.5 * u,
            layer = path and 3 or 0, colour = active == mask and { 196, 160, 86, 235 } or { 80, 84, 96, 140 } })
          if path then
            -- FFXIV-style action art sits inside the slot, leaving a thin ring of the slot's background visible
            -- (so the bar reads as UI, not game). Its PNG corners are rounded, concentric with the slot's.
            local inset = math.max(2, math.floor(size * ART_INSET + 0.5))
            bar.image(id .. "_img", { path = path, x = x + inset, y = y + inset, w = size - 2 * inset, h = size - 2 * inset,
              layer = 2, colour = lit and { 255, 255, 255, 255 } or { 150, 150, 150, 140 } })
          elseif native then
            -- The native icon is centred in the icon window, both ways.
            local isz = math.floor(size * 0.7)
            local off = math.floor((size - isz) / 2 + 0.5)
            bar.icon(id .. "_i", { x = x + off, y = y + off, size = isz, kind = native.kind, id = native.id,
              layer = 2, colour = { 150, 150, 150 } })   -- as in builder.1 (its expression always gave this grey)
          elseif m then
            bar.text(id .. "_l", { x = x + size / 2, y = y + (size - 16 * 0.7 * size / 46) / 2, text = label_of(m),
              size = 0.7 * size / (46 * u), align = "center", colour = { 240, 240, 245 }, outline = { 0, 0, 0, 220 },
              layer = 4 })
          end
          -- Held bar: the action's name below its icon window (never for a slot whose picture is its label).
          if show_names and m and (path or native) then
            local label = slot_name(m)
            local tx, ty = x + size / 2, y + size + name_gap
            if shadow then
              -- A glow behind the name (layer 3, under the text at 4). The width is a rough fit here
              -- and becomes exact on the next frame, from the drawn text's real bounds. The drawn box
              -- is larger than the visible glow by SHADOW_FILL, so the picture's padding, not a crop,
              -- is what sits at the box's edge.
              local gw = math.max(name_h * SHADOW_MIN, #label * name_h * 0.55 * SHADOW_WIDTH) / SHADOW_FILL
              bar.image(id .. "_ng", { path = shadow, x = tx - gw / 2,
                y = ty + name_h / 2 - glow_h / 2, w = gw, h = glow_h, layer = 3,
                colour = lit and { 255, 255, 255, 255 } or { 255, 255, 255, 110 } })
              shadow_glows = shadow_glows or {}
              shadow_glows[#shadow_glows + 1] = { text = id .. "_n", glow = id .. "_ng", h = name_h, gh = glow_h }
            end
            bar.text(id .. "_n", { x = tx, y = ty, text = label,
              size = name_size, align = "center", colour = lit and { 236, 236, 242 } or { 150, 150, 158 },
              outline = { 0, 0, 0, 225 }, layer = 4 })
          end
          -- The recast shade follows the macro's first action whatever picture the slot shows.
          if act then shown[id] = { action = act, x = x, y = y, size = size } end
        end
      end
    end
  end
  -- The name text's real width is only known once it has been drawn: fit the glow pills to it on
  -- the next frame (hud.bounds), then leave them alone until the bars rebuild.
  if shadow_glows then
    local bounds = hud.bounds
    if not bounds then
      shadow_glows = nil            -- a client without hud.bounds keeps the estimated width
    else
      local ready = true
      for _, g in ipairs(shadow_glows) do
        local b = bounds(g.text)
        if b then
          local gw = math.max(b.w * SHADOW_WIDTH, g.h * SHADOW_MIN) / SHADOW_FILL
          hud.set(g.glow, { x = b.x + b.w / 2 - gw / 2, y = b.y + b.h / 2 - g.gh / 2, w = gw, h = g.gh })
        else
          g.tries = (g.tries or 0) + 1
          if g.tries < 4 then ready = false end
        end
      end
      if ready then shadow_glows = nil end
    end
  end
  -- Recast shades, as Hotbars draw them.
  local r = game.recasts()
  for id, s in pairs(shown) do
    local left, frac = actions.recast(s.action, r)
    if left > 0 then
      bar.rect(id .. "_r", { x = s.x, y = s.y, w = s.size, h = math.max(2, s.size * frac), round = ART_ROUND * s.size,
        colour = { 0, 0, 0, 165 }, layer = 3 })
      local secs = math.ceil(left)
      bar.text(id .. "_c", { x = s.x + s.size / 2, y = s.y + s.size * 0.24, text = secs >= 60 and
        ("%d:%02d"):format(secs // 60, secs % 60) or tostring(secs), size = s.size / (52 * u), align = "center",
        colour = { 255, 236, 180 }, outline = { 0, 0, 0 }, layer = 4 })
    else
      hud.remove(id .. "_r")
      hud.remove(id .. "_c")
    end
  end
end

events.on("frame", draw)

-- ---- The editor ----

local WIN = "editor"
local BWIN = "builder"
local view = { set = 1, slot = 1 }
local EDITOR_BUTTONS = { "Build", "Icon", "Save", "Clear", "Sets", "Close" }
local ICON_STYLES = { "auto", "native", "text" }

local function close_tools()
  if icon_picker then icon_picker.close() end
  if sets_ui then sets_ui.close() end
end

local function split_lines(text)
  local out = {}
  for l in (text or ""):gmatch("[^|]+") do
    l = l:match("^%s*(.-)%s*$")
    if l ~= "" then out[#out + 1] = l end
  end
  return out
end

local function rows()
  local out = {}
  for _, b in ipairs(BUTTONS) do
    local m = macro(SETS[view.set].store, b)
    out[#out + 1] = { LABELS[b], m and label_of(m) or "" }
  end
  return out
end

-- Refreshes the tabs, slot list and heading only, so text typed into Name/Lines
-- (or lines just placed there by the builder) is kept.
local function refresh_list()
  if not ui.is_open(WIN) then return end
  local set = SETS[view.set]
  ui.update(WIN, "tabs", { at = view.set })
  ui.update(WIN, "slots", { rows = rows(), at = view.slot })
  ui.update(WIN, "where", { text = ("%s, %s for %s"):format(set.label, LABELS[BUTTONS[view.slot]], job() or "?") })
end

-- "Picture: Cure II (XIV art)" / "(XI icon)" / "Automatic from macro".
local function icon_text(icon)
  if not icon then return "Picture: Automatic from macro" end
  local how = icon.art == "xiv" and " (XIV art)" or (icon.art == "xi" and " (XI icon)" or "")
  return "Picture: " .. (icon.name or "?") .. how
end

local function refresh()
  if not ui.is_open(WIN) then return end
  local m = macro(SETS[view.set].store, BUTTONS[view.slot])
  refresh_list()
  ui.update(WIN, "name", { text = m and m.name or "" })
  ui.update(WIN, "lines", { text = m and table.concat(m.lines, " | ") or "" })
  ui.update(WIN, "icon_style", { at = m and m.icon_style == "native" and 2 or (m and m.icon_style == "text" and 3 or 1) })
  view.icon = art.pick(m)
  ui.update(WIN, "icon_name", { text = icon_text(view.icon) })
end

-- ---- The macro builder ----
-- Picks real actions from the player's own spells, abilities, items and so on, and
-- writes the macro lines into the editor's Lines box. Save is still a separate step.

local builder   -- src.builder is only needed by the editor, so it loads on first use
local B = { kind = "ma", pick = nil, named = nil, target = "t", results = {}, catalog = {},
  category = "All", categories = { "All" }, page = 1, pages = 1, total = 0, at = 1, scratch = {}, mode = 1,
  existing_name = "", existing_lines = {} }

-- The Blue Mage spell set can change with the job, so a cached set must not outlive it.
events.on("job_change", function() if builder then builder.reset_blue() end end)

local function target_choices()
  local t = B.pick and B.pick.targets or 0
  local name = B.pick and B.pick.name
  local choices = builder.targets_for(B.kind, name, t)
  local labels = {}
  for _, c in ipairs(choices) do labels[#labels + 1] = c[2] end
  return choices, labels
end

local function built_line()
  if not B.pick then return nil end
  return builder.command({ kind = B.kind, name = B.pick.name, target = B.target })
end

local function page_results()
  B.results, B.page, B.pages, B.total = builder.paginate(B.catalog, B.page, B.category)
  B.at = 1
end

local function load_catalog()
  B.catalog = builder.find(B.kind, "")
  B.categories = builder.categories(B.catalog)
  B.category, B.page, B.pick, B.target = "All", 1, nil, "t"
  page_results()
end

local function refresh_builder()
  if not ui.is_open(BWIN) then return end
  local rows_out = {}
  for _, e in ipairs(B.results) do
    local cells = e.cells or {}
    rows_out[#rows_out + 1] = { e.name, cells[1] or "", cells[2] or "", icon = e.icon }
  end
  ui.update(BWIN, "type", { at = builder.index(B.kind) })
  local category_at, pages = 1, {}
  for i, name in ipairs(B.categories) do if name == B.category then category_at = i end end
  for i = 1, B.pages do pages[i] = ("%d / %d"):format(i, B.pages) end
  ui.update(BWIN, "category", { items = B.categories, at = category_at })
  ui.update(BWIN, "page", { items = pages, at = B.page })
  ui.update(BWIN, "count", { text = ("%d actions · page %d of %d"):format(B.total, B.page, B.pages) })
  ui.update(BWIN, "found", { rows = rows_out, at = B.at, columns = builder.columns(B.kind) })
  local line = built_line()
  ui.update(BWIN, "picked", { text = line and ("Builds: " .. line) or "Pick an action from the list." })
  local choices, labels = target_choices()
  local at = 1
  for i, c in ipairs(choices) do if c[1] == B.target then at = i break end end
  ui.update(BWIN, "target", { items = labels, at = at })
  ui.update(BWIN, "mode", { at = B.mode })
  ui.update(BWIN, "scratch", { text = #B.scratch > 0 and ("Macro so far: " .. table.concat(B.scratch, " | ")) or "Macro so far: (empty)" })
end

local function open_builder()
  builder = builder or require("src.builder")
  B.existing_name = ui.get(WIN, "name").text or ""
  B.existing_lines = split_lines(ui.get(WIN, "lines").text)
  builder.reset_blue()
  builder.reset_mods()
  B.scratch, B.pick, B.named, B.kind, B.mode = {}, nil, nil, "ma", 1
  B.target = "t"
  load_catalog()
  ui.window(BWIN, {
    title = "Build a slot macro", width = 470,
    help = "Pick an action, choose a target, press Add action. Use for slot returns to the editor. Save is still separate.",
    elements = {
      { type = "dropdown", id = "type", label = "Action type", items = builder.LABELS, at = 1 },
      { type = "dropdown", id = "category", label = "Category", items = { "All" }, at = 1 },
      { type = "choice", id = "page", label = "Page", items = { "1 / 1" }, at = 1 },
      { type = "text", id = "count", text = "" },
      { type = "list", id = "found", rows = {}, height = 7, columns = builder.columns("ma"),
        tip = "Use the d-pad to scroll. Enter picks a row." },
      { type = "text", id = "picked", text = "Pick an action from the list." },
      { type = "dropdown", id = "target", label = "Target", items = { "(none)" }, at = 1 },
      { type = "choice", id = "mode", label = "Apply as", items = { "Replace first", "Append", "Replace all" }, at = 1 },
      { type = "text", id = "scratch", text = "Macro so far: (empty)" },
      { type = "buttons", id = "bbtn", items = { "Add action", "Use for slot", "Back" } },
      { type = "buttons", id = "wbtn", items = { "1s", "2s", "3s", "CT" },
        tip = "Wait 1, 2 or 3 seconds, or CT: wait until the cast in progress ends." },
    },
  })
  ui.open(BWIN)
  refresh_builder()
end

ui.on(BWIN, function(_, e)
  if e.kind == "set" and e.id == "type" then
    if not builder.TYPES[e.index] then return end
    B.kind = builder.TYPES[e.index].kind
    B.pick, B.target = nil, "t"
    load_catalog()
    refresh_builder()
  elseif e.kind == "set" and e.id == "category" then
    if not B.categories[e.index] then return end
    B.category, B.page, B.pick, B.target = B.categories[e.index], 1, nil, "t"
    page_results()
    refresh_builder()
  elseif e.kind == "set" and e.id == "page" then
    B.page, B.pick, B.target = e.index, nil, "t"
    page_results()
    refresh_builder()
  elseif e.kind == "select" and e.id == "found" then
    B.at = e.index
    B.pick = B.results[e.index]
    B.target = B.pick and B.pick.target or ""
    refresh_builder()
  elseif e.kind == "set" and e.id == "target" then
    local choices = target_choices()
    if choices[e.index] then B.target = choices[e.index][1] end
    refresh_builder()
  elseif e.kind == "set" and e.id == "mode" then
    B.mode = e.index
    refresh_builder()
  elseif e.kind == "press" and e.id == "wbtn" then
    -- The four waits: fixed seconds, and CT = wait for the cast to end (runner.lua polls game.cast()).
    local wait = ({ "1", "2", "3", "cast" })[e.index]
    if wait then
      B.scratch[#B.scratch + 1] = "/wait " .. wait
      refresh_builder()
    end
  elseif e.kind == "press" and e.id == "bbtn" then
    if e.index == 1 then
      local line = built_line()
      if line then
        B.scratch[#B.scratch + 1] = line
        B.named = B.named or B.pick
      end
      refresh_builder()
    elseif e.index == 2 then
      if #B.scratch == 0 then
        ui.update(BWIN, "picked", { text = "Pick an action and press Add action first." })
        return
      end
      if job() ~= view.job then
        ui.close(BWIN)
        close_tools()
        ui.close(WIN)
        chat.add("Pad Bars: job changed while editing. Reopen the editor; no macros were changed.")
        return
      end
      local old = B.existing_lines
      local final = {}
      if B.mode == 2 then
        for _, l in ipairs(old) do final[#final + 1] = l end
        for _, l in ipairs(B.scratch) do final[#final + 1] = l end
      elseif B.mode == 1 then
        for _, l in ipairs(B.scratch) do final[#final + 1] = l end
        for i = 2, #old do final[#final + 1] = old[i] end
      else
        for _, l in ipairs(B.scratch) do final[#final + 1] = l end
      end
      if #final > 0 then
        local name = B.existing_name
        if name == "" and B.named then name = B.named.title or B.named.name or "" end
        ui.update(WIN, "name", { text = name })
        ui.update(WIN, "lines", { text = table.concat(final, " | ") })
      end
      ui.close(BWIN)
      -- The lines are now in the editor's inputs; Save commits them.
      refresh_list()
    else
      -- Back: leave the editor's inputs as they were.
      ui.close(BWIN)
      refresh_list()
    end
  end
end)

local function open()
  view.job = job()
  ui.window(WIN, {
    title = "Pad Bars", width = 460,
    help = "Pick a slot, then Build a macro or type its lines (separate them with |) and Save. Icon picks a picture for the slot; Sets saves and restores a job's slots or fills empty ones from your spells, abilities or items. Hold L1/R1, L2/R2, or a matching shoulder/trigger chord to use its bar.",
    elements = {
      { type = "tabs", id = "tabs", items = { "L1", "R1", "L2", "R2", "L1+R1", "L2+R2" }, at = view.set },
      { type = "list", id = "slots", rows = rows(), height = 8, at = view.slot,
        columns = { { title = "Button", width = 70 }, { title = "Macro" } } },
      { type = "text", id = "where", text = "" },
      { type = "input", id = "name", label = "Name", text = "", max = 24 },
      { type = "choice", id = "icon_style", label = "HUD icon", at = 1,
        items = { "XIV (native fallback)", "Native XI", "Macro label" } },
      { type = "text", id = "icon_name", text = "Picture: Automatic from macro" },
      { type = "input", id = "lines", label = "Lines (separate with |)", text = "", max = 600,
        tip = 'Example: /ma "Aero" <t> | /wait 1 | /p Aero!' },
      { type = "buttons", id = "btn", items = EDITOR_BUTTONS },
    },
  })
  ui.open(WIN)
  refresh()
end

ui.on(WIN, function(_, e)
  if e.kind == "set" and e.id == "tabs" then
    view.set = e.index
    refresh()
  elseif e.kind == "select" and e.id == "slots" then
    view.slot = e.index
    refresh()
  elseif e.kind == "press" and e.id == "btn" then
    local action = EDITOR_BUTTONS[e.index]
    view.slot = ui.get(WIN, "slots").at or view.slot
    local j = job()
    if action == "Close" or not j then
      ui.close(BWIN)
      close_tools()
      ui.close(WIN)
      return
    elseif j ~= view.job then
      ui.close(BWIN)
      close_tools()
      ui.close(WIN)
      chat.add("Pad Bars: job changed while editing. Reopen the editor; no macros were changed.")
      return
    elseif action == "Build" then
      open_builder()
      return
    elseif action == "Icon" then
      if ui.is_open(BWIN) then
        chat.add("Pad Bars: close the macro builder before choosing a picture.")
        return
      end
      -- The picker is drawn on the HUD, which windows cover, so the editor closes while it is open. What was
      -- typed (and the HUD icon choice) is put back when the editor reopens; nothing is saved by this.
      local keep = { name = ui.get(WIN, "name").text or "", lines = ui.get(WIN, "lines").text or "",
        style = ui.get(WIN, "icon_style").at or 1, job = view.job, icon = view.icon }
      ui.close(WIN)
      icon_picker = icon_picker or require("src.icon_picker")
      icon_picker.open(function(status, icon)
        if job() ~= keep.job then
          chat.add("Pad Bars: job changed while choosing a picture. Reopen the editor; no macros were changed.")
          return
        end
        open()
        ui.update(WIN, "name", { text = keep.name })
        ui.update(WIN, "lines", { text = keep.lines })
        ui.update(WIN, "icon_style", { at = keep.style })
        if status == "pick" then
          view.icon = icon
        elseif status == "auto" then
          view.icon = nil
        else
          view.icon = keep.icon
        end
        ui.update(WIN, "icon_name", { text = icon_text(view.icon) })
      end)
      return
    elseif action == "Sets" then
      sets_ui = sets_ui or require("src.profile_ui")
      sets_ui.open(function() refresh() end)
      return
    end
    local set = set_of(j, SETS[view.set].store, true)
    local b = BUTTONS[view.slot]
    if action == "Save" then
      local lines = split_lines(ui.get(WIN, "lines").text)
      if #lines > 0 then
        -- Keep any metadata already on the slot (and fields saved by other versions): changing the
        -- picture never rewrites the macro lines. A manual save also ends "refreshable" generation.
        local saved = {}
        for key, value in pairs(set[b] or {}) do saved[key] = value end
        saved.name = (ui.get(WIN, "name").text or ""):match("^%s*(.-)%s*$")
        saved.lines = lines
        saved.icon_style = ICON_STYLES[ui.get(WIN, "icon_style").at or 1] or "auto"
        saved.pbe_icon = view.icon
        saved.pbe_generated = nil
        set[b] = saved
      end
    else
      set[b] = nil
    end
    storage.save()
    refresh()
  end
end)

-- Game windows that //padbars closes first, so they are not in the way of the editor. The game gives mods no
-- call to close one, so Escape is pressed (input.capture) while one is open, and only then.
local CLOSE_FIRST = { settings = true }

local function game_windows()
  local ok, names = pcall(ui.native.windows)
  return ok and type(names) == "table" and names or {}
end

commands.register("padbars", function(arg)
  if arg == "windows" then
    -- A help for finding a window's name: lists the game windows that are open now.
    local names = game_windows()
    chat.add("Pad Bars: open game windows: " .. (#names == 0 and "none" or table.concat(names, ", ")))
    return
  end
  local tries = 0
  while tries < 6 do
    local open_now = false
    for _, name in ipairs(game_windows()) do
      if CLOSE_FIRST[name] then open_now = true end
    end
    if not open_now then break end
    input.press("escape")
    tries = tries + 1
    sleep(0.15)
  end
  if ui.is_open(BWIN) then ui.close(BWIN) end
  close_tools()
  if ui.is_open(WIN) then ui.close(WIN) else open() end
end)
