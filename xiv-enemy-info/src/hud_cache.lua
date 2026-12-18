-- Retain HUD elements across shoulder swaps; send only changed properties.
local M={}
local function copy(v)
  if type(v)~='table' then return v end
  local t={};for k,x in pairs(v) do t[k]=copy(x) end;return t
end
local function equal(a,b)
  if type(a)~=type(b) then return false end
  if type(a)~='table' then return a==b end
  for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
  for k in pairs(b) do if a[k]==nil then return false end end;return true
end
function M.new(native)
  local state,seen,pending={},{},false
  local work_at,incomplete=nil,false
  local retry,waiting={},{}
  local deferred={}
  -- B23: create elements immediately. Deferring creation made tooltips target
  -- elements that did not exist yet and spread the pad HUD over many frames.
  local function allow(id,cold)
    if not cold and ((next(retry) and not retry[id]) or
        (work_at and clock()-work_at>=0.004)) then
      waiting[id]=true;incomplete=true;return false
    end
    retry[id]=nil;return true
  end
  local H=setmetatable({},{__index=native})
  local function update(id,spec)
    local old=assert(state[id]).spec;local delta={}
    for k,v in pairs(spec) do if not equal(v,old[k]) then delta[k]=v end end
    if spec.path and spec.path~=old.path and spec.w and spec.h then delta.w,delta.h=spec.w,spec.h end
    if next(delta) then if not allow(id) then return end;native.set(id,delta);for k,v in pairs(delta) do old[k]=copy(v) end else retry[id]=nil end
  end
  for _,kind in ipairs({'image','rect','icon','text'}) do
    H[kind]=function(id,spec)
      seen[id]=true;spec.visible=true;spec.colour=spec.colour or false
      local old=state[id]
      if old and old.kind~=kind then if not allow(id) then return end;native.remove(id);state[id]=nil;old=nil end
      if not old then
        if not allow(id,true) then return end
        native[kind](id,spec);state[id]={kind=kind,spec=copy(spec)}
        if deferred[id] then native.set(id,deferred[id]);deferred[id]=nil end
      else update(id,spec) end
    end
  end
  H.begin_frame=function()work_at=clock();incomplete=false;retry=waiting;waiting={} end
  H.ready=function()return not incomplete end
  H.on=function(id,cb)return native.on(id,function(element,e)if incomplete then return end;return cb(element,e) end) end
  H.set=function(id,spec)
    if state[id] then seen[id]=true;update(id,spec)
    else deferred[id]=spec end
  end
  H.remove=function(id)if state[id] and state[id].spec.visible then update(id,{visible=false}) end end
  H.clear=function()pending=true;seen={} end -- a rebuild pass, NOT destruction.
  H.finish=function()
    if pending then
      for id,old in pairs(state) do if not seen[id] and old.spec.visible then update(id,{visible=false}) end end
      pending=false
    end
    return not incomplete
  end
  H.hide=function()for id,old in pairs(state) do if old.spec.visible then update(id,{visible=false}) end end;return not incomplete end
  return H
end
return M
