dofile(os.getenv("UNS_LIB")) dofile(os.getenv("UNS_DIR").."/boot.lua")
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
watch(0x0D60, 0x0D6F, "D6x")
watch(0x00F4, 0x00F4, "LIV")
watch(0x00AB, 0x00AB, "AB")
watch(0x00D4, 0x00D4, "D4")
watch(0x1008, 0x1008, "P08")
watch(0x1001, 0x1001, "P01")
local dump=nil
function onFrame() if dump then local t={} for a=0,0x1FFF do t[#t+1]=string.char(rd(a)) end dump:write(table.concat(t)) end end
run(function()
  bootToStage()
  on = true
  log("play start") dump=io.open(OUT.."/ram.bin","wb")
  for i=1,40 do
    for f=1,30 do held={} held.y=(f%4)<2 if (i%4)<2 then held.up=true else held.down=true end local P={[8]="a",[9]="b",[10]="b",[11]="x",[12]="b",[13]="l",[14]="b",[15]="r",[16]="b",[17]="select",[18]="b"} if P[i] and f<=4 then held[P[i]]=true if f==1 then log("press",P[i]) end end step() end
    shot(string.format("p%03d", i))
  end
end)
