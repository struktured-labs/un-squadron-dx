GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local function st() local s = emu.getState() return string.format("%02x:%04x", s["cpu.k"], s["cpu.pc"]) end
local on = false
local seen = {}
for _, a in ipairs({0xD4, 0xD5}) do
  emu.addMemoryCallback(function(ad, v) if on then local k = string.format("W%02x@%s", a, st()) if not seen[k] then seen[k] = true log(k, string.format("%02x", v)) end end end, emu.callbackType.write, a, a, emu.cpuType.snes, W)
end
local function snap() local t = {} for a = 0, 0x1FFF do t[a] = rd(a) end return t end
local function diff(a, b, tag)
  local s = {} for x = 0, 0x1FFF do if a[x] ~= b[x] and not (x >= 0x0FC0) and not (x >= 0x100 and x < 0x300) and not (x >= 0x0400 and x < 0x0C00) then s[#s + 1] = string.format("%04x:%02x>%02x", x, a[x], b[x]) end end
  log("DIFF", tag, table.concat(s, " "))
end
run(function()
  bootToNode(0)
  log("loadout E8", string.format("%02x %02x %02x %02x", rd(0xE8), rd(0xE9), rd(0xEA), rd(0xEB)), "DD", rd(0xDD), rd(0xDE), "D4", rd(0xD4))
  step(60)
  on = true
  for _, b in ipairs({"x", "x", "r", "l", "select", "a"}) do
    held = {} step(20)
    local a0 = snap() local q = snap()
    held = {[b] = true} step(3) held = {} step(30)
    diff(a0, snap(), b)
    shot("after_" .. b .. "_" .. gf)
    log("after", b, "D4", rd(0xD4), "E8..", string.format("%02x %02x", rd(0xE8), rd(0xE9)))
  end
end)
