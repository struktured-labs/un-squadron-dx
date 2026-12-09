-- one-off probe: getState keys, CDL + exec counters over the scripted stage-1 run
GOD = true
dofile(os.getenv("UNS_LIB")) dofile(os.getenv("UNS_DIR").."/boot.lua")
local M = emu.memType.snesMemory
for _, b in ipairs({0x04, 0x84}) do
  emu.addMemoryCallback(function() emu.write(0x1030, 0, W) end, emu.callbackType.exec, b*65536+0xE1BE, b*65536+0xE1BE, emu.cpuType.snes, M)
end
local function dumpTable(name, t, n)
  local h = io.open(OUT .. "/" .. name, "wb")
  local buf = {}
  for i = 0, n - 1 do buf[#buf+1] = string.char(math.min(t[i] or 0, 255)) if #buf >= 65536 then h:write(table.concat(buf)) buf = {} end end
  h:write(table.concat(buf)) h:close()
end
local function dumpCounts(name, t, n)
  local h = io.open(OUT .. "/" .. name, "w")
  for i = 0, n - 1 do local v = t[i] or 0 if v > 0 then h:write(string.format("%06x %d\n", i, v)) end end
  h:close()
end
run(function()
  local st = emu.getState()
  local keys = {} for k, v in pairs(st) do if not k:find("^ppu%.cgram") and not k:find("vram") and not k:find("oam") then keys[#keys+1] = k .. "=" .. tostring(v) end end
  table.sort(keys)
  local h = io.open(OUT .. "/statekeys.txt", "w") h:write(table.concat(keys, "\n")) h:close()
  bootToStage()
  emu.resetAccessCounters()
  for i = 1, 200 do
    for f = 1, 30 do
      held = {} held.y = (f % 8) < 5 if (i % 4) < 2 then held.up = true else held.down = true end
      if i % 6 == 0 and f <= 3 then held.b = true end
      emu.write(0x1008, 0x08, W)
      step()
    end
  end
  local sz = emu.getMemorySize(emu.memType.snesPrgRom)
  dumpCounts("exec.txt", emu.getAccessCounters(emu.memType.snesPrgRom, emu.counterType.execCount), sz)
  dumpTable("cdl.bin", emu.getCdlData(emu.memType.snesPrgRom), sz)
  shot("end")
end)
