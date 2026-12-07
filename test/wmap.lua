-- WRAM write/read map (byte granularity, $0000-$1FFFF) over boot + one stage (UNS_NODE): which bytes are ever touched
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local wm, rm = {}, {}
emu.addMemoryCallback(function(addr) if addr >= 0x7E0000 then addr = addr - 0x7E0000 end wm[addr & 0x1FFFF] = true end, emu.callbackType.write, 0x0000, 0x1FFFF, emu.cpuType.snes, W)
emu.addMemoryCallback(function(addr) if addr >= 0x7E0000 then addr = addr - 0x7E0000 end rm[addr & 0x1FFFF] = true end, emu.callbackType.read, 0x0000, 0x1FFFF, emu.cpuType.snes, W)
run(function()
  bootToNode(tonumber(os.getenv("UNS_NODE") or "0"))
  local i = 0
  while gf < 8000 and rd(0xA8) == 0x88 do i = i + 1 for f = 1, 30 do botFrame(i, f) step() end end
  local h = io.open(OUT .. "/wmap.bin", "wb") local t = {}
  for a = 0, 0x1FFFF do t[#t + 1] = string.char((wm[a] and 1 or 0) + (rm[a] and 2 or 0)) end
  h:write(table.concat(t)) h:close()
end)
