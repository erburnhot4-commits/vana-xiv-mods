-- window.lua: the one native ui.window every group shares, its cursor, confirm / cancel, and the two
-- editing sessions: Prune (turn entries off/on) and Manual sorting (pick a row up, move it, put it down).
-- Same window id for all groups, so the client keeps ONE remembered place (`mod:<mod>:spell_groups`).

local filter = require("filter")
local sort = require("sort")
local prune = require("prune")

local M = {}

local WIN = "spell_groups"
local HELP = "Up/Down select, Enter confirm, Esc close"
local HELP_PRUNE = "Prune: Enter/A turns the row under the cursor off or on. Done finishes; Esc closes."
local HELP_SORT = "Sort: Enter/A picks the row up, Up/Down carry it, Enter/A puts it down. Done finishes."

-- How often the carried row is moved to the list's cursor: the client sends no event for the arrows,
-- so the cursor is read here while a row is picked up.
local FOLLOW = 0.05

local S = {
  group = nil,   -- the group table showing
  target = nil,  -- the target exactly as typed (string) or nil
  rows = {},     -- rows as displayed (entries and headings)
  pruning = false, -- prune session: confirm turns an entry off/on instead of using it
  sorting = false, -- sorting session: confirm picks a row up instead of using it
  picked = nil,    -- the row being carried (index into S.rows), or nil
}

local function player_job() return game.player().main_job end

local function ui_rows(rows, picked)
  local out = {}
  for i, r in ipairs(rows) do
    if r.heading then
      out[#out + 1] = { cells = { r.label, "" }, colour = filter.GOLD }
    else
      local note = (i == picked) and "moving" or (r.off and "off" or (r.note or ""))
      local row = { cells = { r.label, note }, icon = { kind = r.kind, id = r.id } }
      if i == picked then row.colour = filter.GOLD
      elseif r.off or r.dim then row.colour = filter.MUTED end
      out[#out + 1] = row
    end
  end
  return out
end

local function first_entry(rows)
  for i, r in ipairs(rows) do if not r.heading then return i end end
  return 1
end

local function title()
  local t = S.group.title
  if S.pruning then t = t .. " (pruning)"
  elseif S.sorting then t = t .. (S.picked and " (moving)" or " (sorting)") end
  return t
end

local function target_text()
  return "Target: " .. (S.target or "default") .. "   Order: " .. sort.get_mode()
end

local function redraw(at)
  local elements = {
    { type = "text", id = "target", text = target_text(), dim = true },
  }
  -- The list sits before the buttons so the cursor starts on the first skill, not on a button; the
  -- client keeps the cursor on its element by id, so it stays on the list when the window is redrawn.
  elements[#elements + 1] = { type = "list", id = "list", rows = ui_rows(S.rows, S.picked),
    height = math.min(math.max(#S.rows, 1), 12), at = at or first_entry(S.rows),
    columns = { { title = "" }, { title = "", width = 70, align = "right" } } }
  if S.pruning or S.sorting then
    -- An editing session: one button back out. Enter/A edits instead of using the row meanwhile.
    elements[#elements + 1] = { type = "buttons", id = "done", items = { "Done" } }
  else
    -- One row, all plain buttons: a marked row would send nothing when the option already chosen is
    -- pressed again, and Manual must always be able to start a sorting session. The order in use is
    -- shown in the line above.
    elements[#elements + 1] = { type = "buttons", id = "order", items = { "Fixed", "Auto", "Manual" } }
    elements[#elements + 1] = { type = "buttons", id = "prune", items = { "Prune" } }
  end
  local help = HELP
  if S.pruning then help = HELP_PRUNE elseif S.sorting then help = HELP_SORT end
  ui.window(WIN, { title = title(), width = 280,
    help = help, elements = elements })
end

function M.is_open() return ui.is_open(WIN) end
function M.current() return S.group end

function M.close()
  ui.close(WIN)
  S.group, S.pruning, S.sorting, S.picked = nil, false, false, nil
end

-- Rebuild the rows for the current group from the client's data, in the current sort mode.
local function rebuild()
  local rows = filter.build(S.group)
  prune.mark(S.group, rows)
  rows = filter.with_headings(S.group, rows)
  S.rows = prune.shown(sort.apply(S.group, player_job(), rows, sort.get_mode()), S.pruning)
end

-- Open (or switch to) a group. Returns false and prints when nothing is available.
function M.open(group, target)
  S.group, S.target = group, target
  S.pruning, S.sorting, S.picked = false, false, nil
  rebuild()
  local any = false
  for _, r in ipairs(S.rows) do if not r.heading then any = true break end end
  if not any then
    S.group = nil
    ui.close(WIN)
    chat.add("No " .. group.title .. " spells available.")
    return false
  end
  redraw()
  ui.open(WIN)
  return true
end

-- What to send for a row. A typed target is passed through unchanged; otherwise the decided defaults.
local function target_for(row)
  if S.target and S.target ~= "" then return S.target end
  if settings.get("no_target") == "client" then return nil end -- let the client choose its usual target
  if row.self_only then return "<me>" end
  return S.group.default_target or "<st>"
end

local function fire(row, target)
  local ok, err
  if row.kind == "spell" then
    ok, err = pcall(actions.cast, row.id, target)
  else
    ok, err = pcall(actions.ability, row.id, target)
  end
  if not ok then chat.add("Spell Groups: " .. tostring(err)) end
end

local function set_mode(name)
  sort.set_mode(name)
  rebuild()
  redraw()
end

local function cast_at(index)
  local row = S.rows[index]
  if not row or row.heading then return end
  local target = target_for(row)
  M.close() -- the window is gone before the action runs
  fire(row, target)
end

-- Prune: the row under the cursor goes off (or back on) and stays on screen, greyed, until Done.
local function toggle_at(index)
  local row = S.rows[index]
  if not row or row.heading then return end
  prune.toggle(S.group, row.name)
  rebuild()
  redraw(index)
end

-- Sorting: move the carried row to `to`, keeping the sections (heading rows) in place, and save the order.
local function move_picked(to)
  local from = S.picked
  if not from or from == to or not S.rows[to] or not S.rows[from] then return false end
  local row, other = S.rows[from], S.rows[to]
  if row.heading or other.heading then return false end
  table.remove(S.rows, from)
  table.insert(S.rows, to, row)
  sort.save(S.group, player_job(), sort.names(S.rows))
  S.picked = to
  return true
end

-- Sorting: Enter/A on the row under the cursor picks it up, or puts it down where it is now.
local function pick_at(index)
  local row = S.rows[index]
  if not row or row.heading then return end
  if S.picked == index then
    S.picked = nil
  elseif S.picked then
    move_picked(index)
    S.picked = nil
  else
    S.picked = index
  end
  redraw(index)
end

local function start_sorting()
  -- The session edits the manual order, so Manual becomes the mode it leaves behind.
  sort.set_mode("manual")
  S.pruning, S.sorting, S.picked = false, true, nil
  rebuild()
  redraw()
end

local function start_pruning()
  S.pruning, S.sorting, S.picked = true, false, nil
  rebuild()
  redraw()
end

local function finish()
  S.pruning, S.sorting, S.picked = false, false, nil
  rebuild()
  redraw()
end

-- While a row is carried, the arrows have moved the list's cursor: put the carried row there.
timer.every(FOLLOW, function()
  if not S.sorting or not S.picked or not S.group then return end
  if not ui.is_open(WIN) then return end
  local at = ui.get(WIN, "list").at
  if type(at) == "number" and at ~= S.picked and move_picked(at) then redraw(at) end
end)

ui.on(WIN, function(_, e)
  if not S.group then return end -- an event after a cast closed the window
  if e.kind == "select" and e.id == "list" then
    if S.pruning then toggle_at(e.index)
    elseif S.sorting then pick_at(e.index)
    else cast_at(e.index) end
  elseif e.kind == "press" and e.id == "done" then
    finish()
  elseif e.kind == "press" and e.id == "order" then
    if e.index == 1 then set_mode("fixed")
    elseif e.index == 2 then set_mode("auto")
    elseif e.index == 3 then start_sorting() end
  elseif e.kind == "press" and e.id == "prune" then
    start_pruning()
  elseif e.kind == "close" then
    S.group, S.pruning, S.sorting, S.picked = nil, false, false, nil
  end
end)

return M