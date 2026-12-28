GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local seen = {}
local function st() local s = emu.getState() return s, string.format("%02x:%04x", s["cpu.k"], s["cpu.pc"]) end
local function once(k, ...) if not seen[k] then seen[k] = true log(k, ...) end end
local stage = false
emu.addMemoryCallback(function(ad, v) if stage then local s, p = st() once("RB2 @" .. p, string.format("v=%02x", v)) end end, emu.callbackType.read, 0xB2, 0xB2, emu.cpuType.snes, W)
emu.addMemoryCallback(function(ad, v) if stage then local s, p = st() once("W14F0 @" .. p, string.format("v=%02x", v)) end end, emu.callbackType.write, 0x14F0, 0x14F0, emu.cpuType.snes, W)
emu.addMemoryCallback(function(ad, v) local s, p = st() once("W14F0pre @" .. p, string.format("v=%02x gf=%d", v, gf)) end, emu.callbackType.write, 0x14F0, 0x14F0, emu.cpuType.snes, W)
-- score candidates: log writer PCs of $D0-$E0 range during the results
emu.addMemoryCallback(function(ad, v) if stage and rd(0xAB) ~= 0 then local s, p = st() once(string.format("WRES %04x @%s", ad & 0xFFFF, p), string.format("v=%02x", v)) end end, emu.callbackType.write, 0x00C0, 0x00FF, emu.cpuType.snes, W)
local cnt = -1
onGameFrame = function() if stage and rd(0x14F0) ~= cnt then cnt = rd(0x14F0) log("CARGO left", cnt, "timer", string.format("%02x.%02x", rd(0x14F3), rd(0x14F2)), "score?", string.format("%02x%02x%02x %02x%02x%02x", rd(0xDC), rd(0xDB), rd(0xDA), rd(0xD9), rd(0xD8), rd(0xD7))) end end
run(function()
  bootToNode(tonumber(os.getenv("UNS_NODE") or "10"))
  stage = true
  local i = 0
  while rd(0xA8) == 0x88 and gf < 9000 do i = i + 1 for f = 1, 30 do botFrame(i, f) step() end end
  log("STAGE END")
end)
