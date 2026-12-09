-- Cargo (convoy) mission skip test (asm/cargoskip.asm). One case per run, UNS_CASE:
--   skip    node 10: play a while, Select held !HOLD (120) game frames in flight -> mission over exactly like a full clear,
--           indicator screenshots, indicator cleared at the end
--   cancel  node 10: Select released early clears the indicator and the counter (restarts), Select while paused does nothing
--   legit   node 10: heavy bot destroys the 3 cargo (reference full clear)
--   tap     node 10: Start is a plain pause / unpause (a 400-frame hold never skips)
--   stage   node 0 (stage $00): a 300-frame Select hold does nothing, a Start hold only pauses
--   attract node 10 with $A7 forced non-zero (as in attract/demo): a 300-frame Select hold does not skip
-- Every case logs a REWARD line (bonus table values the results task loaded, score/money delta from mission end to
-- stage end) that tools/test_cargoskip.sh compares between skip and legit. TEST ONLY cheats: GOD, ammo, $A7 poke.
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local CASE = os.getenv("UNS_CASE") or "skip"
local HOLD = tonumber(os.getenv("UNS_HOLD") or "120")
local CSCNT, CSUI = 0x0F810, 0x0F811   -- $7EF810 hold counter, $7EF811 indicator state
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
    log("hold SELECT in flight, cargo alive", cargo0, "14F0", rd(0x14F0))
    check("skip: flying, not paused, indicator off", rd(0xA9) == 0 and rd(CSUI) == 0 and rd(CSCNT) == 0)
    -- `held` set now applies from the NEXT game frame (gfP + 1); the counter reaches HOLD on frame gfP + HOLD
    held = {select = true}
    step(2)
    check("skip: Select does not pause", rd(0xA9) == 0)
    local c0 = clock()
    step(40)
    check("skip: indicator is up while Select is held", rd(CSUI) ~= 0 and rd(CSCNT) == 41, string.format("UI=%02x CNT=%d", rd(CSUI), rd(CSCNT)))
    shot("skip_indicator_a")
    step(HOLD - 2 - 40 - 20) step(20) shot("skip_indicator_b")
    check("skip: no skip after HOLD - 1 held frames", rd(0xAB) == 0 and ctrlAlive() and rd(0xA9) == 0, string.format("AB=%02x frames held %d", rd(0xAB), gf - gfP - 1))
    step(1)
    check("skip: mission over after exactly HOLD held frames", rd(0xAB) == 0x88 and abGf == gfP + HOLD, string.format("AB=%02x frames held %s (HOLD %d)", rd(0xAB), tostring((abGf or 0) - gfP), HOLD))
    check("skip: indicator cleared, counter 0", rd(CSUI) == 0 and rd(CSCNT) == 0, string.format("UI=%02x CNT=%d", rd(CSUI), rd(CSCNT)))
    check("skip: clock controller removed, clock frozen at the time left", not ctrlAlive(), clock())
    check("skip: no cargo left, counter 0, B2 0 (bonus)", cargoLeft() == 0 and rd(0x14F0) == 0 and rd(0xB2) == 0, string.format("cargo %d 14F0 %02x B2 %02x", cargoLeft(), rd(0x14F0), rd(0xB2)))
    local c1 = clock()
    step(30) shot("skip_explosions")
    step(120)
    check("skip: clock still frozen", clock() == c1, clock() .. " vs " .. c1)
    held = {}
    results("skip")
    local function rw(a) return emu.read(a, M) + 256 * emu.read(a + 1, M) end
    local exp = string.format("%04x/%04x", rw(0x819B63 + 2 * 9), rw(0x819B79 + 2 * 9))   -- DB = $81 in the results task
    check("skip: full stage-$09 bonus loaded (tables $81:9B63/$81:9B79)", bonus == exp and not noBonus, tostring(bonus) .. " expected " .. exp)
  elseif CASE == "cancel" then
    for i = 1, 6 do for f = 1, 30 do botFrame(i, f) step() end end
    held = {} step(10)
    held = {select = true} step(100)
    check("cancel: indicator up after 100 held frames, no skip", rd(CSUI) ~= 0 and rd(CSCNT) == 99 and rd(0xAB) == 0 and ctrlAlive(), string.format("UI=%02x CNT=%d", rd(CSUI), rd(CSCNT)))
    shot("cancel_up")
    held = {} step(3)
    check("cancel: released early -> counter 0, indicator cleared, no skip", rd(CSCNT) == 0 and rd(CSUI) == 0 and rd(0xAB) == 0 and ctrlAlive(), string.format("UI=%02x CNT=%d", rd(CSUI), rd(CSCNT)))
    step(2) shot("cancel_cleared")
    do local t = {} for i = 0, 25 do t[#t + 1] = string.format('%02x', emu.read(0x9A92 + i, emu.memType.snesVideoRam)) end log('VRAM text row10', table.concat(t, ' ')) end
    step(30) shot("cancel_cleared30")
    held = {select = true} step(100)
    check("cancel: the counter restarted (100 + 100 never add up)", rd(0xAB) == 0 and ctrlAlive() and rd(CSCNT) == 99)
    held = {} step(3)
    -- Select during the pause: nothing
    press("start", 3, 1)
    check("cancel: Start pauses as usual", rd(0xA9) == 0x88)
    held = {select = true} step(HOLD + 60) held = {} step(2)
    check("cancel: Select while paused does nothing", rd(0xAB) == 0 and ctrlAlive() and rd(CSUI) == 0 and rd(CSCNT) == 0)
    press("start", 3, 30)
    check("cancel: Start unpauses as usual", rd(0xA9) == 0)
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
    -- Start is a plain pause again: holding it (even much longer than the old skip hold) never skips
    held = {start = true} step(400) held = {} step(1)
    check("tap: a 400-frame Start hold only pauses (no skip)", rd(0xA9) == 0x88 and rd(0xAB) == 0 and ctrlAlive())
    press("start", 3, 30)
    check("tap: unpauses again", rd(0xA9) == 0 and ctrlAlive())
  elseif CASE == "stage" then
    for i = 1, 4 do for f = 1, 30 do botFrame(i, f) step() end end
    held = {select = true} step(300) held = {} step(30)
    check("stage: 300-frame Select hold in stage 00 does nothing", rd(0xA9) == 0 and rd(0xAB) == 0 and rd(0xAA) == 0 and rd(0xA8) == 0x88 and rd(CSUI) == 0)
    held = {start = true} step(300) held = {} step(30)
    check("stage: 300-frame Start hold only pauses", rd(0xA9) == 0x88 and rd(0xAB) == 0 and rd(0xA8) == 0x88)
    press("start", 3, 60)
    check("stage: unpauses, stage goes on", rd(0xA9) == 0 and rd(0xA8) == 0x88 and rd(0xAB) == 0)
  elseif CASE == "attract" then
    for i = 1, 4 do for f = 1, 30 do botFrame(i, f) step() end end
    held = {} step(10)
    local a7 = rd(0xA7)
    held = {select = true} step(1)
    wr(0xA7, 0x88)
    for k = 1, 300 do wr(0xA7, 0x88) step() end
    check("attract: no skip with $A7 set", rd(0xAB) == 0 and ctrlAlive() and rd(CSUI) == 0, string.format("AB=%02x", rd(0xAB)))
    wr(0xA7, a7) held = {} step(5)
  end
  log("CASE", CASE, "done")
  finish(#FAIL == 0 and 0 or 1)
end)
