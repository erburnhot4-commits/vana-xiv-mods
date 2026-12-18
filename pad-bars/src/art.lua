-- Display-only icon mapping (ported from Pad Bars Expanded). Never changes a macro's command, target or
-- execution: it only decides which picture a slot shows.
--
-- A slot's `icon_style` is "auto" (nil counts as auto), "native" or "text":
--   auto    FFXIV-style art when one is mapped for the action, otherwise the native XI icon, otherwise the label
--   native  the native XI icon (or the label when the macro has no recognised action)
--   text    the macro label only
-- A slot's `pbe_icon` ({kind, id, name, action_key, art}) is a picture chosen by hand in the icon picker. It
-- replaces the picture that would be derived from the macro's first action, for both art and native icons.
-- Its `art` field is the explicit choice made in the picker:
--   "xi"   always the native XI icon, even when FFXIV art is mapped for the action
--   "xiv"  always the FFXIV art, even on a slot whose HUD icon is "Native XI" (an action that has no XI
--          counterpart is stored as {name, action_key, art = "xiv"} with no kind/id)
--   nil    an older pick: art when mapped, otherwise native, and the slot's HUD icon choice still applies
-- A slot whose HUD icon is "Macro label" always shows its label, whatever was picked.

local map = require("src.icon_map")
local M = {}

local aliases = { ma = "ma", magic = "ma", so = "ma", song = "ma", nin = "ma", ninjutsu = "ma",
  ja = "ja", jobability = "ja", pet = "ja", ws = "ws", weaponskill = "ws", item = "item", mount = "mount" }

local paths = {}       -- image paths known to exist
local missing_at = {}  -- image path -> clock() of its last failed check

-- Returns path when the file exists. A file that is not there yet is re-checked at most every 0.2 s,
-- and a second value of true says "mapped, but not on disk (yet)".
local function existing(path)
  if paths[path] then return path end
  local now = clock()
  if missing_at[path] == nil or now - missing_at[path] >= 0.2 then
    if fs.exists(path) then
      paths[path] = true
      missing_at[path] = nil
      return path
    end
    missing_at[path] = now
  end
  return nil, true
end

local function native_ok(c)
  return type(c) == "table" and (c.kind == "spell" or c.kind == "ability" or c.kind == "item")
    and type(c.id) == "number" and c.id >= 0 and c.id <= 65535 and c.id % 1 == 0
end

-- A pick that has FFXIV art only: no native action behind it.
local function art_only(c)
  return type(c) == "table" and c.art == "xiv" and c.kind == nil and c.id == nil
    and type(c.action_key) == "string" and c.action_key ~= "" and type(c.name) == "string"
end

-- The picture chosen by hand, if it is well formed (native or art-only); otherwise nil.
function M.pick(m)
  local chosen = m and m.pbe_icon
  if native_ok(chosen) or art_only(chosen) then return chosen end
  return nil
end

-- The picture chosen by hand as a native icon, if it has one; otherwise `automatic`.
function M.icon(m, automatic)
  local chosen = m and m.pbe_icon
  if native_ok(chosen) then return chosen end
  return automatic
end

-- Mapped art path for a macro's first recognised action (or its chosen picture), cached by content.
local line_cache = {}
local function mapped(m)
  local chosen = M.pick(m)
  if chosen then
    local key = chosen.action_key
    return type(key) == "string" and map[key] or false
  end
  local lines = type(m.lines) == "table" and m.lines or {}
  local key = table.concat(lines, "\n")
  local hit = line_cache[key]
  if hit == nil then
    hit = false
    for _, line in ipairs(lines) do
      if type(line) == "string" then
        local cmd, name = line:match('^%s*/(%a+)%s+"([^"]+)"')
        if not cmd then cmd, name = line:match("^%s*/(%a+)%s+(%S+)") end
        local kind = cmd and aliases[cmd:lower()]
        if kind then
          -- First recognised action only, just like the recast/icon adapter in src.actions.
          -- Every /mount shows the mount icon (the game's own mount menu uses one chocobo glyph).
          hit = (kind == "mount" and "img/actions/mount.png") or map[kind .. "|" .. name:lower()] or false
          break
        end
      end
    end
    line_cache[key] = hit
  end
  return hit
end

-- FFXIV-style art path for this slot, or nil. The second value is true while a mapped file is not on disk.
function M.path(m)
  if type(m) ~= "table" or m.icon_style == "text" then return nil end
  local chosen = M.pick(m)
  local choice = chosen and chosen.art
  if choice == "xi" then return nil end                              -- picked: the native XI icon
  if choice ~= "xiv" and m.icon_style == "native" then return nil end -- no explicit pick: the slot's style rules
  local p = mapped(m)
  if not p then return nil end
  return existing(p)
end

-- Everything about a slot's picture that should force the HUD to redraw when it changes.
function M.sig(m)
  local c = M.pick(m)
  return (m.icon_style or "") .. "|" .. (c and (tostring(c.kind) .. ":" .. tostring(c.id) .. ":" .. tostring(c.action_key)
    .. ":" .. tostring(c.art)) or "") .. "|" .. (M.path(m) or "")
end

return M
