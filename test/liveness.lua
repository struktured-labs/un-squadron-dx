-- For each DP byte $00-$3F and $B7: after the OAM builder returns ($00:E955 RTS / $E952), is the next access a READ?
-- (a read-before-write means the routine's final scratch value is live and must be reproduced exactly)
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local RET = tonumber(os.getenv("UNS_RET") or "0xE955")
local ENT = tonumber(os.getenv("UNS_ENT") or "0xE8B5")
local armed = {}
local liveReads = {}
local function pcs() local s = emu.getState() return string.format("%02x:%04x", s["cpu.k"], s["cpu.pc"]) end
hookBoth(0x00, RET, function() for a = 0, 0x3F do armed[a] = true end armed[0xB7] = true end)
hookBoth(0x00, ENT, function() armed = {} end)
emu.addMemoryCallback(function(addr, v) local a = addr & 0xFFFF if armed[a] then armed[a] = nil local k = string.format("%02x@%s", a, pcs()) liveReads[k] = (liveReads[k] or 0) + 1 end end, emu.callbackType.read, 0x0000, 0x00BF, emu.cpuType.snes, W)
emu.addMemoryCallback(function(addr, v) armed[addr & 0xFFFF] = nil end, emu.callbackType.write, 0x0000, 0x00BF, emu.cpuType.snes, W)
run(function()
  bootToNode(tonumber(os.getenv("UNS_NODE") or "2"))
  local i = 0
  while gf < 9000 and rd(0xA8) == 0x88 do i = i + 1 for f = 1, 30 do botFrame(i, f) step() end end
  local t = {} for k, v in pairs(liveReads) do t[#t + 1] = k .. " x" .. v end table.sort(t)
  log("LIVE", table.concat(t, ", "))
end)
