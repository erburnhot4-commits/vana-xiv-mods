-- M18: bundled module sources. No native require for our own modules.
local startup={ready=false,phase='stagger',at=0,total=7,chunk=0,chunks=3,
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
  for i=1,#"xiv-parser" do h=(h*31+string.byte("xiv-parser",i))%9973 end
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
local imports={"src.config_schema","src.context","src.hud_config","src.hud_drag","src.messages","src.parser","src.xiv"}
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
-- XivUI parser presentation with conservative, independent native-result accounting.
local X=require('src.xiv');local Parser=require('src.parser');local Context=require('src.context')
local parser=Parser.new(require('src.messages'));local R=X.renderer()
local WIN,ROLE,BREAK,HISTORY='xdp_details','xdp_role','xdp_breakdown','xdp_history'
local enabled,preview,paused,reset_armed=true,false,false,false
local cfg=require('src.hud_config').new(settings,require('src.config_schema'),{
 capture=function()return {enabled=enabled,preview=preview} end,
 preview=function(on)enabled=true;preview=on end,
 restore=function(s)enabled=s.enabled;preview=s.preview end,
  busy=function()return ui.is_open('xdp_details') or ui.is_open('xdp_role') or ui.is_open('xdp_breakdown') or ui.is_open('xdp_history') end,
})
local settings=cfg.settings
R.drag=require('src.hud_drag').new(cfg,'offset_x','offset_y',function()return R.move_units or 1 end)
local detail_rows,role_job,role_generation={},nil,nil
local view_cache,view_at=nil,nil
local view_key,last_presentation,static_content,visible_rates,rates_at,rates_running
local role_revision=0
local function same_key(a,b)
  if not a or #a~=#b then return false end
  for i=1,#b do if a[i]~=b[i] then return false end end
  return true
end
local role_names={'Default','Tank blue','Healer green','Damage red','Support gold','Pet tan','Neutral'}
local colours={{128,128,128,255},{48,58,124,255},{64,101,45,255},{106,45,43,255},{218,178,0,255},{205,175,125,255},{150,150,150,255}}
local function options(me)
  local self_only,target_only=settings.get('self_only'),settings.get('target_only')
  if self_only and not me then me=game.player() end
  local t=target_only and game.target()
  return {idle=X.clamp(settings.get('idle') or 15,5,120),autoreset=settings.get('autoreset')~=false,
    combine_pets=settings.get('combine_pets')~=false,separate_sc=settings.get('separate_sc')==true,
    separate_mb=settings.get('separate_mb')==true,healing=settings.get('healing')~=false,
    actor=self_only and (me and me.id or -1) or nil,
    enemy=target_only and (t and t.id or -1) or nil,hps=settings.get('hps')==true,history=settings.get('history')==true}
end
events.on('action',function(a)
  if paused then return end
  -- Readying/cast-start packets cannot contribute results. Preserve idle
  -- accounting without serialising player/party/entities for rejected actions.
  if not Parser.accepts(a) then parser:tick(clock(),X.clamp(settings.get('idle') or 15,5,120));return end
  local me=game.player()
  parser:action(a,clock(),Context.for_action(a,me,game.party(),game.entity),options(me))
  view_cache=nil
end)
local preview_rows={
  {key='preview1',name='PREVIEW RDM',job=5,damage=12500,heal=2400,misses=2,taken=400,sc=500,mb=3000,main=12000,proc=500,react=0},
  {key='preview2',name='PREVIEW WAR',job=1,damage=9300,heal=0,misses=1,taken=3200,sc=300,mb=0,main=9000,proc=300,react=0},
}
local function samples()return preview_rows end
local function rows(opts)
  if preview then return samples() end
  local now=clock();opts=opts or options()
  local key={opts.combine_pets or false,opts.actor or false,opts.separate_sc or false,opts.separate_mb or false,opts.hps or false}
  if not view_cache or not same_key(view_key,key) or not view_at or now-view_at>=0.25 then
    view_cache=parser:rows(opts);view_at=now;view_key=key
  end
  return view_cache
end
local jobs={}
local function job_code(id)
  if not id then return nil end
  local code=jobs[id]
  if not code then code=res.job(id);if code then jobs[id]=code end end
  return code
end
local function colour(row)
  local code=job_code(row.job)
  if preview then return X.role(code and code:lower()) end
  local override=storage.account.roles and storage.account.roles[tostring(row.job)]
  if type(override)=='number' and override>=2 and override<=7 then return colours[override] end
  if row.special then return colours[5] elseif row.pet then return colours[6] end
  return X.role(code and code:lower())
end
local function n(value)return tostring(math.floor(value or 0)) end
local function elapsed()return preview and 60 or parser:duration(clock()) end
local function rate(value,seconds)return seconds>=1 and ('%.1f'):format(value/seconds) or '?' end
local function percent(part,total)return type(part)=='number' and type(total)=='number' and total>0 and ('%.1f%%'):format(100*part/total) or '—' end
local function hud_content(display,count)
  local now=clock()
  if not static_content or static_content.source~=display or static_content.count~=count or
      static_content.roles~=role_revision or static_content.preview~=preview or
      (static_content.missing and now-static_content.at>=.25) then
    local content={source=display,count=count,roles=role_revision,preview=preview,at=now,rows={}}
    for i=1,count do
      local r=display[i];local code=job_code(r.job)
      content.rows[i]={name=X.short(r.name,18),damage=n(r.damage),colour=colour(r),
        job_path=code and 'img/jobs/'..code:lower()..'.png' or nil}
      if r.job and not code then content.missing=true end
    end
    static_content=content
  end
  local running=not preview and parser.start~=nil
  -- Time-only rate projection is explicitly 250 ms. Accounting events still
  -- invalidate rows/content immediately, so this is not a strict four-Hz cap.
  if not visible_rates or visible_rates.content~=static_content or rates_running~=running or
      (running and clock()-(rates_at or 0)>=.25) then
    local fresh={};local seconds=elapsed()
    for i=1,count do fresh[#fresh+1]=rate(display[i].damage,seconds);fresh[#fresh+1]=rate(display[i].heal,seconds) end
    if not visible_rates or visible_rates.content~=static_content or not same_key(visible_rates.values,fresh) then
      visible_rates={content=static_content,values=fresh}
    end
    rates_at=now;rates_running=running
  end
  return static_content,visible_rates
end
local history_rows,history_page,history_names,history_name_count={},1,{},0
local function history_refresh()
  local pages=math.max(1,math.ceil(#history_rows/16));history_page=math.max(1,math.min(pages,history_page))
  local rows={}
  for i=(history_page-1)*16+1,math.min(history_page*16,#history_rows) do
    local r=history_rows[i]
    local label=r.category==1 and 'Melee' or r.category==2 and 'Ranged' or ('Category '..r.category..' #'..tostring(r.param or '?'))
    if r.param and X.id(r.param) then
      local key=r.category..':'..r.param;local name=history_names[key]
      if not name then
        local record=r.category==4 and res.spell(r.param) or r.category==3 and res.ability(r.param) or
          r.category==6 and r.param<65536-512 and res.ability(r.param+512) or r.category==5 and res.item(r.param)
        name=r.category==11 and res.mob_skill and res.mob_skill(r.param) or record and record.name
        if name then
          if history_name_count>=256 then history_names={};history_name_count=0 end
          history_names[key]=name;history_name_count=history_name_count+1
        end
      end
      label=name or label
    end
    rows[#rows+1]={label,r.lane..' '..r.kind,n(r.count),n(r.total),n(r.max),percent(r.critical or 0,(r.kind=='damage' or r.kind=='taken') and r.count or 0)}
  end
  ui.update(HISTORY,'rows',{rows=rows})
  ui.update(HISTORY,'hint',{text=(settings.get('history') and 'Recording enabled. ' or 'Recording off: enable History in //xui before combat. ')..'Snapshot page '..history_page..'/'..pages..'; 256 groups maximum. '..parser.history_dropped..' omissions.'})
end
local function history_open()
  if preview then return end
  local selected=detail_rows[ui.get(WIN,'rows').at or 1];if not selected or not selected.id then return end
  history_rows={};history_page=1
  for _,r in ipairs(parser:actions(selected.id)) do local copy={};for k,v in pairs(r) do copy[k]=v end;history_rows[#history_rows+1]=copy end
  ui.window(HISTORY,{title='Action history: '..selected.name,width=650,modal=true,elements={
    {type='list',id='rows',rows={},height=9,columns={{title='Action',width=200},{title='Result lane',width=120},{title='Count',width=50},{title='Total',width=85},{title='Max',width=75},{title='Crit %',width=55}}},
    {type='text',id='hint',text=''},
    {type='buttons',id='buttons',items={'Previous page','Next page','Close'}},
  }});ui.open(HISTORY);history_refresh()
end
local function detail_refresh()
  if not ui.is_open(WIN) then return end
  detail_rows=rows();local display={};local secs=elapsed()
  for _,r in ipairs(detail_rows) do
    display[#display+1]={r.name..(r.id and (' #'..r.id) or ''),n(r.damage),rate(r.damage,secs),n(r.heal),rate(r.heal,secs),n(r.misses)}
  end
  ui.update(WIN,'rows',{rows=display})
  ui.update(WIN,'state',{text=preview and 'PREVIEW — synthetic values, no reset or role writes.' or
    ('Observed %s · %.1fs · generation %d · %d unclassified slots / %d bounded omissions'):format(
      paused and 'PAUSED' or parser.start and 'active' or parser.stopped and 'ended' or 'waiting',secs,parser.generation,parser.unknown,parser.dropped)})
end
local function role_open()
  if preview then return end
  local selected=detail_rows[ui.get(WIN,'rows').at or 1]
  if not selected or not X.id(selected.job) or selected.job==0 or not res.job(selected.job) then chat.add('XIV Parser: selected row has no verified job; no persistent role assigned.');return end
  role_job,role_generation=selected.job,parser.generation
  local stored=storage.account.roles and storage.account.roles[tostring(role_job)] or 1
  ui.window(ROLE,{title='Parser role override: '..(res.job(role_job) or '?'),width=370,modal=true,elements={
    {type='text',id='hint',text='Saved for this job in this parser only. Default uses approved role colours. Cancel does not write.'},
    {type='list',id='roles',rows=role_names,at=stored,height=7},
    {type='buttons',id='buttons',items={'Save role','Cancel'}},
  }});ui.open(ROLE)
end
ui.on(ROLE,function(_,e)
  if e.kind~='press' or e.id~='buttons' then return end
  if e.index==1 and not preview and role_job and role_generation==parser.generation then
    local at=math.floor(X.clamp(ui.get(ROLE,'roles').at or 1,1,7))
    storage.account.roles=storage.account.roles or {}
    storage.account.roles[tostring(role_job)]=at~=1 and at or nil
     storage.save()
     role_revision=role_revision+1
  end
  role_job=nil;ui.close(ROLE)
end)
local function details()
  if X.call('pad-bars-expanded','editing') then chat.add('XIV Parser: close the macro editor first.');return end
  reset_armed=false
  ui.window(WIN,{title='XIV observed DPS / reported HPS',width=650,elements={
    {type='text',id='state',text=''},
    {type='list',id='rows',rows={},at=1,height=8,columns={{title='Actor',width=180},{title='Damage',width=80},
      {title='DPS',width=75},{title='Reported HP',width=90},{title='HPS',width=75},{title='Miss',width=50}}},
    {type='text',id='hint',text='Observed results only: missing packets, DoT ticks and unclassified messages can be omitted. HPS is reported restoration, NOT effective healing; overheal is unknown. HP drain counts damage, not inferred healing. SC/MB totals are subsets, never extra damage.'},
    {type='buttons',id='buttons',items={'Breakdown','Job role','Reset','Pause/resume','Close','Action history'}},
  }});ui.open(WIN);detail_refresh()
end
ui.on(WIN,function(_,e)
  if e.kind~='press' or e.id~='buttons' then return end
  if reset_armed then
    if e.index==1 and not preview then parser:reset();view_cache=nil;ui.close(ROLE);role_job=nil end
    reset_armed=false;ui.update(WIN,'buttons',{items={'Breakdown','Job role','Reset','Pause/resume','Close','Action history'}});detail_refresh();return
  end
  if e.index==1 then
    local r=detail_rows[ui.get(WIN,'rows').at or 1]
    if r then
      ui.window(BREAK,{title='Observed snapshot: '..r.name,width=450,modal=true,elements={
        {type='list',id='rows',rows={{'Actor id',r.id and tostring(r.id) or 'Display aggregate'},
          {'Main damage',n(r.main)},{'Additional damage',n(r.proc)},{'Reaction damage',n(r.react)},
          {'SC subset',n(r.sc)},{'MB subset',n(r.mb)},{'Taken damage',n(r.taken)},
          {'Reported restoration',n(r.heal)},
          {'Observed hit %',percent(r.hits,(r.hits or 0)+(r.misses or 0))},
          {'Critical / reported damage slots',percent(r.critical or 0,r.hits)},
          {'Blocks / reported melee slots',percent(r.blocks or 0,r.melee_in or 0)},
          {'Guards / reported melee slots',percent(r.guards or 0,r.melee_in or 0)},
          {'Parries / reported melee slots',percent(r.parries or 0,r.melee_in or 0)},
          {'Misses / reported incoming melee',percent(r.incoming_misses or 0,r.melee_in or 0)}},height=14},
        {type='text',id='hint',text='Reported-result snapshot. Percentages use classified slots, not complete attack denominators or server probabilities. SC/MB are subsets, never extra damage.'},
        {type='buttons',id='buttons',items={'Close'}},
      }});ui.open(BREAK)
    end
  elseif e.index==2 then role_open()
  elseif e.index==3 and not preview then reset_armed=true;ui.update(WIN,'buttons',{items={'Confirm reset','Cancel'}})
  elseif e.index==4 and not preview then paused=not paused;if paused then parser:stop() end;detail_refresh()
   elseif e.index==6 then history_open()
   else ui.close(WIN);ui.close(ROLE);ui.close(BREAK);ui.close(HISTORY);role_job=nil end
end)
ui.on(BREAK,function(_,e)if e.kind=='press' then ui.close(BREAK) end end)
ui.on(HISTORY,function(_,e)if e.kind=='press' and e.id=='buttons' then if e.index==1 then history_page=history_page-1;history_refresh() elseif e.index==2 then history_page=history_page+1;history_refresh() else ui.close(HISTORY);history_rows={} end end end)
mods.provide('busy',function()return require('src.hud_config').active() or ui.is_open(WIN) or ui.is_open(ROLE) or ui.is_open(BREAK) or ui.is_open(HISTORY) end)
mods.provide('summary',function()
  return {generation=parser.generation,paused=paused,active=parser.start~=nil,seconds=parser:duration(clock()),
    rows=parser:rows(options()),unclassified=parser.unknown,omissions=parser.dropped}
end)
local function draw()
  if not enabled or not settings.get('on') then last_presentation=nil;R:hide();return end
  local opts=options();local display=rows(opts);if #display==0 then last_presentation=nil;R:hide();return end
  local count=math.min(#display,math.floor(X.clamp(settings.get('max_rows') or 8,1,18)))
  local s=hud.screen();local scale=X.clamp(settings.get('scale') or 100,50,200)/100;local u=s.ui_scale*scale
  local content,rates=hud_content(display,count)
  local key={content,rates,s.width,s.height,s.ui_scale,scale,
    tonumber(settings.get('offset_x')) or 600,tonumber(settings.get('offset_y')) or 200,
    preview,paused,parser.start~=nil,opts.hps}
  if same_key(last_presentation,key) and R:ready() then return end
  R:begin()
  local logical_h=42+22*count
  local fit=math.min(1,math.max(1,s.width-8)/(400*u),math.max(1,s.height-8)/(logical_h*u));scale,u=scale*fit,u*fit
  R.move_units=u
  local w,h=400*u,logical_h*u
  local x=X.clamp((tonumber(settings.get('offset_x')) or 600)*u,0,math.max(0,s.width-w))
  local y=X.clamp((tonumber(settings.get('offset_y')) or 200)*u,0,math.max(0,s.height-h))
  R:image('xdp_bg','img/fill_white.png',x,y,w,h,10,{0,0,0,180})
  R:text('xdp_heading',preview and 'PREVIEW · synthetic parser' or ('Observed parser · '..(paused and 'PAUSED' or parser.start and 'active' or 'ended')),
    x+4*u,y+3*u,11,scale,12,{222,215,190,255})
  R:text('xdp_labels','Actor                          DMG       DPS    Reported HPS',x+4*u,y+20*u,10,scale,12,{222,215,190,255})
  local peak=opts.hps and display[1].heal or display[1].damage
  for i=1,count do
    local r=display[i];local text=content.rows[i];local ry=y+(40+(i-1)*22)*u
    local amount=opts.hps and r.heal or r.damage
    R:image('xdp_row'..i,'img/fill_white.png',x+2*u,ry,w-4*u,20*u,11,{20,20,20,170})
    if peak>0 and amount>0 then R:image('xdp_fill'..i,'img/fill_white.png',x+2*u,ry,(w-4*u)*amount/peak,20*u,12,text.colour) end
    if text.job_path then R:image('xdp_job'..i,text.job_path,x+4*u,ry+2*u,16*u,16*u,13) end
    R:text('xdp_name'..i,text.name,x+24*u,ry+2*u,10,scale,14)
    R:text('xdp_dmg'..i,text.damage,x+260*u,ry+2*u,10,scale,14,nil,'right')
    R:text('xdp_dps'..i,rates.values[2*i-1],x+321*u,ry+2*u,10,scale,14,nil,'right')
    R:text('xdp_hps'..i,rates.values[2*i],x+392*u,ry+2*u,10,scale,14,nil,'right')
  end
  R:grip('xdp_grip',x,y,w,h,15,function(_,e)if e.kind=='click' then details() end end,'Reported/observed parser; //xdp details')
  R:finish()
  last_presentation=R:ready() and key or nil
end
timer.every(0.25,function()parser:tick(clock(),X.clamp(settings.get('idle') or 15,5,120));detail_refresh() end);local draw_at=-1
events.on('frame',function()
  -- Settled gate: ~15 Hz once drawn and ready; unsettled or hidden runs every frame.
  local now=clock()
  if last_presentation and R:ready() and now-draw_at<.066 then return end
  draw_at=now;draw()
end)
events.on('zone_change',function()parser:stop();view_cache=nil;ui.close(WIN);ui.close(ROLE);ui.close(BREAK);ui.close(HISTORY);reset_armed=false;role_job=nil end)
events.on('settings_changed',function()view_cache=nil;static_content=nil;last_presentation=nil end)
commands.register('xdp',function(arg)
  arg=tostring(arg or ''):lower()
  if arg=='on' then enabled=true elseif arg=='off' then enabled=false;preview=false;last_presentation=nil;ui.close(WIN);ui.close(ROLE);ui.close(BREAK);ui.close(HISTORY);R:hide()
  elseif arg=='preview' then preview=not preview;ui.close(WIN);ui.close(ROLE);ui.close(BREAK);ui.close(HISTORY);reset_armed=false;role_job=nil
  elseif arg=='details' then details()
  elseif arg=='pause' then paused=not paused;if paused then parser:stop() end
  else chat.add('Usage: //xdp [on|off|preview|details|pause]') end
end)

startup.ready=true;startup.phase='ready'
