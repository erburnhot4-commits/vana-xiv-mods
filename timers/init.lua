-- M18: bundled module sources. No native require for our own modules.
local startup={ready=false,phase='stagger',at=0,total=3,chunk=0,chunks=3,
  module='',failed=false,mode='bundled'}
mods.provide('startup_status',function()
  return {ready=startup.ready,phase=startup.phase,at=startup.at,total=startup.total,
    chunk=startup.chunk,chunks=startup.chunks,module=startup.module,
    failed=startup.failed,mode=startup.mode}
end)
local native_require=require
local module_sources,module_cache,module_loading={},{},{}
local module_hook=rawget(_ENV,'__xiv_module_loaded')
local sleep_fn=sleep
local function install(t,label)
  if type(t)~='table' then error('M18 chunk '..label..': not a table',0) end
  for k,v in pairs(t) do
    if type(k)~='string' or type(v)~='string' then
      error('M18 chunk '..label..': bad entry',0)
    end
    module_sources[k]=v
  end
end
local function read_chunk(label)
  local text=fs and fs.read and fs.read(label)
  if type(text)~='string' or text=='' then
    local alt=fs and fs.read and fs.read(label..'.lua')
    if type(alt)=='string' then text=alt end
  end
  if type(text)=='string' and text~='' then
    local f,err=load(text,'@'..label,'t',_ENV)
    if not f then error('M18 chunk '..label..': '..tostring(err),0) end
    local ok,t=pcall(f)
    if not ok then error('M18 chunk '..label..': '..tostring(t),0) end
    return t
  end
  -- Fixture/edge fallback only; the shipped client reads chunks with fs.read.
  local ok,t=pcall(native_require,label)
  if not ok then error('M18 chunk '..label..': '..tostring(t),0) end
  return t
end
local chunks={"_m18_00","_m18_01","_m18_02"}
if sleep_fn and not rawget(_ENV,'__xiv_fixture') then
  local h=0
  for i=1,#"timers" do h=(h*31+string.byte("timers",i))%9973 end
  local delay=(h%24)*0.10
  if delay>0 then sleep_fn(delay) end
end
for i,label in ipairs(chunks) do
  startup.chunk=i
  install(read_chunk(label),label)
  if sleep_fn then sleep_fn(0) end
end
function require(name)
  if module_cache[name]~=nil then return module_cache[name] end
  local source=module_sources[name]
  if not source then return native_require(name) end
  if module_loading[name] then error('M18 require cycle: '..name,0) end
  module_loading[name]=true
  local f,err=load(source,'@'..name:gsub('%.','/')..'.lua','t',_ENV)
  if not f then module_loading[name]=nil;error('M18 compile '..name..': '..tostring(err),0) end
  local ok,value=pcall(f,name)
  module_loading[name]=nil
  if not ok then error('M18 module '..name..': '..tostring(value),0) end
  if module_hook then module_hook(name,value) end
  if value~=nil then module_cache[name]=value end
  return value
end
local imports={"durations","engine","rows"}
startup.phase='modules'
for i,name in ipairs(imports) do
  startup.at=i;startup.module=name
  local ok,err=pcall(require,name)
  if not ok then
    startup.failed=true;startup.phase='failed'
    if log and log.error then log.error('M18 startup '..name..': '..tostring(err)) end
    error(err,0)
  end
  if sleep_fn then sleep_fn(0) end
end
startup.phase='entry';startup.module='init.lua body'
-- Timers (the timers add-ons): our recasts, the effects on us and our party, and the ones we put on monsters, each in
-- a separate edge window so /uimodes shows and hides each. The classic UI draws them as the one Timers window with
-- three sections. The tracking and LandSandBoat's durations are this mod's (engine.lua, durations.lua); other mods add
-- rows through its service (the `timers` namespace calls it), shown whether the setting is on or not.

local E = require("engine")
local R = require("rows")
local D = require("durations")

-- A client older than the mod's rows (no res.status_info) fills the sections from its tracking.
local OWN_ROWS = res.status_info ~= nil

local WINDOWS = {
  { id = "recasts", title = "Recasts" },
  { id = "buffs", title = "Buffs" },
  { id = "debuffs", title = "Debuffs" },
}
local published={}
local function same(a,b)
  if type(a)~=type(b) then return false end
  if type(a)~='table' then return a==b end
  for k,v in pairs(a) do if not same(v,b[k]) then return false end end
  for k in pairs(b) do if a[k]==nil then return false end end
  return true
end
local function copy(v)
  if type(v)~='table' then return v end
  local out={};for k,x in pairs(v) do out[k]=copy(x) end;return out
end

local function show()
  published={}
  for _, w in ipairs(WINDOWS) do
    -- Per-window switch (Recasts / Buffs / Debuffs). A section is drawn only while its edge
    -- window is open, so closing it removes that one section (tracking keeps running).
    if settings.get(w.id) ~= false then
      ui.window(w.id, {
        edge = true, panel = "timers_" .. w.id, resize = true, title = w.title,
        -- builtin: an older client fills the section from its tracking (it does not read `groups`).
        elements = { { type = "timers", id = "rows", section = w.id, builtin = settings.get("on") == true, groups = {} } },
      })
      ui.open(w.id)
    else
      ui.close(w.id)
    end
  end
end

local function refresh()
  if not OWN_ROWS then return end
  local secs = R.sections(settings.get("on") == true)
  for k, w in ipairs(WINDOWS) do
    if settings.get(w.id) ~= false and not same(published[k],secs[k]) then
      ui.update(w.id, "rows", { groups = secs[k] })
      published[k]=copy(secs[k])
    end
  end
end

show()
events.on("settings_changed", function()
  show()
  refresh()
end)

-- The windows follow at the next refresh (every action in the zone comes here).
events.on("action", function(a) if D.ready() then E.on_action(a) end end)
events.on("battle_message", function(_, target, message, param)
  if D.ready() then E.on_message(target, param, message) end
end)
events.on("party_buffs", function() if D.ready() then E.on_party_effects() end end)
events.on("zone_change", function() E.on_zone() end)

timer.every(0.25, function()
  if D.ready() then E.maintain() end
  refresh()
end)
local warmup_timer
warmup_timer = timer.every(0.05, function()
  local durations_ready = D.warmup()
  local rows_ready = R.warmup()
  if durations_ready and rows_ready then
    timer.cancel(warmup_timer)
    warmup_timer = nil
    local lg=log and (log.info or log.warn);if lg then lg('timers: warmup finished') end
  end
end)

-- The `timers` namespace's calls from other mods (with their id first).
-- They show at the next refresh (the caller may be where game state cannot be read).
mods.provide("add", function(mod_id, name, seconds, options) R.add(mod_id, name, seconds, options) end)
mods.provide("remove", function(mod_id, name) R.remove(mod_id, name) end)
mods.provide("clear", function(mod_id) R.clear(mod_id) end)
-- The effects we keep on an entity: {status, name, left, secs}.
mods.provide("effects_on", function(id) if not D.ready() then return {} end; return E.effects_on(id) end)

startup.ready=true;startup.phase='ready'
