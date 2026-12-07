-- L/R special-weapon cycling (asm/lrsel.asm). UNS_CASE:
--   menu    title -> OPTION MODE: the new row is reachable (SOUND MODE down / EXIT up), left/right toggles the flag,
--           default OFF; then back to the title and into stage 00 with the flag ON (end to end, no poke)
--   flight  stage 00 with a TEST-ONLY loadout poke: 5 slots [06 . 0A 03(no ammo) 01] -> owned with ammo: 0, 2, 4.
--           R / L / wrap, same side effects as the stock CHANGE (X) press, fire + special still work, OFF = stock,
--           attract gate, CHANGE mapped to R keeps the stock role.
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local CASE = os.getenv("UNS_CASE") or "flight"
local LR = 0x0F812   -- $7EF812 as a WRAM offset (bank $7E = 0x00000-0x0FFFF)
local function flag() return rd(LR) end
-- side effects of a selection: HUD routine $80:CCF9 calls and sound $3A requests ($00:8709 with A = $3A)
local hud, snd = 0, 0
hookBoth(0x00, 0xCCF9, function() hud = hud + 1 end)
hookBoth(0x00, 0x8709, function() if (emu.getState()["cpu.a"] & 0xFF) == 0x3A then snd = snd + 1 end end)
local function tap(b) local h0, s0 = hud, snd press(b, 3, 12) return hud - h0, snd - s0 end

if CASE == "menu" then
  run(function()
    step(200) press("start", 4, 30) press("down", 4, 30) press("start", 4, 150)
    shot("menu_open")
    check("menu: default OFF", flag() == 0, string.format("%02x", flag()))
    -- the first input after the screen opens can be swallowed: walk down until the SOUND MODE row's wait loop
    -- ($00:C3D6) runs, then one more down reaches the new row
    local soundRow = false
    emu.addMemoryCallback(function() soundRow = true end, emu.callbackType.exec, 0x80C3D6, 0x80C3D6, emu.cpuType.snes, M)
    local n = 0
    while n < 10 do n = n + 1 soundRow = false press("down", 4, 30) if soundRow then break end end
    check("menu: reached SOUND MODE row", soundRow, n .. " downs")
    press("down", 4, 30)
    shot("menu_row")
    press("right", 4, 30)
    check("menu: right toggles ON", flag() == 1)
    shot("menu_on")
    press("left", 4, 30)
    check("menu: left toggles OFF", flag() == 0)
    press("right", 4, 30)
    press("down", 4, 30) press("up", 4, 30)         -- EXIT and back up
    press("up", 4, 30) press("down", 4, 30)         -- SOUND MODE and back down
    check("menu: navigation keeps the value", flag() == 1)
    shot("menu_on2")
    local snd0 = rd(0x0FFDD)
    press("down", 4, 30)                            -- EXIT
    press("start", 4, 60)                           -- leave the options
    shot("menu_left")
    check("menu: sound mode untouched", rd(0x0FFDD) == snd0)
    press("up", 4, 20)                              -- title cursor back to GAME START
    bootToNode(0)
    check("menu: in stage with the flag still ON", rd(0xA8) == 0x88 and flag() == 1, string.format("A8=%02x flag=%02x", rd(0xA8), flag()))
    finish(#FAIL == 0 and 0 or 1)
  end)
else
  run(function()
    bootToNode(0)
    check("in stage", rd(0xA8) == 0x88)
    -- TEST ONLY loadout: slot ids $E8.., ammo $DD..
    local ids, ammo = {0x06, 0xFF, 0x0A, 0x03, 0x01}, {50, 0, 9, 0, 5}
    for i = 0, 10 do wr(0xE8 + i, ids[i + 1] or 0xFF) wr(0xDD + i, ammo[i + 1] or 0) end
    wr(0xD4, 0) step(5)
    log("pad check: L held ->") held = {l = true} step(2) log(string.format("$9B=%02x $9C=%02x", rd(0x9B), rd(0x9C))) held = {} step(5)
    -- stock reference: CHANGE (X) walks 0 -> 2 -> 4 -> 0 with one HUD call + one sound each
    local seq = {}
    for k = 1, 3 do local h, s = tap("x") seq[#seq + 1] = string.format("%d(h%d s%d)", rd(0xD4), h, s) end
    log("stock X:", table.concat(seq, " "))
    check("stock X: 0 -> 2 -> 4 -> 0, one HUD update + sound $3A each", table.concat(seq, " ") == "2(h1 s1) 4(h1 s1) 0(h1 s1)", table.concat(seq, " "))
    -- OFF: L/R do nothing
    wr(LR, 0)
    local h, s = tap("r") local h2, s2 = tap("l")
    check("OFF: R and L leave the selection alone", rd(0xD4) == 0 and h + s + h2 + s2 == 0, string.format("D4=%d", rd(0xD4)))
    -- ON
    wr(LR, 1)
    seq = {}
    for _, b in ipairs({"r", "r", "r", "l", "l", "l"}) do local h, s = tap(b) seq[#seq + 1] = string.format("%s%d(h%d s%d)", b, rd(0xD4), h, s) end
    log("ON:", table.concat(seq, " "))
    check("ON: R = next with wrap (0 -> 2 -> 4 -> 0), L = previous with wrap (0 -> 4 -> 2 -> 0), empty and no-ammo slots skipped, same side effects as stock",
      table.concat(seq, " ") == "r2(h1 s1) r4(h1 s1) r0(h1 s1) l4(h1 s1) l2(h1 s1) l0(h1 s1)", table.concat(seq, " "))
    shot("flight_on")
    -- holding R does not repeat
    held = {r = true} step(60) held = {} step(5)
    check("ON: holding R moves once", rd(0xD4) == 2, string.format("D4=%d", rd(0xD4)))
    tap("l")
    -- X still works when ON
    tap("x")
    check("ON: X (stock CHANGE) still works", rd(0xD4) == 2, string.format("D4=%d", rd(0xD4)))
    -- R and X in the same frame: one step, one HUD update, one sound (L/R wins, CHANGE is not applied on top)
    do local h0, s0 = hud, snd held = {r = true, x = true} step(3) held = {} step(12)
      check("ON: R + X together move exactly one step", rd(0xD4) == 4 and hud - h0 == 1 and snd - s0 == 1,
        string.format("D4=%d h%d s%d", rd(0xD4), hud - h0, snd - s0)) end
    tap("l")
    check("ON: back to slot 2", rd(0xD4) == 2, string.format("D4=%d", rd(0xD4)))
    tap("l")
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
    for k = 1, 12 do wr(0xA7, 0x88) if k == 2 then held = {r = true} elseif k == 6 then held = {} end step() end
    local dA = rd(0xD4)
    wr(0xA7, 0) step(5)
    check("attract ($A7 set): R does not cycle", dA == d0, string.format("D4 %d -> %d", d0, dA))
    -- CHANGE assigned to R: R keeps the stock role (one step forward), L still = previous
    local m0, m1 = rd(0x0FFDB), rd(0x0FFDC)
    wr(0x0FFDB, 0x00) wr(0x0FFDC, 0x10)   -- CHANGE = R ($1000)
    wr(0xD4, 0) step(2)
    local h3, s3 = tap("r")
    check("CHANGE mapped to R: R moves exactly one step (stock), no double", rd(0xD4) == 2 and h3 == 1 and s3 == 1, string.format("D4=%d h%d s%d", rd(0xD4), h3, s3))
    tap("l")
    check("CHANGE mapped to R: L still = previous", rd(0xD4) == 0, string.format("D4=%d", rd(0xD4)))
    wr(0x0FFDB, m0) wr(0x0FFDC, m1)
    -- pause still works with the flag ON
    press("start", 3, 10)
    check("pause still works", rd(0xA9) == 0x88)
    press("start", 3, 10)
    check("unpause still works", rd(0xA9) == 0)
    finish(#FAIL == 0 and 0 or 1)
  end)
end
