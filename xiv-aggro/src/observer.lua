-- Membership from actual hostile actions; claim is not proof of enmity/target.
local M={};M.__index=M
function M.new()return setmetatable({seen={}},M) end
local function id(v)return type(v)=='number' and v>0 and v<=4294967295 and v%1==0 end
function M.allies(me,party,entities)
  local ids,indexes={},{}
  if me and id(me.id) then ids[me.id]='self';if id(me.index) then indexes[me.index]=true end end
  for _,p in ipairs(party or {}) do
    if id(p.id) then
      ids[p.id]=ids[p.id] or 'ally'
      if id(p.index) and p.in_zone~=false then indexes[p.index]=true end
    end
  end
  for _,e in ipairs(entities or {}) do
    if ids[e.id] and id(e.index) then indexes[e.index]=true end
  end
  for _,e in ipairs(entities or {}) do
    if id(e.id) and indexes[e.master] then ids[e.id]='pet' end
  end
  return ids
end
function M.resolve(me,party,needed,lookup)
  local entities,seen={},{}
  local function add(key)
    if id(key) and not seen[key] then
      seen[key]=true;local e=lookup(key);if e then entities[#entities+1]=e end
    end
  end
  if me then add(me.id) end
  for _,p in ipairs(party or {}) do add(p.id) end
  for key in pairs(needed) do add(key) end
  return M.allies(me,party,entities)
end
function M:action(a,now,lookup,allies)
  if type(a)~='table' or not id(a.actor) then return end
  local e=lookup(a.actor)
  if not e or e.kind~='mob' or allies[a.actor] then return end
  -- Completed attacks/spells/skills only. Casting-start and emotes aren't hits.
  if a.category~=1 and a.category~=3 and a.category~=4 and a.category~=11 and a.category~=13 then return end
  -- Recipients are everyone the action landed on, other than the acting monster itself. Everything
  -- else leaves the row exactly as it is, because only an action that lands on someone is activity:
  --   * a monster acting on itself (a self-buff, a self-heal, a stance) is not hostile, and
  --   * neither is a completed action that landed on nobody.
  -- Both used to clear the row. Out of combat that was the "a buffing monster shows up" bug; in
  -- combat it took a fighting monster off the bar until its next real hit, a second or two later.
  local recipients,seen={},{}
  for _,t in ipairs(a.targets or {}) do
    if type(t)=='table' and id(t.id) and t.id~=a.actor and type(t.results)=='table' and #t.results>0
        and not seen[t.id] then
      recipients[#recipients+1]={id=t.id,kind=allies[t.id] or 'other'};seen[t.id]=true
    end
  end
  if #recipients==0 then return end
  self.seen[a.actor]={at=now,recipients=recipients}
end
function M:rows(now,lookup,allies,max_distance,current)
  local rows={}
  for key,s in pairs(self.seen) do
    local e=lookup(key)
    if now-s.at>=8 or not e or e.kind~='mob' or e.hidden or e.targetable==false or
        type(e.hpp)~='number' or e.hpp<=0 or type(e.distance)~='number' or e.distance>max_distance then
      self.seen[key]=nil
    else
      local recipients,self_hit={},false
      for _,r in ipairs(s.recipients) do
        local kind = allies[r.id] or r.kind or 'other'
        recipients[#recipients+1]={id=r.id,kind=kind};self_hit=self_hit or kind=='self'
      end
      if #recipients==0 then self.seen[key]=nil
      else rows[#rows+1]={id=key,name=e.name or '?',hpp=math.max(0,math.min(100,e.hpp)),distance=e.distance,
        recipients=recipients,self_hit=self_hit,selected=key==current,age=now-s.at,
        claim=e.claim,source='Recipients of latest completed hostile action; not exact threat/current target'} end
    end
  end
  table.sort(rows,function(a,b)
    if a.selected~=b.selected then return a.selected end
    if a.self_hit~=b.self_hit then return a.self_hit end
    if a.distance~=b.distance then return a.distance<b.distance end
    return a.id<b.id
  end)
  return rows
end
return M
