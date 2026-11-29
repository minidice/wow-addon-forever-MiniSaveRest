-- Plain Lua 5.1 tests for MiniSaveRest/Rest.lua (run from the project root).
local path = (arg and arg[1]) or "MiniSaveRest/Rest.lua"
local chunk = assert(loadfile(path))
local ns = {}
chunk("MiniSaveRest", ns)
local Rest = ns.Rest

local failures, count = 0, 0
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function check(name, cond)
  count = count + 1
  if not cond then
    failures = failures + 1
    print("FAIL: " .. name)
  end
end

local H8 = 8 * 3600
local function char(t)
  t.maxXP = t.maxXP or 23200
  t.restXP = t.restXP or 0
  t.wellRestedRank = t.wellRestedRank or 0
  return t
end

-- bonus / cap
check("bonus rank 0", near(Rest.Bonus(0), 0))
check("bonus rank 5", near(Rest.Bonus(5), 0.20))
check("bonus nil rank", near(Rest.Bonus(nil), 0))
check("cap rank 0", near(Rest.Cap(23200, 0), 34800))
check("cap rank 5", near(Rest.Cap(23200, 5), 41760))

-- 8 hours of accumulation
local v = Rest.Estimate(char{ resting = true, lastSeen = 0 }, H8)
check("8h inn rank 0 = 1160", near(v, 1160))
v = Rest.Estimate(char{ resting = false, lastSeen = 0 }, H8)
check("8h outside rank 0 = 290", near(v, 290))
v = Rest.Estimate(char{ resting = true, lastSeen = 0, wellRestedRank = 5 }, H8)
check("8h inn rank 5 = 1392", near(v, 1392))
v = Rest.Estimate(char{ resting = true, lastSeen = 0, restXP = 1000 }, H8)
check("saved + gain", near(v, 2160))

-- caps
local full
v, full = Rest.Estimate(char{ resting = true, lastSeen = 0 }, H8 * 100)
check("caps at 150%", near(v, 34800) and full == true)
v, full = Rest.Estimate(char{ resting = true, lastSeen = 0, wellRestedRank = 5 }, H8 * 100)
check("caps at 180% with rank 5", near(v, 41760) and full == true)
v, full = Rest.Estimate(char{ resting = true, lastSeen = 0, restXP = 40000 }, H8)
check("saved above cap stays", near(v, 40000) and full == true)

-- clock skew and bad data
v = Rest.Estimate(char{ resting = true, lastSeen = 1000, restXP = 500 }, 0)
check("future lastSeen gains nothing", near(v, 500))
v = Rest.Estimate({ maxXP = 0, restXP = 0, lastSeen = 0 }, H8)
check("zero maxXP returns 0", near(v, 0))
v = Rest.Estimate({ maxXP = 23200, lastSeen = nil, resting = true }, H8)
check("missing lastSeen gains nothing", near(v, 0))

-- time to full
check("time to full of full char = 0", Rest.TimeToFull(char{ resting = true, lastSeen = 0, restXP = 34800 }, 0) == 0)
local t = Rest.TimeToFull(char{ resting = true, lastSeen = 0, restXP = 34800 - 1160 }, 0)
check("time to full 1 bubble = 8h", near(t, H8))
t = Rest.TimeToFull(char{ resting = false, lastSeen = 0, restXP = 34800 - 290 }, 0)
check("time to full outside 1/4 bubble = 8h", near(t, H8))

print(string.format("%d/%d passed", count - failures, count))
if failures > 0 then os.exit(1) end
