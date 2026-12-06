GOD = true
dofile(os.getenv("UNS_LIB")) dofile(os.getenv("UNS_DIR").."/boot.lua")
-- page-level WRAM write map + ROM-read check of the candidate code area (bank 09 tail)
local pages = {}
emu.addMemoryCallback(function(addr, v) local p = (addr - 0x7E0000) >> 8 pages[p] = (pages[p] or 0) + 1 end, emu.callbackType.write, 0x7E0000, 0x7FFFFF, emu.cpuType.snes, emu.memType.snesMemory)
local romReads = 0
local firstRead = nil
for _,b in ipairs({0x09,0x89}) do
  emu.addMemoryCallback(function(addr) romReads = romReads + 1 if not firstRead then firstRead = string.format("%06x f%d", addr, frameNo) end end, emu.callbackType.read, b*65536+0xFD20, b*65536+0xFFFF, emu.cpuType.snes, emu.memType.snesMemory)
end
for _,b in ipairs({0x04,0x84}) do
  emu.addMemoryCallback(function() if GOD then emu.write(0x1030, 0, W) end end, emu.callbackType.exec, b*65536+0xE1BE, b*65536+0xE1BE, emu.cpuType.snes, emu.memType.snesMemory)
end
run(function()
  bootToStage()
  for i=1,400 do
    for f=1,30 do
      held={} held.y=(f%8)<5 if (i%4)<2 then held.up=true else held.down=true end
      if i%6==0 and f<=3 then held.b=true end
      if i%40==20 and f<=3 then held.x=true end
      emu.write(0x1008, 0x08, W)
      step()
    end
  end
  local h = io.open(OUT.."/pages.txt","w")
  for p=0,0x1FF do h:write(string.format("%05x %d\n", p*256, pages[p] or 0)) end
  h:close()
  log("bank09 tail reads", romReads, tostring(firstRead))
end)
