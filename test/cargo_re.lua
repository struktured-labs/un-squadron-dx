-- RE of the convoy / cargo EX mission (stage $09, map nodes 10-13). TEST ONLY.
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local seen = {}
local function pcs() local s = emu.getState() return string.format("%02x:%04x", s["cpu.k"], s["cpu.pc"]) end
local function once(k, ...) if not seen[k] then seen[k] = true log(k, ...) end end
local stage = false
emu.addMemoryCallback(function(a, v) if stage then log("MONEY W", string.format("%04x", a & 0xFFFF), string.format("%02x", v), pcs()) end end, emu.callbackType.write, 0xD5, 0xD7, emu.cpuType.snes, W)
emu.addMemoryCallback(function(a, v) once("TIMER W " .. string.format("%04x", a & 0xFFFF) .. " @" .. pcs()) end, emu.callbackType.write, 0x14F1, 0x14F3, emu.cpuType.snes, W)
emu.addMemoryCallback(function(a, v) once("TIMER R " .. string.format("%04x", a & 0xFFFF) .. " @" .. pcs()) end, emu.callbackType.read, 0x14F1, 0x14F3, emu.cpuType.snes, W)
local hand = {}
onGameFrame = function()
  if not stage then return end
  for s = 0x0FC0, 0x1FC0, 0x40 do
    local t = rd(s)
    local h = (t & 0x80 ~= 0) and string.format("%02x:%02x%02x", rd(s + 3) | 0x80, rd(s + 2), rd(s + 1)) or "-"
    if hand[s] ~= h then
      hand[s] = h
      if h ~= "-" then log(string.format("OBJ %04x type %02x h %s x %02x%02x y %02x%02x hp %02x", s, t, h, rd(s + 0x12), rd(s + 0x11), rd(s + 0x15), rd(s + 0x14), rd(s + 8))) end
    end
  end
end
run(function()
  bootToNode(tonumber(os.getenv("UNS_NODE") or "10"))
  stage = true
  log("STAGE", rd(0xAF), "money", string.format("%02x%02x%02x", rd(0xD7), rd(0xD6), rd(0xD5)))
  local i = 0
  while rd(0xA8) == 0x88 and gf < 9000 do i = i + 1 for f = 1, 30 do botFrame(i, f) step() end if i % 4 == 0 then shot(string.format("s%05d", gf)) end end
  log("STAGE END A8", rd(0xA8))
  for k = 1, 40 do step(15) if k % 4 == 0 then shot(string.format("r%05d", gf)) end end
  log("END money", string.format("%02x%02x%02x", rd(0xD7), rd(0xD6), rd(0xD5)))
end)
