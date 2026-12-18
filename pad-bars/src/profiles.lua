-- Saved sets and generation: the pure preview/merge model (ported from Pad Bars Expanded).
-- No storage writes, game reads or command execution happen here.
--
-- Sides are this mod's STORAGE keys. L2 and R2 deliberately keep the stock keys "lt" and "rt".

local M = {}
M.sides = { "l1", "r1", "lt", "rt", "l1r1", "l2r2" }
M.buttons = { "up", "right", "down", "left", "y", "b", "a", "x" }
M.side_names = { l1 = "L1", r1 = "R1", lt = "L2", rt = "R2", l1r1 = "L1+R1", l2r2 = "L2+R2" }
M.button_names = { up = "Up", right = "Right", down = "Down", left = "Left", y = "Y", b = "B", a = "A", x = "X" }

function M.slot_name(side, button)
  return (M.side_names[side] or side) .. " " .. (M.button_names[button] or button)
end

function M.copy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do out[k] = M.copy(v) end
  return out
end

function M.same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not M.same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

local function occupied(slot)
  return type(slot) == "table" and type(slot.lines) == "table" and #slot.lines > 0
end

-- How many of the job's 48 slots hold a macro.
function M.count(bars)
  local n = 0
  for _, side in ipairs(M.sides) do
    for _, button in ipairs(M.buttons) do
      if occupied(type(bars) == "table" and type(bars[side]) == "table" and bars[side][button]) then n = n + 1 end
    end
  end
  return n
end

-- What a preview row shows for a slot: its name, or the first macro line when it has no name.
local function shown_name(slot)
  if type(slot) ~= "table" then return "(empty)" end
  local name = type(slot.name) == "string" and slot.name:match("^%s*(.-)%s*$") or ""
  if name == "" then
    local first = type(slot.lines) == "table" and slot.lines[1]
    name = type(first) == "string" and first or "(unnamed)"
  end
  return name
end

local function signature(slot)
  if not occupied(slot) then return nil end
  for _, line in ipairs(slot.lines) do if type(line) ~= "string" then return nil end end
  return table.concat(slot.lines, "\n")
end

-- Fills empty slots, and in mode "generated" also refreshes slots that were generated and never edited.
-- No mode ever overwrites a manual slot. `candidates` are builder entries; `command(entry)` gives the
-- macro line for one. Returns the new bars table and the list of changes.
function M.generate(existing, candidates, mode, command)
  local result = M.copy(existing or {})
  local changes = {}
  local next_action = 1
  local used = {}
  for _, side in ipairs(M.sides) do
    for _, button in ipairs(M.buttons) do
      local old = type(result[side]) == "table" and result[side][button]
      if occupied(old) then used[signature(old) or ""] = true end
    end
  end
  for _, side in ipairs(M.sides) do
    for _, button in ipairs(M.buttons) do
      local old = type(result[side]) == "table" and result[side][button] or nil
      local editable = not occupied(old) or (mode == "generated" and type(old.pbe_generated) == "string"
        and old.pbe_generated == signature(old))
      if editable then
        local entry, line
        while next_action <= #candidates do
          entry = candidates[next_action]
          next_action = next_action + 1
          line = command(entry)
          if line and not used[line] then break end
          line = nil
        end
        if line then
          if type(result[side]) ~= "table" then result[side] = {} end
          -- Keep display preferences when refreshing a generated slot.
          local slot = M.copy(old or {})
          slot.name = entry.name
          slot.lines = { line }
          slot.pbe_generated = line
          result[side][button] = slot
          used[line] = true
          changes[#changes + 1] = { side = side, button = button, label = M.slot_name(side, button),
            before = old and occupied(old) and shown_name(old) or "(empty)", after = entry.name }
        end
      end
    end
  end
  return result, changes
end

-- One row per slot, so removals are visible before a snapshot restore.
function M.diff(before, after)
  local rows = {}
  for _, side in ipairs(M.sides) do
    for _, button in ipairs(M.buttons) do
      local old = type(before) == "table" and type(before[side]) == "table" and before[side][button]
      local new = type(after) == "table" and type(after[side]) == "table" and after[side][button]
      rows[#rows + 1] = { M.slot_name(side, button), old and shown_name(old) or "(empty)", new and shown_name(new) or "(empty)" }
    end
  end
  return rows
end

-- Restores only the 48 advertised slots. Unknown job/set fields belong to other versions or the user
-- and must not disappear when an old snapshot is restored.
function M.restore(current, snapshot)
  local out = M.copy(current or {})
  for _, side in ipairs(M.sides) do
    local saved = type(snapshot) == "table" and snapshot[side] or nil
    if out[side] == nil and type(saved) == "table" then out[side] = {} end
    if type(out[side]) == "table" then
      for _, button in ipairs(M.buttons) do
        out[side][button] = type(saved) == "table" and M.copy(saved[button]) or nil
      end
    end
  end
  return out
end

return M
