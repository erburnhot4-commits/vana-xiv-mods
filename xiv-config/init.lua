-- M18: bundled module sources. No native require for our own modules.
local startup={ready=false,phase='stagger',at=0,total=1,chunk=0,chunks=1,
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
local chunks={"_m18_00"}
if sleep_fn and not rawget(_ENV,'__xiv_fixture') then
  local h=0
  for i=1,#"xiv-config" do h=(h*31+string.byte("xiv-config",i))%9973 end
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
local imports={"src.catalog"}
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
-- Native controller-first configuration. Fixed catalogue, owner services only.
local catalog=require('src.catalog')
local MAIN,EDIT,PROFILES,CONFIRM='xui_main','xui_edit','xui_profiles','xui_confirm'
local rows,edit,field_at,previewing={},nil,1,false
local slots={'Controller','Compact','Alternate','Custom A','Custom B'}
local slot_at=1
local confirmation,hidden_receipts
local function call(id,op,...)
  local ok,result=pcall(mods.call,id,'xiv_config',op,...)
  if not ok or type(result)~='table' then return {ok=false,reason='Owner unavailable/not loaded or suspended'} end
  return result
end
local function notify(text)chat.add('XIV Config: '..text) end
local function cancel_edit()
  if edit then call(edit.id,'cancel',edit.token);edit=nil end
  previewing=false;ui.close(EDIT)
end
local refresh_at
local function refresh(force)
  if not ui.is_open(MAIN) then return end
  if force==false and refresh_at and clock()-refresh_at<1 then return end
  refresh_at=clock()
  local installed={}
  local ok,list=pcall(mods.installed)
  if ok then for _,m in ipairs(list or {}) do installed[m.id]=m end end
  rows={};local display={}
  for _,c in ipairs(catalog) do
    local info=call(c.id,'info');local meta=installed[c.id]
    if c.native then
      local available,status=pcall(mods.call,c.id,'status')
      if available and type(status)=='table' then info={native_only=true} end
    end
    rows[#rows+1]={id=c.id,label=c.label,info=info,meta=meta}
    display[#display+1]={c.label,info.native_only and 'Manual native controls only' or info.version==1 and (info.editing and 'Already editing' or 'Owner service ready')
      or meta and (meta.loaded and 'Loaded; adapter unavailable' or 'Installed; not loaded') or 'Not available',meta and meta.version or '?'}
  end
  ui.update(MAIN,'components',{rows=display})
end
local function edit_refresh()
  if not edit or not ui.is_open(EDIT) then return end
  local info=call(edit.id,'info');if info.version~=1 then cancel_edit();notify('Owner unavailable; editor cancelled.');return end
  local display={}
  for _,f in ipairs(info.fields) do display[#display+1]={f.label..(f.key=='on' and ' (HUD visibility only)' or ''),tostring(info.values[f.key])} end
  field_at=math.max(1,math.min(field_at,math.max(1,#display)))
  ui.update(EDIT,'fields',{rows=display,at=field_at})
  local f=info.fields[field_at]
  ui.update(EDIT,'hint',{text=f and ((f.help or '')..'\n'..(f.type=='int' and
    ('Range %d..%d; step %d. D-pad selects; −/+ adjust.'):format(f.min,f.max,f.step or 1) or '− is off; + is on.')..
    '\nDraft only until Save. Preview is synthetic HUD art, not a native-window PNG or combat action.') or 'No adjustable fields'})
end
local function start_edit(row)
  cancel_edit()
  if row.info.native_only then
    ui.close(MAIN)
    local ok,result=pcall(mods.call,row.id,'open')
    if not ok or not result or not result.ok then notify('Native controls unavailable; no automatic loading/grants.') end
    return
  end
  local result=call(row.id,'begin')
  if not result.ok then notify(result.reason or 'Unavailable');return end
  edit={id=row.id,token=result.token};field_at=1;previewing=false
  ui.window(EDIT,{title='XIV settings: '..row.label,width=480,modal=true,elements={
    {type='list',id='fields',rows={},at=1,height=8,columns={{title='Setting / native layout unit',width=330},{title='Draft',width=90}}},
    {type='text',id='hint',text=''},
    {type='buttons',id='buttons',items={'−','+','Preview','Save','Cancel','Use native defaults'}},
  }});ui.open(EDIT);edit_refresh()
end
local function ask(text,action)
  confirmation=action
  ui.window(CONFIRM,{title='Review XIV changes',width=470,modal=true,elements={
    {type='text',id='review',text=text..'\nNo mods are loaded/unloaded; no permissions, automation or macros are changed.'},
    {type='buttons',id='buttons',items={'Confirm','Cancel'}},
  }});ui.open(CONFIRM)
end
local function apply(plan)
  local transactions,receipts={},{}
  local function cleanup()for _,t in ipairs(transactions) do call(t.id,'cancel',t.token) end end
  local known={};for _,c in ipairs(catalog) do known[c.id]=true end
  local has_owner=false
  for id in pairs(plan) do
    has_owner=true;if not known[id] then return nil,'Unknown owner in layout; nothing applied' end
  end
  if not has_owner then return nil,'No matching owner services/settings; nothing applied' end
  for _,c in ipairs(catalog) do
    local values=plan[c.id]
    if values then
      if type(values)~='table' then cleanup();return nil,'Invalid layout fields' end
      local begun=call(c.id,'begin')
      if not begun.ok then cleanup();return nil,c.label..': '..(begun.reason or 'unavailable') end
      local t={id=c.id,token=begun.token};transactions[#transactions+1]=t
      for key,value in pairs(values) do
        local result=call(c.id,'set',t.token,key,value)
        if not result.ok then cleanup();return nil,c.label..': '..(result.reason or 'invalid field') end
      end
    end
  end
  for _,t in ipairs(transactions) do
    local checked=call(t.id,'check',t.token)
    if not checked.ok then cleanup();return nil,checked.reason or 'Conflict before save' end
  end
  for _,t in ipairs(transactions) do
    local committed=call(t.id,'commit',t.token)
    if not committed.ok then
      cleanup();local partial=false
      for i=#receipts,1,-1 do local r=receipts[i];if not call(r.id,'undo',r.receipt).ok then partial=true end end
      return nil,(committed.reason or 'Save failed')..(partial and '; rollback conflict: some owner changes remain, review before retry' or '; earlier owner saves rolled back')
    end
    receipts[#receipts+1]={id=t.id,receipt=committed.receipt}
  end
  return receipts
end
local function snapshot()
  local plan={};local count=0
  for _,c in ipairs(catalog) do
    local info=call(c.id,'info')
    if info.version==1 then
      if info.editing then return nil,'Close existing component editors first' end
      plan[c.id]=info.values;count=count+1
    end
  end
  if count==0 then return nil,'No owner services available' end
  return plan,count
end
local function profiles()
  cancel_edit()
  ui.window(PROFILES,{title='XIV named layouts / density / visibility',width=500,modal=true,elements={
    {type='choice',id='slot',label='Named layout',items=slots,at=slot_at},
    {type='text',id='hint',text='Save records available owners only; restore reviews writes to those owners. Presets change visual size/row density, not engine sampling or automation. Global hide does not disable controller macros.'},
    {type='buttons',id='buttons',items={'Save named layout','Restore named layout','Compact density','Low density','Hide HUDs','Restore hidden HUDs','Close'}},
  }});ui.open(PROFILES)
end
local function open()
  local ok,busy=pcall(mods.call,'pad-bars-expanded','editing')
  if ok and busy then notify('Close the macro editor first.');return end
  if ui.is_open(MAIN) then cancel_edit();ui.close(MAIN);ui.close(PROFILES);ui.close(CONFIRM);confirmation=nil;return end
  ui.window(MAIN,{title='XIV configuration / layouts',width=620,modal=true,elements={
    {type='list',id='components',rows={},at=1,height=10,columns={{title='Category',width=280},{title='Runtime support',width=230},{title='Version',width=60}}},
    {type='text',id='hint',text='Only loaded owners with this adapter are editable. Missing owners retain native fallbacks. Mod loading, original/fork selection, skin settings and permission review remain in native Mods. No automatic grants.'},
    {type='buttons',id='buttons',items={'Edit selected','Layouts / presets','Refresh','Close'}},
  }});ui.open(MAIN);refresh()
end
ui.on(MAIN,function(_,e)
  if e.kind=='close' then cancel_edit();ui.close(PROFILES);ui.close(CONFIRM);confirmation=nil
  elseif e.kind=='press' and e.id=='buttons' then
    if e.index==1 then local row=rows[ui.get(MAIN,'components').at or 1];if row then start_edit(row) end
    elseif e.index==2 then profiles()
    elseif e.index==3 then refresh()
    else cancel_edit();ui.close(MAIN) end
  end
end)
ui.on(EDIT,function(_,e)
  if e.kind=='close' then cancel_edit();return end
  if not edit then return end
  if e.kind=='select' and e.id=='fields' then field_at=e.index;edit_refresh();return end
  if e.kind~='press' or e.id~='buttons' then return end
  if e.index==1 or e.index==2 then
    local info=call(edit.id,'info');local f=info.fields and info.fields[field_at]
    if f then
      local v
      if f.type=='bool' then v=e.index==2 end
      if f.type=='int' then v=math.max(f.min,math.min(f.max,info.values[f.key]+(e.index==2 and 1 or -1)*(f.step or 1))) end
      local changed=call(edit.id,'set',edit.token,f.key,v);if not changed.ok then notify(changed.reason or 'Edit refused') end
    end
  elseif e.index==3 then
    local result=call(edit.id,'preview',edit.token,not previewing)
    if result.ok then previewing=not previewing else notify(result.reason or 'Sample unavailable') end
  elseif e.index==4 then
    local saved=call(edit.id,'commit',edit.token)
    if saved.ok then edit=nil;previewing=false;ui.close(EDIT);refresh() else notify(saved.reason or 'Save refused; cancel/reopen') end
  elseif e.index==5 then cancel_edit()
  elseif e.index==6 then ask('Discard these adapter overrides and use the current native settings/defaults? Draft only; Save is still required.',function()
    if edit then call(edit.id,'defaults',edit.token);edit_refresh() end
  end) end
  edit_refresh()
end)
ui.on(PROFILES,function(_,e)
  if e.kind=='set' and e.id=='slot' then slot_at=math.max(1,math.min(#slots,e.index));return end
  if e.kind~='press' or e.id~='buttons' then return end
  if e.index==1 then
    local plan,count=snapshot();if not plan then notify(count);return end
    local slot=slots[slot_at]
    ask(('Save %d available owners as “%s”? Existing slot will be replaced; no owner settings change.'):format(count,slot),function()
      if storage.account.layouts~=nil and type(storage.account.layouts)~='table' then notify('Unknown layout storage; preserving it.');return end
      storage.account.layouts=storage.account.layouts or {};storage.account.layouts[slot]={version=1,owners=plan};storage.save();notify('Named layout saved.')
    end)
  elseif e.index==2 then
    local saved=type(storage.account.layouts)=='table' and storage.account.layouts[slots[slot_at]]
    if type(saved)~='table' or saved.version~=1 or type(saved.owners)~='table' then notify('No supported layout in this slot.');return end
    ask('Restore “'..slots[slot_at]..'”? Owner settings will be saved. All captured owners must be available; no automatic loading.',function()
      local receipts,reason=apply(saved.owners);notify(receipts and 'Named layout restored.' or reason)
    end)
  elseif e.index==3 or e.index==4 then
    local low=e.index==4;local plan={}
    for _,c in ipairs(catalog) do
      local info=call(c.id,'info')
      if info.version==1 then
        local fields={}
        for _,f in ipairs(info.fields) do
          local v=(f.key=='scale' and 80) or (f.key=='size' and 40) or
            ((f.key=='status_count' or f.key=='buff_count' or f.key=='max_rows') and (low and 4 or 6))
          if v and f.type=='int' and v>=f.min and v<=f.max then fields[f.key]=v end
        end
        if next(fields) then plan[c.id]=fields end
      end
    end
    ask('Apply '..(low and 'low-density' or 'compact')..' visual size/row settings to available owners? Visibility, requests, parser collection and macro bindings are unchanged.',function()
      local receipts,reason=apply(plan);notify(receipts and 'Density preset applied.' or reason)
    end)
  elseif e.index==5 then
    if hidden_receipts then notify('Restore the existing hidden snapshot first.');return end
    local plan={}
    for _,c in ipairs(catalog) do local info=call(c.id,'info');if info.version==1 then
      for _,f in ipairs(info.fields) do if f.key=='on' or f.key=='hud_visible' then plan[c.id]={[f.key]=false} end end
    end end
    ask('Hide available replacement HUDs? Native fallbacks may reappear. PBE macro execution eligibility is unchanged. Restore uses a conflict-safe prior snapshot.',function()
      local receipts,reason=apply(plan);hidden_receipts=receipts;notify(receipts and 'HUD snapshot hidden.' or reason)
    end)
  elseif e.index==6 then
    if not hidden_receipts then notify('No in-session hidden snapshot. Use a named layout after restart.');return end
    ask('Restore previously hidden HUDs? Newer owner edits will not be overwritten.',function()
      local conflicts={}
      for _,r in ipairs(hidden_receipts) do if not call(r.id,'undo',r.receipt).ok then conflicts[#conflicts+1]=r end end
      hidden_receipts=#conflicts>0 and conflicts or nil
      notify(hidden_receipts and 'Some owners changed/unavailable; preserved them. Review or retry.' or 'Previous HUD state restored.')
    end)
  else ui.close(PROFILES) end
end)
ui.on(CONFIRM,function(_,e)
  if e.kind=='close' then confirmation=nil
  elseif e.kind=='press' and e.id=='buttons' then
    local action=confirmation;confirmation=nil;ui.close(CONFIRM)
    if e.index==1 and action then action() end
  end
end)
mods.provide('busy',function()return ui.is_open(MAIN) or ui.is_open(EDIT) or ui.is_open(PROFILES) or ui.is_open(CONFIRM) end)
timer.every(0.25,function()
  if edit then
    if not ui.is_open(EDIT) then cancel_edit() else local result=call(edit.id,'renew',edit.token);if not result.ok then cancel_edit();notify('Owner session expired.');return end end
  end
  refresh(false) -- catalog display only; draft renew above still runs every 0.25s.
end)
for _,event in ipairs({'zone_change','logout','unload'}) do events.on(event,function()
  cancel_edit();ui.close(MAIN);ui.close(PROFILES);ui.close(CONFIRM);confirmation=nil
end) end
commands.register('xui',open)

startup.ready=true;startup.phase='ready'
