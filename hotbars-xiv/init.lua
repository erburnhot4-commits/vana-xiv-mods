-- M18: bundled module sources. No native require for our own modules.
local startup={ready=false,phase='stagger',at=0,total=14,chunk=0,chunks=7,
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
local chunks={"_m18_00","_m18_01","_m18_02","_m18_03","_m18_04","_m18_05","_m18_06"}
if sleep_fn and not rawget(_ENV,'__xiv_fixture') then
  local h=0
  for i=1,#"hotbars-xiv" do h=(h*31+string.byte("hotbars-xiv",i))%9973 end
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
local imports={"src.builder","src.jobs","src.data","src.actions","src.runner","src.chooser","src.keys","src.ghost","src.palette","src.style","src.bar","src.manager","src.menu","src.stock"}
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
-- Hotbars (from PR #88 by Arusia): bars of multi-line macros that load by main job, then sub job; each slot shows its
-- action's icon and recast, in a frame whose + / - show more or fewer bars. A slot's right-click menu puts a spell,
-- an ability, an existing macro or one of the job's library macros in it. The manager's Builder makes library macros
-- (spells, abilities, weapon skills, pet commands, items, equipment, system commands or typed lines); the palette
-- shows them as tiles to drag onto the bars. See src/data.lua for macros.json. //hbx opens the manager.

local data = require("src.data")
local bar = require("src.bar")
local manager = require("src.manager")
local stock = require("src.stock")
local menu = require("src.menu")
local palette = require("src.palette")
local jobs = require("src.jobs")

local ok, err = data.init({
  read = fs.read,
  write = fs.write,
  decode = json.decode,
  encode = function(value) return json.encode(value, { pretty = true }) end,
  log = log.warn,
})
if not ok then
  chat.add("Hotbars XIV: macros.json could not be read (" .. tostring(err) .. "); a copy was kept as macros.json.bad.")
end

-- The game's macro palette hides only once this fork actually has a macro to
-- show. An empty fork must not take away the stock palette the player was
-- already using.
local warned_empty = false

local function any_macros()
  local main, sub = jobs.current()
  if not main then return false end
  local eff = data.effective(main, sub)
  for _, bar in pairs(eff or {}) do
    for _, cell in pairs(bar or {}) do
      if cell and cell.macro then return true end
    end
  end
  return false
end

local function apply_stock_palette()
  local has = any_macros()
  ui.native.hide("palette", settings.get("on") and settings.get("hide_stock") and has)
  if not warned_empty and jobs.current() then
    warned_empty = true
    if not has then
      chat.add("Hotbars XIV: no macros for this job yet; the game's macro palette stays visible. //hbx builds one.")
    end
  end
end

-- After a macro or the library changed: the bars, the manager's lists, the
-- palette's tiles, and whether the stock palette should be hidden.
local function changed()
  apply_stock_palette()
  bar.rebuild()
  manager.refresh()
  palette.set_job(jobs.current())
end

bar.hooks.open_manager = manager.open
bar.hooks.slot_menu = menu.open
bar.hooks.changed = changed
menu.hooks.open_manager = manager.open
menu.hooks.changed = changed
manager.hooks.changed = changed
manager.hooks.rebind = bar.rebind
manager.hooks.palette = palette.toggle
palette.hooks.edit = manager.edit_entry
palette.hooks.drag_ended = bar.tile_drag_ended

local function refresh()
  apply_stock_palette()
  bar.rebind()
  changed()
end

refresh()
-- The jobs can arrive after the mod loads, and a job change swaps the macros.
events.on("job_change", refresh)
events.on("settings_changed", refresh)
timer.every(1, bar.tick)
local recast_at = -1
timer.every(0.05, function()
  local now = os.clock()
  if bar.recasting() or now - recast_at >= 0.25 then recast_at = now; bar.recasts() end
end)

-- The forms of //hbx as mod.toml declares them: what the chat line's hint and //mods show.
local function usage()
  chat.add("Hotbars XIV:")
  for _, line in ipairs(commands.usage("hbx")) do chat.add("  " .. line) end
end

commands.register("hbx", function(cmd, a, b)
  cmd = (cmd or ""):lower()
  if cmd == "" then
    manager.toggle()
  elseif cmd == "show" then
    bar.set_hidden(false)
  elseif cmd == "hide" then
    bar.set_hidden(true)
  elseif cmd == "more" then
    bar.grow(1)
  elseif cmd == "fewer" then
    bar.grow(-1)
  elseif cmd == "palette" then
    palette.set_job(jobs.current())
    palette.toggle()
  elseif cmd == "run" then
    local bn, sn = tonumber(a), tonumber(b)
    if bn and sn then bar.fire(bn, sn) else usage() end
  elseif cmd == "wipestock" then
    stock.start_wipe()
  elseif cmd == "restorestock" then
    stock.restore()
  elseif cmd == "reload" then
    local loaded, why = data.load()
    if not loaded then chat.add("Hotbars XIV: macros.json could not be read (" .. tostring(why) .. ").") end
    changed()
  else
    usage()
  end
end)

startup.ready=true;startup.phase='ready'
