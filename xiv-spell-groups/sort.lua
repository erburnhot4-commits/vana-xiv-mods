-- sort.lua: fixed / auto (A to Z) / manual ordering, and the saved manual order per group and per job.
-- Rows come in fixed order (filter.build). Heading rows (debuffs) are kept; sorting happens inside each section.

local M = {}

local MODES = { fixed = true, auto = true, manual = true }

local function store()
  local s = storage.character
  s.sg = s.sg or {}
  s.sg.orders = s.sg.orders or {}
  return s.sg
end

function M.get_mode()
  local m = store().mode
  return MODES[m] and m or "fixed"
end

function M.set_mode(mode)
  if MODES[mode] then store().mode = mode end
end

local function key(group, job) return group.command .. "|" .. tostring(job) end

function M.saved(group, job) return store().orders[key(group, job)] end

function M.save(group, job, names)
  store().orders[key(group, job)] = names
  storage.save()
end

-- Order one run of entry rows (no headings) by the saved list; new entries go after their fixed-order predecessor.
local function manual(run, saved)
  if not saved then return run end
  local rank = {}
  for i, n in ipairs(saved) do rank[n] = i end
  local final, fresh = {}, {}
  for _, r in ipairs(run) do
    if rank[r.name] then final[#final + 1] = r else fresh[r.name] = true end
  end
  table.sort(final, function(a, b) return rank[a.name] < rank[b.name] end)
  local present = {}
  for _, r in ipairs(final) do present[r.name] = true end
  local prev
  for _, r in ipairs(run) do
    if fresh[r.name] then
      local at = 1
      if prev then
        for i, f in ipairs(final) do if f.name == prev then at = i + 1 break end end
      end
      table.insert(final, at, r)
      present[r.name] = true
      prev = r.name
    elseif present[r.name] then
      prev = r.name
    end
  end
  return final
end

local function auto(run)
  local out = {}
  for i, r in ipairs(run) do out[i] = r end
  table.sort(out, function(a, b)
    local x, y = a.label:lower(), b.label:lower()
    if x == y then return a.name < b.name end
    return x < y
  end)
  return out
end

-- rows: fixed order, may contain heading rows. Returns a new list in the mode's order.
function M.apply(group, job, rows, mode)
  if mode == "fixed" then return rows end
  local saved = (mode == "manual") and M.saved(group, job) or nil
  local out, run = {}, {}
  local function flush()
    local ordered = (mode == "auto") and auto(run) or manual(run, saved)
    for _, r in ipairs(ordered) do out[#out + 1] = r end
    run = {}
  end
  for _, r in ipairs(rows) do
    if r.heading then
      flush()
      out[#out + 1] = r
    else
      run[#run + 1] = r
    end
  end
  flush()
  return out
end

-- names of the entry rows in display order (headings left out)
function M.names(rows)
  local out = {}
  for _, r in ipairs(rows) do if not r.heading then out[#out + 1] = r.name end end
  return out
end

return M
