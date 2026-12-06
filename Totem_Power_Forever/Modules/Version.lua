-- Totem Power (Forever): new version alert
-- Addons can't reach the internet (CurseForge): the version is compared with the other players who
-- have the addon. "V:<version>" is sent to the guild at login and to the group when it changes.
-- Hearing a newer version prints one line in the chat, then a reminder at each login until the addon is updated. A player with an older
-- version gets ours back (whisper, once) so they are told too.
local ADDON, ns = ...
local L = ns.L

local PREFIX = "TotemPowerFV"
local getMeta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
local VERSION = getMeta(ADDON, "Version") or "?"

local function numbers(v)
  local t = {}
  for n in tostring(v or ""):gmatch("%d+") do t[#t + 1] = tonumber(n) end
  return t
end

-- true when version a is newer than b
function ns.IsNewerVersion(a, b)
  local x, y = numbers(a), numbers(b)
  if #x == 0 or #y == 0 then return false end
  for i = 1, math.max(#x, #y) do
    local p, q = x[i] or 0, y[i] or 0
    if p ~= q then return p > q end
  end
  return false
end

local function enabled() return ns.global and not ns.global.noVersionCheck end

local warned = false
local function warn(v)
  if warned then return end
  warned = true
  print(ns.PREFIX .. L["a new version is available on CurseForge (v%s, you have v%s)."]:format(v, VERSION))
end

local lastSent, replied = {}, {}
local function sendVersion(channel, target)
  if not (enabled() and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
  local key, now = channel .. (target or ""), GetTime()
  if lastSent[key] and now - lastSent[key] < 10 then return end
  lastSent[key] = now
  pcall(C_ChatInfo.SendAddonMessage, PREFIX, "V:" .. VERSION, channel, target)
end

local function broadcast()
  if IsInGuild() then sendVersion("GUILD") end
  if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then sendVersion("INSTANCE_CHAT")
  elseif IsInRaid() then sendVersion("RAID")
  elseif IsInGroup() then sendVersion("PARTY") end
end

-- a version heard from another player (sender: as the event gives it, for the whisper back)
function ns.OnPeerVersion(v, sender)
  if not enabled() or not v or v == "" or v == "?" then return end
  if ns.IsNewerVersion(v, VERSION) then
    if not ns.global.newestVersion or ns.IsNewerVersion(v, ns.global.newestVersion) then
      ns.global.newestVersion = v
    end
    warn(v)
  elseif sender and ns.IsNewerVersion(VERSION, v) and not replied[sender] then
    replied[sender] = true
    C_Timer.After(1 + math.random() * 4, function() sendVersion("WHISPER", sender) end)
  end
end

-- /tpf version [on|off]
function ns.VersionCommand(arg)
  if arg == "on" or arg == "off" then
    ns.global.noVersionCheck = arg == "off" or nil
    if arg == "on" then broadcast() end
  end
  print(ns.PREFIX .. L["version %s - new version alert: %s"]:format(VERSION,
    enabled() and L["|cff00ff00on|r"] or L["|cffff5555off|r"]))
end

function ns.InitVersion()
  -- updated since the last alert: forget it; otherwise remind
  local newest = ns.global.newestVersion
  if newest and not ns.IsNewerVersion(newest, VERSION) then
    ns.global.newestVersion = nil
  elseif newest and enabled() then
    C_Timer.After(8, function() warn(newest) end)
  end

  if not (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) then return end
  C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
  local f = CreateFrame("Frame")
  f:RegisterEvent("CHAT_MSG_ADDON")
  f:RegisterEvent("GROUP_ROSTER_UPDATE")
  f:SetScript("OnEvent", function(_, event, prefix, msg, _, sender)
    if event == "GROUP_ROSTER_UPDATE" then
      C_Timer.After(2, broadcast)
    elseif prefix == PREFIX then
      local v = msg:match("^V:(.+)$")
      if v and sender and ns.FullName(sender) ~= ns.PlayerFullName() then ns.OnPeerVersion(v, sender) end
    end
  end)
  C_Timer.After(10, broadcast) -- the guild roster isn't ready right at login
end
