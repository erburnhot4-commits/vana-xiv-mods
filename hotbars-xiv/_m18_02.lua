-- M18 bundled sources; generated from stage sources. Do not edit.
return {
["src.actions"]=[=[
-- What a macro does first, for its slot's icon and recast: the first line naming a spell (/ma, /magic, /so, /song,
-- /nin), a job ability or pet command (/ja, /pet), a weapon skill (/ws), an item (/item, /equip) or one of the
-- Builder's system commands (/attack, /heal, ...: the game icon standing in for it).

local builder = require("src.builder")
local data = require("src.data")

local M = {}

local spells, abilities, weaponskills = {}, {}, {}
local next_spell, next_ability = 1, 0
local built = false
local started = false

-- Build the resource index in small timer slices rather than inside the first
-- HUD draw; a slow phone can otherwise pass the draw's time budget and abort
-- the frame before the bars are drawn.
local function step()
  if built then return end
  for _ = 1, 64 do
    if next_spell <= 1023 then
      local id = next_spell
      next_spell = id + 1
      local s = res.spell(id)
      if s and s.name and s.name ~= "" then spells[s.name:lower()] = spells[s.name:lower()] or id end
    elseif next_ability <= 0x7ff then
      local id = next_ability
      next_ability = id + 1
      local a = res.ability(id)
      if a and a.name and a.name ~= "" then
        local t = id < 0x200 and weaponskills or abilities
        t[a.name:lower()] = t[a.name:lower()] or id
      end
    else
      built = true
      return
    end
  end
  timer.after(0.02, step)
end

local function start()
  if started then return end
  started = true
  timer.after(2, step)
end

function M.version()
  return built and 1 or 0
end

local KIND = { ["/ma"] = "spell", ["/magic"] = "spell", ["/so"] = "spell", ["/song"] = "spell", ["/nin"] = "spell",
  ["/ninjutsu"] = "spell", ["/ja"] = "ability", ["/jobability"] = "ability", ["/pet"] = "ability",
  ["/ws"] = "weaponskill", ["/weaponskill"] = "weaponskill", ["/item"] = "item", ["/equip"] = "item" }

local cache = {}

-- {kind = 'spell' | 'ability' | 'item', id, recast_id} for the macro's first action, or false. A macro built on an
-- action whose own line names none (a line this does not read) takes the action's.
function M.of(macro)
  -- A group shows the member picked last.
  if macro.group then
    local m = data.current_member(macro)
    return m and M.of(m) or false
  end
  local key = table.concat(macro.lines or {}, "\n")
  local a = type(macro.action) == "table" and macro.action or nil
  if a then key = key .. "\0" .. tostring(a.kind) .. "\0" .. tostring(a.name) end
  local hit = cache[key]
  if hit ~= nil then return hit end
  start()
  hit = false
  for _, line in ipairs(macro.lines or {}) do
    -- /equip names its slot before the piece: /equip ring1 "Warp Ring".
    local cmd, name = line:match('^(/[Ee][Qq][Uu][Ii][Pp])%s+%w+%s+"([^"]+)"')
    if not cmd then cmd, name = line:match('^(/%a+)%s+"([^"]+)"') end
    if not cmd then cmd, name = line:match("^(/%a+)%s+(%S+)") end
    local kind = cmd and KIND[cmd:lower()]
    if kind then
      name = name:lower()
      if kind == "spell" and spells[name] then
        hit = { kind = "spell", id = spells[name] }
      elseif kind == "ability" and abilities[name] then
        local r = res.ability(abilities[name])
        hit = { kind = "ability", id = abilities[name], recast_id = r and r.recast_id }
      elseif kind == "weaponskill" and weaponskills[name] then
        hit = { kind = "ability", id = weaponskills[name], ws = true }
      elseif kind == "item" then
        local held = game.find_items(name)
        if held[1] then hit = { kind = "item", id = held[1].id } end
      end
      break
    end
    -- A system command (/attack <t>, /heal) shows the icon that stands in for it, with no recast.
    local bare = line:gsub("%s*<[^>]*>%s*$", ""):gsub("%s+$", ""):lower()
    local c = bare:find("^/") and builder.command(bare)
    if c then
      if c.icon then hit = { kind = c.icon.kind, id = c.icon.id, no_recast = true } end
      break
    end
  end
  if not hit and a and data.trim(a.line) ~= "" then
    local built = data.command({ kind = a.kind, name = a.name, target = a.target })
    if built then hit = M.of({ lines = { built } }) end
  end
  -- Do not cache a miss while the index is still filling; retry it later.
  if hit ~= false or built then cache[key] = hit end
  return hit
end

-- Seconds left on its recast and the fraction of the whole still to go (0 when ready).
function M.recast(a, recasts)
  if not a or a.no_recast then return 0, 0 end
  local left, total = 0, 0
  if a.kind == "spell" then
    left, total = recasts.spells[a.id] or 0, recasts.totals.spells[a.id] or 0
  elseif a.recast_id then
    left, total = recasts.abilities[a.recast_id] or 0, recasts.totals.abilities[a.recast_id] or 0
  end
  if left <= 0 then return 0, 0 end
  return left, total > 0 and math.min(1, left / total) or 1
end

-- Whether we can use it now, apart from its recast (shaded separately): a weapon skill needs 1000 TP, a pet command a
-- pet, a spell what the magic list asks (builder.castable) and its MP. Nil `a` (a macro with no known action) counts
-- as usable.
function M.usable(a, me)
  if not a or not me or a.no_recast then return true end
  if a.kind == "spell" then
    local s = res.spell(a.id)
    if not s then return true end
    if not builder.castable(a.id, me) then return false end
    return (s.mp or 0) <= (me.mp or 0)
  elseif a.kind == "ability" then
    if a.ws or a.id < 0x200 then return (me.tp or 0) >= 1000 end
    if a.id >= 0x400 then
      local s = game.info()
      return s ~= nil and (s.pet_index or 0) ~= 0
    end
  end
  return true
end

return M
]=],
["src.runner"]=[=[
-- Runs a multi-line macro.
--
-- Each line is run as if typed. Waits work like the game's macros:
--   /wait 2                  a line that only waits
--   /ma "Cure" <t> <wait 3>  runs the line, then waits
-- A macro that is still running ignores a second press.

local M = {}

local running = {}
local MAX_WAIT = 60

local function clamp_wait(text)
  local n = tonumber(text) or 0
  if n < 0 then
    n = 0
  end
  if n > MAX_WAIT then
    n = MAX_WAIT
  end
  return n
end

-- -> "skip" | "wait", seconds | "cmd", line, seconds_to_wait_after?
function M.parse_line(line)
  line = tostring(line or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if line == "" then
    return "skip"
  end
  local only = line:match("^/wait%s+([%d%.]+)$")
  if only then
    return "wait", clamp_wait(only)
  end
  local body, after = line:match("^(.-)%s*<wait%s+([%d%.]+)>%s*$")
  if body then
    if body == "" then
      return "wait", clamp_wait(after)
    end
    return "cmd", body, clamp_wait(after)
  end
  return "cmd", line
end

function M.is_running(macro)
  return running[macro] == true
end

-- `macro` is { name, lines }. Call from a player-input handler (a bind or a click)
-- so the `actions` permission applies, also across the waits.
function M.run(macro)
  if type(macro) ~= "table" or type(macro.lines) ~= "table" or running[macro] then
    return
  end
  running[macro] = true
  local ok, err = pcall(function()
    for _, line in ipairs(macro.lines) do
      local kind, a, b = M.parse_line(line)
      if kind == "wait" then
        sleep(a)
      elseif kind == "cmd" then
        commands.run(a)
        if b and b > 0 then
          sleep(b)
        end
      end
    end
  end)
  running[macro] = nil
  if not ok then
    error(err, 0)
  end
end

local last_warn = nil

-- Like run, but a refused permission becomes one clear chat line (at most one every
-- 5 seconds) instead of an error on every key press: the client suspends a mod that
-- raises 20 errors in a minute. Any other error is raised as before.
function M.run_checked(macro)
  local ok, err = pcall(M.run, macro)
  if ok then
    return true
  end
  err = tostring(err)
  if err:find("permission", 1, true) then
    local now = os.time()
    if not last_warn or now - last_warn >= 5 then
      last_warn = now
      chat.add("Hotbars XIV could not run the macro: " .. err)
    end
    return false
  end
  error(err, 0)
end

return M
]=],
["src.chooser"]=[=[
-- A group slot's list: pressing the slot opens its members in a list over it (under it on the top edge), the one
-- picked last under the cursor. Up / Down and Enter, a click, or a member's number (the bars' keys 1, 2, ...) run
-- one; Escape or a click elsewhere closes it. It opens and closes with a short fold.

local data = require("src.data")
local actions = require("src.actions")
local runner = require("src.runner")

local M = {}

-- Set by bar.lua: picked() after a member ran (its slot shows that one now).
M.hooks = {}

local WIN = "group"
local WIDTH = 240
M.WIDTH = WIDTH
local DIM = { 160, 152, 136, 255 }
local SUGGESTED = { 255, 214, 120, 255 }

local open_macro = nil
-- The bar whose slot opened the list: its keys pick members by number, another bar's keys act as usual.
local open_bar = nil

local function clock(secs)
  secs = math.ceil(secs)
  return secs >= 60 and ("%d:%02d"):format(secs // 60, secs % 60) or tostring(secs)
end

local function rows_of(macro, suggested)
  local recasts = game.recasts()
  local rows = {}
  for k, m in ipairs(macro.group) do
    local a = actions.of(m)
    local left = a and actions.recast(a, recasts) or 0
    local name = data.trim(m.name) ~= "" and m.name or (m.lines[1] or "")
    rows[k] = { name, left > 0 and clock(left) or "", tostring(k), icon = a and { kind = a.kind, id = a.id } or nil,
      colour = suggested and suggested(m) and SUGGESTED or (a and not actions.usable(a, game.player()) and DIM) or nil }
  end
  return rows
end

function M.is_open()
  return open_macro ~= nil and ui.is_open(WIN)
end

local function close()
  open_macro, open_bar = nil, nil
  if ui.is_open(WIN) then ui.close(WIN) end
end
M.close = close

-- The bar the open list came from (nil: none, or not opened from a bar).
function M.bar()
  return M.is_open() and open_bar or nil
end

-- Runs member k of the open group and closes the list.
function M.pick(k)
  local macro = open_macro
  local m = macro and macro.group[k]
  if not m then return end
  close()
  data.set_last_member(macro, k)
  runner.run_checked(m)
  if M.hooks.picked then M.hooks.picked() end
end

-- Opens a group's list; `at` is where on screen ({x, y, above} in window pixels), else at the pointer; members
-- `suggested(member)` names (the battle menu's suggestions) show in gold; `bar` the bar whose slot opened it.
function M.open(macro, at, suggested, bar)
  if not macro.group or #macro.group == 0 then return end
  local rows = rows_of(macro, suggested)
  ui.window(WIN, {
    title = data.trim(macro.name) ~= "" and macro.name or "Group",
    width = WIDTH,
    popup = true,
    animate = true,
    help = "Up / Down, then Enter. Escape closes.",
    elements = {
      { type = "list", id = "m", rows = rows, height = #rows, at = data.last_member(macro),
        columns = { { title = "" }, { title = "", width = 46, align = "right" },
          { title = "", width = 20, align = "right" } } },
    },
  })
  open_macro, open_bar = macro, bar
  ui.open(WIN, at)
end

ui.on(WIN, function(_, e)
  if e.kind == "select" then
    M.pick(e.index)
  elseif e.kind == "close" then
    open_macro, open_bar = nil, nil
  end
end)

return M
]=]
}
