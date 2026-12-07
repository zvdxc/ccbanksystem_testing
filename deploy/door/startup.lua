--[[
  ComputerCraft GPS Door
  ----------------------
  Outputs redstone when a pocket computer of an allowed account holder is
  near a specifyable position (GPS position reports on ccpos).
  Use it for automatic doors.
  
  Place on a computer with:
    - a modem (receives ccpos positions)
    - a redstone output (cable/wire) on OUTPUT_SIDE
    - GPS hosts placed around so pocket computers can locate themselves
  
  Configure ALLOWED (account ids), TARGET_POS (door coords), RADIUS below.
]]

local POS_PROTO = "ccpos"

-- CONFIGURE THESE ---------------------------------------------------------
local OUTPUT_SIDE = "right"       -- redstone output side
local TARGET_POS  = { x = 0, y = 64, z = 0 }  -- door / sensor position
local RADIUS      = 5             -- blocks; door opens while a holder is within
-- account ids allowed to open the door (from registered pocket computers)
local ALLOWED = {
  ["alice"] = true,
  ["bob"]   = true,
}
local RECENT_MS = 5000            -- position report must be this fresh (ms)
-----------------------------------------------------------------------------

local function findModemSide()
  for _, side in ipairs(peripheral.getNames()) do
    if peripheral.getType(side) == "modem" then return side end
  end
  return nil
end

local function openModem()
  local side = findModemSide()
  if side then rednet.open(side) end
  return side
end

local positions = {}   -- [account] = {x,y,z,t}

local function dist3(ax, ay, az, bx, by, bz)
  local dx, dy, dz = ax - bx, ay - by, az - bz
  return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function shouldOpen()
  local now = os.epoch("utc")
  for acct, p in pairs(positions) do
    if ALLOWED[acct]
       and (now - p.t) <= RECENT_MS
       and dist3(p.x, p.y, p.z, TARGET_POS.x, TARGET_POS.y, TARGET_POS.z) <= RADIUS then
      return true, acct
    end
  end
  return false, nil
end

local function boot()
  openModem()
  print("GPS Door online.")
  print("  output=" .. OUTPUT_SIDE .. " target=" .. textutils.serialize(TARGET_POS)
        .. " radius=" .. RADIUS)
  print("  allowed accounts: " .. table.concat({ "alice", "bob" }, ", "))
  print("  waiting for GPS position reports on " .. POS_PROTO .. " ...")

  while true do
    local timer = os.startTimer(0.5)
    local ev = { os.pullEventRaw() }
    local e = ev[1]

    if e == "rednet_message" then
      local sid, msg, proto = ev[2], ev[3], ev[4]
      if proto == POS_PROTO and type(msg) == "table" and msg.type == "pos" then
        positions[msg.account] = { x = msg.x, y = msg.y, z = msg.z, t = os.epoch("utc") }
      end
    elseif e == "timer" then
      local open, acct = shouldOpen()
      local cur = redstone.getOutput(OUTPUT_SIDE)
      if open ~= cur then
        redstone.setOutput(OUTPUT_SIDE, open)
        if open then
          print("DOOR OPEN  -> " .. tostring(acct) .. " near the door")
        else
          print("DOOR CLOSED -> no allowed holder nearby")
        end
      end
    end
  end
end

local ok, err = pcall(boot)
if not ok then print("FATAL: " .. tostring(err)) end
