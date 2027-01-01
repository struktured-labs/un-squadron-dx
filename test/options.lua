-- DX options (asm/lrsel.asm): FIRE MODE (NORMAL / TURBO / AUTO), RUMBLE (ON / OFF) rows, and the remappable SP PREV
-- row of the CONTROL PAD button config (under SP NEXT). EXIT at row 26, the DX default controls.
-- UNS_CASE=menu (title -> OPTION MODE, walk every row).
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local SPPREV, RUM, FIRE, OROW, OHL = 0x0F81D, 0x0F816, 0x0F817, 0x0F818, 0x0F819
local NORUMBLE = os.getenv("UNS_NORUMBLE") == "1"
local CASH = 0x0F81F
local CASHROW = NORUMBLE and 1 or 2
local CASHVRAM = NORUMBLE and 0x4EE0 or 0x4F00
local CVVRAM = CASHVRAM + 0x20
local function vtext(addr, n)
  local t = {}
  for i = 0, n - 1 do t[#t + 1] = string.char(emu.read((addr + i) * 2, emu.memType.snesVideoRam)) end
  return table.concat(t)
end
local function vattr(addr) return emu.read(addr * 2 + 1, emu.memType.snesVideoRam) end
local function hex(v) return string.format("%02x", v) end
local function cfg() return string.format("V=%04x S=%04x N=%04x P=%04x", rd16(0x0FFD7), rd16(0x0FFD9), rd16(0x0FFDB), rd16(SPPREV)) end
-- VRAM queue index $6E is 8 bit: a write that is lower than the previous one and not a reset to 0 is a wrap = overflow
local lastq, maxq, wraps = 0, 0, 0
emu.addMemoryCallback(function(addr, v)
  if v ~= 0 and v < lastq then wraps = wraps + 1 end
  if v > maxq then maxq = v end
  lastq = v
end, emu.callbackType.write, 0x6E, 0x6E, emu.cpuType.snes, W)
local rows = { sound = false, spprev = false, spnext = false }
emu.addMemoryCallback(function() rows.sound = true end, emu.callbackType.exec, 0x80C3D6, 0x80C3D6, emu.cpuType.snes, M)
emu.addMemoryCallback(function() rows.spprev = true end, emu.callbackType.exec, 0x80FF46, 0x80FF46, emu.cpuType.snes, M)
emu.addMemoryCallback(function() rows.spnext = true end, emu.callbackType.exec, 0x80C351, 0x80C351, emu.cpuType.snes, M)
local function mv(b) rows.sound, rows.spprev, rows.spnext = false, false, false press(b, 4, 30) end
run(function()
  step(200) press("start", 4, 30) press("down", 4, 30) press("start", 4, 150)
  shot("opt_open")
  check("SP PREV label initially visible", vtext(0x4E0C, 8) == "SP PREV " and vattr(0x4E0C) == 0x28 and vattr(0x4E13) == 0x28,
    vtext(0x4E0C, 8) .. " attr " .. hex(vattr(0x4E0C)))
  check("defaults: FIRE MODE normal", rd(FIRE) == 0, hex(rd(FIRE)))
  check("defaults: RUMBLE on (muted flag 0)", rd(RUM) == 0, hex(rd(RUM)))
  check("defaults: INF CASH OFF", rd(CASH) == 1, hex(rd(CASH)))
  check("INF CASH label and OFF value aligned", vtext(CASHVRAM + 8, 8) == "INF CASH" and vtext(CASHVRAM + 19, 8) == "OFF     ",
    vtext(CASHVRAM + 8, 8) .. " / " .. vtext(CASHVRAM + 19, 8))
  check("EXIT remains on row 26", vtext(0x4F4E, 4) == "EXIT", vtext(0x4F4E, 4))
  check("defaults: VULCAN Y, S.WEAPON B, SP NEXT R, SP PREV L", rd16(0x0FFD7) == 0x0040 and rd16(0x0FFD9) == 0x0080 and rd16(0x0FFDB) == 0x1000 and rd16(SPPREV) == 0x2000, cfg())
  -- CONTROL PAD: down from GAME LEVEL to SP NEXT, then down = SP PREV
  local n = 0
  while n < 6 and not rows.spnext do n = n + 1 mv("down") end
  check("reached SP NEXT row", rows.spnext, n .. " downs")
  shot("opt_spnext")
  mv("down")
  check("down from SP NEXT -> SP PREV row", rows.spprev)
  shot("opt_spprev_L")
  check("SP PREV label highlighted", vtext(0x4E0C, 8) == "SP PREV " and vattr(0x4E0C) == 0x24 and vattr(0x4E13) == 0x24,
    vtext(0x4E0C, 8) .. " attr " .. hex(vattr(0x4E0C)))
  -- left / right cycle A B X Y R L like the stock rows
  mv("right") check("SP PREV right: L -> A", rd16(SPPREV) == 0x8000, cfg()) shot("opt_spprev_right_A")
  mv("right") check("SP PREV right: A -> B", rd16(SPPREV) == 0x0080, cfg())
  mv("left")  check("SP PREV left: B -> A", rd16(SPPREV) == 0x8000, cfg())
  mv("left")  check("SP PREV left: A -> L (wrap)", rd16(SPPREV) == 0x2000, cfg())
  mv("left")  check("SP PREV left: L -> R (wrap)", rd16(SPPREV) == 0x1000, cfg())
  mv("right") check("SP PREV right: R -> L (wrap)", rd16(SPPREV) == 0x2000, cfg())
  -- pressing a button assigns it directly, like the stock rows (no swap: other rows keep their buttons)
  mv("x") check("SP PREV <- X pressed", rd16(SPPREV) == 0x4000, cfg()) shot("opt_spprev_X")
  check("SP PREV <- X: VULCAN / S.WEAPON / SP NEXT unchanged (stock rows do not swap either)", rd16(0x0FFD7) == 0x0040 and rd16(0x0FFD9) == 0x0080 and rd16(0x0FFDB) == 0x1000, cfg())
  mv("a") check("SP PREV <- A pressed", rd16(SPPREV) == 0x8000, cfg())
  mv("y") check("SP PREV <- Y pressed (Y is also VULCAN: allowed, as on the stock rows)", rd16(SPPREV) == 0x0040, cfg())
  mv("b") check("SP PREV <- B pressed", rd16(SPPREV) == 0x0080, cfg())
  mv("r") check("SP PREV <- R pressed", rd16(SPPREV) == 0x1000, cfg())
  mv("l") check("SP PREV <- L pressed", rd16(SPPREV) == 0x2000, cfg())
  mv("x") check("SP PREV <- X again (kept for the cursor checks)", rd16(SPPREV) == 0x4000, cfg())
  -- cursor: SP PREV down -> SOUND MODE, up -> SP PREV; SP PREV up -> SP NEXT, down -> SP PREV
  mv("down") check("down from SP PREV -> SOUND MODE row", rows.sound)
  shot("opt_sound_from_spprev")
  mv("up") check("up from SOUND MODE -> SP PREV row", rows.spprev) shot("opt_spprev_from_sound")
  mv("up") check("up from SP PREV -> SP NEXT row", rows.spnext)
  mv("down") check("down from SP NEXT -> SP PREV row (again)", rows.spprev)
  mv("down") check("down from SP PREV -> SOUND MODE row (again)", rows.sound)
  shot("opt_sound")
  mv("down")
  check("down from SOUND MODE -> FIRE MODE row", rd(OROW) == 0 and rd(OHL) == 1, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
  shot("opt_row_fire")
  mv("right") check("FIRE MODE right -> TURBO", rd(FIRE) == 1) shot("opt_fire_turbo")
  mv("right") check("FIRE MODE right -> AUTO", rd(FIRE) == 2) shot("opt_fire_auto")
  mv("right") check("FIRE MODE right wraps -> NORMAL", rd(FIRE) == 0) shot("opt_fire_normal")
  mv("left") check("FIRE MODE left wraps -> AUTO", rd(FIRE) == 2)
  mv("left") check("FIRE MODE left -> TURBO", rd(FIRE) == 1)
  mv("left") check("FIRE MODE left -> NORMAL", rd(FIRE) == 0)
  if not NORUMBLE then
    mv("down")
    check("down -> RUMBLE row", rd(OROW) == 1 and rd(OHL) == 2, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
    shot("opt_row_rumble")
    mv("right") check("RUMBLE right -> OFF (muted 1)", rd(RUM) == 1) shot("opt_rumble_off")
    mv("left") check("RUMBLE left -> ON (muted 0)", rd(RUM) == 0) shot("opt_rumble_on")
    mv("right")                                 -- leave it OFF to prove it survives the screen change
  end
  mv("down")
  check("down -> INF CASH row", rd(OROW) == CASHROW and rd(OHL) == CASHROW + 1 and vattr(CASHVRAM + 19) == 0x24,
    hex(rd(OROW)) .. " " .. hex(rd(OHL)))
  if not NORUMBLE then check("RUMBLE un-highlighted", vattr(0x4EF3) == 0x28) else check("FIRE MODE un-highlighted", vattr(0x4ED3) == 0x28) end
  shot("opt_row_infcash")
  mv("right") check("INF CASH right -> MID GAME", rd(CASH) == 0 and vtext(CASHVRAM + 19, 8) == "MID GAME") shot("opt_infcash_midgame")
  mv("left") check("INF CASH left -> OFF", rd(CASH) == 1 and vtext(CASHVRAM + 19, 8) == "OFF     ") shot("opt_infcash_off")
  mv("up")
  check("up from INF CASH -> previous DX row", rd(OROW) == CASHROW - 1 and rd(OHL) == CASHROW and vattr(CASHVRAM + 19) == 0x28)
  mv("down")
  check("down -> INF CASH row again", rd(OROW) == CASHROW and rd(OHL) == CASHROW + 1)
  mv("right") check("INF CASH right -> MID GAME (kept)", rd(CASH) == 0)
  check("INF CASH toggle leaves other options alone", rd(FIRE) == 0 and rd(RUM) == (NORUMBLE and 0 or 1))
  mv("down")
  check("down -> CONVOY row", rd(OROW) == CASHROW + 1 and rd(OHL) == CASHROW + 2 and vattr(CVVRAM + 19) == 0x24,
    hex(rd(OROW)) .. " " .. hex(rd(OHL)))
  check("CONVOY label and default ENHANCED", vtext(CVVRAM + 8, 6) == "CONVOY" and vtext(CVVRAM + 19, 8) == "ENHANCED",
    vtext(CVVRAM + 8, 6) .. " / " .. vtext(CVVRAM + 19, 8))
  mv("down")
  shot("opt_exit")
  check("down -> EXIT (cursor left our rows)", rd(OHL) == 0 and vattr(CVVRAM + 19) == 0x28, hex(rd(OHL)))
  local gameLevel = false
  hookBoth(0x00, 0xC205, function() gameLevel = true end)
  mv("down")
  check("down from EXIT wraps -> GAME LEVEL", gameLevel)
  mv("up")
  check("up from GAME LEVEL wraps -> EXIT", rd(OHL) == 0 and vattr(0x4F4E) == 0x24, hex(vattr(0x4F4E)))
  mv("up")
  check("up from EXIT -> last DX row (CONVOY)", rd(OROW) == CASHROW + 1 and rd(OHL) == CASHROW + 2, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
  for i = 1, CASHROW + 2 do mv("up") end
  check("up through DX rows -> SOUND MODE row", rows.sound and rd(OHL) == 0, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
  shot("opt_up_sound")
  mv("up") check("up from SOUND MODE -> SP PREV row (kept X)", rows.spprev and rd16(SPPREV) == 0x4000, cfg())
  shot("opt_spprev_X_again")
  mv("l") check("SP PREV <- L (back to default)", rd16(SPPREV) == 0x2000, cfg())
  mv("down")                                    -- SOUND MODE
  for i = 1, CASHROW + 3 do mv("down") end       -- FIRE MODE ... INF CASH, CONVOY, EXIT
  press("start", 4, 60)                                    -- leave the options
  shot("opt_left")
  check("values kept after leaving", rd(FIRE) == 0 and rd(RUM) == (NORUMBLE and 0 or 1) and rd(CASH) == 0 and rd16(SPPREV) == 0x2000, hex(rd(FIRE)) .. hex(rd(RUM)))
  check("VRAM queue never wrapped (max index " .. maxq .. ")", wraps == 0 and maxq < 255, "wraps " .. wraps)
  press("up", 4, 20)
  bootToNode(0)
  check("in stage with the options kept", rd(0xA8) == 0x88 and rd(RUM) == (NORUMBLE and 0 or 1) and rd(CASH) == 0 and rd16(SPPREV) == 0x2000, hex(rd(0xA8)))
  finish(#FAIL == 0 and 0 or 1)
end)
