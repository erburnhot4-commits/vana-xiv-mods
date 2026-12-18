-- XIV HUD Toggles: hide built-in HUD pieces the mod API exposes (compass and the
-- location panel, the clock line, the connection indicator), cap the chat log's maximum
-- lines (0 leaves it as is; 4-24 sets it), and hide/show the chat with a controller
-- button (Back by default). Wide Scan is not a hideable piece or panel in this client's
-- API, so it is deliberately not offered (turning the Minimap mod off removes it on the
-- modern UI). //xht reports the state.

-- Log window 1: 0x0f max lines (the client holds it to 4..24), 0x10 min lines, 0x11 secs/line,
-- 0x9c width percent, 0x0e fixed size. Log window 2: 0xb7 max, 0xb8 min, 0xc6, 0xc5, 0xb6.
local W1_MAX, W1_MIN = 0x0f, 0x10
local W2_MAX, W2_MIN = 0xb7, 0xb8

local function on() return settings.get("on") ~= false end
local function show(key) return settings.get(key) ~= false end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- Pieces this mod is currently hiding. It only ever un-hides what it hid itself, so with
-- everything left "shown" (the default) it never touches a piece another mod has hidden,
-- and "Show Compass" off is not undone by the location setting (on the modern UI those two
-- are the same panel).
local hidden = {}
local last_key          -- the last character we saw, used only on the logout/unload paths
local function set_piece(name, want_hidden)
  if want_hidden then
    -- Re-asserted on every call (zone changes) in case the client showed it again.
    -- ui.native.hide returns Ok(()) for a known piece and errors for an unknown one, so
    -- pcall is exactly the "did it take" test.
    if pcall(ui.native.hide, name, true) then hidden[name] = true end
  elseif hidden[name] then
    if pcall(ui.native.hide, name, false) then hidden[name] = nil end
  end
end
local function hide_piece(name, want) set_piece(name, on() and not want) end

local function apply_pieces()
  hide_piece("compass", show("compass"))    -- classic compass window; maps to the modern location panel too
  hide_piece("where", show("location"))     -- the modern location panel by name
  hide_piece("clock", show("clock"))
  hide_piece("network", show("network"))
end

-- ---------------------------------------------------------------- chat key
-- The left-side counterpart of the button the Enemy Info / drops panel uses (Start): the
-- Back button hides and shows the chat. It is taken only when it will act; in a menu, an
-- event or while typing it is left to the game, so Back still closes menus.
local CHAT_BUTTONS = { "back", "start", "l3", "r3", "lb", "rb" }
local CHAT_ALIASES = { back = { "back", "select", "view" }, start = { "start", "menu", "options" } }
local chat_hidden, chat_swallow = false, false

local function chat_button()
  local i = math.floor(tonumber(settings.get("chat_button")) or 0) % #CHAT_BUTTONS
  return CHAT_BUTTONS[i + 1]
end
local function chat_key_on() return on() and settings.get("chat_key") ~= false end
local function matches(button, name)
  for _, x in ipairs(CHAT_ALIASES[name] or { name }) do if x == button then return true end end
  return false
end

-- Only ever touch what we hid: a hidden state we did not set (another mod's) is left.
local function set_chat_hidden(v)
  v = v and true or false
  if v == chat_hidden then return end
  chat_hidden = v
  pcall(ui.native.hide, "log", v)
  pcall(ui.native.hide, "chat", v)
end
local function apply_chat_hide()
  if chat_hidden then
    pcall(ui.native.hide, "log", true)
    pcall(ui.native.hide, "chat", true)
  end
end

-- The client's own Back action is "hide windows" (key function 0x56 toggles the whole UI);
-- close/cancel is B, not Back. So by default we take Back everywhere and toggle only the chat.
-- While typing or during an event we always leave it to the game.
local function chat_pass_to_game()
  local ok, info = pcall(game.info)
  info = (ok and type(info) == "table") and info or {}
  if info.event then return true end
  if input and input.typing and input.typing() then return true end
  if info.menu_open and settings.get("chat_anywhere") ~= true then return true end
  return false
end

do
  local ok, pin = pcall(function() return input end)
  if ok and type(pin) == "table" and type(pin.on_pad) == "function" then
    pcall(pin.on_pad, function(e)
      if type(e) ~= "table" or e.blocked then return nil end
      if not chat_key_on() then return nil end
      local b = tostring(e.button or ""):lower()
      if not matches(b, chat_button()) then return nil end
      if e.down then
        if chat_pass_to_game() then chat_swallow = false; return nil end
        set_chat_hidden(not chat_hidden)
        chat_swallow = true
        return true
      end
      if chat_swallow then chat_swallow = false; return true end
      return nil
    end)
  end
end

-- ---------------------------------------------------------------- chat lines
-- Game config reads are protected: a client without ui.native.config must not stop the mod loading.
local function cfg(id)
  local ok, v = pcall(ui.native.config, id)
  if ok and type(v) == "number" then return v end
end

-- Set one log window's max lines. 1-3 act as 4 and 25+ as 24 (the client holds the max to 4..24).
local function set_max(id, n)
  local mx = clamp(n, 4, 24)
  local cur = cfg(id)
  if cur ~= nil and cur ~= mx then pcall(ui.native.set_config, id, mx) end
end

-- The chat config belongs to the character, so the values to give back are remembered per
-- character (by id). char_key also records the last character seen, whatever the cap is.
local function char_key()
  local ok, me = pcall(game.player)
  if ok and type(me) == "table" and type(me.id) == "number" and me.id > 0 then
    last_key = tostring(me.id)
    return last_key
  end
end

-- This character's snapshot, and the storage table. A 0.1.2 entry (one {w1, w2} for the whole
-- account) is adopted by the character that finds it.
local function saved_for(key)
  local p = storage.account
  if type(p) ~= "table" or type(p.xht_chat) ~= "table" then return nil, p end
  local t = p.xht_chat
  if t.w1 ~= nil or t.w2 ~= nil then
    p.xht_chat = { [key] = { w1 = t.w1, w2 = t.w2 } }
    t = p.xht_chat
  end
  return t[key], p
end

-- The max we own, and the min only if the cap forced it down: a min the player set afterwards
-- (not equal to the value we forced) is left alone. Values never read are never guessed.
local function restore_window(max_id, min_id, saved, mk, nk, fk)
  if type(saved[mk]) == "number" then pcall(ui.native.set_config, max_id, saved[mk]) end
  if type(saved[fk]) == "number" and type(saved[nk]) == "number" and cfg(min_id) == saved[fk] then
    pcall(ui.native.set_config, min_id, saved[nk])
  end
end

-- Apply one window: set the cap (recording whether it lowered the min), or give the window
-- its remembered values back.
local function apply_window(max_id, min_id, n, saved, mk, nk, fk)
  if n > 0 then
    set_max(max_id, n)
    local m = cfg(min_id)
    saved[fk] = (type(m) == "number" and type(saved[nk]) == "number" and m < saved[nk]) and m or nil
  else
    restore_window(max_id, min_id, saved, mk, nk, fk)
  end
end

-- keep: leave the snapshot in place (logout). allow_last: fall back to the last character seen
-- when none is live (logout/unload only). The snapshot is cleared only for a live character, so
-- a restore at the character screen (where the writes may not land) does not lose it.
local function chat_restore(keep, allow_last)
  local live = char_key()
  local key = live or (allow_last and last_key)
  if not key then return end
  local saved, p = saved_for(key)
  if not saved then return end
  restore_window(W1_MAX, W1_MIN, saved, "w1", "w1min", "w1forced")
  restore_window(W2_MAX, W2_MIN, saved, "w2", "w2min", "w2forced")
  if (not keep) and live ~= nil then
    p.xht_chat[key] = nil
    if next(p.xht_chat) == nil then p.xht_chat = nil end
    if storage.save then pcall(storage.save) end
  end
end

local function chat_apply()
  local n1 = math.floor(tonumber(settings.get("chat_lines")) or 0)
  local n2 = math.floor(tonumber(settings.get("chat_lines2")) or 0)
  if n1 <= 0 and n2 <= 0 then chat_restore(); return end   -- 0 = leave the game's value alone
  local key = char_key()
  if not key then return end                -- not logged in yet; the login event applies it
  local p = storage.account
  if type(p) ~= "table" then return end
  local w1, w1m = cfg(W1_MAX), cfg(W1_MIN)
  local w2, w2m = cfg(W2_MAX), cfg(W2_MIN)
  if w1 == nil and w1m == nil and w2 == nil and w2m == nil then return end  -- no config here
  local saved = saved_for(key)
  if not saved then
    -- Remember the game's values once, before the first change.
    if type(p.xht_chat) ~= "table" then p.xht_chat = {} end
    p.xht_chat[key] = { w1 = w1, w1min = w1m, w2 = w2, w2min = w2m }
    saved = p.xht_chat[key]
  end
  apply_window(W1_MAX, W1_MIN, n1, saved, "w1", "w1min", "w1forced")
  apply_window(W2_MAX, W2_MIN, n2, saved, "w2", "w2min", "w2forced")
  if storage.save then pcall(storage.save) end
end

-- ---------------------------------------------------------------- wire up
local function apply()
  apply_pieces()
  apply_chat_hide()
  if on() then
    chat_apply()
    if settings.get("chat_key") == false then set_chat_hidden(false) end
  else
    chat_restore()
    set_chat_hidden(false)
  end
end

apply()

events.on("settings_changed", function() apply() end)
events.on("login", function() apply() end)
-- The other XIV mods re-assert their native hides on zone changes; do the same.
events.on("zone_change", function() apply_pieces(); apply_chat_hide() end)
-- Logging out gives the character's values back (re-applied on the next login). The snapshot
-- is kept: the client may have saved the capped value before this event, and the kept snapshot
-- is then the only record of the real original.
events.on("logout", function() chat_restore(true, true) end)
events.on("unload", function()
  for name in pairs(hidden) do set_piece(name, false) end
  set_chat_hidden(false)
  chat_restore(false, true)
end)

-- A piece reads as shown whenever the mod is off, whatever its switch says.
local function shown(key) return (not on()) or show(key) end

commands.register("xht", function(arg)
  arg = tostring(arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if arg == "chat" then
    set_chat_hidden(not chat_hidden)
    chat.add("XIV HUD Toggles: chat " .. (chat_hidden and "hidden" or "shown"))
    return
  end
  chat.add(string.format(
    "XIV HUD Toggles: %s | compass %s | location %s | clock %s | network %s | chat %s | chat max lines %s (w2 %s)",
    on() and "on" or "off",
    shown("compass") and "shown" or "hidden",
    shown("location") and "shown" or "hidden",
    shown("clock") and "shown" or "hidden",
    shown("network") and "shown" or "hidden",
    chat_hidden and "hidden" or "shown",
    (cfg(W1_MAX) ~= nil and tostring(cfg(W1_MAX)) or "n/a"),
    (cfg(W2_MAX) ~= nil and tostring(cfg(W2_MAX)) or "n/a")))
end)
