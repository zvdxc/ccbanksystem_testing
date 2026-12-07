--[[
  ComputerCraft Bank Server
  -------------------------
  Ledger + authentication for the ccbanksystem.
  
  Place on a computer with a modem (wired or wireless).
  
  Protocol: ccbank   (hosted name: "bank")
  
  Account schema (keyed by username string):
    accounts[username] = { pin=string, items={ [itemname]=count }, created=epoch }
    The special item name "credits" is the generic currency used by shops.
]]

local PROTO = "ccbank"
local HOSTNAME = "bank"
local ACCOUNTS_FILE = "accounts.txt"

local accounts = {}   -- [username] = {pin, items={}, created}

-- ---------- persistence ----------
local function save()
  local f = fs.open(ACCOUNTS_FILE, "w")
  if not f then return false end
  f.write(textutils.serialize(accounts))
  f.close()
  return true
end

local function load()
  if not fs.exists(ACCOUNTS_FILE) then return end
  local f = fs.open(ACCOUNTS_FILE, "r")
  if not f then return end
  local data = textutils.unserialize(f.readAll())
  f.close()
  if type(data) == "table" then accounts = data end
end

-- ---------- account helpers ----------
local function registerAccount(username, pin)
  if accounts[username] then return nil, "exists" end
  accounts[username] = { pin = tostring(pin), items = { credits = 0 }, created = os.epoch("utc") }
  save()
  return username
end

local function authenticate(username, pin)
  local a = accounts[username]
  return a ~= nil and a.pin == tostring(pin)
end

local function getItem(username, item)
  local a = accounts[username]
  if not a then return nil end
  return a.items[item] or 0
end

local function credit(username, item, amount)
  local a = accounts[username]
  if not a then return false end
  if type(amount) ~= "number" or amount <= 0 then return false end
  a.items[item] = (a.items[item] or 0) + amount
  save()
  return true
end

local function debit(username, item, amount)
  local a = accounts[username]
  if not a then return false end
  if type(amount) ~= "number" or amount <= 0 then return false end
  local have = a.items[item] or 0
  if have < amount then return false end
  a.items[item] = have - amount
  if a.items[item] == 0 then a.items[item] = nil end
  save()
  return true
end

-- ---------- rednet message handling ----------
local function handleMessage(senderId, message, protocol)
  if type(message) ~= "table" then return end
  local mtype = message.type

  local function reply(msg)
    if senderId then rednet.send(senderId, msg, PROTO) end
  end

  if mtype == "register" then
    local username, err = registerAccount(message.username, message.pin)
    if username then
      reply { type = "registered", username = username }
    else
      reply { type = "error", err = err or "register_failed" }
    end

  elseif mtype == "login" then
    if authenticate(message.username, message.pin) then
      reply { type = "ok", username = message.username }
    else
      reply { type = "error", err = "bad_pin" }
    end

  elseif mtype == "balance" then
    if not authenticate(message.username, message.pin) then
      reply { type = "error", err = "bad_pin" }; return
    end
    local a = accounts[message.username]
    reply { type = "balance", username = message.username, items = a and a.items or {} }

  -- Pin-less operations for trusted in-base computers (shop, door).
  -- Physical presence via GPS authenticates the customer, so no PIN is
  -- required at the monitor/door. Only call these from computers you trust.
  elseif mtype == "balance_nopin" then
    local a = accounts[message.username]
    reply { type = "balance", username = message.username, items = a and a.items or {} }

  elseif mtype == "purchase" then
    local ok = debit(message.username, message.item or "credits", message.amount or 0)
    reply { type = ok and "paid" or "error",
            item = message.item or "credits", amount = message.amount,
            err = ok and nil or "insufficient_funds" }

  elseif mtype == "deposit" then
    if not authenticate(message.username, message.pin) then
      reply { type = "error", err = "bad_pin" }; return
    end
    local ok = credit(message.username, message.item, message.amount or 0)
    reply { type = ok and "credited" or "error",
            item = message.item, amount = message.amount,
            err = ok and nil or "failed" }

  elseif mtype == "withdraw" then
    if not authenticate(message.username, message.pin) then
      reply { type = "error", err = "bad_pin" }; return
    end
    local ok = debit(message.username, message.item, message.amount or 0)
    reply { type = ok and "debited" or "error",
            item = message.item, amount = message.amount,
            err = ok and nil or "insufficient_funds" }

  elseif mtype == "account_info" then
    local a = accounts[message.username]
    reply { type = "account_info", username = message.username,
            exists = a ~= nil, credits = a and a.items.credits or 0 }

  else
    reply { type = "error", err = "unknown_type" }
  end
end

-- ---------- modem init ----------
local function findModemSide()
  for _, side in ipairs(peripheral.getNames()) do
    if peripheral.getType(side) == "modem" then return side end
  end
  return nil
end

local function boot()
  load()
  local side = findModemSide()
  if side then
    rednet.open(side)
    rednet.host(PROTO, HOSTNAME)
    print("Bank Server online (protocol=" .. PROTO .. ", host=" .. HOSTNAME .. ", modem=" .. side .. ")")
  else
    print("Bank Server: NO MODEM found. Banking requires a modem.")
  end
  local n = 0
  for _ in pairs(accounts) do n = n + 1 end
  print("Accounts loaded: " .. tostring(n))

  while true do
    local senderId, message, protocol = rednet.receive(PROTO, 2)
    if message then
      local ok, err = pcall(handleMessage, senderId, message, protocol)
      if not ok then print("handler error: " .. tostring(err)) end
    end
  end
end

local ok, err = pcall(boot)
if not ok then print("FATAL: " .. tostring(err)) end
