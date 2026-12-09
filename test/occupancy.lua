-- slot occupancy statistics per game frame (active = bit 7 of type byte), in groups of 4 aligned at $1000
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local st = {frames = 0, act = 0, grpEmpty = 0, e0 = 0, c0 = 0, bul = 0, en = 0}
local on = false
onGameFrame = function()
  if not on then return end
  st.frames = st.frames + 1
  for g = 0, 15 do
    local any = false
    for j = 0, 3 do
      local v = rd(0x1000 + g * 0x100 + j * 0x40)
      if v >= 0x80 then st.act = st.act + 1 any = true end
      if v >= 0xE0 then st.e0 = st.e0 + 1 elseif v >= 0xC0 then st.c0 = st.c0 + 1 end
    end
    if not any then st.grpEmpty = st.grpEmpty + 1 end
  end
  for s = 0x1080, 0x13C0, 0x40 do if (rd(s) & 0x88) == 0x88 then st.bul = st.bul + 1 end end
  for s = 0x14C0, 0x1FC0, 0x40 do if (rd(s) & 0x8C) == 0x88 then st.en = st.en + 1 end end
end
run(function()
  bootToNode(tonumber(os.getenv("UNS_NODE") or "2"))
  on = true
  local i = 0
  while gf < 9000 and rd(0xA8) == 0x88 do i = i + 1 for f = 1, 30 do botFrame(i, f) step() end end
  local n = st.frames
  log(string.format("OCC frames %d active/frame %.1f emptyGroups/frame %.1f of 16  E0 %.1f C0 %.1f  bullets(88) %.1f enemies(8C=88) %.1f", n, st.act / n, st.grpEmpty / n, st.e0 / n, st.c0 / n, st.bul / n, st.en / n))
end)
