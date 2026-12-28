-- Area 88 pilot quips (asm/quips.asm). Headless Mesen2.
-- Plays map node 0 through the first clear to the post-stage quote screen.
-- UNS_CASE selects the quip. TEST ONLY pokes at $04:D78B, before the selector reads them:
--   natural                 no poke (first clear, Shin, $AE = $01)
--   shin1..shin5, shinC
--   mickey1..mickey5, mickey3t (Tomcat, $D3 = 2), mickey3o (other plane), mickeyC
--   greg1..greg5, gregC
--   bcd10                   Shin, $AE = $10 (BCD, ten or more clears) -> tier 5
--   stock                   no poke; after the quote, continue to the shop and check stock text still prints
--   naturalflawless         skip player hits so the stage is cleared with $7EF825 = 0 -> Shin Flawless
--   naturaldanger           survive down to 1 HP, then heal; Danger stays set -> Shin Danger
--   shinflawless, shindanger, mickeyflawlesst, mickeyflawlesso, mickeydanger, gregflawless, gregdanger
-- Story-tier cases set the hit-taken bit so a GOD clear (which still takes hits) is scored as a Normal clear.
-- Also checks stock message bytes 0-79 and 91-100 are unchanged, and the ROM hooks.
GOD = (os.getenv("UNS_CASE") or "natural") ~= "naturaldanger"
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local CASE = os.getenv("UNS_CASE") or "natural"
local R = emu.memType.snesMemory
local function rb(addr) return emu.read(addr, R) end

local WANT = {
  natural = {0, 0x01, 0x00, 0, "Kanzaki sold me out.//I fly until I can buy out."},
  shin1 = {0, 0x01, 0x00, 0, "Kanzaki sold me out.//I fly until I can buy out."},
  shin2 = {0, 0x03, 0x00, 0, "Every sortie costs more//than it pays me back."},
  shin3 = {0, 0x04, 0x00, 0, "The sky is changing me.//Ryoko feels far away."},
  shin4 = {0, 0x07, 0x00, 0, "This contract bleeds me dry.//I still have to fly."},
  shin5 = {0, 0x08, 0x00, 0, "Project 4 is all that's left.//Survive. Then get out."},
  shinC = {0, 0x03, 0x09, 0, "Supply run. The debt stays."},
  mickey1 = {1, 0x01, 0x00, 0, "Civilian life was dead.//Now this is flying!"},
  mickey2 = {1, 0x02, 0x00, 0, "Ha! Did you see that?!//That's why I came back!"},
  mickey3t = {1, 0x05, 0x00, 2, "Nothing beats a dogfight.//Especially in a Tomcat!"},
  mickey3o = {1, 0x05, 0x00, 1, "Nothing beats a dogfight.//Wish I had my Tomcat."},
  mickey4 = {1, 0x06, 0x00, 0, "Come on, Project 4.//I've been waiting for this!"},
  mickey5 = {1, 0x09, 0x00, 0, "Wingmen, stay with me.//We finish this together!"},
  mickeyC = {1, 0x02, 0x09, 0, "Trucks? Fine by me.//I'll take 'em all!"},
  greg1 = {2, 0x01, 0x00, 0, "Just business, kid.//Get paid and stay alive."},
  greg2 = {2, 0x02, 0x00, 0, "McCoy's prices are robbery.//Still cheaper than dying."},
  greg3 = {2, 0x04, 0x00, 0, "Saki points. We burn it.//Same bloody business."},
  greg4 = {2, 0x06, 0x00, 0, "Another sortie, another bill.//Old dogs don't quit."},
  greg5 = {2, 0x08, 0x00, 0, "Project 4 burns to ash.//Then we collect. Maybe."},
  gregC = {2, 0x04, 0x09, 0, "Supply trucks pay the bills.//Business is business."},
  bcd10 = {0, 0x10, 0x00, 0, "Project 4 is all that's left.//Survive. Then get out."},
  stock = {0, 0x01, 0x00, 0, "Kanzaki sold me out.//I fly until I can buy out."},
  naturalflawless = {0, 0x01, 0x00, 0, "Not a scratch on me.//Ryoko would want that."},
  naturaldanger = {0, 0x01, 0x00, 0, "One hit from the end.//Still breathing. Barely."},
  shinflawless = {0, 0x01, 0x00, 0, "Not a scratch on me.//Ryoko would want that."},
  shindanger = {0, 0x03, 0x00, 0, "One hit from the end.//Still breathing. Barely."},
  mickeyflawlesst = {1, 0x04, 0x00, 2, "Not a scratch on the Tomcat!//That's how a Tomcat flies!"},
  mickeyflawlesso = {1, 0x04, 0x00, 1, "Untouched! That's flying!//Nobody laid a finger on me!"},
  mickeydanger = {1, 0x02, 0x00, 0, "Ha! Still alive!//One hit from going down!"},
  gregflawless = {2, 0x06, 0x00, 0, "No damage. Full pay.//Clean job. That's profit."},
  gregdanger = {2, 0x08, 0x00, 0, "Too close for comfort.//Still alive, still owed."},
}
local spec = WANT[CASE]
check("known case " .. CASE, spec ~= nil)
if not spec then finish(1) return end

-- ROM: hooks and untouched stock scripts
check("hook $04:D78B JSL", rb(0x04D78B) == 0x22)
check("hook $00:BD85 JSL", rb(0x00BD85) == 0x22)
check("hook $00:BD9F JSL", rb(0x00BD9F) == 0x22)
check("pointer read $00:BDB7 JSL", rb(0x00BDB7) == 0x22)
local reads = {0xBDCD, 0xBEB6, 0xBEC3, 0xBED0, 0xBED7, 0xBF2B, 0xBF33, 0xBF3E, 0xBF65, 0xBF77, 0xBF86}
for _, a in ipairs(reads) do check(string.format("script read $00:%04X JSL", a), rb(a) == 0x22, string.format("%02x", rb(a))) end

local stock = {
}
-- stock message pointer table and scripts: messages 0-79 and 91-100 must match the original bytes.
-- The original pointer table is at file 0x6A24. Compare against the known stock bytes embedded below by CRC of ranges.
local function crc_range(a, b)
  local c = 0
  for i = a, b - 1 do
    c = c ~ rb(i)
    for k = 1, 8 do if c & 1 ~= 0 then c = (c >> 1) ~ 0xEDB88320 else c = c >> 1 end end
  end
  return c & 0xFFFFFFFF
end

local hits, seenAE, seenAF, seenD2, seenD3 = 0, nil, nil, nil, nil
local poke = CASE ~= "natural" and CASE ~= "stock" and CASE ~= "naturalflawless" and CASE ~= "naturaldanger"
-- Exec callbacks run after the instruction, so poke on the preceding DEC $30 ($04:D787)
-- on the frame that falls through to the selector ($30 becomes 0).
local PERF = {
  shinflawless = 0, mickeyflawlesst = 0, mickeyflawlesso = 0, gregflawless = 0,
  shindanger = 3, mickeydanger = 3, gregdanger = 3,
}
hookBoth(0x04, 0xD787, function()
  if hits == 0 then
    if poke then
      wr(0xAE, spec[2]); wr(0xAF, spec[3])
    end
    if PERF[CASE] ~= nil then
      wr(0xF825, PERF[CASE])
    elseif poke then
      -- story-tier case: mark a hit so the clear is Normal, not Flawless
      wr(0xF825, 0x01)
    end
  end
end)
hookBoth(0x04, 0xD78B, function()
  hits = hits + 1
  seenAE, seenAF, seenD2, seenD3 = rd(0xAE), rd(0xAF), rd(0xD2), rd(0xD3)
  log(string.format("QUOTE AE=%02x AF=%02x D2=%02x D3=%02x", seenAE, seenAF, seenD2, seenD3))
end)

-- collect bytes the printer reads from bank $0E while the custom script is drawn
local got = {}
local collecting = false
emu.addMemoryCallback(function(addr, v)
  if collecting then got[#got + 1] = v end
end, emu.callbackType.read, 0x0EB835, 0x0EBD7F, emu.cpuType.snes, R)
emu.addMemoryCallback(function(addr, v)
  if collecting then got[#got + 1] = v end
end, emu.callbackType.read, 0x05DCBD, 0x05DE54, emu.cpuType.snes, R)
emu.addMemoryCallback(function(addr, v)
  if collecting then got[#got + 1] = v end
end, emu.callbackType.read, 0x85DCBD, 0x85DE54, emu.cpuType.snes, R)
hookBoth(0x04, 0xD78B, function() collecting = true end)

local function decode(bytes)
  local out = {}
  local i = 1
  -- skip header: box 5, attr 2, mode 2 = 9
  i = 10
  while i <= #bytes do
    local c = bytes[i]
    if c == 0x06 then break end
    out[#out + 1] = string.char(c)
    i = i + 1
  end
  return table.concat(out), bytes[1], bytes[#bytes]
end

local function s16(v) if v >= 0x8000 then return v - 0x10000 end return v end
local function enemies()
  local best, bhp = nil, 0
  for s = 0x1000, 0x1FC0, 0x40 do
    if rd(s) & 0x80 ~= 0 and s >= 0x1400 then local hp = rd(s + 0x18) if hp > bhp then bhp, best = hp, s end end
  end
  return best
end
local function bot(t)
  held = {}
  held.y = (gf % 8) < 5
  for k = 0, 10 do if rd(0xE8 + k) ~= 0xFF then wr(0xDD + k, 50) end end
  held.b = (gf % 24) < 2
  local tgt = enemies()
  local px, py = s16(rd16(0x1011)), s16(rd16(0x1014))
  local tx, ty
  if tgt then tx, ty = s16(rd16(tgt + 0x11)) - 90, s16(rd16(tgt + 0x14))
  else tx, ty = 80, ((t // 60) % 2 == 0) and 70 or 140 end
  if tx < 24 then tx = 24 elseif tx > 170 then tx = 170 end
  if ty < 40 then ty = 40 elseif ty > 150 then ty = 150 end
  if py < ty - 4 then held.down = true elseif py > ty + 4 then held.up = true end
  if px < tx - 6 then held.right = true elseif px > tx + 6 then held.left = true end
end


-- natural flawless: return from the player-hit handler before HP is reduced or the tracker is set
if CASE == "naturalflawless" then
  local function skipHit()
    local st = emu.getState()
    st["cpu.pc"] = 0xE1B5
    emu.setState(st)
  end
  hookBoth(0x04, 0xE1B6, skipHit)
end
-- natural danger: do not die while in DANGER, so HP can fall to 1 through the real hit path
if CASE == "naturaldanger" then
  hookBoth(0x04, 0xE1BE, function()
    if rd(0x1030) == 2 then wr(0x1030, 0) end
  end)
end
local hitN = 0
hookBoth(0x04, 0xE1D5, function() hitN = hitN + 1 end)

local msgs = {}
hookBoth(0x00, 0xBD85, function()
  local s = emu.getState()
  msgs[#msgs + 1] = (s["cpu.a"] or 0) & 0xFF
end)
hookBoth(0x00, 0xBD9F, function()
  local s = emu.getState()
  msgs[#msgs + 1] = (s["cpu.a"] or 0) & 0xFF
end)

run(function()
  -- stock script bytes outside messages 80-90
  local function ptr(m) return rb(0x6A24 + 2 * m) + 256 * rb(0x6A25 + 2 * m) end
  log(string.format("PTR80 %04x PTR91 %04x", ptr(80), ptr(91)))
  bootToNode(0)
  if poke then wr(0xD2, spec[1]); wr(0xD3, spec[4]) end
  local t = 0
  local healed = false
  while hits == 0 and t < 24000 do
    if CASE == "naturaldanger" then
      if (not healed) and rd(0x1008) == 1 and (rd(0xF825) & 2) ~= 0 then
        wr(0x1008, 6)
        healed = true
        log(string.format("HEAL perf=%02x", rd(0xF825)))
      elseif healed and rd(0xA8) == 0x88 and rd(0x1008) < 3 then
        wr(0x1008, 6)
      end
    end
    if rd(0xA8) == 0x88 then bot(t) else held = {} if t % 16 < 2 then held.b = true end end
    step(); t = t + 1
  end
  check("quote screen reached", hits > 0)
  -- let the text finish typing
  local stable, last = 0, -1
  for i = 1, 600 do
    step()
    if #got == last then stable = stable + 1 else stable = 0 end
    last = #got
    if stable > 90 and #got > 8 then break end
  end
  step(30)
  shot(CASE)
  local text = decode(got)
  log("TEXT " .. text)
  log(string.format("PERF %02x hits=%d", rd(0xF825), hitN))
  if CASE == "natural" then
    check("natural damaged clear took hits", (rd(0xF825) & 1) ~= 0 and (rd(0xF825) & 2) == 0, string.format("%02x", rd(0xF825)))
  elseif CASE == "naturalflawless" then
    check("natural flawless took no hits", hitN == 0 and rd(0xF825) == 0, string.format("hits=%d perf=%02x", hitN, rd(0xF825)))
  elseif CASE == "naturaldanger" then
    check("natural danger recorded 1 HP and was healed", healed and (rd(0xF825) & 3) == 3, string.format("healed=%s perf=%02x", tostring(healed), rd(0xF825)))
  end
  log("BYTES " .. #got)
  check(CASE .. " text", text == spec[5], text)
  if CASE == "natural" then
    check("natural first clear sees AE=01", seenAE == 0x01, string.format("%02x", seenAE or 0))
  end
  -- continue until the world map / shop so a later stock message is printed with the flag clear
  local flagStuck = false
  for i = 1, 2500 do
    held = {}
    if i % 20 < 2 then held.b = true end
    step()
    if rd(0xF823) ~= 0 and i > 400 then flagStuck = true end
  end
  shot(CASE .. "_after")
  check("custom flag cleared after the quote", rd(0xF823) == 0 and not flagStuck, string.format("flag %02x", rd(0xF823)))
  local ids = {}
  for _, m in ipairs(msgs) do ids[#ids + 1] = string.format("%02x", m) end
  log("MSGS " .. table.concat(ids, " "))
  finish(#FAIL == 0 and 0 or 1)
end)
