-- Cargo (convoy) mission skip test (asm/cargoskip.asm). One case per run, UNS_CASE:
--   skip    node 10: play a while, Start held !HOLD game frames -> mission over exactly like a full clear
--   legit   node 10: heavy bot destroys the 3 cargo (reference full clear)
--   tap     node 10: tap pauses / tap unpauses, a 120-frame hold (< !HOLD) does not skip, clock resumes
--   stage   node 0 (stage $00): a 300-frame hold only pauses
--   attract node 10 with $A7 forced non-zero (as in attract/demo): a 300-frame hold does not skip
-- Every case logs a REWARD line (bonus table values the results task loaded, score/money delta from mission end to
-- stage end) that tools/test_cargoskip.sh compares between skip and legit. TEST ONLY cheats: GOD, ammo, $A7 poke.
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local CASE = os.getenv("UNS_CASE") or "skip"
local HOLD = tonumber(os.getenv("UNS_HOLD") or "150")
local function bcd(a, n) local s = "" for i = n - 1, 0, -1 do s = s .. string.format("%02x", rd(a + i)) end return s end
local function clock() return string.format("%02x.%02x.%02x", rd(0x14F3), rd(0x14F2), rd(0x14F1)) end
local function score() return tonumber(bcd(0xDA, 3)) end
local function money() return tonumber(bcd(0xD7, 3)) end
local function cargoLeft() local n = 0 for s = 0x0FC0, 0x1FC0, 0x40 do if rd(s) & 0x80 ~= 0 and rd(s + 1) == 0x64 and rd(s + 2) == 0xC7 then n = n + 1 end end return n end
local function ctrlAlive() return rd(0x14C0) & 0x80 ~= 0 and rd(0x14C1) == 0x4A and rd(0x14C2) == 0xC6 end
-- bonus values loaded by the results task ($00:D092-$00:D09B -> $0F04 points, $0F06 money)
local bonus = nil
hookBoth(0x00, 0xD0C3, function() if not bonus then bonus = string.format("%02x%02x/%02x%02x", rd(0x0F05), rd(0x0F04), rd(0x0F07), rd(0x0F06)) end end)
local noBonus = false
hookBoth(0x00, 0xD07F, function() noBonus = true end)   -- $B2 != 0 branch (NO BONUS)
local mapSeen = false
hookBoth(0x00, 0xB2DF, function() mapSeen = true end)   -- world-map target select loop
local abGf = nil
emu.addMemoryCallback(function(a, v) if v ~= 0 and not abGf then abGf = gf end end, emu.callbackType.write, 0xAB, 0xAB, emu.cpuType.snes, W)

-- after the mission is over: no input, special ammo fixed, wait for the stage to end; log the reward
local function results(tag)
  held = {}
  local s0, m0, c0 = score(), money(), clock()
  wr(0xDD, 50)
  local ok = waitUntil(function() return rd(0xA8) ~= 0x88 end, 3000)
  check(tag .. ": stage ended after the mission", ok)
  log(string.format("REWARD %s bonus %s nobonus %s score+%d money+%d clock %s B2 %02x", tag, tostring(bonus), tostring(noBonus), score() - s0, money() - m0, c0, rd(0xB2)))
  mapSeen = false
  local ok2 = waitUntil(function() return mapSeen end, 4000)
  step(120)
  shot(tag .. "_after")
  check(tag .. ": back on the world map after the results", ok2)
end

run(function()
  if CASE == "stage" then bootToNode(0) else bootToNode(10) end
  check("in stage", rd(0xA8) == 0x88, string.format("AF=%02x", rd(0xAF)))
  if CASE == "legit" then
    local i = 0
    -- TEST ONLY: cargo HP held at 1 so the bot's shots destroy all three through the game's own kill path even on
    -- GAMER difficulty (the reference is the reward of a full clear, not the bot's skill)
    local function weak() for s = 0x0FC0, 0x1FC0, 0x40 do if rd(s) & 0x80 ~= 0 and rd(s + 1) == 0x64 and rd(s + 2) == 0xC7 and rd(s + 8) > 1 then wr(s + 8, 1) end end end
    while rd(0xAB) == 0 and rd(0xA8) == 0x88 and gf < 9000 do i = i + 1 for f = 1, 30 do weak() botFrame(i, f) if rd(0xAB) ~= 0 then break end step() end end
    check("legit: mission over by destroying the cargo", rd(0xB2) == 0 and rd(0x14F0) == 0 and not ctrlAlive(), string.format("B2=%02x 14F0=%02x clock %s", rd(0xB2), rd(0x14F0), clock()))
    results("legit")
  elseif CASE == "skip" then
    for i = 1, 20 do for f = 1, 30 do botFrame(i, f) step() end end   -- 600 game frames of play
    held = {}
    step(10)
    local cargo0, gfP = cargoLeft(), gf
    log("press-and-hold Start, cargo alive", cargo0, "14F0", rd(0x14F0))
    -- held set now applies from the NEXT game frame (gfP + 1); the counter reaches HOLD on frame gfP + HOLD
    held = {start = true}
    step(2)
    check("skip: first frame of the hold pauses as usual", rd(0xA9) == 0x88)
    local c0 = clock()   -- the clock as the pause stopped it (the frame Start went down still ticked)
    log("clock at pause", c0)
    step(HOLD - 2)
    check("skip: no skip after HOLD - 1 held frames", rd(0xAB) == 0 and ctrlAlive() and rd(0xA9) == 0x88, string.format("AB=%02x frames held %d", rd(0xAB), gf - gfP - 1))
    step(1)
    check("skip: mission over after exactly HOLD held frames", rd(0xAB) == 0x88 and abGf == gfP + HOLD, string.format("AB=%02x frames held %s (HOLD %d)", rd(0xAB), tostring((abGf or 0) - gfP), HOLD))
    check("skip: unpaused", rd(0xA9) == 0)
    check("skip: clock controller removed, clock frozen at the time left", not ctrlAlive() and clock() == c0, clock() .. " vs " .. c0)
    check("skip: no cargo left, counter 0, B2 0 (bonus)", cargoLeft() == 0 and rd(0x14F0) == 0 and rd(0xB2) == 0, string.format("cargo %d 14F0 %02x B2 %02x", cargoLeft(), rd(0x14F0), rd(0xB2)))
    step(30) shot("skip_explosions")
    step(120)
    check("skip: clock still frozen", clock() == c0, clock())
    held = {}
    results("skip")
    -- expected: the results task's own tables for stage $09 ($81:9B63 points, $81:9B79 money, BCD word per stage)
    local function rw(a) return emu.read(a, M) + 256 * emu.read(a + 1, M) end
    local exp = string.format("%04x/%04x", rw(0x819B63 + 2 * 9), rw(0x819B79 + 2 * 9))   -- DB = $81 in the results task
    check("skip: full stage-$09 bonus loaded (tables $81:9B63/$81:9B79)", bonus == exp and not noBonus, tostring(bonus) .. " expected " .. exp)
  elseif CASE == "tap" then
    for i = 1, 4 do for f = 1, 30 do botFrame(i, f) step() end end
    held = {} step(10)
    press("start", 3, 1)
    check("tap: pauses", rd(0xA9) == 0x88)
    local c0 = clock()
    step(300)
    check("tap: stays paused, clock stopped, no skip", rd(0xA9) == 0x88 and clock() == c0 and rd(0xAB) == 0 and ctrlAlive(), clock())
    press("start", 3, 30)
    check("tap: unpauses, clock runs", rd(0xA9) == 0 and clock() ~= c0 and ctrlAlive(), clock())
    local c1 = clock()
    held = {start = true} step(120) held = {} step(1)
    check("tap: 120-frame hold only pauses", rd(0xA9) == 0x88 and rd(0xAB) == 0 and ctrlAlive())
    step(200)
    check("tap: still no skip after release", rd(0xAB) == 0 and ctrlAlive())
    press("start", 3, 30)
    check("tap: unpauses again", rd(0xA9) == 0 and ctrlAlive())
    -- release + re-hold: the counter restarts (two 100-frame holds while paused never add up)
    press("start", 3, 1)   -- pause
    held = {} step(5)
    held = {start = true} step(100) held = {} step(1)   -- this press unpauses (edge), hold does nothing
    check("tap: pressing Start while paused unpauses (hold then does nothing)", rd(0xA9) == 0 and rd(0xAB) == 0)
  elseif CASE == "stage" then
    for i = 1, 4 do for f = 1, 30 do botFrame(i, f) step() end end
    held = {start = true} step(300) held = {} step(30)
    check("stage: 300-frame hold in stage 00 only pauses", rd(0xA9) == 0x88 and rd(0xAB) == 0 and rd(0xAA) == 0 and rd(0xA8) == 0x88)
    press("start", 3, 60)
    check("stage: unpauses, stage goes on", rd(0xA9) == 0 and rd(0xA8) == 0x88 and rd(0xAB) == 0)
  elseif CASE == "attract" then
    for i = 1, 4 do for f = 1, 30 do botFrame(i, f) step() end end
    held = {} step(10)
    local a7 = rd(0xA7)
    held = {start = true} step(1)
    wr(0xA7, 0x88)
    for k = 1, 300 do wr(0xA7, 0x88) step() end
    check("attract: no skip with $A7 set", rd(0xAB) == 0 and ctrlAlive(), string.format("AB=%02x", rd(0xAB)))
    wr(0xA7, a7) held = {} step(5)
  end
  log("CASE", CASE, "done")
  finish(#FAIL == 0 and 0 or 1)
end)
