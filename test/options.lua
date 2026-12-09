-- DX options rows (asm/lrsel.asm): LR CHANGE (default ON), FIRE MODE (NORMAL / TURBO / AUTO), RUMBLE (ON / OFF),
-- the SP NEXT label, EXIT moved to row 26, the DX default controls. UNS_CASE=menu (title -> OPTION MODE, walk every row).
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local LR, RUM, FIRE, OROW, OHL = 0x0F812, 0x0F816, 0x0F817, 0x0F818, 0x0F819
local function hex(v) return string.format("%02x", v) end
-- VRAM queue index $6E is 8 bit: a write that is lower than the previous one and not a reset to 0 is a wrap = overflow
local lastq, maxq, wraps = 0, 0, 0
emu.addMemoryCallback(function(addr, v)
  if v ~= 0 and v < lastq then wraps = wraps + 1 end
  if v > maxq then maxq = v end
  lastq = v
end, emu.callbackType.write, 0x6E, 0x6E, emu.cpuType.snes, W)
run(function()
  step(200) press("start", 4, 30) press("down", 4, 30) press("start", 4, 150)
  shot("opt_open")
  check("defaults: LR CHANGE on", rd(LR) == 1, hex(rd(LR)))
  check("defaults: FIRE MODE normal", rd(FIRE) == 0, hex(rd(FIRE)))
  check("defaults: RUMBLE on (muted flag 0)", rd(RUM) == 0, hex(rd(RUM)))
  check("defaults: VULCAN Y, S.WEAPON B, CHANGE R", rd16(0x0FFD7) == 0x0040 and rd16(0x0FFD9) == 0x0080 and rd16(0x0FFDB) == 0x1000,
        string.format("%04x %04x %04x", rd16(0x0FFD7), rd16(0x0FFD9), rd16(0x0FFDB)))
  -- walk down to the SOUND MODE row (its wait loop $00:C3D6), then one more down = first DX row
  local soundRow = false
  emu.addMemoryCallback(function() soundRow = true end, emu.callbackType.exec, 0x80C3D6, 0x80C3D6, emu.cpuType.snes, M)
  local n = 0
  while n < 10 do n = n + 1 soundRow = false press("down", 4, 30) if soundRow then break end end
  check("reached SOUND MODE row", soundRow, n .. " downs")
  shot("opt_sound")
  press("down", 4, 30)
  check("down from SOUND MODE -> LR CHANGE row", rd(OROW) == 0 and rd(OHL) == 1, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
  shot("opt_row_lr")
  press("right", 4, 30) check("LR CHANGE right -> OFF", rd(LR) == 0) shot("opt_lr_off")
  press("left", 4, 30) check("LR CHANGE left -> ON", rd(LR) == 1)
  press("down", 4, 30)
  check("down -> FIRE MODE row", rd(OROW) == 1 and rd(OHL) == 2, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
  press("right", 4, 30) check("FIRE MODE right -> TURBO", rd(FIRE) == 1) shot("opt_fire_turbo")
  press("right", 4, 30) check("FIRE MODE right -> AUTO", rd(FIRE) == 2) shot("opt_fire_auto")
  press("right", 4, 30) check("FIRE MODE right wraps -> NORMAL", rd(FIRE) == 0) shot("opt_fire_normal")
  press("left", 4, 30) check("FIRE MODE left wraps -> AUTO", rd(FIRE) == 2)
  press("left", 4, 30) check("FIRE MODE left -> TURBO", rd(FIRE) == 1)
  press("left", 4, 30) check("FIRE MODE left -> NORMAL", rd(FIRE) == 0)
  press("down", 4, 30)
  check("down -> RUMBLE row", rd(OROW) == 2 and rd(OHL) == 3, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
  shot("opt_row_rumble")
  press("right", 4, 30) check("RUMBLE right -> OFF (muted 1)", rd(RUM) == 1) shot("opt_rumble_off")
  press("left", 4, 30) check("RUMBLE left -> ON (muted 0)", rd(RUM) == 0) shot("opt_rumble_on")
  press("right", 4, 30)                                   -- leave it OFF to prove it survives the screen change
  press("down", 4, 30)
  shot("opt_exit")
  check("down -> EXIT (cursor left our rows)", rd(OHL) == 0, hex(rd(OHL)))
  press("up", 4, 30)
  check("up from EXIT -> last DX row", rd(OROW) == 2 and rd(OHL) == 3, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
  press("up", 4, 30) press("up", 4, 30) press("up", 4, 30)
  check("up x3 -> SOUND MODE row", rd(OHL) == 0 and rd(OROW) == 0, hex(rd(OROW)) .. " " .. hex(rd(OHL)))
  shot("opt_up_sound")
  press("left", 4, 30) press("left", 4, 30)                -- stock SOUND MODE toggle still works
  press("down", 4, 30) press("down", 4, 30) press("down", 4, 30) press("down", 4, 30)   -- EXIT
  press("start", 4, 60)                                    -- leave the options
  shot("opt_left")
  check("values kept after leaving", rd(LR) == 1 and rd(FIRE) == 0 and rd(RUM) == 1, hex(rd(LR)) .. hex(rd(FIRE)) .. hex(rd(RUM)))
  check("VRAM queue never wrapped (max index " .. maxq .. ")", wraps == 0 and maxq < 256, "wraps " .. wraps)
  press("up", 4, 20)
  bootToNode(0)
  check("in stage with the options kept", rd(0xA8) == 0x88 and rd(RUM) == 1 and rd(LR) == 1, hex(rd(0xA8)))
  finish(#FAIL == 0 and 0 or 1)
end)
