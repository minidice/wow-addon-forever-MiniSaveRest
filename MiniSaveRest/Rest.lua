-- Rested XP math. Pure Lua, no WoW API, so it can be tested outside the game.
local _, ns = ...

local Rest = {}
ns.Rest = Rest

Rest.SECONDS_PER_BUBBLE = 28800 -- 8 hours
Rest.BUBBLE_FRACTION = 0.05     -- one bubble = 5% of the level's XP
Rest.CAP_FRACTION = 1.5         -- cap = 150% of the level's XP
Rest.OUTSIDE_FACTOR = 0.25      -- logged out outside a rest area: quarter speed
Rest.BONUS_PER_RANK = 0.04      -- legacy "Well Rested": +4% speed and +4% cap per rank (5/5 = +20%)

function Rest.Bonus(rank)
  return (tonumber(rank) or 0) * Rest.BONUS_PER_RANK
end

function Rest.Cap(maxXP, rank)
  return (maxXP or 0) * Rest.CAP_FRACTION * (1 + Rest.Bonus(rank))
end

-- XP gained per second while logged out.
function Rest.Rate(maxXP, rank, resting)
  local rate = (maxXP or 0) * Rest.BUBBLE_FRACTION * (1 + Rest.Bonus(rank)) / Rest.SECONDS_PER_BUBBLE
  if not resting then rate = rate * Rest.OUTSIDE_FACTOR end
  return rate
end

-- c = { maxXP, restXP, resting, lastSeen, wellRestedRank }
-- Returns the estimated rested XP at `now` and whether it is at the cap.
function Rest.Estimate(c, now)
  local maxXP = c.maxXP or 0
  if maxXP <= 0 then return 0, false end
  local saved = c.restXP or 0
  local cap = Rest.Cap(maxXP, c.wellRestedRank)
  if saved >= cap then return saved, true end
  local elapsed = 0
  if c.lastSeen and now then
    elapsed = now - c.lastSeen
    if elapsed < 0 then elapsed = 0 end
  end
  local value = saved + elapsed * Rest.Rate(maxXP, c.wellRestedRank, c.resting)
  if value >= cap then return cap, true end
  return value, false
end

-- Seconds to go from `value` to the cap at the given rate (0 when already full).
function Rest.TimeToFullFrom(value, maxXP, rank, resting)
  local cap = Rest.Cap(maxXP, rank)
  if value >= cap then return 0 end
  local rate = Rest.Rate(maxXP, rank, resting)
  if rate <= 0 then return 0 end
  return (cap - value) / rate
end

-- Seconds until an offline character reaches the cap (0 when already full).
function Rest.TimeToFull(c, now)
  local value = Rest.Estimate(c, now)
  return Rest.TimeToFullFrom(value, c.maxXP or 0, c.wellRestedRank, c.resting)
end
