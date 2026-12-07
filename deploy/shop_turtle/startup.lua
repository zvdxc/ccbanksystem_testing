--[[
  ComputerCraft Shop Turtle
  -------------------------
  Chest BEHIND the turtle, output IN FRONT.
  Listens on protocol ccshop for dispense requests from the shop monitor.
  
  Message: { type="dispense", item=itemName, count=N, buyer_id=id, price=M }
  Reply:   { type="dispensed", ok=bool, err=string|nil }
  
  Flow:
    1. Ask the bank (pin-less purchase) to debit the buyer's "credits".
    2. If paid, move `count` of `item` from the chest behind to the front.
]]

local SHOP_PROTO = "ccshop"
local BANK_PROTO = "ccbank"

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

local function bankRequest(msg, timeout)
  timeout = timeout or 3
  local bid = resolveBank()
  if not bid then return nil, "no_bank" end
  rednet.send(bid, msg, BANK_PROTO)
  local sid, reply = rednet.receive(BANK_PROTO, timeout)
  if not reply then return nil, "timeout" end
  return reply, nil
end

-- inventory helpers
local function findSlot(itemName)
  for slot = 1, 16 do
    local d = turtle.getItemDetail(slot)
    if d and (d.name == itemName or string.find(d.name, itemName, 1, true)) then
      return slot
    end
  end
  return nil
end

local function findEmptySlot()
  for slot = 1, 16 do
    if not turtle.getItemDetail(slot) then return slot end
  end
  return nil
end

local function countItem(itemName)
  local n = 0
  for slot = 1, 16 do
    local d = turtle.getItemDetail(slot)
    if d and (d.name == itemName or string.find(d.name, itemName, 1, true)) then
      n = n + (d.count or 0)
    end
  end
  return n
end

-- Move up to `count` of `itemName` from chest behind to output front.
-- Returns (ok, err, moved)
local function dispense(itemName, count)
  count = math.floor(count)
  if count <= 0 then return false, "bad_count", 0 end

  local slot = findSlot(itemName)
  local have = 0
  if slot then
    turtle.select(slot)
    have = (turtle.getItemDetail(slot) or {}).count or 0
  end

  if have < count then
    if not slot then
      slot = findEmptySlot()
      if not slot then return false, "no_inventory_space", 0 end
      turtle.select(slot)
    end
    -- face the chest behind
    turtle.turnLeft()
    turtle.turnLeft()
    local wanted = count - have
    turtle.suck(wanted)   -- pull from chest now in front of us (the real back)
    turtle.turnLeft()
    turtle.turnLeft()     -- face front / output again
    have = (turtle.getItemDetail(slot) or {}).count or 0
  end

  if have >= count then
    local ok = turtle.drop(count)   -- drop to output in front (chest or ground)
    if ok then return true, nil, count end
    return false, "drop_failed", 0
  end
  return false, "not_enough_stock", 0
end

local function handleDispense(senderId, msg)
  local buyer = msg.buyer_id
  local price = tonumber(msg.price) or 0
  local item = msg.item
  local count = tonumber(msg.count) or 1

  local reply = { type = "dispensed" }

  -- 1. payment (pin-less, trusted shop; buyer authenticity = GPS presence checked by monitor)
  if price > 0 and buyer then
    local paid, err = bankRequest { type = "purchase", id = buyer, item = "credits", amount = price }
    if not (paid and paid.type == "paid") then
      reply.ok = false
      reply.err = err or (paid and paid.err) or "payment_failed"
      rednet.send(senderId, reply, SHOP_PROTO)
      return
    end
  end

  -- 2. dispense
  local ok, err, moved = dispense(item, count)
  reply.ok = ok
  reply.err = err
  reply.moved = moved
  rednet.send(senderId, reply, SHOP_PROTO)
end

-- Note: rednet.receive gives us senderId; we store it to reply directly.
local function boot()
  openModem()
  rednet.host(SHOP_PROTO, "shop")
  print("Shop Turtle online. Protocol=" .. SHOP_PROTO .. " host=shop modem=" .. tostring(findModemSide()))
  print("  Chest BEHIND turtle, output IN FRONT.")

  while true do
    local senderId, message, protocol = rednet.receive(SHOP_PROTO, 2)
    if message and type(message) == "table" then
      if message.type == "dispense" then
        local ok, err = pcall(handleDispense, senderId, message)
        if not ok then print("dispense error: " .. tostring(err)) end
      elseif message.type == "stock" then
        -- admin query: what's in turtle inventory
        local stock = {}
        for slot = 1, 16 do
          local d = turtle.getItemDetail(slot)
          if d then stock[d.name] = (stock[d.name] or 0) + (d.count or 0) end
        end
        rednet.send(senderId, { type = "stock", stock = stock }, SHOP_PROTO)
      end
    end
  end
end

local ok, err = pcall(boot)
if not ok then print("FATAL: " .. tostring(err)) end
