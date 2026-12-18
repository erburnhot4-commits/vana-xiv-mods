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
