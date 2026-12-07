dofile(os.getenv("UNS_DIR").."/glib.lua")
run(function()
  step(200) press("start", 4, 30) press("down", 4, 30) press("start", 4, 90)
  emu.resetAccessCounters()
  for k = 1, 6 do press("down", 4, 20) end
  for k = 1, 3 do press("up", 4, 20) end
  press("right", 4, 20) press("left", 4, 20)
  local sz = emu.getMemorySize(emu.memType.snesPrgRom)
  local t = emu.getAccessCounters(emu.memType.snesPrgRom, emu.counterType.execCount)
  local h = io.open(OUT .. "/exec.txt", "w") for i = 0, sz - 1 do local v = t[i] or 0 if v > 0 then h:write(string.format("%06x %d\n", i, v)) end end h:close()
  local c = emu.getCdlData(emu.memType.snesPrgRom)
  h = io.open(OUT .. "/cdl.bin", "wb") local buf = {} for i = 0, sz - 1 do buf[#buf + 1] = string.char(c[i] or 0) if #buf >= 65536 then h:write(table.concat(buf)) buf = {} end end h:write(table.concat(buf)) h:close()
  shot("end")
end)
