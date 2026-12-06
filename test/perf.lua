-- Lag-frame count (NMI taking the game's lag path at $00:8247) over a fixed scripted stage-1 run with test cheats.
GOD = true
dofile(os.getenv("UNS_LIB")) dofile(os.getenv("UNS_DIR").."/boot.lua")
local M = emu.memType.snesMemory
local lag, nmis, on = 0, 0, false
for _, b in ipairs({0x00, 0x80}) do
  emu.addMemoryCallback(function() if on then lag = lag + 1 end end, emu.callbackType.exec, b*65536+0x8247, b*65536+0x8247, emu.cpuType.snes, M)
  emu.addMemoryCallback(function() if on then nmis = nmis + 1 end end, emu.callbackType.exec, b*65536+0x8231, b*65536+0x8231, emu.cpuType.snes, M)
end
for _, b in ipairs({0x04, 0x84}) do
  emu.addMemoryCallback(function() emu.write(0x1030, 0, W) end, emu.callbackType.exec, b*65536+0xE1BE, b*65536+0xE1BE, emu.cpuType.snes, M)
end
run(function()
  bootToStage()
  on = true
  for i = 1, 200 do
    for f = 1, 30 do
      held = {} held.y = (f % 8) < 5 if (i % 4) < 2 then held.up = true else held.down = true end
      if i % 6 == 0 and f <= 3 then held.b = true end
      emu.write(0x1008, 0x08, W)
      step()
    end
  end
  on = false
  log(string.format("PERF nmis=%d lag=%d (%.1f%%)", nmis, lag, 100 * lag / math.max(nmis, 1)))
end)
