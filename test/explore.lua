dofile(os.getenv("UNS_LIB"))
local sfx = io.open(OUT.."/sfx.log","w")
emu.addMemoryCallback(function(addr, v)
  if (addr & 1) == 0 then sfx:write(string.format("%d %02x\n", frameNo, v)) sfx:flush() end
end, emu.callbackType.write, 0x0BE0, 0x0BFF, emu.cpuType.snes, emu.memType.snesWorkRam)
run(function()
  for i=1,20 do step(30) if i % 2 == 0 then press("start", 4, 4) end end
  shot("s000")
  local seq={"b","b","b","b","b","b","b","b","b","b","b","down","right","right","right","right","right","b","b","b","b","b","b","b"}
  for i,b in ipairs(seq) do press(b, 6, 50) shot(string.format("s%03d_%s", i, b)) end
  -- play: hold fire, weave
  for i=1,60 do
    for f=1,30 do held={} held.y=(f%4)<2 held.b=(f%4)<2 if (i%4)<2 then held.up=true else held.down=true end step() end
    if i%3==0 then shot(string.format("p%03d", i)) end
  end
end)
