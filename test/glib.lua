-- U.N. Squadron Mesen2 headless harness, GAME-FRAME keyed (deterministic across builds with different lag).
--
-- The game is a cooperative task scheduler: NMI sets $6A=$88 at its end; the main loop waits at $00:8127 for
-- $6A != 0, runs every task once (one "game frame"), INC $69 at $00:818F, clears $6A at $00:8124 and waits again.
-- An NMI that arrives while $6A != 0 (main loop still busy) takes the lag path at $00:8247 (no PPU/DMA update, no
-- joypad read). Pads are read only in the NMI normal path ($4218 -> $97), so the input a game frame sees is the
-- auto-read of the NMI that preceded it. We advance the script coroutine once per game frame (exec $00:812B, right
-- after the wait loop) and hold `held` until the next game frame: every build then sees the same input on the same
-- game frame no matter how many lag NMIs happen in between.
--
-- step(n) = n game frames. nmiNo counts NMIs (real 60 Hz frames). lagNo counts lag NMIs.
W = emu.memType.snesWorkRam
M = emu.memType.snesMemory
OUT = os.getenv("UNS_OUT") or "uns-out"
os.execute("mkdir -p '" .. OUT .. "'")
held = {}
gf, nmiNo, lagNo = 0, 0, 0
frameNo = 0           -- alias of gf for log lines
local co
local logf = io.open(OUT .. "/script.log", "w")
function rd(a) return emu.read(a, W) end
function rd16(a) return rd(a) + 256 * rd(a + 1) end
function wr(a, v) emu.write(a, v, W) end
function log(...) local t = {...} for i = 1, #t do t[i] = tostring(t[i]) end local s = string.format("[g%06d n%06d] ", gf, nmiNo) .. table.concat(t, " ") print(s) logf:write(s .. "\n") logf:flush() end
function step(n) for i = 1, (n or 1) do coroutine.yield() end end
function press(btn, on, off) held[btn] = true step(on or 6) held[btn] = nil step(off or 20) end
function waitUntil(pred, max) for i = 1, max do if pred() then return true end step() end return pred() end
function shot(name) local s = emu.takeScreenshot() local h = io.open(OUT .. "/" .. name .. ".png", "wb") h:write(s) h:close() log("shot", name) end
function dumpWram(name) local h = io.open(OUT .. "/" .. name .. ".bin", "wb") local t = {} for a = 0, 0x1FFFF do t[#t + 1] = string.char(rd(a)) end h:write(table.concat(t)) h:close() end
FAIL = {}
function check(name, ok, detail) log(ok and "PASS" or "FAIL", name, detail or "") if not ok then FAIL[#FAIL + 1] = name end end
local function both(addr, f, kind)
  for _, b in ipairs({0x00, 0x80}) do
    local a = b * 65536 + addr
    emu.addMemoryCallback(f, kind or emu.callbackType.exec, a, a, emu.cpuType.snes, M)
  end
end
function hookBoth(bank, addr, f)  -- exec hook at bank:addr and its FastROM mirror
  for _, b in ipairs({bank, bank | 0x80}) do
    local a = b * 65536 + addr
    emu.addMemoryCallback(f, emu.callbackType.exec, a, a, emu.cpuType.snes, M)
  end
end
-- GOD (test only): never in DANGER when a hit is checked ($04:E1BE), energy kept at 8 each game frame
GOD = GOD or false
loads, loadOn, nmiClk = {}, false, nil
function loadStats(t)  -- mean, p95, max of a list of per-frame loads (fractions of a frame)
  t = t or loads
  if #t == 0 then return 0, 0, 0 end
  local c = {} local sum = 0 for i, v in ipairs(t) do c[i] = v sum = sum + v end table.sort(c)
  return sum / #c, c[math.max(1, math.floor(#c * 0.95))], c[#c]
end
onGameFrame = nil     -- optional per-game-frame callback (before the script step)
local finished = false
function finish(code)
  if not finished then
    finished = true
    if DESYNC then FAIL[#FAIL + 1] = "harness-desync" code = code ~= 0 and code or 98 end
    log("DONE fails=" .. #FAIL .. " " .. table.concat(FAIL, ","))
    emu.stop(code)
  end
end
function run(main)
  co = coroutine.create(function() main() end)
  local BTN = {"a", "b", "x", "y", "l", "r", "up", "down", "left", "right", "start", "select"}
  emu.addEventCallback(function() local t = {} for _, k in ipairs(BTN) do t[k] = held[k] and true or false end emu.setInput(t, 0, 0) end, emu.eventType.inputPolled)
  both(0x8231, function() nmiNo = nmiNo + 1 end)
  both(0x8247, function() lagNo = lagNo + 1 end)
  -- CPU load: master clocks from the NMI that released this game frame (normal path, $00:824A) to the main loop's
  -- frame-done point ($00:8125 STZ $6A). 1.0 = one whole 60 Hz frame; > 1.0 means the frame lagged.
  both(0x824A, function() nmiClk = emu.getState()["masterClock"] end)
  both(0x8125, function()
    if nmiClk and loadOn then
      local d = emu.getState()["masterClock"] - nmiClk
      if d < 0 then d = d + 4294967296 end   -- masterClock is reported as a wrapping signed 32-bit value
      local l = d / 357366
      loads[#loads + 1] = l
    end
  end)
  hookBoth(0x04, 0xE1BE, function() if GOD then wr(0x1030, 0) end end)
  local last69 = nil
  both(0x812B, function()
    gf = gf + 1 frameNo = gf
    -- harness self-check: the game's own frame counter $69 must advance by exactly 1 per callback. If not, a callback
    -- was cut short or skipped (Mesen's Lua watchdog, see tools/run_mesen.sh) and the replay is no longer valid.
    local v69 = rd(0x69)
    if last69 and v69 ~= (last69 + 1) % 256 and v69 ~= 0 then DESYNC = (DESYNC or 0) + 1 log("HARNESS DESYNC $69", last69, "->", v69) end
    last69 = v69
    if GOD then wr(0x1008, 0x08) end
    if onGameFrame then onGameFrame() end
    if coroutine.status(co) ~= "dead" then
      local ok, err = coroutine.resume(co)
      if not ok then log("SCRIPT ERROR", err) finish(99) return end
      if coroutine.status(co) == "dead" then finish(#FAIL == 0 and 0 or 1) end
    end
  end)
end
