-- Loads the whole addon against a stubbed WoW Forever API and drives the main flows.
-- Run from the project root under Lua 5.1.
local ADDON = "MiniSaveRest"
local now = 1000000

-- ---------------------------------------------------------------------------
-- WoW API stubs
-- ---------------------------------------------------------------------------
local eventFrames = {}

local function NewObject(kind)
  local o = { _kind = kind, _shown = kind ~= "popup", _scripts = {}, _events = {} }
  local methods = {
    SetScript = function(self, name, fn) self._scripts[name] = fn end,
    GetScript = function(self, name) return self._scripts[name] end,
    RegisterEvent = function(self, e) self._events[e] = true; eventFrames[self] = true end,
    RegisterUnitEvent = function(self, e) self._events[e] = true; eventFrames[self] = true end,
    UnregisterEvent = function(self, e) self._events[e] = nil end,
    Show = function(self)
      if not self._shown then
        self._shown = true
        if self._scripts.OnShow then self._scripts.OnShow(self) end
      end
    end,
    Hide = function(self)
      if self._shown then
        self._shown = false
        if self._scripts.OnHide then self._scripts.OnHide(self) end
      end
    end,
    SetShown = function(self, v) if v then self:Show() else self:Hide() end end,
    IsShown = function(self) return self._shown end,
    SetSize = function(self, w, h)
      self._w, self._h = w, h
      if self._scripts.OnSizeChanged then self._scripts.OnSizeChanged(self, w, h) end
    end,
    SetWidth = function(self, w) self._w = w end,
    GetWidth = function(self) return self._w end,
    GetFrameLevel = function() return 1 end,
    GetCenter = function() return 500, 300 end,
    GetEffectiveScale = function() return 1 end,
    GetHeight = function() return 768 end,
    GetPoint = function() return "CENTER", nil, "CENTER", 10, 20 end,
    SetPoint = function(self, ...) self._point = { ... } end,
    GetFont = function() return "Fonts\\FRIZQT__.TTF", 10, "" end,
    GetText = function(self) return self._text end,
    -- 6 px per character (UTF-8 aware)
    GetStringWidth = function(self)
      local _, n = (self._text or ""):gsub("[^\128-\191]", "")
      return n * 6
    end,
    SetText = function(self, t) self._text = t end,
    SetValue = function(self, v)
      self._value = v
      if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v) end
    end,
    SetMinMaxValues = function(self, a, b) self._min, self._max = a, b end,
    SetChecked = function(self, v) self._checked = v end,
    SetTexture = function(self, t) self._texture = t end,
    SetDesaturated = function(self, v) self._grey = v end,
    SetBackdropColor = function(self, r, g, b, a) self._bgAlpha = a end,
    EnableMouse = function(self, v) self._mouse = v end,
    GetChecked = function(self) return self._checked end,
    GetParent = function(self) return self._parent end,
    IsMouseOver = function() return false end,
    CreateFontString = function(self) local f = NewObject("fontstring"); f._parent = self; return f end,
    CreateTexture = function(self) local t = NewObject("texture"); t._parent = self; return t end,
  }
  return setmetatable(o, {
    __index = function(_, k)
      if methods[k] then return methods[k] end
      -- unknown widget methods (capitalised) are no-ops; plain fields are nil like in the game
      if type(k) == "string" and k:match("^%u") then return function() end end
      return nil
    end,
  })
end

local created = {}
function CreateFrame(frameType, name, parent, template)
  local kind = (name == "MiniSaveRestPopup") and "popup" or frameType
  local f = NewObject(kind)
  f._parent = parent
  f._template = template
  created[#created + 1] = f
  if name then _G[name] = f end
  return f
end

UIParent = NewObject("frame")
UIParent.GetWidth = function() return 1920 end
UIParent.GetHeight = function() return 1080 end
Minimap = NewObject("frame")
Minimap.GetWidth = function() return 140 end
Minimap.GetCenter = function() return 1800, 950 end
function GetCursorPosition() return 1800, 1100 end
GameTooltip = NewObject("tooltip")
GameTooltip.GetOwner = function(self) return self._owner end
GameTooltip.SetOwner = function(self, owner, anchor)
  self._owner, self._anchor, self._lines = owner, anchor, {}
end
GameTooltip.AddLine = function(self, text) self._lines[#self._lines + 1] = text end
GameTooltip.AddDoubleLine = function(self, left, right) self._lines[#self._lines + 1] = left .. "=" .. right end
GameTooltip.SetPoint = function(self, point, rel, relPoint) self._point = { point, rel, relPoint } end
GameTooltip.GetWidth = function() return 220 end
GameFontHighlightSmall = NewObject("font")
UISpecialFrames = {}
RAID_CLASS_COLORS = { HUNTER = { r = 0.67, g = 0.83, b = 0.45 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
SlashCmdList = {}
tinsert = table.insert
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
date = os.date

function GetLocale() return "koKR" end
-- Forever: realm names are hidden, UnitName returns first name and surname
function GetRealmName() return "" end
function RegionalUniqueNamesEnabled() return true end
Enum = { GameRule = { HardcoreRuleset = 1, RPRuleset = 2, PvPRuleset = 3 } }
C_GameRules = { IsGameRuleActive = function(rule) return rule == 3 end } -- PvP ruleset
function UnitName() return "추적자", "의문" end
UnitNameUnmodified = UnitName
function UnitClass() return "사냥꾼", "HUNTER" end
function UnitFactionGroup() return "Horde", "호드" end
local player = { level = 20, xp = 18623, maxXP = 23200, rest = 10440, resting = true, money = 1940 }
function UnitLevel() return player.level end
function UnitXP() return player.xp end
function UnitXPMax() return player.maxXP end
function GetXPExhaustion() return player.rest end
function IsResting() return player.resting end
function GetMoney() return player.money end
function GetTime() return now end
time = function() return now end

C_Timer = {
  NewTicker = function() return { Cancel = function() end } end,
  After = function() end,
}

-- Legacy tree: node 10 = Diplomat, node 11 = Well Rested (spell 1225478) at rank 3/5.
local legacyRank = 3
C_Traits = {
  GetConfigIDBySystemID = function(id) return id == 45 and 777 or nil end,
  GetConfigInfo = function() return { treeIDs = { 1 } } end,
  GetTreeNodes = function() return { 10, 11 } end,
  GetNodeInfo = function(_, nodeID)
    if nodeID == 10 then return { entryIDs = { 100 }, activeRank = 2, maxRanks = 5 } end
    -- currentRank includes a staged, uncommitted point; activeRank is the committed rank
    return { entryIDs = { 101 }, activeRank = legacyRank, currentRank = legacyRank + 1, maxRanks = 5 }
  end,
  GetEntryInfo = function(_, entryID) return { definitionID = entryID } end,
  GetDefinitionInfo = function(defID)
    return { spellID = defID == 100 and 1225485 or 1225478 }
  end,
}
-- spell names in another language: matching must work by spell ID
C_Spell = { GetSpellName = function(id) return id == 1225478 and "Bien reposé" or "Diplomate" end }
Settings = {
  RegisterCanvasLayoutCategory = function() return { GetID = function() return 42 end } end,
  RegisterAddOnCategory = function() end,
  OpenToCategory = function(id) Settings.opened = id end,
}

local function Fire(event, ...)
  for f in pairs(eventFrames) do
    if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
  end
end

-- ---------------------------------------------------------------------------
-- Load addon
-- ---------------------------------------------------------------------------
local ns = {}
for _, file in ipairs({ "Locale.lua", "Rest.lua", "Cooldowns.lua", "Core.lua", "UI.lua", "Options.lua" }) do
  local chunk = assert(loadfile(ADDON .. "/" .. file))
  chunk(ADDON, ns)
end

local failures, count = 0, 0
local function check(name, cond)
  count = count + 1
  if not cond then failures = failures + 1; print("FAIL: " .. name) end
end

-- Saved data written by version 1 in game: empty realm, first names only, and XP/money
-- zeroed by the logout snapshot. Plus an offline mage on the Hardcore ruleset.
MiniSaveRestDB = {
  version = 1,
  bar = { width = 304, height = 10 },
  chars = {
    [""] = {
      ["추적자"] = { realm = "", name = "추적자", class = "HUNTER", level = 20, xp = 0, maxXP = 0,
        restXP = 0, resting = false, money = 0, lastSeen = now - 100, wellRestedRank = 5 },
      ["용사"] = { realm = "", name = "용사", class = "WARRIOR", level = 11, xp = 0, maxXP = 0,
        restXP = 0, resting = false, money = 0, lastSeen = now - 100 },
    },
    Hardcore = {
      ["마도사 의문"] = { realm = "Hardcore", name = "마도사 의문", class = "MAGE", level = 30, xp = 100,
        maxXP = 50000, restXP = 0, resting = true, lastSeen = now - 16 * 3600, money = 5,
        wellRestedRank = 5, wellRestedMax = 5 },
      ["노장 의문"] = { realm = "Hardcore", name = "노장 의문", class = "MAGE", level = 60, xp = 0,
        maxXP = 0, restXP = 0, resting = false, lastSeen = now - 3600, money = 99, hidden = true },
    },
  },
}

Fire("ADDON_LOADED", ADDON)
check("db upgraded with new defaults", ns.db.version == 2 and ns.db.bar.ticks == 10
  and ns.db.bar.snap == true and ns.db.popupMode == "window")
check("old size kept", ns.db.bar.width == 304 and ns.db.bar.height == 10)

-- before entering the world nothing is saved (names and rules are not reliable yet)
Fire("PLAYER_XP_UPDATE")
check("nothing saved before entering world", ns.db.chars.PvP == nil)

-- a full-name entry from an earlier build already exists: the old copy must still be removed
ns.db.chars.PvP = { ["추적자 의문"] = { realm = "PvP", name = "추적자 의문", class = "HUNTER", level = 19 } }
Fire("PLAYER_ENTERING_WORLD")
local me = ns.db.chars.PvP and ns.db.chars.PvP["추적자 의문"]
check("full name under ruleset realm", me ~= nil and me.name == "추적자 의문" and me.realm == "PvP")
check("old first-name entry migrated", ns.db.chars[""]["추적자"] == nil)
check("other old entry left alone", ns.db.chars[""]["용사"] ~= nil)
check("snapshot values", me.level == 20 and me.xp == 18623 and me.restXP == 10440 and me.money == 1940)
check("rank read by spell id in any language", me.wellRestedRank == 3 and me.wellRestedMax == 5)
check("bar text without state, rested at the end",
  MiniSaveRestBar.text._text == "Lv20 · 18623 / 23200 (80.3%) · 휴식 45%")

-- logout: client reports zeros, only lastSeen may change
player.xp, player.maxXP, player.rest, player.money = 0, 0, nil, 0
player.resting = false
now = now + 50
Fire("PLAYER_LEAVING_WORLD")
Fire("PLAYER_MONEY")
Fire("PLAYER_UPDATE_RESTING")
check("leaving world keeps money and rest area", me.money == 1940 and me.resting == true)
Fire("PLAYER_LOGOUT")
check("logout keeps XP and money", me.xp == 18623 and me.maxXP == 23200 and me.money == 1940)
check("logout updates lastSeen", me.lastSeen == now)
-- back in the world, a zero XP read while loading is ignored too
Fire("PLAYER_ENTERING_WORLD")
Fire("PLAYER_XP_UPDATE")
check("zero maxXP read ignored", me.maxXP == 23200 and me.xp == 18623)
player.xp, player.maxXP, player.rest, player.money = 18623, 23200, 10440, 1940
player.resting = true
Fire("PLAYER_MONEY")

-- views
local mage = ns.db.chars.Hardcore["마도사 의문"]
local mv = ns.Core.GetView(mage)
local rate = 50000 * 0.05 * 1.2 / 28800 -- rank 5, in an inn
local expected = (now - mage.lastSeen) * rate -- 16h (+50s) => about 6000
check("offline estimate", math.abs(mv.restXP - expected) < 1e-6 and math.abs(expected - 6000) < 10 and mv.isRested)
check("offline time to full", math.abs(mv.timeToFull - (90000 - expected) / rate) < 1e-3)
local broken = ns.Core.GetView(ns.db.chars[""]["용사"])
check("level 11 with no XP data is not max level", not broken.isMax and broken.noData)
local old = ns.Core.GetView(ns.db.chars.Hardcore["노장 의문"])
check("level 60 is max level", old.isMax)
local pv = ns.Core.GetView(me)
check("player time to full while resting", pv.timeToFull and pv.timeToFull > 0)
player.resting = false
Fire("PLAYER_UPDATE_RESTING")
check("player not accumulating outside", ns.Core.GetView(me).timeToFull == nil)
player.resting = true
Fire("PLAYER_UPDATE_RESTING")

-- realms: current first, then the rest, empty realm last
local visible = ns.Core.SortedRealms(false)
check("current realm first", visible[1].realm == "PvP")
check("three realm groups", #visible == 3)
check("hidden list", #ns.Core.SortedRealms(true) == 1)

-- money text uses coin icons and drops leading zero coins
check("coins silver+copper", ns.UI.MoneyText(1940) ==
  "19|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 40|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t")
check("coins gold", ns.UI.MoneyText(120005):find("12|TInterface\\MoneyFrame\\UI-GoldIcon", 1, true) == 1)

-- popup in window mode, rows filled
ns.UI.hiddenExpanded = true
ns.UI.TogglePopup()
check("popup shown", MiniSaveRestPopup:IsShown())
check("hidden collapsed on open", ns.UI.hiddenExpanded == false)
check("window mode position", MiniSaveRestPopup._point and MiniSaveRestPopup._point[1] == "TOP"
  and MiniSaveRestPopup._point[5] == -120)

-- find the rows that were filled
local function RowFor(name)
  for _, f in ipairs(created) do
    local c = rawget(f, "char")
    if c and c.name == name and f:IsShown() then return f end
  end
end
check("faction saved on login", me.faction == "Horde")
local myRow = RowFor("추적자 의문")
check("faction icon before the name", myRow and myRow.faction:IsShown()
  and myRow.faction._texture == "Interface\\Icons\\INV_BannerPVP_01")
local brokenRow = RowFor("용사")
check("no icon until the character logs in", brokenRow and not brokenRow.faction:IsShown())
ns.db.chars.Hardcore["마도사 의문"].faction = "Alliance"
ns.UI.RefreshPopup()
check("alliance icon", RowFor("마도사 의문").faction._texture == "Interface\\Icons\\INV_BannerPVP_02")
check("no-data row says normal, not max level", brokenRow and brokenRow.state._text == "일반")
local mageRow = RowFor("마도사 의문")
check("full column shows time and date", mageRow and mageRow.full._text:find("%(%d%d/%d%d %d%d:%d%d%)") ~= nil)
ns.UI.hiddenExpanded = true
ns.UI.RefreshPopup()
local oldRow = RowFor("노장 의문")
check("max level row", oldRow and oldRow.state._text == "최대 레벨" and oldRow.full._text == "")

-- a full character shows Max
mage.restXP = 999999
ns.UI.RefreshPopup()
check("Max when full", RowFor("마도사 의문").full._text == "Max")

-- hide / unhide
ns.Core.SetHidden(mage, true)
check("mage hidden", mage.hidden == true and ns.Core.CountHidden() == 2)
ns.Core.SetHidden(mage, false)
check("mage visible again", mage.hidden == nil)

-- attached mode anchors to the bar
ns.UI.TogglePopup()
ns.db.popupMode = "attached"
ns.UI.TogglePopup()
check("attached mode anchors to bar", MiniSaveRestPopup._point[2] == MiniSaveRestBar)
ns.UI.TogglePopup()
ns.db.popupMode = "window"

-- new options have their defaults
check("display defaults", ns.db.showBar == true and ns.db.showMinimap == true
  and ns.db.hoverBar == false and ns.db.hoverMinimap == false
  and ns.db.alphaClick == 95 and ns.db.alphaHover == 85)

-- minimap button
local mm = MiniSaveRestMinimapButton
check("minimap button created and shown", mm ~= nil and mm:IsShown())
ns.db.showMinimap, ns.db.showBar = false, false
ns.UI.ApplyVisibility()
check("bar and minimap button can be hidden", not mm:IsShown() and not MiniSaveRestBar:IsShown())
ns.db.showMinimap, ns.db.showBar = true, true
ns.UI.ApplyVisibility()
check("shown again", mm:IsShown() and MiniSaveRestBar:IsShown())
mm._scripts.OnClick(mm, "LeftButton")
check("minimap click opens full list", MiniSaveRestPopup:IsShown() and ns.UI.mode == "full")
check("click opacity", math.abs(MiniSaveRestPopup._bgAlpha - 0.95) < 1e-9)
mm._scripts.OnClick(mm, "LeftButton")
check("second click closes", not MiniSaveRestPopup:IsShown())
Settings.opened = nil
mm._scripts.OnClick(mm, "RightButton")
check("right click opens options", Settings.opened == 42)

-- minimap button drag moves it around the minimap (cursor straight above => 90 degrees)
mm._scripts.OnDragStart(mm)
mm._scripts.OnUpdate(mm)
mm._scripts.OnDragStop(mm)
check("minimap drag angle", math.abs(ns.db.minimapAngle - 90) < 1e-6)

-- hover preview is off by default: hovering only shows a tooltip
MiniSaveRestBar._scripts.OnEnter(MiniSaveRestBar)
check("no preview by default", not MiniSaveRestPopup:IsShown())
MiniSaveRestBar._scripts.OnLeave(MiniSaveRestBar)

-- hover preview on the bar: no X buttons, no hidden section, no "full in" column
ns.db.hoverBar = true
mage.hidden = true
MiniSaveRestBar._scripts.OnEnter(MiniSaveRestBar)
check("bar hover shows preview", MiniSaveRestPopup:IsShown() and ns.UI.mode == "peek")
check("preview opacity", math.abs(MiniSaveRestPopup._bgAlpha - 0.85) < 1e-9)
check("preview ignores the mouse", MiniSaveRestPopup._mouse == false)
local anyRow = RowFor("추적자 의문")
check("preview row has no X and no full column", anyRow and not anyRow.button:IsShown() and not anyRow.full:IsShown())
check("preview leaves hidden characters out", RowFor("마도사 의문") == nil)
check("preview shows the current character beside it", GameTooltip:IsShown()
  and GameTooltip._owner == MiniSaveRestPopup
  and GameTooltip._lines[1] == "|TInterface\\Icons\\INV_BannerPVP_01:0:0:0:0:64:64:5:59:5:59|t 추적자 의문"
  and GameTooltip._point[1] == "TOPLEFT" and GameTooltip._point[3] == "TOPRIGHT")
MiniSaveRestBar._scripts.OnLeave(MiniSaveRestBar)
check("leaving hides preview", not MiniSaveRestPopup:IsShown())
check("leaving hides the character info", not GameTooltip:IsShown())

-- no room on the right: the character info goes to the left of the preview
MiniSaveRestPopup.GetRight = function() return 1800 end
MiniSaveRestBar._scripts.OnEnter(MiniSaveRestBar)
check("character info on the left near the screen edge", GameTooltip._point[1] == "TOPRIGHT"
  and GameTooltip._point[3] == "TOPLEFT")
MiniSaveRestBar._scripts.OnLeave(MiniSaveRestBar)
MiniSaveRestPopup.GetRight = nil

-- clicking while the preview shows turns it into the full list
MiniSaveRestBar._scripts.OnEnter(MiniSaveRestBar)
now = now + 1
MiniSaveRestBar._scripts.OnClick(MiniSaveRestBar)
check("click turns preview into full list", MiniSaveRestPopup:IsShown() and ns.UI.mode == "full")
check("full row has X and full column", anyRow.button:IsShown() and anyRow.full:IsShown())
MiniSaveRestBar._scripts.OnLeave(MiniSaveRestBar)
check("full list stays after leaving", MiniSaveRestPopup:IsShown())
ns.UI.TogglePopup(MiniSaveRestBar)
ns.db.hoverBar = false
mage.hidden = nil

-- hover preview on the minimap button
ns.db.hoverMinimap = true
mm._scripts.OnEnter(mm)
check("minimap hover shows preview", MiniSaveRestPopup:IsShown() and ns.UI.mode == "peek")
mm._scripts.OnLeave(mm)
check("minimap leave hides preview", not MiniSaveRestPopup:IsShown())
ns.db.hoverMinimap = false

-- addon compartment
MiniSaveRest_OnAddonCompartmentClick()
check("compartment opens list", MiniSaveRestPopup:IsShown())
MiniSaveRest_OnAddonCompartmentClick()

-- ticks: 10% => 9 lines, 5% => 19, none => 0
local function ShownTicks(g)
  local n = 0
  for _, t in ipairs(g.ticks) do
    if t.light:IsShown() and t.dark:IsShown() then n = n + 1 end
  end
  return n
end
local g = MiniSaveRestBar.gauge
g:SetSize(302, 8)
check("10% ticks", ShownTicks(g) == 9)
ns.db.bar.ticks = 5
ns.UI.ApplyTicks()
check("5% ticks", ShownTicks(g) == 19)
ns.db.bar.ticks = 0
ns.UI.ApplyTicks()
check("no ticks", ShownTicks(g) == 0)
ns.db.bar.ticks = 10

-- bar text cases
ns.db.bar.width = 150
ns.UI.ApplySize()
check("narrow bar keeps the percentages", MiniSaveRestBar.text._text == "80.3% · 휴식 45%")

-- middle width: level dropped first; the form stays while XP grows or rested XP goes away
ns.db.bar.width = 200
ns.UI.ApplySize()
check("level dropped first", MiniSaveRestBar.text._text == "18623 / 23200 (80.3%) · 휴식 45%")
player.xp = 100
Fire("PLAYER_XP_UPDATE")
check("same form with fewer digits", MiniSaveRestBar.text._text == "100 / 23200 (0.4%) · 휴식 45%")
player.rest = nil
Fire("UPDATE_EXHAUSTION")
check("same form without rested XP", MiniSaveRestBar.text._text == "100 / 23200 (0.4%)")
player.xp, player.rest = 18623, 10440
Fire("UPDATE_EXHAUSTION")

-- very narrow: the rested label goes before the rested value
ns.db.bar.width = 100
ns.UI.ApplySize()
check("rested label dropped before the value", MiniSaveRestBar.text._text == "80.3% (+45%)")
ns.db.bar.width = 250
player.rest = nil
Fire("UPDATE_EXHAUSTION")
check("no rested part without rested XP", MiniSaveRestBar.text._text == "Lv20 · 18623 / 23200 (80.3%)")
player.level, player.xp, player.maxXP = 60, 0, 0
Fire("PLAYER_XP_UPDATE")
check("max level text empty", MiniSaveRestBar.text._text == "")
check("max level gauge empty", MiniSaveRestBar.gauge.xp._value == 0)
-- at max level the preview comes alone, without the character info
ns.db.hoverBar = true
GameTooltip:Hide()
MiniSaveRestBar._scripts.OnEnter(MiniSaveRestBar)
check("max level preview has no character info", MiniSaveRestPopup:IsShown() and not GameTooltip:IsShown())
MiniSaveRestBar._scripts.OnLeave(MiniSaveRestBar)
ns.db.hoverBar = false

-- options: reset size, snap
SlashCmdList.MINISAVEREST("")
check("options opened", Settings.opened == 42)
ns.db.bar.width, ns.db.bar.height = 333, 33
ns.Options.Refresh()
ns.db.bar.snap = true
-- simulate a drag to 307: snaps to 305
for _, f in ipairs(created) do
  if f._kind == "Slider" and f._max == 600 then f:SetValue(307) end
end
check("snap to 5", ns.db.bar.width == 305)
ns.db.bar.snap = false
ns.Options.Refresh()
for _, f in ipairs(created) do
  if f._kind == "Slider" and f._max == 600 then f:SetValue(307) end
end
check("no snap", ns.db.bar.width == 307)
-- opacity sliders follow the same snap setting
ns.db.bar.snap = true
ns.Options.Refresh()
for _, f in ipairs(created) do
  if f._kind == "Slider" and f._max == 100 then f:SetValue(72) end
end
check("opacity snaps to 5", ns.db.alphaClick == 70 and ns.db.alphaHover == 70)
for _, f in ipairs(created) do
  if f._kind == "Button" and f._text == "크기 초기화" then f._scripts.OnClick(f) end
end
check("reset size button", ns.db.bar.width == 250 and ns.db.bar.height == 20)
ns.db.bar.point = { "TOP", "TOP", 1, 2 }
SlashCmdList.MINISAVEREST("reset")
check("position reset", ns.db.bar.point == nil)

-- drag then click must not toggle the popup
local bar = MiniSaveRestBar
local wasShown = MiniSaveRestPopup:IsShown()
bar._scripts.OnDragStart(bar)
bar._scripts.OnDragStop(bar)
bar._scripts.OnClick(bar)
check("click right after drag ignored", MiniSaveRestPopup:IsShown() == wasShown)
now = now + 1
bar._scripts.OnClick(bar)
check("normal click toggles", MiniSaveRestPopup:IsShown() ~= wasShown)

-- legacy dump prints without errors
local printed = {}
local realPrint = print
print = function(s) printed[#printed + 1] = s end
SlashCmdList.MINISAVEREST("legacy")
print = realPrint
check("legacy dump printed", #printed == 3 and printed[3]:find("rank = 3", 1, true) ~= nil)

-- cooldown probe (/msr cd)
local function Probe()
  local out = {}
  print = function(s) out[#out + 1] = s end
  local ok, err = pcall(SlashCmdList.MINISAVEREST, "cd")
  print = realPrint
  if not ok then print(err) end
  return ok, out
end
local function LineWith(out, text)
  for _, line in ipairs(out) do
    if line:find(text, 1, true) then return line end
  end
  return ""
end
local function Has(line, text) return line:find(text, 1, true) ~= nil end

check("probe survives missing game functions", (Probe()))

local SECRET = setmetatable({}, {
  __lt = function() error("secret compared") end,
  __sub = function() error("secret arithmetic") end,
})
function issecretvalue(v) return v == SECRET end
function IsPlayerSpell(id) return id == 18560 end
C_Spell.GetSpellCooldown = function(id)
  if id == 17187 then return { startTime = now - 3600, duration = 47 * 3600, isEnabled = true } end
  if id == 18560 then return { startTime = 0, duration = 0, isEnabled = true } end
  if id == 1317279 then return { startTime = SECRET, duration = SECRET, isEnabled = true } end
  if id == 17559 then error("boom") end
  return nil
end
C_TradeSkillUI = {
  GetRecipeInfo = function(id) return { learned = id == 17187 } end,
  GetRecipeCooldown = function(id) if id == 17187 then return 46 * 3600 end end,
}
C_Container = { GetItemCooldown = function() return now - 60, 120 * 60, 1 end }
C_Item = { GetItemCount = function(_, bank) return bank and 1 or 0 end }

local ok, out = Probe()
check("probe runs", ok)
check("probe covers 14 recipes, the shaker and a header", #out == 16)
local arcanite = LineWith(out, "17187")
check("probe: remaining time and end", Has(arcanite, "spell=46h00m")
  and Has(arcanite, date("%m/%d %H:%M", now + 46 * 3600)))
check("probe: recipe API and learned", Has(arcanite, "recipe=46h00m") and Has(arcanite, "learned=yes"))
local mooncloth = LineWith(out, "18560")
check("probe: no cooldown, known by spell", Has(mooncloth, "spell=no-cd") and Has(mooncloth, "known=yes")
  and Has(mooncloth, "learned=no") and Has(mooncloth, "recipe=nil"))
check("probe: secret values are not touched", Has(LineWith(out, "1317279"), "spell=secret"))
check("probe: API error is reported", Has(LineWith(out, "17559"), "spell=error(") and Has(LineWith(out, "17559"), "boom"))
local shakerLine = LineWith(out, "15846")
check("probe: shaker", Has(shakerLine, "item=1h59m") and Has(shakerLine, "bags=0") and Has(shakerLine, "bags+bank=1"))

-- a cooldown older than the PC's uptime: the client's start time wraps around 2^32 ms
check("wrapped start time", math.abs(
  ns.Cooldowns.Remaining(4294967.296 - 3600, 47 * 3600, 600) - (46 * 3600 - 600)) < 0.01)
check("finished cooldown is zero", ns.Cooldowns.Remaining(100, 50, 600) == 0)

-- ---------------------------------------------------------------------------
-- Profession cooldowns
-- ---------------------------------------------------------------------------
local known, cooling, shaker = {}, {}, { bags = 0, bank = 0, left = 0 }
function IsPlayerSpell(id) return known[id] == true end
C_Spell.GetSpellName = function(id) return "spell " .. id end
C_Spell.GetSpellCooldown = function(id)
  local left = cooling[id]
  if left == SECRET then return { startTime = SECRET, duration = SECRET } end
  if left == "nil" then return nil end
  if not left or left <= 0 then return { startTime = 0, duration = 0 } end
  if left < 60 then return { startTime = now, duration = left } end
  return { startTime = now - 100, duration = left + 100 }
end
C_Item.GetItemCount = function(_, bank) return shaker.bags + (bank and shaker.bank or 0) end
C_Item.GetItemNameByID = function() return "소금 정제기" end
C_Container.GetItemCooldown = function()
  if shaker.left <= 0 then return 0, 0, 1 end
  return now - 100, shaker.left + 100, 1
end
local HOUR = 3600
local Cooldowns = ns.Cooldowns
me.cooldowns = nil

-- reading
Cooldowns.Update(me, true)
check("nothing tracked without recipes", #Cooldowns.List(me) == 0)
cooling[17187], cooling[17560] = 39 * HOUR, 39 * HOUR
Cooldowns.Update(me, true)
check("shared cooldown of an unknown transmute is ignored", #Cooldowns.List(me) == 0)
known[25146], known[11479] = true, true
Cooldowns.Update(me, true)
check("short transmutes alone are not tracked", #Cooldowns.List(me) == 0)
known[17187], known[17560] = true, true
check("update reports a change", Cooldowns.Update(me, true) == true)
check("update reports no change", Cooldowns.Update(me, true) == false)
local list = Cooldowns.List(me)
check("transmutes are one entry named after the best one", #list == 1 and list[1].name == "spell 17187"
  and list[1].left == 39 * HOUR)
known[17187] = nil
Cooldowns.Update(me, true)
check("falls back to the transmute that is known", Cooldowns.List(me)[1].name == "spell 17560")
known[17187] = true

-- time passes while offline, down to ready
now = now + 38 * HOUR
check("time passes offline", Cooldowns.List(me)[1].left == 1 * HOUR)
now = now + 2 * HOUR
check("ready after the end", Cooldowns.List(me)[1].left == 0)

-- unreadable or early values never replace good ones
cooling[17187] = 10 * HOUR
Cooldowns.Update(me, true)
cooling[17187] = SECRET
Cooldowns.Update(me, true)
check("secret value keeps the saved one", Cooldowns.List(me)[1].left == 10 * HOUR)
cooling[17187] = "nil"
Cooldowns.Update(me, true)
check("missing value keeps the saved one", Cooldowns.List(me)[1].left == 10 * HOUR)
cooling[17187] = 0
Cooldowns.Update(me, false)
check("zero right after login is not trusted", Cooldowns.List(me)[1].left == 10 * HOUR)
known[17187], known[17560] = nil, nil
Cooldowns.Update(me, false)
check("unknown recipe right after login is not trusted", #Cooldowns.List(me) == 1)
known[17187] = true
Cooldowns.Update(me, true)
check("zero later means ready", Cooldowns.List(me)[1].left == 0)
cooling[17187] = 1.5
Cooldowns.Update(me, true)
check("global cooldown is not a profession cooldown", Cooldowns.List(me)[1].left == 0)
known[17187] = nil
Cooldowns.Update(me, true)
check("dropped profession is removed", #Cooldowns.List(me) == 0)

-- "cannot tell" is not "does not know"
known[17187], cooling[17187] = true, 20 * HOUR
Cooldowns.Update(me, true)
local readKnown = IsPlayerSpell
function IsPlayerSpell() return SECRET end
Cooldowns.Update(me, true)
check("secret recipe check keeps the entry", #Cooldowns.List(me) == 1)
function IsPlayerSpell() error("boom") end
Cooldowns.Update(me, true)
check("failing recipe check keeps the entry", #Cooldowns.List(me) == 1)
IsPlayerSpell = readKnown
known[17187] = nil
Cooldowns.Update(me, true)

-- salt shaker
shaker.bank, shaker.left = 1, 71 * HOUR
Cooldowns.Update(me, true)
check("shaker in the bank", #Cooldowns.List(me) == 1 and Cooldowns.List(me)[1].name == "소금 정제기"
  and Cooldowns.List(me)[1].left == 71 * HOUR)
shaker.left = 0
Cooldowns.Update(me, true)
check("no cooldown reported for a banked shaker is not believed", Cooldowns.List(me)[1].left == 71 * HOUR)
local readCount = C_Item.GetItemCount
shaker.bank = 0
C_Item.GetItemCount = function() return SECRET end
now = now + 72 * HOUR
Cooldowns.Update(me, true)
check("secret item count keeps the entry", #Cooldowns.List(me) == 1)
C_Item.GetItemCount = readCount
now = now - 72 * HOUR
Cooldowns.Update(me, true)
check("shaker gone but still cooling down", Cooldowns.List(me)[1].left == 71 * HOUR)
now = now + 72 * HOUR
Cooldowns.Update(me, true)
check("shaker gone and cooled down", #Cooldowns.List(me) == 0)

-- time left in the list: two units, like the details
check("days and hours", ns.UI.CooldownText(38 * HOUR + 59 * 60) == "1일 14시간")
check("hours only from two hours", ns.UI.CooldownText(5 * HOUR + 20 * 60) == "5시간"
  and ns.UI.CooldownText(2 * HOUR) == "2시간")
check("minutes below two hours", ns.UI.CooldownText(2 * HOUR - 1) == "1시간 59분")
check("minutes below an hour", ns.UI.CooldownText(59 * 60 + 59) == "59분")
check("under a minute", ns.UI.CooldownText(5) == "1분 이하" and ns.UI.CooldownText(60) == "1분")

-- list: no column while nobody has a cooldown
player.level = 20
Fire("PLAYER_MONEY")
if MiniSaveRestPopup:IsShown() then MiniSaveRestPopup:Hide() end
ns.UI.TogglePopup()
local plainWidth = MiniSaveRestPopup:GetWidth()
local row = RowFor("추적자 의문")
local goldX = row.gold._point[4]
check("no icons without cooldowns", not (row.cds[1] and row.cds[1].icon:IsShown()))

-- two professions: one cooling down, one ready
known[17187], known[18560] = true, true
cooling[17187], cooling[18560] = 47 * HOUR, 0
Cooldowns.Update(me, true)
ns.UI.RefreshPopup()
row = RowFor("추적자 의문")
check("icons shown", row.cds[1].icon:IsShown() and row.cds[2].icon:IsShown())
check("cooling down: grey icon and time", row.cds[1].text._text == "1일 23시간" and row.cds[1].icon._grey == true)
check("ready: plain icon without text", row.cds[2].text._text == "" and row.cds[2].icon._grey == false)
local wide = MiniSaveRestPopup:GetWidth() - plainWidth
check("window grows by the column", wide > 0 and wide <= 190)
check("gold moves by the same amount", row.gold._point[4] - goldX == wide)
local otherIcon = RowFor("용사").cds[1]
check("other rows have no icons", not (otherIcon and otherIcon.icon:IsShown()))

-- details
row._scripts.OnEnter(row)
local tip = table.concat(GameTooltip._lines, "\n")
check("tooltip: time and date", tip:find("spell 17187=1일 23시간 (" .. date("%m/%d %H:%M", now + 47 * HOUR) .. ")", 1, true) ~= nil)
check("tooltip: ready", tip:find("spell 18560=사용 가능", 1, true) ~= nil)
local savedEnd = me.cooldowns.transmute.ends
me.cooldowns.transmute.ends = now + 30
row._scripts.OnEnter(row)
check("tooltip: under a minute", table.concat(GameTooltip._lines, "\n"):find("spell 17187=1분 이하", 1, true) ~= nil)
me.cooldowns.transmute.ends = savedEnd
MiniSaveRestPopup:Hide()

-- preview has the column too
ns.db.hoverBar = true
bar._scripts.OnEnter(bar)
check("preview shows the icons", ns.UI.mode == "peek" and RowFor("추적자 의문").cds[1].icon:IsShown())
bar._scripts.OnLeave(bar)
ns.db.hoverBar = false

-- a hidden character's cooldown only counts while the hidden list is open
me.hidden = true
ns.UI.TogglePopup()
check("collapsed hidden character adds no column", MiniSaveRestPopup:GetWidth() == plainWidth)
ns.UI.hiddenExpanded = true
ns.UI.RefreshPopup()
check("expanded hidden character adds the column", MiniSaveRestPopup:GetWidth() == plainWidth + wide)
me.hidden = nil
ns.UI.TogglePopup()

-- when the game is read: after a loading screen has settled, after casts and after combat
local timers = {}
C_Timer.After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end
local function RunTimers()
  local due = timers
  timers = {}
  for _, t in ipairs(due) do t.fn() end
end
Fire("PLAYER_ENTERING_WORLD")
RunTimers()
cooling[18560] = 95 * HOUR
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 18560)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", 18560)
check("casts in a row are read once", #timers == 1)
RunTimers()
check("crafting updates the cooldown", Cooldowns.List(me)[2].left == 95 * HOUR)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-3", 18560)
check("a later cast is read again", #timers == 1)
Fire("PLAYER_LEAVING_WORLD")
cooling[18560] = 0
RunTimers()
check("nothing is read while leaving the world", Cooldowns.List(me)[2].left == 95 * HOUR)

-- a teleport: the read scheduled by the cast fires right after the loading screen
Fire("PLAYER_ENTERING_WORLD")
RunTimers()
cooling[18560] = 95 * HOUR
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-4", 18560)
RunTimers()
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "teleport", 3567)
Fire("PLAYER_LEAVING_WORLD")
known[17187] = nil
Fire("PLAYER_ENTERING_WORLD")
check("a loading screen never removes a cooldown", #Cooldowns.List(me) == 2)
for i = #timers, 1, -1 do
  if timers[i].delay < 1 then table.remove(timers, i).fn() end
end
check("nor does a read right after it", #Cooldowns.List(me) == 2)
RunTimers()
check("once settled, a dropped recipe is removed", #Cooldowns.List(me) == 1)

-- combat can hide the values: read again when it ends
Fire("PLAYER_REGEN_ENABLED")
check("read again after combat", #timers == 1)
RunTimers()

-- tooltips do not error
bar._scripts.OnEnter(bar)

print(string.format("%d/%d passed", count - failures, count))
if failures > 0 then os.exit(1) end
