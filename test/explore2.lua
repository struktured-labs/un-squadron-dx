dofile(os.getenv("UNS_LIB")) dofile(os.getenv("UNS_DIR").."/boot.lua")
GOD = true
local wl = io.open(OUT.."/watch.log","w")
local on = false
local function pcs() local s=emu.getState() return string.format("%02x:%04x", s["cpu.k"] or 0, s["cpu.pc"] or 0) end
local function watch(lo, hi, tag, evenOnly)
  emu.addMemoryCallback(function(addr, v)
    if not on then return end
    if evenOnly and (addr & 1) == 1 then return end
    wl:write(string.format("%d %s %04x=%02x pc=%s\n", frameNo, tag, addr & 0xFFFF, v, pcs())) wl:flush()
  end, emu.callbackType.write, lo, hi, emu.cpuType.snes, emu.memType.snesWorkRam)
end
watch(0x0BE0, 0x0C5F, "SFX", true)
watch(0x00F4, 0x00F4, "LIV")
watch(0x1030, 0x1030, "DGR")
local function caller(tag, long)
  return function()
    local st=emu.getState() local a=(st["cpu.a"] or 0) & 0xFF
    if a==0x30 or a==0x43 or a==0x3b or a==0x0b or a==0x35 then
      local sp=st["cpu.sp"] or 0
      local r1=emu.read(sp+1, emu.memType.snesMemory) local r2=emu.read(sp+2, emu.memType.snesMemory) local r3=long and emu.read(sp+3, emu.memType.snesMemory) or -1
      wl:write(string.format("%d CALL %s a=%02x ret=%02x:%02x%02x\n", frameNo, tag, a, r3, r2, r1))
    end
  end
end
for _,b in ipairs({0x00,0x80}) do emu.addMemoryCallback(caller("8709",false), emu.callbackType.exec, b*65536+0x8709, b*65536+0x8709, emu.cpuType.snes, emu.memType.snesMemory) end
for _,b in ipairs({0x03,0x83}) do
  emu.addMemoryCallback(caller("FDDF",true), emu.callbackType.exec, b*65536+0xFDDF, b*65536+0xFDDF, emu.cpuType.snes, emu.memType.snesMemory)
  emu.addMemoryCallback(caller("FE08",true), emu.callbackType.exec, b*65536+0xFE08, b*65536+0xFE08, emu.cpuType.snes, emu.memType.snesMemory)
end
for _,b in ipairs({0x04,0x84}) do
  emu.addMemoryCallback(function() if GOD then emu.write(0x1030, 0, W) end end, emu.callbackType.exec, b*65536+0xE1BE, b*65536+0xE1BE, emu.cpuType.snes, emu.memType.snesMemory)
  emu.addMemoryCallback(function() wl:write(string.format("%d DEATH-E0AE\n", frameNo)) end, emu.callbackType.exec, b*65536+0xE0AE, b*65536+0xE0AE, emu.cpuType.snes, emu.memType.snesMemory)
  emu.addMemoryCallback(function() wl:write(string.format("%d HIT-E1D5 energy=%d\n", frameNo, rd(0x1008))) end, emu.callbackType.exec, b*65536+0xE1D5, b*65536+0xE1D5, emu.cpuType.snes, emu.memType.snesMemory)
end
run(function()
  bootToStage()
  on = true
  log("play start")
  for i=1,400 do
    for f=1,30 do
      held={} held.y=(f%8)<5 if (i%4)<2 then held.up=true else held.down=true end
      if i%6==0 and f<=3 then held.b=true end
      if i%40==20 and f<=3 then held.x=true end
      if GOD then emu.write(0x1008, 0x08, W) end
      if f==1 and held.b then wl:write(string.format("%d PRESS-B\n", frameNo)) end
      step()
    end
    if i%4==0 then shot(string.format("p%03d", i)) end
  end
end)
