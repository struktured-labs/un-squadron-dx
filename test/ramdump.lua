dofile(os.getenv("UNS_LIB")) dofile(os.getenv("UNS_DIR").."/boot.lua")
local sfx = io.open(OUT.."/sfx.log","w")
local dump = nil
emu.addMemoryCallback(function(addr, v)
  if (addr & 1) == 0 then sfx:write(string.format("%d %02x\n", frameNo, v)) sfx:flush() end
end, emu.callbackType.write, 0x0BE0, 0x0BFF, emu.cpuType.snes, emu.memType.snesWorkRam)
function onFrame() if dump then local t={} for a=0,0x1FFF do t[#t+1]=string.char(rd(a)) end dump:write(table.concat(t)) end end
run(function()
  bootToStage()
  log("dump start")
  dump = io.open(OUT.."/ram.bin","wb")
  for i=1,80 do
    for f=1,30 do held={} held.y=(f%4)<2 if (i%4)<2 then held.up=true else held.down=true end if i>=10 and i<=12 and f==1 then held.b=true end step() end
    shot(string.format("p%03d", i))
  end
  dump:close() dump=nil
end)
