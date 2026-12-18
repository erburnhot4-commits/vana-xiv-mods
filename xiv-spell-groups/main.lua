-- main.lua: registers one command per group, owns the open / toggle flow.

local groups = require("groups").groups
local window = require("window")

local function blocked()
  local ok, ev = pcall(game.event)
  if ok and ev then return "an event is in progress" end
  return nil
end

local function register(group)
  local handler = function(...)
    local words = { ... }
    local target = (#words > 0) and table.concat(words, " ") or nil -- kept exactly as typed

    -- the same command typed again while its window is open closes it
    if window.is_open() and window.current() == group then
      window.close()
      return
    end
    local why = blocked()
    if why then
      chat.add("Spell Groups: not now, " .. why .. ".")
      return
    end
    window.open(group, target)
  end
  local ok, err = pcall(commands.register, group.command, handler)
  if not ok then chat.add("Spell Groups: //" .. group.command .. " not registered: " .. tostring(err)) end
end

for _, g in ipairs(groups) do register(g) end

-- a job change makes every list stale
events.on("job_change", function()
  if window.is_open() then window.close() end
end)
events.on("unload", function()
  if window.is_open() then window.close() end
end)
