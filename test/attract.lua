-- Attract/demo must not rumble. Idle through the boot intro onto the title, then
-- through several demo cycles (the game shows "PRESS START" and plays itself).
-- $00A7 is the demo flag (non-zero in the attract loop, 0 in a real game).
-- Also: press Start mid-demo and confirm no leftover pulse on the way out.
dofile(os.getenv("UNS_LIB"))
local M = emu.memType.snesMemory
local R = 0x7EF800
local function rr(o) return emu.read(R + o, M) end

local wrio, latch, shift, mister, mes, mesen = 0xFF, 0, 0, 0, 0, 0
local packets, onFrames, firstPkt = 0, 0, -1
local pktLog = io.open(OUT .. "/packets.csv", "w")
pktLog:write("frame,level,A7,A8,phase\n")
local function onWrio(addr, v) wrio = v & 0xFF end
local function onLatch(addr, v)
  local n = v & 1
  if latch == 1 and n == 0 then shift = 0 mister = 0 end
  latch = n
end
local function onRead()
  local p6 = (wrio >> 6) & 1
  if latch == 0 then
    shift = ((shift << 1) | p6) & 0xFFFF
    if (shift >> 8) == 0x72 then mister = shift & 0xFF end
  end
  mes = ((mes << 1) | p6) & 0xFFFF
  if (mes & 0xFF00) == 0x7200 then mesen = mes & 0xFF mes = 0 packets = packets + 1 end
end
for _, b in ipairs({0x00, 0x80}) do
  emu.addMemoryCallback(onWrio, emu.callbackType.write, b*65536+0x4201, b*65536+0x4201, emu.cpuType.snes, M)
  emu.addMemoryCallback(onLatch, emu.callbackType.write, b*65536+0x4016, b*65536+0x4016, emu.cpuType.snes, M)
  emu.addMemoryCallback(onRead, emu.callbackType.read, b*65536+0x4016, b*65536+0x4016, emu.cpuType.snes, M)
end

local EVN = {"SPECIAL","MEGA","BOOM","HIT","DEATH"}
local evCount = {}
local function A() return (emu.getState()["cpu.a"] or 0) & 0xFF end
local function note(ev)
  evCount[ev] = (evCount[ev] or 0) + 1
  log("event", EVN[ev], "cnt", evCount[ev], "A7", string.format("%02X", rd(0xA7)), "R_POS", rr(0))
end
for _, b in ipairs({0x04, 0x84}) do
  emu.addMemoryCallback(function() note(4) end, emu.callbackType.exec, b*65536+0xE1D5, b*65536+0xE1D5, emu.cpuType.snes, M)
  emu.addMemoryCallback(function() note(5) end, emu.callbackType.exec, b*65536+0xE1EE, b*65536+0xE1EE, emu.cpuType.snes, M)
  emu.addMemoryCallback(function()
    local slot = emu.read(0x7E00F5, M)
    note(emu.read(0x7E00E8 + slot, M) == 0x0A and 2 or 1)
  end, emu.callbackType.exec, b*65536+0xE7BC, b*65536+0xE7BC, emu.cpuType.snes, M)
end
for _, b in ipairs({0x03, 0x83}) do
  emu.addMemoryCallback(function() if A() == 0x43 then note(3) end end, emu.callbackType.exec, b*65536+0xFDE2, b*65536+0xFDE2, emu.cpuType.snes, M)
end

local phase = "boot"
function onFrame()
  local m = mister
  pktLog:write(string.format("%d,%d,%02X,%02X,%s\n", frameNo, m, rd(0xA7), rd(0xA8), phase))
  if m ~= 0 then
    onFrames = onFrames + 1
    if firstPkt < 0 then
      firstPkt = frameNo
      log("FIRST_PACKET", "frame", frameNo, "level", string.format("%02x", m), "phase", phase,
          "A7", string.format("%02X", rd(0xA7)))
    end
  end
  mister = 0
end

run(function()
  -- cycle: title (~3600) -> demo stage (~3960) -> cinematic -> title -> demo ...
  -- two full attract stages were observed to take ~13300 frames; run past a third start.
  local FRAMES = tonumber(os.getenv("UNS_FRAMES") or "18000")
  local a7_on, a7_off = 0, 0
  local demoStages, lastA8, stageAt = 0, 0, {}
  local evInDemo = 0

  for f = 1, FRAMES do
    step()
    local a7, a8 = rd(0xA7), rd(0xA8)
    if a7 ~= 0 then a7_on = a7_on + 1 else a7_off = a7_off + 1 end
    if lastA8 == 0 and a8 == 0x88 and a7 ~= 0 then
      demoStages = demoStages + 1
      stageAt[demoStages] = frameNo
      log("DEMO_STAGE", demoStages, "frame", frameNo, "A7", string.format("%02X", a7))
      if demoStages <= 4 then shot(string.format("demo%d_%05d", demoStages, frameNo)) end
    end
    lastA8 = a8
    if frameNo % 600 == 0 then
      log("mark", "f", frameNo, "phase", phase, "pk", packets, "on", onFrames,
          "A7", string.format("%02X", a7), "A8", string.format("%02X", a8),
          "stages", demoStages)
    end
    if frameNo == 3900 then phase = "title" shot("title") end
    if demoStages >= 1 and phase == "title" then phase = "demo" end
  end

  for _, n in pairs(evCount) do evInDemo = evInDemo + n end
  log("summary", "frames", frameNo, "packets", packets, "onFrames", onFrames,
      "firstPkt", firstPkt, "demoStages", demoStages,
      "A7on", a7_on, "A7off", a7_off, "hookEvents", evInDemo,
      "SPECIAL=" .. (evCount[1] or 0), "BOOM=" .. (evCount[3] or 0),
      "HIT=" .. (evCount[4] or 0), "DEATH=" .. (evCount[5] or 0))
  check("A1 reached the title and at least two demo stages",
        demoStages >= 2 and frameNo >= 10000,
        "stages=" .. demoStages .. " frames=" .. frameNo)
  check("A2 zero rumble packets across the attract loop",
        packets == 0 and onFrames == 0 and firstPkt < 0,
        "packets=" .. packets .. " onFrames=" .. onFrames .. " firstPkt=" .. firstPkt)
  check("A3 $00A7 was non-zero for the attract loop (and never during a real game here)",
        a7_on > 1000, "A7on=" .. a7_on)
  -- hook events may still fire (the demo plays the game); they must not start a pulse
  check("A4 demo hook events did not start a pulse",
        rr(0) == 0 and rr(5) == 0, "R_POS=" .. rr(0) .. " R_CNT=" .. rr(5) .. " ev=" .. evInDemo)

  -- leave mid-demo: wait until we are in a demo stage, press Start, confirm flush
  if rd(0xA8) ~= 0x88 or rd(0xA7) == 0 then
    -- if the long idle ended in a cinematic, continue until the next demo
    local got = false
    for i = 1, 4000 do
      step()
      if rd(0xA7) ~= 0 and rd(0xA8) == 0x88 then got = true break end
    end
    check("A5 reached a demo stage for the Start-exit test", got, "A7=" .. string.format("%02X", rd(0xA7)))
  else
    check("A5 already in a demo stage for the Start-exit test", true, "")
  end
  shot("before_start")
  phase = "leave"
  local pk = packets
  press("start", 6, 4)
  step(180)
  shot("after_start")
  log("after Start", "A7", string.format("%02X", rd(0xA7)), "A8", string.format("%02X", rd(0xA8)),
      "R_POS", rr(0), "R_OFF", rr(2), "R_DEMO", rr(14), "new packets", packets - pk)
  check("A6 Start out of demo leaves no pulse and adds no rumble packets",
        rr(0) == 0 and packets == pk,
        "R_POS=" .. rr(0) .. " dpk=" .. (packets - pk) .. " A7=" .. string.format("%02X", rd(0xA7)))
  pktLog:close()
end)
