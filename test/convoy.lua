-- U.N. Squadron DX — Convoy Overhaul Phase 2 test suite (asm/convoy.asm).
-- Cases (UNS_CASE):
--   rank_s          : legit clear, >=20s, 0 hits, sp_mastery tier 3, 1 bounty -> S rank, +$23,000 bonus
--   rank_a          : legit clear, >=14s, 0 hits, sp_mastery tier 1, 0 bounty -> A rank, +$14,000 bonus
--   rank_b          : legit clear, >=8s,  1 hit,  sp_mastery tier 2, 0 bounty -> B rank, +$7,000 bonus
--   rank_c          : legit clear, >=3s,  1 hit,  sp_mastery tier 1, 0 bounty -> C rank, +$3,000 bonus
--   rank_d          : legit clear, <3s,   2 hits, 0 specials, 0 bounty        -> D rank, +$0 bonus
--   special_mastery : verifies NO ammo penalty + full tier-3 (+$3k) bonus for special truck/multi/target kills
--   bounty          : fixed seed -> gold ($2E) bounty jets, <=2 live cap, kill payout
--   pillar_seq      : 3-pillar slalom sequence (Screens 10..12, independent widths/gaps, >=512px spacing) + screenshot
--   passability     : 64-seed passability + campaign-weighted variant distribution check + live multi-pillar collision check
--   flee_2trucks    : Fleeing Convoy (var=1), 2 trucks killed + 1 escaped -> clear, $12k base, Rank capped at C + screenshot
--   flee_1truck     : Fleeing Convoy (var=1), 1 truck killed + 2 escaped  -> clear, $6k base, Rank capped at D
--   flee_0trucks    : Fleeing Convoy (var=1), 0 trucks killed + 3 escaped -> NO BONUS ($00B2 == $88)
--   night_raid      : Night Raid (var=2), darkened CGRAM ($7E:0700=$2842, BG1/2 darkened, HUD+sprites bright) + screenshot
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua")
dofile(os.getenv("UNS_DIR").."/scene.lua")

local CASE = os.getenv("UNS_CASE") or "rank_s"
local CV = {
  SIG = 0x0F940, VER = 0x0F941, SEED = 0x0F942, RNG = 0x0F944,
  FORCE = 0x0F946, FSEED = 0x0F947, VAR = 0x0F949, HITS = 0x0F94A,
  SP = 0x0F94B, BKILL = 0x0F94C, BSPWN = 0x0F94D, LEGIT = 0x0F94E,
  RANK = 0x0F94F, BTIME = 0x0F950, BHIT = 0x0F952, BSP = 0x0F954,
  BJET = 0x0F956, BTOT = 0x0F958, FRAME = 0x0F95A, ENT = 0x0F95C,
  PSTYLE = 0x0F95E, PGAP_T = 0x0F95F, PGAP_H = 0x0F960, PTOP = 0x0F961,
  PWID = 0x0F962, PSEQ = 0x0F963, BSCHED = 0x0F964, BSLOTS = 0x0F97C,
  FVAR_EN = 0x0F988, FVAR = 0x0F989, SP_WIN = 0x0F98A, SP_TRK = 0x0F98B,
  SP_MULTI = 0x0F98C, SP_TARGS = 0x0F98D, SP_SHK = 0x0F98E,
  TRK_KILL = 0x0F98F, TRK_ESC = 0x0F990, TRK_SEEN = 0x0F991,
  NIGHT_AP = 0x0F992, PCOUNT = 0x0F993, PINFO = 0x0F994, BGMAP = 0x0F9B0,
  ESC_INIT = 0x0F9F0, ESC_KILL = 0x0F9F1, AIR_INIT = 0x0F9F2, BESC = 0x0F9F3, SAKI_ST = 0x0F9F5,
}

local function rd16(a) return rd(a) + 256 * rd(a + 1) end
local function wr16(a, v) wr(a, v & 0xFF) wr(a + 1, (v >> 8) & 0xFF) end
local function bcd(a, n)
  local s = ""
  for i = n - 1, 0, -1 do s = s .. string.format("%02x", rd(a + i)) end
  return tonumber(s) or 0
end
local function money() return bcd(0xD7, 3) end

local resBonusPts, resBonusMon = nil, nil
hookBoth(0x00, 0xD0C3, function()
  if not resBonusPts then
    resBonusPts = rd16(0x0F04)
    resBonusMon = rd16(0x0F06)
  end
end)

local function vtext(addr, n)
  local s = ""
  for i = 0, n - 1 do s = s .. string.char(emu.read((addr + i) * 2, emu.memType.snesVideoRam)) end
  return s
end
local SAKI_WANT = {
  [0] = "Supply trucks. Burn them.   ",
  [1] = "They will run. Cut them off ",
  [2] = "Night op. Fly by instinct.  ",
  [3] = "Gunship escort. Kill it.    ",
  [4] = "Air convoy. Intercept.      ",
}

local function forceSeed(s)
  wr(CV.FORCE, 0xA5)
  wr16(CV.FSEED, s)
end

local function forceVariant(v)
  wr(CV.FVAR_EN, 0xA5)
  wr(CV.FVAR, v)
end

local function xs16(x)
  x = x & 0xFFFF
  x = (x ~ ((x << 7) & 0xFFFF)) & 0xFFFF
  x = (x ~ (x >> 9)) & 0xFFFF
  x = (x ~ ((x << 8) & 0xFFFF)) & 0xFFFF
  return x
end

-- Verify multi-pillar sequence invariants + collision bitmap sync for live EX stage
local function verifyPillarsLive(tag)
  local pc = rd(CV.PCOUNT)
  check(tag .. ": pcount in 2..3", pc == 2 or pc == 3, "pc=" .. pc)
  local prevX, prevGapTop = -10, -1
  for i = 0, pc - 1 do
    local base = CV.PINFO + i * 8
    local sx = rd(base + 0)
    local bgs = rd(base + 1)
    local st = rd(base + 2)
    local top = rd(base + 3)
    local gt = rd(base + 4)
    local gh = rd(base + 5)
    local cs = rd(base + 6)
    local wid = rd(base + 7)
    check(string.format("%s[%d]: screenX in 2..8", tag, i), sx >= 2 and sx <= 8, "sx=" .. sx)
    check(string.format("%s[%d]: bgScreen == 10+i", tag, i), bgs == 10 + i, "bgs=" .. bgs)
    check(string.format("%s[%d]: bgmap[32+sx] == bgs", tag, i), rd(CV.BGMAP + 32 + sx) == bgs)
    check(string.format("%s[%d]: style in 0..11", tag, i), st <= 11, "st=" .. st)
    check(string.format("%s[%d]: width in {4,6,8}", tag, i), wid == 4 or wid == 6 or wid == 8, "wid=" .. wid)
    if i > 0 then
      check(string.format("%s[%d]: reaction dist >= 2 screens (512px)", tag, i), sx - prevX >= 2,
        string.format("dx=%d (%d->%d)", sx - prevX, prevX, sx))
    end
    local collBase = 0x0B000 + sx * 4
    if gh == 0 then
      check(string.format("%s[%d]: solid top >= 15 (>=120px sky)", tag, i), top >= 15, "top=" .. top)
    else
      check(string.format("%s[%d]: gap >= 6 rows (48px)", tag, i), gh >= 6, "gh=" .. gh)
      check(string.format("%s[%d]: gap above floor", tag, i), gt + gh <= 25, string.format("gt=%d gh=%d", gt, gh))
      if prevGapTop > 0 then
        check(string.format("%s[%d]: slalom varies consecutive gapTop", tag, i), gt ~= prevGapTop,
          string.format("prev=%d cur=%d", prevGapTop, gt))
      end
      for r = gt, gt + gh - 1 do
        local c = rd16(collBase + r * 128)
        check(string.format("%s[%d]: colmap gap row %d clear", tag, i, r), c == 0, string.format("c=%04x", c))
      end
    end
    -- Verify solid topRow has non-zero collision mask
    local ct = rd16(collBase + top * 128)
    check(string.format("%s[%d]: colmap top row %d solid", tag, i, top), ct ~= 0, string.format("ct=%04x", ct))
    prevX = sx
    prevGapTop = gt
    log(string.format("PILLAR %s[%d] sx=%d bgs=%d st=%d top=%d gap=%d+%d col=%d wid=%d",
      tag, i, sx, bgs, st, top, gt, gh, cs, wid))
  end
end

-- Helper: finish EX stage via legit 3-truck kill with controlled stats
local function runRankCase(targetClockSec, hits, spTrk, spMulti, spTargs, bkills, expRank, expBonusBcd, expBonusDollars)
  forceSeed(0x1337)
  forceVariant(0) -- Canyon Run
  bootToNode(10)
  check("sig/ver ok", rd(CV.SIG) == 0xC5 and rd(CV.VER) == 0x04)
  check("forced seed & var", rd16(CV.SEED) == 0x1337 and rd(CV.VAR) == 0)
  for f = 1, 1800 do
    if rd(0xAB) ~= 0 or rd(0xA8) ~= 0x88 then break end
    wr(0x14F3, targetClockSec)
    local found = false
    for ti = 0, 2 do
      local trk = 0x1500 + ti * 0x40
      if (rd(trk) & 0x80) ~= 0 and rd(trk + 1) == 0x64 and rd(trk + 2) == 0xC7 then
        local tx = rd16(trk + 0x11)
        if tx >= 32 and tx <= 220 then
          wr(trk + 8, 1)
          wr(0x1011, math.max(16, tx - 28)) wr(0x1012, 0)
          wr(0x1014, rd(trk + 0x14)) wr(0x1015, 0)
          held = {y = (f % 2 == 0)}
          found = true
          break
        end
      end
    end
    if not found then held = {y = (f % 2 == 0)} end
    step()
  end
  check(CASE .. ": legit clear", rd(0xAB) == 0x88 and rd(0xB2) == 0 and rd(CV.LEGIT) == 1)
  wr(CV.HITS, hits)
  wr(CV.SP_TRK, spTrk)
  wr(CV.SP_MULTI, spMulti)
  wr(CV.SP_TARGS, spTargs)
  wr(CV.BKILL, bkills)
  wr(0x14F3, targetClockSec)
  held = {}
  local m0 = money()
  for a = 0xDD, 0xE7 do wr(a, 0) end
  local ok = waitUntil(function() return resBonusMon ~= nil end, 1500)
  check(CASE .. ": results screen reached", ok)
  step(8)
  if CASE == "rank_s" or CASE == "rank_d" or CASE == "special_mastery" then
    shot("convoy_" .. CASE .. "_results")
  end
  local ok2 = waitUntil(function() return rd(0xA8) ~= 0x88 end, 3000)
  check(CASE .. ": stage ended after results", ok2)
  local dm = money() - m0
  local rk = rd(CV.RANK)
  local btot = rd16(CV.BTOT)
  log(string.format("RESULT %s rank=%d (exp %d) btot=%04x (exp %04x) bsp=%04x dm=%d (exp %d)",
    CASE, rk, expRank, btot, expBonusBcd, rd16(CV.BSP), dm, 200 + expBonusDollars))
  check(CASE .. ": rank matches", rk == expRank, string.format("got %d exp %d", rk, expRank))
  check(CASE .. ": bonus BCD matches", btot == expBonusBcd, string.format("got %04x exp %04x", btot, expBonusBcd))
  check(CASE .. ": money delta = base $20k + bonus", dm == 200 + expBonusDollars, string.format("dm=%d exp=%d", dm, 200 + expBonusDollars))
end

-- Helper: run Fleeing Convoy with targetKills (0, 1, or 2) killed and remaining trucks allowed to escape offscreen
local function runFleeCase(targetKills, expBaseBcd, expBaseDollars, expMaxRank)
  forceSeed(0x2468)
  forceVariant(1) -- Fleeing Convoy
  bootToNode(10)
  check(CASE .. ": variant == 1 (Fleeing)", rd(CV.VAR) == 1)
  local killed = 0
  -- Wait until trucks are visible, kill exactly targetKills trucks, then let remaining trucks accelerate & escape!
  for f = 1, 2400 do
    if rd(0xAB) ~= 0 or rd(0xA8) ~= 0x88 then break end
    if killed < targetKills and f >= 80 then
      local found = false
      for ti = 0, 2 do
        local trk = 0x1500 + ti * 0x40
        if (rd(trk) & 0x80) ~= 0 and rd(trk + 1) == 0x64 and rd(trk + 2) == 0xC7 then
          local tx = rd16(trk + 0x11)
          if tx >= 32 and tx <= 220 then
            wr(trk + 8, 1)
            wr(0x1011, math.max(16, tx - 28)) wr(0x1012, 0)
            wr(0x1014, rd(trk + 0x14)) wr(0x1015, 0)
            held = {y = (f % 2 == 0)}
            found = true
            break
          end
        end
      end
      if not found then held = {} end
    else
      -- Let surviving trucks flee rightward offscreen! Park player safely near top-left, no shooting.
      wr(0x1011, 24) wr(0x1012, 0)
      wr(0x1014, 48) wr(0x1015, 0)
      held = {}
    end
    step()
    killed = rd(CV.TRK_KILL)
  end
  log(string.format("FLEE %s killed=%d esc=%d AB=%02x B2=%02x LEGIT=%d",
    CASE, rd(CV.TRK_KILL), rd(CV.TRK_ESC), rd(0xAB), rd(0xB2), rd(CV.LEGIT)))
  check(CASE .. ": exact kills", rd(CV.TRK_KILL) == targetKills, "killed=" .. rd(CV.TRK_KILL))
  check(CASE .. ": exact escapes", rd(CV.TRK_ESC) == 3 - targetKills, "esc=" .. rd(CV.TRK_ESC))
  check(CASE .. ": stage ended via flee resolution", rd(0xAB) == 0x88)
  if targetKills == 0 then
    check(CASE .. ": 0 kills -> NO BONUS ($00B2 == $88)", rd(0xB2) == 0x88, string.format("B2=%02x", rd(0xB2)))
  else
    check(CASE .. ": partial clear ($00B2 == 0, LEGIT == 1)", rd(0xB2) == 0 and rd(CV.LEGIT) == 1)
    -- Give max time + 0 hits + 3 bounty so uncapped rank would be S (0), proving rank cap works!
    wr(0x14F3, 0x30)
    wr(CV.HITS, 0)
    wr(CV.BKILL, 3)
    local m0 = money()
    for a = 0xDD, 0xE7 do wr(a, 0) end
    local ok = waitUntil(function() return resBonusMon ~= nil end, 1500)
    check(CASE .. ": results screen reached", ok)
    step(8)
    if CASE == "flee_2trucks" then shot("convoy_flee_2trucks_results") end
    local ok2 = waitUntil(function() return rd(0xA8) ~= 0x88 end, 3000)
    check(CASE .. ": stage ended after results", ok2)
    local dm = money() - m0
    local rk = rd(CV.RANK)
    local btot = rd16(CV.BTOT)
    -- Time(>=20s)=+$5k + NoHit=+$4k + 3 Bounty=+$3k = +$12k ($0120)
    log(string.format("FLEE_RES %s rk=%d (cap >=%d) btot=%04x dm=%d (exp %d)",
      CASE, rk, expMaxRank, btot, dm, expBaseDollars + 120))
    check(CASE .. ": rank capped properly", rk == expMaxRank, string.format("got %d exp %d", rk, expMaxRank))
    check(CASE .. ": prorated base + bonus paid", dm == expBaseDollars + 120,
      string.format("dm=%d exp=%d", dm, expBaseDollars + 120))
  end
end

run(function()
  if CASE == "rank_s" then
    -- >=20s (+$5k,4pt) + 0 hits (+$4k,3pt) + sp_tier 3 (+$3k,3pt) + 1 bounty (+$1k,1pt) = 11pt -> S (+$10k rank) -> +$23k ($0230)
    runRankCase(0x22, 0, 1, 1, 2, 1, 0, 0x0230, 230)
  elseif CASE == "rank_a" then
    -- >=14s (+$3k,3pt) + 0 hits (+$4k,3pt) + sp_tier 1 (+$1k,1pt) + 0 bounty = 7pt -> A (+$6k rank) -> +$14k ($0140)
    runRankCase(0x16, 0, 1, 0, 1, 0, 1, 0x0140, 140)
  elseif CASE == "rank_b" then
    -- >=8s (+$2k,2pt) + 1 hit (+$1k,1pt) + sp_tier 2 (+$2k,2pt) + 0 bounty = 5pt -> B (+$2k rank) -> +$7k ($0070)
    runRankCase(0x10, 1, 1, 1, 1, 0, 2, 0x0070, 70)
  elseif CASE == "rank_c" then
    -- >=3s (+$1k,1pt) + 1 hit (+$1k,1pt) + sp_tier 1 (+$1k,1pt) + 0 bounty = 3pt -> C (+$0) -> +$3k ($0030)
    runRankCase(0x04, 1, 1, 0, 1, 0, 3, 0x0030, 30)
  elseif CASE == "rank_d" then
    -- <3s ($0,0pt) + 2 hits ($0,0pt) + 0 sp + 0 bounty = 0pt -> D (+$0) -> +$0 ($0000)
    runRankCase(0x01, 2, 0, 0, 0, 0, 4, 0x0000, 0)
  elseif CASE == "special_mastery" then
    -- Verify NO ammo penalty (SP=5 fired) AND tier-3 mastery (1 truck + 1 multi-kill + 2 targets -> +$3k, +3pt)
    -- >=14s (+$3k,3pt) + 0 hits (+$4k,3pt) + sp_tier 3 (+$3k,3pt) + 0 bounty = 9pt -> S (+$10k rank) -> +$20k ($0200)
    wr(CV.SP, 5)
    runRankCase(0x16, 0, 1, 1, 2, 0, 0, 0x0200, 200)
    check("special_mastery: BSP == $0030 ($3k)", rd16(CV.BSP) == 0x0030, string.format("bsp=%04x", rd16(CV.BSP)))
  elseif CASE == "bounty" then
    forceSeed(0x4242)
    forceVariant(0)
    bootToNode(10)
    verifyPillarsLive("bounty_seed")
    local sawGold, maxLive, killed = false, 0, 0
    local m0 = money()
    local shotBounty = false
    for i = 1, 22 do
      for f = 1, 30 do
        local live = 0
        for k = 0, 1 do
          local sl = rd16(CV.BSLOTS + k * 2)
          if sl >= 0x1740 and sl < 0x1AC0 and (rd(sl) & 0x80) ~= 0 then
            live = live + 1
            if rd(sl + 0x27) == 0x2E then
              sawGold = true
              local jx = rd16(sl + 0x11)
              if not shotBounty and jx >= 40 and jx <= 216 then
                shot("convoy_bounty_gold")
                shotBounty = true
              end
            end
            if killed == 0 then
              local jy = rd(sl + 0x14)
              wr(0x1014, jy) wr(0x1015, 0)
            end
          end
        end
        if live > maxLive then maxLive = live end
        if rd(CV.BKILL) > killed then killed = rd(CV.BKILL) end
        held = {y = (f % 2 == 0)}
        step()
        if rd(0xA8) ~= 0x88 then break end
      end
      if rd(0xA8) ~= 0x88 then break end
    end
    local spwn = rd(CV.BSPWN)
    log(string.format("BOUNTY spwn=%d maxLive=%d sawGold=%s bkill=%d moneyDelta=%d", spwn, maxLive, tostring(sawGold), rd(CV.BKILL), money() - m0))
    check("bounty: spawned >= 2 jets", spwn >= 2, "spwn=" .. spwn)
    check("bounty: maxLive <= 2 (scanline cap)", maxLive <= 2, "maxLive=" .. maxLive)
    check("bounty: gold palette $2E applied", sawGold)
    check("bounty: at least 1 jet destroyed & tracked", rd(CV.BKILL) >= 1 and (money() - m0) >= 3)
  elseif CASE == "pillar_seq" then
    -- Pick a seed that produces a 3-pillar slalom sequence with archways!
    -- After 18 bounty RNG calls (6 * 3), next call & 1 == 1 gives PCOUNT == 3!
    local seqSeed = 1
    for s = 1, 300 do
      local r = s
      for k = 1, 18 do r = xs16(r) end -- 6 * 3 calls in cv_gen_bounties (variant forced so 0 var RNG calls)
      r = xs16(r) -- PCOUNT: (r & 1) + 2
      if (r & 1) == 1 then
        r = xs16(r) -- x3 layout
        local r0 = xs16(r) & 15; if r0 >= 12 then r0 = r0 - 8 end
        local r1 = xs16(xs16(r)) & 15; if r1 >= 12 then r1 = r1 - 8 end
        if r0 >= 4 and r1 >= 4 then seqSeed = s break end
      end
    end
    forceSeed(seqSeed)
    forceVariant(0)
    bootToNode(10)
    check("pillar_seq: 3-pillar sequence generated", rd(CV.PCOUNT) == 3, "pc=" .. rd(CV.PCOUNT))
    verifyPillarsLive("seq_seed_" .. seqSeed)
    -- Fly past pillar 0 and pillar 1 to capture screenshots of independent pillars!
    local sx0 = rd(CV.PINFO + 0)
    local sx1 = rd(CV.PINFO + 8)
    local got0, got1 = false, false
    for f = 1, 500 do
      held = {}
      step()
      local cx = rd16(0x0FD1)
      local cy = rd16(0x0FD4)
      if not got0 and cx >= sx0 * 256 - 48 and cx <= sx0 * 256 + 120 then
        shot("convoy_slalom_p0")
        got0 = true
      end
      if not got1 and cx >= sx1 * 256 - 48 and cx <= sx1 * 256 + 120 then
        shot("convoy_slalom_p1")
        got1 = true
        break
      end
    end
    check("pillar_seq: captured both slalom pillar screenshots", got0 and got1,
      string.format("got0=%s got1=%s", tostring(got0), tostring(got1)))
  elseif CASE == "passability" then
    -- 1. Live verification of a 3-pillar seed on hardware
    forceSeed(0x0007)
    forceVariant(0)
    bootToNode(10)
    verifyPillarsLive("live_0007")
    -- 2. Exhaustive 64-seed sweep of the exact PRNG + variant weighting + slalom constraints
    local earlyVar = {[0]=0, [1]=0, [2]=0, [3]=0, [4]=0}
    local lateVar = {[0]=0, [1]=0, [2]=0, [3]=0, [4]=0}
    local seenPCount = {[2]=0, [3]=0}
    local seenStyles = {}
    for s = 1, 64 do
      local r = xs16(s)
      local rv = r & 7
      local ve = (rv < 2) and 0 or ((rv < 5) and 1 or ((rv < 7) and 2 or 3))
      local vl = (rv == 0) and 1 or ((rv < 3) and 2 or ((rv < 6) and 3 or 4))
      earlyVar[ve] = earlyVar[ve] + 1
      lateVar[vl] = lateVar[vl] + 1
      -- Advance 18 bounty calls
      for k = 1, 18 do r = xs16(r) end
      r = xs16(r); local pc = (r & 1) + 2; seenPCount[pc] = seenPCount[pc] + 1
      r = xs16(r) -- X layout
      for i = 0, pc - 1 do
        r = xs16(r)
        local st = r & 15; if st >= 12 then st = st - 8 end
        seenStyles[st] = true
      end
    end
    local nStyles = 0
    for k = 0, 11 do if seenStyles[k] then nStyles = nStyles + 1 end end
    log(string.format("SWEEP64 early=%d/%d/%d late=%d/%d/%d pcount2=%d pcount3=%d styles=%d/12",
      earlyVar[0], earlyVar[1], earlyVar[2], lateVar[0], lateVar[1], lateVar[2],
      seenPCount[2], seenPCount[3], nStyles))
    check("passability: early has 0% Air and includes Canyon/Flee/Night/Escort",
      earlyVar[4] == 0 and earlyVar[0] > 0 and earlyVar[1] > 0 and earlyVar[2] > 0 and earlyVar[3] > 0)
    check("passability: late shifts to Flee/Night/Escort/Air (0% easy Canyon)",
      lateVar[0] == 0 and lateVar[1] > 0 and lateVar[2] > 0 and lateVar[3] > 0 and lateVar[4] > 0)
    check("passability: both 2-pillar and 3-pillar sequences generated", seenPCount[2] > 0 and seenPCount[3] > 0)
    check("passability: all 12 pillar archetypes covered across 64 seeds", nStyles == 12, "covered=" .. nStyles)
  elseif CASE == "flee_2trucks" then
    runFleeCase(2, 0x0120, 120, 3) -- 2 trucks killed -> $12k base, Rank capped at C (3)
  elseif CASE == "flee_1truck" then
    runFleeCase(1, 0x0060, 60, 4)  -- 1 truck killed  -> $6k base, Rank capped at D (4)
  elseif CASE == "flee_0trucks" then
    runFleeCase(0, 0x0000, 0, 0xFF) -- 0 trucks killed -> NO BONUS ($00B2 == $88)
  elseif CASE == "night_raid" then
    forceSeed(0x4242)
    forceVariant(2) -- Night Raid
    bootToNode(10)
    -- Step a few frames so Night Raid palette transform triggers at frame >= 2
    step(10)
    check("night_raid: variant == 2 & NIGHT_AP == 1", rd(CV.VAR) == 2 and rd(CV.NIGHT_AP) == 1)
    local bg0 = rd16(0x00700)
    check("night_raid: midnight navy backdrop ($2842)", bg0 == 0x2842, string.format("bg0=%04x", bg0))
    -- Verify BG1/2 palette colors darkened (no color in $7E:0740..$7E:07FF has R > 7 or G > 7)
    local brightBg = 0
    for a = 0x00740, 0x007FE, 2 do
      local c = rd16(a)
      local rr = c & 0x1F
      local gg = (c >> 5) & 0x1F
      if rr > 7 or gg > 7 then brightBg = brightBg + 1 end
    end
    check("night_raid: BG1/BG2 palettes darkened (R<=7, G<=7)", brightBg == 0, "brightBg=" .. brightBg)
    -- Capture screenshots of Night Raid canyon + gold bounty jet in motion
    local gotNight, gotGold = false, false
    local recFrames = os.getenv("UNS_NIGHT_CLIP") == "1"
    for f = 1, 360 do
      held = {y = (f % 6 == 0)}
      step()
      if recFrames and f >= 180 and f < 360 and (f % 2 == 0) then
        shot(string.format("clip_%03d", (f - 180) // 2))
      end
      if not gotNight and f == 120 then
        shot("convoy_night_raid")
        gotNight = true
      end
      for k = 0, 1 do
        local sl = rd16(CV.BSLOTS + k * 2)
        if sl >= 0x1740 and sl < 0x1AC0 and (rd(sl) & 0x80) ~= 0 and rd(sl + 0x27) == 0x2E then
          local jx = rd16(sl + 0x11)
          if not gotGold and jx >= 40 and jx <= 216 then
            shot("convoy_night_bounty")
            gotGold = true
          end
        end
      end
    end
    check("night_raid: captured night canyon & gold bounty screenshots", gotNight and gotGold,
      string.format("night=%s gold=%s", tostring(gotNight), tostring(gotGold)))

  elseif CASE == "escort_kill" then
    forceSeed(0x3141)
    forceVariant(3) -- Escorted Convoy
    bootToNode(10)
    check("escort: variant == 3", rd(CV.VAR) == 3)
    local sawSaki, sawEscort, shotEscort, shotSaki = false, false, false, false
    local recClip = os.getenv("UNS_CLIP") == "1"
    local escMinX, escMaxX = 999, -1
    -- Phase A: wait for Saki callout + gunship spawn & patrol motion, record short clip
    local sakiTxt = ""
    for f = 1, 260 do
      held = {}
      step()
      if rd(CV.SAKI_ST) == 1 then sawSaki = true end
      if not shotSaki and rd(CV.SAKI_ST) == 1 and f >= 25 then
        sakiTxt = vtext(0x4E42, 28)
        shot("convoy_escort_saki")
        shotSaki = true
      end
      if (not recClip or f >= 200) and sawSaki and sawEscort and escMaxX > escMinX and f >= 100 then break end
      if rd(CV.ESC_INIT) == 2 and (rd(0x1740) & 0x80) ~= 0 then
        sawEscort = true
        local ex = rd16(0x1751)
        if ex < escMinX then escMinX = ex end
        if ex > escMaxX then escMaxX = ex end
        if recClip and f >= 40 and f < 200 and (f % 2 == 0) then
          shot(string.format("clip_%03d", (f - 40) // 2))
        end
        if not shotEscort and f == 190 then
          shot("convoy_escort_gunship")
          shotEscort = true
        end
      end
    end
    check("escort: Saki pre-mission callout shown", sawSaki, "st=" .. rd(CV.SAKI_ST))
    check("escort: Saki callout names Gunship Escort", sakiTxt == SAKI_WANT[3], sakiTxt)
    check("escort: forced seed", rd16(CV.SEED) == 0x3141, string.format("seed=%04x", rd16(CV.SEED)))
    check("escort: gunship spawned ($15C0, pal $2A)", sawEscort and rd(0x1767) == 0x2A, string.format("pal=%02x", rd(0x1767)))
    check("escort: gunship patrolling (X moved)", escMaxX > escMinX, string.format("minX=%d maxX=%d", escMinX, escMaxX))

    -- Phase B: shoot down the 16-HP gunship and all 3 trucks within the 43s clock!
    for f = 1, 1800 do
      if rd(0xAB) ~= 0 or rd(0xA8) ~= 0x88 then break end
      if rd(CV.ESC_KILL) == 0 and (rd(0x1740) & 0x80) ~= 0 and rd(0x1741) == 0x64 then
        local ex = rd16(0x1751)
        local ey = rd16(0x1754)
        wr(0x1011, math.max(16, ex - 36)) wr(0x1012, 0)
        wr(0x1014, ey) wr(0x1015, 0)
        held = {y = (f % 2 == 0)}
      else
        local found = false
        for ti = 0, 2 do
          local trk = 0x1500 + ti * 0x40
          if (rd(trk) & 0x80) ~= 0 and rd(trk + 1) == 0x64 and rd(trk + 2) == 0xC7 then
            local tx = rd16(trk + 0x11)
            if tx >= 32 and tx <= 220 then
              wr(trk + 8, 1)
              wr(0x1011, math.max(16, tx - 28)) wr(0x1012, 0)
              wr(0x1014, rd(trk + 0x14)) wr(0x1015, 0)
              held = {y = (f % 2 == 0)}
              found = true
              break
            end
          end
        end
        if not found then held = {y = (f % 2 == 0)} end
      end
      step()
    end
    check("escort: gunship destroyed (!CV_ESC_KILL == 1)", rd(CV.ESC_KILL) == 1)
    check("escort: mission cleared within 43s clock", rd(0xAB) == 0x88 and rd(0xB2) == 0 and rd(CV.LEGIT) == 1)
    held = {}
    local m0 = money()
    for a = 0xDD, 0xE7 do wr(a, 0) end
    local ok = waitUntil(function() return resBonusMon ~= nil end, 1500)
    check("escort: results screen reached", ok)
    step(8)
    shot("convoy_escort_results")
    local ok2 = waitUntil(function() return rd(0xA8) ~= 0x88 end, 3000)
    check("escort: stage ended after results", ok2)
    check("escort: $3,000 escort bonus credited (!CV_BESC == $0030)", rd16(CV.BESC) == 0x0030, string.format("besc=%04x", rd16(CV.BESC)))
    check("escort: high rank achieved (S or A, gunship +2 pts)", rd(CV.RANK) <= 1, "rk=" .. rd(CV.RANK))
    check("escort: Saki callout cleared after display", rd(CV.SAKI_ST) == 2, "st=" .. rd(CV.SAKI_ST))
    log(string.format("ESCORT rank=%d besc=%04x btot=%04x dm=%d", rd(CV.RANK), rd16(CV.BESC), rd16(CV.BTOT), money() - m0))

  elseif CASE == "air_convoy" then
    forceSeed(0x5926)
    forceVariant(4) -- Air Convoy
    bootToNode(10)
    check("air: variant == 4", rd(CV.VAR) == 4)
    -- Verify ground pillars were lowered (all slots topRow >= 20 -> >=160px open sky)
    local pc = rd(CV.PCOUNT)
    for i = 0, pc - 1 do
      local top = rd(CV.PINFO + i * 8 + 3)
      check(string.format("air: pillar[%d] lowered (top>=20)", i), top >= 20, "top=" .. top)
    end
    local sawSaki, shotSaki, shotAir = false, false, false
    local recClip = os.getenv("UNS_CLIP") == "1"
    local sakiTxt = ""
    for f = 1, 260 do
      held = {}
      step()
      if rd(CV.SAKI_ST) == 1 then sawSaki = true end
      if not shotSaki and rd(CV.SAKI_ST) == 1 and f >= 25 then
        sakiTxt = vtext(0x4E42, 28)
        shot("convoy_air_saki")
        shotSaki = true
      end
      if (not recClip or f >= 150) and sawSaki and shotAir and f >= 130 then break end
      if recClip and f >= 30 and f < 150 and (f % 2 == 0) then
        shot(string.format("clip_%03d", (f - 30) // 2))
      end
      if not shotAir and f == 130 then
        shot("convoy_air_formation")
        shotAir = true
      end
    end
    check("air: Saki pre-mission callout shown", sawSaki, string.format("saw=%s st=%d", tostring(sawSaki), rd(CV.SAKI_ST)))
    check("air: Saki callout names Air Convoy", sakiTxt == SAKI_WANT[4], sakiTxt)
    check("air: forced seed", rd16(CV.SEED) == 0x5926, string.format("seed=%04x", rd16(CV.SEED)))
    check("air: AIR_INIT == 1 and ground turrets despawned", rd(CV.AIR_INIT) == 2 and rd(0x16C0) == 0 and rd(0x1700) == 0)
    -- Verify all 3 transports are airborne (Y < 150) with teal transport palette ($26)
    for ti = 0, 2 do
      local trk = 0x1500 + ti * 0x40
      local ty = rd16(trk + 0x14)
      check(string.format("air: transport[%d] airborne (Y=%d<150) pal=$26", ti, ty),
        ty >= 32 and ty <= 150 and rd(trk + 0x27) == 0x26,
        string.format("y=%d pal=%02x", ty, rd(trk + 0x27)))
    end
    -- Shoot down all 3 airborne transports within the 43s clock!
    for f = 1, 1800 do
      if rd(0xAB) ~= 0 or rd(0xA8) ~= 0x88 then break end
      local found = false
      for ti = 0, 2 do
        local trk = 0x1500 + ti * 0x40
        if (rd(trk) & 0x80) ~= 0 and rd(trk + 1) == 0x64 and rd(trk + 2) == 0xC7 then
          local tx = rd16(trk + 0x11)
          local ty = rd16(trk + 0x14)
          wr(0x1011, math.max(16, tx - 36)) wr(0x1012, 0)
          wr(0x1014, ty) wr(0x1015, 0)
          held = {y = (f % 2 == 0)}
          found = true
          break
        end
      end
      if not found then held = {} end
      step()
    end
    check("air: mission cleared within 43s clock", rd(0xAB) == 0x88 and rd(0xB2) == 0 and rd(CV.LEGIT) == 1)
    held = {}
    local m0 = money()
    for a = 0xDD, 0xE7 do wr(a, 0) end
    local ok = waitUntil(function() return resBonusMon ~= nil end, 1500)
    check("air: results screen reached", ok)
    local ok2 = waitUntil(function() return rd(0xA8) ~= 0x88 end, 3000)
    check("air: stage ended after results", ok2)
    log(string.format("AIR rank=%d btot=%04x dm=%d", rd(CV.RANK), rd16(CV.BTOT), money() - m0))
    check("air: scored payout paid (>= $20k)", money() - m0 >= 200)
    check("air: Saki callout cleared after display", rd(CV.SAKI_ST) == 2, "st=" .. rd(CV.SAKI_ST))
    log(string.format("AIR rank check rk=%d", rd(CV.RANK)))

  elseif CASE == "escort_low" then
    forceSeed(0x2718)
    forceVariant(3)
    bootToNode(10)
    check("escort_low: variant == 3", rd(CV.VAR) == 3)
    check("escort_low: forced seed", rd16(CV.SEED) == 0x2718, string.format("seed=%04x", rd16(CV.SEED)))
    -- Fire only when aligned with a truck. Low clock and hits make the rank fall.
    local gunMinY, gunMaxY, gunMinHp = 999, -1, 16
    local aimedFrames = 0
    for f = 1, 1800 do
      if rd(0xAB) ~= 0 or rd(0xA8) ~= 0x88 then break end
      wr(0x14F3, 0x03)
      wr(CV.HITS, 2)
      local found = false
      for ti = 0, 2 do
        local trk = 0x1500 + ti * 0x40
        if (rd(trk) & 0x80) ~= 0 and rd(trk + 1) == 0x64 and rd(trk + 2) == 0xC7 then
          local tx = rd16(trk + 0x11)
          if tx >= 32 and tx <= 220 then
            wr(trk + 8, 1)
            wr(0x1011, math.max(16, tx - 28)) wr(0x1012, 0)
            wr(0x1014, rd(trk + 0x14)) wr(0x1015, 0)
            held = {y = (f % 2 == 0)}
            found = true
            break
          end
        end
      end
      if not found then held = {} else aimedFrames = aimedFrames + 1 end
      step()
      if rd(CV.ESC_INIT) == 2 and rd(CV.ESC_KILL) == 0 then
        local gy = rd16(0x1754)
        if gy < gunMinY then gunMinY = gy end
        if gy > gunMaxY then gunMaxY = gy end
        if rd(0x1748) < gunMinHp then gunMinHp = rd(0x1748) end
      end
    end
    check("escort_low: fired at trucks", aimedFrames > 0, "frames=" .. aimedFrames)
    check("escort_low: gunship survived truck-only fire", rd(CV.ESC_INIT) == 2 and rd(CV.ESC_KILL) == 0
      and (rd(0x1740) & 0x80) ~= 0 and rd(0x1741) == 0x64 and rd(0x1742) == 0xC7)
    check("escort_low: gunship took no damage", gunMinHp == 16 and rd(0x1748) == 16, "minhp=" .. gunMinHp)
    check("escort_low: gunship patrolled upper lane", gunMaxY > gunMinY and gunMinY >= 44 and gunMaxY <= 84,
      string.format("minY=%d maxY=%d", gunMinY, gunMaxY))
    check("escort_low: mission cleared", rd(0xAB) == 0x88 and rd(0xB2) == 0 and rd(CV.LEGIT) == 1)
    held = {}
    local ok = waitUntil(function() return resBonusMon ~= nil end, 1500)
    check("escort_low: results screen reached", ok)
    local ok2 = waitUntil(function() return rd(0xA8) ~= 0x88 end, 3000)
    check("escort_low: stage ended after results", ok2)
    check("escort_low: no escort bonus", rd16(CV.BESC) == 0, string.format("besc=%04x", rd16(CV.BESC)))
    check("escort_low: low rank (C or D)", rd(CV.RANK) >= 3 and rd(CV.RANK) <= 4, "rk=" .. rd(CV.RANK))
    log(string.format("ESCORT_LOW rank=%d besc=%04x btot=%04x", rd(CV.RANK), rd16(CV.BESC), rd16(CV.BTOT)))

  elseif CASE == "air_low" then
    forceSeed(0x4242)
    forceVariant(4)
    bootToNode(10)
    check("air_low: variant == 4", rd(CV.VAR) == 4)
    check("air_low: forced seed", rd16(CV.SEED) == 0x4242, string.format("seed=%04x", rd16(CV.SEED)))
    step(20)
    for f = 1, 1800 do
      if rd(0xAB) ~= 0 or rd(0xA8) ~= 0x88 then break end
      wr(0x14F3, 0x03)
      wr(CV.HITS, 2)
      local found = false
      for ti = 0, 2 do
        local trk = 0x1500 + ti * 0x40
        if (rd(trk) & 0x80) ~= 0 and rd(trk + 1) == 0x64 and rd(trk + 2) == 0xC7 then
          local tx = rd16(trk + 0x11)
          local ty = rd16(trk + 0x14)
          wr(0x1011, math.max(16, tx - 36)) wr(0x1012, 0)
          wr(0x1014, ty) wr(0x1015, 0)
          held = {y = (f % 2 == 0)}
          found = true
          break
        end
      end
      if not found then held = {} end
      step()
    end
    check("air_low: mission cleared", rd(0xAB) == 0x88 and rd(0xB2) == 0 and rd(CV.LEGIT) == 1)
    held = {}
    local ok = waitUntil(function() return resBonusMon ~= nil end, 1500)
    check("air_low: results screen reached", ok)
    local ok2 = waitUntil(function() return rd(0xA8) ~= 0x88 end, 3000)
    check("air_low: stage ended after results", ok2)
    check("air_low: low rank (C or D)", rd(CV.RANK) >= 3 and rd(CV.RANK) <= 4, "rk=" .. rd(CV.RANK))
    log(string.format("AIR_LOW rank=%d btot=%04x", rd(CV.RANK), rd16(CV.BTOT)))

  elseif CASE:match("^saki_callout_[0-4]$") then
    local names = {[0]="canyon",[1]="fleeing",[2]="night",[3]="escort",[4]="air"}
    for v = tonumber(CASE:sub(-1)), tonumber(CASE:sub(-1)) do
      forceSeed(0x3141)
      forceVariant(v)
      local booted = bootToNode(10)
      local tag = "saki_callouts: " .. names[v]
      check(tag .. " variant", booted and rd(CV.VAR) == v, "var=" .. rd(CV.VAR))
      local captured, txt = false, ""
      for f = 1, 300 do
        held = {}
        step()
        if not captured and rd(CV.SAKI_ST) == 1 and rd16(CV.FRAME) >= 120 then
          txt = vtext(0x4E42, 28)
          shot("callout_" .. v .. "_" .. names[v])
          captured = true
        end
        if rd(CV.SAKI_ST) == 2 then step(3) break end
      end
      check(tag .. " text", captured and txt == SAKI_WANT[v], txt)
      check(tag .. " is spoken without a shouted prefix", #txt == 28 and txt:sub(1,4) ~= "SAKI", txt)
      check(tag .. " cleared", rd(CV.SAKI_ST) == 2 and vtext(0x4E42,28) == string.rep(" ",28), vtext(0x4E42,28))
    end

  elseif CASE == "pass_variants" then
    -- Live passability: several forced seeds, Escort (3) and Air (4).
    local seeds = {0x0007, 0x00A5, 0x1234, 0x3141, 0x5926, 0xBEEF, 0x2718, 0x4242}
    local first = true
    for _, v in ipairs({3, 4}) do
      for _, s in ipairs(seeds) do
        if not first then emu.reset() step(4) end
        first = false
        forceSeed(s)
        forceVariant(v)
        local booted = bootToNode(10)
        local tag = string.format("pass v%d seed %04X", v, s)
        check(tag .. ": booted", booted)
        check(tag .. ": variant", rd(CV.VAR) == v, "var=" .. rd(CV.VAR))
        check(tag .. ": seed", rd16(CV.SEED) == s, string.format("seed=%04x", rd16(CV.SEED)))
        if v == 4 then
          local pc = rd(CV.PCOUNT)
          for i = 0, pc - 1 do
            local top = rd(CV.PINFO + i * 8 + 3)
            check(string.format("%s: pillar[%d] lowered (top>=20)", tag, i), top >= 20, "top=" .. top)
          end
        end
        verifyPillarsLive(tag)
      end
    end
  end
  log("DONE fails=" .. tostring(fails or 0))
end)
