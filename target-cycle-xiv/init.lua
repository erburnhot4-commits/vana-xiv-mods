-- Target Cycle XIV
-- Left/right: enemies only, while engaged or shortly after a completed hostile
-- action against us, with self as the empty-list fallback and wrapping.
-- Up/down: never intercepted; the game's native player/party/alliance/trust
-- cycle (including prompts, menus and wrap) stays in charge.
--
-- Permissions: actions (select/attack in the player's input), input.capture
-- (take the left/right pad presses). No automation, packets or UI changes.

local COMPLETED = {
  [1] = true,  -- melee
  [2] = true,  -- ranged attack finished
  [3] = true,  -- weapon skill finished
  [4] = true,  -- spell finished
  [5] = true,  -- item finished
  [6] = true,  -- ability finished
  [11] = true, -- monster move finished
  [13] = true, -- effect-file categories (source: category::by_file 0xd..0xf)
  [14] = true,
  [15] = true,
}

local ENEMY_RANGE = 50.0
local CACHE_TTL = 0.10

local threats = {}
local cache = { at = -100, list = {}, basis = nil }

local function setting(name, default)
  local value = settings.get(name)
  if value == nil then return default end
  return value
end

local function aggro_window()
  local value = tonumber(setting("aggro_window", 8))
  if not value or value < 1 then return 8 end
  return value
end

local function filter_prompts()
  return setting("filter_prompts", false) and true or false
end

local function is_friendly(e, pet_index)
  if not e then return false end
  if e.pet then return true end
  if pet_index and e.index == pet_index then return true end
  if e.trust or e.in_party or e.in_alliance then return true end
  if e.kind == "player" or e.kind == "npc" then return true end
  return false
end

local function owner_is_enemy(e)
  local master = e.master
  if type(master) ~= "number" or master == 0 then return true end
  local owner = game.entity(master)
  -- `master` is an ActIndex; game.entity() resolves server ids before indexes,
  -- so verify the resolved entity really has that index.
  if not owner or owner.index ~= master then return false end
  if owner.pet or owner.trust or owner.in_party or owner.in_alliance then return false end
  return owner.kind == "mob"
end

local function is_enemy(e, pet_index)
  if type(e) ~= "table" then return false end
  if e.kind ~= "mob" then return false end
  if e.me then return false end
  if is_friendly(e, pet_index) then return false end
  if not e.targetable then return false end
  if e.hidden then return false end
  if type(e.hpp) ~= "number" or e.hpp <= 0 then return false end
  if type(e.distance) ~= "number" or e.distance > ENEMY_RANGE then return false end
  if not owner_is_enemy(e) then return false end
  return true
end

local function is_hostile_actor(e, pet_index)
  if type(e) ~= "table" then return false end
  if e.kind ~= "mob" then return false end
  if is_friendly(e, pet_index) then return false end
  return owner_is_enemy(e)
end

-- A recent attacker keeps the window open while it is alive and still near us.
-- It does not also need to be selectable: a mob that briefly hides or becomes
-- untargetable during a move has still attacked us.
local function threat_alive(e, pet_index)
  if type(e) ~= "table" then return false end
  if e.kind ~= "mob" then return false end
  if is_friendly(e, pet_index) then return false end
  if type(e.hpp) ~= "number" or e.hpp <= 0 then return false end
  if type(e.distance) ~= "number" or e.distance > ENEMY_RANGE then return false end
  if not owner_is_enemy(e) then return false end
  return true
end

local function threat_active(now)
  local window = aggro_window()
  local pet_index = game.info().pet_index
  local active = false
  for id, at in pairs(threats) do
    if now - at > window then
      threats[id] = nil
    else
      local e = game.entity(id)
      if not threat_alive(e, pet_index) then
        threats[id] = nil
      else
        active = true
      end
    end
  end
  return active
end

local function camera_basis()
  local ok, cam = pcall(game.camera)
  if not ok or type(cam) ~= "table" then return nil end
  local eye, look = cam.eye, cam.look
  if type(eye) ~= "table" or type(look) ~= "table" then return nil end
  local ex, ey, ez = eye.x, eye.y, eye.z
  local fx, fy, fz = look.x - ex, look.y - ey, look.z - ez
  local length = math.sqrt(fx * fx + fy * fy + fz * fz)
  if length < 0.001 then return nil end
  fx, fy, fz = fx / length, fy / length, fz / length
  -- glam's right-handed look_at with the game's NEG_Y up: s = forward x up.
  local rx, rz = fz, -fx
  local rlength = math.sqrt(rx * rx + rz * rz)
  if rlength < 0.001 then rx, rz = 1, 0 else rx, rz = rx / rlength, rz / rlength end
  return { ex = ex, ey = ey, ez = ez, fx = fx, fy = fy, fz = fz, rx = rx, rz = rz }
end

local function project(basis, pos)
  if not basis or type(pos) ~= "table" then return nil end
  local vx, vy, vz = pos.x - basis.ex, pos.y - basis.ey, pos.z - basis.ez
  local depth = vx * basis.fx + vy * basis.fy + vz * basis.fz
  if depth <= 0.01 then return nil end
  return (vx * basis.rx + vz * basis.rz) / math.max(depth, 1.0)
end

local function build_list(basis)
  local pet_index = game.info().pet_index
  local list = {}
  for _, e in ipairs(game.entities({ distance = ENEMY_RANGE, kinds = { "mob" } })) do
    if is_enemy(e, pet_index) then
      list[#list + 1] = { e = e, x = basis and project(basis, e.pos) or nil }
    end
  end
  if basis then
    -- Native screen step only counts on-screen candidates, so a list with
    -- nothing in front of the camera is empty and falls back to self.
    local front = {}
    for _, item in ipairs(list) do
      if item.x ~= nil then front[#front + 1] = item end
    end
    list = front
  end
  table.sort(list, function(a, b)
    if a.x ~= nil and b.x ~= nil and a.x ~= b.x then return a.x < b.x end
    if a.x ~= nil and b.x == nil then return true end
    if a.x == nil and b.x ~= nil then return false end
    if a.e.distance ~= b.e.distance then return a.e.distance < b.e.distance end
    return a.e.id < b.e.id
  end)
  return list
end

local function fresh(now)
  if now - cache.at < CACHE_TTL and #cache.list > 0 then return cache end
  local basis = camera_basis()
  cache.at = now
  cache.basis = basis
  cache.list = build_list(basis)
  return cache
end

local function pick_screen(list, reference, direction)
  local n = #list
  if n == 0 then return nil end
  if reference == nil then
    return list[direction > 0 and 1 or n].e
  end
  local best, best_delta
  for _, item in ipairs(list) do
    local x = item.x
    if x ~= nil then
      local delta = x - reference
      if (direction > 0 and delta > 0) or (direction < 0 and delta < 0) then
        local magnitude = math.abs(delta)
        if not best_delta or magnitude < best_delta then
          best, best_delta = item, magnitude
        end
      end
    end
  end
  if best then return best.e end
  -- Nothing that way: wrap to the other end, as the native screen step does.
  return list[direction > 0 and 1 or n].e
end

local function pick_index(list, current_id, direction)
  local n = #list
  if n == 0 then return nil end
  local at
  for i = 1, n do
    if list[i].e.id == current_id then at = i; break end
  end
  local index = at and (((at - 1 + direction) % n) + 1) or (direction > 0 and 1 or n)
  return list[index].e
end

local function valid_enemy(id)
  if type(id) ~= "number" then return false end
  return is_enemy(game.entity(id), game.info().pet_index)
end

local function gameplay_context()
  local info = game.info()
  if info.chat_open or info.event or info.locked then return false, false end
  local ok, windows = pcall(ui.native.windows)
  if not ok or type(windows) ~= "table" then return false, false end
  local prompt, other, log = false, false, false
  for _, window in ipairs(windows) do
    if window == "prompt" then
      prompt = true
    elseif window == "log_active" then
      log = true
    else
      other = true
    end
  end
  if prompt then
    -- A prompt can bring the log window back; allow that one beside it.
    return filter_prompts() and not other, true
  end
  if other or log then return false, false end
  if info.menu_open then return false, false end
  return true, false
end

local function choose(e, attack)
  if attack then
    return pcall(actions.attack, e.id)
  end
  return pcall(actions.target, e.id)
end

input.on_pad(function(ev)
  if type(ev) ~= "table" or not ev.down or ev.blocked then return nil end
  local button = ev.button
  if button ~= "left" and button ~= "right" then return nil end

  local pad = input.pad()
  if type(pad) ~= "table" or not pad.connected then return nil end
  local held = pad.buttons or {}
  if held.lb or held.rb or held.lt or held.rt then return nil end

  local now = clock()
  local info = game.info()
  local engaged = info.in_combat and true or false
  if not engaged and not threat_active(now) then return nil end
  local allowed, in_prompt = gameplay_context()
  if not allowed then return nil end
  local attack = engaged and not in_prompt

  local direction = button == "right" and 1 or -1
  local current = game.target()
  local current_id = current and current.id or nil
  local state = fresh(now)
  local reference
  if state.basis then
    local pos = (current and current.pos) or game.player().pos
    reference = project(state.basis, pos)
  end
  local target = state.basis and pick_screen(state.list, reference, direction)
    or pick_index(state.list, current_id, direction)
  if target and not valid_enemy(target.id) then
    cache.at = -100
    state = fresh(now)
    target = state.basis and pick_screen(state.list, reference, direction)
      or pick_index(state.list, current_id, direction)
  end

  if target then
    if choose(target, attack) then return true end
    return nil
  end

  local me = game.player().id
  if current_id ~= me then
    if pcall(actions.target, me) then return true end
    return nil
  end
  return true
end)

events.on("action", function(action)
  if type(action) ~= "table" then return end
  if not COMPLETED[action.category] then return end
  local actor_id = action.actor
  if type(actor_id) ~= "number" then return end
  if not is_hostile_actor(game.entity(actor_id), game.info().pet_index) then return end
  local targets = action.targets
  if type(targets) ~= "table" then return end
  local me = game.player().id
  for _, target in ipairs(targets) do
    if type(target) == "table" and target.id == me
      and type(target.results) == "table" and #target.results > 0 then
      threats[actor_id] = clock()
      return
    end
  end
end)

for _, event in ipairs({ "zone_change", "logout", "unload" }) do
  events.on(event, function()
    threats = {}
    cache.at = -100
  end)
end

commands.register("tcx", function()
  local info = game.info()
  local recent = 0
  for _ in pairs(threats) do recent = recent + 1 end
  chat.add(("Target Cycle XIV: %s; engaged %s; recent actors %d; left/right %s"):format(
    (info.in_combat or recent > 0) and "active" or "native",
    info.in_combat and "yes" or "no",
    recent,
    filter_prompts() and "field and prompt" or "field only"))
end)
