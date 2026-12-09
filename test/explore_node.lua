-- trace readers of $0F1E (map node index) and dump RAM around stage selection
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua")
local pcs = {}
emu.addMemoryCallback(function(addr, v)
  local s = emu.getState() local k = string.format("%02x:%04x", s["cpu.k"], s["cpu.pc"]) pcs[k] = (pcs[k] or 0) + 1
end, emu.callbackType.read, 0x0F1E, 0x0F1E, emu.cpuType.snes, W)
emu.addMemoryCallback(function(addr, v)
  local s = emu.getState() local k = "W" .. string.format("%02x:%04x=%02x", s["cpu.k"], s["cpu.pc"], v) pcs[k] = (pcs[k] or 0) + 1
end, emu.callbackType.write, 0x0F1E, 0x0F1E, emu.cpuType.snes, W)
hookBoth(0x00, 0xB35C, function() local s=emu.getState() log("B352 stage pick: dbr", string.format("%02x", s["cpu.dbr"]), "x", s["cpu.x"], "A", string.format("%02x", s["cpu.a"] & 0xff)) end)
run(function()
  for i=1,20 do step(30) if i % 2 == 0 then press("start", 4, 4) end end
  press("b", 6, 50) press("b", 6, 50)
  dumpWram("map0")
  local t = {} for k, v in pairs(pcs) do t[#t+1] = k .. " " .. v end table.sort(t) log("readers", table.concat(t, ", "))
  pcs = {}
  press("b", 6, 50)
  local t = {} for k, v in pairs(pcs) do t[#t+1] = k .. " " .. v end table.sort(t) log("readers after B", table.concat(t, ", "))
  dumpWram("map1")
end)
