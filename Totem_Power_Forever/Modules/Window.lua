-- Totem Power (Forever): main window
-- The group's shamans, one row each: group (melee or caster, its classes), then one cell per
-- element with the assigned totem. A cell shows whether that totem is down (green dot and time
-- left), another totem is down instead (orange) or nothing (grey). Click a cell to pick the
-- totem. Under the list: auto-assign, clear, announce, sync; then the totem bar settings.
local ADDON, ns = ...
local L = ns.L
local S = ns.Skin
local C = S.C
local color = S.Color

local WIDTH, HEIGHT = 640, 640
local PAD = 16
local ROW_H, CELL = 46, 34
local LIST_H = ROW_H * 5
local ELEMENTS = ns.ELEMENTS
local COL_X = { 290, 370, 450, 530 } -- element cells (left edge)

local frame
local rows = {}

local function label(element) return L[element:sub(1, 1):upper() .. element:sub(2)] end

local function classColor(class)
  local c = class and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class]
  if c then return c.r, c.g, c.b end
  return 0.8, 0.8, 0.8
end

-- Totem menu (a cell's chooser) ---------------------------------------------------------------
local menu
local MI = 30
local function closeMenu()
  if menu and menu:IsShown() then S.Close(menu); menu.catcher:Hide() end
end

local function openMenu(cell)
  if not menu then
    menu = CreateFrame("Frame", nil, UIParent)
    menu:SetFrameStrata("TOOLTIP")
    menu:SetFrameLevel(20)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    S.Shadow(menu, 10, 0.6)
    S.Rounded(menu, 6)
    menu.title = S.Text(menu, 12, "gold")
    menu.title:SetPoint("TOPLEFT", 8, -7)
    menu.note = S.Text(menu, 10, "muted")
    menu.note:SetPoint("BOTTOMLEFT", 8, 6)
    menu.items = {}
    menu.catcher = CreateFrame("Button", nil, UIParent)
    menu.catcher:SetAllPoints(UIParent)
    menu.catcher:SetFrameStrata("TOOLTIP")
    menu.catcher:SetFrameLevel(10)
    menu.catcher:RegisterForClicks("AnyUp")
    menu.catcher:SetScript("OnClick", closeMenu)
    menu.catcher:Hide()
    menu:Hide()
  end
  local shaman, element = cell.shaman, cell.element
  local known = ns.KnownBy(shaman)
  local keys = {}
  for _, key in ipairs(ns.AllOf(element)) do
    if not known or known[key] then keys[#keys + 1] = key end
  end
  keys[#keys + 1] = false -- none
  local a = ns.Assignment(shaman)
  local cur = a and a[element]
  local col = C[element]
  for i, key in ipairs(keys) do
    local it = menu.items[i]
    if not it then
      it = CreateFrame("Button", nil, menu)
      it:SetSize(MI, MI)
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
      hl:SetPoint("CENTER"); hl:SetSize(MI * 1.8, MI * 1.8)
      hl:SetVertexColor(color(C.glow))
      S.HoverFade(it, hl, 0.7)
      it:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        if self.key then GameTooltip:SetSpellByID(ns.TOTEM[self.key].ids[1])
        else GameTooltip:AddLine(L["No totem"], 1, 1, 1) end
        GameTooltip:Show()
      end)
      it:SetScript("OnLeave", function() GameTooltip:Hide() end)
      it:SetScript("OnClick", function(self)
        closeMenu()
        ns.SetAssignment(self.shaman, self.element, self.key)
      end)
      menu.items[i] = it
    end
    it.key, it.shaman, it.element = key or nil, shaman, element
    it.icon:SetShown(key and true or false)
    it.x:SetShown(not key)
    if key then it.icon:SetTexture(ns.TotemIcon(key)) end
    it:SetBorderColor(color((key and key == cur) and C.gold or col))
    it:ClearAllPoints()
    it:SetPoint("TOPLEFT", 8 + (i - 1) * (MI + 4), -26)
    it:Show()
  end
  for i = #keys + 1, #menu.items do menu.items[i]:Hide() end

  menu.title:SetText(("%s - %s"):format(ns.Short(shaman), label(element)))
  menu.title:SetTextColor(color(col))
  menu.note:SetText(known and "" or L["No addon: every totem is listed."])
  local w = math.max(16 + #keys * (MI + 4) - 4, menu.title:GetStringWidth() + 16, known and 0 or (menu.note:GetStringWidth() + 16))
  menu:SetSize(w, 26 + MI + (known and 8 or 22))
  menu:ClearAllPoints()
  menu.home = nil
  menu:SetPoint("TOP", cell, "BOTTOM", 0, -4)
  menu.catcher:Show()
  menu:Show()
  S.AnimateOpen(menu, 0, 8)
end

-- Rows -------------------------------------------------------------------------------------
local CLASS_ORDER = { "WARRIOR", "ROGUE", "HUNTER", "PALADIN", "SHAMAN", "DRUID", "PRIEST", "MAGE", "WARLOCK" }

local function makeCell(row, element, x)
  local c = CreateFrame("Button", nil, row)
  c:SetSize(CELL, CELL)
  c:SetPoint("LEFT", row, "LEFT", x, 2)
  S.Box(c, { 0, 0, 0, 1 }, C[element])
  c.icon = c:CreateTexture(nil, "ARTWORK")
  c.icon:SetPoint("TOPLEFT", 1, -1); c.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  if not S.FOREVER then
    local gloss = c:CreateTexture(nil, "ARTWORK", nil, 2)
    gloss:SetAllPoints(c.icon)
    gloss:SetTexture(S.MEDIA .. "Gloss")
  end
  local hl = c:CreateTexture(nil, "OVERLAY")
  hl:SetTexture(S.MEDIA .. "Glow")
  hl:SetBlendMode("ADD")
  hl:SetPoint("CENTER"); hl:SetSize(CELL * 1.9, CELL * 1.9)
  local ec = C[element]
  hl:SetVertexColor(ec[1], ec[2], ec[3], 0.8)
  S.HoverFade(c, hl, 0.8)
  c.plus = S.Text(c, 18, "muted")
  c.plus:SetPoint("CENTER", 0, 1)
  c.plus:SetText("+")
  -- state: dot + time left, right of the icon
  c.dot = row:CreateTexture(nil, "OVERLAY")
  c.dot:SetTexture(S.MEDIA .. "Dot")
  c.dot:SetSize(8, 8)
  c.dot:SetPoint("TOPLEFT", c, "TOPRIGHT", 4, -2)
  c.time = S.Text(row, 10, "muted")
  c.time:SetPoint("BOTTOMLEFT", c, "BOTTOMRIGHT", 3, 1)
  c.element = element
  c:SetScript("OnClick", function(self)
    if not ns.CanAssign(ns.PlayerFullName(), self.shaman) then
      ns.Print(L["only the raid leader and assistants can change other shamans' totems."])
      return
    end
    openMenu(self)
  end)
  c:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(("%s - %s"):format(ns.Short(self.shaman), label(self.element)), color(C[self.element]))
    local a = ns.Assignment(self.shaman)
    local key = a and a[self.element]
    GameTooltip:AddDoubleLine(L["Assigned:"], key and ns.TotemName(key) or L["none"], 0.7, 0.7, 0.7, 1, 1, 1)
    local active, left = ns.ActiveFor(self.shaman, self.element)
    if active then
      GameTooltip:AddDoubleLine(L["Down:"], (active == "?" and L["another totem"] or ns.TotemName(active))
        .. (left and (" (" .. math.floor(left) .. "s)") or ""), 0.7, 0.7, 0.7, 1, 1, 1)
    end
    if ns.CanAssign(ns.PlayerFullName(), self.shaman) then
      GameTooltip:AddLine(L["Click: choose the totem"], 0.5, 1, 0.5)
    end
    GameTooltip:Show()
  end)
  c:HookScript("OnLeave", function() GameTooltip:Hide() end)
  return c
end

local function makeRow(parent, i)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(ROW_H)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  row:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
  row:EnableMouse(true)
  local stripe = row:CreateTexture(nil, "BACKGROUND")
  stripe:SetAllPoints()
  stripe:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.025 or 0)
  S.RowHighlight(row)

  row.name = S.Text(row, 14, "text")
  row.name:SetPoint("TOPLEFT", 10, -7)
  row.tag = S.Text(row, 10, "muted")
  row.tag:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
  row.group = S.Text(row, 11, "dim")
  row.group:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -5)
  -- the group's classes: small class circles
  row.classes = {}
  for k = 1, 8 do
    local t = row:CreateTexture(nil, "ARTWORK")
    t:SetSize(14, 14)
    t:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    row.classes[k] = t
  end
  row.cells = {}
  for k, e in ipairs(ELEMENTS) do row.cells[k] = makeCell(row, e.id, COL_X[k]) end
  local line = row:CreateTexture(nil, "BORDER")
  line:SetPoint("BOTTOMLEFT", 6, 0); line:SetPoint("BOTTOMRIGHT", -6, 0); line:SetHeight(1)
  line:SetColorTexture(color(C.rule))
  return row
end

local function fillRow(row, s)
  local me = ns.PlayerFullName()
  row.name:SetText(ns.Short(s.name))
  row.name:SetTextColor(classColor("SHAMAN"))
  if not s.online then row.name:SetTextColor(0.5, 0.5, 0.5) end
  if s.isMe then row.tag:SetText(L["(you)"])
  elseif s.fake then row.tag:SetText(ns.HasAddon(s.name) and L["(test)"] or L["(test, no addon)"])
  elseif not s.online then row.tag:SetText(L["offline"])
  elseif not ns.HasAddon(s.name) then row.tag:SetText(L["no addon"])
  else row.tag:SetText("") end

  local kind = ns.GroupKind(s.group)
  row.group:SetText(((IsInRaid() or ns.testMode) and (L["Group %d"]:format(s.group) .. " - ") or "")
    .. (kind == "melee" and L["melee"] or L["casters"]))
  -- class circles after the group text
  local classes = ns.GroupClasses(s.group)
  local k = 0
  for _, class in ipairs(CLASS_ORDER) do
    local n = classes[class]
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if n and coords then
      for _ = 1, n do
        k = k + 1
        local t = row.classes[k]
        if t then
          t:SetTexCoord(unpack(coords))
          t:ClearAllPoints()
          t:SetPoint("LEFT", row.group, "RIGHT", 6 + (k - 1) * 12, 0)
          t:Show()
        end
      end
    end
  end
  for j = k + 1, #row.classes do row.classes[j]:Hide() end

  local a = ns.Assignment(s.name)
  local editable = ns.CanAssign(me, s.name)
  for _, c in ipairs(row.cells) do
    c.shaman = s.name
    local key = a and a[c.element]
    c.icon:SetShown(key ~= nil)
    c.plus:SetShown(key == nil)
    c.plus:SetAlpha(editable and 1 or 0.3)
    if key then c.icon:SetTexture(ns.TotemIcon(key)) end
    local active, left = ns.ActiveFor(s.name, c.element)
    c.icon:SetDesaturated(key ~= nil and active ~= key)
    if active and key and active == key then
      c.dot:SetVertexColor(color(C.good))
    elseif active then
      c.dot:SetVertexColor(1, 0.6, 0.2, 1)
    else
      c.dot:SetVertexColor(0.35, 0.35, 0.35, 1)
    end
    c.dot:SetShown(ns.HasAddon(s.name))
    c.time:SetText(left and (left >= 60 and ("%dm"):format(math.ceil(left / 60)) or ("%ds"):format(math.floor(left))) or "")
  end
end

-- Refresh ------------------------------------------------------------------------------------
function ns.RefreshWindow()
  if not frame or not frame:IsShown() then return end
  local list = ns.shamans
  for i, s in ipairs(list) do
    rows[i] = rows[i] or makeRow(frame.content, i)
    fillRow(rows[i], s)
    rows[i]:Show()
  end
  for i = #list + 1, #rows do rows[i]:Hide() end
  frame.content:SetHeight(math.max(1, #list * ROW_H))
  frame.empty:SetShown(#list == 0)

  local right
  if not IsInGroup() then right = L["solo"]
  elseif ns.CanAssignAll() then right = L["you can set every shaman"]
  else right = L["you can set your own totems"] end
  frame.listHeader.right:SetText(("%d %s - %s"):format(#list, #list > 1 and L["shamans"] or L["shaman"], right))

  local db = ns.db.bar
  for key, check in pairs(frame.checks) do check:SetChecked(db[key] and true or false) end
  frame.minimap:SetChecked(not ns.db.hideMinimap)
  frame.test:SetChecked(ns.db.test and true or false)
  frame.scale:SetValue(db.scale or 100)
end

-- Window ------------------------------------------------------------------------------------
local function create()
  local f = S.Window("TotemPowerForeverWindow", UIParent, WIDTH, HEIGHT, "Totem Power")
  local p = ns.db.window
  if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER") end
  f:SetFrameStrata("DIALOG")
  S.Draggable(f, f.titleBar, function(self)
    local pt, _, rp, x, y = self:GetPoint(1)
    ns.db.window = { pt, rp, x, y }
  end)
  tinsert(UISpecialFrames, f:GetName()) -- close with Escape

  -- Title bar: icon, title, version; theme, bug report, language
  local versionText = "v" .. ns.VERSION
  if S.FOREVER then
    f.title:SetText("Totem Power Forever  |cffd0d0d0" .. versionText .. "|r")
  else
    local logo = f.titleBar:CreateTexture(nil, "ARTWORK")
    logo:SetSize(22, 22)
    logo:SetPoint("LEFT", 10, 0)
    logo:SetTexture(ns.ADDON_ICON)
    f.title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    local forever = S.Text(f.titleBar, 15, "ring")
    forever:SetPoint("LEFT", f.title, "RIGHT", 5, 0)
    forever:SetText("Forever")
    local version = S.Text(f.titleBar, 11, "muted")
    version:SetPoint("BOTTOMLEFT", forever, "BOTTOMRIGHT", 6, 1)
    version:SetText(versionText)
  end
  f.lang = ns.LanguageSelector(f.titleBar)
  f.lang:SetPoint("RIGHT", f.corner, "LEFT", -8, 0)
  local bug = ns.BugButton(f.titleBar)
  bug:SetPoint("RIGHT", f.lang, "LEFT", -6, 0)
  f.theme = ns.ThemeSelector(f.titleBar)
  f.theme:SetPoint("RIGHT", bug, "LEFT", -6, 0)

  -- test mode badge, next to the title
  if ns.testMode then
    local badge = S.Text(f.titleBar, 12, "bad")
    badge:SetPoint("LEFT", f.title, "RIGHT", S.FOREVER and 8 or 120, 0)
    badge:SetText(L["TEST MODE"])
    -- slow pulse so it can't be missed
    local clock = 0
    local pulse = CreateFrame("Frame", nil, f)
    pulse:SetScript("OnUpdate", function(_, e)
      clock = clock + e
      badge:SetAlpha(0.6 + 0.4 * math.sin(clock * 3))
    end)
  end

  local top = -48 - f.shift

  -- Assignments --------------------------------------------------------------------------
  f.listHeader = S.Section(f, L["Assignments"])
  f.listHeader:SetPoint("TOPLEFT", PAD, top)
  f.listHeader:SetPoint("TOPRIGHT", -PAD, top)

  local heads = CreateFrame("Frame", nil, f)
  heads:SetPoint("TOPLEFT", f.listHeader, "BOTTOMLEFT", 0, -6)
  heads:SetPoint("TOPRIGHT", f.listHeader, "BOTTOMRIGHT", 0, -6)
  heads:SetHeight(16)
  local h = S.Text(heads, 11, "muted")
  h:SetPoint("LEFT", 10, 0)
  h:SetText(L["Shaman / group"])
  for k, e in ipairs(ELEMENTS) do
    local t = S.Text(heads, 12, "text")
    t:SetPoint("LEFT", COL_X[k] + CELL / 2, 0)
    t:SetJustifyH("CENTER")
    t:SetText(label(e.id))
    t:ClearAllPoints()
    t:SetPoint("CENTER", heads, "LEFT", COL_X[k] + CELL / 2, 0)
    t:SetTextColor(color(C[e.id]))
  end

  local box = CreateFrame("Frame", nil, f)
  box:SetPoint("TOPLEFT", heads, "BOTTOMLEFT", 0, -4)
  box:SetPoint("TOPRIGHT", heads, "BOTTOMRIGHT", 0, -4)
  box:SetHeight(LIST_H + 8)
  S.Rounded(box, 6, C.well, C.bg2)
  local sf, content = S.Scroll(box)
  sf:SetPoint("TOPLEFT", 4, -4)
  sf:SetPoint("BOTTOMRIGHT", -12, 4)
  content:SetWidth(WIDTH - 2 * PAD - 16)
  f.content = content

  f.empty = S.Text(box, 13, "muted")
  f.empty:SetPoint("CENTER")
  f.empty:SetJustifyH("CENTER")
  f.empty:SetWidth(WIDTH - 80)
  f.empty:SetText(L["No shaman in your group. Join a group with shamans, or log in on a shaman."])

  -- Actions
  local actions = {
    { L["Auto-assign"], function() ns.AutoAssign() end, L["Picks totems for every shaman from their group's classes (melee or casters), without doubles in a group."], true },
    { L["Clear"], function() ns.ClearAssignments() end, L["Removes the assignments you are allowed to change."] },
    { L["Announce"], function() ns.Announce() end, L["Posts the assignments in the raid or party chat."] },
    { L["Sync"], function() ns.RequestSync(true) end, L["Asks the group's shamans for their totems and assignments."] },
  }
  local bw = (WIDTH - 2 * PAD - 3 * 8) / 4
  local prev
  for _, a in ipairs(actions) do
    local b = S.Button(f, a[1], bw, 26, a[2], a[4])
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -10) end
    b:HookScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(a[1], 1, 1, 1)
      GameTooltip:AddLine(a[3], nil, nil, nil, true)
      GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    prev = b
  end

  -- Totem bar settings ------------------------------------------------------------------
  local settings = S.Section(f, L["Totem bar"])
  settings:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -50)
  settings:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -50)
  if not ns.isShaman then settings.right:SetText(L["shamans only"]) end

  f.checks = {}
  local CHECKS = {
    { "shown", L["Show the totem bar"] },
    { "locked", L["Lock the bar"] },
    { "vertical", L["Vertical bar"] },
    { "timers", L["Time left under the totems"] },
    { "onlyGroup", L["Only in a group"] },
    { "dropAll", L["\"Drop all\" button"] },
    { "alertMissing", L["Glow when an assigned totem is missing"] },
    { "notify", L["Chat notice when my totems are changed"] },
  }
  local colW = (WIDTH - 2 * PAD) / 2
  for i, def in ipairs(CHECKS) do
    local c = S.Check(f, def[2])
    local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
    c:SetPoint("TOPLEFT", settings, "BOTTOMLEFT", 4 + col * colW, -10 - line * 28)
    c:FitLabel(colW - 40)
    c:SetScript("OnClick", function(self)
      ns.db.bar[def[1]] = self:GetChecked() and true or false
      ns.Refresh()
    end)
    f.checks[def[1]] = c
  end

  f.minimap = S.Check(f, L["Minimap button"])
  f.minimap:SetPoint("TOPLEFT", settings, "BOTTOMLEFT", 4, -10 - 4 * 28 - 6)
  f.minimap:FitLabel(colW - 40)
  f.minimap:SetScript("OnClick", function(self)
    ns.db.hideMinimap = not self:GetChecked() or nil
    ns.UpdateMinimapButton()
  end)

  f.test = S.Check(f, L["Test mode"])
  f.test:SetPoint("TOPLEFT", settings, "BOTTOMLEFT", 4, -10 - 5 * 28 - 6)
  f.test:FitLabel(colW - 40)
  f.test:SetScript("OnClick", function(self)
    self:SetChecked(ns.db.test and true or false) -- (changes only after the reload)
    ns.ToggleTestMode()
  end)
  f.test:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L["Test mode"], 1, 1, 1)
    GameTooltip:AddLine(L["See and use everything without being a shaman or in a raid: every totem known, pretend totems on the bar, pretend shamans in the list. Nothing is sent to the group."], nil, nil, nil, true)
    GameTooltip:Show()
  end)
  f.test:HookScript("OnLeave", function() GameTooltip:Hide() end)

  f.scale = S.Slider(f, colW - 40, 50, 200, L["Bar size (%)"], function(v)
    if ns.db.bar.scale ~= v then
      ns.db.bar.scale = v
      ns.RefreshBar()
    end
  end)
  f.scale:SetPoint("TOPLEFT", settings, "BOTTOMLEFT", colW + 4, -10 - 4 * 28 - 14)

  local reset = S.Button(f, L["Reset position"], 140, 22, function() ns.ResetBarPosition() end)
  reset:SetPoint("TOPRIGHT", settings, "BOTTOMRIGHT", 0, -10 - 5 * 28 - 14)

  local hint = S.Text(f, 11, "muted")
  hint:SetPoint("BOTTOMLEFT", PAD, 14)
  hint:SetPoint("RIGHT", reset, "LEFT", -10, 0)
  hint:SetText(L["Bar: left-click casts, right-click picks the totem. /tpf for the commands."])
  S.FitText(hint, WIDTH - 2 * PAD - 160, 11)

  -- live state (timers, totems down)
  local acc = 0
  f:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.5 then return end
    acc = 0
    ns.RefreshWindow()
  end)
  f:HookScript("OnShow", function()
    ns.UpdateRoster()
    ns.RefreshWindow()
  end)
  f:HookScript("OnHide", closeMenu)
  f:Hide()
  return f
end

function ns.ToggleWindow()
  frame = frame or create()
  if frame:IsShown() then S.Close(frame) else frame:Show() end
end

function ns.OpenWindow()
  frame = frame or create()
  if not frame:IsShown() then frame:Show() end
end
