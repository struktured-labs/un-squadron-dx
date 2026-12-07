-- Lag survey of one map node: per 300-game-frame window lag NMIs, screenshots. UNS_NODE, UNS_GF (max game frames)
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local node = tonumber(os.getenv("UNS_NODE") or "0")
local maxgf = tonumber(os.getenv("UNS_GF") or "12000")
run(function()
  local ok = bootToNode(node)
  log("in stage", ok, "AF", rd(0xAF), "node", node)
  local g0, n0, l0 = gf, nmiNo, lagNo
  loadOn = true
  if os.getenv("UNS_PROF") and os.getenv("UNS_PROF") ~= "all" then emu.resetAccessCounters() end
  local i, wl = 0, lagNo
  while gf - g0 < maxgf and rd(0xA8) == 0x88 do
    i = i + 1
    for f = 1, 30 do botFrame(i, f) step() end
    if i % 10 == 0 then local a, b, c = loadStats({table.unpack(loads, math.max(1, #loads - 299))}) log(string.format("WIN g%d lag %d load %.3f p95 %.3f max %.3f", gf - g0, lagNo - wl, a, b, c)) wl = lagNo if i % 20 == 0 then shot(string.format("n%02d_%05d", node, gf - g0)) end end
  end
  if os.getenv("UNS_PROF") then
    local sz = emu.getMemorySize(emu.memType.snesPrgRom)
    local t = emu.getAccessCounters(emu.memType.snesPrgRom, emu.counterType.execCount)
    local h = io.open(OUT .. "/exec.txt", "w") for i = 0, sz - 1 do local v = t[i] or 0 if v > 0 then h:write(string.format("%06x %d\n", i, v)) end end h:close()
    local r = emu.getAccessCounters(emu.memType.snesPrgRom, emu.counterType.readCount)
    local cand = {{0x007D60,0x180},{0x007EE0,1},{0x007EE1,0xCF},{0x001778,352},{0x02DCBD,836},{0x02E252,431},{0x02E690,369},{0x02EC88,889},{0x047E4D,443},{0x04FD20,745},{0x054B9C,1124},{0x057D88,610},{0x05D90F,469},{0x05FE7E,392},{0x061FDA,307},{0x06C658,872},{0x06D4B1,538},{0x06DBBF,257},{0x06E559,621},{0x06FD3F,713},{0x072D9E,614},{0x073835,1355},{0x07D050,444},{0x07E640,612},{0x0996C0,320},{0x0A8FFF,2049},{0x0C7920,320},{0x0EDB0D,1108},{0x0EEB00,284},{0x0EF1DA,294},{0x0F2130,288}}
    h = io.open(OUT .. "/freereads.txt", "w")
    for _, c in ipairs(cand) do local n, first = 0, nil for i = c[1], c[1] + c[2] - 1 do if (r[i] or 0) > 0 or (t[i] or 0) > 0 then n = n + 1 first = first or i end end h:write(string.format("%06x %d touched %d first %s\n", c[1], c[2], n, first and string.format("%06x", first) or "-")) end
    h:close()
    local c = emu.getCdlData(emu.memType.snesPrgRom)
    h = io.open(OUT .. "/cdl.bin", "wb") local buf = {} for i = 0, sz - 1 do buf[#buf + 1] = string.char(c[i] or 0) if #buf >= 65536 then h:write(table.concat(buf)) buf = {} end end h:write(table.concat(buf)) h:close()
  end
  local mean, p95, mx = loadStats()
  log(string.format("LOAD mean %.3f p95 %.3f max %.3f frames %d", mean, p95, mx, #loads))
  log(string.format("SUMMARY bot %s node %d stage %02x gf %d nmi %d lag %d (%.2f%%)", BOT, node, rd(0xAF), gf - g0, nmiNo - n0, lagNo - l0, 100 * (lagNo - l0) / math.max(1, nmiNo - n0)))
end)
