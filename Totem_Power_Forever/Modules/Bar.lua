-- Totem Power (Forever): the shaman's totem bar
-- One button per element with the assigned totem (left-click: cast it, right-click: pick another),
-- a "drop all" button that lays the four assigned totems one per click (cast sequence), and
-- Totemic Recall when known. Time left under each totem; the button of an assigned totem that
-- isn't down glows (in combat or in a group).
-- This client's secure buttons act on the button PRESS: they are registered for "AnyDown" too
-- (see PoisonUp Forever). Their attributes and the bar's visibility only change out of combat.
local _, ns = ...
local L = ns.L
local S = ns.Skin
local C = S.C
local color = S.Color

local SIZE, GAP, GRIP = 36, 5, 10
local ELEMENTS = ns.ELEMENTS

local bar, grip, buttons, dropAll, recall, flyout
local extra = {} -- dropAll / recall, in layout order
local fakeClick -- (test mode, below)

-- Attributes (secure) ------------------------------------------------------------------
local function wire(b, macro)
  b:SetAttribute("type1", macro and "macro" or nil)
  b:SetAttribute("macrotext1", macro)
  -- (unsuffixed too, limited to the left button: some clients only read this one)
  b:SetAttribute("type", macro and "macro" or nil)
  b:SetAttribute("macrotext", macro and macro:gsub("/cast ", "/cast [button:1] ") or nil)
end

local function assignedKey(element)
  local a = ns.MyAssignment()
  local key = a and a[element]
  if key and ns.KnownRank(key) then return key end
end

local function applyAttributes()
  if not bar then return end
  if ns.fakeTotems then -- test mode on another class: the clicks are pretended (fakeClick)
    for _, b in ipairs(buttons) do wire(b, nil) end
    wire(dropAll, nil)
    wire(recall, nil)
    return
  end
  local seq = {}
  for _, b in ipairs(buttons) do
    local key = assignedKey(b.element)
    wire(b, key and ("/cast " .. ns.CastName(key)) or nil)
    if key then seq[#seq + 1] = ns.CastName(key) end
  end
  -- drop all: one totem per click (the global cooldown stops two in a row); starts over after 10 s
  local seqText = #seq > 0 and ("/castsequence reset=10 " .. table.concat(seq, ", ")) or nil
  dropAll:SetAttribute("type1", seqText and "macro" or nil)
  dropAll:SetAttribute("macrotext1", seqText)
  dropAll:SetAttribute("type", seqText and "macro" or nil)
  -- (unsuffixed: left button only, so a right-click doesn't drop a totem)
  dropAll:SetAttribute("macrotext", seqText and seqText:gsub("^/castsequence ", "/castsequence [button:1] ") or nil)
  local recallName = ns.recall and (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(ns.recall))
  wire(recall, recallName and ("/cast " .. recallName) or nil)
end

-- Layout ------------------------------------------------------------------------------
local function layout()
  local db = ns.db.bar
  local vertical = db.vertical
  local list = {}
  for _, b in ipairs(buttons) do list[#list + 1] = b end
  dropAll:SetShown(db.dropAll)
  if db.dropAll then list[#list + 1] = dropAll end
  recall:SetShown(ns.recall ~= nil)
  if ns.recall then list[#list + 1] = recall end

  local showGrip = not db.locked
  grip:SetShown(showGrip)
  local start = 6 + (showGrip and (GRIP + 3) or 0)
  local timerRoom = db.timers and 12 or 0
  for i, b in ipairs(list) do
    b:ClearAllPoints()
    local off = start + (i - 1) * (SIZE + GAP + (vertical and timerRoom or 0))
    if vertical then b:SetPoint("TOP", bar, "TOP", 0, -off)
    else b:SetPoint("TOPLEFT", bar, "TOPLEFT", off, -6) end
  end
  local length = start + #list * (SIZE + GAP + (vertical and timerRoom or 0)) - GAP + 6
  grip:ClearAllPoints()
  if vertical then
    bar:SetSize(SIZE + 12, length)
    grip:SetPoint("TOPLEFT", 6, -6); grip:SetPoint("TOPRIGHT", -6, -6); grip:SetHeight(GRIP)
  else
    bar:SetSize(length, SIZE + 12 + timerRoom)
    grip:SetPoint("TOPLEFT", 6, -6); grip:SetPoint("BOTTOMLEFT", 6, 6); grip:SetWidth(GRIP)
  end
  bar:SetScale(math.max(0.5, math.min(2, (db.scale or 100) / 100)))
end

local function visible()
  local db = ns.db.bar
  return ns.isShaman and db.shown and (not db.onlyGroup or IsInGroup())
end

local function placeBar()
  local p = ns.db.bar.point
  bar:ClearAllPoints()
  if p then bar:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else bar:SetPoint("CENTER", UIParent, "CENTER", 0, -180) end
end

function ns.ResetBarPosition()
  ns.db.bar.point = nil
  ns.OutOfCombat("barPlace", function() if bar then placeBar() end end)
end

-- Look --------------------------------------------------------------------------------
local function fmtTime(s)
  if s >= 60 then return ("%d:%02d"):format(math.floor(s / 60), math.floor(s % 60)) end
  return ("%d"):format(math.floor(s + 0.5))
end

local function updateButton(b, now)
  local key = assignedKey(b.element)
  local col = C[b.element]
  local active, left = ns.ActiveTotem(b.element)
  if key then
    b.icon:SetTexture(ns.TotemIcon(key))
    b.icon:SetAlpha(1)
  elseif active and active ~= "?" then
    b.icon:SetTexture(ns.TotemIcon(active))
    b.icon:SetAlpha(0.55)
  else
    b.icon:SetTexture(ns.TotemIcon(ns.KnownOf(b.element)[1] or ns.AllOf(b.element)[1]))
    b.icon:SetAlpha(0.25)
  end
  local isDown = active and (not key or active == key)
  b.icon:SetDesaturated(not isDown and key ~= nil)

  -- timer: text + bar shrinking with the time left
  local showTimer = ns.db.bar.timers and active and left
  b.timer:SetShown(showTimer and true or false)
  b.track:SetShown(showTimer and true or false)
  if showTimer then
    b.timer:SetText(fmtTime(left))
    local _, _, duration = ns.ActiveTotem(b.element)
    local frac = (duration and duration > 0) and math.min(1, left / duration) or 0
    b.fill:SetWidth(math.max(0.01, (SIZE - 2) * frac))
    if left < 10 then b.timer:SetTextColor(color(C.bad)) else b.timer:SetTextColor(1, 1, 1) end
  end

  -- wrong totem down (another shaman's or ours): small mark
  b.wrong:SetShown(key ~= nil and active ~= nil and active ~= key)

  -- assigned totem missing: pulsing glow
  local alert = ns.db.bar.alertMissing and key and not active
    and (UnitAffectingCombat("player") or IsInGroup())
  if alert then
    b.alert:Show()
    b.alert:SetAlpha(0.35 + 0.35 * math.sin(now * 5))
  else
    b.alert:Hide()
  end
  b:SetBorderColor(col[1], col[2], col[3], key and 1 or 0.45)
end

local function updateAll()
  if not bar or not bar:IsShown() then return end
  local now = GetTime()
  for _, b in ipairs(buttons) do updateButton(b, now) end
end

-- Flyout: pick the totem of an element --------------------------------------------------------
local FLY = 30
local function closeFlyout()
  if flyout and flyout:IsShown() then S.Close(flyout); flyout.catcher:Hide() end
end

local function openFlyout(b)
  if InCombatLockdown() then return end
  if not flyout then
    flyout = CreateFrame("Frame", nil, UIParent)
    flyout:SetFrameStrata("DIALOG")
    flyout:SetClampedToScreen(true)
    flyout:EnableMouse(true)
    S.Shadow(flyout, 10, 0.6)
    S.Rounded(flyout, 6)
    flyout.items = {}
    flyout.catcher = CreateFrame("Button", nil, UIParent)
    flyout.catcher:SetAllPoints(UIParent)
    flyout.catcher:SetFrameStrata("DIALOG")
    flyout.catcher:SetFrameLevel(1)
    flyout.catcher:RegisterForClicks("AnyUp")
    flyout.catcher:SetScript("OnClick", closeFlyout)
    flyout.catcher:Hide()
    flyout:SetFrameLevel(20)
  end
  local keys = ns.KnownOf(b.element)
  keys[#keys + 1] = false -- "none"
  local col = C[b.element]
  for i, key in ipairs(keys) do
    local it = flyout.items[i]
    if not it then
      it = CreateFrame("Button", nil, flyout)
      it:SetSize(FLY, FLY)
      S.Box(it, { 0, 0, 0, 1 }, C.trim)
      it.icon = it:CreateTexture(nil, "ARTWORK")
      it.icon:SetPoint("TOPLEFT", 1, -1); it.icon:SetPoint("BOTTOMRIGHT", -1, 1)
      it.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      it.x = S.Text(it, 16, "bad")
      it.x:SetPoint("CENTER", 0, 1)
      it.x:SetText("x")
      local hl = it:CreateTexture(nil, "OVERLAY")
      hl:SetTexture(S.MEDIA .. "Glow")
      hl:SetBlendMode("ADD")
      hl:SetPoint("CENTER"); hl:SetSize(FLY * 1.8, FLY * 1.8)
      hl:SetVertexColor(color(C.glow))
      S.HoverFade(it, hl, 0.7)
      it:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.key then GameTooltip:SetSpellByID(ns.KnownRank(self.key) or ns.TOTEM[self.key].ids[1])
        else GameTooltip:AddLine(L["No totem"], 1, 1, 1) end
        GameTooltip:Show()
      end)
      it:SetScript("OnLeave", function() GameTooltip:Hide() end)
      it:SetScript("OnClick", function(self)
        closeFlyout()
        ns.SetAssignment(ns.PlayerFullName(), self.element, self.key or nil)
      end)
      flyout.items[i] = it
    end
    it.key, it.element = key or nil, b.element
    it.icon:SetShown(key and true or false)
    it.x:SetShown(not key)
    if key then it.icon:SetTexture(ns.TotemIcon(key)) end
    local cur = assignedKey(b.element)
    it:SetBorderColor(color((cur == it.key and it.key) and C.gold or col))
    it:ClearAllPoints()
    if ns.db.bar.vertical then it:SetPoint("LEFT", flyout, "LEFT", 5 + (i - 1) * (FLY + 4), 0)
    else it:SetPoint("BOTTOM", flyout, "BOTTOM", 0, 5 + (i - 1) * (FLY + 4)) end
    it:Show()
  end
  for i = #keys + 1, #flyout.items do flyout.items[i]:Hide() end
  local long = 10 + #keys * (FLY + 4) - 4
  flyout:ClearAllPoints()
  flyout.home = nil
  local s = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
  flyout:SetScale(s)
  if ns.db.bar.vertical then
    flyout:SetSize(long, FLY + 10)
    flyout:SetPoint("LEFT", b, "RIGHT", 6, 0)
  else
    flyout:SetSize(FLY + 10, long)
    flyout:SetPoint("BOTTOM", b, "TOP", 0, 8)
  end
  flyout.catcher:Show()
  flyout:Show()
  S.AnimateOpen(flyout, 0, ns.db.bar.vertical and 0 or -10)
end

-- Test mode on another class: a left click "drops" the totem (nothing is cast) ---------------
local lastFake = {}
local dropIndex, dropAt = 0, 0
fakeClick = function(b)
  -- (the button acts on press and on release on some clients: one action per click)
  local now = GetTime()
  if lastFake[b] and now - lastFake[b] < 0.25 then return end
  lastFake[b] = now
  if b.element then
    local key = assignedKey(b.element)
    if key then ns.FakeDrop(key) end
  elseif b == dropAll then
    -- like the cast sequence: the next assigned totem at each click, from the start after 10 s
    local seq = {}
    for _, eb in ipairs(buttons) do
      local key = assignedKey(eb.element)
      if key then seq[#seq + 1] = key end
    end
    if #seq == 0 then return end
    if now - dropAt > 10 or dropIndex >= #seq then dropIndex = 0 end
    dropIndex, dropAt = dropIndex + 1, now
    ns.FakeDrop(seq[dropIndex])
  elseif b == recall then
    ns.FakeRecall()
  end
  ns.Refresh()
end

-- Buttons -------------------------------------------------------------------------------
local function tooltip(b)
  GameTooltip:SetOwner(b, "ANCHOR_TOP")
  if b.tooltip then b.tooltip(b); GameTooltip:Show(); return end
  local key = b.element and assignedKey(b.element)
  if key then
    GameTooltip:SetSpellByID(ns.KnownRank(key))
  elseif b.element then
    GameTooltip:AddLine(L[b.elementLabel], color(C[b.element]))
    GameTooltip:AddLine(L["No totem assigned."], 1, 1, 1)
  end
  if b.element then
    GameTooltip:AddLine(" ")
    if key then GameTooltip:AddLine(L["Left-click: drop this totem"], 0.5, 1, 0.5) end
    GameTooltip:AddLine(L["Right-click: choose the totem"], 0.5, 1, 0.5)
  end
  GameTooltip:Show()
end

local function makeButton(name, element)
  local b = CreateFrame("Button", name, bar, "SecureActionButtonTemplate")
  b:SetSize(SIZE, SIZE)
  b:RegisterForClicks("AnyDown", "AnyUp")
  S.Box(b, { 0, 0, 0, 1 }, C.trim)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 1, -1); b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  if not S.FOREVER then
    local gloss = b:CreateTexture(nil, "ARTWORK", nil, 2)
    gloss:SetAllPoints(b.icon)
    gloss:SetTexture(S.MEDIA .. "Gloss")
  end
  -- hover glow
  local hl = b:CreateTexture(nil, "OVERLAY", nil, 1)
  hl:SetTexture(S.MEDIA .. "Glow")
  hl:SetBlendMode("ADD")
  hl:SetPoint("CENTER"); hl:SetSize(SIZE * 1.9, SIZE * 1.9)
  local gc = element and C[element] or C.glow
  hl:SetVertexColor(gc[1], gc[2], gc[3], 0.8)
  S.HoverFade(b, hl, 0.8)
  -- pressed: icon sinks a little
  b:HookScript("OnMouseDown", function(self) self.icon:SetPoint("TOPLEFT", 2, -2); self.icon:SetPoint("BOTTOMRIGHT", 0, 0) end)
  b:HookScript("OnMouseUp", function(self) self.icon:SetPoint("TOPLEFT", 1, -1); self.icon:SetPoint("BOTTOMRIGHT", -1, 1) end)

  if element then
    b.element = element
    b.elementLabel = element:sub(1, 1):upper() .. element:sub(2)
    -- missing totem: pulsing glow in the element's colour
    b.alert = b:CreateTexture(nil, "BACKGROUND", nil, -7)
    b.alert:SetTexture(S.MEDIA .. "Glow")
    b.alert:SetBlendMode("ADD")
    b.alert:SetPoint("CENTER"); b.alert:SetSize(SIZE * 2.2, SIZE * 2.2)
    b.alert:SetVertexColor(gc[1], gc[2], gc[3], 1)
    b.alert:Hide()
    -- timer under the button
    b.track = CreateFrame("Frame", nil, b)
    b.track:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
    b.track:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -2)
    b.track:SetHeight(4)
    S.Box(b.track, C.well, { 0, 0, 0, 1 })
    b.fill = b.track:CreateTexture(nil, "ARTWORK")
    b.fill:SetPoint("TOPLEFT", 1, -1); b.fill:SetPoint("BOTTOMLEFT", 1, 1)
    S.Gradient(b.fill, { math.min(1, gc[1] + 0.25), math.min(1, gc[2] + 0.25), math.min(1, gc[3] + 0.25), 1 }, gc, true)
    b.timer = S.Text(b, 12)
    b.timer:SetPoint("BOTTOM", 0, 2)
    b.timer:SetJustifyH("CENTER")
    -- wrong totem down: small red corner mark
    b.wrong = b:CreateTexture(nil, "OVERLAY", nil, 3)
    b.wrong:SetTexture(S.MEDIA .. "Dot")
    b.wrong:SetSize(9, 9)
    b.wrong:SetPoint("TOPRIGHT", -2, -2)
    b.wrong:SetVertexColor(color(C.bad))
    b.wrong:Hide()
  end
  b:SetScript("PostClick", function(self, button, down)
    if button == "RightButton" and self.element and not down then openFlyout(self)
    elseif button == "LeftButton" and ns.fakeTotems then fakeClick(self) end
  end)
  b:HookScript("OnEnter", function(self) tooltip(self) end)
  b:HookScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- Refresh -------------------------------------------------------------------------------
function ns.RefreshBar()
  if not bar then return end
  ns.OutOfCombat("bar", function()
    applyAttributes()
    layout()
    bar:SetShown(visible())
    for _, b in ipairs(buttons) do b:SetAlpha(1) end
  end)
  updateAll()
end

function ns.InitBar()
  bar = CreateFrame("Frame", "TotemPowerForeverBar", UIParent)
  bar:SetMovable(true)
  bar:SetClampedToScreen(true)
  bar:SetFrameStrata("MEDIUM")
  S.Shadow(bar, 10, 0.55, S.FOREVER and nil or { 0.05, 0.25, 0.6 })
  S.Rounded(bar, 8)
  S.EdgeGlow(bar, 24, 0.16)
  placeBar()

  -- drag handle (hidden when locked): three dots
  grip = CreateFrame("Frame", nil, bar)
  grip:EnableMouse(true)
  grip:RegisterForDrag("LeftButton")
  for i = -1, 1 do
    local d = grip:CreateTexture(nil, "OVERLAY")
    d:SetTexture(S.MEDIA .. "Dot")
    d:SetSize(5, 5)
    d:SetPoint("CENTER", i * 0, i * 7)
    d:SetVertexColor(color(C.muted))
    grip["dot" .. (i + 2)] = d
  end
  grip:SetScript("OnSizeChanged", function(self)
    local vertical = ns.db.bar.vertical
    for i = -1, 1 do
      self["dot" .. (i + 2)]:SetPoint("CENTER", vertical and i * 7 or 0, vertical and 0 or i * 7)
    end
  end)
  grip:SetScript("OnEnter", function(self)
    for i = 1, 3 do self["dot" .. i]:SetVertexColor(color(C.gold)) end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(ns.TITLE)
    if ns.fakeTotems then GameTooltip:AddLine(L["TEST MODE: the totems are pretended."], 1, 0.4, 0.4, true) end
    GameTooltip:AddLine(L["Drag: move the bar"], 0.5, 1, 0.5)
    GameTooltip:AddLine(L["Click: open the window"], 0.5, 1, 0.5)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function(self)
    for i = 1, 3 do self["dot" .. i]:SetVertexColor(color(C.muted)) end
    GameTooltip:Hide()
  end)
  grip:SetScript("OnDragStart", function()
    if InCombatLockdown() or ns.db.bar.locked then return end
    grip.dragging = true
    bar:StartMoving()
  end)
  grip:SetScript("OnDragStop", function()
    bar:StopMovingOrSizing()
    C_Timer.After(0, function() grip.dragging = nil end)
    local p, _, rp, x, y = bar:GetPoint(1)
    ns.db.bar.point = { p, rp, x, y }
  end)
  grip:SetScript("OnMouseUp", function(_, button)
    if button == "LeftButton" and not grip.dragging then ns.ToggleWindow() end
  end)

  buttons = {}
  for i, e in ipairs(ELEMENTS) do
    buttons[i] = makeButton("TotemPowerForeverBarButton" .. i, e.id)
  end

  dropAll = makeButton("TotemPowerForeverDropAll")
  dropAll.icon:SetTexture(ns.ADDON_ICON)
  dropAll.icon:SetTexCoord(0, 1, 0, 1)
  dropAll:SetBorderColor(color(C.gold))
  dropAll.tooltip = function()
    GameTooltip:AddLine(L["Drop all"])
    GameTooltip:AddLine(L["Each click drops the next assigned totem."], 1, 1, 1, true)
    GameTooltip:AddLine(L["Bind it to a key: Key Bindings > Totem Power."], 0.5, 1, 0.5, true)
  end

  recall = makeButton("TotemPowerForeverRecall")
  recall.icon:SetTexture((ns.recall and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(ns.recall))
    or "Interface\\Icons\\Spell_Shaman_TotemRecall")
  recall.tooltip = function()
    if ns.recall then GameTooltip:SetSpellByID(ns.recall) end
  end

  -- timers and alerts, ten times a second
  local acc = 0
  bar:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.1 then return end
    acc = 0
    updateAll()
  end)

  local ev = CreateFrame("Frame")
  ns.RegisterEvents(ev, "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED")
  ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then closeFlyout() end
    updateAll()
  end)

  ns.RefreshBar()
end

-- Key bindings (Bindings.xml) ----------------------------------------------------------------
BINDING_HEADER_TOTEMPOWERFOREVER = "Totem Power"
_G["BINDING_NAME_CLICK TotemPowerForeverDropAll:LeftButton"] = L["Drop all"]
for i, e in ipairs(ELEMENTS) do
  _G["BINDING_NAME_CLICK TotemPowerForeverBarButton" .. i .. ":LeftButton"] = L[e.id:sub(1, 1):upper() .. e.id:sub(2)]
end
_G["BINDING_NAME_CLICK TotemPowerForeverRecall:LeftButton"] = L["Totemic Recall"]
