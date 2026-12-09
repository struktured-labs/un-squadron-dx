-- Scene helpers (TEST ONLY cheats, applied from Lua; nothing here is in any shipped patch):
--   bootToNode(node): title -> player Shin -> world map; when the map task reads the chosen node ($80:B356,
--   LDX $0F1E) we overwrite $0F1E with `node`, so any of the 14 map nodes can be played first.
--   node -> stage id ($AF): 0:00 1:02 2:03 3:04 4:05 5:07 6:06 7:01 8:08 9:0A 10-13:09 (convoy / supply trucks)
--   Money gets $99 poked into $D6 and $D7 before the shop (money is BCD $D7-$D9; the scenes keep this exact poke so
--   replays stay identical); the shop buys the same weapons as boot.lua.
FORCE_NODE = nil
hookBoth(0x00, 0xB356, function() if FORCE_NODE then wr(0x0F1E, FORCE_NODE) end end)
function bootToNode(node, shopSeq)
  FORCE_NODE = node
  for i = 1, 20 do step(30) if i % 2 == 0 then press("start", 4, 4) end end
  for i = 1, 10 do press("b", 6, 50) end
  wr(0xD7, 0x99) wr(0xD6, 0x99)
  for _, b in ipairs(shopSeq or {"down","b","right","right","right","right","b","right","b","b","b","b"}) do press(b, 6, 40) end
  return waitUntil(function() return rd(0xA8) == 0x88 and rd(0xF4) > 0 end, 1200)
end
-- bots (called once per game frame, i = 30-frame chunk, f = 1..30), chosen by UNS_BOT:
--   weave (default): weave vertically, fire 5 of 8 frames, special every ~6 s
--   heavy: weave vertically and drift left/right, fire 5 of 8 frames, special weapon every 24 game frames with the
--          special ammo ($DD) refilled to 50 every frame (TEST ONLY) - keeps explosions and enemies on screen.
--          (Live player shots cap at ~3 whatever the fire pattern: test/firetest.lua.)
BOT = os.getenv("UNS_BOT") or "weave"
function botFrame(i, f)
  held = {} held.y = (f % 8) < 5 if (i % 4) < 2 then held.up = true else held.down = true end
  if BOT == "heavy" then
    wr(0xDD, 50)
    held.b = (gf % 24) < 2
    if (i % 8) < 3 then held.right = true elseif (i % 8) >= 5 then held.left = true end
  elseif i % 6 == 0 and f <= 3 then held.b = true end
end
