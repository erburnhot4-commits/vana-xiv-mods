-- M18: bundled module sources. No native require for our own modules.
local startup={ready=false,phase='stagger',at=0,total=5,chunk=0,chunks=2,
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
local chunks={"_m18_00","_m18_01"}
if sleep_fn and not rawget(_ENV,'__xiv_fixture') then
  local h=0
  for i=1,#"focus-target-xiv" do h=(h*31+string.byte("focus-target-xiv",i))%9973 end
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
local imports={"src.config_schema","src.hud_config","src.hud_drag","src.target_palette","src.xiv"}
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
-- HUD gauges, not ui.window: focus and last target share Target Bar XIV's art.
local palette = require("src.target_palette")
local X = require("src.xiv")
local built, enabled, last = false, true, nil
local preview=false
local shown=false
local cfg=require('src.hud_config').new(settings,require('src.config_schema'),{
 capture=function()return {enabled=enabled,preview=preview} end,
 preview=function(on)enabled=true;preview=on;last=nil end,
 restore=function(s)enabled=s.enabled;preview=s.preview;last=nil end,
})
local settings=cfg.settings
local move_units=1
local draggers={focus=require('src.hud_drag').new(cfg,'offset_x','offset_y',function()return move_units end),last=require('src.hud_drag').new(cfg,'last_x','last_y',function()return move_units end)}
mods.provide('busy',function()return require('src.hud_config').active() end)
local suffixes = { "track", "fill", "border", "name", "hpp", "grip" }
local kinds = { { "focus", "Focus", "focus_target" }, { "last", "Last", "last_target" } }

-- One switch per readout.
local function show_kind(k)
  if k == "focus" then return settings.get("show_focus") ~= false end
  return settings.get("show_last") ~= false
end

local function hide()
  if not built or not shown then return end
  for _, row in ipairs(kinds) do
    for _, s in ipairs(suffixes) do hud.set("xft_" .. row[1] .. "_" .. s, { visible = false }) end
  end
  shown=false
end

local function ensure()
  if built then return end
  for _, row in ipairs(kinds) do
    local id, field = "xft_" .. row[1], row[3]
    for i, part in ipairs({ { "track", "bar_track" }, { "fill", "fill_white" }, { "border", "bar_border" } }) do
      hud.image(id .. "_" .. part[1], { path = "img/" .. part[2] .. ".png", x = 0, y = 0, w = 300, h = 12, layer = 9 + i, visible = false })
    end
    for _, part in ipairs({ "name", "hpp" }) do
      hud.text(id .. "_" .. part, { x = 0, y = 0, text = "", size = 1, font = "regular",
        align = part == "hpp" and "right" or "left", outline = { 0, 0, 0, 210 }, layer = 13, visible = false })
    end
    hud.rect(id .. "_grip", { x = 0, y = 0, w = 300, h = 34, colour = { 0, 0, 0, 1 }, layer = 14, visible = false })
    hud.on(id .. "_grip", function(_, e)
      if draggers[row[1]](e) then return end
      if e.kind == "click" and (not e.button or e.button=='left') then
        local me = game.player()
        if me and me[field] then X.target(me[field]) end
      end
    end)
  end
  built = true
end

local draw_at = -1
events.on("frame", function()
  -- Settled gate: once built (`last` set), re-check at ~15 Hz; unbuilt or hidden runs every frame.
  local now = os.clock()
  if last and now - draw_at < .066 then return end
  draw_at = now
  local on = enabled and settings.get("on")
  X.native("focus", on)
  local me = on and game.player()
  if preview and on then me={focus_target=-1,last_target=-2} end
  if not me then hide(); last = nil; return end
  local rows, sig = {}, {}
  local looked,entity
  for _, row in ipairs(kinds) do
    if show_kind(row[1]) then
      local key = me[row[3]]
      if key and key~=looked and not preview then entity=game.entity(key);looked=key end
      local t = preview and {id=key,name='PREVIEW '..row[2],kind='mob',hpp=73,targetable=true} or (key and entity)
      if t and not t.hidden and t.targetable ~= false then
        local colours=palette(t)
        rows[#rows + 1] = { row = row, entity = t, colours = colours }
        sig[#sig + 1] = table.concat({ row[1], t.id, t.hpp or 0, t.name or "", table.concat(colours.fill, ",") }, ":")
      end
    end
  end
  local scr = hud.screen()
  local anchor = X.call("target-bar-xiv", "layout")
  if preview then anchor=nil end
  sig[#sig + 1] = table.concat({ scr.width, scr.height, scr.ui_scale, settings.get("width"),
    anchor and anchor.x or 0, anchor and anchor.y or 0, anchor and anchor.bottom or 0, anchor and anchor.w or 0,
    anchor and anchor.scale or 1,settings.get('scale'),settings.get('offset_x'),settings.get('offset_y'),settings.get('last_x'),settings.get('last_y'),tostring(settings.get('show_focus')),tostring(settings.get('show_last')) }, ":")
  local key = table.concat(sig, "|")
  if key == last then return end
  ensure(); hide()
   local sc = (anchor and anchor.scale or 1)*(settings.get('scale') or 100)/100
   local u = scr.ui_scale * sc
   move_units=u
  local w = math.min(settings.get("width") * u, scr.width)
  local focus_index = 0
  for _, item in ipairs(rows) do
    local t, p, row = item.entity, item.colours, item.row
    local id = "xft_" .. row[1]
    local x, y
    if row[1] == "last" then
      -- Last target is its own lower-right readout, not a centred sub-line.
      local margin = 18 * u
      local bottom = math.max(96 * u, scr.height * 0.16)
      x = X.clamp(scr.width - w - margin, 0, math.max(0, scr.width - w))
      y = math.max(30 * u, scr.height - bottom)
    else
      focus_index = focus_index + 1
      x = X.clamp(anchor and anchor.x + anchor.w - w or (scr.width - w) / 2,
        0, math.max(0, scr.width - w))
      y = (anchor and anchor.bottom or scr.height * 0.12 + 50 * u)
        + (focus_index - 1) * 46 * u + 24 * u
    end
    local dx=row[1]=='last' and settings.get('last_x') or settings.get('offset_x')
    local dy=row[1]=='last' and settings.get('last_y') or settings.get('offset_y')
    x=X.clamp(x+(dx or 0)*u,0,math.max(0,scr.width-w))
    y=X.clamp(y+(dy or 0)*u,22*u,math.max(22*u,scr.height-12*u))
    if y + 12 * u > scr.height then
      X.native("focus", false)
      break
    end
    local frac = math.max(0, math.min(1, (t.hpp or 0) / 100))
    hud.set(id .. "_track", { x = x, y = y, w = w, h = 12 * u, colour = p.track, visible = true })
    hud.set(id .. "_fill", { x = x, y = y, w = math.max(1, frac * w), h = 12 * u, colour = p.fill, visible = frac > 0 })
    hud.set(id .. "_border", { x = x, y = y, w = w, h = 12 * u, colour = p.border, visible = true })
    hud.set(id .. "_name", { x = x, y = y - 20 * u, size = sc, text = row[2] .. ": " .. (t.name or ""), colour = p.text, visible = true })
    hud.set(id .. "_hpp", { x = x + w, y = y - 20 * u, size = sc, text = tostring(t.hpp or 0) .. "%", colour = p.text, visible = true })
    hud.set(id .. "_grip", { x = x, y = y - 22 * u, w = w, h = 34 * u, visible = true })
    shown=true
  end
  last = key
end)

commands.register("xft", function(arg)
  local want = tostring(arg or ""):lower():gsub("%s+", "")
  if want == "focus" then
    -- Set the focus to the current target (one of our party, not us): /focustarget <pN>.
    local t = game.target()
    if not t or not t.id then chat.add("XIV focus: target a party member first."); return end
    local slot
    for _, m in ipairs(game.party() or {}) do if m.id == t.id then slot = m.slot end end
    if not slot or slot < 1 or slot > 5 then
      chat.add("XIV focus: your target is not a party member (slots 1-5, not you)."); return
    end
    commands.run(("/focustarget <p%d>"):format(slot))
    last = nil
    chat.add(("XIV focus: set to <p%d>."):format(slot))
    return
  elseif want == "target" then
    local me = game.player()
    if me and me.focus_target then X.target(me.focus_target) else chat.add("XIV focus: no focus target set.") end
    return
  elseif want == "last" then
    local me = game.player()
    if me and me.last_target then X.target(me.last_target) else chat.add("XIV focus: no last target.") end
    return
  end
  if want == "on" then enabled = true
  elseif want == "off" then enabled = false
  elseif want == "status" then chat.add("Focus and Last Target XIV: " .. (enabled and "on." or "off.")); return
  elseif want == "" then enabled = not enabled
  else chat.add("Usage: //xft [on|off|status|focus|target|last]"); return end
  if not enabled then hide(); X.native("focus", false) end
  last = nil
  chat.add("Focus and Last Target XIV: " .. (enabled and "on." or "off."))
end)

startup.ready=true;startup.phase='ready'
