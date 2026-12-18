-- groups.lua: the group table (data only). Names only; ids, levels, MP and icons come from the client at run time.
--
-- A group: { command, title, kind, entries }
--   kind     "spell" (default) or "ability" for the entries given as plain strings
--   entries  a list; each is a name ("Barfire") or a table { name, kind?, type?, main_only? }
--            type: only for `headings` groups (debuffs), the section the row sits in
--   dynamic  { spell_kind = n }: every learned spell of that res.spell kind (Trust = 8), A-Z
--   headings list of { type, label } : section rows, in order (debuffs)
--   main_only  entry is listed only when the job that grants it is the MAIN job (Alexander, Odin)
-- Names that the client does not know are ignored (and reported once at load by main.lua).

local M = {}

local function each(prefix, list, suffix)
  local out = {}
  for _, v in ipairs(list) do out[#out + 1] = (prefix or "") .. v .. (suffix or "") end
  return out
end

local function cat(...)
  local out = {}
  for _, l in ipairs({ ... }) do
    for _, v in ipairs(l) do out[#out + 1] = v end
  end
  return out
end

local ELEMENTS = { "Fire", "Blizzard", "Aero", "Stone", "Thunder", "Water" }
local STATS = { "STR", "DEX", "VIT", "AGI", "INT", "MND", "CHR" }

local function dbf(type_, names)
  local out = {}
  for _, n in ipairs(names) do out[#out + 1] = { name = n, type = type_ } end
  return out
end

local debuff_entries = cat(
  dbf("dot", { "Poison", "Poison II", "Bio", "Bio II", "Bio III", "Dia", "Dia II", "Dia III",
    "Burn", "Choke", "Drown", "Frost", "Rasp", "Shock" }),
  dbf("status", { "Paralyze", "Paralyze II", "Blind", "Blind II", "Silence", "Bind", "Sleep", "Sleep II",
    "Break", "Virus", "Dispel", "Gravity", "Gravity II" }),
  dbf("stat", { "Slow", "Slow II", "Distract", "Distract II", "Distract III", "Frazzle", "Frazzle II",
    "Frazzle III", "Addle", "Addle II", "Aspir" }),
  -- Geomancer: debuff Indi- (self) and Geo- (enemy)
  dbf("stat", { "Indi-Poison", "Indi-Slow", "Indi-Torpor", "Indi-Languor", "Indi-Slip", "Indi-Vex",
    "Indi-Malaise", "Indi-Fade", "Indi-Paralysis", "Indi-Gravity", "Indi-Frailty", "Indi-Wilt",
    "Geo-Poison", "Geo-Slow", "Geo-Torpor", "Geo-Languor", "Geo-Slip", "Geo-Vex", "Geo-Malaise",
    "Geo-Fade", "Geo-Paralysis", "Geo-Gravity", "Geo-Frailty", "Geo-Wilt" }),
  -- Blue Mage (only spells that are SET are listed; see filter.lua)
  dbf("status", { "Sheep Song", "Sound Blast", "Filamented Hold", "Blank Gaze", "Jettatura", "Yawn",
    "Soporific", "Chaotic Eye", "Dream Flower", "Frightful Roar", "Stinking Gas", "Venom Shell",
    "Sandspin", "Feather Tickle", "Reaving Wind", "Geist Wall", "Cold Wave", "Light of Penance" })
)

-- Buffs: the usual self/party buffs, sectioned like the debuffs. Only spells the character knows appear.
local buff_entries = cat(
  dbf("protect", { "Protect", "Protect II", "Protect III", "Protect IV", "Protect V",
    "Protectra", "Protectra II", "Protectra III", "Protectra IV", "Protectra V",
    "Shell", "Shell II", "Shell III", "Shell IV", "Shell V",
    "Shellra", "Shellra II", "Shellra III", "Shellra IV", "Shellra V" }),
  dbf("regen", { "Regen", "Regen II", "Regen III", "Regen IV", "Regen V",
    "Refresh", "Refresh II", "Refresh III", "Haste" }),
  dbf("guard", { "Stoneskin", "Aquaveil", "Blink", "Phalanx" }),
  dbf("raise", { "Reraise", "Reraise II", "Reraise III" }),
  dbf("stealth", { "Sneak", "Invisible", "Deodorize" }),
  dbf("song", { "Valor Minuet", "Valor Minuet II", "Valor Minuet III", "Valor Minuet IV", "Valor Minuet V",
    "Knight's Minne", "Knight's Minne II", "Knight's Minne III", "Knight's Minne IV", "Knight's Minne V",
    "Mage's Ballad", "Mage's Ballad II", "Mage's Ballad III",
    "Army's Paeon", "Army's Paeon II", "Army's Paeon III", "Army's Paeon IV", "Army's Paeon V",
    "Advancing March", "Victory March", "Honor March",
    "Sword Madrigal", "Blade Madrigal", "Hunter's Prelude",
    "Sheepfoe Mambo", "Dragonfoe Mambo", "Foe Lullaby", "Horde Lullaby",
    "Goddess's Hymnus", "Sentinel's Scherzo" })
)

M.groups = {
  { command = "tele", title = "Teleport", kind = "spell", entries = cat(
      each("Teleport-", { "Holla", "Dem", "Mea", "Altep", "Yhoat", "Vahzl" }),
      each("Recall-", { "Jugner", "Pashh", "Meriph" })) },

  { command = "summon", title = "Summon", kind = "spell", entries = {
      "Carbuncle", "Cait Sith", "Ifrit", "Shiva", "Garuda", "Titan", "Ramuh", "Leviathan", "Fenrir",
      "Diabolos", "Siren", { name = "Atomos", main_only = true }, { name = "Alexander", main_only = true },
      { name = "Odin", main_only = true } } },

  { command = "roll", title = "Phantom Roll", kind = "ability", entries = {
      "Fighter's Roll", "Monk's Roll", "Healer's Roll", "Wizard's Roll", "Warlock's Roll", "Rogue's Roll",
      "Gallant's Roll", "Chaos Roll", "Beast Roll", "Choral Roll", "Hunter's Roll", "Samurai Roll",
      "Ninja Roll", "Drachen Roll", "Evoker's Roll", "Magus's Roll", "Corsair's Roll", "Puppet Roll",
      "Dancer's Roll", "Scholar's Roll", "Bolter's Roll", "Caster's Roll", "Courser's Roll",
      "Blitzer's Roll", "Tactician's Roll", "Allies' Roll", "Miser's Roll", "Companion's Roll",
      "Avenger's Roll", "Naturalist's Roll", "Runeist's Roll" } },

  { command = "rune", title = "Rune", kind = "ability", entries = {
      "Ignis", "Gelus", "Flabra", "Tellus", "Sulpor", "Unda", "Lux", "Tenebrae" } },

  { command = "bar", title = "Bar", kind = "spell", entries = each("Bar", { "fire", "blizzard", "aero", "stone", "thunder", "water" }) },
  { command = "barra", title = "Bar -ra", kind = "spell", entries = {
      "Barfira", "Barblizzara", "Baraera", "Barstonra", "Barthundra", "Barwatera" } },
  { command = "barstatus", title = "Bar Status", kind = "spell", entries = {
      "Baramnesia", "Barsleep", "Barpoison", "Barparalyze", "Barblind", "Barsilence", "Barpetrify", "Barvirus",
      "Baramnesra", "Barsleepra", "Barpoisonra", "Barparalyzra", "Barblindra", "Barsilencera", "Barpetra",
      "Barvira" } },

  { command = "gain", title = "Gain", kind = "spell", entries = each("Gain-", STATS) },
  { command = "boost", title = "Boost", kind = "spell", entries = each("Boost-", STATS) },

  { command = "carol", title = "Carol", kind = "spell", entries = cat(
      each("", { "Fire", "Ice", "Wind", "Earth", "Lightning", "Water", "Light", "Dark" }, " Carol"),
      each("", { "Fire", "Ice", "Wind", "Earth", "Lightning", "Water", "Light", "Dark" }, " Carol II")) },
  { command = "etude", title = "Etude", kind = "spell", entries = each("", {
      "Sinewy", "Dextrous", "Vivacious", "Quick", "Learned", "Spirited", "Enchanting", "Herculean", "Uncanny",
      "Vital", "Swift", "Sage", "Logical", "Bewitching" }, " Etude") },
  { command = "mazurka", title = "Mazurka", kind = "spell", entries = { "Chocobo Mazurka", "Raptor Mazurka" } },

  { command = "ninbuff", title = "Ninjutsu", kind = "spell", entries = {
      "Tonko: Ichi", "Tonko: Ni", "Monomi: Ichi", "Utsusemi: Ichi", "Utsusemi: Ni", "Utsusemi: San",
      "Myoshu: Ichi", "Kakka: Ichi", "Migawari: Ichi", "Gekka: Ichi", "Yain: Ichi" } },

  { command = "indi", title = "Indi", kind = "spell", entries = cat(
      { "Indi-Regen", "Indi-Refresh", "Indi-Haste" }, each("Indi-", STATS),
      { "Indi-Fury", "Indi-Barrier", "Indi-Acumen", "Indi-Fend", "Indi-Precision", "Indi-Voidance",
        "Indi-Focus", "Indi-Attunement" }) },

  { command = "en", title = "Enspell", kind = "spell", entries = cat(
      each("En", { "fire", "blizzard", "aero", "stone", "thunder", "water", "light", "dark" }),
      each("En", { "fire", "blizzard", "aero", "stone", "thunder", "water", "light", "dark" }, " II")) },

  { command = "trust", title = "Trust", kind = "spell", dynamic = { spell_kind = 8 } },

  { command = "spikes", title = "Spikes", kind = "spell", entries = { "Blaze Spikes", "Ice Spikes", "Shock Spikes" } },

  { command = "storm", title = "Storm", kind = "spell", entries = cat(
      { "Firestorm", "Hailstorm", "Windstorm", "Sandstorm", "Thunderstorm", "Rainstorm", "Aurorastorm", "Voidstorm" },
      { "Firestorm II", "Hailstorm II", "Windstorm II", "Sandstorm II", "Thunderstorm II", "Rainstorm II",
        "Aurorastorm II", "Voidstorm II" }) },

  { command = "debuffs", title = "Debuffs", kind = "spell", entries = debuff_entries,
    default_target = "<st>" },

  { command = "buffs", title = "Buffs", kind = "spell", entries = buff_entries,
    default_target = "<me>" },

  -- Custom lists: every skill the character can use, pruned down to what you want (Prune is kept per
  -- group, so the three lists do not share what is turned off).
  { command = "custom1", title = "Custom 1", kind = "spell", dynamic = { all = true }, default_target = "<st>" },
  { command = "custom2", title = "Custom 2", kind = "spell", dynamic = { all = true }, default_target = "<st>" },
  { command = "custom3", title = "Custom 3", kind = "spell", dynamic = { all = true }, default_target = "<st>" },
}

return M
