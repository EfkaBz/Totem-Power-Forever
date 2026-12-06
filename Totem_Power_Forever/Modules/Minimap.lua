-- Totem Power (Forever): DataBroker launcher, minimap button (LibDBIcon: the standard gold ring)
-- and the entry in the game's addon menu (top right of the minimap), always there even when the
-- minimap button is hidden
local _, ns = ...
local L = ns.L

local NAME = "Totem Power (Forever)"
local obj, icon

function ns.RefreshBroker()
  if not obj then return end
  local a = ns.MyAssignment()
  local n = 0
  if a then for _, e in ipairs(ns.ELEMENTS) do if a[e.id] then n = n + 1 end end end
  obj.text = ns.isShaman and ("%d/4"):format(n) or ("%d"):format(#ns.shamans)
end

local function click(button)
  if button == "RightButton" then
    ns.db.bar.shown = not ns.db.bar.shown
    ns.Refresh()
  else
    ns.ToggleWindow()
  end
end

local function fillTooltip(tt)
  tt:AddLine(NAME)
  local a = ns.MyAssignment()
  if ns.isShaman then
    for _, e in ipairs(ns.ELEMENTS) do
      local c = ns.Skin.C[e.id]
      local key = a and a[e.id]
      tt:AddDoubleLine(L[e.id:sub(1, 1):upper() .. e.id:sub(2)], key and ns.TotemName(key) or "-",
        c[1], c[2], c[3], 1, 1, 1)
    end
  end
  tt:AddLine(L["Shamans in the group: %d"]:format(#ns.shamans), 1, 1, 1)
  tt:AddLine(L["Left-click: open the window"], 0.5, 1, 0.5)
  if ns.isShaman then tt:AddLine(L["Right-click: show / hide the totem bar"], 0.5, 1, 0.5) end
end

function ns.InitBroker()
  local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
  if not ldb then return end
  obj = ldb:NewDataObject(NAME, {
    type = "data source",
    label = "Totem Power",
    icon = ns.ADDON_ICON,
    OnClick = function(_, button) click(button) end,
    OnTooltipShow = fillTooltip,
  })
  ns.RefreshBroker()
end

function ns.UpdateMinimapButton()
  if not icon or not ns.db.minimapIcon then return end
  ns.db.minimapIcon.hide = ns.db.hideMinimap and true or nil
  if ns.db.hideMinimap then icon:Hide(NAME) else icon:Show(NAME) end
end

-- the game's addon menu, without LibDBIcon's help
local function registerCompartment()
  if not (AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon) then return end
  AddonCompartmentFrame:RegisterAddon({
    text = NAME,
    icon = ns.ADDON_ICON,
    notCheckable = true,
    func = function(...) -- (the mouse button's place in the arguments differs between clients)
      local button = "LeftButton"
      for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v == "RightButton" then button = v end
      end
      click(button)
    end,
    funcOnEnter = function(button)
      GameTooltip:SetOwner(button, "ANCHOR_LEFT")
      fillTooltip(GameTooltip)
      GameTooltip:Show()
    end,
    funcOnLeave = function() GameTooltip:Hide() end,
  })
end

function ns.InitMinimapButton()
  icon = LibStub and LibStub("LibDBIcon-1.0", true)
  if not icon or not obj then registerCompartment() return end
  ns.db.minimapIcon = ns.db.minimapIcon or { minimapPos = 215 }
  ns.db.minimapIcon.hide = ns.db.hideMinimap and true or nil
  icon:Register(NAME, obj, ns.db.minimapIcon)
  if icon.AddButtonToCompartment and icon.IsButtonCompartmentAvailable and icon:IsButtonCompartmentAvailable() then
    icon:AddButtonToCompartment(NAME)
  else
    registerCompartment()
  end
end
