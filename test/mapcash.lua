-- INF CASH and overworld quick convoy destroy (asm/mapcash.asm).
-- UNS_CASE = on (default) | off: off sets INF CASH OFF through the real OPTION MODE screen.
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua")
local CASE = os.getenv("UNS_CASE") or "on"
local CASH, CNT, SLOT, SND = 0x0F81F, 0x0F820, 0x0F821, 0x0F822
local function h(v) return string.format("%02x", v) end
local function money() return h(rd(0xD9)) .. h(rd(0xD8)) .. h(rd(0xD7)) end
local function setMoney(hi, mid, lo) wr(0xD9, hi) wr(0xD8, mid) wr(0xD7, lo) end
local function flags()
  local t = {}
  for i = 0, 13 do t[#t + 1] = h(rd(0x0F24 + i)) end
  return table.concat(t, " ")
end
local function dests()
  local t = {}
  for i = 10, 13 do t[#t + 1] = h(rd(0x0F6A + i)) end
  return table.concat(t, " ")
end
local function dump(tag)
  log(tag, "cursor", rd(0x0F1E), "phase", rd(0x0F20), "flags", flags(), "dest", dests(), "money", money(), "cnt", rd(CNT))
end

local loops, maps, clears, shops = 0, 0, 0, 0
local sounds = {}
hookBoth(0x00, 0xB30D, function() loops = loops + 1 end)
hookBoth(0x00, 0xB1CE, function() clears = clears + 1 end)
hookBoth(0x00, 0xB239, function() maps = maps + 1 end)
hookBoth(0x00, 0xBA1F, function() shops = shops + 1 end)
emu.addMemoryCallback(function(addr, v)
  if addr % 2 == 0 then sounds[#sounds + 1] = v end
end, emu.callbackType.write, 0x0BE0, 0x0C5F, emu.cpuType.snes, W)

local function toMap()
  for i = 1, 100 do
    if loops > 0 then break end
    if i % 2 == 0 then press("start", 4, 4) else press("b", 4, 4) end
    step(20)
  end
  step(10)
  check("reached the world map", loops > 0)
end

-- TEST ONLY: phase 2, first four main stages cleared; keep all three roaming threats unless told otherwise.
local function midgame()
  wr(0x0F20, 2)
  for _, s in ipairs({0, 1, 2, 6}) do wr(0x0F24 + s, 0x7C) end
  for _, s in ipairs({3, 4}) do wr(0x0F24 + s, 0x02) end
  wr(0x0F24 + 5, 0x82)
  wr(0x0F24 + 7, 0x04)
  wr(0x0F24 + 8, 0x06)
  wr(0x0F24 + 9, 0x08)
  for s = 10, 13 do wr(0x0F24 + s, 0x0A) end
  wr(0x0F1E, 3)
  step(5)
end

local function selectNode(target)
  held = {}
  step(3)
  for i = 1, 20 do
    if rd(0x0F1E) == target then return true end
    press("right", 4, 12)
  end
  return rd(0x0F1E) == target
end

local function hold(n)
  held = {select = true}
  step(n)
end
local function release()
  held = {}
  step(4)
end

local function enterShop()
  local s0 = shops
  press("b", 4, 10)
  local ok = waitUntil(function() return shops > s0 end, 1500)
  step(120)
  return ok
end

run(function()
  step(200)
  check("power-on default: INF CASH off", rd(CASH) == 1, h(rd(CASH)))
  if CASE == "on" then
    press("start", 4, 30) press("down", 4, 30) press("start", 4, 150)
    local sound = false
    hookBoth(0x00, 0xC3D6, function() sound = true end)
    for i = 1, 10 do press("down", 4, 30) if sound then break end end
    local target = os.getenv("UNS_NORUMBLE") == "1" and 1 or 2
    for i = 0, target do press("down", 4, 30) end
    check("options: on INF CASH row", rd(0xF818) == target and rd(0xF819) == target + 1)
    press("right", 4, 30)         -- OFF -> MID GAME
    check("options: INF CASH mid game", rd(CASH) == 0)
    press("down", 4, 30) press("down", 4, 30) press("start", 4, 60) press("up", 4, 20)   -- CONVOY row, EXIT, leave
  end
  -- Set CONVOY = STANDARD for stock $20k map-destroy & guaranteed-respawn verification (ENHANCED tested in convoy_economy.lua)
  wr(0x0F837, 1) wr(0x0F838, 0xD3)

  toMap()
  dump("initial map")
  check("initial map: starting money unchanged", money() == "000030", money())

  -- non-convoy node
  local c0 = clears
  hold(150) release()
  check("Select on main stage 0 does nothing", clears == c0 and money() == "000030" and rd(0x0F24) == 0x02, flags())

  midgame()
  dump("midgame")
  check("main stages cleared, threats remain: no infinite money", money() == "000030", money())
  for _, s in ipairs({7, 8, 9}) do
    wr(0x0F24 + s, 0)
    step(5)
    if s ~= 9 then check("threat slot " .. s .. " cleared, others remain: no infinite money", money() == "000030", money()) end
  end
  if CASE == "off" then
    check("OFF: all seven cleared, money unchanged", money() == "000030" and rd(CASH) == 1, money())
  else
    check("ON: all seven cleared -> maximum money", money() == "099999", money())
  end

  -- each of the seven nodes is required
  if CASE ~= "off" then
    for _, s in ipairs({0, 1, 2, 6, 7, 8, 9}) do
      local old = rd(0x0F24 + s)
      wr(0x0F24 + s, s < 7 and 0x02 or 0x04)
      setMoney(0, 0x12, 0x34)
      step(4)
      check("slot " .. s .. " uncleared -> money unchanged", money() == "001234", money())
      wr(0x0F24 + s, old)
      step(4)
      check("slot " .. s .. " cleared again -> maximum money", money() == "099999", money())
    end
  end

  -- other non-convoy nodes
  for _, s in ipairs({3, 7, 8, 9}) do
    if s >= 7 then wr(0x0F24 + s, s == 7 and 0x04 or (s == 8 and 0x06 or 0x08)) end
  end
  step(3)
  for _, s in ipairs({3, 7, 8, 9}) do
    check("cursor reaches node " .. s, selectNode(s), "cursor " .. rd(0x0F1E))
    local before, m0 = flags(), money()
    c0 = clears
    hold(100) release()
    check("Select on non-convoy node " .. s .. " does nothing", clears == c0 and flags() == before and money() == m0 and rd(0x0F1E) == s)
  end

  check("cursor reaches convoy slot 10", selectNode(10), "cursor " .. rd(0x0F1E))
  dump("convoy before")

  setMoney(0, 0, 0x30)                          -- known balance for the payout checks
  -- inactive / hidden convoy. The map recomputes the hidden bit every frame ($00:B3B3), so force the flag
  -- right before our input check.
  local forced = nil
  hookBoth(0x00, 0xB309, function() if forced then wr(0x0F24 + 10, forced) end end)
  for _, f in ipairs({0x00, 0x4A, 0x8A}) do
    forced = f
    wr(0x0F24 + 10, f)
    c0 = clears
    local m0 = money()
    hold(100) release()
    check("Select on unselectable convoy (" .. h(f) .. ") does nothing", clears == c0 and money() == m0 and rd(0x0F24 + 10) == f)
    forced = nil
    wr(0x0F24 + 10, 0x0A)
    wr(0x0F1E, 10)
    step(3)
  end

  -- tap and early release
  c0 = clears
  local m0 = money()
  press("select", 5, 10)
  check("quick Select tap does nothing", clears == c0 and money() == m0 and rd(CNT) == 0)
  hold(40) release()
  check("early release cancels", clears == c0 and money() == m0 and rd(CNT) == 0)
  hold(40)
  -- moving to another convoy restarts the hold
  held = {select = true, right = true}
  step(4)
  held = {select = true}
  step(2)
  local moved = rd(0x0F1E)
  check("moving while holding Select changes convoy and restarts", moved == 11 and rd(CNT) < 10 and clears == c0,
    "cursor " .. moved .. " cnt " .. rd(CNT))
  release()
  check("back to convoy slot 10", selectNode(10))

  shot("map_before")
  local x0, y0 = rd(0x0F40 + 10), rd(0x0F4E + 10)
  local beforeDest = rd(0x0F6A + 10)
  c0 = clears
  local maps0 = maps
  sounds = {}
  hold(59)
  check("no destroy before 60 frames", clears == c0 and money() == m0, "cnt " .. rd(CNT))
  step(4)
  check("60-frame hold triggers the convoy destroy", rd(CNT) == 0xFF, "cnt " .. rd(CNT))
  check("convoy clear awards $20,000", m0 == "000030" and money() == "000230", m0 .. " -> " .. money())
  -- the stock fade-out to blank runs first (so the BG3 font reload is not visible), then the stock clear
  local triggered = waitUntil(function() return clears > c0 end, 120)
  check("stock clear runs once the screen is blank", triggered and clears == c0 + 1 and rd(0x76) == 0x80,
    "cnt " .. rd(CNT) .. " bright " .. rd(0x76))
  check("stock clear marks convoy for respawn", rd(0x0F6A + 10) == 0xFF, h(rd(0x0F6A + 10)))
  local back = waitUntil(function() return maps > maps0 end, 1200)
  step(300)
  dump("convoy after")
  check("map rebuilt after convoy destroy", back)
  local heard = false
  for _, v in ipairs(sounds) do if v == 0x43 then heard = true end end
  check("explosion sound queued", heard)
  check("convoy respawned through the stock map update", rd(0x0F6A + 10) ~= 0xFF and rd(0x0F24 + 10) ~= 0,
    "dest " .. h(beforeDest) .. " -> " .. h(rd(0x0F6A + 10)) .. ", pos " .. h(x0) .. "," .. h(y0) .. " -> " .. h(rd(0x0F4A)) .. "," .. h(rd(0x0F58)))
  step(150)
  check("keeping Select held does not destroy another convoy", clears == c0 + 1 and money() == "000230", "clears " .. (clears - c0) .. " money " .. money())
  release()
  shot("map_after")
  local cur = rd(0x0F1E)
  check("cursor is on a selectable node", cur < 14 and rd(0x0F24 + cur) ~= 0 and (rd(0x0F24 + cur) & 0xF0) == 0, "cursor " .. cur)

  -- payout cap
  local target = nil
  for s = 10, 13 do
    local f = rd(0x0F24 + s)
    if not target and f ~= 0 and (f & 0xF0) == 0 then target = s end
  end
  check("a convoy is selectable after respawn", target ~= nil, flags())
  if target then
    check("cursor reaches another convoy", selectNode(target))
    setMoney(0x09, 0x99, 0x00)
    c0 = clears; maps0 = maps
    hold(65)
    waitUntil(function() return clears > c0 end, 120)
    check("payout near the cap stops at $9,999,900", clears == c0 + 1 and money() == "099999", money())
    release()
    waitUntil(function() return maps > maps0 end, 1200)
    step(300)
  end

  -- shop entry and purchase
  setMoney(0, 0x12, 0x34)
  for _, s in ipairs({7, 8, 9}) do wr(0x0F24 + s, 0) end
  step(3)
  if CASE == "off" then
    check("OFF: map keeps stock money", money() == "001234", money())
  else
    check("ON: map tops up money", money() == "099999", money())
  end

  -- force the next shop entry to see the condition only when entering the shop
  local saved = rd(0x0F2B)
  wr(0x0F2B, 0x04)
  setMoney(0, 0x12, 0x34)
  local armed = true
  hookBoth(0x00, 0xB478, function() if armed then wr(0x0F2B, 0) armed = false end end)
  check("cursor on a main stage for the shop", selectNode(3), "cursor " .. rd(0x0F1E))
  check("entered the shop", enterShop())
  if CASE == "off" then
    check("OFF: shop entry keeps stock money", money() == "001234", money())
    -- give enough money to buy one aircraft, then verify the purchase is deducted
    setMoney(0, 0x50, 0)
  else
    check("ON: shop entry tops up money", money() == "099999", money())
  end
  shot("shop_" .. CASE)
  local s0 = shops
  press("down", 6, 40)
  press("b", 6, 60)
  for i = 1, 6 do
    if shops > s0 then break end
    press("b", 6, 60)
  end
  step(60)
  dump("shop after purchase")
  if CASE == "off" then
    check("OFF: shop purchase deducts money", shops > s0 and money() ~= "005000" and money() ~= "099999", money())
    check("OFF persists", rd(CASH) == 1)
  else
    check("ON: shop purchase refills money", shops > s0 and money() == "099999", money())
  end
  finish(#FAIL == 0 and 0 or 1)
end)
