-- M18 bundled sources; generated from stage sources. Do not edit.
return {
["src.config_schema"]=[=[
-- Generated whitelist from owning mod settings + explicit native layout fields.
return {
  {key="history",type="bool",label="Record Action History",help="Opt-in; 256 distinct action/result groups. Off avoids extra combat history work.",default=false},
  {key="on",type="bool",label="XIV Observed Parser HUD",help="Visual toggle only; use //xdp pause to pause collection.",default=false},
  {key="max_rows",type="int",label="HUD Row Limit",help="",default=8,min=1,max=18,step=1},
  {key="scale",type="int",label="Parser Scale",help="",default=100,min=50,max=200,step=10},
  {key="offset_x",type="int",label="Horizontal Offset",help="",default=600,min=0,max=2400,step=10},
  {key="offset_y",type="int",label="Vertical Offset",help="",default=200,min=0,max=1600,step=10},
  {key="idle",type="int",label="End After Idle Seconds",help="",default=15,min=5,max=120,step=5},
  {key="autoreset",type="bool",label="Reset On Next Encounter",help="Ended totals remain until new hostile activity. Off accumulates active intervals; does not count idle gaps.",default=true},
  {key="combine_pets",type="bool",label="Combine Known Pets With Owners",help="",default=true},
  {key="separate_sc",type="bool",label="Separate Skillchain Display Row",help="Redistributes observed SC damage; never duplicates it.",default=false},
  {key="separate_mb",type="bool",label="Separate Magic Burst Display Row",help="Explicit MB message damage only; no timing/element inference.",default=false},
  {key="healing",type="bool",label="Track Reported HP Restoration",help="",default=true},
  {key="hps",type="bool",label="Sort By Reported HPS",help="",default=false},
  {key="self_only",type="bool",label="Show Only Self And Known Pets",help="",default=false},
  {key="target_only",type="bool",label="Collect Only Current Enemy Target",help="Collection filter, not retroactive. No target means no enemy results.",default=false},
}
]=],
["src.context"]=[=[
-- Event-time ownership snapshots; ids remain identity, names are display only.
local M={}
function M.read(me,party,entities)
  local allies,enemies,indexes={},{},{}
  local function ally(p)
    if type(p.id)=='number' and p.id>0 then
      allies[p.id]={id=p.id,name=p.name,job=p.main_job}
      if p.index and p.index>0 and p.in_zone~=false then indexes[p.index]=allies[p.id] end
    end
  end
  if me then ally(me) end
  for _,p in ipairs(party or {}) do ally(p) end
  for _,e in ipairs(entities or {}) do
    if allies[e.id] then
      local a=allies[e.id];a.name=a.name or e.name
      if e.index then indexes[e.index]=a end
    elseif e.kind=='mob' then enemies[e.id]=true end
  end
  if me and me.index and allies[me.id] then indexes[me.index]=allies[me.id] end
  for _,e in ipairs(entities or {}) do
    local owner=indexes[e.master]
    if owner then
      allies[e.id]={id=e.id,name=e.name,pet=true,owner_id=owner.id,owner_name=owner.name,owner_job=owner.job}
      enemies[e.id]=nil
    end
  end
  return {allies=allies,enemies=enemies}
end
function M.for_action(a,me,party,lookup)
  local list,seen={},{}
  local function add(id)
    if type(id)=='number' and id>0 and id<=4294967295 and id%1==0 and not seen[id] then
      seen[id]=true;local e=lookup(id);if e then list[#list+1]=e end
    end
  end
  add(a.actor)
   -- Same target bound as accounting: discarded tails must not trigger an
   -- unbounded event-time entity-copy workload before Parser applies its cap.
   for i,t in ipairs(a.targets or {}) do if i>64 then break end;if type(t)=='table' then add(t.id) end end
  if me then add(me.id) end
  for _,p in ipairs(party or {}) do add(p.id) end
  return M.read(me,party,list)
end
return M
]=],
["src.hud_config"]=[=[
-- Owner-local layout/settings transactions. No cross-mod userdata or config.json.
local M={version=1};local owner
local function copy(v)
  if type(v)~='table' then return v end
  local t={};for k,x in pairs(v) do t[k]=copy(x) end;return t
end
local function same(a,b)
  if type(a)~=type(b) then return false end
  if type(a)~='table' then return a==b end
  for k,v in pairs(a) do if not same(v,b[k]) then return false end end
  for k in pairs(b) do if a[k]==nil then return false end end;return true
end
function M.active()return owner and owner.session~=nil or false end
function M.read(key,base)if owner then return owner.get(key) end;return base.get(key) end
function M.new(base,schema,hooks)
  assert(not owner,'Only one config adapter per owning VM')
  local A={schema=schema,hooks=hooks or {},revision=0,serial=0};owner=A
  local bykey={};for _,f in ipairs(schema) do bykey[f.key]=f end
  local function valid(key,value)
    local f=bykey[key];if not f then return false end
    if f.type=='bool' then return type(value)=='boolean' end
    return type(value)=='number' and value==value and value%1==0 and value>=f.min and value<=f.max
  end
  local function saved()
    local bucket=storage.account.xiv_ui_v1
    return type(bucket)=='table' and type(bucket.values)=='table' and bucket.values or {}
  end
  local function native_value(key)
    local f=bykey[key]
    local v=A.hooks.base and A.hooks.base(key)
    if v==nil then v=base.get(key) end
    if v==nil and f then v=f.default end
    return v
  end
  local function bases()
    local result={};for _,f in ipairs(schema) do result[f.key]=native_value(f.key) end;return result
  end
  function A.get(key)
    if not bykey[key] then return base.get(key) end
    if key=='on' and A.session and A.session.preview then return true end
    local values=A.session and A.session.draft or saved()
    if valid(key,values[key]) then return values[key] end
    return native_value(key) -- one native accessor, not a full-schema scan per HUD field.
  end
  A.settings={get=A.get}
  function A.info()
    local values={};local native=bases();local draft=A.session and A.session.draft or saved()
    for _,f in ipairs(schema) do
      if valid(f.key,draft[f.key]) then values[f.key]=draft[f.key] else values[f.key]=native[f.key] end
    end
    return {version=1,revision=A.revision,fields=copy(schema),values=values,
      defaults=native,preview_supported=A.hooks.preview~=nil,preview=A.session and A.session.preview or false,editing=A.session~=nil}
  end
  function A.cancel(token)
    local s=A.session
    if not s or s.token~=token then return {ok=false,reason='Expired/stale editor'} end
    A.session=nil
    if A.hooks.restore then A.hooks.restore(copy(s.state)) end
    return {ok=true}
  end
  function A.begin()
    if A.session then return {ok=false,reason='Owner already has an editor'} end
    if A.hooks.busy and A.hooks.busy() then return {ok=false,reason='Close this component editor first'} end
    A.serial=A.serial+1
    local token=tostring(A.serial)..':'..tostring(A.revision)
    A.session={token=token,draft=copy(saved()),before=copy(saved()),bases=bases(),
      raw=copy(storage.account.xiv_ui_v1),state=A.hooks.capture and A.hooks.capture() or {},at=clock(),preview=false}
    return {ok=true,token=token,info=A.info()}
  end
  function A.check(token)
    local s=A.session
    if not s or s.token~=token then return {ok=false,reason='Expired/stale editor'} end
    if not same(s.raw,storage.account.xiv_ui_v1) or not same(s.bases,bases()) then return {ok=false,reason='Owner settings changed; cancel/reopen, preserving external changes'} end
    return {ok=true}
  end
  function A.set(token,key,value)
    if not A.session or A.session.token~=token then return {ok=false,reason='Expired/stale editor'} end
    if not valid(key,value) then return {ok=false,reason='Unknown key or out-of-range value'} end
    A.session.draft[key]=value;A.session.at=clock();return {ok=true,info=A.info()}
  end
  function A.preview(token,on)
    if not A.session or A.session.token~=token then return {ok=false,reason='Expired/stale editor'} end
    if type(on)~='boolean' or not A.hooks.preview then return {ok=false,reason='Safe sample not supported'} end
    A.session.preview=on;A.session.at=clock()
    if on then A.hooks.preview(true) elseif A.hooks.restore then A.hooks.restore(copy(A.session.state)) end
    return {ok=true}
  end
  function A.defaults(token)
    if not A.session or A.session.token~=token then return {ok=false,reason='Expired/stale editor'} end
    for key in pairs(bykey) do A.session.draft[key]=nil end
    return {ok=true,info=A.info()}
  end
  function A.commit(token)
    local result=A.check(token);if not result.ok then return result end
    local s=A.session
    if storage.account.xiv_ui_v1~=nil and type(storage.account.xiv_ui_v1)~='table' then return {ok=false,reason='Unrecognised owner config; preserving it'} end
    if type(storage.account.xiv_ui_v1)=='table' and storage.account.xiv_ui_v1.version~=nil and storage.account.xiv_ui_v1.version~=1 then
      return {ok=false,reason='Unrecognised owner config version; preserving it'}
    end
    local bucket=copy(storage.account.xiv_ui_v1 or {});bucket.version=1;bucket.values=copy(s.draft)
    local old=copy(storage.account.xiv_ui_v1);storage.account.xiv_ui_v1=bucket
    local ok=pcall(storage.save)
    if not ok then storage.account.xiv_ui_v1=old;return {ok=false,reason='Owner save failed; draft retained'} end
    A.revision=A.revision+1
    A.rollback={revision=A.revision,before=old,after=copy(bucket)}
    A.cancel(token);return {ok=true,receipt={revision=A.revision}}
  end
  function A.undo(receipt)
    local rollback=A.rollback
    if type(receipt)~='table' or not rollback or receipt.revision~=A.revision or rollback.revision~=receipt.revision or not same(storage.account.xiv_ui_v1,rollback.after) then
      return {ok=false,reason='Rollback conflict; preserving newer owner edit'}
    end
    local current=copy(storage.account.xiv_ui_v1);storage.account.xiv_ui_v1=copy(rollback.before)
    if not pcall(storage.save) then storage.account.xiv_ui_v1=current;return {ok=false,reason='Rollback save failed'} end
    A.revision=A.revision+1;A.rollback=nil;return {ok=true}
  end
  mods.provide('xiv_config',function(op,...)
    if op=='info' then return A.info() end
    if op=='renew' then local token=...;if A.session and A.session.token==token then A.session.at=clock();return {ok=true} end;return {ok=false} end
    if op=='begin' or op=='set' or op=='preview' or op=='check' or op=='commit' or op=='cancel' or op=='defaults' or op=='undo' then return A[op](...) end
    return {ok=false,reason='Unsupported config operation'}
  end)
  timer.every(0.25,function()if A.session and clock()-A.session.at>2 then A.cancel(A.session.token) end end)
  for _,event in ipairs({'zone_change','logout','unload'}) do events.on(event,function()if A.session then A.cancel(A.session.token) end end) end
  return A
end
return M
]=],
["src.hud_drag"]=[=[
-- Owner-local drag transactions. No frame timer, global state or direct saves.
local M={}
function M.new(cfg,xkey,ykey,units,allow,ysign)
  local drag
  return function(e)
    if e.kind=='drag_start' then
      if e.button and e.button~='left' then return false end
      if allow and not allow() then return true end
      if cfg.hooks.capture and cfg.hooks.capture().preview then return true end
      local b=cfg.begin();if not b.ok then return true end
      local fields={};for _,f in ipairs(b.info.fields) do fields[f.key]=f end
      if not fields[xkey] or not fields[ykey] then cfg.cancel(b.token);return true end
      drag={token=b.token,x=b.info.values[xkey],y=b.info.values[ykey],fields=fields,u=units()};return true
    elseif e.kind=='drag' or e.kind=='drag_end' then
      if not drag then return false end
      local function value(key,start,delta)
        local f=drag.fields[key];local n=math.floor(start+(delta or 0)/math.max(.01,drag.u)+.5)
        return math.max(f.min,math.min(f.max,n))
      end
      local x=cfg.set(drag.token,xkey,value(xkey,drag.x,e.dx));local y=cfg.set(drag.token,ykey,value(ykey,drag.y,(e.dy or 0)*(ysign or 1)))
      if not x.ok or not y.ok then cfg.cancel(drag.token);drag=nil;return true end
      if e.kind=='drag_end' then
        if e.window or e.over then cfg.cancel(drag.token)
        else local r=cfg.commit(drag.token);if not r.ok then cfg.cancel(drag.token);chat.add('XIV HUD: drag not saved; '..(r.reason or 'conflict')) end end
        drag=nil
      end
      return true
    end
    return false
  end
end
return M
]=],
["src.messages"]=[=[
-- Generated from pinned Windower public message templates; no live English parsing.
return {
  [1]={kind='damage'},
  [2]={kind='damage'},
  [7]={kind='heal'},
  [24]={kind='heal'},
  [33]={kind='damage',reverse=true},
  [44]={kind='damage',reverse=true},
  [67]={kind='damage',critical=true}, -- pinned critical-hit message
  [77]={kind='damage'},
  [102]={kind='heal'},
  [103]={kind='heal'},
  [110]={kind='damage'},
  [122]={kind='heal',self_heal=true},
  [132]={kind='damage',reverse=true,drain=true},
  [157]={kind='damage'},
  [161]={kind='damage',drain=true},
  [163]={kind='damage'},
  [167]={kind='heal',self_heal=true},
  [185]={kind='damage'},
  [187]={kind='damage',drain=true},
  [196]={kind='damage',sc=true},
  [197]={kind='damage'},
  [223]={kind='damage',sc=true},
  [227]={kind='damage',drain=true},
  [229]={kind='damage'},
  [238]={kind='heal'},
  [252]={kind='damage',mb=true},
  [263]={kind='heal'},
  [264]={kind='damage'},
  [265]={kind='damage',mb=true},
  [274]={kind='damage',mb=true,drain=true},
  [281]={kind='damage',drain=true},
  [288]={kind='damage',sc=true},
  [289]={kind='damage',sc=true},
  [290]={kind='damage',sc=true},
  [291]={kind='damage',sc=true},
  [292]={kind='damage',sc=true},
  [293]={kind='damage',sc=true},
  [294]={kind='damage',sc=true},
  [295]={kind='damage',sc=true},
  [296]={kind='damage',sc=true},
  [297]={kind='damage',sc=true},
  [298]={kind='damage',sc=true},
  [299]={kind='damage',sc=true},
  [300]={kind='damage',sc=true},
  [301]={kind='damage',sc=true},
  [302]={kind='damage',sc=true},
  [306]={kind='heal'},
  [317]={kind='damage'},
  [318]={kind='heal'},
  [352]={kind='damage'},
  [353]={kind='damage',critical=true}, -- pinned ranged critical-hit message
  [367]={kind='heal'},
  [373]={kind='heal'},
  [379]={kind='damage',mb=true},
  [382]={kind='heal'},
  [383]={kind='heal',reverse=true},
  [384]={kind='heal'},
  [385]={kind='heal',sc=true},
  [386]={kind='heal',sc=true},
  [387]={kind='heal',sc=true},
  [388]={kind='heal',sc=true},
  [389]={kind='heal',sc=true},
  [390]={kind='heal',sc=true},
  [391]={kind='heal',sc=true},
  [392]={kind='heal',sc=true},
  [393]={kind='heal',sc=true},
  [394]={kind='heal',sc=true},
  [395]={kind='heal',sc=true},
  [396]={kind='heal',sc=true},
  [397]={kind='heal',sc=true},
  [398]={kind='heal',sc=true},
  [413]={kind='damage'},
  [522]={kind='damage'},
  [536]={kind='damage',reverse=true},
  [576]={kind='damage'},
  [577]={kind='damage'},
  [606]={kind='heal',reverse=true},
  [648]={kind='damage'},
  [650]={kind='damage',mb=true},
  [651]={kind='heal'},
  [732]={kind='damage',sc=true},
  [736]={kind='damage',drain=true},
  [747]={kind='damage',mb=true},
  [748]={kind='damage',mb=true,drain=true},
  [749]={kind='damage',mb=true,drain=true},
  [767]={kind='damage',sc=true},
  [768]={kind='damage',sc=true},
  [769]={kind='heal',sc=true},
  [770]={kind='heal',sc=true},
  [800]={kind='damage'},
  [802]={kind='damage',drain=true},
  [803]={kind='damage',mb=true,drain=true},
}
]=]
}
