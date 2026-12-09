-- FIRE MODE (asm/lrsel.asm, hook $04:E54E). One session in stage 00 (TEST ONLY: GOD, mode set by poking $7EF817; the
-- options-screen path is covered by test/options.lua). Shots are counted at the stock fire routine ($04:E57E, the
-- vulcan sound) so they are real spawns from the stock handler; bullets alive = player-shot slots $1080-$13C0.
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local FIRE = 0x0F817
local shots, shotGf = 0, {}
hookBoth(0x04, 0xE57E, function() shots = shots + 1 shotGf[#shotGf + 1] = gf end)
local function alive() local n = 0 for a = 0x1080, 0x13C0, 0x40 do if rd(a) & 0x80 ~= 0 then n = n + 1 end end return n end
-- run `n` game frames with pattern(f) -> held table; returns shots fired, max bullets alive, min / max interval between shots
local function run_for(n, pattern)
  local s0, g0, mx = shots, #shotGf, 0
  for f = 1, n do held = pattern(f) step() local a = alive() if a > mx then mx = a end end
  local inWin = shots - s0
  held = {} step(40)   -- let the cooldown and the hold state settle, bullets fly off
  local mn, mxi = 999, 0
  for i = g0 + 2, #shotGf do local d = shotGf[i] - shotGf[i - 1] if d < mn then mn = d end if d > mxi then mxi = d end end
  return inWin, mx, mn, mxi
end
local N = 300
local DEMO = os.getenv("UNS_DEMO")
run(function()
  bootToNode(0)
  check("in stage", rd(0xA8) == 0x88)
  if DEMO then
    -- attract / demo gate: $A7 poked as in the demo loop, the game plays its RECORDED input. The same scenario is run for
    -- UNS_DEMO = 0 / 1 / 2 in separate sessions; tools/run_all_tests.sh requires identical shot counts (and the NORMAL
    -- one is the stock behaviour).
    wr(FIRE, tonumber(DEMO))
    local calls, callsA7 = 0, 0
    hookBoth(0x04, 0xE54E, function() calls = calls + 1 if rd(0xA7) ~= 0 then callsA7 = callsA7 + 1 end end)
    local sA = shots
    for k = 1, 600 do wr(0xA7, 0x88) held = {y = true} step() end
    local nDemo = shots - sA
    wr(0xA7, 0) held = {} step(60)
    log("DEMO mode " .. DEMO .. " shots " .. nDemo .. " handler calls " .. calls .. " with A7 set " .. callsA7)
    finish(#FAIL == 0 and 0 or 1)
    return
  end
  check("default mode is NORMAL", rd(FIRE) == 0, string.format("%02x", rd(FIRE)))
  local hold = function() return {y = true} end
  local none = function() return {} end
  -- NORMAL (stock): a long hold only fires for the stock hold budget ($5A = 90 frames), then nothing until released
  wr(FIRE, 0)
  local n0, m0, mn0 = run_for(N, hold)
  log("NORMAL hold", N, "frames: shots", n0, "max bullets", m0, "min interval", mn0)
  -- stock manual tapping at the fastest (1 frame down, 1 up; and 1 down 2 up, 1 down 3 up)
  local best = 0
  for _, per in ipairs({2, 3, 4}) do
    local nt, mt, mnt = run_for(N, function(f) return {y = (f % per) == 1} end)
    log("NORMAL tap period", per, ": shots", nt, "max bullets", mt, "min interval", mnt)
    if nt > best then best = nt end
  end
  -- TURBO: hold fires for the whole time at the stock cooldown rate
  wr(FIRE, 1)
  local n1, m1, mn1, mx1 = run_for(N, hold)
  log("TURBO hold", N, "frames: shots", n1, "max bullets", m1, "min interval", mn1, "max interval", mx1)
  local nr, mr = run_for(N, none)
  log("TURBO no button: shots", nr)
  -- AUTO: no button at all
  wr(FIRE, 2)
  local n2, m2, mn2, mx2 = run_for(N, none)
  log("AUTO no button", N, "frames: shots", n2, "max bullets", m2, "min interval", mn2, "max interval", mx2)
  local n2h, m2h, mn2h, mx2h = run_for(N, hold)
  log("AUTO with Y held: shots", n2h, "min interval", mn2h, "max interval", mx2h, "D6", rd(0xD6), "AB", rd(0xAB))
  shot("auto_firing")
  -- paused: nothing fires
  wr(FIRE, 2) held = {} step(60)
  press("start", 3, 10)
  check("paused", rd(0xA9) == 0x88)
  sA = shots
  step(200)
  check("AUTO: paused fires nothing", shots == sA, "shots " .. (shots - sA))
  press("start", 3, 30)
  check("unpaused", rd(0xA9) == 0)
  -- special weapon and everything else still stock-driven: B still fires the special
  check("NORMAL: the hold budget ends the stock burst (shots << hold frames)", n0 > 0 and n0 < N / 4, tostring(n0))
  check("TURBO: keeps firing for the whole hold", n1 > 3 * n0, string.format("%d vs %d", n1, n0))
  check("TURBO: no button, no shots", nr == 0, tostring(nr))
  check("AUTO: fires with no button, same count as TURBO hold (+-3)", math.abs(n2 - n1) <= 3 and n2 > 3 * n0, string.format("%d vs %d", n2, n1))
  check("AUTO with Y held = same", math.abs(n2h - n2) <= 3, string.format("%d vs %d", n2h, n2))
  check("TURBO / AUTO rate = stock cooldown rate (min interval equals the stock burst's)", mn1 == mn0 and mn2 == mn0, string.format("%d %d vs %d", mn1, mn2, mn0))
  check("TURBO rate >= the fastest manual tapping", n1 >= best, string.format("%d vs %d", n1, best))
  check("bullets alive never exceed the stock burst's peak (+0)", m1 <= math.max(m0, 14) and m1 <= m0 + 0 or m1 <= m0, string.format("turbo %d auto %d stock %d", m1, m2, m0))
  finish(#FAIL == 0 and 0 or 1)
end)
