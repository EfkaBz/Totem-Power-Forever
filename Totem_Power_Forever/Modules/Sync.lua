-- Totem Power (Forever): group roster, totem assignments, addon messages
-- Like PallyPower for blessings: each shaman of the group gets one totem per element. A shaman
-- sets their own totems; in a raid the leader and the assistants set everyone's (in a party,
-- everyone may). Every client keeps the same table, kept in step by addon messages:
--   R                      who has the addon? (everyone answers with S, A and T)
--   S:<keys>               the totems the sender knows (comma separated)
--   A:<shaman>:<rev>:<e,f,w,a>   a shaman's assignment ("-" = none); the highest rev wins
--   T:<e,f,w,a>            the sender's totems down right now ("KEY.secondsLeft" or "-")
local _, ns = ...
local L = ns.L

local PREFIX = "TotemPowerF"
local ELEMENTS = ns.ELEMENTS

ns.roster = {}   -- group members { name, class, group, unit, online }
ns.shamans = {}  -- the shamans of the roster, by group then name
ns.peers = {}    -- [name] = { known = {key=true}, active = {el={key,left,at}}, seen = time }

-- Roster --------------------------------------------------------------------------
local function addMember(unit, group)
  local name = ns.UnitFull(unit)
  if not name then return end
  local _, class = UnitClass(unit)
  local m = { name = name, class = class, group = group or 1, unit = unit,
    online = UnitIsConnected(unit) and true or false, isMe = UnitIsUnit(unit, "player") }
  ns.roster[#ns.roster + 1] = m
  -- (test mode: this character counts as a shaman, whatever its class)
  if class == "SHAMAN" or (m.isMe and ns.testMode) then ns.shamans[#ns.shamans + 1] = m end
end

-- Test mode: pretend shamans and groupmates, to see and use everything without a real raid.
-- Their names end in "-Test"; nothing about them is ever sent to the group.
local FAKE_SHAMANS = {
  -- name, group ("me": my group, "other": a second group), known totems (nil: no addon)
  { "Nobundo", "me", { "SOE", "SSK", "TRE", "EBT", "STC", "SEA", "FLT", "FRR", "MAG",
    "MSP", "HST", "FIR", "PCT", "DCT", "WFT", "GOA", "NAR", "GRT", "WWT", "SEN" } },
  { "Drekthar", "other", { "SOE", "SSK", "TRE", "STC", "SEA", "FLT", "FRR", "MSP", "HST", "FIR",
    "MTT", "WFT", "GOA", "NAR", "GRT" } },
  { "Rehgar", "other", nil },
}
local FAKE_OTHER_GROUP = { "MAGE", "MAGE", "WARLOCK", "PRIEST" } -- the second group: casters
local FAKE_MY_GROUP = { "WARRIOR", "ROGUE" }                      -- my group, when solo

local function fakeName(n) return n .. "-Test" end
function ns.IsFake(name) return name and name:find("%-Test$") ~= nil end

local function addFake(name, class, group)
  local m = { name = name, class = class, group = group, online = true, fake = true }
  ns.roster[#ns.roster + 1] = m
  if class == "SHAMAN" then ns.shamans[#ns.shamans + 1] = m end
end

local function addFakes()
  local me = ns.Member(ns.PlayerFullName())
  local myGroup = me and me.group or 1
  local other = IsInRaid() and (myGroup == 8 and 7 or 8) or 2
  if not IsInGroup() then
    for i, class in ipairs(FAKE_MY_GROUP) do addFake(fakeName("Groupmate" .. i), class, myGroup) end
  end
  for i, class in ipairs(FAKE_OTHER_GROUP) do addFake(fakeName("Raider" .. i), class, other) end
  for _, f in ipairs(FAKE_SHAMANS) do
    local name = fakeName(f[1])
    addFake(name, "SHAMAN", f[2] == "me" and myGroup or other)
    if f[3] and not ns.peers[name] then
      local known = {}
      for _, k in ipairs(f[3]) do known[k] = true end
      ns.peers[name] = { known = known, gotKnown = true, active = {}, fake = true,
        phase = math.random(0, 100) } -- (their totems run out at different times)
    end
  end
end

function ns.UpdateRoster()
  wipe(ns.roster)
  wipe(ns.shamans)
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do
      local _, _, subgroup = GetRaidRosterInfo(i)
      addMember("raid" .. i, subgroup)
    end
  else
    addMember("player", 1)
    if IsInGroup() then
      for i = 1, GetNumSubgroupMembers() do addMember("party" .. i, 1) end
    end
  end
  if ns.testMode then addFakes() end
  table.sort(ns.shamans, function(a, b)
    if a.group ~= b.group then return a.group < b.group end
    return a.name < b.name
  end)
end

function ns.Member(name)
  for _, m in ipairs(ns.roster) do if m.name == name then return m end end
end

-- classes of a group: { CLASS = count }
function ns.GroupClasses(group)
  local t = {}
  for _, m in ipairs(ns.roster) do
    if m.group == group and m.class then t[m.class] = (t[m.class] or 0) + 1 end
  end
  return t
end

-- Permissions -------------------------------------------------------------------------
local function isOfficer(unit)
  return unit and (UnitIsGroupLeader(unit) or UnitIsGroupAssistant(unit)) and true or false
end

-- may `editor` (a full name) change the totems of `shaman`?
function ns.CanAssign(editor, shaman)
  if editor == shaman then return true end
  if ns.testMode and ns.IsFake(shaman) then return true end
  if not IsInRaid() then return IsInGroup() or editor == ns.PlayerFullName() end
  local m = ns.Member(editor)
  return isOfficer(m and m.unit)
end

function ns.CanAssignAll()
  return ns.testMode or not IsInRaid() or isOfficer("player")
end

-- Assignments -----------------------------------------------------------------------------
function ns.Assignment(name)
  return ns.db.assign[name]
end

function ns.MyAssignment()
  return ns.db.assign[ns.PlayerFullName()]
end

local function encodeAssign(a)
  local out = {}
  for i, e in ipairs(ELEMENTS) do out[i] = (a and a[e.id]) or "-" end
  return table.concat(out, ",")
end

-- totems known by a shaman: { key = true }, or nil when unknown (no addon)
function ns.KnownBy(name)
  if name == ns.PlayerFullName() then
    local t = {}
    for k, v in pairs(ns.known) do if v then t[k] = true end end
    return t
  end
  local p = ns.peers[name]
  return p and p.gotKnown and p.known or nil
end

-- Messages ------------------------------------------------------------------------------
local function channel()
  if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not IsInGroup(LE_PARTY_CATEGORY_HOME) then return "INSTANCE_CHAT" end
  if IsInRaid() then return "RAID" end
  if IsInGroup() then return "PARTY" end
end

-- outgoing queue: one message every 0.15 s (the server drops bursts)
local queue, sending = {}, false
local function pump()
  local msg = table.remove(queue, 1)
  if not msg then sending = false return end
  local ch = channel()
  if ch and C_ChatInfo and C_ChatInfo.SendAddonMessage then
    pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, ch)
  end
  C_Timer.After(0.15, pump)
end

local function send(msg)
  if ns.testMode or not channel() then return end -- (test mode: nothing leaves this client)
  for _, q in ipairs(queue) do if q == msg then return end end
  queue[#queue + 1] = msg
  if not sending then sending = true; C_Timer.After(0.05, pump) end
end

local function sendAssign(name)
  local a = ns.db.assign[name]
  -- (%.0f: the revision is past what this client's %d can hold)
  if a then send(("A:%s:%.0f:%s"):format(name, a.rev or 0, encodeAssign(a))) end
end

local function sendKnown()
  if not ns.isShaman then return end
  local keys = {}
  for _, t in ipairs(ns.TOTEMS) do if ns.known[t.key] then keys[#keys + 1] = t.key end end
  send("S:" .. table.concat(keys, ","))
end

-- my totems down right now
local function activeString()
  local out = {}
  for i, e in ipairs(ELEMENTS) do
    local key, left = ns.ActiveTotem(e.id)
    out[i] = key and (key .. "." .. math.floor(left or 0)) or "-"
  end
  return table.concat(out, ",")
end

local lastActive
local function sendActive(force)
  if not ns.isShaman then return end
  local s = activeString()
  if not force and s == lastActive then return end
  lastActive = s
  send("T:" .. s)
end

-- everything this client speaks for: itself, and (leader) the shamans without the addon
local function sendMine()
  if ns.isShaman then
    sendKnown()
    sendAssign(ns.PlayerFullName())
    sendActive(true)
  end
  if UnitIsGroupLeader("player") or not IsInRaid() then
    for _, s in ipairs(ns.shamans) do
      if not s.isMe and not ns.peers[s.name] then sendAssign(s.name) end
    end
  end
end

local lastRequest = 0
function ns.RequestSync(manual)
  if not channel() then
    if manual then ns.Print(L["you are not in a group."]) end
    return
  end
  if GetTime() - lastRequest < 3 then return end
  lastRequest = GetTime()
  send("R")
  sendMine()
end

-- applies an assignment (local edit or message); true when it changed
local function apply(name, rev, values, from)
  local a = ns.db.assign[name]
  if a and (a.rev or 0) > rev then return false end
  local old = a and encodeAssign(a)
  a = { rev = rev }
  for i, e in ipairs(ELEMENTS) do
    local v = values[i]
    a[e.id] = (v and v ~= "-" and ns.TOTEM[v]) and v or nil
  end
  ns.db.assign[name] = a
  local changed = old ~= encodeAssign(a)
  if changed and from and name == ns.PlayerFullName() and from ~= name and ns.db.bar.notify then
    local parts = {}
    for _, e in ipairs(ELEMENTS) do
      if a[e.id] then parts[#parts + 1] = ns.TotemName(a[e.id]) end
    end
    ns.Print(L["%s set your totems: %s"]:format(ns.Short(from),
      #parts > 0 and table.concat(parts, ", ") or L["none"]))
    PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
  end
  return changed
end

local revCounter = 0
local function newRev()
  revCounter = (revCounter + 1) % 10
  return (GetServerTime and GetServerTime() or time()) * 10 + revCounter
end

-- sets one element of a shaman's assignment (key nil = none) and tells the group
function ns.SetAssignment(name, element, key)
  local me = ns.PlayerFullName()
  if not ns.CanAssign(me, name) then
    ns.Print(L["only the raid leader and assistants can change other shamans' totems."])
    return
  end
  local cur = ns.db.assign[name] or {}
  local values = {}
  for i, e in ipairs(ELEMENTS) do values[i] = cur[e.id] or "-" end
  values[ns.ELEMENT_INDEX[element]] = key or "-"
  apply(name, newRev(), values)
  sendAssign(name)
  ns.Refresh()
end

-- several shamans at once: list of { name, {e,f,w,a} }
local function setMany(list)
  for _, item in ipairs(list) do
    apply(item[1], newRev(), item[2])
    sendAssign(item[1])
  end
  ns.Refresh()
end

function ns.ClearAssignments()
  local me = ns.PlayerFullName()
  local list = {}
  for _, s in ipairs(ns.shamans) do
    if ns.CanAssign(me, s.name) then list[#list + 1] = { s.name, { "-", "-", "-", "-" } } end
  end
  setMany(list)
end

-- Auto-assignment ---------------------------------------------------------------------------
-- a group leans "melee" or "caster" from its classes (hybrids count half)
local MELEE = { WARRIOR = 1, ROGUE = 1, HUNTER = 0.5, PALADIN = 0.5, DRUID = 0.5, SHAMAN = 0.5 }
local CASTER = { MAGE = 1, WARLOCK = 1, PRIEST = 1, PALADIN = 0.5, DRUID = 0.5, SHAMAN = 0.5 }

function ns.GroupKind(group)
  local melee, caster = 0, 0
  for class, n in pairs(ns.GroupClasses(group)) do
    melee = melee + (MELEE[class] or 0) * n
    caster = caster + (CASTER[class] or 0) * n
  end
  return melee > caster and "melee" or "caster"
end

-- order of preference per element; resistance and utility totems come last
local PRIORITY = {
  melee = {
    earth = { "SOE", "SSK", "TRE", "EBT" },
    fire  = { "SEA", "MAG", "FLT", "FRR" },
    water = { "MSP", "HST", "FIR", "PCT", "DCT" },
    air   = { "WFT", "GOA", "NAR", "GRT", "WWT" },
  },
  caster = {
    earth = { "SOE", "SSK", "TRE", "EBT" },
    fire  = { "FLT", "SEA", "MAG", "FRR" },
    water = { "MSP", "HST", "FIR", "PCT", "DCT" },
    air   = { "GOA", "WFT", "NAR", "GRT", "WWT" },
  },
}

-- Auto-assignment. On WoW Forever a raid-wide totem (Strength of Earth, Grace of Air, Windfury,
-- Flametongue, resistances) is wanted once in the whole raid; the others once per group (their
-- buffs don't stack). Windfury and Flametongue exclude each other. Melee groups pick first, so
-- Windfury goes to them. When nothing new is left, a shaman doubles a totem rather than none.
function ns.AutoAssign()
  local me = ns.PlayerFullName()
  local byGroup, groups = {}, {}
  for _, s in ipairs(ns.shamans) do
    if not byGroup[s.group] then
      byGroup[s.group] = {}
      groups[#groups + 1] = s.group
    end
    table.insert(byGroup[s.group], s)
  end
  if #groups == 0 then
    ns.Print(L["no shaman in the group."])
    return
  end
  local kind = {}
  for _, g in ipairs(groups) do kind[g] = ns.GroupKind(g) end
  table.sort(groups, function(a, b)
    if kind[a] ~= kind[b] then return kind[a] == "melee" end
    return a < b
  end)

  local raidTaken = {}
  local list, skipped = {}, 0
  for _, group in ipairs(groups) do
    local prio = PRIORITY[kind[group]]
    local groupTaken = {}
    for _, s in ipairs(byGroup[group]) do
      local known = ns.KnownBy(s.name) -- nil: no addon, assume everything
      local function usable(key) return ns.TOTEM[key] and (not known or known[key]) end
      local function free(key)
        local t = ns.TOTEM[key]
        if t.raid and raidTaken[key] then return false end
        if groupTaken[key] then return false end
        if t.excludes and raidTaken[t.excludes] then return false end
        return true
      end
      local values = {}
      for i, e in ipairs(ELEMENTS) do
        local pick
        for _, key in ipairs(prio[e.id]) do
          if usable(key) and free(key) then pick = key; break end
        end
        if not pick then
          for _, key in ipairs(prio[e.id]) do
            if usable(key) then pick = key; break end
          end
        end
        if pick then
          groupTaken[pick] = true
          if ns.TOTEM[pick].raid then raidTaken[pick] = true end
        end
        values[i] = pick or "-"
      end
      if ns.CanAssign(me, s.name) then list[#list + 1] = { s.name, values } else skipped = skipped + 1 end
    end
  end
  setMany(list)
  ns.Print(L["totems assigned to %d shaman(s)."]:format(#list))
  if skipped > 0 then
    ns.Print(L["%d shaman(s) skipped: only the raid leader and assistants can set them."]:format(skipped))
  end
end

-- Announce: one line per shaman in the group chat -----------------------------------------
function ns.Announce()
  local ch = channel()
  local lines = {}
  for _, s in ipairs(ns.shamans) do
    local a = ns.db.assign[s.name]
    local parts = {}
    for _, e in ipairs(ELEMENTS) do
      if a and a[e.id] then parts[#parts + 1] = ns.TotemName(a[e.id]) end
    end
    if #parts > 0 then
      local who = IsInRaid() and ("%s (G%d)"):format(ns.Short(s.name), s.group) or ns.Short(s.name)
      lines[#lines + 1] = who .. ": " .. table.concat(parts, ", ")
    end
  end
  if #lines == 0 then
    ns.Print(L["no totem assigned yet."])
    return
  end
  table.insert(lines, 1, L["Totem assignments:"])
  for _, line in ipairs(lines) do
    if ch and ch ~= "INSTANCE_CHAT" then
      pcall(SendChatMessage, line, ch)
    elseif ch then
      pcall(SendChatMessage, line, "INSTANCE_CHAT")
    else
      print(ns.PREFIX .. line)
    end
  end
end

-- Incoming ------------------------------------------------------------------------------
local function split(s)
  local t = {}
  for v in (s or ""):gmatch("[^,]+") do t[#t + 1] = v end
  return t
end

local function onMessage(msg, sender)
  sender = ns.FullName(sender)
  if not sender or sender == ns.PlayerFullName() then return end
  local peer = ns.peers[sender] or { known = {}, active = {} }
  ns.peers[sender] = peer
  peer.seen = GetTime()

  local kind, body = msg:match("^(%a):?(.*)$")
  if kind == "R" then
    C_Timer.After(0.5 + math.random(), sendMine)
  elseif kind == "S" then
    wipe(peer.known)
    for _, k in ipairs(split(body)) do peer.known[k] = true end
    peer.gotKnown = true
  elseif kind == "A" then
    local name, rev, list = body:match("^([^:]+):(%d+):(.*)$")
    if name and ns.CanAssign(sender, name) then
      apply(name, tonumber(rev) or 0, split(list), sender)
    end
  elseif kind == "T" then
    wipe(peer.active)
    for i, v in ipairs(split(body)) do
      local key, left = v:match("^(%u+)%.(%d+)$")
      if key and ELEMENTS[i] then
        peer.active[ELEMENTS[i].id] = { key = key, ["until"] = GetTime() + (tonumber(left) or 0) }
      end
    end
  end
  ns.Refresh()
end

-- a shaman's totem down in an element: key, seconds left (my own read live, others from T)
function ns.ActiveFor(name, element)
  if name == ns.PlayerFullName() then
    local key, left = ns.ActiveTotem(element)
    return key, left
  end
  local p = ns.peers[name]
  if p and p.fake then -- pretend shaman: its assigned totem, dropped again every 2 minutes
    local a = ns.db.assign[name]
    local key = a and a[element]
    if not key then return nil end
    return key, 300 - ((GetTime() + p.phase + ns.ELEMENT_INDEX[element] * 7) % 300)
  end
  local a = p and p.active[element]
  if not a then return nil end
  local left = a["until"] - GetTime()
  if left <= 0 then return nil end
  return a.key, left
end

function ns.HasAddon(name)
  return name == ns.PlayerFullName() or ns.peers[name] ~= nil
end

-- first time on a shaman: a starting assignment from what they know (rev 0: any other wins)
local function defaultMine()
  if not ns.isShaman or ns.MyAssignment() then return end
  local values, any = {}, false
  for i, e in ipairs(ELEMENTS) do
    values[i] = "-"
    for _, key in ipairs(PRIORITY.melee[e.id]) do
      if ns.known[key] then values[i] = key; any = true; break end
    end
  end
  if any then apply(ns.PlayerFullName(), 0, values) end
end

-- Startup -----------------------------------------------------------------------------
local GROUP_CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }

function ns.InitSync()
  for _, a in pairs(ns.db.assign) do
    for _, e in ipairs(ELEMENTS) do
      if a[e.id] and not ns.TOTEM[a[e.id]] then a[e.id] = nil end
    end
  end
  ns.UpdateRoster()
  defaultMine()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
  end
  local wasGrouped = IsInGroup()
  local rosterPending = false
  local f = CreateFrame("Frame")
  ns.RegisterEvents(f, "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PLAYER_TOTEM_UPDATE", "SPELLS_CHANGED",
    "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB", "PARTY_LEADER_CHANGED")
  f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if event == "CHAT_MSG_ADDON" then
      -- only the group's channels, and only from a group member: anyone can whisper an addon
      -- message, and in a party everyone may set totems
      if a1 == PREFIX and type(a2) == "string" and GROUP_CHANNELS[a3]
        and ns.Member(ns.FullName(a4)) then
        onMessage(a2, a4)
      end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED" then
      if rosterPending then return end
      rosterPending = true
      C_Timer.After(0.5, function()
        rosterPending = false
        local grouped = IsInGroup()
        if not grouped then
          for name, p in pairs(ns.peers) do if not p.fake then ns.peers[name] = nil end end
        end
        ns.UpdateRoster()
        if grouped and not wasGrouped then C_Timer.After(1.5, function() ns.RequestSync() end) end
        wasGrouped = grouped
        ns.Refresh()
      end)
    elseif event == "PLAYER_TOTEM_UPDATE" then
      C_Timer.After(0.3, function() sendActive() end)
      if ns.RefreshBar then ns.RefreshBar() end
      if ns.RefreshWindow then ns.RefreshWindow() end
    else -- spells changed: new rank, new totem
      if ns.ScanKnown() then
        sendKnown()
        ns.Refresh()
      end
    end
  end)
  if IsInGroup() then C_Timer.After(5, function() ns.RequestSync() end) end
end
