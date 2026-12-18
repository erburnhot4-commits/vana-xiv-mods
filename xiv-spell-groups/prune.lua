-- prune.lua: the Prune mode. Enter/A turns an entry on or off instead of using it. A turned-off entry is
-- greyed while pruning and left out of the list the rest of the time. Kept per character, per group, by
-- entry name, so an entry stays off whichever job the list is opened on.

local M = {}

local function store()
  local s = storage.character
  s.sg = s.sg or {}
  s.sg.off = s.sg.off or {}
  return s.sg.off
end

local function group_set(group)
  local all = store()
  all[group.command] = all[group.command] or {}
  return all[group.command]
end

function M.is_off(group, name)
  local set = store()[group.command]
  return (set and set[name] == true) or false
end

-- Turns `name` off or on; returns its new state and saves.
function M.toggle(group, name)
  local set = group_set(group)
  local off = not set[name]
  set[name] = off or nil
  storage.save()
  return off
end

function M.count(group)
  local n = 0
  for _ in pairs(store()[group.command] or {}) do n = n + 1 end
  return n
end

-- Marks each entry row with `off`. Heading rows are left alone.
function M.mark(group, rows)
  local set = store()[group.command]
  if not set then return rows end
  for _, r in ipairs(rows) do
    if not r.heading and set[r.name] then r.off = true end
  end
  return rows
end

-- The rows to show: all of them while pruning (turned-off ones greyed), only the turned-on ones otherwise.
function M.shown(rows, pruning)
  if pruning then return rows end
  local out = {}
  for _, r in ipairs(rows) do
    if r.heading or not r.off then out[#out + 1] = r end
  end
  return out
end

return M