-- UN Squadron rumble verification (Mesen2, headless). Bus-level decode of the port-1 rumble packets the way the
-- MiSTer SNES core (rtl/ioport.sv) and Mesen2's SnesRumbleController see them, compared with game events detected
-- independently at the hook sites (exec callbacks + game RAM), plus RAM-ownership and silence checks.
SCENARIO = os.getenv("UNS_SCENARIO") or "stage"
GOD = SCENARIO ~= "death"
dofile(os.getenv("UNS_LIB")) dofile(os.getenv("UNS_DIR").."/boot.lua")
local M = emu.memType.snesMemory
local R = 0x7EF800
local function rr(o) return emu.read(R + o, M) end
local EVN = {"SPECIAL", "MEGA", "BOOM", "HIT", "DEATH"}
-- expected first packet level per event (envelope first level after the ROM's floor/cap)
local function limit(l) local s, w = l >> 4, l & 15 if w > 10 then w = 10 end if w < 6 then w = 6 end if s > 12 then s = 12 end if s < 8 then s = 8 end return s * 16 + w end
local FIRST = {limit(0x88), limit(0xAA), limit(0xFF), limit(0xCA), limit(0xFF)}
local LEN = {10, 30, 28, 24, 40}
-- ---- bus decoder ----
local wrio, latch, shift, mister, mes, mesen = 0xFF, 0, 0, 0, 0, 0
local wrioBad, packets, framePackets, clocksSinceLatch = 0, 0, 0, 0
local pktLog = io.open(OUT .. "/packets.csv", "w") pktLog:write("frame,level_mister,level_mesen,gameplay\n")
local busyClk, lines = 0, {}
local function onWrio(addr, v) wrio = v & 0xFF if (v & 0x80) == 0 then wrioBad = wrioBad + 1 end
  if v ~= 0xFF then if (emu.read(0x004212, M) & 1) ~= 0 then busyClk = busyClk + 1 end local sl = emu.getState()["ppu.scanline"] or -1 lines[sl] = (lines[sl] or 0) + 1 end end
local function onLatch(addr, v) local n = v & 1 if latch == 1 and n == 0 then shift = 0 mister = 0 clocksSinceLatch = 0 end latch = n end
local function onRead()
  local p6 = (wrio >> 6) & 1
  clocksSinceLatch = clocksSinceLatch + 1
  if latch == 0 then shift = ((shift << 1) | p6) & 0xFFFF if (shift >> 8) == 0x72 then mister = shift & 0xFF end end
  mes = ((mes << 1) | p6) & 0xFFFF
  if (mes & 0xFF00) == 0x7200 then mesen = mes & 0xFF mes = 0 packets = packets + 1 framePackets = framePackets + 1 end
end
for _, b in ipairs({0x00, 0x80}) do
  emu.addMemoryCallback(onWrio, emu.callbackType.write, b*65536+0x4201, b*65536+0x4201, emu.cpuType.snes, M)
  emu.addMemoryCallback(onLatch, emu.callbackType.write, b*65536+0x4016, b*65536+0x4016, emu.cpuType.snes, M)
  emu.addMemoryCallback(onRead, emu.callbackType.read, b*65536+0x4016, b*65536+0x4016, emu.cpuType.snes, M)
end
-- auto-joypad latch also clears the MiSTer level: model it at every frame start (auto-read runs each frame)
-- (Mesen exposes no callback for the auto-read; the ROM re-sends every frame, so we clear at frame start)
-- ---- rumble RAM ownership: only the ROM helper ($89:FD40-$89:FFFF) may write $7EF800-$7EF80F ----
local foreign = {}
emu.addMemoryCallback(function(addr, v)
  local st = emu.getState() local k, pc = st["cpu.k"] or 0, st["cpu.pc"] or 0
  if not ((k == 0x89 or k == 0x09) and pc >= 0xFD40) then if #foreign < 5 then foreign[#foreign+1] = string.format("f%d %06x<-%02x pc=%02x:%04x", frameNo, addr, v, k, pc) end end
end, emu.callbackType.write, R, R + 15, emu.cpuType.snes, M)
-- ---- independent event detection at the hook sites ----
local pulseEndBy = -1
local EV = {n = 0, by = {}, started = 0, mismatch = 0, bad = {}}
local pend = nil
local starts = {}
local function enter(ev) pend = {ev = ev, cnt = rr(5), pos = rr(0), rank = rr(1), cd = rr(9), paused = (emu.read(0x7E00A9, M) & 0x80) ~= 0} end
local function leave()
  if not pend then return end
  local p = pend pend = nil
  EV.n = EV.n + 1 EV.by[p.ev] = (EV.by[p.ev] or 0) + 1
  local want = not p.paused and p.cd == 0 and (p.pos == 0 or p.ev > p.rank)
  local started = rr(5) ~= p.cnt
  local ok = want == started
  if started then
    EV.started = EV.started + 1
    ok = ok and rr(6) == p.ev and rr(1) == p.ev
    for _, o in ipairs(starts) do if not o.done and o.ev < p.ev then o.superseded = true end end
    starts[#starts+1] = {frame = frameNo, ev = p.ev, seen = false}
    pulseEndBy = math.max(pulseEndBy, frameNo + 3 + LEN[p.ev])
    log("event", EVN[p.ev], "pulse started")
  else
    log("event", EVN[p.ev], "no new pulse (running rank " .. p.rank .. ", cd " .. p.cd .. ")")
  end
  if not ok then EV.mismatch = EV.mismatch + 1 if #EV.bad < 6 then EV.bad[#EV.bad+1] = string.format("f%d %s want=%s started=%s", frameNo, EVN[p.ev], tostring(want), tostring(started)) end end
end
local function A() return (emu.getState()["cpu.a"] or 0) & 0xFF end
for _, b in ipairs({0x04, 0x84}) do
  emu.addMemoryCallback(function() enter(4) end, emu.callbackType.exec, b*65536+0xE1D5, b*65536+0xE1D5, emu.cpuType.snes, M)
  emu.addMemoryCallback(leave, emu.callbackType.exec, b*65536+0xE1DA, b*65536+0xE1DA, emu.cpuType.snes, M)
  emu.addMemoryCallback(function() enter(5) end, emu.callbackType.exec, b*65536+0xE1EE, b*65536+0xE1EE, emu.cpuType.snes, M)
  emu.addMemoryCallback(leave, emu.callbackType.exec, b*65536+0xE1F3, b*65536+0xE1F3, emu.cpuType.snes, M)
  emu.addMemoryCallback(function() local slot = emu.read(0x7E00F5, M) enter(emu.read(0x7E00E8 + slot, M) == 0x0A and 2 or 1) end, emu.callbackType.exec, b*65536+0xE7BC, b*65536+0xE7BC, emu.cpuType.snes, M)
  emu.addMemoryCallback(leave, emu.callbackType.exec, b*65536+0xE7C2, b*65536+0xE7C2, emu.cpuType.snes, M)
  -- GOD (test only): never in DANGER when a hit is checked, energy kept up
  emu.addMemoryCallback(function() if GOD then emu.write(0x1030, 0, W) end end, emu.callbackType.exec, b*65536+0xE1BE, b*65536+0xE1BE, emu.cpuType.snes, M)
end
for _, b in ipairs({0x03, 0x83}) do
  emu.addMemoryCallback(function() if A() == 0x43 then enter(3) end end, emu.callbackType.exec, b*65536+0xFDE2, b*65536+0xFDE2, emu.cpuType.snes, M)
  emu.addMemoryCallback(leave, emu.callbackType.exec, b*65536+0xFDE8, b*65536+0xFDE8, emu.cpuType.snes, M)
end
-- ---- per frame ----
local phase = "boot"
local FR = {gp = 0, quietBad = 0, quietBadAt = {}, pausePkts = 0, runBad = 0, maxRun = 0, run = 0, levels = {}, onFrames = 0, firstBad = 0, firstBadAt = {}, offMissing = 0}
local lastNonzero = -999
local wasOn = false
function onFrame()
  local m = mister
  local gp = phase == "play"
  pktLog:write(string.format("%d,%d,%d,%d\n", frameNo, m, mesen, gp and 1 or 0))
  local paused = (emu.read(0x7E00A9, M) & 0x80) ~= 0
  if m ~= 0 then
    FR.onFrames = FR.onFrames + 1 FR.levels[m] = (FR.levels[m] or 0) + 1 FR.run = FR.run + 1
    if FR.run > FR.maxRun then FR.maxRun = FR.run end
    if not gp then FR.quietBad = FR.quietBad + 1 if #FR.quietBadAt < 5 then FR.quietBadAt[#FR.quietBadAt+1] = phase .. "@" .. frameNo end end
    if paused then FR.pausePkts = FR.pausePkts + 1 end
    if frameNo > pulseEndBy then FR.runBad = FR.runBad + 1 end
    lastNonzero = frameNo
  else
    FR.run = 0
    -- Mesen-style receivers keep the last level: an off packet must follow within 2 frames
    if wasOn and mesen ~= 0 and frameNo - lastNonzero > 2 then FR.offMissing = FR.offMissing + 1 end
  end
  wasOn = (m ~= 0) or (wasOn and mesen ~= 0)
  -- a started pulse must reach the pad within 2 frames with the expected first level
  for _, st in ipairs(starts) do
    if not st.done then
      if frameNo >= st.frame and m ~= 0 and m == FIRST[st.ev] then st.seen = true end
      if frameNo > st.frame + 2 then st.done = true if not st.seen and not st.superseded then FR.firstBad = FR.firstBad + 1 if #FR.firstBadAt < 5 then FR.firstBadAt[#FR.firstBadAt+1] = string.format("%s f%d not seen at %02x (last %02x)", EVN[st.ev], st.frame, FIRST[st.ev], m) end end end
    end
  end
  -- the core clears at each latch: the next frame starts at 0 unless the ROM re-sends
  mister = 0
  framePackets = 0
end
local shots = 0
local function evshot(tag) shots = shots + 1 if shots <= 40 then shot(string.format("ev%02d_%s", shots, tag)) end end
local lastCnt = 0
run(function()
  -- boot + menus: nothing may rumble
  phase = "menu"
  bootToStage(SCENARIO == "death")
  phase = "play"
  if SCENARIO == "death" then
    -- no cheats: weave and shoot until shot down
    for f = 1, 60 * 240 do
      held = {} held.y = (f % 8) < 5 if (f % 120) < 60 then held.up = true else held.down = true end
      step()
      if rr(5) ~= lastCnt then lastCnt = rr(5) step(2) evshot(EVN[rr(6)] or "?") end
      if (EV.by[5] or 0) > 0 then break end
    end
    step(60) shot("after_death")
    log("events", "hooks", EV.n, "started", EV.started, "HIT=" .. (EV.by[4] or 0), "DEATH=" .. (EV.by[5] or 0))
    check("D1 death event pulses and reaches the pad", (EV.by[5] or 0) > 0 and EV.mismatch == 0 and FR.firstBad == 0, table.concat(FR.firstBadAt, "; ") .. table.concat(EV.bad, "; "))
    check("D2 no rumble without a recent pulse; off packets", FR.runBad == 0 and FR.offMissing == 0 and wrioBad == 0 and #foreign == 0, "runBad " .. FR.runBad .. " offMissing " .. FR.offMissing)
    step(600) shot("after_death_10s")
    check("D3 no rumble after death sequence (map/shop)", FR.runBad == 0, "")
    pktLog:close()
    return
  end
  log("stage start", "packets so far", packets)
  check("R1 no rumble on title/intro/menus/shop", FR.quietBad == 0, table.concat(FR.quietBadAt, " "))
  local pausedDone = false
  for i = 1, 400 do
    for f = 1, 30 do
      held = {} held.y = (f % 8) < 5 if (i % 4) < 2 then held.up = true else held.down = true end
      if i % 6 == 0 and f <= 3 then held.b = true end
      if i % 40 == 20 and f <= 3 then held.r = true end
      if GOD then emu.write(0x1008, 0x08, W) end
      step()
      if rr(5) ~= lastCnt then lastCnt = rr(5) step(2) evshot(EVN[rr(6)] or "?") end
    end
    -- pause test once, mid-pulse if possible
    if not pausedDone and i >= 30 and rr(0) ~= 0 then
      pausedDone = true
      log("pause test: pausing with a pulse running, level", string.format("%02x", rr(7)))
      phase = "pause"
      press("start", 4, 4)
      local pk = packets
      step(4)
      local afterOff = packets
      step(60) shot("paused")
      check("R5 pause stops rumble", FR.pausePkts <= 2 and rr(0) == 0, "packets while paused (incl. off) " .. (packets - pk))
      phase = "play"
      press("start", 4, 4)
    end
    if (EV.by[3] or 0) > 0 and rr(0) == 0 and i > 60 and emu.read(0x7E00F4, M) > 0 then
      -- boss went down: wait for the tally, then stop the scripted run
      if not bossDoneAt then bossDoneAt = i log("big explosion(s) seen, finishing stage") end
    end
    if bossDoneAt and i > bossDoneAt + 20 then break end
  end
  -- results
  log("events", "hooks", EV.n, "started", EV.started, "by", "SPECIAL=" .. (EV.by[1] or 0), "MEGA=" .. (EV.by[2] or 0), "BOOM=" .. (EV.by[3] or 0), "HIT=" .. (EV.by[4] or 0), "DEATH=" .. (EV.by[5] or 0))
  local lv = {} for k, v in pairs(FR.levels) do lv[#lv+1] = string.format("%02x:%d", k, v) end table.sort(lv)
  log("bus", "packets", packets, "rumble frames", FR.onFrames, "max run", FR.maxRun, "levels", table.concat(lv, " "))
  check("R2 hook decision matches independent event check", EV.mismatch == 0 and EV.n > 0, table.concat(EV.bad, "; "))
  check("R3 every started pulse reaches the pad (MiSTer decode) within 2 frames at its level", FR.firstBad == 0, table.concat(FR.firstBadAt, "; "))
  check("R4 no rumble without a recent pulse start; max run <= 90", FR.runBad == 0 and FR.maxRun <= 90, "runBad " .. FR.runBad .. " maxRun " .. FR.maxRun)
  check("R6 WRIO bit 7 never cleared", wrioBad == 0, "bad " .. wrioBad)
  local ls = {} for k, v in pairs(lines) do ls[#ls+1] = k end table.sort(ls)
  check("R12 no packet bit written while auto-joypad is reading", busyClk == 0, "busy " .. busyClk .. ", packet scanlines " .. tostring(ls[1]) .. ".." .. tostring(ls[#ls]))
  check("R7 rumble RAM written only by the ROM helper", #foreign == 0, table.concat(foreign, " "))
  check("R8 pulses end with off packets (Mesen-style receivers)", FR.offMissing == 0, "missing " .. FR.offMissing)
  check("R9 events covered: special, mega, boom, hit", (EV.by[1] or 0) > 0 and (EV.by[2] or 0) > 0 and (EV.by[3] or 0) > 0 and (EV.by[4] or 0) > 0)
  pktLog:close()
end)
