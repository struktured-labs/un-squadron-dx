-- Commander Saki Vashtal post-mission debriefing (asm/debrief.asm). Headless Mesen2.
-- Plays map node 0 through the first clear, past the pilot quip + plane showcase, to Saki's war-room debrief.
-- UNS_CASE selects the scenario:
--   natural               no state pokes; verifies real stage clear -> debrief -> dismissal -> stock prompt
--   grade_s_tomcat_heavy  Grade S (Flawless, hit-skip), Mickey F-14D ($D2=1,$D3=2), late war ($AE=7), heavy McCoy ($30,000+)
--   grade_a_shin_std      Grade A (2 hits), Shin ($D2=0), early war ($AE=2), standard McCoy purchase
--   grade_b_greg_sell     Grade B (4 hits), Greg ($D2=2), late war ($AE=8), sold ordnance to McCoy
--   grade_c_convoy_lean   Grade C (reached 1 HP, 5 hits), Convoy ($AF=9), no McCoy tab
--   grade_d_mickey_danger Grade D (natural danger, 1 HP + 8+ hits), Mickey non-Tomcat ($D2=1,$D3=1), early war, lean

local CASE = os.getenv("UNS_CASE") or "natural"
GOD = CASE ~= "grade_d_mickey_danger"
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local R = emu.memType.snesMemory
local function rb(addr) return emu.read(addr, R) end

-- {gradeIdx, gradeChar, wantSub1, wantSub2, wantSub3, pilot, plane, ae, af, perf, hits, buyLo, buyHi, buyCnt, sellCnt}
local CASES = {
  natural = {nil, nil, nil, nil, nil},
  grade_s_tomcat_heavy = {0, "S", "Flawless sortie.", "That Tomcat earns its", "Steep tab at McCoy's.", 1, 2, 0x07, 0x00, 0x00, 0, 0x00, 0x03, 1, 0},
  grade_a_shin_std     = {1, "A", "Disciplined flying.", "Fly for your buyout,", "McCoy's tab logged.", 0, 0, 0x02, 0x00, 0x01, 2, 0x30, 0x00, 1, 0},
  grade_b_greg_sell    = {2, "B", "Objective met.", "Heavy war, Greg.", "Selling back to McCoy", 2, 0, 0x08, 0x00, 0x01, 4, 0x00, 0x00, 0, 1},
  grade_c_convoy_lean  = {3, "C", "Sloppy work up there.", "Supply line severed.", "No McCoy tab today.", 0, 0, 0x03, 0x09, 0x03, 5, 0x00, 0x00, 0, 0},
  grade_d_mickey_danger= {4, "D", "Limped back alive.", "Keep it sharp, Simon.", "No McCoy tab today.", 1, 1, 0x02, 0x00, 0x03, 10, 0x00, 0x00, 0, 0},
  convoy_escort_s      = {0, "S", "Flawless sortie.", "Gunship escort down.", "No McCoy tab today.", 0, 0, 0x05, 0x09, 0x00, 0, 0x00, 0x00, 0, 0, 3, 0},
  convoy_air_s         = {0, "S", "Flawless sortie.", "Air transports downed.", "No McCoy tab today.", 0, 0, 0x05, 0x09, 0x00, 0, 0x00, 0x00, 0, 0, 4, 0},
  convoy_flee_c        = {3, "C", "Sloppy work up there.", "Trucks slipped away.", "No McCoy tab today.", 0, 0, 0x03, 0x09, 0x00, 0, 0x00, 0x00, 0, 0, 1, 3},
}
local spec = CASES[CASE]
check("known case " .. CASE, spec ~= nil)
if not spec then finish(1) return end

-- Verify ROM hooks
check("hook $00:D310 JSL", rb(0x00D310) == 0x22)
check("hook $00:B2EA JSR", rb(0x00B2EA) == 0x20)
check("hook $00:B478 JSL", rb(0x00B478) == 0x22)
check("hook $00:B9F3 JSL", rb(0x00B9F3) == 0x22)
check("hook $00:BA0A JSL", rb(0x00BA0A) == 0x22)

-- Hit skip for Flawless S test
if CASE == "grade_s_tomcat_heavy" then
  hookBoth(0x04, 0xE1B6, function()
    local st = emu.getState()
    st["cpu.pc"] = 0xE1B5
    emu.setState(st)
  end)
end
-- Survive DANGER hits for natural Danger D test
if CASE == "grade_d_mickey_danger" then
  hookBoth(0x04, 0xE1BE, function()
    if rd(0x1030) == 2 then wr(0x1030, 0) end
  end)
end

local quoteSeen, clearMarked, debriefEntered = 0, 0, 0
local shopEntered, shopBought = 0, 0
hookBoth(0x00, 0xB478, function() shopEntered = shopEntered + 1 end)
hookBoth(0x00, 0xB9F3, function() shopBought = shopBought + 1 end)
hookBoth(0x04, 0xD78B, function() quoteSeen = quoteSeen + 1 end)
hookBoth(0x00, 0xD310, function() clearMarked = clearMarked + 1 end)

-- Poke test state right before b0_debrief_hook runs at $00:B2EA (on preceding JSR $BB40 return at $00:B2EA?
-- Exec callbacks run AFTER the instruction, so hook $00:B2E7 JSR $BB40 -> fires after fade-in wait, right before $00:B2EA!)
hookBoth(0x00, 0xB2E7, function()
  if clearMarked > 0 and debriefEntered == 0 then
    debriefEntered = 1
    if CASE ~= "natural" then
      wr(0xD2, spec[6])
      wr(0xD3, spec[7])
      wr(0xAE, spec[8])
      wr(0xAF, spec[9])
      if spec[16] then wr(0x0F940, 0xC5) wr(0x0F949, spec[16]) wr(0x0F94E, 1) wr(0x0F94F, spec[17]) end
      if CASE ~= "grade_s_tomcat_heavy" and CASE ~= "grade_d_mickey_danger" then
        wr(0xF825, spec[10])
        wr(0xF82C, spec[11])
      end
      wr(0xF828, spec[12])
      wr(0xF829, spec[13])
      wr(0xF82A, spec[14])
      wr(0xF82B, spec[15])
    end
  end
end)

local function readBuf()
  local out = {}
  local i = 0
  while i < 250 do
    local b = rd(0xF840 + i)
    if b == 0x06 then break end
    if b == 0x00 then i = i + 5
    elseif b == 0x01 then i = i + 3
    elseif b == 0x02 or b == 0x03 or b == 0x04 or b == 0x05 then i = i + 2
    else
      out[#out + 1] = string.char(b)
      i = i + 1
    end
  end
  return table.concat(out)
end

local function s16(v) if v >= 0x8000 then return v - 0x10000 end return v end
local function enemies()
  local best, bhp = nil, 0
  for s = 0x1400, 0x1FC0, 0x40 do
    if rd(s) & 0x80 ~= 0 then local hp = rd(s + 0x18) if hp > bhp then bhp, best = hp, s end end
  end
  return best
end
local function bot(t)
  held = {}
  held.y = (gf % 8) < 5
  for k = 0, 10 do if rd(0xE8 + k) ~= 0xFF then wr(0xDD + k, 50) end end
  held.b = (gf % 24) < 2
  local tgt = enemies()
  local px, py = s16(rd16(0x1011)), s16(rd16(0x1014))
  local tx, ty
  if tgt then tx, ty = s16(rd16(tgt + 0x11)) - 90, s16(rd16(tgt + 0x14))
  else tx, ty = 80, ((t // 60) % 2 == 0) and 70 or 140 end
  if tx < 24 then tx = 24 elseif tx > 170 then tx = 170 end
  if ty < 40 then ty = 40 elseif ty > 150 then ty = 150 end
  if py < ty - 4 then held.down = true elseif py > ty + 4 then held.up = true end
  if px < tx - 6 then held.right = true elseif px > tx + 6 then held.left = true end
end

run(function()
  bootToNode(0)
  local t = 0
  while debriefEntered == 0 and t < 24000 do
    if rd(0xA8) == 0x88 then
      bot(t)
    elseif quoteSeen > 0 and clearMarked == 0 then
      -- press Start to advance past pilot quip + plane showcase
      held = {}
      if t % 20 < 2 then held.start = true end
    else
      held = {}
    end
    step(); t = t + 1
  end
  check("clear marked at $00:D310", clearMarked > 0)
  check("debrief reached at $00:B2EA", debriefEntered > 0)

  -- Let Saki's debrief finish typing (hold no buttons for 220 frames)
  held = {}
  step(220)
  shot(CASE)

  local buf = readBuf()
  local grade = rd(0xF82D)
  local dflag = rd(0xF826)
  local perf = rd(0xF825)
  local dhits = rd(0xF82C)
  log(string.format("DEBRIEF grade=%d perf=%02x hits=%d dflag=%02x shopEn=%d shopBuy=%d", grade, perf, dhits, dflag, shopEntered, shopBought))
  log("TEXT " .. buf)

  check("debrief active while on screen", dflag == 1, string.format("%02x", dflag))
  check("header contains AREA 88 DEBRIEF", buf:find("AREA 88   GRADE ", 1, true) ~= nil, buf)
  if spec[1] ~= nil then
    check("grade index " .. spec[2], grade == spec[1], string.format("got %d", grade))
    check("header grade letter " .. spec[2], buf:find("GRADE " .. spec[2], 1, true) ~= nil, buf)
    check("verdict line", buf:find(spec[3], 1, true) ~= nil, buf)
    check("pilot/plane/stage line", buf:find(spec[4], 1, true) ~= nil, buf)
    check("McCoy shop line", buf:find(spec[5], 1, true) ~= nil, buf)
  else
    check("natural grade in 0..4", grade >= 0 and grade <= 4, string.format("got %d", grade))
    check("natural hits recorded", dhits > 0, string.format("hits=%d", dhits))
  end

  -- Dismiss debrief with B and verify clean return to world map prompt
  press("b", 6, 30)
  step(30)
  shot(CASE .. "_after")
  check("debrief flag cleared after dismiss", rd(0xF826) == 0, string.format("%02x", rd(0xF826)))
  check("debrief pending cleared", rd(0xF827) == 0, string.format("%02x", rd(0xF827)))
  check("shop tracker cleared after debrief", rd(0xF828) == 0 and rd(0xF829) == 0 and rd(0xF82A) == 0 and rd(0xF82B) == 0)
  finish(#FAIL == 0 and 0 or 1)
end)
