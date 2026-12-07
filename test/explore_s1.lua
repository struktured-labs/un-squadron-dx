GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua")
function boot()
  for i=1,20 do step(30) if i % 2 == 0 then press("start", 4, 4) end end
  for i=1,10 do press("b", 6, 50) end
  wr(0xD7, 0x99) wr(0xD6, 0x99)
  local seq={"down","b","right","right","right","right","b","right","b","b","b","b"}
  for i,b in ipairs(seq) do press(b, 6, 40) end
  waitUntil(function() return rd(0x1030) == 0 and rd(0xF4) > 0 end, 600)
end
function botFrame(i, f)
  held = {} held.y = (f % 8) < 5 if (i % 4) < 2 then held.up = true else held.down = true end
  if i % 6 == 0 and f <= 3 then held.b = true end
end
run(function()
  boot()
  local i = 0
  while rd(0xA8) == 0x88 do i = i + 1 for f = 1, 30 do botFrame(i, f) step() if rd(0xA8) ~= 0x88 then break end end end log("stage over")
  held = {}
  for k = 1, 40 do step(20) shot(string.format("q%05d", gf)) dumpWram(string.format("q%05d", gf)) end
  local seq = {"right","right","down","down","up","up","left","up","right","right","right","right"}
  for k, b in ipairs(seq) do press(b, 6, 30) shot(string.format("r%02d_%s", k, b)) dumpWram(string.format("r%02d", k)) end
end)
