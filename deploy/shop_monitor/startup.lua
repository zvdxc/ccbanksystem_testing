--[[
  ComputerCraft Shop Monitor
  --------------------------
  A monitor (wired) shows shop items for sale. A customer whose registered
  pocket computer is near (GPS position reported on ccpos) can touch an item
  to buy it; credits are debited pin-less (trusted shop) and the shop turtle
  dispenses the item from its chest (behind) to the output (front).
  
  Place on a computer with:
    - a monitor attached (wired)
    - a modem (ccpos for positions, ccshop for the turtle, ccbank for the server)
  
  Configure SHOP_POS (the monitor's block coords) and SHOP_ITEMS below.
]]

local POS_PROTO = "ccpos"
local SHOP_PROTO = "ccshop"
local BANK_PROTO = "ccbank"

-- CONFIGURE THESE -----------------------------------------------------------
local SHOP_POS = { x = 0, y = 64, z = 0 }   -- block coords of this shop
local RADIUS = 10                            -- blocks a customer may be away
-- item name -> { price = credits, count = dispensed per purchase }
local SHOP_ITEMS = {
  ["minecraft:diamond"]  = { price = 100, count = 1 },
  ["minecraft:emerald"]  = { price =  50, count = 1 },
  ["minecraft:iron_ingot"]= { price =  10, count = 4 },
  ["minecraft:gold_ingot"]= { price =  25, count = 2 },
  ["minecraft:cookie"]   = { price =   2, count = 8 },
}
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

local BANK_ID = nil
local function resolveBank()
  if BANK_ID then return BANK_ID end
  local ids = rednet.lookup(BANK_PROTO, "bank")
  if type(ids) == "table" and #ids > 0 then BANK_ID = ids[1]
  elseif type(ids) == "number" then BANK_ID = ids end
  return BANK_ID
end

local SHOP_TURTLE_ID = nil
local function resolveShopTurtle()
  if SHOP_TURTLE_ID then return SHOP_TURTLE_ID end
  local ids = rednet.lookup(SHOP_PROTO, "shop")
  if type(ids) == "table" and #ids > 0 then SHOP_TURTLE_ID = ids[1]
  elseif type(ids) == "number" then SHOP_TURTLE_ID = ids end
  return SHOP_TURTLE_ID
end

local function bankRequest(msg, timeout)
  timeout = timeout or 3
  local bid = resolveBank()
  if not bid then return nil, "no_bank" end
  rednet.send(bid, msg, BANK_PROTO)
  local sid, reply = rednet.receive(BANK_PROTO, timeout)
  if not reply then return nil, "timeout" end
  return reply, nil
end

-- ---------- monitor ----------
local mon = peripheral.find("monitor")
if not mon then
  error("Shop Monitor: no monitor attached.")
end
term.redirect(mon)
local w, h = term.getSize()
mon.setTextScale(0.5)

local positions = {}   -- [account] = {x,y,z,t}
local dirty = true
local status = "Waiting for customers..."

local function dist3(ax, ay, az, bx, by, bz)
  local dx, dy, dz = ax - bx, ay - by, az - bz
  return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function expirePositions()
  local now = os.epoch("utc")
  local changed = false
  for acct, p in pairs(positions) do
    if now - p.t > 30000 then   -- stale after 30s
      positions[acct] = nil
      changed = true
    end
  end
  return changed
end

-- nearby registered account holders (within RADIUS, recently reported)
local function nearbyAccounts()
  local out = {}
  for acct, p in pairs(positions) do
    if dist3(p.x, p.y, p.z, SHOP_POS.x, SHOP_POS.y, SHOP_POS.z) <= RADIUS then
      table.insert(out, { acct = acct, x = p.x, y = p.y, z = p.z })
    end
  end
  table.sort(out, function(a, b)
    local da = dist3(a.x, a.y, a.z, SHOP_POS.x, SHOP_POS.y, SHOP_POS.z)
    local db = dist3(b.x, b.y, b.z, SHOP_POS.x, SHOP_POS.y, SHOP_POS.z)
    return da < db
  end)
  return out
end

local function setStatus(s)
  status = s
  dirty = true
end

local function draw()
  mon.clear()
  mon.setCursorPos(2, 1)
  mon.setTextColor(colors.white)
  mon.write("=== SHOP ===")
  mon.setCursorPos(2, 2)
  mon.setTextColor(colors.lightGray)
  mon.write("Buy with credits. Stand near the shop.")

  -- nearby customers
  local near = nearbyAccounts()
  mon.setCursorPos(2, 3)
  if #near == 0 then
    mon.setTextColor(colors.orange)
    mon.write("Customer: none nearby")
  else
    mon.setTextColor(colors.lime)
    mon.write("Customer: " .. near[1].acct .. " (" .. #near .. " nearby)")
  end

  -- items
  mon.setCursorPos(2, 5)
  mon.setTextColor(colors.white)
  mon.write("Items for sale (touch to buy):")
  local row = 6
  local itemNames = {}
  for name in pairs(SHOP_ITEMS) do table.insert(itemNames, name) end
  table.sort(itemNames)
  for _, name in ipairs(itemNames) do
    if row > h - 3 then break end
    local it = SHOP_ITEMS[name]
    mon.setCursorPos(2, row)
    mon.setTextColor(colors.yellow)
    mon.write(name)
    mon.setCursorPos(22, row)
    mon.setTextColor(colors.white)
    mon.write(" " .. tostring(it.price) .. " credits  x" .. tostring(it.count))
    row = row + 1
  end

  mon.setCursorPos(2, h - 1)
  mon.setTextColor(colors.lightGray)
  mon.write(status)
  mon.setCursorPos(2, h)
  mon.write("GPS positions: " .. tostring(#near) .. " nearby")
  dirty = false
end

-- resolve a single buyer from nearby accounts
local function pickBuyer()
  local near = nearbyAccounts()
  if #near == 0 then return nil, "no_customer_nearby" end
  if #near > 1 then
    -- announce ambiguity but proceed with nearest
    setStatus("Multiple nearby; serving " .. near[1].acct)
  end
  return near[1].acct, nil
end

local function handleTouch(tx, ty)
  -- map touch row to an item row (rows start at 6)
  local row = 6
  local itemNames = {}
  for name in pairs(SHOP_ITEMS) do table.insert(itemNames, name) end
  table.sort(itemNames)
  local target = nil
  for _, name in ipairs(itemNames) do
    if row > h - 3 then break end
    if ty == row and tx >= 2 and tx <= 2 + #name then
      target = name
      break
    end
    row = row + 1
  end
  if not target then return end

  local buyer, err = pickBuyer()
  if not buyer then
    setStatus(err == "no_customer_nearby" and "No registered account holder near the shop." or err)
    draw()
    sleep(2)
    return
  end

  local it = SHOP_ITEMS[target]
  local price = it.price

  -- check credits (pin-less, trusted shop)
  local bal, berr = bankRequest { type = "balance_nopin", id = buyer }
  local credits = 0
  if bal and bal.type == "balance" then
    credits = bal.items and bal.items.credits or 0
  else
    setStatus("Bank error: " .. tostring(berr or (bal and bal.err) or "unknown"))
    draw(); sleep(2); return
  end
  if credits < price then
    setStatus(buyer .. " has insufficient credits (" .. credits .. ").")
    draw(); sleep(2); return
  end

  -- ask turtle to dispense
  local shopId = resolveShopTurtle()
  if not shopId then
    setStatus("Shop turtle not on network.")
    draw(); sleep(2); return
  end
  setStatus("Debiting " .. buyer .. " ...")
  draw()

  rednet.send(shopId, {
    type = "dispense",
    item = target,
    count = it.count,
    buyer_id = buyer,
    price = price,
  }, SHOP_PROTO)

  local sid, reply = rednet.receive(SHOP_PROTO, 6)
  if not reply then
    setStatus("Turtle did not respond.")
  elseif reply.type == "dispensed" and reply.ok then
    setStatus("Dispensed " .. tostring(reply.moved or it.count) .. " x " .. target .. " to " .. buyer)
  else
    setStatus("Failed: " .. tostring(reply and reply.err or "unknown"))
  end
  draw()
  sleep(2)
end

-- ---------- main ----------
local function boot()
  openModem()
  rednet.host(POS_PROTO, "pos")
  print("Shop Monitor online. Monitor=" .. tostring(peripheral.getName(mon)))
  print("  ccpos (positions), ccshop (turtle), ccbank (server)")
  draw()

  while true do
    draw()
    local timer = os.startTimer(1)
    local ev = { os.pullEventRaw() }
    local e = ev[1]

    if e == "timer" and ev[2] == timer then
      if expirePositions() then dirty = true end
    elseif e == "rednet_message" then
      local sid, msg, proto = ev[2], ev[3], ev[4]
      if proto == POS_PROTO and type(msg) == "table" and msg.type == "pos" then
        positions[msg.account] = { x = msg.x, y = msg.y, z = msg.z, t = os.epoch("utc") }
        dirty = true
      end
    elseif e == "monitor_touch" then
      -- ev = { "monitor_touch", side, x, y }
      handleTouch(ev[3], ev[4])
    end
  end
end

local ok, err = pcall(boot)
if not ok then
  term.restore()
  print("FATAL: " .. tostring(err))
end
