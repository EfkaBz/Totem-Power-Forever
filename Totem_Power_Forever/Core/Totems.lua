-- Totem Power (Forever): totem data, what this shaman knows, which totems are down
-- Totems are named by short keys in the saved data and the addon messages (the same on every
-- client language); names and icons come from the game, in the player's language.
local _, ns = ...

-- elements in display order; slot = the game's totem slot (GetTotemInfo)
ns.ELEMENTS = {
  { id = "earth", slot = EARTH_TOTEM_SLOT or 2 },
  { id = "fire",  slot = FIRE_TOTEM_SLOT or 1 },
  { id = "water", slot = WATER_TOTEM_SLOT or 3 },
  { id = "air",   slot = AIR_TOTEM_SLOT or 4 },
}
ns.ELEMENT_INDEX = {}
for i, e in ipairs(ns.ELEMENTS) do ns.ELEMENT_INDEX[e.id] = i end

-- the totems of WoW Forever (checked against the guides, December 2026): vanilla's, minus
-- Tranquil Air (removed) and Fire Nova (now a spell, not a totem); no Totem of Wrath, Wrath of
-- Air or Elementals. Buff totems last 5 minutes. Strength of Earth, Grace of Air, Windfury,
-- Flametongue and the resistance totems cover the whole raid (raid = true); Windfury and
-- Flametongue don't stack (excludes).
-- icon: the game's icon, when the spell can't be read (not learned on this character)
-- dur: duration in seconds (test mode), 300 when not given
ns.TOTEMS = {
  -- Earth
  { key = "SOE", el = "earth", raid = true, icon = "Spell_Nature_EarthBindTotem",
    ids = { 8075, 8160, 8161, 10442, 25361 } }, -- Strength of Earth
  { key = "SSK", el = "earth", icon = "Spell_Nature_StoneSkinTotem",
    ids = { 8071, 8154, 8155, 10406, 10407, 10408 } }, -- Stoneskin
  { key = "TRE", el = "earth", icon = "Spell_Nature_TremorTotem", ids = { 8143 } }, -- Tremor
  { key = "EBT", el = "earth", icon = "Spell_Nature_StrengthOfEarthTotem02", dur = 45, ids = { 2484 } }, -- Earthbind
  { key = "STC", el = "earth", icon = "Spell_Nature_StoneClawTotem", dur = 15,
    ids = { 5730, 6390, 6391, 6392, 10427, 10428 } }, -- Stoneclaw
  -- Fire
  { key = "FLT", el = "fire", raid = true, excludes = "WFT", icon = "Spell_Nature_GuardianWard",
    ids = { 8227, 8249, 10526, 16387 } }, -- Flametongue
  { key = "SEA", el = "fire", icon = "Spell_Fire_SearingTotem", dur = 55,
    ids = { 3599, 6363, 6364, 6365, 10437, 10438 } }, -- Searing
  { key = "MAG", el = "fire", icon = "Spell_Fire_SelfDestruct", dur = 20,
    ids = { 8190, 10585, 10586, 10587 } }, -- Magma
  { key = "FRR", el = "fire", raid = true, icon = "Spell_FrostResistanceTotem_01",
    ids = { 8181, 10478, 10479 } }, -- Frost Resistance
  -- Water
  { key = "MSP", el = "water", icon = "Spell_Nature_ManaRegenTotem", ids = { 5675, 10495, 10496, 10497 } }, -- Mana Spring
  { key = "HST", el = "water", icon = "INV_Spear_04", ids = { 5394, 6375, 6377, 10462, 10463 } }, -- Healing Stream
  { key = "MTT", el = "water", icon = "Spell_Frost_SummonWaterElemental", dur = 12,
    ids = { 16190, 17354, 17359 } }, -- Mana Tide (Restoration talent)
  { key = "FIR", el = "water", raid = true, icon = "Spell_FireResistanceTotem_01",
    ids = { 8184, 10537, 10538 } }, -- Fire Resistance
  { key = "PCT", el = "water", icon = "Spell_Nature_PoisonCleansingTotem", ids = { 8166 } }, -- Poison Cleansing
  { key = "DCT", el = "water", icon = "Spell_Nature_DiseaseCleansingTotem", ids = { 8170 } }, -- Disease Cleansing
  -- Air
  { key = "WFT", el = "air", raid = true, excludes = "FLT", icon = "Spell_Nature_Windfury",
    ids = { 8512, 10613, 10614 } }, -- Windfury
  { key = "GOA", el = "air", raid = true, icon = "Spell_Nature_InvisibilityTotem", ids = { 8835, 10627, 25359 } }, -- Grace of Air
  { key = "NAR", el = "air", raid = true, icon = "Spell_Nature_NatureResistanceTotem",
    ids = { 10595, 10600, 10601 } }, -- Nature Resistance
  { key = "GRT", el = "air", icon = "Spell_Nature_GroundingTotem", dur = 45, ids = { 8177 } }, -- Grounding
  { key = "WWT", el = "air", icon = "Spell_Nature_EarthBind", ids = { 15107, 15111, 15112 } }, -- Windwall
  { key = "SEN", el = "air", icon = "Spell_Nature_RemoveCurse", ids = { 6495 } }, -- Sentry
}

ns.TOTEM = {}
for _, t in ipairs(ns.TOTEMS) do ns.TOTEM[t.key] = t end

-- Totemic Call / Totemic Recall (picks the totems back up), when known
ns.RECALL_IDS = { 36936 }

-- Spell helpers ------------------------------------------------------------
local function spellName(id)
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and n then return n end
  end
  if GetSpellInfo then
    local ok, n = pcall(GetSpellInfo, id)
    if ok then return n end
  end
end

local function spellIcon(id)
  if C_Spell and C_Spell.GetSpellTexture then
    local ok, i = pcall(C_Spell.GetSpellTexture, id)
    if ok and i then return i end
  end
  if GetSpellTexture then
    local ok, i = pcall(GetSpellTexture, id)
    if ok then return i end
  end
end

local function knows(id)
  local ok, v
  if IsPlayerSpell then
    ok, v = pcall(IsPlayerSpell, id)
    if ok and v then return true end
  end
  if C_SpellBook and C_SpellBook.IsSpellKnown then
    ok, v = pcall(C_SpellBook.IsSpellKnown, id)
    if ok and v then return true end
  end
  if IsSpellKnown then
    ok, v = pcall(IsSpellKnown, id)
    if ok and v then return true end
  end
  return false
end

-- (when the game can't name a spell this character hasn't learned)
local EN_NAMES = {
  SOE = "Strength of Earth Totem", SSK = "Stoneskin Totem", TRE = "Tremor Totem", EBT = "Earthbind Totem",
  STC = "Stoneclaw Totem", FLT = "Flametongue Totem", SEA = "Searing Totem", MAG = "Magma Totem",
  FRR = "Frost Resistance Totem", MSP = "Mana Spring Totem", HST = "Healing Stream Totem",
  MTT = "Mana Tide Totem", FIR = "Fire Resistance Totem", PCT = "Poison Cleansing Totem",
  DCT = "Disease Cleansing Totem", WFT = "Windfury Totem", GOA = "Grace of Air Totem",
  NAR = "Nature Resistance Totem", GRT = "Grounding Totem", WWT = "Windwall Totem", SEN = "Sentry Totem",
}

-- name / icon of a totem (the same name for every rank)
function ns.TotemName(key)
  local t = ns.TOTEM[key]
  if not t then return nil end
  if not t.name then
    for _, id in ipairs(t.ids) do
      t.name = spellName(id)
      if t.name then break end
    end
  end
  t.name = t.name or EN_NAMES[key] or key
  return t.name
end

function ns.TotemIcon(key)
  local t = ns.TOTEM[key]
  if not t then return "Interface\\Icons\\INV_Misc_QuestionMark" end
  if not t.texture then
    -- every rank (the game may not describe a spell this character hasn't learned), then the
    -- fixed icon of the list
    for _, id in ipairs(t.ids) do
      t.texture = spellIcon(id)
      if t.texture then break end
    end
    t.texture = t.texture or ("Interface\\Icons\\" .. t.icon)
  end
  return t.texture
end

-- best known rank of a totem (spell ID), or nil
ns.known = {}
function ns.KnownRank(key) return ns.known[key] end

-- scans the spellbook; true when the list changed
function ns.ScanKnown()
  local changed = false
  for _, t in ipairs(ns.TOTEMS) do
    local best
    for i = #t.ids, 1, -1 do
      if knows(t.ids[i]) then best = t.ids[i]; break end
    end
    -- test mode on another class: every totem "known" (its first rank: always in the game's data)
    if ns.fakeTotems then best = t.ids[1] end
    if ns.known[t.key] ~= best then changed = true end
    ns.known[t.key] = best
  end
  ns.recall = nil
  for _, id in ipairs(ns.RECALL_IDS) do if knows(id) then ns.recall = id end end
  if ns.fakeTotems then ns.recall = ns.RECALL_IDS[1] end
  return changed
end

-- known totem keys of an element, in list order
function ns.KnownOf(element)
  local out = {}
  for _, t in ipairs(ns.TOTEMS) do
    if t.el == element and ns.known[t.key] then out[#out + 1] = t.key end
  end
  return out
end

-- all totem keys of an element (for a shaman whose spells we don't know)
function ns.AllOf(element)
  local out = {}
  for _, t in ipairs(ns.TOTEMS) do
    if t.el == element then out[#out + 1] = t.key end
  end
  return out
end

-- name to cast: the spell name without rank casts the best rank
function ns.CastName(key)
  local id = ns.known[key]
  return id and spellName(id) or ns.TotemName(key)
end

-- Active totems --------------------------------------------------------------
-- values may be "secret" in combat on this client: never compare or index them
local function plain(v)
  if v == nil then return nil end
  if issecretvalue then
    local ok, secret = pcall(issecretvalue, v)
    if not ok or secret then return nil end
  end
  return v
end
ns.Plain = plain

-- Test mode (another class): totems "dropped" by the bar's buttons, never cast -------------
ns.fake = {} -- [element] = { key, start, duration }

function ns.FakeDrop(key)
  local t = ns.TOTEM[key]
  if not t then return end
  ns.fake[t.el] = { key = key, start = GetTime(), duration = t.dur or 300 }
end

function ns.FakeRecall() wipe(ns.fake) end

-- the totem down in an element slot: key (or "?" for an unknown one), time left, duration
function ns.ActiveTotem(element)
  if ns.fakeTotems then
    local f = ns.fake[element]
    if not f then return nil end
    local left = f.start + f.duration - GetTime()
    if left <= 0 then ns.fake[element] = nil return nil end
    return f.key, left, f.duration
  end
  if not GetTotemInfo then return nil end
  local e = ns.ELEMENTS[ns.ELEMENT_INDEX[element]]
  local ok, have, name, start, duration, icon = pcall(GetTotemInfo, e.slot)
  if not ok then return nil end
  have, name, start, duration, icon = plain(have), plain(name), plain(start), plain(duration), plain(icon)
  if not have or type(name) ~= "string" or name == "" then return nil end
  local key = "?"
  for _, t in ipairs(ns.TOTEMS) do
    if t.el == element then
      local n = ns.TotemName(t.key)
      if (n and name:sub(1, #n) == n) or (icon and icon == ns.TotemIcon(t.key)) then key = t.key; break end
    end
  end
  local left
  if type(start) == "number" and type(duration) == "number" and duration > 0 then
    left = math.max(0, start + duration - GetTime())
  end
  return key, left, duration
end
