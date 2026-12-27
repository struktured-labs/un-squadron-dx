-- v5: Mickey recovery + Mickey-only reload barrels (asm/mickey.asm)
-- UNS_PILOT = 0 Shin | 1 Mickey | 2 Greg (TEST ONLY poke of $D2 once the stage has started)
-- UNS_CASE = recover (3 HP post-hit recovery, stage 02) | drop (hidden money drop on map node UNS_NODE: 1 Cavern, 3 Stealth Bomber, 4 Forest)
GOD = true
dofile(os.getenv("UNS_DIR").."/glib.lua") dofile(os.getenv("UNS_DIR").."/scene.lua")
local pilot = tonumber(os.getenv("UNS_PILOT") or "1")
local CASE = os.getenv("UNS_CASE") or "recover"
local node = tonumber(os.getenv("UNS_NODE") or "1")
local PN = {[0] = "Shin", [1] = "Mickey", [2] = "Greg"}
local R = emu.memType.snesMemory
local function rb(bank, addr) return emu.read(bank * 65536 + addr, R) end
local function rb2(bank, addr) return rb(bank, addr) + 256 * rb(bank, addr + 1) end

-- ROM checks
check("ROM $01:F998 Mickey 3 HP timer = 183", rb2(0x01, 0xF998) == 183, tostring(rb2(0x01, 0xF998)))
check("ROM $01:F988 Shin 3 HP timer = 240", rb2(0x01, 0xF988) == 240, tostring(rb2(0x01, 0xF988)))
check("ROM $01:F9A8 Greg 3 HP timer = 120", rb2(0x01, 0xF9A8) == 120, tostring(rb2(0x01, 0xF9A8)))
check("ROM $02:825A hook JSL $8B:FFC4", rb(0x02, 0x825A) == 0x22 and rb(0x02, 0x825B) == 0xC4 and rb(0x02, 0x825C) == 0xFF and rb(0x02, 0x825D) == 0x8B)
for _, r in ipairs({{0x88F4, 0x88FC}, {0x8E90, 0x8E98}, {0x9452, 0x945A}}) do
  check(string.format("ROM record $04:%04X is stock money drop (5A 82 07 00 01 00)", r[1]),
    rb(0x04, r[1] + 2) == 0x5A and rb(0x04, r[1] + 3) == 0x82 and rb(0x04, r[1] + 4) == 0x07 and rb(0x04, r[1] + 5) == 0x00 and rb(0x04, r[1] + 6) == 0x01 and rb(0x04, r[1] + 7) == 0x00)
end

local WANT_REC = {[0] = 297, [1] = 240, [2] = 177}
local WANT_ITEM = {[0] = 7, [1] = 3, [2] = 7}
local TARGET = {[0x88FC] = "stage 02 Cavern $04:88F4", [0x8E98] = "stage 04 Stealth Bomber $04:8E90", [0x945A] = "stage 05 Forest $04:9452"}

-- recovery tracking
local rec = nil
hookBoth(0x04, 0xDF5E, function()
  if rec and not rec.done then rec.rehit = true end
  if not rec then rec = {start = gf, pilot = rd(0xD2), hp = rd(0x1008)} end
end)
-- item spawns: $B8 at $02:825A (record item) and after the hook, at $02:825E
local spawns, pend = {}, nil
hookBoth(0x02, 0x825A, function() pend = {g = gf, bf = rd16(0xBF), c1 = rd(0xC1), d2 = rd(0xD2), item = rd(0xB8), ba = rd16(0xBA)} end)
local slotWriter = {}
hookBoth(0x02, 0x825E, function()
  if pend then
    pend.after = rd(0xB8)
    pend.slot = (pend.ba % 256) == 0 and "BD" or "BE"
    slotWriter[pend.slot] = pend          -- this spawn now owns $BD / $BE
    spawns[#spawns + 1] = pend
    pend = nil
  end
end)
-- item objects created from $BD / $BE (hidden carriers drop their stored item here)
local drops = {}
hookBoth(0x04, 0xFA05, function() drops[#drops + 1] = {g = gf, src = "BD", id = rd(0xBD), owner = slotWriter.BD} end)
hookBoth(0x04, 0xFA3A, function() drops[#drops + 1] = {g = gf, src = "BE", id = rd(0xBE), owner = slotWriter.BE} end)

local function playStage(node, maxf)
  local ok = bootToNode(node)
  wr(0xD2, pilot)
  spawns, drops = {}, {}
  check(string.format("node %d started (AF %02x)", node, rd(0xAF)), ok)
  for i = 1, maxf do
    step()
    held = {} held.y = (i % 8) < 5
    for k = 0, 10 do if rd(0xE8 + k) ~= 0xFF then wr(0xDD + k, 50) end end   -- TEST ONLY: special ammo refill
    held.b = (i % 24) < 2
    if (i % 240) < 90 then held.up = true elseif (i % 240) >= 120 and (i % 240) < 210 then held.down = true end
    if rd(0xA8) ~= 0x88 then break end
  end
  held = {}
  return spawns, drops
end

run(function()
  if CASE == "recover" then
  -- 1) recovery, stage 02 (node 1). HP is held at 5 until the first hit, so the hit leaves 3 HP.
  local ok = bootToNode(1)
  wr(0xD2, pilot)
  check("recovery stage started", ok)
  local armed = false
  for i = 1, 6000 do
    local pre = rd(0xB0) == 3 and 4 or 5   -- Gamer hits cost 1 HP, other difficulties 2: leave 3 HP
    if not armed and rd(0x1008) ~= pre then wr(0x1008, pre) end
    if armed then for s = 0x1100, 0x1FC0, 0x40 do wr(s, 0) end end   -- TEST ONLY: no second hit during recovery
    step()
    if rec then armed = true end
    if rec and rd(0x1030) == 0 then rec.done = gf break end
    if rd(0xA8) ~= 0x88 then break end
  end
  if rec and rec.done then
    local frames = rec.done - rec.start
    log(string.format("RECOVERY %s D2=%d hp=%d hit g%d recovered g%d frames=%d (%.2f s)", PN[pilot], rec.pilot, rec.hp, rec.start, rec.done, frames, frames / 60))
    check(string.format("%s 3 HP recovery is %d frames", PN[pilot], WANT_REC[pilot]), frames == WANT_REC[pilot] and rec.hp == 3 and rec.pilot == pilot and not rec.rehit,
      string.format("frames=%d hp=%d D2=%d rehit=%s", frames, rec.hp, rec.pilot, tostring(rec.rehit or false)))
  else
    check(PN[pilot] .. " recovery measured", false, "no hit / no recovery")
  end

  else
  -- 2) hidden money drop on one core stage, from power-on
  for _, node in ipairs({node}) do
    local sp, dr = playStage(node, 14000)
    local seen = 0
    for _, s in ipairs(sp) do
      local t = TARGET[s.bf]
      if t then
        seen = seen + 1
        local slot = s.slot
        local drop = nil
        for _, d in ipairs(dr) do if d.owner == s then drop = d break end end   -- item object created from the slot this record wrote
        log(string.format("TARGET %s %s: record item %d, item after hook %d, stored in $%s%s", PN[pilot], t, s.item, s.after, slot,
          drop and string.format(", dropped object item %d at g%d", drop.id, drop.g) or ", carrier not destroyed in this run"))
        check(string.format("%s %s item = %d", PN[pilot], t, WANT_ITEM[pilot]), s.item == 7 and s.after == WANT_ITEM[pilot] and s.d2 == pilot,
          string.format("item %d -> %d D2=%d", s.item, s.after, s.d2))
        if drop then
          check(string.format("%s %s dropped object item = %d", PN[pilot], t, WANT_ITEM[pilot]), drop.id == WANT_ITEM[pilot], "dropped " .. drop.id)
        end
      elseif s.item == 7 then
        log(string.format("other money drop %s BF=%04x item %d -> %d", PN[pilot], s.bf, s.item, s.after))
        check(string.format("%s other money drop BF=%04x unchanged", PN[pilot], s.bf), s.after == 7)
      end
    end
    check(string.format("%s node %d: target hidden drop reached", PN[pilot], node), seen == 1, "seen " .. seen)
  end
  end
  finish(#FAIL == 0 and 0 or 1)
end)
