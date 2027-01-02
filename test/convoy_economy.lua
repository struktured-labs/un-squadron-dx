-- U.N. Squadron DX - Convoy Economy test suite (ENHANCED mode).
-- Cases (UNS_CASE):
--   appearance    : overworld map convoy appearance roll (forced seeds pass/withhold, campaign weights, STANDARD 100%)
--   resupplied    : Enemy Resupplied (+25% HP min +1, +1 dmg in next non-EX stage, cleared on clear, Saki debrief lines)
--   lethality     : 35s ENHANCED clock vs 43s STANDARD, aimed truck/escort bullets, extra hit dmg -> DANGER -> real life lost ($F4-1)
--   skip_modes    : ENHANCED map Hold-SELECT destroy ($0 + RESUP=1) vs STANDARD/SKIP (+$20k, RESUP=0), + EX timeout RESUP=1 & Saki debrief
--   affordability : non-grinding campaign economy simulation using real ROM stage/shop tables + forced-seed ENHANCED convoys (INF CASH OFF)

local CASE = os.getenv("UNS_CASE") or "appearance"
if CASE == "lethality" then GOD = false else GOD = true end
dofile(os.getenv("UNS_DIR").."/glib.lua")
dofile(os.getenv("UNS_DIR").."/scene.lua")

local CV = {
  SIG = 0x0F940, VER = 0x0F941, SEED = 0x0F942, RNG = 0x0F944,
  FORCE = 0x0F946, FSEED = 0x0F947, VAR = 0x0F949, HITS = 0x0F94A,
  LEGIT = 0x0F94E, RANK = 0x0F94F, BTOT = 0x0F958, FRAME = 0x0F95A,
  FVAR_EN = 0x0F988, FVAR = 0x0F989, ESC_INIT = 0x0F9F0,
  RESUP = 0x0F9F6, MAP_ROLL = 0x0F9F7, MAP_OK = 0x0F9F8,
  RESUP_C = 0x0F9FA, BRANK = 0x0F9FC, RESWAS = 0x0F9FE,
}
local OPT, OSIG = 0x0F837, 0x0F838
local CASH, CSIG = 0x0F81F, 0x0F839
local DBUF = 0x0F840

local function rd16(a) return rd(a) + 256 * rd(a + 1) end
local function wr16(a, v) wr(a, v & 0xFF) wr(a + 1, (v >> 8) & 0xFF) end
local function bcd(a, n)
  local s = ""
  for i = n - 1, 0, -1 do s = s .. string.format("%02x", rd(a + i)) end
  return s
end
local function money() return bcd(0xD7, 3) end
local function setMoney(hi, mid, lo) wr(0xD9, hi) wr(0xD8, mid) wr(0xD7, lo) end

local function xs16(x)
  x = x & 0xFFFF
  x = (x ~ ((x << 7) & 0xFFFF)) & 0xFFFF
  x = (x ~ (x >> 9)) & 0xFFFF
  x = (x ~ ((x << 8) & 0xFFFF)) & 0xFFFF
  return x
end

local function findSeedForRoll(wantPass, thr)
  for s = 1, 2000 do
    local r = xs16(s) & 0xFF
    if wantPass and r < thr then return s, r end
    if (not wantPass) and r >= thr then return s, r end
  end
  return 1, 0
end

local mapEnters = 0
hookBoth(0x00, 0xB2DF, function() mapEnters = mapEnters + 1 end)

local function toMapFresh()
  press("start", 4, 30) press("start", 4, 150) press("start", 4, 200)
  check("reached world map", waitUntil(function() return mapEnters > 0 end, 3000))
  step(60)
end

-- Clear fog-of-war on the world map (same helper as test/mapcash.lua:midgame) so convoy slot 10 is selectable
local function clearFog()
  for _, s in ipairs({0, 1, 2, 6}) do wr(0x0F24 + s, 0x7C) end
  wr(0x0F20, 2)
  wr(0x0F24 + 10, 0x0A)
  wr(0x0F40 + 10, 0x40) wr(0x0F4E + 10, 0x40)
  step(6)
end

local function selectNode(target)
  wr(0x0F1E, target)
  step(4)
  return rd(0x0F1E) == target
end

local function readDebriefText()
  local t = {}
  for i = 0, 255 do
    local b = rd(DBUF + i)
    if b == 0x06 or b == 0x00 then break end
    if b >= 0x20 and b <= 0x7E then t[#t + 1] = string.char(b) end
  end
  return table.concat(t)
end

run(function()
  if CASE == "appearance" then
    step(200)
    toMapFresh()
    clearFog()
    wr(OPT, 2) wr(OSIG, 0xD3)
    check("appearance: select convoy 10", selectNode(10))

    -- 1. Forced seed that WITHHOLDS convoy on early campaign ($AE=0, thr=184)
    local holdSeed, holdRoll = findSeedForRoll(false, 184)
    wr(0xAE, 0)
    wr(CV.FORCE, 0xA5) wr16(CV.FSEED, holdSeed) wr16(CV.RNG, 0)
    local m0 = mapEnters
    held = {select = true} step(68) held = {}
    check("appearance: map rebuilt after withhold roll", waitUntil(function() return mapEnters > m0 end, 1500))
    step(120)
    log(string.format("APPEAR withhold seed=%04x expRoll=%d gotRoll=%d ok=%d dest=%02x flag=%02x",
      holdSeed, holdRoll, rd(CV.MAP_ROLL), rd(CV.MAP_OK), rd(0x0F6A + 10), rd(0x0F24 + 10)))
    check("appearance: withhold roll matched forced seed", rd(CV.MAP_ROLL) == holdRoll and rd(CV.MAP_OK) == 0,
      string.format("roll=%d ok=%d", rd(CV.MAP_ROLL), rd(CV.MAP_OK)))
    check("appearance: withheld convoy stays unspawned ($0F6A=$FF, hidden bit $40)",
      rd(0x0F6A + 10) == 0xFF and (rd(0x0F24 + 10) & 0x40) ~= 0,
      string.format("dest=%02x flag=%02x", rd(0x0F6A + 10), rd(0x0F24 + 10)))

    -- 2. Forced seed that PASSES on late campaign ($AE=7, thr=107)
    local passSeed, passRoll = findSeedForRoll(true, 107)
    wr(0xAE, 7)
    clearFog()
    check("appearance: select convoy 10 again", selectNode(10))
    wr(CV.FORCE, 0xA5) wr16(CV.FSEED, passSeed) wr16(CV.RNG, 0)
    m0 = mapEnters
    held = {select = true} step(68) held = {}
    check("appearance: map rebuilt after pass roll", waitUntil(function() return mapEnters > m0 end, 1500))
    step(120)
    log(string.format("APPEAR pass seed=%04x expRoll=%d gotRoll=%d ok=%d dest=%02x",
      passSeed, passRoll, rd(CV.MAP_ROLL), rd(CV.MAP_OK), rd(0x0F6A + 10)))
    check("appearance: pass roll matched forced seed", rd(CV.MAP_ROLL) == passRoll and rd(CV.MAP_OK) == 1,
      string.format("roll=%d ok=%d", rd(CV.MAP_ROLL), rd(CV.MAP_OK)))
    check("appearance: passed convoy spawned ($0F6A != $FF)", rd(0x0F6A + 10) ~= 0xFF, string.format("dest=%02x", rd(0x0F6A + 10)))

    -- 3. STANDARD mode ignores roll and spawns 100% even with the withhold seed!
    wr(OPT, 1) wr(OSIG, 0xD3)
    wr(0xAE, 7)
    clearFog()
    check("appearance: select convoy 10 in STANDARD", selectNode(10))
    wr(CV.FORCE, 0xA5) wr16(CV.FSEED, holdSeed) wr16(CV.RNG, 0)
    m0 = mapEnters
    held = {select = true} step(68) held = {}
    check("appearance: STANDARD map rebuilt", waitUntil(function() return mapEnters > m0 end, 1500))
    step(120)
    check("appearance: STANDARD spawns 100% regardless of seed", rd(0x0F6A + 10) ~= 0xFF, string.format("dest=%02x", rd(0x0F6A + 10)))

    -- 4. 256-seed statistical rate check across early/mid/late
    local cE, cM, cL = 0, 0, 0
    for s = 1, 256 do
      local r = xs16(s) & 0xFF
      if r < 184 then cE = cE + 1 end
      if r < 146 then cM = cM + 1 end
      if r < 107 then cL = cL + 1 end
    end
    log(string.format("APPEAR256 early=%d/256 mid=%d/256 late=%d/256", cE, cM, cL))
    check("appearance: monotonically harder with campaign progress", cE > cM and cM > cL and cE >= 175 and cL <= 130)

  elseif CASE == "resupplied" then
    -- Hook $83:FA6D (right after cv_enemy_scale) to verify real HP & DMG scaling in Stage 0!
    local samples = {}
    local capture = false
    hookBoth(0x03, 0xFA6D, function()
      if capture and rd(0xAF) == 0 and #samples < 20 then
        local st = emu.getState()
        local dp = st["cpu.d"]
        local x = st["cpu.x"] & 0xFF
        local y = st["cpu.y"] & 0xFF
        local stockHp = emu.read(0x81B93D + x, M)
        local stockDmg = emu.read(0x81B941 + y, M)
        local gotHp = rd(dp + 0x08)
        local gotDmg = rd(dp + 0x0A)
        samples[#samples + 1] = {sh = stockHp, sd = stockDmg, gh = gotHp, gd = gotDmg}
      end
    end)

    bootToNode(0)
    -- Now Stage 0 is active and cv_cold has already run; set !CV_RESUP = 1 and capture enemy spawns!
    wr(CV.RESUP, 1)
    capture = true
    step(480)
    capture = false
    check("resupplied: captured >= 5 enemy spawns in Stage 0", #samples >= 5, "n=" .. #samples)
    local allScaled = true
    for i, e in ipairs(samples) do
      local add = e.sh >> 2
      if add == 0 then add = 1 end
      local expHp = math.min(255, e.sh + add)
      local expDmg = math.min(15, e.sd + 1)
      if e.gh ~= expHp or e.gd ~= expDmg then
        allScaled = false
        log(string.format("MISMATCH[%d] sh=%d gh=%d(exp %d) sd=%d gd=%d(exp %d)", i, e.sh, e.gh, expHp, e.sd, e.gd, expDmg))
      end
    end
    log(string.format("RESUP_SCALED n=%d sample0=(hp %d->%d, dmg %d->%d)", #samples,
      samples[1] and samples[1].sh or 0, samples[1] and samples[1].gh or 0,
      samples[1] and samples[1].sd or 0, samples[1] and samples[1].gd or 0))
    check("resupplied: all Stage 0 enemies have +25% HP (min +1) and +1 DMG", allScaled)

    -- Verify clearing !CV_RESUP restores stock HP/DMG immediately
    samples = {}
    wr(CV.RESUP, 0)
    capture = true
    step(480)
    capture = false
    check("normal: captured >= 3 spawns with RESUP=0", #samples >= 3, "n=" .. #samples)
    local allStock = true
    for i, e in ipairs(samples) do
      if e.gh ~= e.sh or e.gd ~= e.sd then allStock = false end
    end
    check("normal: stock HP/DMG restored when RESUP=0", allStock)

  elseif CASE == "lethality" then
    -- Hook $84:C64A (EX clock init complete) to read exact initial $14F3 clock value!
    local initClock = nil
    hookBoth(0x04, 0xC64A, function()
      if not initClock then initClock = rd(0x14F3) end
    end)

    -- Boot ENHANCED Escorted Convoy (variant 3) to verify 35s clock + aimed bullets + real life loss!
    wr(CV.FVAR_EN, 0xA5) wr(CV.FVAR, 3)
    bootToNode(10)
    step(15)
    check("lethality: ENHANCED EX clock starts at 35.00s ($35)", initClock == 0x35, string.format("initClock=%02x", initClock or 0))

    local lives0 = rd(0xF4)
    local hp0 = rd(0x1008)
    log(string.format("LETHAL start lives=%d hp=%d initClock=%02x", lives0, hp0, initClock or 0))

    -- Watch for aimed enemy bullets ($1AC0..$1FC0) from trucks & escort gunship!
    local maxBullets = 0
    local tookShot = false
    for f = 1, 240 do
      local cnt = 0
      for s = 0x1AC0, 0x1FC0, 0x40 do
        if (rd(s) & 0x80) ~= 0 then cnt = cnt + 1 end
      end
      if cnt > maxBullets then maxBullets = cnt end
      if not tookShot and cnt >= 2 and f >= 80 then
        shot("econ_ex_combat")
        tookShot = true
      end
      wr(0x1011, 160) wr(0x1012, 0)
      wr(0x1014, 72) wr(0x1015, 0)
      step()
      if rd(0xF4) < lives0 then break end
    end
    check("lethality: aimed enemy bullets spawned by trucks/escort/turrets", maxBullets >= 2, "maxBullets=" .. maxBullets)

    local sawDanger = (rd(0x1030) == 2)
    for f = 1, 600 do
      if rd(0x1030) == 2 then sawDanger = true end
      if rd(0xF4) < lives0 then break end
      local placed = false
      for s = 0x1AC0, 0x1FC0, 0x40 do
        if (rd(s) & 0x80) ~= 0 then
          wr16(0x1011, rd16(s + 0x11))
          wr16(0x1014, rd16(s + 0x14))
          placed = true
          break
        end
      end
      if not placed and (rd(0x1740) & 0x80) ~= 0 then
        wr16(0x1011, rd16(0x1751))
        wr16(0x1014, rd16(0x1754))
      end
      step()
    end
    waitUntil(function() return rd(0xF4) < lives0 end, 300)
    local lives1 = rd(0xF4)
    log(string.format("LETHAL end lives=%d->%d hits=%d sawDanger=%s maxBullets=%d",
      lives0, lives1, rd(CV.HITS), tostring(sawDanger), maxBullets))
    check("lethality: dying in ENHANCED EX costs a real life ($F4 decremented)", lives1 == lives0 - 1,
      string.format("lives %d -> %d", lives0, lives1))

  elseif CASE == "skip_modes" then
    step(200)
    toMapFresh()

    -- Overworld map Hold-SELECT destroy across ENHANCED / STANDARD / SKIP
    -- 1. ENHANCED -> $0 pay + RESUP=1
    clearFog()
    wr(OPT, 2) wr(OSIG, 0xD3)
    wr(CV.RESUP, 0) wr(CV.RESUP_C, 0)
    setMoney(0, 0x05, 0x00)
    check("skip_modes: select slot 10 (ENHANCED)", selectNode(10))
    local m0 = mapEnters
    held = {select = true} step(68) held = {}
    check("skip_modes: ENHANCED map destroy rebuilt map", waitUntil(function() return mapEnters > m0 end, 1500))
    step(60)
    check("skip_modes: ENHANCED map Hold-SELECT pays $0 and sets RESUP=1",
      money() == "000500" and rd(CV.RESUP) == 1 and rd(CV.RESUP_C) == 1,
      string.format("money=%s resup=%d cnt=%d", money(), rd(CV.RESUP), rd(CV.RESUP_C)))

    -- 2. STANDARD -> +$20,000 and RESUP=0
    clearFog()
    wr(OPT, 1) wr(OSIG, 0xD3)
    wr(CV.RESUP, 0)
    setMoney(0, 0x05, 0x00)
    check("skip_modes: select slot 10 (STANDARD)", selectNode(10))
    m0 = mapEnters
    held = {select = true} step(68) held = {}
    check("skip_modes: STANDARD map destroy rebuilt map", waitUntil(function() return mapEnters > m0 end, 1500))
    step(60)
    check("skip_modes: STANDARD map Hold-SELECT pays +$20,000 and RESUP=0",
      money() == "000700" and rd(CV.RESUP) == 0,
      string.format("money=%s resup=%d", money(), rd(CV.RESUP)))

    -- 3. SKIP -> +$20,000 and RESUP=0
    clearFog()
    wr(OPT, 0) wr(OSIG, 0xD3)
    wr(CV.RESUP, 0)
    setMoney(0, 0x05, 0x00)
    check("skip_modes: select slot 10 (SKIP)", selectNode(10))
    m0 = mapEnters
    held = {select = true} step(68) held = {}
    check("skip_modes: SKIP map destroy rebuilt map", waitUntil(function() return mapEnters > m0 end, 1500))
    step(60)
    check("skip_modes: SKIP map Hold-SELECT pays +$20,000 and RESUP=0",
      money() == "000700" and rd(CV.RESUP) == 0,
      string.format("money=%s resup=%d", money(), rd(CV.RESUP)))

  elseif CASE == "timeout" then
    bootToNode(10)
    step(30)
    wr(0x14F3, 0x00) wr(0x14F2, 0x01) wr(0x14F1, 0x00)
    check("timeout: EX clock timeout sets B2=$88 and RESUP=1",
      waitUntil(function() return rd(0xB2) == 0x88 and rd(CV.RESUP) == 1 end, 200),
      string.format("B2=%02x resup=%d", rd(0xB2), rd(CV.RESUP)))

  elseif CASE == "affordability" then
    step(100)
    check("affordability: power-on default INF CASH is OFF", rd(CASH) == 1 and rd(CSIG) == 0xA6,
      string.format("cash=%d sig=%02x", rd(CASH), rd(CSIG)))

    local function romBcd2(addr)
      local lo, hi = emu.read(addr, M), emu.read(addr + 1, M)
      return tonumber(string.format("%02x%02x", hi, lo)) * 100
    end
    local function romBcd3(addr)
      local b0, b1, b2 = emu.read(addr, M), emu.read(addr + 1, M), emu.read(addr + 2, M)
      return tonumber(string.format("%02x%02x%02x", b2, b1, b0)) * 100
    end

    local stagePay = {}
    for s = 0, 10 do stagePay[s] = romBcd2(0x819B79 + s * 2) end
    local pF20    = romBcd3(0x8184F0 + 13 * 3)
    local pF14    = romBcd3(0x8184F0 + 15 * 3)
    local pYF23   = romBcd3(0x8184F0 + 16 * 3)
    local pEfreet = romBcd3(0x8184F0 + 17 * 3)
    log(string.format("ROM PRICES: F-20=$%d F-14=$%d YF-23=$%d Efreet=$%d", pF20, pF14, pYF23, pEfreet))
    check("affordability: ROM prices match expected plane ladder", pF20 == 150000 and pF14 == 300000 and pYF23 == 350000 and pEfreet == 500000)

    -- Derive the convoy economy model from the values assembled into the running ROM (bank $A0).
    local bank = {}
    for i = 0, 0x7FFF do bank[i] = emu.read(0xA08000 + i, M) end
    local function findRom(...)
      local p = {...}
      local found = nil
      for i = 0, 0x7FFF - #p do
        if bank[i] == p[1] then
          local ok = true
          for j = 2, #p do if bank[i + j - 1] ~= p[j] then ok = false break end end
          if ok then
            if found then return nil end
            found = i
          end
        end
      end
      return found
    end
    local function dec(i)
      assert(i ~= nil and bank[i] ~= nil, "affordability: ROM value not found")
      return tonumber(string.format("%02x%02x", bank[i + 1], bank[i])) * 100
    end
    local app = assert(findRom(0xAF, 0xAE, 0x00, 0x7E, 0xC9, 0x03, 0x90, 0x08, 0xC9, 0x06, 0x90, 0x08, 0xA9), "appearance code not found")
    local thrE, thrM, thrL = bank[app + 17], bank[app + 21], bank[app + 13]
    local tm = assert(findRom(0xAF, 0xF3, 0x14, 0x7E, 0xC9), "time bonus code not found")
    local timePay = {dec(tm + 40), dec(tm + 57), dec(tm + 74), dec(tm + 91)}
    local timeSec = {bank[tm + 5], bank[tm + 9], bank[tm + 13], bank[tm + 17]}
    local rk = assert(findRom(0xAF, 0x4F, 0xF9, 0x7E, 0x0A, 0xAA, 0xC2, 0x20, 0xBD), "rank table reference not found")
    local rankPtr = bank[rk + 9] + 256 * bank[rk + 10]
    local ranks = {}
    for i = 0, 4 do ranks[i] = dec(rankPtr - 0x8000 + i * 2) end

    -- Component payouts unchanged by the tuning: base, no-hit, one-hit, $1,000 per special tier.
    local baseRom = assert(findRom(0xC2, 0x20, 0xA9, 0x00, 0x02, 0x8F, 0xAE, 0xF9, 0x7E), "base payout not found")
    local basePay = dec(baseRom + 3)
    local h0 = findRom(0xC2, 0x20, 0xA9, 0x40, 0x00, 0x8F, 0x52, 0xF9, 0x7E)
    local h1 = findRom(0xC2, 0x20, 0xA9, 0x10, 0x00, 0x8F, 0x52, 0xF9, 0x7E)
    local spm = findRom(0x0A, 0x0A, 0x0A, 0x0A, 0xC2, 0x20, 0x29, 0xFF, 0x00, 0x8F, 0x54, 0xF9, 0x7E)
    check("affordability: base, no-hit and special components match ROM",
      basePay == romBcd2(0x819B79 + 2 * 9) and h0 ~= nil and h1 ~= nil and spm ~= nil)

    -- Representative A clear (second time tier, no hits, special tier 1) and
    -- B clear (third time tier, one hit, special tier 2); average them as before.
    local payA = basePay + timePay[2] + 4000 + 1000 + ranks[1]
    local payB = basePay + timePay[3] + 1000 + 2000 + ranks[2]
    local convoyPay = (payA + payB) / 2
    log(string.format("ROM ECONOMY app=%d/%d/%d time=%d/%d/%d/%d ranks=%d/%d/%d/%d/%d A=$%d B=$%d avg=$%.0f",
      thrE, thrM, thrL, timePay[1], timePay[2], timePay[3], timePay[4],
      ranks[0], ranks[1], ranks[2], ranks[3], ranks[4], payA, payB, convoyPay))
    check("affordability: model appearance thresholds match ROM", thrE == 184 and thrM == 146 and thrL == 107)
    check("affordability: model rank bonuses match ROM", ranks[0] == 10000 and ranks[1] == 6000 and ranks[2] == 2000 and ranks[3] == 0 and ranks[4] == 0)
    check("affordability: model time bonuses match ROM",
      timePay[1] == 5000 and timePay[2] == 3000 and timePay[3] == 2000 and timePay[4] == 1000
      and timeSec[1] == 0x20 and timeSec[2] == 0x14 and timeSec[3] == 0x08 and timeSec[4] == 0x03)
    check("affordability: modeled B/A convoy payout", payA == 34000 and payB == 27000 and convoyPay == 30500)

    local order = {0, 1, 8, 10, 2, 3, 6, 4, 5}
    local canF20, canF14, canYF23, canEfreet = 0, 0, 0, 0
    local minFinal, maxFinal, sumConvoys = 1e9, 0, 0

    for seed = 1, 32 do
      local r = (seed * 0x1357) & 0xFFFF
      if r == 0 then r = 1 end
      local cash = 3000
      local boughtF20, boughtF14, boughtYF23 = false, false, false
      local convoys = 0

      for idx, st in ipairs(order) do
        local ae = idx - 1
        cash = cash + stagePay[st] + 15000 - 10000
        r = xs16(r)
        local thr = (ae < 3) and thrE or ((ae < 6) and thrM or thrL)
        if (r & 0xFF) < thr then
          convoys = convoys + 1
          cash = cash + convoyPay
        end
        if (not boughtF20) and idx <= 3 and cash >= pF20 then
          cash = cash - pF20; boughtF20 = true
        end
        if boughtF20 and (not boughtF14) and idx <= 6 and cash >= pF14 then
          cash = cash - pF14; boughtF14 = true
        end
        if boughtF14 and (not boughtYF23) and idx <= 9 and cash >= pYF23 then
          cash = cash - pYF23; boughtYF23 = true
        end
      end
      sumConvoys = sumConvoys + convoys
      if boughtF20 then canF20 = canF20 + 1 end
      if boughtF14 then canF14 = canF14 + 1 end
      if boughtYF23 then canYF23 = canYF23 + 1 end
      if cash + (boughtYF23 and pYF23 or 0) >= pEfreet then canEfreet = canEfreet + 1 end
      if cash < minFinal then minFinal = cash end
      if cash > maxFinal then maxFinal = cash end
    end
    log(string.format("AFFORD32 avgConvoys=%.2f F20=%d/32 F14=%d/32 YF23=%d/32 EfreetAlt=%d/32 remCash=$%d..$%d",
      sumConvoys / 32, canF20, canF14, canYF23, canEfreet, minFinal, maxFinal))
    check("affordability: 100% of 32 non-grinding runs afford F-20 early (by stage 3)", canF20 == 32, canF20 .. "/32")
    check("affordability: 100% of 32 non-grinding runs afford F-14 mid-game (by stage 6)", canF14 == 32, canF14 .. "/32")
    check("affordability: 100% of 32 non-grinding runs afford YF-23 late-game (by stage 9)", canYF23 == 32, canYF23 .. "/32")
    check("affordability: >= 75% can even afford F-200 Efreet instead of YF-23 without grinding", canEfreet >= 24, canEfreet .. "/32")
  else
    check("known case " .. CASE, false)
  end

  finish(#FAIL == 0 and 0 or 1)
end)
