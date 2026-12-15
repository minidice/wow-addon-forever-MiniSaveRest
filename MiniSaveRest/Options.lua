-- Options panel and slash commands.
local _, ns = ...

local Options = {}
ns.Options = Options

local L = ns.L
local panel, category
local refreshers = {}

local WIDTH_RANGE = { 100, 600 }
local HEIGHT_RANGE = { 10, 40 }
local ALPHA_RANGE = { 0, 100 }
local SNAP_STEP = 5
local RIGHT_COLUMN_X = 330

local function Step()
  return ns.db.bar.snap and SNAP_STEP or 1
end

local function Label(parent, text, template)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormal")
  fs:SetText(text)
  fs:SetJustifyH("LEFT")
  return fs
end

-- Slider whose value snaps to steps of 5 while the snap option is on.
local function CreateSlider(parent, label, range, suffix, getValue, setValue)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(300, 44)

  local title = Label(holder, label, "GameFontHighlight")
  title:SetPoint("TOPLEFT", 0, 0)

  local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
  slider:SetOrientation("HORIZONTAL")
  slider:SetSize(220, 17)
  slider:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  slider:SetBackdrop({
    bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
    edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
    tile = true, tileSize = 8, edgeSize = 8,
    insets = { left = 3, right = 3, top = 6, bottom = 6 },
  })
  slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  slider:SetMinMaxValues(range[1], range[2])
  slider:SetObeyStepOnDrag(true)
  slider:EnableMouse(true)

  local low = Label(slider, range[1] .. suffix, "GameFontHighlightSmall")
  low:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -1)
  local high = Label(slider, range[2] .. suffix, "GameFontHighlightSmall")
  high:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, -1)

  local value = Label(holder, "", "GameFontHighlight")
  value:SetPoint("LEFT", slider, "RIGHT", 10, 0)

  slider:SetScript("OnValueChanged", function(_, v)
    local step = Step()
    v = math.floor(v / step + 0.5) * step
    v = math.max(range[1], math.min(range[2], v))
    value:SetText(v .. suffix)
    if holder.ready and v ~= getValue() then setValue(v) end
  end)

  holder.Refresh = function()
    holder.ready = false
    local step = Step()
    slider:SetValueStep(step)
    slider:SetValue(getValue())
    -- show where the thumb actually is (a saved 87 shows as 85 while snapping)
    value:SetText(math.floor(getValue() / step + 0.5) * step .. suffix)
    holder.ready = true
  end
  refreshers[#refreshers + 1] = holder.Refresh
  return holder
end

local function CreateCheck(parent, label, getValue, setValue)
  local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  check:SetSize(24, 24)
  local text = Label(check, label, "GameFontHighlight")
  text:SetPoint("LEFT", check, "RIGHT", 2, 0)
  text:SetWidth(270) -- long translations wrap instead of running off the panel
  text:SetWordWrap(true)
  check:SetScript("OnClick", function(self)
    setValue(self:GetChecked() and true or false)
    Options.Refresh()
  end)
  refreshers[#refreshers + 1] = function() check:SetChecked(getValue() and true or false) end
  return check
end

-- One-of-many choice drawn as check boxes stacked under a title.
local function CreateChoice(parent, label, choices, getValue, setValue)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(280, 20 + #choices * 24)
  local title = Label(holder, label)
  title:SetPoint("TOPLEFT", 0, 0)

  local buttons = {}
  for i, choice in ipairs(choices) do
    local b = CreateFrame("CheckButton", nil, holder, "UICheckButtonTemplate")
    b:SetSize(24, 24)
    b:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -2, -2 - (i - 1) * 24)
    b.text = Label(b, choice.text, "GameFontHighlight")
    b.text:SetPoint("LEFT", b, "RIGHT", 2, 0)
    b.value = choice.value
    b:SetScript("OnClick", function(self)
      setValue(self.value)
      Options.Refresh()
    end)
    buttons[i] = b
  end
  refreshers[#refreshers + 1] = function()
    local current = getValue()
    for _, b in ipairs(buttons) do b:SetChecked(b.value == current) end
  end
  return holder
end

local function Button(parent, text, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(140, 24)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

function Options.Refresh()
  for _, fn in ipairs(refreshers) do fn() end
end

local function ResetSize()
  ns.db.bar.width = ns.Core.DEFAULTS.width
  ns.db.bar.height = ns.Core.DEFAULTS.height
  ns.UI.ApplySize()
  Options.Refresh()
end

function Options.Create()
  panel = CreateFrame("Frame")
  panel.name = L.title

  local title = Label(panel, L.title, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)

  -- left column: bar size, then list background opacity
  local sizeTitle = Label(panel, L.optSize)
  sizeTitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -18)

  local width = CreateSlider(panel, L.optWidth, WIDTH_RANGE, "",
    function() return ns.db.bar.width end,
    function(v) ns.db.bar.width = v; ns.UI.ApplySize() end)
  width:SetPoint("TOPLEFT", sizeTitle, "BOTTOMLEFT", 8, -10)

  local height = CreateSlider(panel, L.optHeight, HEIGHT_RANGE, "",
    function() return ns.db.bar.height end,
    function(v) ns.db.bar.height = v; ns.UI.ApplySize() end)
  height:SetPoint("TOPLEFT", width, "BOTTOMLEFT", 0, -10)

  local resetSize = Button(panel, L.optResetSize, ResetSize)
  resetSize:SetPoint("TOPLEFT", height, "BOTTOMLEFT", 0, -10)
  local resetPos = Button(panel, L.optReset, function() ns.UI.ResetPosition() end)
  resetPos:SetPoint("LEFT", resetSize, "RIGHT", 8, 0)

  local alphaTitle = Label(panel, L.optAlpha)
  alphaTitle:SetPoint("TOPLEFT", resetSize, "BOTTOMLEFT", -8, -22)

  local alphaClick = CreateSlider(panel, L.optAlphaClick, ALPHA_RANGE, "%",
    function() return ns.db.alphaClick end,
    function(v) ns.db.alphaClick = v; ns.UI.ApplyAlpha() end)
  alphaClick:SetPoint("TOPLEFT", alphaTitle, "BOTTOMLEFT", 8, -10)

  local alphaHover = CreateSlider(panel, L.optAlphaHover, ALPHA_RANGE, "%",
    function() return ns.db.alphaHover end,
    function(v) ns.db.alphaHover = v; ns.UI.ApplyAlpha() end)
  alphaHover:SetPoint("TOPLEFT", alphaClick, "BOTTOMLEFT", 0, -10)

  local snap = CreateCheck(panel, L.optSnap,
    function() return ns.db.bar.snap end,
    function(v) ns.db.bar.snap = v end)
  snap:SetPoint("TOPLEFT", alphaHover, "BOTTOMLEFT", -4, -10)

  -- right column: what is shown, dividers, how the list opens
  local showTitle = Label(panel, L.optDisplay)
  showTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", RIGHT_COLUMN_X, -52)

  local showBar = CreateCheck(panel, L.optShowBar,
    function() return ns.db.showBar end,
    function(v) ns.db.showBar = v; ns.UI.ApplyVisibility() end)
  showBar:SetPoint("TOPLEFT", showTitle, "BOTTOMLEFT", -2, -4)

  local showMinimap = CreateCheck(panel, L.optShowMinimap,
    function() return ns.db.showMinimap end,
    function(v) ns.db.showMinimap = v; ns.UI.ApplyVisibility() end)
  showMinimap:SetPoint("TOPLEFT", showBar, "BOTTOMLEFT", 0, 0)

  local hoverBar = CreateCheck(panel, L.optHoverBar,
    function() return ns.db.hoverBar end,
    function(v) ns.db.hoverBar = v end)
  hoverBar:SetPoint("TOPLEFT", showMinimap, "BOTTOMLEFT", 0, -8)

  local hoverMinimap = CreateCheck(panel, L.optHoverMinimap,
    function() return ns.db.hoverMinimap end,
    function(v) ns.db.hoverMinimap = v end)
  hoverMinimap:SetPoint("TOPLEFT", hoverBar, "BOTTOMLEFT", 0, 0)

  local ticks = CreateChoice(panel, L.optTicks, {
    { value = 10, text = L.optTicks10 },
    { value = 5, text = L.optTicks5 },
    { value = 0, text = L.optTicksNone },
  }, function() return ns.db.bar.ticks end,
     function(v) ns.db.bar.ticks = v; ns.UI.ApplyTicks() end)
  ticks:SetPoint("TOPLEFT", hoverMinimap, "BOTTOMLEFT", 2, -16)

  local mode = CreateChoice(panel, L.optPopupMode, {
    { value = "window", text = L.optPopupWindow },
    { value = "attached", text = L.optPopupAttached },
  }, function() return ns.db.popupMode end,
     function(v) ns.db.popupMode = v; ns.UI.ApplyPopupMode() end)
  mode:SetPoint("TOPLEFT", ticks, "BOTTOMLEFT", 0, -12)

  local help = Label(panel, L.optHelp, "GameFontDisableSmall")
  help:SetPoint("TOPLEFT", snap, "BOTTOMLEFT", 4, -24)
  help:SetWidth(600)
  help:SetWordWrap(true)

  panel:SetScript("OnShow", Options.Refresh)
  panel.OnRefresh = Options.Refresh
  panel.OnDefault = function()
    local d = ns.Core.DEFAULTS
    ns.db.bar.ticks = d.ticks
    ns.db.bar.snap = d.snap
    for _, key in ipairs({ "popupMode", "showBar", "showMinimap", "hoverBar", "hoverMinimap",
        "alphaClick", "alphaHover" }) do
      ns.db[key] = d[key]
    end
    ns.db.popupPoint = nil
    ns.UI.ApplyTicks()
    ns.UI.ApplyVisibility()
    ns.UI.ApplyAlpha()
    ns.UI.ApplyPopupMode()
    ns.UI.ResetPosition()
    ns.UI.ResetMinimap()
    ResetSize()
  end

  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, L.title)
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  end
end

function Options.Open()
  if category and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(category:GetID())
  elseif InterfaceOptionsFrame_OpenToCategory then
    InterfaceOptionsFrame_OpenToCategory(panel)
    InterfaceOptionsFrame_OpenToCategory(panel)
  end
end

SLASH_MINISAVEREST1 = "/msr"
SLASH_MINISAVEREST2 = "/minisaverest"
SlashCmdList.MINISAVEREST = function(msg)
  msg = strtrim(msg or ""):lower()
  if msg == "reset" then
    ns.UI.ResetPosition()
  elseif msg == "list" then
    ns.UI.TogglePopup(nil)
  elseif msg == "legacy" then
    ns.Core.DumpLegacyTree()
  elseif msg == "cd" then
    ns.Cooldowns.Probe()
  else
    Options.Open()
  end
end
