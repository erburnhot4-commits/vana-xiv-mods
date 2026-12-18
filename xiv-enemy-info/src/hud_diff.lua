-- Per-mod HUD delta writer. Desired specs are reconciled in bounded slices;
-- unfinished changes remain pending and are retried on the next frame.
local M = {}

local function copy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for key, item in pairs(value) do out[key] = copy(item) end
  return out
end

local function equal(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for key, value in pairs(a) do if not equal(value, b[key]) then return false end end
  for key in pairs(b) do if a[key] == nil then return false end end
  return true
end

function M.new(native, options)
  options = options or {}
  local wanted, current, seen = {}, {}, {}
  local wanted_handlers,bound_handlers={},{}
  local dirty,all_hidden=false,false
  local cursor
  local budget = (tonumber(options.budget_ms) or 5) / 1000
  local max_calls = math.max(1, math.floor(tonumber(options.max_calls) or 16))
  local H = setmetatable({}, { __index = native })

  local function request(kind, id, spec)
    spec = copy(spec or {})
    if spec.visible == nil then spec.visible = true end
    local old=wanted[id]
    if not old or old.kind~=kind or not equal(old.spec,spec) then
      wanted[id] = { kind = kind, spec = spec }
      dirty=true
    end
    if spec.visible then all_hidden=false end
    seen[id] = true
  end

  for _, kind in ipairs({ "image", "rect", "icon", "text" }) do
    local element_kind = kind
    H[element_kind] = function(id, spec) request(element_kind, id, spec) end
  end

  H.set = function(id, fields)
    local entry = wanted[id]
    if not entry and current[id] then
      entry = copy(current[id])
      wanted[id] = entry
    end
    if not entry then return native.set(id, fields) end
    local changed=false
    for key, value in pairs(fields or {}) do
      if not equal(entry.spec[key],value) then entry.spec[key] = copy(value);changed=true end
    end
    if changed then dirty=true end
    if fields and fields.visible then all_hidden=false end
    seen[id] = true
  end

  -- Event handlers must be attached only after the buffered HUD element exists.
  H.on = function(id, handler)
    wanted_handlers[id]=handler
    dirty=true
  end

  H.remove = function(id)
    local entry = wanted[id] or current[id]
    if entry then
      if not wanted[id] then wanted[id] = copy(entry) end
      if wanted[id].spec.visible~=false then wanted[id].spec.visible = false;dirty=true end
      seen[id] = true
    end
  end

  H.hide = function()
    if all_hidden then return end
    all_hidden=true
    for id, entry in pairs(wanted) do
      if entry.spec.visible~=false then entry.spec.visible = false;dirty=true end
      seen[id] = true
    end
    for id, entry in pairs(current) do
      if not wanted[id] then
        wanted[id] = copy(entry)
        wanted[id].spec.visible = false
        dirty=true
        seen[id] = true
      end
    end
  end

  H.clear = H.hide
  H.begin_frame = function() seen = {} end

  local function delta_for(old, target)
    local delta = {}
    for key, value in pairs(target.spec) do
      if not equal(value, old.spec[key]) then delta[key] = copy(value) end
    end
    if target.kind == "image" and old.spec.path ~= target.spec.path
        and target.spec.w and target.spec.h then
      delta.w, delta.h = target.spec.w, target.spec.h
    end
    return delta
  end

  H.flush = function(prune_unseen)
    if prune_unseen then
      for id, entry in pairs(wanted) do
        if not seen[id] and entry.spec.visible~=false then entry.spec.visible = false;dirty=true end
      end
    end
    if not dirty then return true end
    local ids = {}
    for id in pairs(wanted) do ids[#ids + 1] = id end
    table.sort(ids)
    local ops = {}
    for _, id in ipairs(ids) do
      local target, old = wanted[id], current[id]
      if not old then
        if target.spec.visible ~= false then
          ops[#ops + 1] = { kind = "create", id = id, target = target }
          if wanted_handlers[id] and bound_handlers[id]~=wanted_handlers[id] then
            ops[#ops+1]={kind="bind",id=id,handler=wanted_handlers[id]}
          end
        end
      elseif old.kind ~= target.kind then
        ops[#ops + 1] = { kind = "remove", id = id }
      else
        local delta = delta_for(old, target)
        if next(delta) then ops[#ops + 1] = { kind = "set", id = id, delta = delta } end
        if wanted_handlers[id] and bound_handlers[id]~=wanted_handlers[id] then
          ops[#ops+1]={kind="bind",id=id,handler=wanted_handlers[id]}
        end
      end
    end
    -- Round-robin pending IDs; changing early slots must not starve late ones.
    local first = 1
    if cursor then
      for i, op in ipairs(ops) do
        if op.id > cursor then first = i; break end
      end
    end
    local started, calls = clock(), 0
    for i = 1, #ops do
      if calls >= max_calls or (calls > 0 and clock() - started >= budget) then break end
      local op = ops[(first + i - 2) % #ops + 1]
      if op.kind == "create" then
        local target = op.target
        native[target.kind](op.id, copy(target.spec))
        current[op.id] = copy(target)
      elseif op.kind == "set" then
        native.set(op.id, copy(op.delta))
        for key, value in pairs(op.delta) do current[op.id].spec[key] = copy(value) end
      elseif op.kind == "bind" then
        native.on(op.id,op.handler)
        bound_handlers[op.id]=op.handler
      else
        native.remove(op.id)
        current[op.id] = nil
        bound_handlers[op.id]=nil
      end
      cursor = op.id
      calls = calls + 1
    end
    -- A type change is intentionally split into remove then create so the
    -- existing native ID is gone before the replacement is made.
    local recreate=false
    for _,op in ipairs(ops) do
      if op.kind=="remove" and wanted[op.id] then recreate=true;break end
    end
    dirty=#ops>calls or recreate
    return not dirty
  end

  H.finish = function(prune_unseen) return H.flush(prune_unseen) end
  return H
end

return M
