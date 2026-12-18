-- M18: bundled module sources. No native require for our own modules.
local startup={ready=false,phase='stagger',at=0,total=22,chunk=0,chunks=7,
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
  for i=1,#"xiv-skillchain" do h=(h*31+string.byte("xiv-skillchain",i))%9973 end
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
local imports={"src.budget_data.sc_000","src.budget_data.sc_001","src.budget_data.sc_002","src.budget_data.sc_003","src.budget_data.sc_004","src.budget_data.sc_005","src.budget_data.sc_006","src.budget_data.sc_007","src.budget_data.sc_008","src.budget_data.sc_009","src.budget_data.sc_010","src.budget_data.sc_011","src.budget_data.sc_012","src.budget_data.sc_013","src.budget_data.sc_014","src.sc_data","sc","src.config_schema","src.hud_config","src.hud_drag","src.xiv","tracker"}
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
-- Independent visual observer; native Skillchain Helper's rules/data/tracker.
-- No row hotbars, packet injection, auto-execution or private-data reads.
local X=require('src.xiv');local SC=require('sc');local T=require('tracker')
local R=X.renderer();local WIN='xsc_details'
local enabled,preview=true,false
local cfg=require('src.hud_config').new(settings,require('src.config_schema'),{
 capture=function()return {enabled=enabled,preview=preview} end,
 preview=function(on)enabled=true;preview=on end,
 restore=function(s)enabled=s.enabled;preview=s.preview end,
 busy=function()return ui.is_open('xsc_details') end,
})
local settings=cfg.settings
R.drag=require('src.hud_drag').new(cfg,'offset_x','offset_y',function()return R.move_units or 1 end)
local MB_LIFE=10 -- XivUI's reference window: estimate, not an exposed server timer.
local bursts={}
local cached,cache_at,cache_r,cache_b
local candidate_revision,candidate_job,prune_at
local ability_records={}
local skill_names={}
local skill_at,skill_key,skill_abilities,skill_spells,candidate_skills
local static_content,last_presentation
local properties_r,properties_cache
local empty_properties={}
local function properties(r)
  if not r then return empty_properties end
  if properties_r~=r then properties_r=r;properties_cache=T.against(r) end
  return properties_cache
end
local function same_key(a,b)
  if not a or #a~=#b then return false end
  for i=1,#b do if a[i]~=b[i] then return false end end
  return true
end
local function skill_lists()
  if not skill_at or clock()-skill_at>=1 then
    skill_abilities,skill_spells=game.abilities() or {},game.spells() or {}
    skill_key=table.concat(skill_abilities,',')..';'..table.concat(skill_spells,',');skill_at=clock()
  end
  return skill_key
end
local function ability(id)
  local value=ability_records[id]
  if not value then value=res.ability(id);if value then ability_records[id]=value end end
  return value
end
local function invalidate()cached=nil;prune_at=nil;skill_at=nil end
for _,event in ipairs({'job_change','party_change','level_up','level_down','settings_changed'}) do events.on(event,invalidate) end
local function valid(e)
  return e and e.kind=='mob' and not e.hidden and e.targetable~=false and type(e.hpp)=='number' and e.hpp>0
    and type(e.distance)=='number' and e.distance<=(settings.get('range') or 50)
end
events.on('action',function(a)
  local changed=T.on_action(a)
  if changed then for id,r in pairs(changed) do
      prune_at=nil -- a new resonance must be validated even in the current display slice.
      if r.chain then bursts[id]={chain=r.chain,start=clock(),source='Observed skillchain proc; estimated MB window'}
      else bursts[id]=nil end
  end end
end)
local function prune(target)
  if prune_at and clock()-prune_at<0.1 then return end
  prune_at=clock()
  local values,looked={},{}
  if target and target.id then values[target.id]=target;looked[target.id]=true end
  local function lookup(id)
    if not looked[id] then values[id]=game.entity(id);looked[id]=true end
    return values[id]
  end
  T.tick(lookup)
  for id in pairs(T.on) do if not valid(lookup(id)) then T.on[id]=nil end end
  for id,b in pairs(bursts) do if clock()-b.start>=MB_LIFE or not valid(lookup(id)) then bursts[id]=nil end end
end
local function name(s)
  local key=s.kind..':'..s.id
  if skill_names[key] then return skill_names[key] end
  local n=T.name(s)
  if n~='' then skill_names[key]=n end
  return n~='' and n or (s.kind..' #'..s.id)
end
local function facts()
  if preview then return {target=-1,name='PREVIEW Enemy',props={11},chain=11,left=6,age=3,life=9,
    mb={chain=11,left=7,source='PREVIEW — estimated'},closers={{name='PREVIEW Closer',chain=13}},source='PREVIEW — synthetic'} end
  local e=game.target();prune(e);if not valid(e) then return nil end
  local r,b=T.on[e.id],bursts[e.id]
  if not r and not b then return nil end
  local me=game.player();local job=me and me.main_job
  local skills=skill_lists()
  local out={target=e.id,name=e.name or '?',props=properties(r),chain=r and r.chain,
    left=r and math.max(0,T.left(r)),age=r and T.age(r),life=r and r.life,
    mb=b and {chain=b.chain,left=math.max(0,MB_LIFE-(clock()-b.start)),source=b.source},closers={},
    source=r and r.chain and 'Observed skillchain result; resonance timing estimated' or 'Observed skill properties; opener/resonance estimated'}
  if cached and cached.target==e.id and cache_r==r and cache_b==b and candidate_revision==T.revision and candidate_job==job and candidate_skills==skills and clock()-cache_at<1 then
    out.closers=r and T.left(r)>0 and cached.closers or {};return out
  end
  if r and T.left(r)>0 then
    local seen={}
    local function add(skill,who,conditional)
      local chain=SC.form(out.props,SC.props(skill))
      if chain then out.closers[#out.closers+1]={id=skill.id,kind=skill.kind,name=name(skill),chain=chain,
        who=who,conditional=conditional} end
    end
    for _,id in ipairs(skill_abilities) do
      if X.id(id) and not seen[id] then
        seen[id]=true;local a=ability(id)
        if a and a.kind==3 then
          add({kind='weapon',id=id},'You',false)
        end
      end
    end
    for _,id in ipairs(skill_spells) do
      if X.id(id) and SC.data().blue[id] then add({kind='blue',id=id},'You',true) end
    end
    -- Native helper's trust lists and observed partner skills; not a claim they
    -- are equipped/usable or that remote TP is known. Display only, never run.
    for _,m in ipairs(T.members(true,me)) do
      if not m.me then
        for _,skill in ipairs(m.skills) do add(skill,m.name or '?',true) end
      end
    end
    table.sort(out.closers,function(a,b)
      if SC.level(a.chain)~=SC.level(b.chain) then return SC.level(a.chain)>SC.level(b.chain) end
      if a.who~=b.who then return a.who<b.who end
      if a.kind~=b.kind then return a.kind<b.kind end
      return a.id<b.id
    end)
  end
  cached,cache_at,cache_r,cache_b=out,clock(),r,b
  candidate_revision,candidate_job=T.revision,job
  candidate_skills=skills
  return out
end
mods.provide('facts',function()if preview then return nil end;return facts() end)
mods.provide('rules',function()
  local elements,levels={},{}
  for id=1,16 do elements[id]=SC.elements(id);levels[id]=SC.level(id) end
  return {map=SC.MAP,names=SC.NAMES,elements=elements,levels=levels}
end)
mods.provide('busy',function()return require('src.hud_config').active() or ui.is_open(WIN) end)
local function detail_refresh()
  if not ui.is_open(WIN) then return end
  local f=facts();local rows={}
  if f then
    rows={{'Enemy',f.name},{'Properties',SC.props_text(f.props)},
      {'Resonance estimate',f.left and ('~%.1fs · %s'):format(f.left,f.age<=3 and 'wait (>3s)' or 'pairing window') or 'expired'}}
    if f.mb then rows[#rows+1]={'MB elements / estimate',SC.chain_text(f.mb.chain)..(' · ~%.1fs'):format(f.mb.left)} end
    for _,c in ipairs(f.closers) do rows[#rows+1]={c.name,SC.chain_text(c.chain)..' · '..(c.who or 'You')..(c.conditional and ' (conditional)' or '')} end
  else rows={{'Resonance','No recent observed state on current target'}} end
  ui.update(WIN,'rows',{rows=rows})
end
local function details()
  if X.call('pad-bars-expanded','editing') then chat.add('XIV SC: close the macro editor first.');return end
  ui.window(WIN,{title='XIV skillchain / burst observer',width=500,elements={
    {type='list',id='rows',rows={},height=8,columns={{title='Observed / candidate',width=185},{title='Rules / estimate',width=0}}},
    {type='text',id='hint',text='Candidates use current WS, learned Blue Magic, trust lists and observed partner skills with bundled LSB properties. Blue/partner candidates are conditional: equipped spells, TP, buffs, weapon and server rules can differ; remote TP is unknown. MB countdown is estimated, not server authority.'},
    {type='buttons',id='buttons',items={'Refresh','Close'}},
  }});ui.open(WIN);detail_refresh()
end
ui.on(WIN,function(_,e)if e.kind=='press' and e.id=='buttons' then if e.index==1 then detail_refresh() else ui.close(WIN) end end end)
local function draw()
  local f=enabled and settings.get('on') and facts()
  if not f then last_presentation=nil;R:hide();return end
  local s=hud.screen();local scale=X.clamp(settings.get('scale') or 100,50,200)/100;local u=s.ui_scale*scale
  local c=f.closers[1]
  local content_key={f.target,f.name,f.chain or false,preview,c and c.name or false,c and c.who or false,
    c and c.chain or false,c and c.conditional or false,f.mb and f.mb.chain or false,#f.props}
  for _,property in ipairs(f.props) do content_key[#content_key+1]=property end
  if not static_content or not same_key(static_content.key,content_key) then
    static_content={key=content_key,
      title=X.short(f.name,32)..' · '..(preview and 'PREVIEW' or 'SC / MB observer'),
      properties=X.short(f.chain and SC.chain_text(f.chain) or SC.props_text(f.props),44),
      closer=c and (X.short(c.who or 'You',10)..(c.conditional and '? ' or ': ')..X.short(c.name,19)..' → '..(SC.NAMES[c.chain] or '?')) or 'No known closer; details for caveats',
      mb=f.mb and '~MB '..SC.chain_text(f.mb.chain) or nil}
  end
  local key={static_content,s.width,s.height,s.ui_scale,scale,tonumber(settings.get('offset_x')) or 0,
    tonumber(settings.get('offset_y')) or 230,f.left or false,f.life or false,
    f.left and f.age<=3 or false,f.left and f.age<=3 and f.age or false,f.mb and f.mb.left or false}
  if same_key(last_presentation,key) and R:ready() then return end
  R:begin()
  local fit=math.min(1,math.max(1,s.width-8)/(340*u),math.max(1,s.height-8)/(92*u));scale,u=scale*fit,u*fit
  R.move_units=u
  local w,h=340*u,92*u
  local x=X.clamp((s.width-w)/2+(tonumber(settings.get('offset_x')) or 0)*u,0,math.max(0,s.width-w))
  local y=X.clamp((tonumber(settings.get('offset_y')) or 230)*u,0,math.max(0,s.height-h))
  R:put('rect','xsc_bg',{x=x,y=y,w=w,h=h,colour={8,16,25,205},round=6*u,layer=10})
  R:text('xsc_title',static_content.title,x+6*u,y+3*u,11,scale,12)
  R:text('xsc_props',static_content.properties,x+6*u,y+19*u,12,scale,12,{255,215,0,255})
  if f.left then
    local waiting=f.age<=3
    R:text('xsc_clock',waiting and ('~wait %.1fs'):format(math.max(0,3-f.age)) or ('~pair %.1fs'):format(f.left),
      x+6*u,y+36*u,11,scale,12,waiting and {255,90,90,255} or {80,255,100,255})
    R:put('bar','xsc_window',{x=x+110*u,y=y+40*u,w=220*u,h=5*u,
      value=X.clamp(f.left/math.max(0.1,f.life),0,1),colour={218,178,0,255},layer=12})
  end
  if f.mb then R:text('xsc_mb',static_content.mb..(' %.1fs'):format(f.mb.left),x+6*u,y+52*u,10,scale,12) end
  R:text('xsc_closer',static_content.closer,x+6*u,y+71*u,10,scale,12)
  R:grip('xsc_grip',x,y,w,h,14,function(_,e)if e.kind=='click' then details() end end,'Estimated SC/MB windows; //xsc details')
  R:finish()
  last_presentation=R:ready() and key or nil
end
timer.every(0.25,function()
  if not (enabled and settings.get('on')) and not ui.is_open(WIN) then return end
  prune()
  if ui.is_open(WIN) then detail_refresh() end
end);events.on('frame',draw)
events.on('zone_change',function()T.on={};T.seen={};T.hits={};bursts={};cached=nil;last_presentation=nil;ui.close(WIN);R:hide() end)
commands.register('xsc',function(arg)
  arg=tostring(arg or ''):lower()
  if arg=='on' then enabled=true elseif arg=='off' then enabled=false;preview=false;last_presentation=nil;ui.close(WIN);R:hide()
  elseif arg=='preview' then preview=not preview;ui.close(WIN)
  elseif arg=='details' then details()
  else chat.add('Usage: //xsc [on|off|preview|details]') end
end)

startup.ready=true;startup.phase='ready'
