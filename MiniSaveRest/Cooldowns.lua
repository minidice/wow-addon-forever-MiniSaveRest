-- Profession cooldowns: long-cooldown recipes and the Salt Shaker.
local _, ns = ...

local Cooldowns = {}
ns.Cooldowns = Cooldowns

local SALT_SHAKER = 15846 -- item; its "use" has the cooldown, not a recipe

-- What the list shows, in this order. All transmutes below share one cooldown (checked in game),
-- so they are one entry, named after the first one the character knows. Transmutes with a
-- cooldown of an hour or less (gold, truesilver, elemental fire) are left out on purpose.
local TRACKED = {
  { key = "transmute", icon = 134459,
    spells = { 17187, 1317279, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566 } },
  { key = "mooncloth", icon = 132895, spells = { 18560 } },
  { key = "shaker", icon = 132836, item = SALT_SHAKER },
}

-- Anything shorter is the global cooldown, not a profession cooldown.
local MIN_COOLDOWN = 60
-- The end time is computed from two clocks and wobbles a little between reads.
local SAME_END = 5

-- Every transmute is probed, also the short ones, to see which of them share a cooldown.
local PROBE_SPELLS = {
  17187,   -- Transmute: Arcanite
  1317279, -- Transmute: Legionite (new in Forever)
  17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, -- essence transmutes
  11479,   -- Transmute: Iron to Gold
  11480,   -- Transmute: Mithril to Truesilver
  25146,   -- Transmute: Elemental Fire
  18560,   -- Mooncloth
}

-- GetTime() based start times are milliseconds in 32 bits: a cooldown started before the PC
-- was last booted comes back as a huge start time, off by exactly this many seconds.
local START_WRAP = 2 ^ 32 / 1000

-- Seconds left of a cooldown that started at `start` (GetTime() based); 0 when it is over.
function Cooldowns.Remaining(start, duration, now)
  if start > now and start > START_WRAP / 2 then start = start - START_WRAP end
  return math.max(0, start + duration - now)
end

-- In restricted situations the client hands out "secret" values that must not be compared.
local function IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- ---------------------------------------------------------------------------
-- Reading the logged-in character
-- ---------------------------------------------------------------------------

-- Calls a game function; nil when it is missing, fails or answers with a secret value.
local function Read(fn, ...)
  if not fn then return nil end
  local ok, a, b = pcall(fn, ...)
  if not ok or IsSecret(a) or IsSecret(b) then return nil end
  return a, b
end

-- Seconds left, 0 when there is no cooldown, nil when it cannot be read.
local function LeftFrom(start, duration)
  if not (start and duration) then return nil end
  if duration < MIN_COOLDOWN then return 0 end
  return Cooldowns.Remaining(start, duration, GetTime())
end

local function SpellLeft(spellID)
  local info = Read(C_Spell and C_Spell.GetSpellCooldown, spellID)
  if not info or IsSecret(info.startTime) or IsSecret(info.duration) then return nil end
  return LeftFrom(info.startTime, info.duration)
end

local function ItemLeft(itemID)
  return LeftFrom(Read(C_Container and C_Container.GetItemCooldown, itemID))
end

-- The first spell the character knows; false when none, nil when that cannot be read.
local function FirstKnown(spells)
  local result = false
  for _, spellID in ipairs(spells) do
    local known = Read(IsPlayerSpell, spellID)
    if known then return spellID end
    if known == nil then result = nil end
  end
  return result
end

-- true / false, nil when it cannot be read. withBank also looks in the bank.
local function HasItem(itemID, withBank)
  local count = Read(C_Item and C_Item.GetItemCount, itemID, withBank)
  if count == nil then return nil end
  return count > 0
end

-- Seconds left, 0 when there is no cooldown, nil when it cannot be read or is not believable.
local function TrackedLeft(t, spell, running)
  if not t.item then return SpellLeft(spell) end
  local left = ItemLeft(t.item)
  -- unknown whether the client reports cooldowns of banked items: do not end one early
  if left == 0 and running and not HasItem(t.item, false) then return nil end
  return left
end

-- Reads every tracked cooldown into c.cooldowns = { [key] = { ends, spell or itemName } }.
-- Whatever cannot be read keeps its saved value.
-- settled = false right after a loading screen, when spells and cooldowns may not have arrived
-- yet: then "unknown recipe" and "no cooldown" are not believed either.
-- Returns true when something changed.
function Cooldowns.Update(c, settled)
  local saved = c.cooldowns or {}
  local changed = false
  local now = time()
  for _, t in ipairs(TRACKED) do
    local old = saved[t.key]
    local running = old ~= nil and old.ends > now
    local spell = t.spells and FirstKnown(t.spells)
    local owned = spell
    if t.item then owned = HasItem(t.item, true) end

    if owned then
      local left = TrackedLeft(t, spell, running)
      if left and (left > 0 or settled) then
        local new = { ends = left > 0 and now + left or 0, spell = spell }
        if t.item then
          new.itemName = Read(C_Item and C_Item.GetItemNameByID, t.item) or old and old.itemName
        end
        local sameEnd = old and (math.abs(old.ends - new.ends) <= SAME_END or (left == 0 and not running))
        if not (sameEnd and old.spell == new.spell and old.itemName == new.itemName) then
          saved[t.key] = new
          changed = true
        end
      end
    elseif owned == false and old and settled and not (t.item and running) then
      -- profession dropped; a shaker that was given away still shows until it has cooled down
      saved[t.key] = nil
      changed = true
    end
  end
  c.cooldowns = next(saved) and saved or nil
  return changed
end

-- { { icon, name, left }, ... } for any character; left = 0 when ready.
function Cooldowns.List(c)
  local list = {}
  for _, t in ipairs(TRACKED) do
    local entry = c.cooldowns and c.cooldowns[t.key]
    if entry then
      local name = entry.itemName
      if entry.spell then name = Read(C_Spell and C_Spell.GetSpellName, entry.spell) end
      list[#list + 1] = { icon = t.icon, name = name or "?", left = math.max(0, entry.ends - time()) }
    end
  end
  return list
end

-- ---------------------------------------------------------------------------
-- /msr cd: prints what the game reports, to find out how cooldowns can be read on Forever
-- ---------------------------------------------------------------------------

local function LeftText(seconds)
  -- not "ready": the client may also answer 0 for a recipe the character does not know
  if seconds <= 0 then return "no-cd" end
  local minutes = math.floor(seconds / 60)
  return string.format("%dh%02dm(%s)", math.floor(minutes / 60), minutes % 60,
    date("%m/%d %H:%M", time() + seconds))
end

local function StartDurationText(start, duration)
  if IsSecret(start) or IsSecret(duration) then return "secret" end
  if not (start and duration) then return "nil" end
  return LeftText(Cooldowns.Remaining(start, duration, GetTime()))
end

local function YesNo(value)
  if IsSecret(value) then return "secret" end
  if value == nil then return "nil" end
  return value and "yes" or "no"
end

-- Calls a reader; a missing function or an error becomes part of the printed text.
local function Try(reader)
  local ok, text = pcall(reader)
  if ok then return text end
  return "error(" .. (IsSecret(text) and "secret" or tostring(text)) .. ")"
end

local function SpellCooldownText(spellID)
  if not (C_Spell and C_Spell.GetSpellCooldown) then return "no API" end
  local info = C_Spell.GetSpellCooldown(spellID)
  if not info then return "nil" end
  return StartDurationText(info.startTime, info.duration)
end

local function RecipeCooldownText(spellID)
  if not (C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown) then return "no API" end
  local left = C_TradeSkillUI.GetRecipeCooldown(spellID)
  if IsSecret(left) then return "secret" end
  return left and LeftText(left) or "nil"
end

local function LearnedText(spellID)
  if not (C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo) then return "no API" end
  local info = C_TradeSkillUI.GetRecipeInfo(spellID)
  return info and YesNo(info.learned) or "nil"
end

local function KnownText(spellID)
  if not IsPlayerSpell then return "no API" end
  return YesNo(IsPlayerSpell(spellID))
end

local function ItemCooldownText(itemID)
  local read = C_Container and C_Container.GetItemCooldown
    or C_Item and C_Item.GetItemCooldown or GetItemCooldown
  if not read then return "no API" end
  return StartDurationText(read(itemID))
end

local function ItemCountText(itemID, withBank)
  local read = C_Item and C_Item.GetItemCount or GetItemCount
  if not read then return "no API" end
  return tostring(read(itemID, withBank))
end

local function NameText(spellID)
  return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID) or "?"
end

local function WindowText()
  for _, name in ipairs({ "ProfessionsFrame", "TradeSkillFrame" }) do
    local window = _G[name]
    if window and window:IsShown() then return "open" end
  end
  return "closed"
end

function Cooldowns.Probe()
  print(string.format("|cff88ccff[MiniSaveRest]|r profession window=%s  combat=%s", Try(WindowText),
    Try(function() return YesNo(InCombatLockdown()) end)))
  for _, id in ipairs(PROBE_SPELLS) do
    print(string.format("|cffffd100%s|r %d  learned=%s known=%s  spell=%s recipe=%s",
      Try(function() return NameText(id) end), id,
      Try(function() return LearnedText(id) end),
      Try(function() return KnownText(id) end),
      Try(function() return SpellCooldownText(id) end),
      Try(function() return RecipeCooldownText(id) end)))
  end
  print(string.format("|cffffd100Salt Shaker|r %d  bags=%s bags+bank=%s  item=%s", SALT_SHAKER,
    Try(function() return ItemCountText(SALT_SHAKER, false) end),
    Try(function() return ItemCountText(SALT_SHAKER, true) end),
    Try(function() return ItemCooldownText(SALT_SHAKER) end)))
end
