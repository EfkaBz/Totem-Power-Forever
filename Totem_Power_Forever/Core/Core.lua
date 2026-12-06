-- Totem Power (Forever): constants, saved state, shared helpers, startup, slash command
local ADDON, ns = ...
local L = ns.L

ns.ADDON_ICON = "Interface\\AddOns\\" .. ADDON .. "\\adds\\icon"
ns.TITLE = "Totem Power (Forever)"
ns.PREFIX = "|cff3f93ffTotem Power|r: "
local getMeta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
ns.VERSION = getMeta(ADDON, "Version") or "?"

function ns.Print(msg) print(ns.PREFIX .. msg) end

-- Defaults -------------------------------------------------------------------
local BAR_DEFAULTS = {
  shown = true,       -- totem bar visible
  locked = false,     -- can't be moved
  scale = 100,        -- percent
  vertical = false,
  timers = true,      -- time left under each totem
  onlyGroup = false,  -- only in a group
  dropAll = true,     -- "drop all" button (cast sequence)
  alertMissing = true, -- assigned totem not down: the button glows (in combat)
  notify = true,      -- chat line when someone changes my totems
}

local function defaults(t, d)
  for k, v in pairs(d) do if t[k] == nil then t[k] = v end end
end

-- Names ----------------------------------------------------------------------
-- every player is stored as "Name-Realm" (the form addon messages give)
local realm
local function myRealm()
  realm = realm or (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName() or ""):gsub("[%s%-]", "")
  return realm
end

function ns.FullName(name)
  if not name or name == "" then return nil end
  if name:find("-", 1, true) then return name end
  return name .. "-" .. myRealm()
end

function ns.PlayerFullName()
  return ns.FullName(UnitName("player"))
end

function ns.Short(name)
  if not name then return "?" end
  return (name:gsub("%-.*$", ""))
end

function ns.UnitFull(unit)
  local name, r = UnitName(unit)
  if not name then return nil end
  if r and r ~= "" then return name .. "-" .. r end
  return ns.FullName(name)
end

-- Events (an unknown event raises an error on this client: each one is tried alone) ----------
function ns.RegisterEvents(frame, ...)
  for i = 1, select("#", ...) do pcall(frame.RegisterEvent, frame, (select(i, ...))) end
end

-- Combat: secure frames can only change out of combat --------------------------------------
local pending = {}
local combatFrame = CreateFrame("Frame")
ns.RegisterEvents(combatFrame, "PLAYER_REGEN_ENABLED")
combatFrame:SetScript("OnEvent", function()
  local list = pending
  pending = {}
  for _, fn in pairs(list) do fn() end
end)

-- runs fn now, or when combat ends (key: only the last call per key runs)
function ns.OutOfCombat(key, fn)
  if InCombatLockdown() then pending[key] = fn else fn() end
end

-- Refresh everything shown ---------------------------------------------------------------
function ns.Refresh()
  if not ns.db then return end
  if ns.RefreshBar then ns.RefreshBar() end
  if ns.RefreshWindow then ns.RefreshWindow() end
  if ns.RefreshBroker then ns.RefreshBroker() end
end

-- Startup --------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    TotemPowerForeverDB = TotemPowerForeverDB or {}
    ns.db = TotemPowerForeverDB
    TotemPowerForeverGlobal = TotemPowerForeverGlobal or {}
    ns.global = TotemPowerForeverGlobal
    ns.Skin.ApplyTheme(ns.global.theme) -- before any window is built (changing it reloads the UI)
    ns.ApplyLanguage(ns.db.lang)
    ns.db.assign = ns.db.assign or {}
    ns.db.bar = ns.db.bar or {}
    defaults(ns.db.bar, BAR_DEFAULTS)
  elseif event == "PLAYER_LOGIN" then
    local _, class = UnitClass("player")
    -- test mode: any class sees and uses everything; on another class the totems are only
    -- pretended (all known, "dropped" by the bar without casting anything)
    ns.testMode = ns.db.test and true or false
    ns.fakeTotems = ns.testMode and class ~= "SHAMAN"
    ns.isShaman = class == "SHAMAN" or ns.testMode
    ns.ScanKnown()
    ns.InitSync()
    ns.InitBar()
    ns.InitBroker()
    ns.InitMinimapButton() -- (after the broker: it's the button's data object)
    ns.InitVersion()
  end
end)

-- Slash command ----------------------------------------------------------------
SLASH_TOTEMPOWERFOREVER1 = "/tpf"
SLASH_TOTEMPOWERFOREVER2 = "/totempower"
SlashCmdList.TOTEMPOWERFOREVER = function(msg)
  local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
  if cmd == "" then
    ns.ToggleWindow()
  elseif cmd == "bar" then
    ns.db.bar.shown = not ns.db.bar.shown
    ns.Refresh()
  elseif cmd == "lock" then
    ns.db.bar.locked = not ns.db.bar.locked
    ns.Print(ns.db.bar.locked and L["totem bar locked."] or L["totem bar unlocked."])
    ns.Refresh()
  elseif cmd == "reset" then
    ns.ResetBarPosition()
  elseif cmd == "auto" then
    ns.AutoAssign()
  elseif cmd == "announce" then
    ns.Announce()
  elseif cmd == "sync" then
    ns.RequestSync(true)
  elseif cmd == "test" then
    ns.ToggleTestMode()
  elseif cmd == "version" then
    ns.VersionCommand(arg)
  else
    ns.Print(L["commands:"])
    print("  /tpf - " .. L["open the window"])
    print("  /tpf bar - " .. L["show / hide the totem bar"])
    print("  /tpf lock - " .. L["lock / unlock the totem bar"])
    print("  /tpf reset - " .. L["put the totem bar back in the middle"])
    print("  /tpf auto - " .. L["auto-assign the group's shamans"])
    print("  /tpf announce - " .. L["post the assignments in the group chat"])
    print("  /tpf sync - " .. L["ask the group for their totems"])
    print("  /tpf test - " .. L["test mode (see everything without being a shaman)"])
    print("  /tpf version [on|off] - " .. L["new version alert"])
  end
end
