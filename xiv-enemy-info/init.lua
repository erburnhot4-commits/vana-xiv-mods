-- XIV Enemy Info: zone-scoped loot/weakness lookup using data converted from
-- XivUI's tables (permission granted by the maintainer). Hud-only, no permissions.

local hud = require("src.hud_diff").new(hud)
local style = require("src.style")
local Tooltip = require("src.tooltip")
local X = require("src.xiv")

local C = style.colour
local tip = Tooltip.new("ei", { hud = hud })
local CAT = { d = "Drops", g = "Gil", s = "Steal", p = "Despoil", c = "Crystal", r = "Content Rewards" }
local CAT_ORDER = { d = 1, s = 2, p = 3, g = 4, c = 5, r = 6 }
local RANK_PCT = { 150, 130, 115, 100, 85, 70, 60, 50, 40, 30, 25, 20, 15, 10, 5 }
-- XIV status ids from ff11/status-leftovers.md, shipped as img/xiv/<id>.png (the icon file key):
-- [1] the weakness icon (XIV's "down"), [2] the resistance icon (XIV's "up"; immunity shares it).
local ELEM_ICON = { Fire = { 1137, 520 }, Ice = { 2465, 525 }, Wind = { 1052, 522 }, Earth = { 1053, 524 },
  Lightning = { 1026, 523 }, Water = { 1025, 521 }, Light = { 4164, 1712 }, Dark = { 3323, 1713 } }
local STATUS_ICON = { Slow = { 9, 1352 }, Gravity = { 14, 1350 }, Bind = { 13, 1351 }, Blind = { 15, 4960 },
  Silence = { 7, 1353 }, Sleep = { 3, 4957 }, Stun = { 2, 1349 }, Poison = { 18, 640 }, Paralyze = { 17, 4958 },
  Petrify = { 1, 450 }, Terror = { 66, 4959 } }
-- Elegy is not tracked at all. Requiem has no XIV icon, so it keeps its immunity in the window only.
local STATUS_HIDDEN, STATUS_NO_ICON = { Elegy = true }, { Requiem = true }
local MAX_LINES = 30

local zone_key, zone_data = nil, nil
local attempted_zone, retry_at = nil, 0
local panel_open, started, shown = false, false, false
local last_sig
-- What the last immediate draw was for: the target, the bag's panel and the target bar the row
-- sits on. The 0.25 s tick below reconciles; this turns the row over at once when any changes.
local pulse_key
local target_name
local bag_x, bag_y, bag_size = 0, 0, 0
local weak_icons = { 0, 0 }
-- Pixel extents other mods read: row_ext = distance from the target bar's right edge to the left end of
-- the weakness row (it includes the distance text); bag_ext = how far the bag reaches past the bar's right edge.
local row_ext, bag_ext = 0, 0
mods.provide("icon_units", function()
  if not settings.get("on") or not settings.get("show_weak") then return nil end
  -- The weakness icon's side in UI units: 18 at the 100% size, 23.9 at the default 133%. The
  -- target bar takes 4/3 of it as its status slot height, whose 3:4 width is then this same side.
  return 18 * ((tonumber(settings.get("weak_size")) or 133) / 100)
end)
mods.provide("row_extent", function() return row_ext end)
mods.provide("bag_extent", function() return bag_ext end)

local function sanitize(s)
  return (tostring(s or ""):lower():gsub("[^a-z0-9]+", "_"))
end

-- XivUI's zone files drop apostrophes (Ru'Aun -> ruaun, Pso'Xja -> psoxja),
-- while the client's display name keeps them. Try both spellings.
local function zone_keys(name)
  local out = { sanitize(name) }
  local no_apostrophe = tostring(name or ""):gsub("['`]", "")
  local k = sanitize(no_apostrophe)
  if k ~= out[1] then out[#out + 1] = k end
  local no_dots = tostring(name or ""):gsub("['`. ]", "")
  k = sanitize(no_dots)
  if k ~= out[1] and k ~= out[#out] then out[#out + 1] = k end
  -- Some tables drop a leading "The" (the client's display name has it).
  local no_the = out[1]:gsub("^the_", "")
  if no_the ~= out[1] and no_the ~= "" then out[#out + 1] = no_the end
  return out
end

local zone_files
local function compact(s)
  return tostring(s or ""):lower():gsub("[^a-z0-9]+", "")
end

-- XivUI's file names and the client's display names can differ in punctuation
-- (Ru'Aun / Ruaun, Pso'Xja / Psoxja). The folder index catches those without
-- guessing every spelling.
local function zone_index()
  if zone_files then return zone_files end
  local index = {}
  local ok, names = pcall(fs.list, "data/zones")
  if ok and type(names) == "table" then
    for _, name in ipairs(names) do
      local base = tostring(name):match("([^/]+)$") or tostring(name)
      local stem = base:gsub("%.json$", "")
      if base:match("%.json$") and stem ~= "" then
        local key = compact(stem)
        index[key] = stem
        local no_the = key:gsub("^the", "")
        if no_the ~= key and no_the ~= "" then index[no_the] = index[no_the] or stem end
      end
    end
    zone_files = index
  end
  -- A failed directory read must not become a permanent empty index.
  return index
end

local function read_zone(key)
  local ok, raw = pcall(fs.read, "data/zones/" .. key .. ".json")
  if not ok or not raw then return nil end
  local decoded, data = pcall(json.decode, raw)
  if decoded and type(data) == "table"
      and type(data.loot) == "table" and type(data.weak) == "table" then
    return data
  end
end

local function load_zone(force)
  local z = game.zone()
  if not z then
    zone_key, zone_data, attempted_zone, retry_at = nil, nil, nil, 0
    panel_open, target_name, last_sig = false, nil, nil
    return
  end
  if force then zone_files = nil end
  local keys = zone_keys(res.zone(z))
  local primary = keys[1]
  local identity = tostring(z) .. ":" .. primary
  if not force and identity == zone_key then return end
  if not force and identity == attempted_zone and clock() < retry_at then return end
  zone_key, zone_data = nil, nil
  attempted_zone, retry_at = identity, clock() + 2
  local data, stem_listed
  for _, key in ipairs(keys) do
    data = read_zone(key)
    if data then break end
  end
  if not data then
    local idx = zone_index()
    local c = compact(res.zone(z))
    local stem = idx[c] or idx[c:gsub("^the", "")]
    for _, key in ipairs(keys) do if idx[compact(key)] then stem_listed = true end end
    if stem then stem_listed = true; data = read_zone(stem) end
  end
  -- Commit only a successful decode; failures retry, but not every 250 ms tick.
  if data then zone_key, zone_data = identity, data
  elseif zone_files ~= nil and not (stem_listed) then
    -- The folder index read fine and has no file for this zone (towns and many field zones
    -- ship none): remember that until zone change or //ei reload instead of retrying forever.
    retry_at = math.huge
  end
  panel_open, target_name = false, nil
  tip:hide()
  last_sig = nil
end

events.on("zone_change", function()
  -- Invalidate immediately, but leave file I/O to the lookup timer.
  zone_key, zone_data, attempted_zone, retry_at = nil, nil, nil, 0
  zone_files = nil
  panel_open, target_name, last_sig, shown = false, nil, nil, false
  pulse_key = nil
  row_ext, bag_ext = 0, 0
  hud.hide()
end)

local function ensure()
  if started then return end
  bag_size = style.px(22)
  hud.image("ei_bag", { x = 0, y = 0, w = bag_size, h = bag_size,
    path = "img/bag.png", layer = 20, visible = false })
  hud.rect("ei_panel_bg", { x = 0, y = 0, w = 200, h = 20, round = style.px(3),
    colour = C.bg, layer = 20, visible = false })
  hud.text("ei_panel_text", { x = 0, y = 0, text = "", size = 0.9,
    colour = C.text, outline = C.outline, layer = 21, visible = false })
  -- One handler: a second hud.on would replace the first. Click toggles the
  -- panel; mouse events drive the shared tooltip directly.
  hud.on("ei_bag", function(_, e)
    if e.kind == "click" then
      panel_open = not panel_open
      last_sig = nil
    elseif e.kind == "mouse_enter" then
      if target_name then
        local u = hud.screen().ui_scale
        tip:show({ title = target_name, text = "Click or press Start for drops & weakness" }, e.x + 14 * u, e.y + 16 * u)
      else
        tip:hide()
      end
    elseif e.kind == "mouse_leave" then
      tip:hide()
    end
  end)
  started = true
end

local function set_visible(on)
  hud.set("ei_bag", { visible = on })
  if not on or not panel_open then
    hud.set("ei_panel_bg", { visible = false })
    hud.set("ei_panel_text", { visible = false })
    for r = 1, 2 do
      for i = 1, weak_icons[r] do hud.set("ei_w" .. r .. "_" .. i, { visible = false }) end
    end
    if not on then tip:hide() end
  end
  shown = on
end

local function hide()
  hud.hide()
  row_ext, bag_ext = 0, 0
  shown, target_name = false, nil
  tip:hide()
  last_sig = nil
end

-- A weakness entry as text, colour and severity. Status entries carry the
-- status name in e.elem; their value encodes the tier (value % 100 - 20).
local function rank_pct(v)
  local idx = math.max(1, math.min(#RANK_PCT, v + 4))
  return RANK_PCT[idx]
end

local function weak_info(e)
  local name = e.elem or "?"
  if e.src == "t" then
    -- The status table's exact value encoding is not documented; keep the
    -- weak / resist / immune classification and avoid printing a made-up
    -- percentage over it.
    local rank = (e.value % 100) - 20
    if rank >= 11 then return { label = name .. " immune", kind = "immune", pct = 0 } end
    local pct = rank_pct(rank)
    if pct >= 100 then return { label = name .. " weak", kind = "weak", pct = pct } end
    return { label = name .. " resist", kind = "resist", pct = pct }
  end
  local pct = e.src == "d" and e.value or rank_pct(e.value)
  if pct < 0 then return { label = name .. " absorb", kind = "absorb", pct = pct } end
  if pct == 0 then return { label = name .. " immune", kind = "immune", pct = 0 } end
  if pct == 100 then return nil end
  if pct > 100 then return { label = name .. " weak", kind = "weak", pct = pct } end
  return { label = name .. " resist", kind = "resist", pct = pct }
end

-- The tooltip's second line: the value as the strip's own classification.
local function tip_text(info)
  if info.kind == "immune" then return "immune" end
  return info.kind .. " " .. tostring(info.pct) .. "%"
end

-- The weakness/resist pairs are different coloured pictures (XIV's down / up art), so they are drawn as
-- they are: tinting them red/blue/teal put a wash over the art and hid its own colours.
local ICON_INK = { 255, 255, 255, 255 }

local function short(s, n)
  s = tostring(s)
  if #s <= n then return s end
  return s:sub(1, n - 1) .. "..."
end

local function panel_lines(loot, weak)
  local lines = {}
  if loot and loot.items and #loot.items > 0 then
    local groups = {}
    for _, it in ipairs(loot.items) do
      local cat = it.cat or "d"
      groups[cat] = groups[cat] or {}
      groups[cat][#groups[cat] + 1] = it
    end
    local order = {}
    for k in pairs(groups) do order[#order + 1] = k end
    table.sort(order, function(a, b) return (CAT_ORDER[a] or 99) < (CAT_ORDER[b] or 99) end)
    -- Leave room for the weakness section; a long drop table must not push it out.
    local budget, omitted = 10, 0
    for _, cat in ipairs(order) do
      lines[#lines + 1] = CAT[cat] or cat
      for _, it in ipairs(groups[cat]) do
        if budget > 0 then
          local rate = ""
          if it.rate and it.rate ~= "" then
            rate = "  " .. it.rate .. (cat == "g" and " gil" or "%")
          end
          lines[#lines + 1] = "  " .. short(it.name, 34) .. rate
          budget = budget - 1
        else
          omitted = omitted + 1
        end
      end
    end
    if omitted > 0 then lines[#lines + 1] = ("  ... %d more drops"):format(omitted) end
  end
  do
    -- The window keeps only the statuses the enemy is immune to; weaknesses and resistances moved
    -- to the icon rows under the bar. Nothing at all when there are none (the bag still opens for
    -- the drops).
    local immune = {}
    for _, e in ipairs(weak or {}) do
      if e.src == "t" and not STATUS_HIDDEN[e.elem] then
        local info = weak_info(e)
        if info and info.kind == "immune" then immune[#immune + 1] = tostring(e.elem or "?") end
      end
    end
    if #immune > 0 then
      table.sort(immune)
      if #lines > 0 then lines[#lines + 1] = "" end
      lines[#lines + 1] = "Immune: " .. table.concat(immune, ", ")
    end
  end
  if #lines > MAX_LINES then
    local old = #lines
    for i = old, MAX_LINES, -1 do lines[i] = nil end
    lines[MAX_LINES] = ("  ... %d more lines"):format(old - MAX_LINES + 1)
  end
  return lines
end

local function text_len(s)
  local ok, n = pcall(utf8.len, s)
  return ok and n or #s
end

-- Word-wraps every line to max_chars so the panel can be sized from what is really drawn
-- (a wrapped or over-long line used to spill out of the fixed-height background).
local function wrap_lines(lines, max_chars)
  local out = {}
  for _, line in ipairs(lines) do
    if text_len(line) <= max_chars then
      out[#out + 1] = line
    else
      local indent = line:match("^(%s*)") or ""
      local cur = ""
      for word in line:gmatch("%S+") do
        while text_len(word) > max_chars - #indent do
          local take = math.max(1, max_chars - #indent)
          if cur ~= "" then out[#out + 1] = cur; cur = "" end
          out[#out + 1] = indent .. word:sub(1, take)
          word = word:sub(take + 1)
        end
        local cand = cur == "" and (indent .. word) or (cur .. " " .. word)
        if text_len(cand) > max_chars and cur ~= "" then
          out[#out + 1] = cur
          cur = indent .. "  " .. word
        else
          cur = cand
        end
      end
      if cur ~= "" then out[#out + 1] = cur end
    end
  end
  return out
end

local function draw()
  if not settings.get("on") then hide() return end
  -- Decode the zone table (up to ~165 KB) on first targeting, not at zone-in.
  local t = game.target()
  if not t then hide() return end
  load_zone(false)
  if not zone_data then hide() return end
  local name = t.name and tostring(t.name):lower() or nil
  local loot = name and zone_data.loot and zone_data.loot[name] or nil
  local weak = name and zone_data.weak and zone_data.weak[name] or nil
  local has_loot = loot and loot.items and #loot.items > 0
  local has_weak = weak and #weak > 0
  if not has_loot and not has_weak then hide() return end
  local scr = hud.screen()
  local anchor = X.call("target-bar-xiv", "layout")
  if anchor and anchor.preview then hide(); return end
  local u = anchor and anchor.ui_scale or scr.ui_scale
  -- The target bar's box (hp bar). Without the target bar mod, assume a default centred bar.
  local ax, ay, aw, ah
  if anchor then
    ax, ay, aw, ah = tonumber(anchor.x) or 0, tonumber(anchor.y) or 0, tonumber(anchor.w) or 0, tonumber(anchor.h) or 12 * u
  else
    aw = 420 * u
    ax, ay, ah = (scr.width - aw) / 2, scr.height * 0.12, 12 * u
  end
  -- The row ends just left of the distance text. The bar publishes the text it drew, but on the
  -- tick a target appears it has not published it yet (this timer runs before the frame handlers),
  -- so a fixed guess here lands the row left of where it belongs and slides it right a tick later.
  -- The text is only a function of the distance we already hold, so format the same string for that
  -- first frame and take the bar's own text once its box is for this target.
  local dt = (anchor and anchor.entity == t.id and anchor.dist_text)
    or ('%.1f y'):format(tonumber(t.distance) or 0)
  local sig = table.concat({ tostring(name), tostring(panel_open), scr.width, scr.height, scr.ui_scale,
    tostring(settings.get("show_weak")), tostring(settings.get("weak_size")),
    tostring(has_loot), tostring(has_weak),
    ax, ay, aw, ah, u, anchor and anchor.bottom or 0,
    anchor and anchor.scale or 1, anchor and anchor.icon or 0, #dt,
    tostring(settings.get("weak_offset")) }, "|")
  if sig == last_sig then return end
  ensure()
  set_visible(true)
  local next_name = t and t.name or name
  if next_name ~= target_name then tip:hide() end
  target_name = next_name

  -- Bag: directly right of the hp bar, vertically centred on it.
  bag_size = math.floor(22 * u)
  bag_x = math.floor(ax + aw + 6 * u)
  bag_y = math.floor(ay + (ah - bag_size) / 2)
  if bag_x + bag_size > scr.width then bag_x = scr.width - bag_size end
  if bag_x < 0 then bag_x = 0 end
  if bag_y + bag_size > scr.height then bag_y = scr.height - bag_size end
  if bag_y < 0 then bag_y = 0 end
  bag_ext = math.max(0, bag_x + bag_size - (ax + aw))
  hud.set("ei_bag", { x = bag_x, y = bag_y, w = bag_size, h = bag_size, visible = true })

  -- Two icon rows under the hp bar, right-aligned and ending just left of the distance text (the
  -- target bar's own estimate of its width, plus a gap) so they never overlap:
  --   row 1  elements: the weaknesses (strongest first), then the resists in data order;
  --   row 2  statuses: the weaknesses, then the resists and immunities, each in data order.
  -- Icons are the target bar's status-icon size (it reads icon_units from this mod).
  local rows = { {}, {} }
  if settings.get("show_weak") and weak then
    for _, e in ipairs(weak) do
      local name = tostring(e.elem or "")
      local info = weak_info(e)
      if info and not STATUS_HIDDEN[name] then
        if e.src == "k" then
          local ids = ELEM_ICON[name]
          if ids and (info.kind == "weak" or info.kind == "resist") then
            rows[1][#rows[1] + 1] = { name = name, info = info, id = ids[info.kind == "weak" and 1 or 2] }
          end
        elseif e.src == "t" and not STATUS_NO_ICON[name] then
          local ids = STATUS_ICON[name]
          if ids then
            rows[2][#rows[2] + 1] = { name = name, info = info, id = ids[info.kind == "weak" and 1 or 2] }
          end
        end
      end
      -- Physical entries stay out of the strip: no icons for them, on request.
    end
  end
  for r = 1, 2 do
    local weaks, rest = {}, {}
    for _, it in ipairs(rows[r]) do
      if it.info.kind == "weak" then weaks[#weaks + 1] = it else rest[#rest + 1] = it end
    end
    if r == 1 then table.sort(weaks, function(a, b) return a.info.pct > b.info.pct end) end
    local out = {}
    for _, it in ipairs(weaks) do out[#out + 1] = it end
    for _, it in ipairs(rest) do out[#out + 1] = it end
    rows[r] = out
  end
  local pct = tonumber(settings.get("weak_size")) or 133
  -- The XIV status art is 24x32, 3:4. The side is the icon's WIDTH; the height is 4/3 of it, which is
  -- exactly the target bar's status slot height, so both sets of icons are the same shape and size.
  local wsz = math.max(1, math.floor(18 * u * pct / 100))
  -- Gap between the icons: half of the old flat 2 px.
  local gap = 1
  -- The distance text's own width plus a gap the user can tune, so the rows end just left of it
  -- instead of leaving a hole. dt is the string the bar draws (see above), so its width is exact
  -- on the frame the rows first appear.
  local off = tonumber(settings.get("weak_offset")) or 0
  local dist_px = math.floor(#dt * 6.3 * u)
  local right = math.floor(ax + aw - dist_px + off * u)
  for r = 1, 2 do
    local n = #rows[r]
    if n > 0 and n * (wsz + gap) - gap > right - ax then
      wsz = math.max(1, math.floor((right - ax - gap * (n - 1)) / n))
    end
  end
  -- Height from the (possibly shrunk) width: the art is 3:4, so the row is 4/3 as tall as it is wide.
  local ih = math.max(1, math.floor(wsz * 4 / 3 + 0.5))
  -- The status slot is the taller one on the first line; centre the shorter icons on it rather
  -- than hanging them from its top. anchor.icon is that slot's height in pixels.
  local th = anchor and tonumber(anchor.icon) or 0
  local wy = math.floor(ay + 13 * u + (th > ih and (th - ih) / 2 or 0))
  row_ext = 0
  local counts = { 0, 0 }
  for r = 1, 2 do
    local row = rows[r]
    local n = #row
    if n > 0 then
      local left = right - (n * (wsz + gap) - gap)
      if left < ax then left = math.floor(ax) end
      row_ext = math.max(row_ext, math.max(0, math.floor(ax + aw - left)))
      local y = wy + (r - 1) * (ih + gap)
      for i, it in ipairs(row) do
        counts[r] = counts[r] + 1
        hud.image("ei_w" .. r .. "_" .. i, { x = left + (i - 1) * (wsz + gap), y = y, w = wsz, h = ih,
          path = "img/xiv/" .. it.id .. ".png", colour = ICON_INK, layer = 20,
          visible = true, tip = { title = it.name, text = tip_text(it.info) } })
      end
    end
  end
  for r = 1, 2 do
    for i = counts[r] + 1, weak_icons[r] do hud.set("ei_w" .. r .. "_" .. i, { visible = false }) end
  end
  weak_icons = counts

  if panel_open then
    -- Size the window from the text that is actually drawn: wrap first, then count lines.
    local su = scr.ui_scale
    local z = anchor and anchor.scale or 1
    local fs = 0.9 * z                       -- text size (multiple of the 16-unit line)
    local cw = 0.58 * 16 * fs * su           -- generous px per character
    local lh = 16 * fs * su * 1.15           -- generous px per line
    local pad = 8 * u
    local pad_bottom = pad + 8 * u           -- a little more room under the last line
    -- The panel opens to the right of the bag; keep it clear of the minimap when that stands
    -- to the right of us, so the two do not collide.
    local left = bag_x + bag_size + 6 * u
    local right_edge = scr.width - 4 * u
    do
      local ok, r = pcall(ui.native.rect, "minimap")
      if ok and type(r) == "table" and r.shown and type(r.x) == "number" and r.x > left then
        right_edge = math.min(right_edge, r.x - 6 * u)
      end
    end
    local maxw = math.min(480 * u, math.max(200 * u, right_edge - left))
    local max_chars = math.max(16, math.floor((maxw - 2 * pad) / cw))
    local lines = wrap_lines(panel_lines(loot, weak), max_chars)
    -- Nothing to list (no drops, no immunity): the window stays empty rather than print a "nothing"
    -- line; the bag icon stays, since it is also the drops' button.
    if #lines == 0 then
      hud.set("ei_panel_bg", { visible = false })
      hud.set("ei_panel_text", { visible = false })
      last_sig = sig
      return
    end
    local max_lines = math.max(3, math.floor((scr.height - 12 - 2 * pad - (pad_bottom - pad)) / lh))
    if #lines > max_lines then
      local extra = #lines - max_lines + 1
      for i = #lines, max_lines, -1 do lines[i] = nil end
      lines[max_lines] = ("  ... %d more lines"):format(extra)
    end
    local longest = 0
    for _, line in ipairs(lines) do longest = math.max(longest, text_len(line)) end
    local floor_w = math.min(260 * u, maxw)
    local w = math.min(maxw, math.max(floor_w, longest * cw + 2 * pad))
    local h = #lines * lh + pad + pad_bottom
    local px = left
    local py = bag_y
    if px + w > scr.width then
      -- No room right of the bag: open under the target bar instead of over its hp bar.
      px = math.max(0, math.min(ax + aw - w, scr.width - w))
      py = (anchor and tonumber(anchor.bottom) or (ay + ah)) + 6 * u
    end
    if py + h > scr.height then py = scr.height - h end
    if px < 0 then px = 0 end
    if py < 0 then py = 0 end
    hud.set("ei_panel_bg", { x = px, y = py, w = w, h = h, visible = true })
    hud.set("ei_panel_text", { x = px + pad, y = py + pad,
      text = table.concat(lines, "\n"), size = fs, visible = true })
  else
    hud.set("ei_panel_bg", { visible = false })
    hud.set("ei_panel_text", { visible = false })
  end
  last_sig = sig
end

timer.every(0.25, draw)
-- Flush independently of the signature gate and lookup timer. This also covers
-- tooltip mouse events and cold elements whose creation spans several frames.
-- The weakness row must appear with the target, not up to a quarter second after it: this tick
-- forces a draw the moment the target, the bag's panel or the bar the row sits on changes, and
-- stays idle (no lookups, no writes) while they are settled.
timer.every(0.033, function()
  local t = game.target()
  local a = X.call("target-bar-xiv", "layout")
  local key = tostring(t and t.id or "") .. "|" .. tostring(panel_open) .. "|" ..
    (a and (tostring(a.x) .. "," .. tostring(a.w) .. "," .. tostring(a.bottom or 0)) or "")
  if key ~= pulse_key then
    pulse_key = key
    last_sig = nil
    draw()
  end
  hud.finish(false)
end)

-- Controller: Start opens/closes the window while the bag is showing. The press is only consumed
-- in that case (and its release with it), so Start still works normally with no enemy data.
do
  local swallow = false
  local ok_input, pad_input = pcall(function() return input end)
  if ok_input and type(pad_input) == "table" and type(pad_input.on_pad) == "function" then
    pcall(pad_input.on_pad, function(e)
      if type(e) ~= "table" then return nil end
      local b = tostring(e.button or ""):lower()
      if b ~= "start" and b ~= "menu" and b ~= "options" then return nil end
      if e.blocked then return nil end
      if e.down then
        if shown and settings.get("on") then
          panel_open = not panel_open
          last_sig = nil
          swallow = true
          draw()
          return true
        end
        swallow = false
        return nil
      end
      if swallow then swallow = false; return true end
      return nil
    end)
  end
end

commands.register("ei", function(cmd)
  if cmd == "reload" then
    load_zone(true)
  else
    panel_open = not panel_open
    last_sig = nil
  end
end)
