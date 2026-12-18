-- Shared, vendored HUD primitives. No cross-mod file reads or automatic saves.
local X = { version = 1 }
X.text_colour = { 240, 255, 255, 255 }
X.stroke = { 6, 45, 84, 210 }
local roles = { war = "tank", pld = "tank", run = "tank", pup = "tank", whm = "healer", sch = "healer",
  cor = "support", geo = "support" }
local colours = { tank = { 48, 58, 124, 255 }, healer = { 64, 101, 45, 255 },
  support = { 218, 178, 0, 255 }, dps = { 106, 45, 43, 255 } }
function X.role(code) return code and colours[roles[code] or "dps"] or { 128, 128, 128, 255 } end
function X.clamp(v, lo, hi) return math.max(lo, math.min(hi, tonumber(v) or lo)) end
-- The game and XivUI show 59, 1m, 1h rather than raw seconds once a minute has passed.
function X.fmt_time(seconds)
  local n = tonumber(seconds)
  if not n or n < 0 then return nil end
  if n >= 3600 then return math.floor(n / 3600) .. "h"
  elseif n > 60 then return math.floor(n / 60) .. "m"
  else return tostring(math.floor(n)) end
end
function X.id(v) return type(v) == "number" and v >= 0 and v < 65535 and v % 1 == 0 end
function X.short(s, n)
  s = tostring(s or "")
  local ok, at = pcall(utf8.offset, s, n + 1)
  return ok and at and s:sub(1, at - 1) .. "..." or s
end
function X.call(mod, method, ...)
  if not mods or not mods.call then return nil end
  local ok, value = pcall(mods.call, mod, method, ...)
  return ok and value or nil
end
local files = {}
local warnings = {}
function X.native(piece, hidden)
  local ok = pcall(function() ui.native.hide(piece, hidden) end)
  if ok then warnings[piece] = nil
  elseif not warnings[piece] then
    chat.add("XIV HUD: native " .. piece .. " replacement unavailable; check ui.native permission/client support.")
    warnings[piece] = true
  end
  return ok
end
function X.exists(path)
  if files[path] == nil then files[path] = fs.exists(path) end
  return files[path]
end
local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local function copy(a)
  if type(a) ~= "table" then return a end
  local b = {}; for k, v in pairs(a) do b[k] = copy(v) end; return b
end
local R = {}; R.__index = R
function X.renderer() return setmetatable({ state = {}, seen = {} }, R) end
function R:begin() self.seen = {} end
function R:put(kind, id, spec)
  self.seen[id] = true
  spec.visible = spec.visible ~= false
  local old = self.state[id]
  if not old then hud[kind](id, spec); self.state[id] = copy(spec); return end
  local delta = {}
  for k, v in pairs(spec) do if not same(v, old[k]) then delta[k] = v end end
  -- hud.set adopts the new PNG's native size when path changes. Reassert the
  -- intended size so swapping a debuff/buff/job picture cannot enlarge it.
  if kind == "image" and old.path ~= spec.path and spec.w and spec.h then
    delta.w, delta.h = spec.w, spec.h
  end
  if next(delta) then hud.set(id, delta); for k, v in pairs(delta) do old[k] = copy(v) end end
end
function R:finish()
  for id, s in pairs(self.state) do
    if not self.seen[id] and s.visible then hud.set(id, { visible = false }); s.visible = false end
  end
end
function R:hide() self:begin(); self:finish() end
function R:image(id, path, x, y, w, h, layer, colour, tip)
  self:put("image", id, { path = path, x = x, y = y, w = math.max(1, w), h = math.max(1, h),
    layer = layer, colour = colour or false, tip = tip or false })
end
function R:text(id, text, x, y, px, scale, layer, colour, align, bold)
  local size = px / 14 * scale
  self:put("text", id, { text = tostring(text or ""), x = x, y = y, size = size,
    font = bold and "bold" or "regular", colour = colour or X.text_colour, align = align or "left",
    outline = X.stroke, outline_width = scale / math.max(1, size), layer = layer })
end
function R:grip(id, x, y, w, h, layer, handler, tip)
  local fresh = not self.state[id]
  self:put("rect", id, { x = x, y = y, w = w, h = h, colour = { 0, 0, 0, 1 },
    layer = layer, tip = tip or false })
  if fresh then hud.on(id, handler) end
end
local replacement = { poison = "poison", paralysis = "paralyze", paralyze = "paralyze", blindness = "blind",
  blind = "blind", silence = "silence", mute = "silence", slow = "slow", bind = "bind", weight = "heavy",
  sleep = "sleep", petrification = "petrify", stun = "stun", doom = "doom", curse = "doom", amnesia = "amnesia",
  addle = "addle", dia = "dia", bio = "miasma", plague = "miasma", disease = "disease", terror = "petrify",
  charm = "hysteria", burn = "burn", frost = "frostbite", choke = "windburn", rasp = "sludge",
  shock = "electrocution", drown = "dropsy", ["accuracy down"] = "accuracy_down",
  ["defense down"] = "damage_down", ["magic defense down"] = "mag_vuln", weakness = "weakness" }
function X.debuff(id, name)
  return id <= 20 or replacement[tostring(name):lower():gsub("%s+%d+$", "")] ~= nil
    or tostring(name):lower():find("down$", 1) ~= nil or tostring(name):lower():find("daze", 1, true) ~= nil
end
function X.statuses(list, hidden, priority)
  if type(list) ~= "table" then list = {} end
  if type(hidden) ~= "table" then hidden = nil end
  if type(priority) ~= "table" then priority = {} end
  local out, seen, rank = {}, {}, {}
  for i, id in ipairs(priority or {}) do if X.id(tonumber(id)) then rank[tonumber(id)] = i end end
  for _, e in ipairs(list or {}) do
    if type(e) == "number" then e = { id = e } end
    if type(e) ~= "table" then e = {} end
    local id = e.id or e.status
    if X.id(id) and not seen[id] and not (hidden and hidden[tostring(id)]) then
      local left = e.left or e.remaining
      if left == nil or left > 0 then
        local name = e.name or res.status(id) or ("Status " .. id)
        local info = res.status_info and res.status_info(id)
        out[#out + 1] = { id = id, name = name, left = left, total = e.secs or e.total,
          untimed = info and info.untimed or false,
          debuff = X.debuff(id, name), source = e.source or (left and "Tracked duration (estimated)" or "Observed; duration unknown") }
        seen[id] = true
      end
    end
  end
  table.sort(out, function(a, b)
    local ar, br = rank[a.id] or 999, rank[b.id] or 999
    if ar ~= br then return ar < br end
    if a.debuff ~= b.debuff then return a.debuff end
    return a.id < b.id
  end)
  return out
end
function R:status(id, row, x, y, size, scale, layer, enemy)
  local name = row.name:lower():gsub("%s+%d+$", "")
  local stem = enemy and replacement[name]
  local path = stem and ("img/debuff_icons/" .. stem .. ".png") or ("img/buffs/" .. row.id .. ".png")
  local info = res.status_info and res.status_info(row.id)
  local tip = { title = row.name, text = (info and info.description or "") .. "\n" .. row.source }
  if X.exists(path) then self:image(id .. "_pic", path, x, y, size, size, layer, nil, tip)
  elseif not res.status(row.id) and X.exists("img/debuff_icons/icon_bg.png") then
    self:image(id .. "_unknown", "img/debuff_icons/icon_bg.png", x, y, size, size, layer, nil, tip)
    self:text(id .. "_mark", "?", x + size / 2, y, 10, scale, layer + 1, nil, "center")
  else self:put("icon", id .. "_native", { kind = "status", id = row.id, x = x, y = y, size = size, layer = layer, tip = tip }) end
  local label = X.fmt_time(row.left)
  if label then self:text(id .. "_time", label, x + size, y + size - 5 * scale,
    8, scale, layer + 1, nil, "right", true) end
end
return X
