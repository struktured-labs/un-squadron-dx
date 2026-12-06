-- UN Squadron Mesen2 headless harness (coroutine-driven; step() = one frame)
W = emu.memType.snesWorkRam
OUT = os.getenv("UNS_OUT") or "/tmp/uns-mesen"
os.execute("mkdir -p " .. OUT)
held = {}
frameNo = 0
local co
local logf = io.open(OUT .. "/script.log", "w")
function rd(a) return emu.read(a, W) end
function rd16(a) return rd(a) + 256 * rd(a + 1) end
function log(...) local t={...} for i=1,#t do t[i]=tostring(t[i]) end local s=string.format("[f%06d] ", frameNo) .. table.concat(t, " ") print(s) logf:write(s.."\n") logf:flush() end
function step(n) for i=1,(n or 1) do coroutine.yield() end end
function press(btn, on, off) held[btn]=true step(on or 6) held[btn]=nil step(off or 20) end
function waitUntil(pred, max) for i=1,max do if pred() then return true end step() end return pred() end
function shot(name) local s=emu.takeScreenshot() local h=io.open(OUT.."/"..name..".png","wb") h:write(s) h:close() log("shot", OUT.."/"..name..".png") end
function hex(a, n) local t={} for i=0,n-1 do t[#t+1]=string.format("%02x", rd(a+i)) end return table.concat(t) end
FAIL = {}
function check(name, ok, detail) log(ok and "PASS" or "FAIL", name, detail or "") if not ok then FAIL[#FAIL+1]=name end end
function run(main)
  co = coroutine.create(function() main() end)
  local BTN={"a","b","x","y","l","r","up","down","left","right","start","select"}
  emu.addEventCallback(function() local t={} for _,k in ipairs(BTN) do t[k]=held[k] and true or false end emu.setInput(t, 0, 0) end, emu.eventType.inputPolled)
  emu.addEventCallback(function()
    frameNo = frameNo + 1
    if onFrame then onFrame() end
    if coroutine.status(co) ~= "dead" then
      local ok, err = coroutine.resume(co)
      if not ok then log("SCRIPT ERROR", err) emu.stop(99) return end
      if coroutine.status(co) == "dead" then log("DONE fails=" .. #FAIL .. " " .. table.concat(FAIL, ",")) emu.stop(#FAIL == 0 and 0 or 1) end
    end
  end, emu.eventType.endFrame)
end
