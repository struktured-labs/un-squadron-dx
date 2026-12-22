-- SP NEXT / SP PREV special-weapon cycling (asm/lrsel.asm), in flight. (The options screen: test/options.lua.)
--   stage 00 with a TEST-ONLY loadout poke: 5 slots [06 . 0A 03(no ammo) 01] -> owned with ammo: 0, 2, 4.
--   DX defaults, no config poke: SP NEXT = R, SP PREV = L: R = next (stock, one step), L = previous, X nothing.
--   Then SP PREV poked to X, then to A (remapped): that button = previous, L nothing. Same button on SP PREV and
--   SP NEXT, hold = one step, fire / special, attract gate, pause.
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local SPPREV = 0x0F81D   -- $7EF81D (16 bit)
-- side effects of a selection: HUD routine $80:CCF9 calls and sound $3A requests ($00:8709 with A = $3A)
local hud, snd = 0, 0
hookBoth(0x00, 0xCCF9, function() hud = hud + 1 end)
hookBoth(0x00, 0x8709, function() if (emu.getState()["cpu.a"] & 0xFF) == 0x3A then snd = snd + 1 end end)
local function tap(b) local h0, s0 = hud, snd press(b, 3, 12) return hud - h0, snd - s0 end
local function seqOf(list) local seq = {} for _, b in ipairs(list) do local h, s = tap(b) seq[#seq + 1] = string.format("%s%d(h%d s%d)", b, rd(0xD4), h, s) end return table.concat(seq, " ") end
local CYCLE = "r2(h1 s1) r4(h1 s1) r0(h1 s1) l4(h1 s1) l2(h1 s1) l0(h1 s1)"

run(function()
  bootToNode(0)
  check("in stage", rd(0xA8) == 0x88)
  -- TEST ONLY loadout: slot ids $E8.., ammo $DD..
  local ids, ammo = {0x06, 0xFF, 0x0A, 0x03, 0x01}, {50, 0, 9, 0, 5}
  for i = 0, 10 do wr(0xE8 + i, ids[i + 1] or 0xFF) wr(0xDD + i, ammo[i + 1] or 0) end
  wr(0xD4, 0) step(5)
  check("DX defaults: SP NEXT = R, SP PREV = L", rd16(0x0FFDB) == 0x1000 and rd16(SPPREV) == 0x2000, string.format("NEXT=%04x PREV=%04x", rd16(0x0FFDB), rd16(SPPREV)))
  local seq = seqOf({"r", "r", "r", "l", "l", "l"})
  log("defaults:", seq)
  check("DX defaults: R = next with wrap, L = previous with wrap, empty and no-ammo slots skipped, one HUD update + sound $3A each", seq == CYCLE, seq)
  tap("l") tap("l") tap("r") tap("r")
  local h, s = tap("x")
  check("DX defaults: X does not change the weapon", rd(0xD4) == 0 and h + s == 0, string.format("D4=%d", rd(0xD4)))
  shot("flight_defaults")
  -- holding L / R does not repeat
  wr(0xD4, 0) step(3)
  held = {r = true} step(60) held = {} step(5)
  check("holding R moves once", rd(0xD4) == 2, string.format("D4=%d", rd(0xD4)))
  held = {l = true} step(60) held = {} step(5)
  check("holding L moves once", rd(0xD4) == 0, string.format("D4=%d", rd(0xD4)))
  -- SP PREV remapped to X (TEST ONLY poke of $7EF81D)
  wr(SPPREV, 0x00) wr(SPPREV + 1, 0x40)
  wr(0xD4, 0) step(5)
  seq = seqOf({"r", "r", "r", "x", "x", "x"})
  log("SP PREV = X:", seq)
  check("SP PREV = X: R next, X previous with wrap, one HUD update + sound each", seq == "r2(h1 s1) r4(h1 s1) r0(h1 s1) x4(h1 s1) x2(h1 s1) x0(h1 s1)", seq)
  h, s = tap("l")
  check("SP PREV = X: L no longer changes the weapon", rd(0xD4) == 0 and h + s == 0, string.format("D4=%d", rd(0xD4)))
  held = {x = true} step(60) held = {} step(5)
  check("SP PREV = X: holding X moves once (0 -> 4)", rd(0xD4) == 4, string.format("D4=%d", rd(0xD4)))
  shot("flight_prev_x")
  -- SP PREV remapped to A
  wr(SPPREV, 0x00) wr(SPPREV + 1, 0x80)
  wr(0xD4, 0) step(5)
  seq = seqOf({"r", "a", "a", "r"})
  log("SP PREV = A:", seq)
  check("SP PREV = A: R next, A previous", seq == "r2(h1 s1) a0(h1 s1) a4(h1 s1) r0(h1 s1)", seq)
  h, s = tap("x")
  check("SP PREV = A: X does nothing", rd(0xD4) == 0 and h + s == 0, string.format("D4=%d", rd(0xD4)))
  -- SP PREV = L again; SP NEXT (CHANGE) poked to X: X next, L previous
  wr(SPPREV, 0x00) wr(SPPREV + 1, 0x20)
  wr(0x0FFDB, 0x00) wr(0x0FFDC, 0x40)
  wr(0xD4, 0) step(5)
  seq = {}
  for k = 1, 3 do local h1, s1 = tap("x") seq[#seq + 1] = string.format("%d(h%d s%d)", rd(0xD4), h1, s1) end
  check("SP NEXT = X: X 0 -> 2 -> 4 -> 0, one HUD update + sound $3A each", table.concat(seq, " ") == "2(h1 s1) 4(h1 s1) 0(h1 s1)", table.concat(seq, " "))
  seq = seqOf({"l", "l", "l"})
  check("SP NEXT = X: L previous with wrap", seq == "l4(h1 s1) l2(h1 s1) l0(h1 s1)", seq)
  h, s = tap("r")
  check("SP NEXT = X: R does nothing", rd(0xD4) == 0 and h + s == 0, string.format("D4=%d", rd(0xD4)))
  -- L and X in the same frame: SP PREV wins, one step back, one HUD update, one sound
  tap("x")   -- slot 2
  do local h0, s0 = hud, snd held = {l = true, x = true} step(3) held = {} step(12)
    check("L + X together: exactly one step back", rd(0xD4) == 0 and hud - h0 == 1 and snd - s0 == 1,
      string.format("D4=%d h%d s%d", rd(0xD4), hud - h0, snd - s0)) end
  -- the same button given to SP PREV and SP NEXT: one step back, never two
  wr(SPPREV, 0x00) wr(SPPREV + 1, 0x40)   -- SP PREV = X too
  wr(0xD4, 2) step(3)
  do local h0, s0 = hud, snd local hh, ss = tap("x")
    check("X on both SP PREV and SP NEXT: one step back", rd(0xD4) == 0 and hh == 1 and ss == 1, string.format("D4=%d h%d s%d", rd(0xD4), hh, ss)) end
  -- back to DX defaults
  wr(SPPREV, 0x00) wr(SPPREV + 1, 0x20)
  wr(0x0FFDB, 0x00) wr(0x0FFDC, 0x10)
  wr(0xD4, 0) step(3)
  -- fire and special still work
  local shots = 0
  for k = 1, 40 do held = {y = (k % 8) < 5} step() for a = 0x1080, 0x13C0, 0x40 do if rd(a) & 0x88 == 0x88 then shots = shots + 1 end end end
  held = {} step(5)
  check("fire (Y) still works", shots > 20, "shot-frames " .. shots)
  local a0 = rd(0xDD + rd(0xD4))
  press("b", 3, 40)
  check("special (B) still fires the selected weapon", rd(0xDD + rd(0xD4)) == a0 - 1, string.format("slot %d ammo %d -> %d", rd(0xD4), a0, rd(0xDD + rd(0xD4))))
  -- attract / demo gate
  wr(0xD4, 0)
  local d0 = rd(0xD4)
  held = {} step(2)
  for k = 1, 12 do wr(0xA7, 0x88) if k == 2 then held = {l = true} elseif k == 6 then held = {} end step() end
  local dA = rd(0xD4)
  wr(0xA7, 0) step(5)
  check("attract ($A7 set): L does not cycle", dA == d0, string.format("D4 %d -> %d", d0, dA))
  tap("l")
  check("after attract: L = previous again", rd(0xD4) == 4, string.format("D4=%d", rd(0xD4)))
  -- pause still works
  press("start", 3, 10)
  check("pause still works", rd(0xA9) == 0x88)
  press("start", 3, 10)
  check("unpause still works", rd(0xA9) == 0)
  finish(#FAIL == 0 and 0 or 1)
end)
