-- Deterministic replay for build-equivalence checks (power-on WRAM zero, input keyed by game frame, test-only cheats
-- from scene.lua). Writes, at the start of every game frame (exec $00:812B), low WRAM $0000-$1FFF to lowram.bin,
-- full WRAM every 300 game frames to full_<gf>.bin, and per-window lag/load to script.log.
-- UNS_NODE (map node), UNS_GF (game frames to play after the stage starts), UNS_BOT (weave|heavy)
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local node = tonumber(os.getenv("UNS_NODE") or "0")
local maxgf = tonumber(os.getenv("UNS_GF") or "6000")
local lowf = io.open(OUT .. "/lowram.bin", "wb")
local recording = false
onGameFrame = function()
  if not recording then return end
  local t = {}
  for a = 0, 0x1FFF do t[a + 1] = string.char(emu.read(a, W)) end
  lowf:write(table.concat(t))
  if gf % 300 == 0 then dumpWram(string.format("full_%06d", gf)) end
end
run(function()
  recording = true
  local ok = bootToNode(node)
  log("in stage", ok, "AF", rd(0xAF))
  local g0, n0, l0 = gf, nmiNo, lagNo
  loadOn = true
  local i = 0
  while gf - g0 < maxgf do
    i = i + 1
    for f = 1, 30 do botFrame(i, f) step() end
  end
  local mean, p95, mx = loadStats()
  log(string.format("SUMMARY node %d gf %d nmi %d lag %d (%.2f%%) load mean %.3f p95 %.3f max %.3f", node, gf - g0, nmiNo - n0, lagNo - l0, 100 * (lagNo - l0) / math.max(1, nmiNo - n0), mean, p95, mx))
  lowf:close()
  log("DESYNC", DESYNC or 0)
end)
