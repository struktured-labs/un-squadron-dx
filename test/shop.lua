dofile(os.getenv("UNS_LIB"))
run(function()
  for i=1,20 do step(30) if i % 2 == 0 then press("start", 4, 4) end end
  for i=1,10 do press("b", 6, 50) end
  emu.write(0xD7, 0x99, W) emu.write(0xD6, 0x99, W)
  local seq={"down","b","b","right","right","right","right","right","b","b","b","b"}
  for i,b in ipairs(seq) do press(b, 6, 40) shot(string.format("c%02d_%s", i, b)) end
  step(200) shot("g1") step(100) shot("g2")
end)
