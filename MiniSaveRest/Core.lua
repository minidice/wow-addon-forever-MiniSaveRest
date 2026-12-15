-- Saved data, snapshots of the logged-in character and legacy "Well Rested" rank detection.
local ADDON_NAME, ns = ...

local Core = {}
ns.Core = Core

local Rest = ns.Rest
local MAX_LEVEL = 60
local LEGACY_SYSTEM_ID = 45 -- legacy tree (same id Questie uses on Forever)
local WELL_RESTED_SPELL_ID = 1225478 -- "충분한 휴식" / "Well Rested" on Forever (found in game)
local WELL_RESTED_NAMES = {
  ["충분한 휴식"] = true,
  ["Well Rested"] = true,
}

Core.MAX_LEVEL = MAX_LEVEL

local DEFAULTS = {
  width = 250,
  height = 20,
  ticks = 10,        -- gauge dividers every 10% (5 = every 5%, 0 = none)
  snap = true,       -- sliders move in steps of 5
  popupMode = "window", -- "window" = movable window, "attached" = next to the bar / minimap button
  showBar = true,
  showMinimap = true,
  hoverBar = false,      -- mouse over the bar shows the list preview
  hoverMinimap = false,  -- mouse over the minimap button shows the list preview
  alphaClick = 95,       -- list background opacity (%) when opened by a click
  alphaHover = 85,       -- list background opacity (%) for the mouse-over preview
  minimapAngle = 225,
}
Core.DEFAULTS = DEFAULTS

-- ---------------------------------------------------------------------------
-- Saved variables
-- ---------------------------------------------------------------------------

local function InitDB()
  MiniSaveRestDB = MiniSaveRestDB or {}
  local db = MiniSaveRestDB
  db.version = 2
  db.bar = db.bar or {}
  db.bar.width = db.bar.width or DEFAULTS.width
  db.bar.height = db.bar.height or DEFAULTS.height
  if db.bar.ticks == nil then db.bar.ticks = DEFAULTS.ticks end
  if db.bar.snap == nil then db.bar.snap = DEFAULTS.snap end
  db.popupMode = db.popupMode or DEFAULTS.popupMode
  for _, key in ipairs({ "showBar", "showMinimap", "hoverBar", "hoverMinimap",
      "alphaClick", "alphaHover", "minimapAngle" }) do
    if db[key] == nil then db[key] = DEFAULTS[key] end
  end
  db.chars = db.chars or {}
  ns.db = db
end

-- ---------------------------------------------------------------------------
-- Character identity
-- Forever hides realm names (GetRealmName() is empty) and gives every character a
-- surname, returned by UnitName() where other versions return the realm.
-- Characters are grouped by the realm ruleset instead, like AceDB does on Forever.
-- ---------------------------------------------------------------------------

local function RuleActive(rule)
  if not rule or not (C_GameRules and C_GameRules.IsGameRuleActive) then return false end
  local ok, active = pcall(C_GameRules.IsGameRuleActive, rule)
  return ok and active and true or false
end

local function ComputeRealm()
  if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
    local rules = Enum and Enum.GameRule or {}
    if RuleActive(rules.HardcoreRuleset) then return "Hardcore" end
    if RuleActive(rules.RPRuleset) then return "RP" end
    if RuleActive(rules.PvPRuleset) then return "PvP" end
    return "PvE"
  end
  local realm = GetRealmName()
  if realm and realm ~= "" then return realm end
  return "PvE"
end

local function ComputeName()
  local getName = UnitNameUnmodified or UnitName
  local first, surname = getName("player")
  if not first or first == "" or first == UNKNOWNOBJECT then return nil end
  if surname and surname ~= "" then return first .. " " .. surname, first end
  return first, first
end

local identity -- { realm, name, first }, fixed once the player is in the world with a full name

local function Identity()
  if identity then return identity end
  if not Core.inWorld then return nil end -- names and game rules are not reliable before that
  local name, first = ComputeName()
  if not name then return nil end
  -- on Forever every character has a surname; wait for it rather than caching a partial key
  if name == first and RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then return nil end
  identity = { realm = ComputeRealm(), name = name, first = first }
  return identity
end

function Core.PlayerRealm()
  local id = Identity()
  return id and id.realm or "?"
end

function Core.IsPlayer(c)
  local id = Identity()
  return c ~= nil and id ~= nil and c.realm == id.realm and c.name == id.name
end

-- Version 1 stored the first name only, under an empty realm. Fold such entries into the full key:
-- keep the newest data when the full entry does not exist yet, and drop the old copies either way.
local function MigrateOldEntries(id)
  local chars = ns.db.chars
  local best
  for _, oldRealm in ipairs({ "", id.realm }) do
    local t = chars[oldRealm]
    local old = t and t[id.first]
    if old and not (oldRealm == id.realm and id.first == id.name) then
      t[id.first] = nil
      if next(t) == nil then chars[oldRealm] = nil end
      if not best or (old.lastSeen or 0) > (best.lastSeen or 0) then best = old end
    end
  end
  if not best then return end
  chars[id.realm] = chars[id.realm] or {}
  local current = chars[id.realm][id.name]
  if current then
    if current.hidden == nil then current.hidden = best.hidden end
  else
    best.realm, best.name = id.realm, id.name
    chars[id.realm][id.name] = best
  end
end

local migrated = false

-- Returns the saved entry of the logged-in character, or nil before its name is known.
local function PlayerEntry()
  local id = Identity()
  if not id then return nil end
  local chars = ns.db.chars
  if not migrated then
    migrated = true
    MigrateOldEntries(id)
  end
  chars[id.realm] = chars[id.realm] or {}
  local c = chars[id.realm][id.name]
  if not c then
    c = { realm = id.realm, name = id.name }
    chars[id.realm][id.name] = c
  end
  return c
end

Core.PlayerEntry = PlayerEntry

-- ---------------------------------------------------------------------------
-- Legacy tree: "Well Rested" rank
-- ---------------------------------------------------------------------------

local function SpellName(spellID)
  if not spellID then return nil end
  if C_Spell and C_Spell.GetSpellName then
    local ok, name = pcall(C_Spell.GetSpellName, spellID)
    if ok and name then return name end
  end
  if GetSpellInfo then
    local ok, name = pcall(GetSpellInfo, spellID)
    if ok and name then return name end
  end
  return nil
end

local function SpellDescription(spellID)
  if spellID and C_Spell and C_Spell.GetSpellDescription then
    local ok, desc = pcall(C_Spell.GetSpellDescription, spellID)
    if ok and type(desc) == "string" then return desc end
  end
  return nil
end

-- Fallback when the name does not match: the description talks about rested XP.
local function LooksLikeWellRested(desc)
  if not desc then return false end
  local lower = desc:lower()
  return desc:find("휴식 경험치", 1, true) ~= nil or lower:find("rested", 1, true) ~= nil
end

-- Committed rank only (currentRank may include staged, uncommitted changes).
local function NodeRank(info)
  return info.activeRank or info.ranksPurchased or info.currentRank or 0
end

-- Calls fn(info, spellID, name) for every entry of every node in the legacy tree.
-- Returns false when the tree cannot be read right now.
local function ForEachLegacyEntry(fn)
  if not (C_Traits and C_Traits.GetConfigIDBySystemID and C_Traits.GetConfigInfo
      and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo and C_Traits.GetEntryInfo
      and C_Traits.GetDefinitionInfo) then
    return false
  end
  local ok, configID = pcall(C_Traits.GetConfigIDBySystemID, LEGACY_SYSTEM_ID)
  if not ok or not configID then return false end
  local ok2, config = pcall(C_Traits.GetConfigInfo, configID)
  if not ok2 or not config or not config.treeIDs then return false end

  for _, treeID in ipairs(config.treeIDs) do
    local ok3, nodes = pcall(C_Traits.GetTreeNodes, treeID)
    if ok3 and nodes then
      for _, nodeID in ipairs(nodes) do
        local ok4, info = pcall(C_Traits.GetNodeInfo, configID, nodeID)
        if ok4 and info and info.entryIDs then
          -- the chosen entry first, so a choice node reports the entry actually taken
          local entries = {}
          if info.activeEntry and info.activeEntry.entryID then entries[1] = info.activeEntry.entryID end
          for _, id in ipairs(info.entryIDs) do
            if id ~= entries[1] then entries[#entries + 1] = id end
          end
          for i, entryID in ipairs(entries) do
            local ok5, entry = pcall(C_Traits.GetEntryInfo, configID, entryID)
            if ok5 and entry and entry.definitionID then
              local ok6, def = pcall(C_Traits.GetDefinitionInfo, entry.definitionID)
              if ok6 and def then
                local name = def.overrideName
                if not name or name == "" then name = SpellName(def.spellID) end
                local isActive = (i == 1 and info.activeEntry ~= nil) or #info.entryIDs == 1
                if fn(info, def.spellID, name, isActive) then return true end
              end
            end
          end
        end
      end
    end
  end
  return true
end

-- Returns rank, maxRanks or nil when the tree (or the node) cannot be read right now.
function Core.ReadWellRestedRank()
  local knownSpell = ns.db.wellRestedSpellID or WELL_RESTED_SPELL_ID
  local found, candidate
  ForEachLegacyEntry(function(info, spellID, name, isActive)
    if (knownSpell and spellID == knownSpell) or (name and WELL_RESTED_NAMES[name]) then
      found = { info, spellID, isActive }
      return true
    end
    if not candidate and LooksLikeWellRested(SpellDescription(spellID)) then
      candidate = { info, spellID, isActive }
    end
  end)
  if found then
    -- cache only confirmed matches; a description guess must not stick
    if found[2] then ns.db.wellRestedSpellID = found[2] end
  else
    found = candidate
  end
  if not found then return nil end
  local info, isActive = found[1], found[3]
  -- a choice node whose other option is taken does not give this bonus
  if info.activeEntry and not isActive then return 0, info.maxRanks end
  return NodeRank(info), info.maxRanks
end

-- Prints the legacy tree (/msr legacy) so the Well Rested node can be identified.
function Core.DumpLegacyTree()
  local count = 0
  local readable = ForEachLegacyEntry(function(info, spellID, name)
    count = count + 1
    print(string.format("|cff88ccff[MiniSaveRest]|r %s  spell=%s  rank=%s/%s",
      tostring(name), tostring(spellID), tostring(NodeRank(info)), tostring(info.maxRanks)))
  end)
  if not readable then
    print("|cff88ccff[MiniSaveRest]|r legacy tree (system 45) not readable")
  else
    local rank = Core.ReadWellRestedRank()
    print(string.format("|cff88ccff[MiniSaveRest]|r %d entries, Well Rested rank = %s, spell = %s",
      count, tostring(rank), tostring(ns.db.wellRestedSpellID)))
  end
end

-- ---------------------------------------------------------------------------
-- Snapshot of the logged-in character
-- ---------------------------------------------------------------------------

function Core.Snapshot(levelOverride)
  -- during loading screens and logout the client reports zeros: keep the last good values
  if not ns.db or not Core.inWorld then return end
  local c = PlayerEntry()
  if not c then return end
  local _, classFile = UnitClass("player")
  c.class = classFile or c.class
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  if faction == "Alliance" or faction == "Horde" then c.faction = faction end
  local level = levelOverride or UnitLevel("player")
  if level and level > 0 then c.level = level end
  -- XP values read as 0 while the client is loading or logging out: keep the last good ones
  local maxXP = UnitXPMax("player") or 0
  if maxXP > 0 or (c.level or 0) >= MAX_LEVEL then
    c.xp = UnitXP("player") or 0
    c.maxXP = maxXP
    c.restXP = GetXPExhaustion() or 0
  end
  c.resting = IsResting() and true or false
  c.money = GetMoney() or c.money
  c.lastSeen = time()
  if ns.OnDataChanged then ns.OnDataChanged() end
end

-- At logout only the time is trusted; everything else was saved by earlier events.
function Core.MarkLogout()
  if not ns.db then return end
  local c = PlayerEntry()
  if c then c.lastSeen = time() end
end

-- Reads the legacy tree and stores the rank; keeps the last known rank when it cannot be read.
function Core.UpdateRank()
  if not ns.db then return end
  local rank, maxRanks = Core.ReadWellRestedRank()
  local c = rank and PlayerEntry()
  if c then
    c.wellRestedRank = rank
    c.wellRestedMax = maxRanks
  end
end

-- Reads the profession cooldowns; keeps the saved ones that cannot be read right now.
-- settled = false: spells may not have arrived yet (see Cooldowns.Update).
function Core.UpdateCooldowns(settled)
  if not ns.db or not Core.inWorld then return end
  local c = PlayerEntry()
  if c and ns.Cooldowns.Update(c, settled) and ns.OnDataChanged then ns.OnDataChanged() end
end

local settled = false -- true once the data after a loading screen has arrived
local worldEntries = 0
local cooldownReadPending = false

-- Several casts in a row are read once. The cooldown starts a moment after the cast.
local function ScheduleCooldownRead()
  if cooldownReadPending then return end
  cooldownReadPending = true
  C_Timer.After(0.5, function()
    cooldownReadPending = false
    Core.UpdateCooldowns(settled)
  end)
end

-- After every loading screen: read now without trusting gaps, then properly a little later.
local function ReadCooldownsAfterLoading()
  settled = false
  worldEntries = worldEntries + 1
  local entry = worldEntries
  Core.UpdateCooldowns(false)
  C_Timer.After(5, function()
    if entry ~= worldEntries or not Core.inWorld then return end -- another loading screen came
    settled = true
    Core.UpdateCooldowns(true)
  end)
end

-- ---------------------------------------------------------------------------
-- Views for the UI
-- ---------------------------------------------------------------------------

-- Everything the UI needs for one character, with offline rested XP estimated.
-- timeToFull: seconds until the rested cap, 0 when full, nil when not accumulating.
function Core.GetView(c)
  local v = {
    char = c,
    level = c.level or 1,
    xp = c.xp or 0,
    maxXP = c.maxXP or 0,
    rank = c.wellRestedRank,
    isPlayer = Core.IsPlayer(c),
  }
  v.isMax = v.level >= MAX_LEVEL
  v.noData = not v.isMax and v.maxXP <= 0
  if v.isMax or v.noData then
    v.restXP, v.isFull, v.xpPct, v.restPct, v.cap = 0, false, 0, 0, 0
    v.isRested = false
    return v
  end
  local now = time()
  v.cap = Rest.Cap(v.maxXP, c.wellRestedRank)
  if v.isPlayer then
    v.restXP = c.restXP or 0
    v.isFull = v.restXP >= v.cap
    if v.isFull then
      v.timeToFull = 0
    elseif c.resting then
      -- online, rested XP only grows inside a rest area
      v.timeToFull = Rest.TimeToFullFrom(v.restXP, v.maxXP, c.wellRestedRank, true)
    end
  else
    v.restXP, v.isFull = Rest.Estimate(c, now)
    v.timeToFull = Rest.TimeToFull(c, now)
  end
  v.isRested = v.restXP > 0
  v.xpPct = v.xp / v.maxXP * 100
  v.restPct = v.restXP / v.maxXP * 100
  return v
end

local function SortChars(a, b)
  local la, lb = a.level or 0, b.level or 0
  if la ~= lb then return la > lb end
  return (a.name or "") < (b.name or "")
end

-- Returns { { realm = "name", chars = { c, ... } }, ... } with the current realm first.
-- hidden = true lists only hidden characters, false only visible ones.
function Core.SortedRealms(hidden)
  local result = {}
  local current = Core.PlayerRealm()
  for realm, chars in pairs(ns.db.chars) do
    local list = {}
    for _, c in pairs(chars) do
      if (c.hidden and true or false) == hidden then
        list[#list + 1] = c
      end
    end
    if #list > 0 then
      table.sort(list, SortChars)
      result[#result + 1] = { realm = realm, chars = list }
    end
  end
  table.sort(result, function(a, b)
    if a.realm == b.realm then return false end
    if a.realm == current then return true end
    if b.realm == current then return false end
    return a.realm < b.realm
  end)
  return result
end

function Core.CountHidden()
  local n = 0
  for _, chars in pairs(ns.db.chars) do
    for _, c in pairs(chars) do
      if c.hidden then n = n + 1 end
    end
  end
  return n
end

function Core.SetHidden(c, hidden)
  c.hidden = hidden and true or nil
  if ns.OnDataChanged then ns.OnDataChanged() end
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON_NAME then return end
    self:UnregisterEvent("ADDON_LOADED")
    InitDB()
    if ns.OnInit then ns.OnInit() end
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("PLAYER_LEAVING_WORLD")
    self:RegisterEvent("PLAYER_XP_UPDATE")
    self:RegisterEvent("UPDATE_EXHAUSTION")
    self:RegisterEvent("PLAYER_UPDATE_RESTING")
    self:RegisterEvent("PLAYER_LEVEL_UP")
    self:RegisterEvent("PLAYER_MONEY")
    self:RegisterEvent("PLAYER_LOGOUT")
    self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player") -- crafting and item use
    self:RegisterEvent("PLAYER_REGEN_ENABLED") -- cooldowns can be unreadable in combat
    pcall(self.RegisterEvent, self, "TRAIT_CONFIG_UPDATED")
    pcall(self.RegisterEvent, self, "TRAIT_CONFIG_LIST_UPDATED")
    return
  end

  if event == "PLAYER_LOGOUT" then
    Core.MarkLogout()
    return
  end

  if event == "UNIT_SPELLCAST_SUCCEEDED" or event == "PLAYER_REGEN_ENABLED" then
    ScheduleCooldownRead()
    return
  end

  if event == "PLAYER_LEAVING_WORLD" then
    -- loading screen or logout starts: stop trusting the client's values
    Core.inWorld = false
    return
  end

  if event == "PLAYER_ENTERING_WORLD" then
    Core.inWorld = true
  end

  if event == "PLAYER_LEVEL_UP" then
    -- UnitLevel/UnitXPMax may still report the old level here; snapshot again shortly.
    Core.Snapshot(tonumber(arg1))
    C_Timer.After(1, function() Core.Snapshot() end)
    return
  end

  if event == "PLAYER_ENTERING_WORLD" or event == "TRAIT_CONFIG_UPDATED"
      or event == "TRAIT_CONFIG_LIST_UPDATED" then
    Core.UpdateRank()
  end
  if event == "PLAYER_ENTERING_WORLD" then ReadCooldownsAfterLoading() end

  Core.Snapshot()

  if event == "PLAYER_ENTERING_WORLD" and not Core.retried then
    -- The legacy tree and XP values may load a little after login: read again a few times.
    Core.retried = true
    for _, delay in ipairs({ 5, 30 }) do
      C_Timer.After(delay, function()
        Core.UpdateRank()
        Core.UpdateCooldowns(settled)
        Core.Snapshot()
      end)
    end
    -- rested XP grows while online in a rest area without always firing an event
    C_Timer.NewTicker(60, function()
      if IsResting() then Core.Snapshot() end
    end)
  end
end)