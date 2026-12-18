-- Pad Bars macro builder data (ported from Pad Bars Expanded): only actions that can be named directly in a macro.
-- Parents/submenus (Rune Enchantment, Phantom Roll, Blood Pact, Ready...) are excluded; their children are included.
-- Choice-group commands (//pbechoice) are not part of this mod and are not offered.

local M = {}

M.TYPES = {
  { kind = "ma", label = "Spell", column = "Spell" },
  { kind = "ja", label = "Job ability", column = "Ability" },
  { kind = "ws", label = "Weapon skill", column = "Weapon skill" },
  { kind = "pet", label = "Pet command", column = "Command" },
  { kind = "item", label = "Item", column = "Item" },
  { kind = "equip", label = "Equip", column = "Equipment" },
  { kind = "cmd", label = "Command", column = "Command" },
  { kind = "mount", label = "Mount", column = "Mount" },
}
M.LABELS = {}
for i, t in ipairs(M.TYPES) do M.LABELS[i] = t.label end
function M.index(kind)
  for i, t in ipairs(M.TYPES) do if t.kind == kind then return i end end
  return 1
end

local COMMANDS = {
  { line = "/attack", title = "Attack", target = "t", does = "Engage the target" },
  { line = "/attackoff", title = "Disengage", does = "Stop attacking" },
  { line = "/ra", title = "Ranged attack", target = "t", does = "Shoot or throw" },
  { line = "/assist", title = "Assist", target = "t", does = "Take their target" },
  { line = "/target", title = "Target", target = "stnpc", does = "Pick a target" },
  { line = "/focustarget", title = "Focus party member", target = "p1", ally = true, does = "Set the focus target (a party member)" },
  { line = "/target", title = "Target focus", target = "focust", ally = true, does = "Target the focus target" },
  { line = "/targetbnpc", title = "Nearest enemy", does = "Target nearest enemy" },
  { line = "/targetnpc", title = "Nearest NPC", does = "Target nearest NPC" },
  { line = "/lockon", title = "Lock on", does = "Lock on to target" },
  { line = "/check", title = "Check", target = "t", does = "Check target" },
  { line = "/follow", title = "Follow", target = "t", does = "Follow target" },
  { line = "/heal", title = "Rest", does = "Rest, or stop resting" },
  { line = "/sit", title = "Sit", does = "Sit or stand" },
  { line = "/dismount", title = "Dismount", does = "Get off your mount" },
  { line = "/refa all", title = "Release trusts", does = "Release all trusts" },
  { line = "/lockstyle on", title = "Lockstyle", does = "Lock your look" },
  { line = "/wait 1", title = "Wait 1s", does = "Wait a second" },
}

-- Every command the mods declare (mod.toml [commands.<name>]), as { command, mod folder id, mod name,
-- what it does }. This kit's own mods are listed here, so their commands can be built before the mod
-- is installed; `live_commands` adds every other mod running right now.
local MOD_COMMANDS = {
  { "//bar", "xiv-spell-groups", "Spell Groups", "Pick a Bar entry from a list; it goes on the target you type." },
  { "//barra", "xiv-spell-groups", "Spell Groups", "Pick a Bar -ra entry from a list; it goes on the target you type." },
  { "//barstatus", "xiv-spell-groups", "Spell Groups", "Pick a Bar Status entry from a list; it goes on the target you type." },
  { "//boost", "xiv-spell-groups", "Spell Groups", "Pick a Boost entry from a list; it goes on the target you type." },
  { "//buffs", "xiv-rdm-buffs", "RDM Buffs XIV", "Casts every missing buff on yourself, in order." },
  { "//carol", "xiv-spell-groups", "Spell Groups", "Pick a Carol entry from a list; it goes on the target you type." },
  { "//debuffs", "xiv-spell-groups", "Spell Groups", "Pick a Debuffs entry from a list; it goes on the target you type." },
  { "//ei", "xiv-enemy-info", "XIV Enemy Info", "Toggles the loot/weakness panel for the current target. 'reload' reloads the zone data." },
  { "//en", "xiv-spell-groups", "Spell Groups", "Pick a Enspell entry from a list; it goes on the target you type." },
  { "//etude", "xiv-spell-groups", "Spell Groups", "Pick a Etude entry from a list; it goes on the target you type." },
  { "//gain", "xiv-spell-groups", "Spell Groups", "Pick a Gain entry from a list; it goes on the target you type." },
  { "//hbx", "hotbars-xiv", "Hotbars XIV", "Opens the hotbar manager." },
  { "//indi", "xiv-spell-groups", "Spell Groups", "Pick a Indi entry from a list; it goes on the target you type." },
  { "//mazurka", "xiv-spell-groups", "Spell Groups", "Pick a Mazurka entry from a list; it goes on the target you type." },
  { "//ninbuff", "xiv-spell-groups", "Spell Groups", "Pick a Ninjutsu entry from a list; it goes on the target you type." },
  { "//padbars", "pad-bars", "Pad Mode Expanded 2.0", "Opens or closes the controller crossbars' setup window." },
  { "//roll", "xiv-spell-groups", "Spell Groups", "Pick a Phantom Roll entry from a list; it goes on the target you type." },
  { "//rune", "xiv-spell-groups", "Spell Groups", "Pick a Rune entry from a list; it goes on the target you type." },
  { "//spikes", "xiv-spell-groups", "Spell Groups", "Pick a Spikes entry from a list; it goes on the target you type." },
  { "//storm", "xiv-spell-groups", "Spell Groups", "Pick a Storm entry from a list; it goes on the target you type." },
  { "//summon", "xiv-spell-groups", "Spell Groups", "Pick a Summon entry from a list; it goes on the target you type." },
  { "//tcx", "target-cycle-xiv", "Target Cycle XIV", "Target Cycle XIV state: active/native, engaged, recent hostile actors, prompt filtering." },
  { "//tele", "xiv-spell-groups", "Spell Groups", "Pick a Teleport entry from a list; it goes on the target you type." },
  { "//trust", "xiv-spell-groups", "Spell Groups", "Pick a Trust entry from a list; it goes on the target you type." },
  { "//xa", "xiv-aggro", "XIV Aggro List", "Recent hostile recipients, native controller-targeting details or safe sample mode. Not exact threat." },
  { "//xbb", "xiv-buff-bar", "XIV Buff Bar", "Reports the XIV Buff Bar; 'lock' toggles dragging, 'refresh' rebuilds it." },
  { "//xcb", "xiv-cast-bar", "XIV Cast Bar", "Turns the XIV cast bar on or off." },
  { "//xdp", "xiv-parser", "XIV Observed DPS / HPS Parser", "Observed parser visibility, safe preview, native details/reset/roles and explicit collection pause." },
  { "//xft", "focus-target-xiv", "Focus and Last Target XIV", "XIV focus/last bars: on/off/status, or 'focus' to set the focus to your current target (one of your party), 'target' to target the focus, and 'last' to target the last target." },
  { "//xht", "xiv-hud-toggles", "XIV HUD Toggles", "Reports the XIV HUD Toggles state; 'chat' hides or shows the chat." },
  { "//xn", "xiv-notify", "XIV Notify", "Inventory-increase notifications, display toggle, status and clearly labelled sample mode. No automatic actions." },
  { "//xpb", "player-bars-xiv", "Player Bars XIV", "Player vitals display, safe sample mode and native details." },
  { "//xpl", "xiv-party-list", "XIV Party List", "Turns the XIV party list on or off." },
  { "//xsc", "xiv-skillchain", "XIV Skillchain / Burst Observer", "Observed skillchain and estimated burst display; native candidates/details or safe samples." },
  { "//xskin", "xiv-ui-skin", "XIV UI Skin", "Turns the XIV window skin on or off without unloading the mod." },
  { "//xtb", "target-bar-xiv", "Target Bar XIV", "XIV target display, status details and preview." },
  { "//xui", "xiv-config", "XIV Gamepad Configuration / Layouts", "Open/close native XIV settings and layouts. Draft changes are cancelled on close/expiry; explicit Save/Confirm persists only whitelisted owner settings." },
  { "//xxp", "xiv-exp-bar", "XIV XP / Limit / Capacity Bar", "Real points strip, clearly labelled samples, native job/time/point details and confirmed volatile-rate reset." },
  { "//xtb details", "target-bar-xiv", "Target Bar XIV", "Browse every status the target bar knows, one page at a time." },
  { "//xpl details", "xiv-party-list", "XIV Party List", "Browse every status the party list knows, one page at a time." },
}

-- A mod's commands from the mods running now (mods.installed gives each one's id, name, loaded state
-- and declared commands). Cached for a few seconds: the call reads the mods folder, and the builder
-- asks again on every refresh.
local live, live_at = nil, -1e9
local function live_commands()
  if live and clock() - live_at < 5 then return live end
  local out = {}
  if mods and mods.installed then
    local ok, list = pcall(mods.installed)
    if ok and type(list) == "table" then
      for _, m in ipairs(list) do
        if m and m.loaded and type(m.commands) == "table" then
          for _, name in ipairs(m.commands) do
            if type(name) == "string" and name ~= "" then
              out[#out + 1] = { line = "//" .. name, mod = m.name or m.id, owner = m.id }
            end
          end
        end
      end
    end
  end
  live, live_at = out, clock()
  return out
end
-- Loaded or unloaded a mod since the list was read: take it again next time the editor opens.
function M.reset_mods() live, live_at = nil, -1e9 end

local function command_by_line(line)
  for _, c in ipairs(COMMANDS) do if c.line == line then return c end end
  for _, c in ipairs(MOD_COMMANDS) do if c[1] == line then return { line = c[1], owner = c[2] } end end
  for _, c in ipairs(live_commands()) do if c.line == line then return c end end
end

local EQUIP_SLOTS = {
  { "main", "Main" }, { "sub", "Sub" }, { "range", "Range" }, { "ammo", "Ammo" }, { "head", "Head" },
  { "body", "Body" }, { "hands", "Hands" }, { "legs", "Legs" }, { "feet", "Feet" }, { "neck", "Neck" },
  { "waist", "Waist" }, { "ear1", "Left ear" }, { "ear2", "Right ear" }, { "ring1", "Left ring" },
  { "ring2", "Right ring" }, { "back", "Back" },
}
M.EQUIP_SLOTS = EQUIP_SLOTS

local function default_target(t)
  t = t or 0
  if t & 0x20 ~= 0 then return "t" end
  if t & ~1 == 0 then return "me" end
  if t & 0x12 == 0 then return t & 8 ~= 0 and "stal" or "stpt" end
  return "stpc"
end
M.default_target = default_target

local function party_targets()
  -- Slots 0..5 (you + your five) are always offered, named when they are in the party, so a
  -- macro can be built for <p1>..<p5> even out of a full party. Alliance slots are offered
  -- when they are present.
  local named = {}
  for _, m in ipairs(game.party()) do
    local slot = tonumber(m.slot)
    if slot and m.name and m.name ~= "" then named[slot] = m.name end
  end
  local out = {}
  for slot = 0, 5 do
    local tag = slot == 0 and "me" or ("p" .. slot)
    local label = named[slot] or (slot == 0 and "Yourself" or ("Party " .. slot))
    out[#out + 1] = { tag, ("<%s> %s"):format(tag, label) }
  end
  for slot = 6, 17 do
    local name = named[slot]
    if name then
      local tag = slot <= 11 and ("a" .. (slot + 4)) or ("a" .. (slot + 8))
      out[#out + 1] = { tag, ("<%s> %s"):format(tag, name) }
    end
  end
  return out
end

local ENEMY = {
  { "t", "<t> Current target" }, { "bt", "<bt> Battle target" },
  { "focust", "<focust> Focus target" }, { "lt", "<lt> Last target" },
  { "stnpc", "<stnpc> Pick an enemy" },
  { "st", "<st> Pick anyone" }, { "lastst", "<lastst> Last picked" }, { "ht", "<ht> Help target" },
  { "scan", "<scan> Tracked" },
}
local function ally()
  local out = { { "t", "<t> Current target" } }
  for _, p in ipairs(party_targets()) do out[#out + 1] = p end
  out[#out + 1] = { "focust", "<focust> Focus target" }
  out[#out + 1] = { "lt", "<lt> Last target" }
  out[#out + 1] = { "stpt", "<stpt> Pick party member" }
  out[#out + 1] = { "stal", "<stal> Pick alliance member" }
  out[#out + 1] = { "stpc", "<stpc> Pick any player" }
  out[#out + 1] = { "st", "<st> Pick anyone" }
  return out
end

function M.targets_for(kind, name, targets)
  if kind == "equip" then return EQUIP_SLOTS end
  if kind == "mount" then return { { "", "(none)" } } end
  if kind == "cmd" then
    local c = name and command_by_line(name)
    if c and not c.target then return { { "", "(none)" } } end
    if c and c.ally then return ally() end
  end
  local t = targets or 0
  if t == 0 then return ally() end
  if t & 0x20 ~= 0 then return ENEMY end
  if t & ~1 == 0 then return { { "me", "<me> Yourself" } } end
  if t & 0x12 == 0 then return ally() end
  return ally()
end

local function target_label(kind, name, value, targets)
  for _, c in ipairs(M.targets_for(kind, name, targets)) do
    if c[1] == value then return c[2] end
  end
  return value and value ~= "" and ("<" .. value .. ">") or "(none)"
end
M.target_label = target_label

local ABILITY_KIND = { ja = 1, pet = 2, ws = 3 }
local SPELL_KINDS = { "White", "Black", "Summoning", "Ninjutsu", "Song", "Blue", "Geomancy", "Trust" }
local DEFAULT_TARGET = { ja = "me", pet = "t", ws = "t" }
local openers
local function resource_id(id)
  return type(id) == "number" and id >= 0 and id <= 65535 and id % 1 == 0
end
local function opener_map()
  if not openers then
    local probe = res.spell(1)
    if not probe or not probe.name or probe.name == "" then return {} end
    local next_openers = {}
    for id = 0, 0x7ff do
      local a = res.ability(id)
      if a and (a.sub or 0) ~= 0 and a.name and a.name ~= "" then
        next_openers[a.sub] = { name = a.name, kind = a.kind }
      end
    end
    openers = next_openers
  end
  return openers
end

local blue
local function blue_set(id, me)
  if not blue then
    blue = {}
    local d = game.job_data and game.job_data() or {}
    for _, key in ipairs({ "main", "sub" }) do
      local side = d[key]
      for _, s in ipairs(side and side.blue_spells or {}) do blue[s] = true end
    end
  end
  return blue[id] == true
end

-- The BLU set can change without a job change; the builder asks for a fresh
-- set each time it opens, and on a job change.
function M.reset_blue()
  blue = nil
end

local function castable(id, me, s, points)
  if not s or not me then return false end
  if s.main_only and s.main_only ~= 0 and s.main_only ~= me.main_job then return false end
  if s.kind ~= 8 and s.levels then
    local jp = s.job_points or {}
    local lv = function(job, level, main)
      if not (job and s.levels[job]) then return false end
      if jp[job] then
        local earned = points and points[job]
        return main and (level or 0) >= 99 and earned and (earned.spent or 0) >= s.levels[job]
      end
      return s.levels[job] <= (level or 0)
    end
    if jp[me.main_job] then
      if not lv(me.main_job, me.main_level, true) then return false end
    elseif not (lv(me.main_job, me.main_level, true) or lv(me.sub_job, me.sub_level, false)) then
      return false
    end
  end
  if s.kind == 6 then return blue_set(id, me) end
  return true
end

local function first_slot(bits)
  for n = 0, 15 do if bits & (1 << n) ~= 0 then return EQUIP_SLOTS[n + 1][1] end end
  return "main"
end

local function all_of(kind)
  local out = {}
  if kind == "cmd" then
    for _, c in ipairs(COMMANDS) do
      out[#out + 1] = { name = c.line, title = c.title, target = c.target or "", targets = c.target and 0x20 or 0,
        category = "Commands", cells = { c.target and ("<" .. c.target .. ">") or "", c.does } }
    end
    -- Mod commands: one row each, the kit's own first, then whatever else the running mods declare.
    local seen = {}
    for _, c in ipairs(MOD_COMMANDS) do
      seen[c[1]] = true
      out[#out + 1] = { name = c[1], title = c[3], target = "", targets = 0, category = "Mods",
        cells = { "", c[4] } }
    end
    for _, c in ipairs(live_commands()) do
      if not seen[c.line] then
        seen[c.line] = true
        out[#out + 1] = { name = c.line, title = c.mod, target = "", targets = 0, category = "Mods",
          cells = { "", c.mod } }
      end
    end
    return out
  elseif kind == "ma" then
    local me = game.player()
    local points = game.job_points() or {}
    for _, id in ipairs(game.spells()) do
      local s = resource_id(id) and res.spell(id)
      if s and s.name and s.name ~= "" and castable(id, me, s, points) then
        out[#out + 1] = { name = s.name, icon = { kind = "spell", id = id },
          target = default_target(s.targets), targets = s.targets, tip = s.description,
          category = SPELL_KINDS[s.kind] or "Other",
          cells = { tostring(s.mp or 0), SPELL_KINDS[s.kind] or "" } }
      end
    end
  elseif ABILITY_KIND[kind] then
    local parents, seen = opener_map(), {}
    for _, id in ipairs(game.abilities()) do
      local a = resource_id(id) and res.ability(id)
      -- skip parent/category rows: only children go in macros
      if a and (a.sub or 0) == 0 and a.name and a.name ~= "" then
        local under = parents[a.kind]
        local of = under and under.kind or a.kind
        if of == ABILITY_KIND[kind] and not seen[a.name] then
          seen[a.name] = true
          local targets = a.targets or 0
          out[#out + 1] = { name = a.name, icon = { kind = "ability", id = id },
            category = under and under.name or (kind == "pet" and "Pet commands" or "Actions"),
            target = targets ~= 0 and default_target(targets) or DEFAULT_TARGET[kind], targets = targets,
            cells = { (a.cost or 0) > 0 and tostring(a.cost) or "", a.recast and (a.recast .. "s") or "" },
            tip = a.description }
        end
      end
    end
  elseif kind == "mount" then
    -- The mounts we hold are the key items 3072 + the mount list's index (the client's convention).
    for _, id in ipairs(game.key_items()) do
      if id >= 3072 then
        local name = res.mount(id - 3072)
        if name and name ~= "" then
          out[#out + 1] = { name = name, target = "", targets = 0, category = "Mounts", cells = { "", "Mount" } }
        end
      end
    end
  elseif kind == "item" or kind == "equip" then
    local bags = kind == "item" and { 0, 3 } or { 0, 8, 10, 11, 12, 13, 14, 15, 16 }
    local by_id = {}
    for _, bag in ipairs(bags) do
      for _, it in ipairs(game.items(bag)) do
        local r = resource_id(it.id) and it.id > 0 and it.id < 65535 and res.item(it.id)
        local fits = r and (kind == "equip" and (r.slots or 0) ~= 0 or kind == "item" and r.kind == "usable")
        if fits and r.name and r.name ~= "" then
          local e = by_id[it.id]
          if not e then
            e = { name = r.name, icon = { kind = "item", id = it.id }, tip = r.description, count = 0,
              target = kind == "equip" and first_slot(r.slots) or default_target(r.targets), targets = r.targets,
              category = kind == "equip" and target_label("equip", nil, first_slot(r.slots)) or "Usable items" }
            by_id[it.id] = e
            out[#out + 1] = e
          end
          e.count = e.count + (it.count or 1)
        end
      end
    end
    for _, e in ipairs(out) do
      e.cells = { tostring(e.count), kind == "equip" and target_label("equip", nil, e.target) or "" }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

M.PAGE_SIZE = 32
function M.find(kind, query)
  local q = tostring(query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local found = {}
  for _, e in ipairs(all_of(kind)) do
    if q == "" or e.name:lower():find(q, 1, true) then found[#found + 1] = e end
  end
  return found, false -- complete catalogue; callers page without dropping data
end

function M.categories(list)
  local seen, names = {}, {}
  for _, e in ipairs(list) do
    local name = e.category or "Other"
    if not seen[name] then names[#names + 1] = name; seen[name] = true end
  end
  table.sort(names)
  table.insert(names, 1, "All")
  return names
end

function M.paginate(list, page, category)
  local filtered = {}
  for _, e in ipairs(list) do
    if not category or category == "All" or (e.category or "Other") == category then
      filtered[#filtered + 1] = e
    end
  end
  local pages = math.max(1, math.ceil(#filtered / M.PAGE_SIZE))
  page = math.max(1, math.min(pages, math.floor(tonumber(page) or 1)))
  local out = {}
  for i = (page - 1) * M.PAGE_SIZE + 1, math.min(page * M.PAGE_SIZE, #filtered) do
    out[#out + 1] = filtered[i]
  end
  return out, page, pages, #filtered
end

function M.columns(kind)
  local t = M.TYPES[M.index(kind)]
  if kind == "cmd" then
    -- The command column is fixed: a long "What it does" must never squeeze the names down.
    return { { title = t.column, width = 118 }, { title = "Target", width = 44 }, { title = "What it does" } }
  end
  return { { title = t.column }, { title = kind == "ma" and "MP" or "Cost", width = 45, align = "right" },
    { title = kind == "ma" and "Type" or "Info", width = 70 } }
end

local COMMAND = { ma = "/ma", ja = "/ja", ws = "/ws", pet = "/pet", item = "/item", equip = "/equip", cmd = "",
  mount = "/mount" }
function M.command(a)
  if type(a) ~= "table" or not COMMAND[a.kind] then return nil end
  local name = tostring(a.name or ""):match("^%s*(.-)%s*$")
  if name == "" then return nil end
  local target = tostring(a.target or ""):match("^%s*(.-)%s*$")
  if a.kind == "cmd" then
    return target ~= "" and ("%s <%s>"):format(name, target) or name
  elseif a.kind == "equip" then
    if target == "" then return nil end
    return ('/equip %s "%s"'):format(target, name)
  end
  local line = ('%s "%s"'):format(COMMAND[a.kind], name)
  if target ~= "" then line = line .. " <" .. target .. ">" end
  return line
end

return M
