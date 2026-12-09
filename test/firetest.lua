-- Which fire pattern maximises live player shots? UNS_PAT: hold | t1 (toggle every frame) | t2 | p58 (5 of 8)
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local pat = os.getenv("UNS_PAT") or "hold"
run(function()
  bootToNode(2)
  local s, n, sb = 0, 0, 0
  for k = 1, 900 do
    held = {}
    if pat == "hold" then held.y = true elseif pat == "t1" then held.y = (gf % 2) == 0 elseif pat == "t2" then held.y = (gf % 4) < 2 else held.y = (gf % 8) < 5 end
    held.b = (gf % 24) < 2
    step()
    local c = 0 for a = 0x1080, 0x13C0, 0x40 do if rd(a) & 0x88 == 0x88 then c = c + 1 end end
    s = s + c n = n + 1
    local e = 0 for a = 0x14C0, 0x1FC0, 0x40 do if rd(a) & 0x80 ~= 0 then e = e + 1 end end sb = sb + e
  end
  log(string.format("PAT %s shots %.2f objects(enemy range) %.2f", pat, s / n, sb / n))
end)
