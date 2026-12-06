-- Totem Power (Forever): theme and language menus, bug report, page in the game's options
local ADDON, ns = ...
local L = ns.L
local S = ns.Skin

local function raisePopup(self) self:SetFrameStrata("FULLSCREEN_DIALOG"); self:Raise() end
local function lowerPopup(self) self:SetFrameStrata("DIALOG") end

-- Language and theme both reload the UI (windows are built for one of them);
-- data = the function that saves the new choice
StaticPopupDialogs.TOTEMPOWERFOREVER_RELOAD = {
  text = "",
  button1 = OKAY, button2 = CANCEL,
  OnAccept = function(_, save) save(); ReloadUI() end,
  OnShow = raisePopup, OnHide = lowerPopup,
  timeout = 0, whileDead = true, hideOnEscape = true,
}

-- Report a bug: the game can't open links, so the Discord invite is shown selected, ready to copy
ns.DISCORD = "https://discord.com/invite/2WXxyC84NJ"
StaticPopupDialogs.TOTEMPOWERFOREVER_BUG = {
  text = "",
  button1 = CLOSE,
  hasEditBox = true, editBoxWidth = 260,
  OnShow = function(self)
    raisePopup(self)
    local box = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
    box:SetText(ns.DISCORD)
    box:HighlightText()
    box:SetFocus()
    box:SetScript("OnTextChanged", function(b) if b:GetText() ~= ns.DISCORD then b:SetText(ns.DISCORD); b:HighlightText() end end)
  end,
  OnHide = function(self)
    lowerPopup(self)
    local box = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
    box:SetScript("OnTextChanged", nil)
  end,
  EditBoxOnEnterPressed = function(self) self:GetParent():Hide() end,
  EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}

function ns.ReportBug()
  StaticPopupDialogs.TOTEMPOWERFOREVER_BUG.text = L["Report a bug on Discord: press Ctrl+C to copy the link."]
  StaticPopup_Show("TOTEMPOWERFOREVER_BUG")
end

function ns.BugButton(parent)
  local b = S.Button(parent, L["Bug"], 34, 20, ns.ReportBug)
  b:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Report a bug"], 1, 1, 1)
    GameTooltip:AddLine(L["Copy the link of the Discord server"], 0.5, 1, 0.5)
    GameTooltip:Show()
  end)
  b:HookScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

function ns.LanguageSelector(parent)
  local options = { { "auto", L["Auto"], L["Automatic (game language)"] } }
  for _, l in ipairs(ns.LANGS) do options[#options + 1] = { l[1], l[2], l[3], l[1] } end
  return S.Dropdown(parent, options, 52, 180, function() return ns.db.lang or "auto" end, function(value)
    if (ns.db.lang or "auto") ~= value then
      StaticPopupDialogs.TOTEMPOWERFOREVER_RELOAD.text = L["The interface will be reloaded to apply the language."]
      local d = StaticPopup_Show("TOTEMPOWERFOREVER_RELOAD")
      if d then d.data = function() ns.db.lang = value end end
    end
  end, L["Language"])
end

-- the addon's own look or the game's (Forever) interface, for the whole account
function ns.ThemeSelector(parent)
  local options = {
    { "default", L["Default"], L["Default"] .. " (Totem Power)" },
    { "forever", "Forever", "Forever (" .. L["game interface"] .. ")" },
  }
  return S.Dropdown(parent, options, 74, 200, function() return ns.global.theme or "default" end, function(value)
    if (ns.global.theme or "default") ~= value then
      StaticPopupDialogs.TOTEMPOWERFOREVER_RELOAD.text = L["The interface will be reloaded to apply the theme."]
      local d = StaticPopup_Show("TOTEMPOWERFOREVER_RELOAD")
      if d then d.data = function() ns.global.theme = value ~= "default" and value or nil end end
    end
  end, L["Theme"])
end

-- Test mode: everything works on any class (pretend totems and shamans); reloads the UI
function ns.ToggleTestMode()
  StaticPopupDialogs.TOTEMPOWERFOREVER_RELOAD.text = ns.db.test
    and L["Leave the test mode? The interface will be reloaded."]
    or L["Test mode: every totem counts as known, the bar pretends to drop them and pretend shamans join the list. Nothing is sent to the group. The interface will be reloaded."]
  local d = StaticPopup_Show("TOTEMPOWERFOREVER_RELOAD")
  if d then d.data = function() ns.db.test = not ns.db.test or nil end end
end

-- Entry in the game's Options > AddOns list: opens our window -----------------------------------
local function closeGameSettings()
  if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
  if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
  if GameMenuFrame and GameMenuFrame:IsShown() then HideUIPanel(GameMenuFrame) end
end

local function buildSettingsPanel(panel)
  local icon = S.Icon(panel, 40)
  icon:SetPoint("TOPLEFT", 16, -16)
  icon.tex:SetTexture(ns.ADDON_ICON)
  icon.tex:SetTexCoord(0, 1, 0, 1)
  local title = S.Text(panel, 18, "gold", "extrabold")
  title:SetPoint("LEFT", icon, "RIGHT", 12, 4)
  title:SetText(ns.TITLE)
  local version = S.Text(panel, 12, "muted")
  version:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
  version:SetText("v" .. ns.VERSION)

  local hint = S.Text(panel, 13, "text", "medium")
  hint:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -18)
  hint:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
  hint:SetJustifyH("LEFT")
  hint:SetText(L["All settings are in the addon window. You can also open it with /tpf."])

  local open = S.Button(panel, L["Open Totem Power"], 200, 28, function()
    closeGameSettings()
    ns.OpenWindow()
  end, true)
  open:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -14)
end

local function registerSettings()
  local panel = CreateFrame("Frame")
  panel.name = ns.TITLE
  panel:SetScript("OnShow", function(self)
    if not self.built then self.built = true; buildSettingsPanel(self) end -- built late: theme and language are loaded
  end)
  if Settings and Settings.RegisterCanvasLayoutCategory then
    local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  end
end
registerSettings()
