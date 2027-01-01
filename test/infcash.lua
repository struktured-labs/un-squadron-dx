-- INF CASH three-value option (asm/mapcash.asm): OFF / MID GAME / ALWAYS.
-- UNS_CASE = menu | always | garbage | off
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua")
local CASE = os.getenv("UNS_CASE") or "menu"
local CASH, SIG, SIGV = 0x0F81F, 0x0F839, 0xA6
local NORUMBLE = os.getenv("UNS_NORUMBLE") == "1"
local CASHROW = NORUMBLE and 1 or 2
local CV = NORUMBLE and 0x4EE0 or 0x4F00
local TEXT = {[0]="MID GAME", [1]="OFF     ", [2]="ALWAYS  "}
local function h(v) return string.format("%02x", v) end
local function money() return h(rd(0xD9)) .. h(rd(0xD8)) .. h(rd(0xD7)) end
local function setMoney(hi, mid, lo) wr(0xD9, hi) wr(0xD8, mid) wr(0xD7, lo) end
local function vtext(addr, n)
  local t = {}
  for i = 0, n - 1 do t[#t + 1] = string.char(emu.read((addr + i) * 2, emu.memType.snesVideoRam)) end
  return table.concat(t)
end
local function vattr(addr) return emu.read(addr * 2 + 1, emu.memType.snesVideoRam) end
local function val() return vtext(CV + 19, 8) end
local function flags()
  local t = {}
  for i = 0, 13 do t[#t + 1] = h(rd(0x0F24 + i)) end
  return table.concat(t, " ")
end
local lastq, maxq, wraps = 0, 0, 0
emu.addMemoryCallback(function(addr, v)
  if v ~= 0 and v < lastq then wraps = wraps + 1 end
  if v > maxq then maxq = v end
  lastq = v
end, emu.callbackType.write, 0x6E, 0x6E, emu.cpuType.snes, W)

local loops, maps, shops, clears = 0, 0, 0, 0
local firstShop, firstMap, shopResult
local armShop = false
hookBoth(0x00, 0xB30D, function() loops = loops + 1 end)
hookBoth(0x00, 0xB1CE, function() clears = clears + 1 end)
hookBoth(0x00, 0xBA1F, function()
  shops = shops + 1
  if armShop then setMoney(0, 0x12, 0x34) end
end)
hookBoth(0x00, 0xBA23, function()
  shopResult = money()
  if not firstShop then firstShop = shopResult log("first shop", shopResult, "flags", flags()) end
end)
hookBoth(0x00, 0xFE99, function()       -- mc_map0, right after mc_map returns
  maps = maps + 1
  if not firstMap then firstMap = money() log("first map", money(), "flags", flags()) end
end)

local function mv(b) press(b, 4, 30) end
local function openMenu()
  press("start", 4, 30) press("down", 4, 30) press("start", 4, 150)
  local sound = false
  hookBoth(0x00, 0xC3D6, function() sound = true end)
  for i = 1, 12 do sound = false mv("down") if sound then break end end
  check("menu: reached SOUND MODE", sound)
  for i = 0, CASHROW do mv("down") end
  check("menu: cursor on INF CASH", rd(0xF818) == CASHROW and rd(0xF819) == CASHROW + 1,
    h(rd(0xF818)) .. " " .. h(rd(0xF819)))
end
local function leaveMenu()
  press("down", 4, 30) press("down", 4, 30) press("start", 4, 60) press("up", 4, 20)   -- CONVOY, EXIT, leave
end
local function toMap()
  for i = 1, 100 do
    if loops > 0 then break end
    if i % 2 == 0 then press("start", 4, 4) else press("b", 4, 4) end
    step(20)
  end
  step(10)
  check("reached the world map", loops > 0)
end
local function isFresh()
  return rd(0x0F24) == 0x02 and rd(0x0F25) ~= 0 and (rd(0x0F25) & 2) ~= 0
end
local function unlockGate()
  wr(0x0F20, 2)
  for _, s in ipairs({0, 1, 2, 6}) do wr(0x0F24 + s, 0x7C) end
  for _, s in ipairs({7, 8, 9}) do wr(0x0F24 + s, 0) end
  step(5)
end
local function enterFreshShop()
  local s0 = shops
  press("b", 4, 10)
  local ok = waitUntil(function() return shops > s0 end, 1500)
  step(120)
  return ok
end
local function expect(name, v)
  check(name, rd(CASH) == v and rd(SIG) == SIGV and val() == TEXT[v],
    h(rd(CASH)) .. " " .. h(rd(SIG)) .. " [" .. val() .. "]")
end

run(function()
  step(200)
  check("power-on default: OFF", rd(CASH) == 1 and rd(SIG) == SIGV, h(rd(CASH)) .. " " .. h(rd(SIG)))

  if CASE == "menu" then
    openMenu()
    check("menu: INF CASH label", vtext(CV + 8, 8) == "INF CASH", vtext(CV + 8, 8))
    expect("menu: default OFF", 1)
    check("menu: value highlighted", vattr(CV + 19) == 0x24 and vattr(CV + 26) == 0x24, h(vattr(CV + 19)))
    shot("infcash_off")
    mv("right") expect("menu: right OFF -> MID GAME", 0) shot("infcash_midgame")
    mv("right") expect("menu: right MID GAME -> ALWAYS", 2) shot("infcash_always")
    mv("right") expect("menu: right ALWAYS -> OFF (wrap)", 1)
    mv("left")  expect("menu: left OFF -> ALWAYS (wrap)", 2)
    mv("left")  expect("menu: left ALWAYS -> MID GAME", 0)
    mv("left")  expect("menu: left MID GAME -> OFF", 1)

    -- garbage displayed in the menu falls back to OFF; leaving and re-entering the row redraws it
    local bad = {
      {"bad signature, ALWAYS", 2, 0x00},
      {"bad signature, MID GAME", 0, 0xFF},
      {"invalid value 3", 3, SIGV},
      {"invalid value FF", 0xFF, SIGV},
    }
    for _, b in ipairs(bad) do
      mv("up")
      wr(CASH, b[2]) wr(SIG, b[3])
      mv("down")
      check("menu: " .. b[1] .. " displays OFF     ", val() == "OFF     " and rd(0xF818) == CASHROW, "[" .. val() .. "]")
      mv("right")
      expect("menu: " .. b[1] .. ", right cycles from OFF to MID GAME", 0)
    end
    mv("right") expect("menu: set ALWAYS before leaving", 2)
    check("menu: CONVOY option untouched", rd(0x0F837) == 2 and rd(0x0F838) == 0xD3)
    check("menu: FIRE MODE untouched", rd(0x0F817) == 0)
    check("menu: VRAM queue never wrapped", wraps == 0 and maxq < 255, "wraps " .. wraps .. " max " .. maxq)
    leaveMenu()
    check("menu: ALWAYS kept after leaving", rd(CASH) == 2 and rd(SIG) == SIGV)
    toMap()
    check("menu: ALWAYS chosen in the menu tops up the first map", firstMap == "099999" and money() == "099999",
      tostring(firstMap) .. " " .. money())

  elseif CASE == "always" then
    wr(CASH, 2) wr(SIG, SIGV)
    toMap()
    check("ALWAYS: fresh game, no stages cleared", isFresh(), flags())
    check("ALWAYS: first map topped up", firstMap == "099999" and money() == "099999", tostring(firstMap) .. " " .. money())
    setMoney(0, 0x12, 0x34) step(4)
    check("ALWAYS: map loop tops up", money() == "099999", money())
    shot("always_map")
    armShop = true
    shopResult = nil
    check("ALWAYS: entered the shop on a fresh game", enterFreshShop())
    check("ALWAYS: shop entry tops up", shopResult == "099999" and money() == "099999", tostring(shopResult) .. " " .. money())
    armShop = false
    shot("always_shop")
    local s0 = shops
    press("down", 6, 40) press("b", 6, 60)
    for i = 1, 6 do
      if shops > s0 then break end
      press("b", 6, 60)
    end
    step(60)
    check("ALWAYS: shop purchase refills money", shops > s0 and money() == "099999", money())

  elseif CASE == "always_shop" then
    -- first money refresh of a fresh game occurs in the shop: disable the top-up on the way to the map,
    -- then enable ALWAYS only when the shop is about to refresh money
    wr(CASH, 1) wr(SIG, SIGV)
    toMap()
    check("always_shop: fresh game starts untopped", firstMap == "000030" and isFresh(), tostring(firstMap))
    hookBoth(0x00, 0xBA1F, function() wr(CASH, 2) wr(SIG, SIGV) end)
    armShop = true
    check("always_shop: entered the shop", enterFreshShop())
    check("always_shop: ALWAYS tops up in the fresh shop", shopResult == "099999", tostring(shopResult))

  elseif CASE == "garbage" then
    wr(CASH, 2) wr(SIG, 0x00)
    toMap()
    check("garbage signature: first map not topped up (OFF)", firstMap == "000030", tostring(firstMap))
    local bad = {{2, 0x00}, {0, 0x00}, {2, 0xFF}, {0, 0xFF}, {3, SIGV}, {0x80, SIGV}, {0xFF, SIGV}}
    for _, b in ipairs(bad) do
      wr(CASH, b[1]) wr(SIG, b[2])
      setMoney(0, 0x12, 0x34) step(4)
      check(string.format("garbage %02X/%02X: no top-up before the gate (OFF)", b[1], b[2]), money() == "001234", money())
    end
    unlockGate()
    for _, b in ipairs(bad) do
      wr(CASH, b[1]) wr(SIG, b[2])
      setMoney(0, 0x12, 0x34) step(4)
      check(string.format("garbage %02X/%02X: no top-up after the gate (OFF fallback)", b[1], b[2]), money() == "001234", money())
    end

  elseif CASE == "off" then
    wr(CASH, 1) wr(SIG, SIGV)
    toMap()
    check("OFF: first map not topped up", firstMap == "000030" and money() == "000030", tostring(firstMap))
    armShop = true
    check("OFF: entered the shop on a fresh game", enterFreshShop())
    check("OFF: fresh shop not topped up", shopResult == "001234", tostring(shopResult))
  else
    check("known case " .. CASE, false)
  end
  finish(#FAIL == 0 and 0 or 1)
end)
