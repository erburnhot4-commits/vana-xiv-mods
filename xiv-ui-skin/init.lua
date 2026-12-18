-- XIV UI Skin: an FFXIV-style look for the Modern UI.
--
-- Every window is drawn from one of five pack frames, a shared palette and the
-- pack's control sprites. ui.skin lets a mod replace all three (the newest mod
-- wins), so this changes the whole client UI at once: shop, inventory, magic,
-- config, chat and the command menu.
--
-- The art in frames/ and sprites/ was built from FFXIV's own ULD textures and
-- Square Enix's Fan Kit icons. Frames are 80x80 logical nine-slices with 24px
-- corners, exported at 3x (240x240); their centres are transparent so the
-- client's interior gradient shows through. Control sprites are exported at the
-- manifest's 2x sizes and keep the pack's nine-slice insets.

local PALETTE = {
  charcoal = { 43, 45, 43, 255 },     -- charcoal ground
  surface  = { 35, 37, 35, 255 },     -- panel and row fill
  bronze   = { 168, 139, 80, 255 },   -- quiet metal
  gold     = { 201, 164, 99, 255 },   -- headings and rules
  focus    = { 120, 150, 190, 255 },  -- keyboard cursor
  text     = { 229, 225, 214, 255 },
  muted    = { 174, 172, 161, 255 },
  hp       = { 100, 200, 120, 255 },
  mp       = { 96, 150, 230, 255 },
  tp       = { 235, 185, 90, 255 },
}

local FRAMES = {
  window_normal   = { path = "frames/normal.png",   top = { 43, 45, 43, 255 },   bottom = { 35, 37, 35, 255 } },
  window_focused  = { path = "frames/focused.png",  top = { 52, 51, 45, 255 },   bottom = { 37, 39, 34, 255 } },
  window_inactive = { path = "frames/inactive.png", top = { 34, 36, 34, 255 },   bottom = { 28, 30, 28, 255 } },
  window_alert    = { path = "frames/alert.png",    top = { 58, 42, 42, 255 },   bottom = { 36, 28, 28, 255 } },
  window_tooltip  = { path = "frames/tooltip.png",  top = { 54, 54, 54, 255 },   bottom = { 40, 40, 40, 255 } },
}

local SPRITES = {
  ["controls/button_normal"]   = "sprites/button_normal.png",
  ["controls/button_hover"]    = "sprites/button_hover.png",
  ["controls/button_pressed"]  = "sprites/button_pressed.png",
  ["controls/button_selected"] = "sprites/button_selected.png",
  ["controls/button_disabled"] = "sprites/button_disabled.png",
  ["controls/button_danger"]   = "sprites/button_danger.png",
  ["controls/button_confirm"]  = "sprites/button_confirm.png",

  ["controls/list_row_normal"]   = "sprites/list_row_normal.png",
  ["controls/list_row_hover"]    = "sprites/list_row_hover.png",
  ["controls/list_row_selected"] = "sprites/list_row_selected.png",
  ["controls/list_row_disabled"] = "sprites/list_row_disabled.png",

  ["controls/input_normal"]  = "sprites/input_normal.png",
  ["controls/input_focused"] = "sprites/input_focused.png",
  ["controls/input_invalid"] = "sprites/input_invalid.png",

  ["controls/tab_normal"]   = "sprites/tab_normal.png",
  ["controls/tab_hover"]    = "sprites/tab_hover.png",
  ["controls/tab_active"]   = "sprites/tab_active.png",
  ["controls/tab_disabled"] = "sprites/tab_disabled.png",

  ["controls/close"]     = "sprites/close.png",
  ["controls/checkbox_off"] = "sprites/checkbox_off.png",
  ["controls/checkbox_on"]  = "sprites/checkbox_on.png",
  ["controls/search"]    = "sprites/search.png",

  ["icons/status"]    = "sprites/icons/status.png",
  ["icons/equipment"] = "sprites/icons/equipment.png",
  ["icons/items"]     = "sprites/icons/items.png",
  ["icons/magic"]     = "sprites/icons/magic.png",
  ["icons/abilities"] = "sprites/icons/abilities.png",
  ["icons/party"]     = "sprites/icons/party.png",
  ["icons/quest_log"] = "sprites/icons/quest_log.png",
  ["icons/map"]       = "sprites/icons/map.png",
  ["icons/craft"]     = "sprites/icons/craft.png",
  ["icons/system"]    = "sprites/icons/system.png",
  ["icons/config"]    = "sprites/icons/config.png",
  ["icons/help"]      = "sprites/icons/help.png",
  ["icons/cancel"]    = "sprites/icons/cancel.png",
}

local applied = false
local desired_enabled = true
local setting_enabled = settings.get('on')
local unavailable_warned = false
local counts = { colour = 0, frame = 0, sprite = 0, failed = 0 }
local errors = {}
local pending,next_step_at,epoch=nil,0,0

local function skin()
  if type(ui) == "table" and type(ui.skin) == "table" then return ui.skin end
  return nil
end

local function apply()
  local s = skin()
  if not s then return false end
  if pending then return true end
  counts = { colour = 0, frame = 0, sprite = 0, failed = 0 }
  errors = {}
  local tasks={}
  for kind,source in pairs({colour=PALETTE,frame=FRAMES,sprite=SPRITES}) do
    for name,value in pairs(source) do tasks[#tasks+1]={kind=kind,name=name,value=value} end
  end
  table.sort(tasks,function(a,b)return a.kind..a.name<b.kind..b.name end)
  epoch=epoch+1;local token=epoch;pending={tasks=tasks,at=1,token=token}
  local function step()
    if not pending or token~=epoch or not desired_enabled then return end
    local started=clock()
    next_step_at=clock()+.01
    for _=1,4 do
      local task=tasks[pending.at]
      if not task then applied=counts.failed==0;pending=nil;return end
      local ok,err=pcall(s[task.kind],task.name,task.value)
      if ok then counts[task.kind]=counts[task.kind]+1 else
        counts.failed=counts.failed+1;errors[#errors+1]=task.kind..' '..task.name..': '..tostring(err)
        chat.add('XIV UI Skin: '..errors[#errors])
      end
      pending.at=pending.at+1
      if clock()-started>=0.004 then break end
    end
    timer.after(.01,step)
  end
  pending.step=step;timer.after(0,step)
  return true
end

local function clear()
  local s = skin()
  if s then pcall(s.reset) end
  applied = false;pending=nil;epoch=epoch+1;counts.failed=0
end

local function say(text)
  chat.add("XIV UI Skin: " .. text)
end

local function startup()
  if desired_enabled and setting_enabled and not applied and not pending and counts.failed==0 then
    if not apply() then
      if not unavailable_warned then
        say("this client has no ui.skin, so the window skin needs the Modern UI.")
        unavailable_warned = true
      end
    else
      unavailable_warned = false
    end
  end
end

startup()

-- No recurring per-frame skin work or bulk startup texture decoding.
timer.every(.25,function()
  if pending then
    if not desired_enabled or not setting_enabled then return end
    if clock()>=next_step_at+.5 then pending.step() end
  elseif not applied and counts.failed==0 and desired_enabled and setting_enabled then
    startup()
  end
end)

events.on("settings_changed", function(key)
  if key == "on" then
    setting_enabled = settings.get('on')
    if setting_enabled then startup() else clear() end
  end
end)
mods.provide('status',function()return {applied=applied,pending=pending~=nil,failed=counts.failed,colours=counts.colour,frames=counts.frame,sprites=counts.sprite,native_layout_rebuilt=false} end)

commands.register("xskin", function(arg)
  local want = string.lower(tostring(arg or "")):gsub("%s+", "")
  if want == "status" then
    say(("status: enabled=%s applied=%s colours=%d frames=%d sprites=%d failures=%d"):format(
      tostring(desired_enabled), tostring(applied), counts.colour, counts.frame, counts.sprite, counts.failed))
    for _, e in ipairs(errors) do chat.add("XIV UI Skin: " .. e) end
    if pending then say('Artwork application is still warming.') elseif not applied and counts.failed>0 then say('Partial skin, not complete; use reload after resolving failures.') end
  elseif want == "reload" then
    clear()
    if not desired_enabled then
      say("still off; use //xskin on to enable.")
    elseif apply() then say("reloaded.") else say("reload: this client has no ui.skin.") end
  elseif want == "on" then
    desired_enabled = true
    setting_enabled = true
    if applied or apply() then say("on.") else say("on: this client has no ui.skin.") end
  elseif want == "off" then
    desired_enabled = false
    clear()
    say("off.")
  elseif want == "" then
    desired_enabled = not desired_enabled
    if not desired_enabled then
      clear()
      say("off. Type //xskin on to bring it back.")
    else
      setting_enabled = true
      if applied or apply() then
        say("on.")
      else
        say("this client has no ui.skin, so the window skin needs the Modern UI.")
      end
    end
  else
    say("usage: //xskin [on|off|reload|status]")
  end
end)
