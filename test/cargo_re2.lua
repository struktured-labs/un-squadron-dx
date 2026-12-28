GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local seen = {}
local function st() local s = emu.getState() return s, string.format("%02x:%04x", s["cpu.k"], s["cpu.pc"]) end
local function once(k, ...) if not seen[k] then seen[k] = true log(k, ...) end end
local stage = false
for _, a in ipairs({0xAB, 0xB2}) do
  emu.addMemoryCallback(function(ad, v) if stage then local s, p = st() log(string.format("W %04x=%02x @%s A=%04x X=%04x Y=%04x", ad & 0xFFFF, v, p, s["cpu.a"], s["cpu.x"], s["cpu.y"])) end end, emu.callbackType.write, a, a, emu.cpuType.snes, W)
end
emu.addMemoryCallback(function(ad, v) if stage then local s, p = st() if not p:match("^84:c[67]") then once("TR " .. string.format("%04x", ad & 0xFFFF) .. " @" .. p, string.format("v=%02x", v)) end end end, emu.callbackType.read, 0x14F1, 0x14F3, emu.cpuType.snes, W)
run(function()
  bootToNode(tonumber(os.getenv("UNS_NODE") or "10"))
  stage = true
  local i = 0
  while rd(0xA8) == 0x88 and gf < 9000 do i = i + 1 for f = 1, 30 do botFrame(i, f) step() end end
  log("STAGE END")
end)
