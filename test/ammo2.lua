dofile(os.getenv("UNS_LIB")) dofile(os.getenv("UNS_DIR").."/boot.lua")
local wl = io.open(OUT.."/watch.log","w")
local on=false
local function pcs() local s=emu.getState() return string.format("%02x:%04x", s["cpu.k"] or 0, s["cpu.pc"] or 0) end
emu.addMemoryCallback(function(addr, v) if on then wl:write(string.format("%d %04x=%02x pc=%s\n", frameNo, addr & 0xFFFF, v, pcs())) wl:flush() end end, emu.callbackType.write, 0x00D8, 0x00EF, emu.cpuType.snes, emu.memType.snesWorkRam)
emu.addMemoryCallback(function(addr, v) if on and (addr&1)==0 then wl:write(string.format("%d SFX %02x pc=%s\n", frameNo, v, pcs())) end end, emu.callbackType.write, 0x0BE0, 0x0C5F, emu.cpuType.snes, emu.memType.snesWorkRam)
run(function()
  bootToStage()
  step(60) on=true
  wl:write(frameNo.." PRESS B\n") press("b", 3, 60)
  step(150)
  wl:write(frameNo.." PRESS X\n") press("x", 3, 30)
  wl:write(frameNo.." PRESS B\n") press("b", 3, 30)
  step(60)
end)
