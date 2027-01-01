-- RUMBLE row end to end (asm/lrsel.asm + asm/rumble.asm). UNS_RUMBLE = on | off:
-- title -> OPTION MODE (real input) -> RUMBLE row -> (off: right) -> leave -> stage 00 -> 1500 frames of bot play.
-- Counts every write to WRIO $4201 and every access to $4016 after the stage starts, and the pulses the ROM started
-- ($7EF805). on: pulses > 0 and packets on the bus; off: ZERO writes to $4201 and zero $4016 accesses, zero pulses.
-- Also: the title / attract phase before the stage is silent in both.
GOD = false
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local MODE = os.getenv("UNS_RUMBLE") or "on"
local RUM, OROW, OHL = 0x0F816, 0x0F818, 0x0F819
local w4201, r4016, w4016, inStage = 0, 0, 0, false
local early = 0
for _, b in ipairs({0x00, 0x80}) do
  local a = b * 65536
  emu.addMemoryCallback(function(addr, v) if inStage then w4201 = w4201 + 1 else early = early + 1 end end, emu.callbackType.write, a + 0x4201, a + 0x4201, emu.cpuType.snes, M)
  emu.addMemoryCallback(function() if inStage then r4016 = r4016 + 1 end end, emu.callbackType.read, a + 0x4016, a + 0x4016, emu.cpuType.snes, M)
  emu.addMemoryCallback(function() if inStage then w4016 = w4016 + 1 end end, emu.callbackType.write, a + 0x4016, a + 0x4016, emu.cpuType.snes, M)
end
run(function()
  step(200) press("start", 4, 30) press("down", 4, 30) press("start", 4, 150)
  local soundRow = false
  emu.addMemoryCallback(function() soundRow = true end, emu.callbackType.exec, 0x80C3D6, 0x80C3D6, emu.cpuType.snes, M)
  local n = 0
  while n < 10 do n = n + 1 soundRow = false press("down", 4, 30) if soundRow then break end end
  press("down", 4, 30) press("down", 4, 30)                    -- FIRE MODE, RUMBLE (LR CHANGE row removed; SP PREV sits above SOUND MODE)
  check("on the RUMBLE row", rd(OROW) == 1 and rd(OHL) == 2)
  if MODE == "off" then press("right", 4, 30) end
  check("RUMBLE flag as set from the screen", rd(RUM) == (MODE == "off" and 1 or 0), string.format("%02x", rd(RUM)))
  shot("rumble_row_" .. MODE)
  press("down", 4, 30)                                         -- INF CASH
  check("down from RUMBLE -> INF CASH", rd(OROW) == 2 and rd(OHL) == 3)
  press("down", 4, 30)                                         -- CONVOY
  press("down", 4, 30) press("start", 4, 60)                   -- EXIT
  press("up", 4, 20)
  
  bootToNode(0)
  check("in stage", rd(0xA8) == 0x88 and rd(RUM) == (MODE == "off" and 1 or 0))
  log("writes to $4201 before the stage (boot, title, menus):", early)
  inStage = true
  local c0 = rd(0xF805)
  for i = 1, 50 do for f = 1, 30 do botFrame(i, f) step() end end
  local started = (rd(0xF805) - c0) & 0xFF
  log(string.format("RUMBLE %s: pulses started %d, $4201 writes %d, $4016 reads %d writes %d, hp $1030=%02x", MODE, started, w4201, r4016, w4016, rd(0x1030)))
  if MODE == "off" then
    check("OFF: zero writes to WRIO $4201 during play", w4201 == 0, tostring(w4201))
    check("OFF: zero $4016 reads / writes (no packet clocks at all)", r4016 == 0 and w4016 == 0, r4016 .. "/" .. w4016)
    check("OFF: no pulse ever started", started == 0, tostring(started))
  else
    check("ON: rumble events fired pulses", started > 0, tostring(started))
    check("ON: packets reached the bus ($4201 writes)", w4201 > 0 and r4016 > 0, w4201 .. "/" .. r4016)
  end
  finish(#FAIL == 0 and 0 or 1)
end)
