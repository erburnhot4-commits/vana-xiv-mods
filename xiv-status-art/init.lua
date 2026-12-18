-- XIV Status Art: replaces the modern UI's own status sprites with the XIV set, so every native
-- window (Timers, RDM Buffs, party, target) draws our icons without drawing any UI of its own.
-- The client resolves a status id to a shared sprite name (status_map.tsv: ids that share a retail
-- image share one sprite); we replace those names. Unloading the mod restores the pack's art.
local ART = require("src.art_map")

local function apply()
  if not settings.get("on") then
    ui.skin.reset()
    return
  end
  local dir = (settings.get("fit") == "Fill") and "img/fill/" or "img/fit/"
  local have = ui.skin.list().sprites
  for name, icon in pairs(ART) do
    local full = "status/" .. name
    if have[full] then
      ui.skin.sprite(full, dir .. icon .. ".png")
    end
  end
end

apply()
events.on("settings_changed", apply)