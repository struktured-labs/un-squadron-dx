-- Boot to stage 1 with Shin; give money in the shop and buy Bomb (50 pcs) and Mega Crush (1 pc).
-- (test-only RAM poke: money $D6/$D7 BCD)
function bootToStage(noWeapons)
  for i=1,20 do step(30) if i % 2 == 0 then press("start", 4, 4) end end
  for i=1,10 do press("b", 6, 50) end
  local seq
  if noWeapons then seq={"right","right","right","right","right","down","b","b","b","b"}
  else
    emu.write(0xD7, 0x99, W) emu.write(0xD6, 0x99, W)
    seq={"down","b","right","right","right","right","b","right","b","b","b","b"}
  end
  for i,b in ipairs(seq) do press(b, 6, 40) end
  waitUntil(function() return rd(0x1030) == 0 and rd(0xF4) > 0 end, 600)
  step(60)
end
