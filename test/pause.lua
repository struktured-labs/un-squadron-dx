dofile(os.getenv("UNS_LIB")) dofile(os.getenv("UNS_DIR").."/boot.lua")
local function dump(n) local h=io.open(OUT.."/"..n..".bin","wb") local t={} for a=0,0x1FFF do t[#t+1]=string.char(rd(a)) end h:write(table.concat(t)) h:close() end
run(function()
  -- attract demo check: idle on title for 60 s, screenshot every 5 s
  for i=1,6 do step(30) end
  for i=1,12 do step(300) shot(string.format("t%02d", i)) end
  emu.reset()
  step(10)
  bootToStage(true)
  step(30) dump("u0") step(5) dump("u1")
  press("start", 4, 30) dump("p0") check("P1 Start pauses ($A9 = $88)", rd(0xA9) == 0x88) step(30) dump("p1") shot("paused")
  press("start", 4, 30) dump("u2") check("P2 Start unpauses ($A9 = 0)", rd(0xA9) == 0) step(5) dump("u3")
end)
