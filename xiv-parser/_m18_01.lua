-- M18 bundled sources; generated from stage sources. Do not edit.
return {
["src.parser"]=[=[
-- Pure bounded action-result accounting. Each main/proc/react slot counted once.
local M={};M.__index=M
local function number(n)return type(n)=='number' and n==n and n>=0 and n<math.huge end
local function id(n)return number(n) and n>0 and n<=4294967295 and n%1==0 end
function M.new(messages)local self=setmetatable({messages=messages,generation=0},M);self:reset();return self end
function M:reset()
  self.revision=(self.revision or 0)+1;self.row_cache=nil
  self.generation=self.generation+1;self.buckets={};self.count=0;self.start=nil;self.last=nil;self.stopped=nil
  self.elapsed=0;self.unknown=0;self.dropped=0;self.events=0
  self.history={};self.history_count=0;self.history_dropped=0;self.history_cache=nil
end
function M:tick(now,idle)
  if self.start and not self.stopped and now-self.last>=idle then self:stop() end
end
function M:stop()
  if self.start and not self.stopped then self.elapsed=self.elapsed+math.max(0,self.last-self.start);self.stopped=true;self.start=nil end
end
function M:duration(now)return self.elapsed+(self.start and math.max(0,now-self.start) or 0) end
function M:begin(now,auto)
  if self.stopped and auto then self:reset() end
  if not self.start then self.start=now;self.stopped=nil end
  self.last=now
end
function M:bucket(actor)
  local key=tostring(actor.id)..':'..tostring(actor.owner_id or 0)
  if not self.buckets[key] then
    if self.count>=128 then self.dropped=self.dropped+1;return nil end
    self.count=self.count+1
    local b={id=actor.id,name=actor.name or ('Actor #'..actor.id),job=actor.job,owner_id=actor.owner_id,
      owner_name=actor.owner_name,owner_job=actor.owner_job,pet=actor.pet,damage=0,heal=0,misses=0,hits=0,
      sc=0,mb=0,main=0,proc=0,react=0,taken=0,drain=0,max_hit=0,critical=0,melee_in=0,blocks=0,guards=0,parries=0,incoming_misses=0}
    self.buckets[key]=b
  end
  return self.buckets[key]
end
local MISS={[15]=true,[63]=true,[188]=true,[354]=true,[592]=true}
local DEFENSE={[69]='blocks',[70]='parries'} -- pinned shield-block / weapon-parry messages
local NATIVE_DEFENSE={[1]='incoming_misses',[2]='guards',[3]='parries',[4]='blocks'}
local LANES={'main','proc','react'}
function M:record(actor,a,e,now)
  local key=table.concat({actor.id,actor.owner_id or 0,a.category,a.param or 0,e.lane,e.kind},':')
  local row=self.history[key]
  if not row then
    if self.history_count>=256 then self.history_dropped=self.history_dropped+1;return end
    row={key=key,id=actor.id,name=actor.name,owner_id=actor.owner_id,category=a.category,param=a.param,lane=e.lane,kind=e.kind,count=0,total=0,max=0,critical=0};self.history[key]=row;self.history_count=self.history_count+1
  end
  row.count=row.count+1;row.total=row.total+e.amount;row.max=math.max(row.max,e.amount);row.last=now
  if e.critical then row.critical=row.critical+1 end
  self.history_cache=nil
end
function M:actions(actor)
  if self.history_cache and self.history_cache.actor==actor then return self.history_cache.rows end
  local rows={};for _,r in pairs(self.history) do if not actor or r.id==actor or r.owner_id==actor then rows[#rows+1]=r end end
  table.sort(rows,function(a,b)if a.total~=b.total then return a.total>b.total end;return a.key<b.key end)
  self.history_cache={actor=actor,rows=rows};return rows
end
local FINISH={[1]=true,[2]=true,[3]=true,[4]=true,[5]=true,[6]=true,[11]=true,[13]=true,[14]=true,[15]=true}
function M.accepts(a)return type(a)=='table' and id(a.actor) and FINISH[a.category]==true end
function M:action(a,now,ctx,options)
  options=options or {};self:tick(now,options.idle or 15)
  if not M.accepts(a) then return end
  local events={};local unknown=0
  for ti,t in ipairs(a.targets or {}) do
    if ti>64 then self.dropped=self.dropped+1;break end
    if type(t)=='table' and id(t.id) then
      for ri,r in ipairs(t.results or {}) do
        if ri>8 then self.dropped=self.dropped+1;break end
         if type(r)=='table' then
           local main_event
           local melee_receiver=a.category==1 and ctx.allies[t.id] and not ctx.allies[a.actor] and ctx.enemies[a.actor] and (not options.enemy or a.actor==options.enemy) and ctx.allies[t.id]
           for _,lane in ipairs(LANES) do
            local value=lane=='main' and r or r[lane]
            if type(value)=='table' and number(value.message) and value.message>0 then
              local spec=self.messages[value.message]
              local actor,target=a.actor,t.id
              if lane=='react' or (spec and spec.reverse) or value.message==592 then actor,target=target,actor end
              if spec and spec.self_heal then target=actor end
              local ally,other=ctx.allies[actor],ctx.allies[target]
              local outbound=ally and not other and ctx.enemies[target] and (not options.enemy or target==options.enemy)
               local inbound=not ally and other and ctx.enemies[actor] and (not options.enemy or actor==options.enemy)
               local before=#events
              if spec and number(value.value) then
                if spec.kind=='damage' and (outbound or inbound) then
                  events[#events+1]={actor=outbound and ally or other,kind=outbound and 'damage' or 'taken',
                    amount=value.value,lane=lane,spec=spec}
                elseif spec.kind=='heal' and ally and other then
                  events[#events+1]={actor=ally,kind='heal',amount=value.value,lane=lane,spec=spec}
                end
               elseif DEFENSE[value.message] and inbound then
                 events[#events+1]={actor=other,kind=DEFENSE[value.message],amount=0,lane=lane}
               elseif MISS[value.message] and (outbound or inbound) then
                events[#events+1]={actor=outbound and ally or other,kind=outbound and 'misses' or 'avoid',amount=0,lane=lane}
               elseif outbound or inbound then unknown=unknown+1 end
               if #events>before then
                 local e=events[#events]
                 local flagged=lane=='main' and number(r.info) and r.info<=31 and r.info%1==0 and r.info&2~=0
                 e.critical=(spec and spec.critical)==true or flagged==true
                 if lane=='main' then main_event=e end
               end
             end
           end
           if melee_receiver then
             local miss=number(r.miss) and r.miss<=4 and r.miss%1==0 and r.miss or nil
             if not main_event and miss~=nil then main_event={actor=melee_receiver,kind='defense',amount=0,lane='main'};events[#events+1]=main_event end
             if main_event then main_event.incoming_melee=true;main_event.native_miss=miss end
           end
        end
      end
    end
  end
  local hostile=false
  for _,e in ipairs(events) do if e.kind~='heal' then hostile=true;break end end
  if hostile then self:begin(now,options.autoreset~=false) end
  self.unknown=self.unknown+unknown
  if not self.start then return end -- out-of-combat healing does not invent an encounter.
  self.events=self.events+1
  for _,e in ipairs(events) do
    if e.kind~='heal' or options.healing~=false then
      local b=self:bucket(e.actor)
       if b then
         if options.history==true then self:record(e.actor,a,e,now) end
          if e.incoming_melee and (e.native_miss~=nil or e.kind=='taken' or e.kind=='avoid' or e.kind=='blocks' or e.kind=='parries') then
            b.melee_in=b.melee_in+1
            local defense=e.native_miss~=nil and NATIVE_DEFENSE[e.native_miss] or nil
            if e.native_miss~=nil then if defense then b[defense]=b[defense]+1 end
            elseif e.kind=='blocks' or e.kind=='parries' then b[e.kind]=b[e.kind]+1 elseif e.kind=='avoid' then b.incoming_misses=b.incoming_misses+1 end
         end
         if e.kind=='damage' then
          b.damage=b.damage+e.amount;b[e.lane]=b[e.lane]+e.amount;b.hits=b.hits+1
           b.max_hit=math.max(b.max_hit,e.amount)
            if e.critical then b.critical=b.critical+1 end
          if e.spec.sc then b.sc=b.sc+e.amount elseif e.spec.mb then b.mb=b.mb+e.amount end
          if e.spec.drain then b.drain=b.drain+e.amount end
        elseif e.kind=='heal' then b.heal=b.heal+e.amount
        elseif e.kind=='misses' then b.misses=b.misses+1
        elseif e.kind=='taken' then b.taken=b.taken+e.amount end
      end
    end
  end
  if #events>0 then self.last=now;self.revision=self.revision+1 end
end
function M:rows(options)
  options=options or {};local out={}
  local key=table.concat({tostring(options.combine_pets),tostring(options.actor),tostring(options.separate_sc),tostring(options.separate_mb),tostring(options.hps)},':')
  if self.row_cache and self.row_cache.revision==self.revision and self.row_cache.key==key then return self.row_cache.rows end
  local function row(key,name,metadata)
    if not out[key] then
      local r={key=key,name=name,damage=0,heal=0,misses=0,taken=0,sc=0,mb=0,main=0,proc=0,react=0,hits=0,drain=0,max_hit=0,critical=0,melee_in=0,blocks=0,guards=0,parries=0,incoming_misses=0}
      for k,v in pairs(metadata or {}) do r[k]=v end;out[key]=r
    end
    return out[key]
  end
  for key,b in pairs(self.buckets) do
    local actor=options.combine_pets and b.owner_id or b.id
    if not options.actor or actor==options.actor or b.owner_id==options.actor then
      local rkey=options.combine_pets and tostring(actor)..':0' or key
      local r=row(rkey,options.combine_pets and b.owner_name or b.name,
        {id=actor,job=options.combine_pets and b.owner_job or b.job,pet=b.pet and not options.combine_pets,owner_name=b.owner_name})
      -- An owner's own row takes precedence over a pet's display metadata.
      if not b.pet then r.name=b.name;r.job=b.job;r.pet=false end
      r.name=r.name or b.name
      local routed_sc=options.separate_sc and b.sc or 0;local routed_mb=options.separate_mb and b.mb or 0
      r.damage=r.damage+b.damage-routed_sc-routed_mb
      for _,field in ipairs({'heal','misses','taken','sc','mb','main','proc','react','hits','drain','critical','melee_in','blocks','guards','parries','incoming_misses'}) do r[field]=r[field]+(b[field] or 0) end
      r.max_hit=math.max(r.max_hit,b.max_hit)
      if routed_sc>0 then local s=row('special:sc','Skillchain',{special=true});s.damage=s.damage+routed_sc end
      if routed_mb>0 then local s=row('special:mb','Magic Burst',{special=true});s.damage=s.damage+routed_mb end
    end
  end
  local result={};for _,r in pairs(out) do result[#result+1]=r end
  table.sort(result,function(a,b)
    local av,bv=options.hps and a.heal or a.damage,options.hps and b.heal or b.damage
    if av~=bv then return av>bv end;return a.key<b.key
  end)
  self.row_cache={revision=self.revision,key=key,rows=result};return result
end
return M
]=]
}
