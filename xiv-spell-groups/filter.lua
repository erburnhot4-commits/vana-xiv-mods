-- filter.lua: availability (prep section 4c). A row is listed only if the entry is usable by the character's
-- main or sub job at the level the client reports (the synced level under Level Sync), and is learned.
-- MP / recast only DIM a row (game.usable), they never hide it.

local M = {}

local MUTED = { 143, 157, 166 }
local GOLD = { 228, 192, 119 }

local function strip_trust(name)
  return (name:gsub("^Trust:%s*", ""))
end

-- name -> id of every learned spell
local function learned_spells()
  local idx = {}
  for _, id in ipairs(game.spells()) do
    local r = res.spell(id)
    if r and r.name then idx[r.name] = id end
  end
  return idx
end

-- name -> id of the abilities the game's ability lists offer now
local function listed_abilities()
  local idx = {}
  for _, id in ipairs(game.abilities()) do
    local r = res.ability(id)
    if r and r.name and (r.sub or 0) == 0 and r.kind ~= 4 then idx[r.name] = id end
  end
  return idx
end

-- fallback for ability names the lists do not show (sub-list rows): scan the job ability range once.
local scan_cache
local function scan_abilities()
  if scan_cache then return scan_cache end
  scan_cache = {}
  for id = 512, 1535 do
    local r = res.ability(id)
    if r and r.name and (r.sub or 0) == 0 then scan_cache[r.name] = id end
  end
  return scan_cache
end

-- set blue magic ids: { [spell id] = true } for BLU as main or sub
local function blue_set()
  local set = {}
  local jd = game.job_data()
  for _, side in ipairs({ jd.main, jd.sub }) do
    if side and side.blue_spells then
      for _, id in ipairs(side.blue_spells) do set[id] = true end
    end
  end
  return set
end

-- Whether job `job` at `lvl` can cast spell record `r`; `is_main` says the job is the main job.
local function job_ok(r, job, lvl, is_main)
  if not job or not lvl then return false end
  local need = r.levels and r.levels[job]
  if not need then return false end
  if r.job_points and r.job_points[job] then need = 99 end
  if r.main_only and r.main_only == job and not is_main then return false end
  return lvl >= need
end

local function spell_available(r, p, blue)
  if r.kind == 8 then return true end -- trust: learned is enough
  local ok = job_ok(r, p.main_job, p.main_level, true) or job_ok(r, p.sub_job, p.sub_level, false)
  if not ok then return false end
  if r.kind == 6 and not blue[r.id] then return false end -- blue magic must be set
  return true
end

local function targets_self_only(t) return t == 1 end

-- Build the rows of a group, in the group's fixed order. Returns rows, unresolved_names.
-- row: { kind, id, name, label, note, dim, self_only, section? , heading? }
function M.build(group)
  local p = game.player()
  local rows, missing = {}, {}

  local function make_spell(id, name)
    local r = res.spell(id)
    if not r then return nil end
    local ok = game.usable("spell", id)
    return {
      kind = "spell", id = id, name = name, label = group.dynamic and strip_trust(name) or name,
      note = (r.mp and r.mp > 0) and (r.mp .. " MP") or "",
      dim = not ok, self_only = targets_self_only(r.targets), _rec = r,
    }
  end

  local function make_ability(id, name)
    local r = res.ability(id)
    if not r then return nil end
    local ok = game.usable("ability", id)
    local note = ""
    if r.recast and r.recast > 0 then
      note = (r.recast >= 60) and (math.floor(r.recast / 60) .. "m") or (r.recast .. "s")
    end
    return { kind = "ability", id = id, name = name, label = name, note = note, dim = not ok,
             self_only = targets_self_only(r.targets) }
  end

  if group.dynamic then
    local blue = blue_set()
    if group.dynamic.all then
      -- Every skill this character can use right now: each learned spell the main/sub job can cast,
      -- then every ability the game offers (job abilities, weapon skills, pet commands). Prune is what
      -- turns such a list into a short one.
      local seen = {}
      for _, id in ipairs(game.spells()) do
        local r = res.spell(id)
        if r and r.name and spell_available(r, p, blue) then
          local row = make_spell(id, r.name)
          if row and not seen[row.label] then
            seen[row.label] = true
            rows[#rows + 1] = row
          end
        end
      end
      for _, id in ipairs(game.abilities()) do
        local r = res.ability(id)
        -- Sub-list rows (Phantom Roll, Ready...) are not abilities; traits are not usable.
        if r and r.name and (r.sub or 0) == 0 and r.kind ~= 4 then
          local row = make_ability(id, r.name)
          if row and not seen[row.label] then
            seen[row.label] = true
            rows[#rows + 1] = row
          end
        end
      end
      table.sort(rows, function(a, b) return a.label:lower() < b.label:lower() end)
      return rows, missing
    end
    for _, id in ipairs(game.spells()) do
      local r = res.spell(id)
      if r and r.name and r.kind == group.dynamic.spell_kind and spell_available(r, p, blue) then
        rows[#rows + 1] = make_spell(id, r.name)
      end
    end
    table.sort(rows, function(a, b) return a.label:lower() < b.label:lower() end)
    return rows, missing
  end

  local spells = (group.kind == "spell") and learned_spells() or nil
  local abilities = (group.kind == "ability") and listed_abilities() or nil
  local blue = blue_set()
  local scanned

  for _, e in ipairs(group.entries) do
    local name = type(e) == "table" and e.name or e
    local kind = (type(e) == "table" and e.kind) or group.kind
    local section = type(e) == "table" and e.type or nil
    local main_only = type(e) == "table" and e.main_only
    local row
    if kind == "spell" then
      spells = spells or learned_spells()
      local id = spells[name]
      if id then
        local r = res.spell(id)
        if r and spell_available(r, p, blue) then
          if not (main_only and not (r.levels and r.levels[p.main_job] and p.main_level >= r.levels[p.main_job])) then
            row = make_spell(id, name)
          end
        end
      end
    else
      abilities = abilities or listed_abilities()
      local id = abilities[name]
      if not id then
        scanned = scanned or scan_abilities()
        local sid = scanned[name]
        -- sub-list rows (rolls, runes): trust the game's own check
        if sid and game.usable("ability", sid) then id = sid end
      end
      if id then row = make_ability(id, name) end
    end
    if row then
      row.section = section
      rows[#rows + 1] = row
    end
  end
  return rows, missing
end

-- Names in a group that resolve to no spell/ability record at all (typos), for the load-time report.
function M.unknown_names(group, all_spell_names, all_ability_names)
  local out = {}
  if group.dynamic then return out end
  for _, e in ipairs(group.entries) do
    local name = type(e) == "table" and e.name or e
    local kind = (type(e) == "table" and e.kind) or group.kind
    local known = (kind == "spell") and all_spell_names[name] or all_ability_names[name]
    if not known then out[#out + 1] = name end
  end
  return out
end

-- Insert section heading rows (debuffs): only sections that have rows.
function M.with_headings(group, rows)
  if not group.headings then return rows end
  local out = {}
  for _, h in ipairs(group.headings) do
    local first = true
    for _, r in ipairs(rows) do
      if r.section == h.type then
        if first then
          out[#out + 1] = { heading = true, label = h.label, section = h.type, name = "#" .. h.type }
          first = false
        end
        out[#out + 1] = r
      end
    end
  end
  return out
end

M.MUTED, M.GOLD = MUTED, GOLD
return M
