--[[
  ComputerCraft Pocket Computer Client
  ------------------------------------
  Reports this pocket computer's GPS position on ccpos so the shop and door
  can know when its owner (a registered account holder) is nearby.
  
  Setup on the pocket computer:
    1. Place this as startup.
    2. Set its label to your registered account username, e.g.:
           label set alice
    3. Reboot. It will broadcast its position every 5 seconds while GPS hosts
       are within range (place 4+ GPS host computers around the area).
]]

local POS_PROTO = "ccpos"
local INTERVAL = 5

local function openModem()
  for _, side in ipairs(peripheral.getNames()) do
    if peripheral.getType(side) == "modem" then
      rednet.open(side)
      return side
    end
  end
  return nil
end

local function boot()
  local side = openModem()
  local account = os.getComputerLabel() or tostring(os.getComputerID())
  print("Pocket Client online. Account: " .. account)
  print("  Modem: " .. tostring(side or "NONE (wireless modem required)"))
  print("  Broadcasting GPS position on " .. POS_PROTO .. " every " .. INTERVAL .. "s")
  if not side then
    print("  No modem found. Position reporting disabled.")
  end

  while true do
    local x, y, z = gps.locate(2)
    if x then
      rednet.broadcast({ type = "pos", account = account, x = x, y = y, z = z }, POS_PROTO)
      print(string.format("pos %s = (%d, %d, %d)", account, x, y, z))
    else
      print("GPS: no fix (ensure GPS hosts are in range)")
    end
    sleep(INTERVAL)
  end
end

local ok, err = pcall(boot)
if not ok then print("FATAL: " .. tostring(err)) end
