-- Saved sets and generation window (ported from Pad Bars Expanded).
-- Every change is previewed first; nothing is written until Confirm. Only the current main job's 48 slots
-- are ever touched, and generation never overwrites a manual slot.

local model = require("src.profiles")
local builder = require("src.builder")

local M = { window = "sets", confirm = "sets_confirm" }
local state = {}
local SOURCES = { "ma", "ja", "pet", "ws", "item" }

local function job()
  local me = game.player()
  return me and me.main_job and res.job(me.main_job)
end

local function current()
  local bars = storage.account.bars
  return type(bars) == "table" and type(bars[state.job]) == "table" and bars[state.job] or {}
end

local function snapshots(create)
  local s = storage.account
  if type(s.pbe_snapshots) ~= "table" then
    if not create then return {} end
    s.pbe_snapshots = {}
  end
  if type(s.pbe_snapshots[state.job]) ~= "table" then
    if not create then return {} end
    s.pbe_snapshots[state.job] = {}
  end
  return s.pbe_snapshots[state.job]
end

local function valid()
  if job() ~= state.job then
    ui.close(M.confirm)
    ui.close(M.window)
    chat.add("Pad Bars: job changed. No set changes were saved; reopen Sets.")
    return false
  end
  return true
end

local function refresh()
  local names, ids = {}, {}
  local list = snapshots(false)
  for id, snap in pairs(list) do
    if type(snap) == "table" then ids[#ids + 1] = id end
  end
  -- Ids are numeric strings; sort them as numbers so "10" follows "9".
  table.sort(ids, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
  for _, id in ipairs(ids) do
    names[#names + 1] = tostring(list[id].name or "?") .. " (" .. model.count(list[id].bars) .. "/48)"
  end
  state.ids = ids
  ui.update(M.window, "snapshot", { items = #names > 0 and names or { "No saved snapshots" }, at = 1 })
  ui.update(M.window, "summary", { text = (state.job or "?") .. ": " .. model.count(current())
    .. "/48 occupied. Manual slots are never replaced by generation." })
end

function M.close()
  ui.close(M.confirm)
  ui.close(M.window)
  state = {}
end

local function preview(title, rows, apply)
  state.apply = apply
  ui.window(M.confirm, { title = title, width = 490, modal = true, elements = {
    { type = "text", id = "hint", text = "Review all affected slots. Confirm writes only this job. Cancel changes nothing." },
    { type = "list", id = "changes", rows = rows, height = 8,
      columns = { { title = "Slot", width = 105 }, { title = "Before", width = 150 }, { title = "After", width = 0 } } },
    { type = "buttons", id = "buttons", items = { "Confirm", "Cancel" } },
  } })
  ui.open(M.confirm)
end

-- `done()` is called after a confirmed change has been saved, so the editor can refresh itself.
function M.open(done)
  state = { job = job(), done = done }
  if not state.job then return end
  ui.window(M.window, { title = "Pad Bars saved sets / generation", width = 450, modal = true, elements = {
    { type = "text", id = "summary", text = "" },
    { type = "dropdown", id = "snapshot", label = "Saved snapshot", items = { "No saved snapshots" }, at = 1 },
    { type = "input", id = "name", label = "Snapshot name (optional)", text = "", max = 40 },
    { type = "buttons", id = "snap_buttons", items = { "Save snapshot", "Preview restore", "Delete snapshot" } },
    { type = "dropdown", id = "source", label = "Generate from",
      items = { "Spells", "Abilities", "Pet abilities", "Weapon skills", "Items" }, at = 1 },
    { type = "choice", id = "mode", label = "Generation", items = { "Fill empty slots", "Refresh generated slots" }, at = 1 },
    { type = "buttons", id = "buttons", items = { "Preview generation", "Close" } },
  } })
  ui.open(M.window)
  refresh()
end

-- Concurrent edits cause a refused commit, not lost data.
local function same_current(baseline)
  return model.same(current(), baseline)
end

ui.on(M.confirm, function(_, e)
  if e.kind ~= "press" or e.id ~= "buttons" then return end
  ui.close(M.confirm)
  local apply = state.apply
  state.apply = nil
  if e.index == 1 and valid() and apply then
    if apply() ~= false then
      storage.save()
      if state.done then state.done() end
      refresh()
    end
  end
end)

ui.on(M.window, function(_, e)
  if e.kind ~= "press" or not valid() then return end
  if e.id == "buttons" and e.index == 2 then
    M.close()
    return
  end
  if e.id == "snap_buttons" then
    local list = snapshots(false)
    local id = state.ids and state.ids[ui.get(M.window, "snapshot").at or 1]
    local selected = id and list[id]
    if e.index == 1 then
      local bars = model.copy(current())
      local name = (ui.get(M.window, "name").text or ""):match("^%s*(.-)%s*$")
      if name == "" then name = "Snapshot " .. (#state.ids + 1) end
      -- Ids are string keys in the saved JSON, to avoid sparse-array ambiguity.
      local new_id = 1
      while list[tostring(new_id)] do new_id = new_id + 1 end
      new_id = tostring(new_id)
      preview("Save snapshot: " .. name, model.diff(bars, bars), function()
        local target = snapshots(true)
        if target[new_id] then
          chat.add("Pad Bars: snapshot list changed; try again.")
          return false
        end
        target[new_id] = { name = name, bars = model.copy(bars) }
      end)
    elseif selected and e.index == 2 then
      local baseline = model.copy(current())
      local restore = model.restore(baseline, selected.bars)
      preview("Restore snapshot: " .. tostring(selected.name), model.diff(baseline, restore), function()
        if not same_current(baseline) then
          chat.add("Pad Bars: slots changed since preview; no restore.")
          return false
        end
        storage.account.bars = type(storage.account.bars) == "table" and storage.account.bars or {}
        storage.account.bars[state.job] = model.copy(restore)
      end)
    elseif selected and e.index == 3 then
      preview("Delete snapshot: " .. tostring(selected.name), { { "Snapshot", tostring(selected.name), "(deleted)" } }, function()
        local target = snapshots(false)
        if target[id] ~= selected then
          chat.add("Pad Bars: snapshot changed; try again.")
          return false
        end
        target[id] = nil
      end)
    end
  elseif e.id == "buttons" and e.index == 1 then
    local kind = SOURCES[ui.get(M.window, "source").at or 1] or "ma"
    builder.reset_blue()
    local candidates = builder.find(kind, "")
    for _, entry in ipairs(candidates) do entry.kind = kind end
    local baseline = model.copy(current())
    local generated, changes = model.generate(baseline, candidates,
      ui.get(M.window, "mode").at == 2 and "generated" or "empty", builder.command)
    if #changes == 0 then
      ui.update(M.window, "summary", { text = "No changes: no empty/unedited generated slots or no new eligible actions." })
      return
    end
    local rows = {}
    for _, c in ipairs(changes) do rows[#rows + 1] = { c.label, c.before, c.after } end
    preview("Generate " .. #changes .. " slots (manual slots preserved)", rows, function()
      if not same_current(baseline) then
        chat.add("Pad Bars: slots changed since preview; no generation.")
        return false
      end
      storage.account.bars = type(storage.account.bars) == "table" and storage.account.bars or {}
      storage.account.bars[state.job] = model.copy(generated)
    end)
  end
end)

events.on("zone_change", M.close)

return M
