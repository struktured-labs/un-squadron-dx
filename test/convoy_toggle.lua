-- CONVOY style option (OPTION MODE row CONVOY: SKIP / STANDARD / ENHANCED). One case per run, UNS_CASE:
--   menu           : row renders, default ENHANCED, right/left cycle with wrap, value kept after leaving; screenshots
--   skip           : SKIP resolves the convoy at once as a base-pay clear; compared with a Hold-SELECT skip in ENHANCED
--   standard       : STANDARD pillar BG + collision byte-identical to the stock FastROM dumps, no convoy WRAM writes,
--                    stock pay on a legit clear
--   enhanced       : ENHANCED still runs the overhaul (WRAM writes, callout, procgen pillars)
--   standard_skip  : Hold-SELECT skip still works in STANDARD
--   enhanced_skip  : Hold-SELECT skip still works in ENHANCED
--   garbage        : invalid option signature / value reads as ENHANCED
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local CASE = os.getenv("UNS_CASE") or "menu"
local OPT, SIG = 0x0F837, 0x0F838
local NORUMBLE = os.getenv("UNS_NORUMBLE") == "1"
local CASHROW = NORUMBLE and 1 or 2
local CVROW = CASHROW + 1
local CVVRAM = (NORUMBLE and 0x4EE0 or 0x4F00) + 0x20
local OROW, OHL = 0x0F818, 0x0F819
local function vtext(addr, n)
  local t = {}
  for i = 0, n - 1 do t[#t + 1] = string.char(emu.read((addr + i) * 2, emu.memType.snesVideoRam)) end
  return table.concat(t)
end
local function vattr(addr) return emu.read(addr * 2 + 1, emu.memType.snesVideoRam) end
local function hex(v) return string.format("%02x", v) end
local function nodes() local t = {} for i = 0, 13 do t[#t + 1] = hex(rd(0x0F24 + i)) end return table.concat(t, " ") end
local function money() return string.format("%02x%02x%02x", rd(0xD9), rd(0xD8), rd(0xD7)) end
local function score() return string.format("%02x%02x%02x", rd(0xDC), rd(0xDB), rd(0xDA)) end

local counting, writes = false, 0
emu.addMemoryCallback(function() if counting then writes = writes + 1 end end, emu.callbackType.write, 0xF940, 0xF9FF, emu.cpuType.snes, W)
local bonus
hookBoth(0x00, 0xD0C3, function() if not bonus then bonus = string.format("%02x%02x/%02x%02x", rd(0x0F05), rd(0x0F04), rd(0x0F07), rd(0x0F06)) end end)
local lastq, wraps = 0, 0
emu.addMemoryCallback(function(addr, v) if v ~= 0 and v < lastq then wraps = wraps + 1 end lastq = v end, emu.callbackType.write, 0x6E, 0x6E, emu.cpuType.snes, W)

local function dump(name, base, len)
  local t = {}
  for i = 0, len - 1 do t[#t + 1] = string.char(emu.read(base + i, W)) end
  local h = io.open(OUT .. "/" .. name, "wb") h:write(table.concat(t)) h:close()
end
local function sameFile(a, b)
  local fa, fb = io.open(a, "rb"), io.open(b, "rb")
  if not fa or not fb then return false, "missing dump" end
  local da, db = fa:read("a"), fb:read("a")
  fa:close() fb:close()
  if da == db then return true, #da .. " bytes" end
  for i = 1, math.min(#da, #db) do if da:byte(i) ~= db:byte(i) then return false, string.format("differ at +%04x", i - 1) end end
  return false, "length " .. #da .. " vs " .. #db
end

-- set the option when the convoy node is chosen, before the stage loads
local function armOption(v, sig)
  hookBoth(0x00, 0xB356, function()
    if v then wr(OPT, v) end
    if sig then wr(SIG, sig) end
    counting = true
  end)
end

local function killTrucks()
  for f = 1, 6000 do
    if rd(0xAB) ~= 0 or rd(0xA8) ~= 0x88 then break end
    for ti = 0, 2 do
      local trk = 0x1500 + ti * 0x40
      if (rd(trk) & 0x80) ~= 0 and rd(trk + 1) == 0x64 and rd(trk + 2) == 0xC7 then
        local tx = rd(trk + 0x11) + 256 * rd(trk + 0x12)
        if tx >= 32 and tx <= 220 then
          wr(trk + 8, 1)
          wr(0x1011, math.max(16, tx - 28)) wr(0x1012, 0)
          wr(0x1014, rd(trk + 0x14)) wr(0x1015, 0)
          break
        end
      end
    end
    held = {y = (f % 2 == 0)}
    step()
  end
  held = {}
end

local function holdSelectSkip()
  step(150)
  held = {select = true}
  local ok = waitUntil(function() return rd(0xAB) ~= 0 end, 300)
  held = {}
  return ok
end

local function finishMission(tag)
  local res = waitUntil(function() return bonus ~= nil end, 2000)
  step(20)
  shot(tag .. "_results")
  local b, rk, lg = bonus, rd(0x0F94F), rd(0x0F94E)
  local left = waitUntil(function() return rd(0xA8) ~= 0x88 end, 4000)
  step(600)
  shot(tag .. "_map")
  return {res = res, bonus = b, rank = rk, legit = lg, left = left, money = money(), score = score(), nodes = nodes(), af = rd(0xAF)}
end

local function logRes(tag, r)
  log(tag, "results", r.res, "bonus", r.bonus, "rank", r.rank, "legit", r.legit, "money", r.money, "score", r.score,
    "A8 left", r.left, string.format("AF=%02x", r.af), "nodes", r.nodes, "cvwrites", writes)
end

run(function()
  if CASE == "menu" then
    step(200) press("start", 4, 30) press("down", 4, 30) press("start", 4, 150)
    check("menu: default ENHANCED (value 2, signature D3)", rd(OPT) == 2 and rd(SIG) == 0xD3, hex(rd(OPT)) .. " " .. hex(rd(SIG)))
    check("menu: CONVOY label and ENHANCED value", vtext(CVVRAM + 8, 6) == "CONVOY" and vtext(CVVRAM + 19, 8) == "ENHANCED",
      "[" .. vtext(CVVRAM + 8, 6) .. "] [" .. vtext(CVVRAM + 19, 8) .. "]")
    check("menu: EXIT stays on row 26", vtext(0x4F4E, 4) == "EXIT", vtext(0x4F4E, 4))
    shot("menu_enhanced_default")
    -- SOUND MODE -> FIRE MODE ... -> CONVOY
    local rows = { sound = false }
    hookBoth(0x00, 0xC3D6, function() rows.sound = true end)
    for i = 1, 12 do rows.sound = false press("down", 4, 30) if rows.sound then break end end
    check("menu: reached SOUND MODE", rows.sound)
    for i = 1, CVROW + 1 do press("down", 4, 30) end
    check("menu: cursor on CONVOY row", rd(OROW) == CVROW and rd(OHL) == CVROW + 1 and vattr(CVVRAM + 19) == 0x24,
      hex(rd(OROW)) .. " " .. hex(rd(OHL)) .. " attr " .. hex(vattr(CVVRAM + 19)))
    shot("menu_enhanced")
    local function mv(b) press(b, 4, 30) end
    local function val() return vtext(CVVRAM + 19, 8) end
    mv("right") check("menu: right ENHANCED -> SKIP", rd(OPT) == 0 and val() == "SKIP    ", rd(OPT) .. " [" .. val() .. "]") shot("menu_skip")
    mv("right") check("menu: right SKIP -> STANDARD", rd(OPT) == 1 and val() == "STANDARD", rd(OPT) .. " [" .. val() .. "]") shot("menu_standard")
    mv("right") check("menu: right STANDARD -> ENHANCED (wrap)", rd(OPT) == 2 and val() == "ENHANCED", rd(OPT) .. " [" .. val() .. "]")
    mv("left") check("menu: left ENHANCED -> STANDARD", rd(OPT) == 1 and val() == "STANDARD", rd(OPT) .. " [" .. val() .. "]")
    mv("left") check("menu: left STANDARD -> SKIP", rd(OPT) == 0 and val() == "SKIP    ", rd(OPT) .. " [" .. val() .. "]")
    mv("left") check("menu: left SKIP -> ENHANCED (wrap)", rd(OPT) == 2 and val() == "ENHANCED", rd(OPT) .. " [" .. val() .. "]")
    mv("left") check("menu: left ENHANCED -> STANDARD (kept for exit)", rd(OPT) == 1 and val() == "STANDARD", rd(OPT) .. " [" .. val() .. "]")
    check("menu: other options untouched", rd(0x0F817) == 0 and rd(0x0F81F) == 1)
    mv("down") check("menu: down from CONVOY -> EXIT", rd(OHL) == 0, hex(rd(OHL)))
    mv("up") check("menu: up from EXIT -> CONVOY", rd(OROW) == CVROW and rd(OHL) == CVROW + 1, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
    mv("up") check("menu: up from CONVOY -> INF CASH", rd(OROW) == CASHROW and rd(OHL) == CASHROW + 1, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
    mv("down")
    mv("down")
    press("start", 4, 60)
    check("menu: STANDARD kept after leaving OPTION MODE", rd(OPT) == 1 and rd(SIG) == 0xD3, rd(OPT) .. " " .. hex(rd(SIG)))
    check("menu: VRAM queue never wrapped", wraps == 0, "wraps " .. wraps)
    press("up", 4, 20)
    bootToNode(10)
    step(150)
    check("menu: STANDARD chosen in the menu gives the stock convoy (no convoy WRAM writes, no callout)",
      rd(0xAF) == 9 and rd(OPT) == 1 and writes == 0 and rd(0x0F9F5) == 0, string.format("writes=%d saki=%d", writes, rd(0x0F9F5)))
    shot("menu_standard_ingame")
  elseif CASE == "skip" or CASE == "ref_holdskip" then
    local tag = CASE
    if CASE == "skip" then armOption(0, 0xD3) else armOption(1, 0xD3) end
    bootToNode(10)
    if CASE == "skip" then
      check("skip: convoy mission ends immediately (never played)", rd(0xAB) == 0x88 and rd(0xAF) == 9 and rd(0xB2) == 0 and rd(0x14F0) == 0,
        string.format("AB=%02x AF=%02x B2=%02x 14F0=%02x", rd(0xAB), rd(0xAF), rd(0xB2), rd(0x14F0)))
      shot("skip_end")
    else
      step(200)
      check("ref: ENHANCED convoy is played", rd(0xAB) == 0 and rd(0xA8) == 0x88)
      local ok = holdSelectSkip()
      check("ref: Hold-SELECT skip ends the mission", ok and rd(0xB2) == 0, string.format("AB=%02x B2=%02x", rd(0xAB), rd(0xB2)))
    end
    local r = finishMission(tag)
    logRes(tag, r)
    check(tag .. ": base pay 5,000 pts / $20,000", r.bonus == "0050/0200", tostring(r.bonus))
    check(tag .. ": no rank", r.rank == 0xFF and r.legit == 0, string.format("rank=%d legit=%d", r.rank, r.legit))
    local line = table.concat({tostring(r.bonus), r.money, r.score, r.nodes, string.format("%02x", r.af), tostring(r.rank)}, " ")
    if CASE == "ref_holdskip" then
      local h = io.open(OUT .. "/ref.txt", "w") h:write(line .. "\n") h:close()
    else
      local ref = os.getenv("UNS_REF")
      local h = ref and io.open(ref, "r")
      local want = h and h:read("l")
      if h then h:close() end
      check("skip: same bonus, money, score, node state, AF and rank as Hold-SELECT skip", want == line, line .. " vs " .. tostring(want))
    end
  elseif CASE == "stock" then       -- stock FastROM reference dumps for the STANDARD comparison
    bootToNode(10)
    step(150)
    dump("bg7f.bin", 0x10000, 0x6800)
    dump("coll.bin", 0xA000, 0x2000)
    shot("stock_frame")
    check("stock: convoy stage loaded", rd(0xAF) == 9 and rd(0xA8) == 0x88, string.format("AF=%02x A8=%02x", rd(0xAF), rd(0xA8)))
  elseif CASE == "standard" or CASE == "enhanced" or CASE == "garbage" then
    if CASE == "standard" then armOption(1, 0xD3)
    elseif CASE == "enhanced" then armOption(2, 0xD3)
    else armOption(0, 0x00) end          -- garbage signature, value SKIP: must read as ENHANCED
    bootToNode(10)
    step(150)
    dump("bg7f.bin", 0x10000, 0x6800)
    dump("coll.bin", 0xA000, 0x2000)
    shot(CASE .. "_frame")
    local w = writes
    if CASE == "standard" then
      check("standard: no convoy WRAM writes during the mission", w == 0, "writes " .. w)
      local ref = os.getenv("UNS_STOCKDUMP")
      local okb, db = sameFile(ref .. "/bg7f.bin", OUT .. "/bg7f.bin")
      local okc, dc = sameFile(ref .. "/coll.bin", OUT .. "/coll.bin")
      check("standard: pillar BG ($7F:0000-$7F:67FF) byte-identical to stock", okb, db)
      check("standard: collision ($7E:A000-$7E:BFFF) byte-identical to stock", okc, dc)
      check("standard: no Saki callout", rd(0x0F9F5) == 0, rd(0x0F9F5))
    else
      check(CASE .. ": overhaul active (convoy WRAM writes)", w > 0, "writes " .. w)
      check(CASE .. ": procgen pillars differ from stock", not sameFile((os.getenv("UNS_STOCKDUMP") or "") .. "/bg7f.bin", OUT .. "/bg7f.bin"))
    end
    killTrucks()
    check(CASE .. ": legit clear", rd(0xAB) == 0x88 and rd(0xB2) == 0, string.format("AB=%02x B2=%02x", rd(0xAB), rd(0xB2)))
    local r = finishMission(CASE)
    logRes(CASE, r)
    if CASE == "standard" then
      check("standard: stock pay 5,000 pts / $20,000", r.bonus == "0050/0200", tostring(r.bonus))
      check("standard: no rank recorded", r.rank == 0xFF, "rank " .. r.rank)
    else
      check(CASE .. ": legit clear marked, rank awarded", r.legit == 1 and r.rank <= 4, string.format("rank=%d legit=%d", r.rank, r.legit))
    end
    check(CASE .. ": back on the map, convoy node cleared", r.left and r.nodes == "02 82 82 82 82 82 82 84 c6 c8 ca ca 8a 8a", r.nodes)
  elseif CASE == "standard_skip" or CASE == "enhanced_skip" then
    armOption(CASE == "standard_skip" and 1 or 2, 0xD3)
    bootToNode(10)
    step(60)
    shot(CASE .. "_frame")
    local ok = holdSelectSkip()
    if CASE == "standard_skip" then
      check("standard_skip: Hold-SELECT skip ends with bonus", ok and rd(0xAB) == 0x88 and rd(0xB2) == 0, string.format("AB=%02x B2=%02x", rd(0xAB), rd(0xB2)))
      local r = finishMission(CASE)
      logRes(CASE, r)
      check("standard_skip: skip pays base 5,000 pts / $20,000", r.bonus == "0050/0200", tostring(r.bonus))
      check("standard_skip: back on the map, convoy node cleared", r.left and r.nodes == "02 82 82 82 82 82 82 84 c6 c8 ca ca 8a 8a", r.nodes)
      check("standard_skip: no convoy WRAM writes", writes == 0, "writes " .. writes)
    else
      check("enhanced_skip: Hold-SELECT skip ends with NO BONUS ($B2=$88) + RESUP=1", ok and rd(0xAB) == 0x88 and rd(0xB2) == 0x88 and rd(0x0F9F6) == 1, string.format("AB=%02x B2=%02x resup=%d", rd(0xAB), rd(0xB2), rd(0x0F9F6)))
      local r = finishMission(CASE)
      logRes(CASE, r)
      check("enhanced_skip: NO BONUS ($0 pay)", r.bonus == nil, tostring(r.bonus))
      check("enhanced_skip: back on the map", r.left)
    end
  end
  finish(#FAIL == 0 and 0 or 1)
end)
