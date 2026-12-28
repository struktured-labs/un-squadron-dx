GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local function snap() local t = {} for a = 0, 0x1FFF do t[a] = rd(a) end return t end
run(function()
  bootToNode(0)
  step(60)
  local cand = nil
  for k = 1, 4 do
    local a = snap()
    held = {b = true} step(2) held = {} step(60)
    local b = snap()
    local c = {}
    for x = 0, 0x1FFF do if b[x] == a[x] - 1 then c[x] = true end end
    if cand then for x in pairs(cand) do if not c[x] then cand[x] = nil end end else cand = c end
  end
  local s = {} for x in pairs(cand) do s[#s + 1] = string.format("%04x=%d", x, rd(x)) end table.sort(s)
  log("AMMO candidates", table.concat(s, " "))
end)
