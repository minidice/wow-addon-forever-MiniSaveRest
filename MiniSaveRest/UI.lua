-- Main XP bar, minimap button and the character list popup.
local _, ns = ...

local UI = {}
ns.UI = UI

local Core = ns.Core
local L = ns.L

local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ICON = "Interface\\Icons\\Spell_Nature_Sleep"
local COLOR_RESTED = { 0.00, 0.39, 0.88 }
local COLOR_NORMAL = { 0.58, 0.00, 0.55 }
local COLOR_OVERLAY = { 0.25, 0.55, 1.00, 0.45 }
local COLOR_FULL = { 0.40, 1.00, 0.40 }
local COLOR_REST_TEXT = { 0.45, 0.70, 1.00 }
local COLOR_DIM = { 0.55, 0.55, 0.55 }
local DEFAULT_POINT = { "CENTER", "CENTER", 0, -180 }
local DEFAULT_POPUP_POINT = { "TOP", "TOP", 0, -120 }
local MAX_TEXT = "Max"

-- Faction banners (the same icons other Forever addons use)
local FACTION_ICON = {
  Alliance = "Interface\\Icons\\INV_BannerPVP_02",
  Horde = "Interface\\Icons\\INV_BannerPVP_01",
}
local FACTION_ICON_SIZE = 14

local GOLD_ICON = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER_ICON = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COPPER_ICON = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"

local ROW_HEIGHT = 20
local HEADER_HEIGHT = 22
local TOP_INSET = 50
local BOTTOM_INSET = 12
local MAX_CONTENT_HEIGHT = 420

-- Column layout inside a row: x offset and width.
-- The XP column fits the longest level-59 value, e.g. "209799/209800 (100.0%)".
local COL = {
  name = { 6, 140 },
  level = { 150, 30 },
  state = { 184, 64 },
  gauge = { 252, 110 },
  xp = { 368, 165 },
  rest = { 537, 46 },
  full = { 593, 146 },
  gold = { 743, 112 },
  button = { 859, 18 },
}
-- The mouse-over preview has no "full in" column and no hide buttons: gold moves left.
local PEEK_GOLD_X = COL.full[1]
-- Profession cooldowns sit left of the gold, as wide as the character with the most of them
-- needs. Without any the column does not exist. Everything right of it moves by its width.
local CD_SLOT_WIDTH = 88 -- icon and the longest time, e.g. "1d 23h"
local CD_ICON_SIZE = 14
local CD_MIN_WIDTH = 70 -- room for the column title
local cdWidth = 0
local CONTENT_WIDTH = { full = COL.button[1] + COL.button[2] + 2, peek = PEEK_GOLD_X + COL.gold[2] + 4 }
local SIDE = 38 -- left inset + scrollbar space

local function ContentWidth() return CONTENT_WIDTH[UI.mode] + cdWidth end
local function CooldownX() return UI.mode == "peek" and PEEK_GOLD_X or COL.gold[1] end
local function GoldX() return CooldownX() + cdWidth end

local bar, popup, content, toggle, minimapButton
local rows, headers, titles = {}, {}, {}

UI.mode = "full" -- "full" (opened by a click) or "peek" (mouse-over preview)

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function ClassColor(classFile)
  if classFile and C_ClassColor and C_ClassColor.GetClassColor then
    local c = C_ClassColor.GetClassColor(classFile)
    if c then return c.r, c.g, c.b end
  end
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if c then return c.r, c.g, c.b end
  return 1, 1, 1
end

-- "12[g] 5[s] 30[c]" with the game's coin icons; leading zero coins are left out.
local function MoneyText(money)
  money = math.floor(money or 0)
  local gold = math.floor(money / 10000)
  local silver = math.floor(money / 100) % 100
  local copper = money % 100
  local parts = {}
  if gold > 0 then
    parts[#parts + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(gold) or tostring(gold)) .. GOLD_ICON
  end
  if gold > 0 or silver > 0 then parts[#parts + 1] = silver .. SILVER_ICON end
  parts[#parts + 1] = copper .. COPPER_ICON
  return table.concat(parts, " ")
end
UI.MoneyText = MoneyText

local function Duration(seconds)
  seconds = math.max(0, math.floor(seconds or 0))
  local d = math.floor(seconds / 86400)
  local h = math.floor(seconds / 3600) % 24
  local m = math.floor(seconds / 60) % 60
  if d > 0 then return string.format(L.day, d, h) end
  if h > 0 then return string.format(L.hour, h, m) end
  return string.format(L.minute, m)
end

-- Cooldown time left in the list: "1d 14h", "5h", "1h 20m", "40m", "under 1m". Minutes only
-- below two hours.
function UI.CooldownText(seconds)
  if seconds < 60 then return L.underMinute end
  if seconds >= 2 * 3600 and seconds < 86400 then
    return string.format(L.hourOnly, math.floor(seconds / 3600))
  end
  return Duration(seconds)
end

-- "2d 5h (12/01 14:30)": time left and the moment it ends
local function TimeLeftText(seconds)
  return string.format("%s (%s)", Duration(seconds), date("%m/%d %H:%M", time() + seconds))
end

-- "2d 5h (12/01 14:30)", "Max", or "-" when rested XP is not growing.
local function FullText(v)
  if v.isMax or v.noData then return "" end
  if v.isFull or v.timeToFull == 0 then return MAX_TEXT end
  if not v.timeToFull then return "-" end
  return TimeLeftText(v.timeToFull)
end

local function SetFontSize(fs, size)
  local font = GameFontHighlightSmall:GetFont()
  fs:SetFont(font, size, "OUTLINE")
end

local function NewText(parent, layer, template, justify)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

-- ---------------------------------------------------------------------------
-- Gauge: XP bar, rested overlay behind it, divider lines on top
-- ---------------------------------------------------------------------------

local gauges = {}

-- Each divider is a light line with a dark line beside it, so it shows on the
-- dark empty part and on the filled part alike.
local function LayoutTicks(g, width)
  width = width or g:GetWidth()
  local step = ns.db.bar.ticks or 0
  local count = (step > 0 and width and width > 0) and (100 / step - 1) or 0
  for i = 1, count do
    local t = g.ticks[i]
    if not t then
      t = {
        light = g.tickLayer:CreateTexture(nil, "OVERLAY"),
        dark = g.tickLayer:CreateTexture(nil, "OVERLAY"),
      }
      t.light:SetWidth(1)
      t.dark:SetWidth(1)
      g.ticks[i] = t
    end
    local x = math.floor(width * i * step / 100 + 0.5)
    local major = (i * step) % 50 == 0 -- the middle line is a little stronger
    -- snap to whole screen pixels so the lines stay crisp at any UI scale
    local Set = (PixelUtil and PixelUtil.SetPoint) and function(tex, p, rel, rp, ox, oy)
      PixelUtil.SetPoint(tex, p, rel, rp, ox, oy)
    end or function(tex, p, rel, rp, ox, oy) tex:SetPoint(p, rel, rp, ox, oy) end
    if PixelUtil and PixelUtil.SetWidth then
      PixelUtil.SetWidth(t.light, 1)
      PixelUtil.SetWidth(t.dark, 1)
    end
    t.light:ClearAllPoints()
    Set(t.light, "TOPLEFT", g, "TOPLEFT", x, 0)
    Set(t.light, "BOTTOMLEFT", g, "BOTTOMLEFT", x, 0)
    t.light:SetColorTexture(0.80, 0.80, 0.80, major and 0.50 or 0.30)
    t.dark:ClearAllPoints()
    Set(t.dark, "TOPLEFT", t.light, "TOPRIGHT", 0, 0)
    Set(t.dark, "BOTTOMLEFT", t.light, "BOTTOMRIGHT", 0, 0)
    t.dark:SetColorTexture(0, 0, 0, major and 0.80 or 0.60)
    t.light:Show()
    t.dark:Show()
  end
  for i = count + 1, #g.ticks do
    g.ticks[i].light:Hide()
    g.ticks[i].dark:Hide()
  end
end

local function NewGauge(parent)
  local g = CreateFrame("Frame", nil, parent)
  g.bg = g:CreateTexture(nil, "BACKGROUND")
  g.bg:SetAllPoints()
  g.bg:SetColorTexture(0, 0, 0, 0.55)

  g.rest = CreateFrame("StatusBar", nil, g)
  g.rest:SetAllPoints()
  g.rest:SetStatusBarTexture(BAR_TEXTURE)
  g.rest:SetStatusBarColor(COLOR_OVERLAY[1], COLOR_OVERLAY[2], COLOR_OVERLAY[3], COLOR_OVERLAY[4])

  g.xp = CreateFrame("StatusBar", nil, g)
  g.xp:SetAllPoints()
  g.xp:SetStatusBarTexture(BAR_TEXTURE)
  g.xp:SetFrameLevel(g.rest:GetFrameLevel() + 1)

  g.tickLayer = CreateFrame("Frame", nil, g)
  g.tickLayer:SetAllPoints()
  g.tickLayer:SetFrameLevel(g.rest:GetFrameLevel() + 2)
  g.ticks = {}

  g:SetScript("OnSizeChanged", function(self, width) LayoutTicks(self, width) end)
  gauges[#gauges + 1] = g
  return g
end

function UI.ApplyTicks()
  for _, g in ipairs(gauges) do LayoutTicks(g) end
  if bar then LayoutTicks(bar.gauge, ns.db.bar.width - 2) end
end

local function FillGauge(g, v)
  if v.isMax or v.noData then
    g.xp:SetMinMaxValues(0, 1)
    g.xp:SetValue(0)
    g.rest:SetMinMaxValues(0, 1)
    g.rest:SetValue(0)
    return
  end
  local color = v.isRested and COLOR_RESTED or COLOR_NORMAL
  g.xp:SetStatusBarColor(color[1], color[2], color[3])
  g.xp:SetMinMaxValues(0, v.maxXP)
  g.xp:SetValue(v.xp)
  g.rest:SetMinMaxValues(0, v.maxXP)
  g.rest:SetValue(math.min(v.maxXP, v.xp + v.restXP))
end

-- ---------------------------------------------------------------------------
-- Tooltip
-- ---------------------------------------------------------------------------

local function RankText(c)
  if c.wellRestedRank == nil then return L.unknown end
  local maxRanks = c.wellRestedMax or 5
  return string.format("%d/%d (+%d%%)", c.wellRestedRank, maxRanks,
    math.floor(ns.Rest.Bonus(c.wellRestedRank) * 100 + 0.5))
end

local function ShowCharTooltip(owner, c, anchor)
  if not c then return end
  local v = Core.GetView(c)
  local label = { 1, 0.82, 0 }
  local function Line(left, right)
    GameTooltip:AddDoubleLine(left, right, label[1], label[2], label[3], 1, 1, 1)
  end
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  local icon = FACTION_ICON[c.faction]
  local title = icon and string.format("|T%s:0:0:0:0:64:64:5:59:5:59|t %s", icon, c.name or "?") or (c.name or "?")
  GameTooltip:AddLine(title, ClassColor(c.class))
  if v.isMax then
    GameTooltip:AddLine(L.maxLevel, COLOR_DIM[1], COLOR_DIM[2], COLOR_DIM[3])
  elseif not v.noData then
    Line(L.xp, string.format("%d / %d (%.1f%%)", v.xp, v.maxXP, v.xpPct))
    Line(L.restXP, string.format("%d (%.0f%%)", v.restXP, v.restPct))
    Line(L.restCap, string.format("%d (%.0f%%)", v.cap, v.cap / v.maxXP * 100))
    Line(L.timeToFull, v.timeToFull and FullText(v) or L.notAccumulating)
    if not v.isPlayer then
      Line(L.logoutPlace, c.resting and L.restArea or L.outside)
    end
  end
  Line(L.wellRested, RankText(c))
  for _, cd in ipairs(ns.Cooldowns.List(c)) do
    if cd.left > 0 then
      Line(cd.name, cd.left < 60 and L.underMinute or TimeLeftText(cd.left))
    else
      GameTooltip:AddDoubleLine(cd.name, L.cdReady, label[1], label[2], label[3],
        COLOR_FULL[1], COLOR_FULL[2], COLOR_FULL[3])
    end
  end
  if not v.isPlayer and c.lastSeen then
    Line(L.lastSeen, string.format(L.ago, Duration(time() - c.lastSeen)))
    if not v.isMax then GameTooltip:AddLine(L.estimated, 0.6, 0.6, 0.6, true) end
  end
  GameTooltip:Show()
end

-- ---------------------------------------------------------------------------
-- Main bar
-- ---------------------------------------------------------------------------

local function SaveBarPosition()
  local point, _, relPoint, x, y = bar:GetPoint(1)
  ns.db.bar.point = { point, relPoint, x, y }
end

local function PlaceBar()
  local p = ns.db.bar.point or DEFAULT_POINT
  bar:ClearAllPoints()
  bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

function UI.ApplySize()
  if not bar then return end
  local w, h = ns.db.bar.width, ns.db.bar.height
  bar:SetSize(w, h)
  local size = math.max(8, math.min(16, math.floor(h * 0.55)))
  SetFontSize(bar.text, size)
  SetFontSize(bar.measure, size)
  LayoutTicks(bar.gauge, w - 2)
  if UI.ready then UI.UpdateBar() end -- text depends on the width
end

function UI.ResetPosition()
  ns.db.bar.point = nil
  if bar then PlaceBar() end
end

-- 7461 -> "7.5k", 123200 -> "123.2k"
local function ShortNumber(n)
  if n >= 1000 then return string.format("%.1fk", n / 1000) end
  return tostring(math.floor(n))
end

-- Bar text from the most to the least detailed. Parts are dropped in order of importance
-- (least important first): level, then exact XP values, then the "Rested" label.
-- restPct = nil leaves the rested part out.
local function BarVariants(level, xp, maxXP, xpPct, restPct)
  local rest = restPct and string.format(" · %s %.0f%%", L.restedShort, restPct) or ""
  local restShort = restPct and string.format(" (+%.0f%%)", restPct) or ""
  local pct = string.format("%.1f%%", xpPct)
  return {
    string.format("Lv%d · %d / %d (%s)", level, xp, maxXP, pct) .. rest,
    string.format("%d / %d (%s)", xp, maxXP, pct) .. rest,
    string.format("%s / %s (%s)", ShortNumber(xp), ShortNumber(maxXP), pct) .. rest,
    pct .. rest,
    pct .. restShort,
    pct,
  }
end

local function TextWidth(text)
  bar.measure:SetText(text)
  return bar.measure:GetStringWidth() or 0
end

-- Picks the most detailed form whose LONGEST possible text at this level fits the bar
-- (full XP, 100.0%, rested at its cap). The form therefore stays the same while XP grows
-- or rested XP comes and goes, and only changes on level-up or when the bar is resized.
local function PickVariant(v)
  local available = ns.db.bar.width - 8
  local worst = BarVariants(v.level, v.maxXP, v.maxXP, 100, v.cap / v.maxXP * 100)
  for i = 1, #worst - 1 do
    if TextWidth(worst[i]) <= available then return i end
  end
  return #worst
end

-- Bar text: "Lv20 · 18623 / 23200 (80.3%) · Rested 45%" (the rested part only when there is rested XP).
function UI.BarText(v)
  if v.isMax then return "" end
  if v.noData then return string.format("Lv%d", v.level) end
  local index = PickVariant(v)
  return BarVariants(v.level, v.xp, v.maxXP, v.xpPct, v.restXP > 0 and v.restPct or nil)[index]
end

function UI.UpdateBar()
  if not bar then return end
  local c = Core.PlayerEntry()
  if not c then return end
  local v = Core.GetView(c)
  FillGauge(bar.gauge, v)
  bar.text:SetText(UI.BarText(v))
end

local function ShowHint(owner)
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L.hintClick, 0.6, 0.8, 1)
  if owner == minimapButton then GameTooltip:AddLine(L.hintRightClick, 0.6, 0.8, 1) end
  GameTooltip:AddLine(L.hintDrag, 0.6, 0.8, 1)
  GameTooltip:Show()
end

local function CreateBar()
  bar = CreateFrame("Button", "MiniSaveRestBar", UIParent, "BackdropTemplate")
  bar:SetFrameStrata("MEDIUM")
  bar:SetClampedToScreen(true)
  bar:SetMovable(true)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:RegisterForClicks("LeftButtonUp")
  bar:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  bar:SetBackdropColor(0, 0, 0, 0.5)
  bar:SetBackdropBorderColor(0, 0, 0, 1)

  bar.gauge = NewGauge(bar)
  bar.gauge:SetPoint("TOPLEFT", 1, -1)
  bar.gauge:SetPoint("BOTTOMRIGHT", -1, 1)

  -- text sits above the divider lines
  bar.textLayer = CreateFrame("Frame", nil, bar)
  bar.textLayer:SetAllPoints(bar.gauge)
  bar.textLayer:SetFrameLevel(bar.gauge.tickLayer:GetFrameLevel() + 1)
  bar.text = NewText(bar.textLayer, "OVERLAY", "GameFontHighlightSmall", "CENTER")
  bar.text:SetPoint("LEFT", 2, 0)
  bar.text:SetPoint("RIGHT", -2, 0)
  -- invisible copy of the text used to measure how wide a candidate text would be
  bar.measure = NewText(bar.textLayer, "OVERLAY", "GameFontHighlightSmall", "LEFT")
  bar.measure:SetPoint("LEFT", bar, "LEFT", 0, 0)
  bar.measure:SetAlpha(0)

  bar:SetScript("OnDragStart", function(self)
    self.dragging = true
    GameTooltip:Hide()
    UI.HidePeek()
    self:StartMoving()
  end)
  bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self:SetUserPlaced(false) -- the addon saves the position itself
    self.dragging = false
    self.dragEnd = GetTime()
    SaveBarPosition()
  end)
  bar:SetScript("OnClick", function(self)
    if self.dragging or (self.dragEnd and GetTime() - self.dragEnd < 0.3) then return end
    UI.TogglePopup(self)
  end)
  bar:SetScript("OnEnter", function(self)
    local c = Core.PlayerEntry()
    if self.dragging or not c then return end
    if ns.db.hoverBar and not popup:IsShown() then
      UI.ShowPeek(self)
    else
      ShowCharTooltip(self, c)
      ShowHint(self)
    end
  end)
  bar:SetScript("OnLeave", function()
    GameTooltip:Hide()
    UI.HidePeek()
  end)

  PlaceBar()
  UI.ApplySize()
end

-- ---------------------------------------------------------------------------
-- Minimap button
-- ---------------------------------------------------------------------------

local function PlaceMinimapButton()
  local angle = math.rad(ns.db.minimapAngle or 225)
  local w = (Minimap:GetWidth() or 0) > 0 and Minimap:GetWidth() or 140
  local h = (Minimap:GetHeight() or 0) > 0 and Minimap:GetHeight() or w
  local rx, ry = w / 2 + 5, h / 2 + 5
  local x, y = math.cos(angle), math.sin(angle)
  local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
  if shape == "SQUARE" then
    -- square minimap: push out along the diagonal, then clamp to the edge
    local diag = math.sqrt(2)
    x = math.max(-1, math.min(1, x * diag))
    y = math.max(-1, math.min(1, y * diag))
  end
  minimapButton:ClearAllPoints()
  minimapButton:SetPoint("CENTER", Minimap, "CENTER", x * rx, y * ry)
end

function UI.ResetMinimap()
  ns.db.minimapAngle = Core.DEFAULTS.minimapAngle
  if minimapButton then PlaceMinimapButton() end
end

local function CreateMinimapButton()
  if not Minimap then return end
  local b = CreateFrame("Button", "MiniSaveRestMinimapButton", Minimap)
  minimapButton = b
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  -- same layout as LibDBIcon (modern clients with the addon compartment use the centred variant)
  local modern = AddonCompartmentFrame ~= nil
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT")
  if modern then
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    border:SetSize(50, 50)
  else
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    border:SetSize(53, 53)
  end

  b:SetScript("OnDragStart", function(self)
    self.dragging = true
    GameTooltip:Hide()
    UI.HidePeek()
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local px, py = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      ns.db.minimapAngle = math.deg(math.atan2(py / scale - my, px / scale - mx))
      PlaceMinimapButton()
    end)
  end)
  b:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    self.dragging = false
    self.dragEnd = GetTime()
  end)
  b:SetScript("OnClick", function(self, button)
    if self.dragging or (self.dragEnd and GetTime() - self.dragEnd < 0.3) then return end
    if button == "RightButton" then
      UI.HidePeek()
      if popup:IsShown() then popup:Hide() end
      if ns.Options then ns.Options.Open() end
    else
      UI.TogglePopup(self)
    end
  end)
  b:SetScript("OnEnter", function(self)
    if self.dragging then return end
    if ns.db.hoverMinimap and not popup:IsShown() then
      UI.ShowPeek(self)
    else
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine(L.title, 1, 0.82, 0)
      ShowHint(self)
    end
  end)
  b:SetScript("OnLeave", function()
    GameTooltip:Hide()
    UI.HidePeek()
  end)

  PlaceMinimapButton()
end

function UI.ApplyVisibility()
  if bar then bar:SetShown(ns.db.showBar) end
  if minimapButton then minimapButton:SetShown(ns.db.showMinimap) end
end

-- ---------------------------------------------------------------------------
-- Popup rows
-- ---------------------------------------------------------------------------

local function ColumnText(row, key, justify)
  local col = COL[key]
  local fs = NewText(row, "OVERLAY", "GameFontHighlightSmall", justify)
  fs:SetPoint("LEFT", row, "LEFT", col[1], 0)
  fs:SetWidth(col[2])
  return fs
end

local function CreateRow()
  local row = CreateFrame("Button", nil, content)
  row:SetSize(CONTENT_WIDTH.full, ROW_HEIGHT)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

  row.current = row:CreateTexture(nil, "BACKGROUND")
  row.current:SetAllPoints()
  row.current:SetColorTexture(1, 0.82, 0, 0.08)

  -- faction banner, then the name next to it (names stay aligned when the faction is unknown)
  row.faction = row:CreateTexture(nil, "ARTWORK")
  row.faction:SetSize(FACTION_ICON_SIZE, FACTION_ICON_SIZE)
  row.faction:SetPoint("LEFT", row, "LEFT", COL.name[1], 0)
  row.faction:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  row.name = NewText(row, "OVERLAY", "GameFontHighlightSmall", "LEFT")
  row.name:SetPoint("LEFT", row, "LEFT", COL.name[1] + FACTION_ICON_SIZE + 4, 0)
  row.name:SetWidth(COL.name[2] - FACTION_ICON_SIZE - 4)
  row.level = ColumnText(row, "level", "CENTER")
  row.state = ColumnText(row, "state", "CENTER")
  row.xpText = ColumnText(row, "xp", "LEFT")
  row.rest = ColumnText(row, "rest", "RIGHT")
  row.full = ColumnText(row, "full", "LEFT")
  row.gold = ColumnText(row, "gold", "RIGHT")

  row.cds = {} -- cooldown icons, created when first needed

  row.gauge = NewGauge(row)
  row.gauge:SetPoint("LEFT", row, "LEFT", COL.gauge[1], 0)
  row.gauge:SetSize(COL.gauge[2], 10)

  row.button = CreateFrame("Button", nil, row, "UIPanelCloseButton")
  row.button:SetSize(COL.button[2] + 4, COL.button[2] + 4)
  row.button:SetPoint("LEFT", row, "LEFT", COL.button[1] - 2, 0)
  row.button:SetScript("OnClick", function(self)
    local r = self:GetParent()
    Core.SetHidden(r.char, not r.isHidden)
  end)
  row.button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self:GetParent().isHidden and L.showChar or L.hideChar)
    GameTooltip:Show()
  end)
  row.button:SetScript("OnLeave", function() GameTooltip:Hide() end)

  row:SetScript("OnEnter", function(self) ShowCharTooltip(self, self.char) end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- dragging a row moves the window
  row:RegisterForDrag("LeftButton")
  row:SetScript("OnDragStart", function() popup:GetScript("OnDragStart")(popup) end)
  row:SetScript("OnDragStop", function() popup:GetScript("OnDragStop")(popup) end)
  return row
end

-- Cooling down: grey icon and the time left. Ready: just the icon in colour.
local function FillCooldowns(row, list)
  for i, cd in ipairs(list) do
    local slot = row.cds[i]
    if not slot then
      slot = { icon = row:CreateTexture(nil, "ARTWORK"), text = NewText(row, "OVERLAY", "GameFontHighlightSmall", "LEFT") }
      slot.icon:SetSize(CD_ICON_SIZE, CD_ICON_SIZE)
      slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      slot.text:SetPoint("LEFT", slot.icon, "RIGHT", 3, 0)
      slot.text:SetWidth(CD_SLOT_WIDTH - CD_ICON_SIZE - 5)
      row.cds[i] = slot
    end
    local waiting = cd.left > 0
    slot.icon:ClearAllPoints()
    slot.icon:SetPoint("LEFT", row, "LEFT", CooldownX() + (i - 1) * CD_SLOT_WIDTH, 0)
    slot.icon:SetTexture(cd.icon)
    slot.icon:SetDesaturated(waiting)
    slot.icon:SetAlpha(waiting and 0.6 or 1)
    slot.text:SetText(waiting and UI.CooldownText(cd.left) or "")
    slot.icon:Show()
    slot.text:Show()
  end
  for i = #list + 1, #row.cds do
    row.cds[i].icon:Hide()
    row.cds[i].text:Hide()
  end
end

local function FillRow(row, c, isHidden)
  local v = Core.GetView(c)
  local peek = UI.mode == "peek"
  row.char = c
  row.isHidden = isHidden
  row:SetWidth(ContentWidth())
  row:EnableMouse(not peek) -- the preview never takes the mouse
  row.current:SetShown(v.isPlayer)
  row.button:SetShown(not peek)
  row.full:SetShown(not peek)
  row.gold:ClearAllPoints()
  row.gold:SetPoint("LEFT", row, "LEFT", GoldX(), 0)
  row.button:ClearAllPoints()
  row.button:SetPoint("LEFT", row, "LEFT", COL.button[1] + cdWidth - 2, 0)
  FillCooldowns(row, ns.Cooldowns.List(c))

  row.name:SetText(c.name or "?")
  row.name:SetTextColor(ClassColor(c.class))
  local factionIcon = FACTION_ICON[c.faction]
  if factionIcon then row.faction:SetTexture(factionIcon) end
  row.faction:SetShown(factionIcon ~= nil) -- unknown until the character logs in once
  row.level:SetText(v.level)
  row.gold:SetText(MoneyText(c.money))
  FillGauge(row.gauge, v)

  if v.isMax then
    row.state:SetText(L.maxLevel)
    row.state:SetTextColor(COLOR_DIM[1], COLOR_DIM[2], COLOR_DIM[3])
    row.xpText:SetText("")
    row.rest:SetText("")
    row.full:SetText("")
    return row:SetAlpha(isHidden and 0.75 or 1)
  end

  local color = v.isRested and COLOR_RESTED or COLOR_NORMAL
  row.state:SetText(v.isRested and L.rested or L.normal)
  row.state:SetTextColor(math.min(1, color[1] + 0.35), math.min(1, color[2] + 0.35), math.min(1, color[3] + 0.35))
  row.xpText:SetText(v.noData and "-" or string.format("%d/%d (%.1f%%)", v.xp, v.maxXP, v.xpPct))
  if v.restXP > 0 then
    local rc = v.isFull and COLOR_FULL or COLOR_REST_TEXT
    row.rest:SetText(string.format("+%.0f%%", v.restPct))
    row.rest:SetTextColor(rc[1], rc[2], rc[3])
  else
    row.rest:SetText("")
  end
  row.full:SetText(FullText(v))
  if v.isFull or v.timeToFull == 0 then
    row.full:SetTextColor(COLOR_FULL[1], COLOR_FULL[2], COLOR_FULL[3])
  elseif not v.timeToFull then
    row.full:SetTextColor(COLOR_DIM[1], COLOR_DIM[2], COLOR_DIM[3])
  else
    row.full:SetTextColor(1, 1, 1)
  end
  row:SetAlpha(isHidden and 0.75 or 1)
end

local function RealmLabel(realm)
  if realm == "" or realm == nil then return L.realmUnknown end
  return L["realm" .. realm] or realm
end

local function CreateHeader()
  local h = CreateFrame("Frame", nil, content)
  h:SetSize(CONTENT_WIDTH.full, HEADER_HEIGHT)
  h.text = NewText(h, "OVERLAY", "GameFontNormal", "LEFT")
  h.text:SetPoint("BOTTOMLEFT", 2, 3)
  h.line = h:CreateTexture(nil, "ARTWORK")
  h.line:SetColorTexture(1, 0.82, 0, 0.25)
  h.line:SetHeight(1)
  h.line:SetPoint("BOTTOMLEFT", 0, 1)
  h.line:SetPoint("BOTTOMRIGHT", 0, 1)
  return h
end

local function CreateToggle()
  local t = CreateFrame("Button", nil, content)
  t:SetSize(CONTENT_WIDTH.full, HEADER_HEIGHT)
  t.icon = t:CreateTexture(nil, "ARTWORK")
  t.icon:SetSize(14, 14)
  t.icon:SetPoint("LEFT", 2, 0)
  t.text = NewText(t, "OVERLAY", "GameFontNormal", "LEFT")
  t.text:SetPoint("LEFT", t.icon, "RIGHT", 4, 0)
  t:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  t:SetScript("OnClick", function()
    UI.hiddenExpanded = not UI.hiddenExpanded
    UI.RefreshPopup()
  end)
  return t
end

-- Sets the width of the cooldown column for the listed characters and of everything around it.
local function LayoutColumns(...)
  local most = 0
  for _, groups in ipairs({ ... }) do
    for _, group in ipairs(groups) do
      for _, c in ipairs(group.chars) do most = math.max(most, #ns.Cooldowns.List(c)) end
    end
  end
  cdWidth = most > 0 and math.max(CD_MIN_WIDTH, most * CD_SLOT_WIDTH + 4) or 0

  popup:SetWidth(ContentWidth() + SIDE)
  content:SetWidth(ContentWidth())
  toggle:SetWidth(ContentWidth())
  titles.cd:SetShown(most > 0)
  titles.cd:SetWidth(math.max(1, cdWidth - 4))
  titles.cd:ClearAllPoints()
  titles.cd:SetPoint("TOPLEFT", popup, "TOPLEFT", 8 + CooldownX(), -32)
  titles.gold:ClearAllPoints()
  titles.gold:SetPoint("TOPLEFT", popup, "TOPLEFT", 8 + GoldX(), -32)
end

function UI.RefreshPopup()
  if not popup or not popup:IsShown() then return end
  local peek = UI.mode == "peek"
  local visible = Core.SortedRealms(false)
  local hidden = not peek and UI.hiddenExpanded and Core.SortedRealms(true) or {}
  LayoutColumns(visible, hidden)
  for _, r in ipairs(rows) do r:Hide() end
  for _, h in ipairs(headers) do h:Hide() end

  local y, ri, hi = 0, 0, 0
  local function AddHeader(text)
    hi = hi + 1
    local h = headers[hi] or CreateHeader()
    headers[hi] = h
    h:SetWidth(ContentWidth())
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    h.text:SetText(text)
    h:Show()
    y = y + HEADER_HEIGHT
  end
  local function AddChar(c, isHidden)
    ri = ri + 1
    local r = rows[ri] or CreateRow()
    rows[ri] = r
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    FillRow(r, c, isHidden)
    r:Show()
    y = y + ROW_HEIGHT
  end
  local function AddGroups(groups, isHidden)
    for _, group in ipairs(groups) do
      AddHeader(RealmLabel(group.realm))
      for _, c in ipairs(group.chars) do AddChar(c, isHidden) end
    end
  end

  AddGroups(visible, false)

  -- the preview leaves hidden characters out entirely
  local hiddenCount = peek and 0 or Core.CountHidden()
  if hiddenCount > 0 then
    y = y + 8
    toggle:ClearAllPoints()
    toggle:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    toggle.icon:SetTexture(UI.hiddenExpanded and "Interface\\Buttons\\UI-MinusButton-Up"
      or "Interface\\Buttons\\UI-PlusButton-Up")
    toggle.text:SetText(string.format("%s (%d)", L.hiddenChars, hiddenCount))
    toggle:Show()
    y = y + HEADER_HEIGHT
    AddGroups(hidden, true)
  else
    toggle:Hide()
  end

  content:SetHeight(math.max(y, 1))
  popup:SetHeight(math.min(y, MAX_CONTENT_HEIGHT) + TOP_INSET + BOTTOM_INSET)

  -- refresh an open tooltip on a row
  local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
  if owner and owner.char and owner:IsShown() and owner:IsMouseOver() then
    ShowCharTooltip(owner, owner.char)
  end
end

-- ---------------------------------------------------------------------------
-- Popup frame
-- ---------------------------------------------------------------------------

local function IsWindowMode()
  return UI.mode == "full" and ns.db.popupMode ~= "attached"
end

-- Next to the owner (bar or minimap button), never on top of it: below or above when the
-- list fits there, otherwise beside it.
local function AnchorTo(owner)
  local left, right, top, bottom = owner:GetLeft(), owner:GetRight(), owner:GetTop(), owner:GetBottom()
  local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
  if not (left and right and top and bottom and screenW and screenH) then
    popup:SetPoint("TOP", owner, "BOTTOM", 0, -4)
    return
  end
  local scale = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
  left, right, top, bottom = left * scale, right * scale, top * scale, bottom * scale
  local height = popup:GetHeight() or 0
  local roomBelow, roomAbove = bottom, screenH - top
  local cx = (left + right) / 2
  local horizontal = ""
  if cx > screenW * 2 / 3 then horizontal = "RIGHT" elseif cx < screenW / 3 then horizontal = "LEFT" end

  if roomBelow >= height + 4 and (roomBelow >= roomAbove or roomAbove < height + 4) then
    popup:SetPoint("TOP" .. horizontal, owner, "BOTTOM" .. horizontal, 0, -4)
  elseif roomAbove >= height + 4 then
    popup:SetPoint("BOTTOM" .. horizontal, owner, "TOP" .. horizontal, 0, 4)
  elseif left > screenW - right then
    popup:SetPoint("RIGHT", owner, "LEFT", -4, 0) -- beside it, on the wider side
  else
    popup:SetPoint("LEFT", owner, "RIGHT", 4, 0)
  end
end

local function PlacePopup()
  popup:ClearAllPoints()
  if IsWindowMode() then
    local p = ns.db.popupPoint or DEFAULT_POPUP_POINT
    popup:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    return
  end
  local owner = UI.owner
  if not (owner and owner:IsShown()) then owner = (bar and bar:IsShown()) and bar or nil end
  if owner then
    AnchorTo(owner)
  else
    popup:SetPoint(DEFAULT_POPUP_POINT[1], UIParent, DEFAULT_POPUP_POINT[2], DEFAULT_POPUP_POINT[3], DEFAULT_POPUP_POINT[4])
  end
end

-- Background and controls for the current mode. Widths are set by RefreshPopup.
local function ApplyMode()
  local peek = UI.mode == "peek"
  popup:EnableMouse(not peek)
  -- the preview must never take the mouse, or it would flicker under the cursor
  local scroll = popup.scroll
  scroll:EnableMouse(false) -- the scroll frame itself never needs clicks; rows sit above it
  scroll:EnableMouseWheel(not peek)
  local sb = scroll.ScrollBar
  if type(sb) ~= "table" then sb = _G["MiniSaveRestPopupScrollScrollBar"] end
  if type(sb) == "table" then
    sb:EnableMouse(not peek)
    for _, part in ipairs({ sb.ScrollUpButton, sb.ScrollDownButton,
        _G["MiniSaveRestPopupScrollScrollBarScrollUpButton"], _G["MiniSaveRestPopupScrollScrollBarScrollDownButton"] }) do
      if type(part) == "table" and part.EnableMouse then part:EnableMouse(not peek) end
    end
  end
  if peek then scroll:SetVerticalScroll(0) end -- the preview always starts at the top
  popup.close:SetShown(not peek)
  popup.gear:SetShown(not peek)
  titles.full:SetShown(not peek)
  UI.ApplyAlpha()
end

function UI.ApplyAlpha()
  if not popup then return end
  local alpha = (UI.mode == "peek" and ns.db.alphaHover or ns.db.alphaClick) / 100
  popup:SetBackdropColor(0.05, 0.05, 0.07, alpha)
  popup:SetBackdropBorderColor(0.6, 0.6, 0.6, math.max(alpha, 0.4))
end

function UI.ApplyPopupMode()
  if popup and popup:IsShown() then PlacePopup() end
end

local function ColumnTitle(parent, key, text, justify)
  local col = COL[key] or { 0, 1 } -- the cooldown title is placed by LayoutColumns
  local fs = NewText(parent, "OVERLAY", "GameFontDisableSmall", justify)
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 8 + col[1], -32)
  fs:SetWidth(col[2])
  fs:SetText(text)
  titles[key] = fs
end

local function CreatePopup()
  popup = CreateFrame("Frame", "MiniSaveRestPopup", UIParent, "BackdropTemplate")
  popup:SetWidth(CONTENT_WIDTH.full + SIDE)
  popup:SetFrameStrata("DIALOG")
  popup:SetClampedToScreen(true)
  popup:EnableMouse(true)
  popup:SetMovable(true)
  popup:RegisterForDrag("LeftButton")
  popup:SetBackdrop({
    bgFile = WHITE,
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
  })
  popup:Hide()
  tinsert(UISpecialFrames, "MiniSaveRestPopup")

  -- window mode: drag the frame (or a row) to move it
  popup:SetScript("OnDragStart", function(self)
    if IsWindowMode() then self:StartMoving() end
  end)
  popup:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self:SetUserPlaced(false) -- the addon saves the position itself
    if IsWindowMode() then
      -- keep the top edge fixed: the height changes with the list
      local left, top = self:GetLeft(), self:GetTop()
      if left and top then ns.db.popupPoint = { "TOPLEFT", "BOTTOMLEFT", left, top } end
    end
  end)

  local title = NewText(popup, "OVERLAY", "GameFontNormal", "LEFT")
  title:SetPoint("TOPLEFT", 12, -12)
  title:SetText(L.title)

  popup.close = CreateFrame("Button", nil, popup, "UIPanelCloseButton")
  popup.close:SetPoint("TOPRIGHT", -4, -4)
  popup.close:SetScript("OnClick", function() popup:Hide() end)

  local gear = CreateFrame("Button", nil, popup)
  popup.gear = gear
  gear:SetSize(16, 16)
  gear:SetPoint("RIGHT", popup.close, "LEFT", -4, 0)
  gear:SetNormalTexture("Interface\\Icons\\INV_Misc_Gear_01")
  gear:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  gear:SetScript("OnClick", function()
    popup:Hide() -- the options panel opens below the popup's strata
    if ns.Options then ns.Options.Open() end
  end)
  gear:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.options)
    GameTooltip:Show()
  end)
  gear:SetScript("OnLeave", function() GameTooltip:Hide() end)

  ColumnTitle(popup, "name", L.colChar, "LEFT")
  ColumnTitle(popup, "level", L.colLevel, "CENTER")
  ColumnTitle(popup, "state", L.colState, "CENTER")
  ColumnTitle(popup, "gauge", L.colXP, "CENTER")
  ColumnTitle(popup, "rest", L.colRest, "RIGHT")
  ColumnTitle(popup, "full", L.colFull, "LEFT")
  ColumnTitle(popup, "cd", L.colCooldowns, "LEFT")
  ColumnTitle(popup, "gold", L.colGold, "RIGHT")

  local scroll = CreateFrame("ScrollFrame", "MiniSaveRestPopupScroll", popup, "UIPanelScrollFrameTemplate")
  popup.scroll = scroll
  scroll.scrollBarHideable = true
  scroll:SetPoint("TOPLEFT", 8, -TOP_INSET)
  scroll:SetPoint("BOTTOMRIGHT", -30, BOTTOM_INSET)
  content = CreateFrame("Frame", nil, scroll)
  content:SetSize(CONTENT_WIDTH.full, 1)
  scroll:SetScrollChild(content)

  toggle = CreateToggle()

  popup:SetScript("OnShow", function(self)
    ApplyMode()
    UI.RefreshPopup() -- sets the height, which PlacePopup needs
    PlacePopup()
    self.ticker = C_Timer.NewTicker(30, UI.RefreshPopup)
  end)
  popup:SetScript("OnHide", function(self)
    if self.ticker then
      self.ticker:Cancel()
      self.ticker = nil
    end
  end)
end

-- Opens the full list (or closes it). owner = the bar or the minimap button that was clicked.
function UI.TogglePopup(owner)
  if not popup then return end
  if popup:IsShown() and UI.mode == "full" then
    popup:Hide()
    return
  end
  UI.owner = owner
  UI.mode = "full"
  UI.hiddenExpanded = false -- hidden list always starts collapsed when opened
  GameTooltip:Hide()
  if popup:IsShown() then
    -- a mouse-over preview was showing: turn it into the full list
    ApplyMode()
    UI.RefreshPopup()
    PlacePopup()
  else
    popup:Show()
  end
end

-- Mouse-over preview: no hide buttons, no hidden characters, no "full in" column.
-- The current character's details beside the preview (right side, or left when there is no room).
-- Shown only while the character can still gain XP.
local function ShowPeekTooltip()
  local c = Core.PlayerEntry()
  if not c or Core.GetView(c).isMax then return end
  ShowCharTooltip(popup, c, "ANCHOR_NONE")
  ShowHint(UI.owner) -- includes "right-click: options" when hovering the minimap button
  GameTooltip:ClearAllPoints()
  GameTooltip:SetPoint("TOPLEFT", popup, "TOPRIGHT", 4, 0)
  local right, screenW = popup:GetRight(), UIParent:GetWidth()
  local tipW = GameTooltip:GetWidth()
  if right and screenW and tipW and right + 4 + tipW > screenW then
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPRIGHT", popup, "TOPLEFT", -4, 0)
  end
end

function UI.ShowPeek(owner)
  if not popup or popup:IsShown() then return end
  UI.owner = owner
  UI.mode = "peek"
  GameTooltip:Hide()
  popup:Show()
  ShowPeekTooltip()
end

function UI.HidePeek()
  if popup and popup:IsShown() and UI.mode == "peek" then
    if GameTooltip:GetOwner() == popup then GameTooltip:Hide() end
    popup:Hide()
  end
end

-- Addon compartment (the addon list button next to the minimap)
function MiniSaveRest_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then
    if ns.Options then ns.Options.Open() end
  else
    UI.TogglePopup(nil)
  end
end

-- ---------------------------------------------------------------------------
-- Wiring
-- ---------------------------------------------------------------------------

function UI.Create()
  CreateBar()
  CreatePopup()
  CreateMinimapButton()
  UI.ApplyVisibility()
end

ns.OnInit = function()
  UI.Create()
  if ns.Options then ns.Options.Create() end
end

ns.OnDataChanged = function()
  UI.ready = true
  UI.UpdateBar()
  UI.RefreshPopup()
end
