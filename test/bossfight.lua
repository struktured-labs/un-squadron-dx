-- Aggressive full-stage run (TEST ONLY cheats: God mode, special ammo refill, Mega Crush selected by RAM poke).
-- Plays map node UNS_NODE from the start through the boss until the stage ends (or UNS_GF game frames), keyed to
-- game frames (test/glib.lua), so every build sees the same input on the same game frame. Writes per game frame:
--   OUT/frames.csv  gf, lag NMIs before this game frame completed, CPU load (fraction of a 60 Hz frame),
--                   live objects, OAM sprites used ($B7), boss-ish HP (largest enemy HP on screen), player x/y
-- and a state hash every 60 game frames (frames.csv column 'h', 0 otherwise) to prove builds replay identically.
-- UNS_GAMER=1 pokes difficulty 3 (GAMER) into the option byte $7EFFD6 before the game starts.
-- UNS_SHOTS=n: screenshot every n game frames (0 = none); always one at each new load maximum after gf 600.
--
-- Bot: fires the vulcan 5 of every 8 frames (the most live shots the game allows), the selected special every
-- 24 frames (ammo refilled), Mega Crush every 360 frames (slot selected by poking $D4), and steers toward the
-- enemy with the most HP, staying ~90 px to its left at the same height, so bosses and their bullets and
-- explosions stay on screen.
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local node = tonumber(os.getenv("UNS_NODE") or "9")
local maxgf = tonumber(os.getenv("UNS_GF") or "20000")
local gamer = os.getenv("UNS_GAMER") == "1"
local shotEvery = tonumber(os.getenv("UNS_SHOTS") or "0")
local csv = io.open(OUT .. "/frames.csv", "w")
csv:write("gf,lag,load,objs,spr,bosshp,px,py,h\n")

local function s16(v) if v >= 0x8000 then return v - 0x10000 end return v end
local function enemies()
  local best, bhp, n = nil, 0, 0
  for s = 0x1000, 0x1FC0, 0x40 do
    if rd(s) & 0x80 ~= 0 then
      n = n + 1
      if s >= 0x1400 then local hp = rd(s + 0x18) if hp > bhp then bhp, best = hp, s end end
    end
  end
  return best, bhp, n
end
local function hash()
  local h = 0
  for a = 0x1000, 0x1FFF, 3 do h = (h * 31 + rd(a)) % 2147483647 end
  for a = 0xCD, 0xDC do h = (h * 31 + rd(a)) % 2147483647 end
  return h
end
local megaSlot, normSlot = nil, nil
local function slots()
  megaSlot, normSlot = nil, nil
  for k = 0, 10 do local id = rd(0xE8 + k) if id ~= 0xFF then if id == 0x0A then megaSlot = megaSlot or k else normSlot = normSlot or k end end end
end
local function botFrameAggro(t)
  held = {}
  held.y = (gf % 8) < 5
  for k = 0, 10 do if rd(0xE8 + k) ~= 0xFF then wr(0xDD + k, 50) end end
  local ph = t % 360
  if megaSlot and ph < 12 then wr(0xD4, megaSlot) held.b = ph >= 2 and ph < 4
  else if normSlot and ph == 12 then wr(0xD4, normSlot) end held.b = (gf % 24) < 2 end
  local tgt, hp = enemies()
  local px, py = s16(rd16(0x1011)), s16(rd16(0x1014))
  local tx, ty
  if tgt then tx, ty = s16(rd16(tgt + 0x11)) - 90, s16(rd16(tgt + 0x14))
  else tx, ty = 80, ((t // 60) % 2 == 0) and 70 or 140 end
  if tx < 24 then tx = 24 elseif tx > 170 then tx = 170 end
  if ty < 40 then ty = 40 elseif ty > 150 then ty = 150 end   -- low flight crashes into sea / ground (not covered by God mode)
  if py < ty - 4 then held.down = true elseif py > ty + 4 then held.up = true end
  if px < tx - 6 then held.right = true elseif px > tx + 6 then held.left = true end
end

local lastLag, lastLoads, maxLoad = 0, 0, 0
run(function()
  if gamer then onGameFrame = function() if rd(0xA8) ~= 0x88 then wr(0xFFD6, 3) end end end
  local ok = bootToNode(node)
  onGameFrame = nil
  slots()
  log("in stage", ok, "AF", string.format("%02x", rd(0xAF)), "node", node, "B0", rd(0xB0), "mega", tostring(megaSlot), "norm", tostring(normSlot))
  local g0 = gf
  loadOn = true
  lastLag, lastLoads = lagNo, #loads
  local t = 0
  local abSeen = false
  while gf - g0 < maxgf and rd(0xA8) == 0x88 do
    if not abSeen and rd(0xAB) ~= 0 then abSeen = t log(string.format("AB set at t %d (stage over: clear or death) lives F4=%d", t, rd(0xF4))) end
    if abSeen and t > abSeen + 400 then break end   -- the clear explosions are in; skip the long results tally
    botFrameAggro(t)
    step()
    t = t + 1
    local _, bhp, n = enemies()
    local l = loads[#loads] or 0
    if #loads == lastLoads then l = -1 end
    lastLoads = #loads
    local lg = lagNo - lastLag lastLag = lagNo
    local h = (t % 60 == 0) and hash() or 0
    csv:write(string.format("%d,%d,%.4f,%d,%d,%d,%d,%d,%d\n", t, lg, l, n, rd(0xB7), bhp, s16(rd16(0x1011)), s16(rd16(0x1014)), h))
    if shotEvery > 0 and t % shotEvery == 0 then shot(string.format("g%05d", t)) end
    if shotEvery > 0 and t > 600 and l > maxLoad then maxLoad = l shot(string.format("peak_g%05d_load%03d", t, math.floor(l * 100))) end
  end
  csv:close()
  log(string.format("END stage %02x gf %d A8 %02x AB %02x cleared %s", rd(0xAF), gf - g0, rd(0xA8), rd(0xAB), tostring(rd(0xA8) ~= 0x88)))
  finish(0)
end)
