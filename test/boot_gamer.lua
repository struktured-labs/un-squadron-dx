-- Headless boot of the FastROM + Gamer-forced + rumble ROM: reach the title, then stage 1, confirm hooks and difficulty 3.
dofile(os.getenv("UNS_LIB")) dofile(os.getenv("UNS_DIR").."/boot.lua")
local M = emu.memType.snesMemory
run(function()
  -- hook bytes (lorom $00:836D = JSL $89FD40)
  local h0 = emu.read(0x00836D, M)
  local h1 = emu.read(0x00836E, M)
  local h2 = emu.read(0x00836F, M)
  local h3 = emu.read(0x008370, M)
  check("G1 rumble NMI hook present", h0 == 0x22 and h1 == 0x40 and h2 == 0xFD and h3 == 0x89, string.format("%02x %02x %02x %02x", h0, h1, h2, h3))
  local g0 = emu.read(0x00B15E, M)
  local g1 = emu.read(0x00B15F, M)
  check("G2 Gamer-forced LDA #$03 at $00:B15E", g0 == 0xA9 and g1 == 0x03, string.format("%02x %02x", g0, g1))
  for i=1,20 do step(30) if i % 2 == 0 then press("start", 4, 4) end end
  shot("title")
  -- continue the usual boot into stage 1 (Shin, buy weapons)
  emu.write(0xD7, 0x99, W) emu.write(0xD6, 0x99, W)
  local seq={"down","b","right","right","right","right","b","right","b","b","b","b"}
  for i,b in ipairs(seq) do press(b, 6, 40) end
  waitUntil(function() return rd(0x1030) == 0 and rd(0xF4) > 0 end, 600)
  step(60)
  shot("stage")
  local diff = emu.read(0x7E00B0, M)
  local opt = emu.read(0x7EFFD6, M)
  log("difficulty $B0=", string.format("%02x", diff), "$7EFFD6=", string.format("%02x", opt), "lives", rd(0xF4))
  check("G3 in stage 1 with lives", rd(0xF4) > 0, "")
  check("G4 difficulty forced to 3 (GAMER)", diff == 3 or opt == 3, string.format("B0=%02x FFD6=%02x", diff, opt))
  -- rumble helper should have initialised its signature by the first NMI
  local sig = emu.read(0x7EF800 + 3, M)
  local sig2 = emu.read(0x7EF800 + 4, M)
  check("G5 rumble state initialised ($A5$5A)", sig == 0xA5 and sig2 == 0x5A, string.format("%02x %02x", sig, sig2))
end)
