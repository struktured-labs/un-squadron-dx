dofile(os.getenv("UNS_LIB"))
local function dump(n) local h=io.open(OUT.."/"..n..".bin","wb") local t={} for a=0,0x1FFF do t[#t+1]=string.char(rd(a)) end h:write(table.concat(t)) h:close() end
local POKE = os.getenv("UNS_POKE")
run(function()
  for i=1,20 do step(30) if i % 2 == 0 then press("start", 4, 4) end end
  press("b", 6, 50)
  if POKE then emu.write(0xF6, 0x3F, W) end
  press("b", 6, 50)
  step(60) shot("m00") dump("m00")
  local seq = {"right","right","right","down","down","left","left","up","right","right","right","right","down","down","down","down"}
  for i,b in ipairs(seq) do press(b, 6, 30) shot(string.format("m%02d_%s", i, b)) dump(string.format("m%02d", i)) end
end)
