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
  for i=1,#"xiv-aggro" do h=(h*31+string.byte("xiv-aggro",i))%9973 end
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
local imports={"src.config_schema","src.hud_config","src.hud_drag","src.observer","src.xiv"}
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
-- Real XivUI aggro art; recent hostile recipients, never a fabricated threat %.
local X=require('src.xiv');local O=require('src.observer');local observer=O.new()
local R=X.renderer();local WIN='xa_details'
local enabled,preview=true,false
local cfg=require('src.hud_config').new(settings,require('src.config_schema'),{
 capture=function()return {enabled=enabled,preview=preview} end,
 preview=function(on)enabled=true;preview=on end,
 restore=function(s)enabled=s.enabled;preview=s.preview end,
 busy=function()return ui.is_open('xa_details') end,
})
local settings=cfg.settings
R.drag=require('src.hud_drag').new(cfg,'offset_x','offset_y',function()return R.move_units or 1 end)
local rows,allies={},{}
local hud_rows,detail_rows={},{}
local hovered
local warned
local row_revision,last_presentation=0,nil
local function lookup_context()
  local values,seen={},{}
  return function(id)
    if not seen[id] then values[id]=game.entity(id);seen[id]=true end
    return values[id]
  end
end
local function membership(a,lookup)
  local needed={}
  if a then
    needed[a.actor]=true
    for _,t in ipairs(a.targets or {}) do needed[t.id]=true end
  end
  for key,s in pairs(observer.seen) do
    needed[key]=true;for _,r in ipairs(s.recipients) do needed[r.id]=true end
  end
  allies=O.resolve(game.player(),game.party(),needed,lookup)
end
local function refresh(keep_membership,lookup)
  lookup=lookup or lookup_context()
  if not keep_membership then membership(nil,lookup) end
  local target=game.target()
  local fresh=observer:rows(clock(),lookup,allies,settings.get('range') or 50,target and target.id)
  local changed=#fresh~=#rows
  if not changed then for i,r in ipairs(fresh) do
    local old=rows[i]
    if r.id~=old.id or r.name~=old.name or r.hpp~=old.hpp or r.selected~=old.selected or r.self_hit~=old.self_hit then
      changed=true;break
    end
  end end
  if changed then row_revision=row_revision+1 end
  rows=fresh
end
events.on('action',function(a)
  if type(a)~='table' or (a.category~=1 and a.category~=3 and a.category~=4 and a.category~=11 and a.category~=13) then return end
  local lookup=lookup_context()
  membership(a,lookup)
  observer:action(a,clock(),lookup,allies);refresh(true,lookup)
end)
local function samples()return {
  {id=-1,name='PREVIEW Self hit',hpp=82,distance=8,self_hit=true,selected=true,age=1},
  {id=-2,name='PREVIEW Ally/pet',hpp=37,distance=16,self_hit=false,age=2},
} end
local function target_row(row)
  if preview or not enabled or not settings.get('on') or (game.info() or {}).menu_open then return end
  if X.call('pad-bars-expanded','editing') then return end
  refresh()
  for _,current in ipairs(rows) do
    if current.id==row.id then
      local ok=pcall(X.target,row.id)
      if not ok and not warned then chat.add('XIV Aggro: targeting unavailable; review actions permission.');warned=true end
      return
    end
  end
end
local function detail_refresh(already_refreshed)
  if not ui.is_open(WIN) then return end
  if not already_refreshed then refresh() end;local list={}
  detail_rows=preview and samples() or rows
  for _,row in ipairs(detail_rows) do
    list[#list+1]={row.name,('%d%% · %.1fy · %.1fs ago'):format(row.hpp,row.distance,row.age)}
  end
  ui.update(WIN,'rows',{rows=list})
end
local function details()
  if X.call('pad-bars-expanded','editing') then chat.add('XIV Aggro: close the macro editor first.');return end
  refresh()
  ui.window(WIN,{title='XIV recent hostile activity',width=440,elements={
    {type='list',id='rows',rows={},at=1,height=8,columns={{title='Enemy',width=200},{title='HP / range / age',width=0}}},
    {type='text',id='hint',text='Orbs mean recent action recipients: red includes you; yellow others (anyone else). AoE can include several recipients. HP % is real, threat/current target is unknown.'},
    {type='buttons',id='buttons',items={'Target selected','Refresh','Close'}},
  }});ui.open(WIN);detail_refresh(true)
end
ui.on(WIN,function(_,e)
  if e.kind=='press' and e.id=='buttons' then
    if e.index==1 then
      local row=detail_rows[ui.get(WIN,'rows').at or 1];if row then target_row(row) end
    elseif e.index==2 then detail_refresh() else ui.close(WIN) end
  end
end)
mods.provide('busy',function()return require('src.hud_config').active() or ui.is_open(WIN) end)
mods.provide('rows',function()refresh();return rows end)
local function draw()
  if not enabled or not settings.get('on') then last_presentation=nil;R:hide();return end
  local display=preview and samples() or rows
  hud_rows=display
  local count=math.min(#display,math.floor(X.clamp(settings.get('max_rows') or 8,1,10)))
  if count==0 then last_presentation=nil;R:hide();return end
  local s=hud.screen();local scale=X.clamp(settings.get('scale') or 100,50,200)/100;local u=s.ui_scale*scale
  local key={row_revision,preview,hovered or false,count,s.width,s.height,s.ui_scale,scale,
    settings.get('offset_x') or -210,settings.get('offset_y') or 180}
  local unchanged=last_presentation~=nil
  if unchanged then for i=1,#key do if key[i]~=last_presentation[i] then unchanged=false;break end end end
  -- Existing renderers need a full retry while incomplete. Only a committed,
  -- identical presentation may bypass begin/finish and its unseen-element hides.
  if unchanged and R:ready() then return end
  R:begin()
  local fit=math.min(1,math.max(1,s.width-8)/(118*u),math.max(1,s.height-8)/((16+27*count)*u))
  R.move_units=u*fit
  scale,u=scale*fit,u*fit
  local ox=tonumber(settings.get('offset_x')) or -210
  local x=X.clamp(ox<0 and s.width+ox*u or ox*u,12*u,math.max(12*u,s.width-97*u))
  local y=X.clamp((tonumber(settings.get('offset_y')) or 180)*u,0,math.max(0,s.height-(16+27*count)*u))
  R:image('xa_top','img/BgTop.png',x,y,95*u,8*u,9)
  R:image('xa_mid','img/BgMid.png',x,y+8*u,95*u,27*count*u,9)
  R:image('xa_bottom','img/BgBottom.png',x,y+(8+27*count)*u,95*u,8*u,9)
  for i=1,count do
    local row=display[i];local ry=y+(8+(i-1)*27)*u
    if hovered==row.id then R:image('xa_hover'..i,'img/Hover.png',x,ry,95*u,26*u,10) end
    if row.selected then R:image('xa_cursor'..i,'img/Cursor.png',x,ry,95*u,26*u,11) end
    R:image('xa_orb'..i,row.self_hit and 'img/aggro_icon.png' or 'img/subaggro_icon.png',x-10*u,ry+2*u,22*u,22*u,13,nil,
      {title=row.name,text='Recent action hit '..(row.self_hit and 'you' or 'others')..'; not live target.'})
    R:image('xa_hpbg'..i,'img/BarBG.png',x+9*u,ry-5*u,83*u,42*u,11)
    local colour=row.hpp>=75 and {255,255,255,255} or row.hpp>=50 and {243,243,124,255}
      or row.hpp>=25 and {248,186,128,255} or {252,129,130,255}
    R:image('xa_hp'..i,'img/Bar.png',x+17*u,ry-5*u,66*u*row.hpp/100,42*u,12,colour)
    R:image('xa_hpfg'..i,'img/BarFG.png',x+9*u,ry-5*u,83*u,42*u,13)
    R:text('xa_name'..i,X.short(row.name,12),x+9*u,ry+u,10,scale,14)
    R:text('xa_pct'..i,tostring(math.floor(row.hpp))..'%',x+90*u,ry+13*u,9,scale,14,nil,'right')
    -- Handler reads the currently displayed row, not the row present at creation.
    R:grip('xa_grip'..i,x-10*u,ry,105*u,26*u,15,function(_,e)
      local current=hud_rows[i]
      if e.kind=='mouse_enter' then hovered=current and current.id or nil
      elseif e.kind=='mouse_leave' then hovered=nil
      elseif e.kind=='click' and current then target_row(current) end
    end,'HP percent / recent hostile activity; //xa details for controller targeting')
  end
  R:finish()
  last_presentation=R:ready() and key or nil
end
local function hud_visible() return enabled and settings.get('on') end
local function detail_visible() return ui.is_open(WIN) end
timer.every(0.1,function()
  if preview then refresh();detail_refresh(true);return end
  if not hud_visible() and not detail_visible() then return end
  refresh()
  if detail_visible() then detail_refresh(true) end
end)
-- Settled gate: ~15 Hz once drawn and ready (rows already refresh on the 0.2 s timer); unsettled or hidden runs every frame.
local draw_at=-1
events.on('frame',function()
  local now=clock()
  if last_presentation and R:ready() and now-draw_at<.066 then return end
  draw_at=now;draw()
end)
events.on('zone_change',function()observer=O.new();rows={};hud_rows={};detail_rows={};hovered=nil;last_presentation=nil;row_revision=row_revision+1;ui.close(WIN);R:hide() end)
commands.register('xa',function(arg)
  arg=tostring(arg or ''):lower()
  if arg=='on' then enabled=true elseif arg=='off' then enabled=false;preview=false;last_presentation=nil;ui.close(WIN);R:hide()
  elseif arg=='preview' then preview=not preview;ui.close(WIN)
  elseif arg=='details' then details()
  else chat.add('Usage: //xa [on|off|preview|details]') end
end)

startup.ready=true;startup.phase='ready'
