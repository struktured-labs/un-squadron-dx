-- State-based McCoy shop dialogue (asm/mccoy.asm). Headless Mesen2.
-- Verifies ROM hooks, warmth tiers (Cold/Warm/VIP), buy-thanks variety,
-- buy-then-return pissy variations (rotating + escalated streak),
-- and state-based exit / mission-start lines (selected by UNS_EXIT, default "danger").
dofile(os.getenv("UNS_LIB"))

local R = emu.memType.snesMemory
local function rb(addr) return emu.read(addr, R) end
local function wr(addr, val) emu.write(addr, val, W) end

local EXIT_CASE = os.getenv("UNS_EXIT") or "danger"
local PROMPT_BUYS = tonumber(os.getenv("UNS_PROMPT_BUYS") or "0")

local EXIT_CASES = {
  -- name = {D2, D3, AE, AF, QPERF, BUYS, VBUYS, wantFlag, wantText}
  danger   = {0, 0, 2, 0, 3, 2, 1, 22, "/One HP/last run://Buy armor/next time!"},
  flawless = {0, 0, 2, 0, 0, 2, 1, 23, "/Zero hits/last run!//Bad for my/repairs!"},
  convoy   = {0, 0, 2, 9, 1, 2, 1, 24, "/Convoy/raid://Bring me/the loot!"},
  late     = {0, 0, 7, 0, 1, 2, 1, 25, "/Project 4://Survive so/you can/pay me!"},
  mtomcat  = {1, 2, 2, 0, 1, 2, 1, 26, "/Mickey in/a Tomcat!//Worth/every/dime!"},
  otomcat  = {0, 2, 2, 0, 1, 2, 1, 27, "/Nice/Tomcat!//Don't/wreck it!"},
  stingy   = {0, 0, 1, 0, 0, 0, 0, 28, "/No sale://Cheapskate/Good luck!"},
  vip      = {0, 0, 2, 0, 1, 6, 1, 29, "/Come back/in one/piece, my/goldmine!"},
  shin     = {0, 0, 1, 0, 0, 2, 1, 30, "/Fly safe,/Shin.//Pay off/that debt!"},
  mickey   = {1, 0, 1, 0, 0, 2, 1, 31, "/Give 'em/hell,/Mickey!"},
  greg     = {2, 0, 1, 0, 0, 2, 1, 32, "/Cash up/front next/time,/Greg!"},
}
local ec = EXIT_CASES[EXIT_CASE]
check("known exit case " .. EXIT_CASE, ec ~= nil)
if not ec then finish(1) return end

-- 1. Verify ROM hooks
local hooks = {
  {0x008A5D, "cold boot"}, {0x00BD85, "printer enter 1"}, {0x00BD9F, "printer enter 2"},
  {0x00BDB7, "printer ptr"}, {0x00BDCD, "printer read"},
  {0x00B176, "new game"}, {0x00B4B9, "shop enter"}, {0x00B50F, "shop prompt"},
  {0x00B57B, "plane buy"}, {0x00B6C6, "wpn buy"}, {0x00B6EB, "wpn sell"}, {0x00B6FB, "shop exit"},
}
for _, h in ipairs(hooks) do
  check(string.format("hook $%06X (%s) JSL", h[1], h[2]), rb(h[1]) == 0x22, string.format("%02x", rb(h[1])))
end

-- Capture custom script bytes read by printer from Bank $05 / Bank $0E
local cap = {}
local lastFlag = 0
local function onRead(addr, v)
  local fl = rd(0xF830)
  if fl ~= 0 and fl < 0x80 then
    if fl ~= lastFlag then cap = {}; lastFlag = fl end
    cap[#cap + 1] = v
  end
end
emu.addMemoryCallback(onRead, emu.callbackType.read, 0x05DE56, 0x05E7FF, emu.cpuType.snes, R)
emu.addMemoryCallback(onRead, emu.callbackType.read, 0x0EBCA2, 0x0EBD7F, emu.cpuType.snes, R)

-- Optional: poke MC_BUYS right before shop prompt ($00:B50F) to test Warm/VIP greeting prompts
if PROMPT_BUYS > 0 then
  emu.addMemoryCallback(function()
    wr(0xF831, PROMPT_BUYS)
  end, emu.callbackType.exec, 0x80B50C, 0x80B50C, emu.cpuType.snes, R)
end

local function resetCap() cap = {}; lastFlag = 0 end

local function decodeCap()
  local out = {}
  for i = 8, #cap do
    local c = cap[i]
    if c == 0x06 then break end
    if c >= 0x20 and c < 0x7F then out[#out + 1] = string.char(c) end
  end
  return table.concat(out)
end

local function gotoSlot(target)
  local tries = 0
  while rd(0xD4) ~= target and tries < 20 do
    local cur = rd(0xD4)
    if (cur < 6 and target >= 6) or (cur >= 6 and target < 6) then
      press("down", 4, 18)
    elseif (target % 6) > (cur % 6) then
      press("right", 4, 18)
    else
      press("left", 4, 18)
    end
    tries = tries + 1
  end
  check("cursor at slot " .. target, rd(0xD4) == target, string.format("got %d", rd(0xD4)))
end

run(function()
  -- Boot title -> pilot select (Shin) -> map -> enter McCoy's shop
  for i = 1, 20 do step(30) if i % 2 == 0 then press("start", 4, 4) end end
  for i = 1, 4 do press("b", 6, 50) end

  local wantPromptFlag = 1
  local wantPromptText = "//Got cash:/Pick a/plane."
  if PROMPT_BUYS >= 6 then
    wantPromptFlag = 3; wantPromptText = "//Top VIP!/Best birds/for you!"
  elseif PROMPT_BUYS >= 3 then
    wantPromptFlag = 2; wantPromptText = "//My steady/buyer!/Pick one."
  end

  local ok = waitUntil(function() return rd(0xF830) == wantPromptFlag end, 600)
  check("shop welcome prompt flag", ok, string.format("MC_FLAG=%d want %d", rd(0xF830), wantPromptFlag))
  step(45)
  check("shop welcome prompt text", decodeCap() == wantPromptText, decodeCap())
  shot("01_prompt")

  -- Enter weapon shop with Shin's F-8E
  press("b", 6, 40)
  press("b", 6, 60)
  waitUntil(function() return rd(0x0EC4) == 2 end, 300)
  step(30)

  -- Give plenty of cash ($D6/$D7/$D8 BCD = $999900)
  wr(0xD6, 0x99); wr(0xD7, 0x99); wr(0xD8, 0x09)

  -- Full shop interaction checks on default run (PROMPT_BUYS == 0 and EXIT_CASE == "danger")
  if PROMPT_BUYS == 0 and EXIT_CASE == "danger" then
    local slots = {}
    for s = 0, 10 do
      local v = rd(0x0ED7 + s)
      if v ~= 0 and (v & 0x80) == 0 then slots[#slots + 1] = s end
    end
    check("found >=3 buyable weapons", #slots >= 3, string.format("n=%d", #slots))

    -- Buy #1 (Cold 1, script 4)
    gotoSlot(slots[1])
    resetCap()
    press("b", 6, 50)
    check("buy #1 MC_BUYS==1", rd(0xF831) == 1, string.format("%d", rd(0xF831)))
    check("buy #1 script 4 (Cold 1)", rd(0xF830) == 4, string.format("%d", rd(0xF830)))
    check("buy #1 text", decodeCap() == "//Cash only./No/refunds!", decodeCap())
    shot("02_buy_cold")

    -- Buy #2 (Cold 2, script 5) -> buy-thanks variety
    gotoSlot(slots[2])
    resetCap()
    press("b", 6, 50)
    check("buy #2 MC_BUYS==2", rd(0xF831) == 2, string.format("%d", rd(0xF831)))
    check("buy #2 script 5 (Cold 2)", rd(0xF830) == 5, string.format("%d", rd(0xF830)))
    check("buy #2 text", decodeCap() == "//Fell off a/truck./Yours now!", decodeCap())

    -- Buy #3 (Warm tier! MC_BUYS==3, idx=2 -> script 10)
    gotoSlot(slots[3])
    resetCap()
    press("b", 6, 50)
    check("buy #3 MC_BUYS==3 (Warm)", rd(0xF831) == 3, string.format("%d", rd(0xF831)))
    check("buy #3 script 10 (Warm 3)", rd(0xF830) == 10, string.format("%d", rd(0xF830)))
    check("buy #3 text", decodeCap() == "//Keep that/cash/flowing!", decodeCap())
    shot("03_buy_warm")

    -- Return #1 on slot[3] (RSTREAK==1, RET_IDX 0 -> script 18)
    resetCap()
    press("b", 6, 50)
    check("return #1 MC_BUYS==2", rd(0xF831) == 2, string.format("%d", rd(0xF831)))
    check("return #1 MC_RETURNS==1", rd(0xF833) == 1, string.format("%d", rd(0xF833)))
    check("return #1 MC_RSTREAK==1", rd(0xF834) == 1, string.format("%d", rd(0xF834)))
    check("return #1 script 18", rd(0xF830) == 18, string.format("%d", rd(0xF830)))
    check("return #1 text", decodeCap() == "//No refunds/next time,/pal!", decodeCap())
    shot("04_return_pissy")

    -- Return #2 consecutively on slot[2] (RSTREAK==2 -> escalated script 21)
    gotoSlot(slots[2])
    resetCap()
    press("b", 6, 50)
    check("return #2 MC_RSTREAK==2", rd(0xF834) == 2, string.format("%d", rd(0xF834)))
    check("return #2 script 21 (escalated)", rd(0xF830) == 21, string.format("%d", rd(0xF830)))
    check("return #2 text", decodeCap() == "//Touch it/again and/I charge/you rent!", decodeCap())
    shot("05_return_escalated")

    -- Re-buy slot[2] (resets RSTREAK=0), then return it -> rotates to Return #2 (script 19)
    press("b", 6, 40)
    check("rebuy resets RSTREAK==0", rd(0xF834) == 0, string.format("%d", rd(0xF834)))
    resetCap()
    press("b", 6, 50)
    check("return #3 script 19 (rot 2)", rd(0xF830) == 19, string.format("%d", rd(0xF830)))
    check("return #3 text", decodeCap() == "//Think this/is a/rental/shop:!", decodeCap())

    -- VIP tier buy: set MC_BUYS=5, BUY_IDX=0, buy slot[2] -> MC_BUYS=6, script 12 (VIP 1)
    wr(0xF831, 5); wr(0xF835, 0)
    resetCap()
    press("b", 6, 50)
    check("VIP buy MC_BUYS==6", rd(0xF831) == 6, string.format("%d", rd(0xF831)))
    check("VIP buy script 12", rd(0xF830) == 12, string.format("%d", rd(0xF830)))
    check("VIP buy text", decodeCap() == "//VIP rate!/Still full/price.", decodeCap())
    shot("06_buy_vip")
  end

  -- Test Exit / mission-start line for EXIT_CASE
  gotoSlot(11)
  step(15)
  wr(0xD2, ec[1]); wr(0xD3, ec[2]); wr(0xAE, ec[3]); wr(0xAF, ec[4])
  wr(0xF825, ec[5]); wr(0xF831, ec[6]); wr(0xF832, ec[7])
  resetCap()
  press("b", 4, 34)
  check("exit " .. EXIT_CASE .. " flag", rd(0xF830) == ec[8], string.format("got %d want %d", rd(0xF830), ec[8]))
  check("exit " .. EXIT_CASE .. " text", decodeCap() == ec[9], decodeCap())
  shot("07_exit_" .. EXIT_CASE)
  log("DONE mccoy " .. EXIT_CASE)
end)
