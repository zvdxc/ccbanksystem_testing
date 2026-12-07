--[[
  ComputerCraft ATM
  -----------------
  Deposit and withdraw a specifyable item for a bank account.
  
  Place on a computer with:
    - a modem (to talk to the bank server, protocol ccbank / host "bank")
    - a keyboard (you are at the computer)
    - optionally an adjacent chest to physically take/give items
  
  The user specifies the item name and amount. The special item name
  "credits" is the generic currency used by shops.
]]

local PROTO = "ccbank"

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
local curId = nil
local curPin = nil

local function resolveBank()
  if BANK_ID then return BANK_ID end
  local ids = rednet.lookup(PROTO, "bank")
  if type(ids) == "table" and #ids > 0 then
    BANK_ID = ids[1]
  elseif type(ids) == "number" then
    BANK_ID = ids
  end
  return BANK_ID
end

-- Send a request to the bank and wait for a reply.
-- Returns the reply table or nil, err on timeout/failure.
local function bankRequest(msg, timeout)
  timeout = timeout or 3
  local bid = resolveBank()
  if not bid then return nil, "no_bank" end
  rednet.send(bid, msg, PROTO)
  local sid, reply = rednet.receive(PROTO, timeout)
  if not reply then return nil, "timeout" end
  return reply, nil
end

-- ---------- UI ----------
local w, h = term.getSize()

local function clear()
  term.clear()
  term.setCursorPos(1, 1)
end

local function centerPrint(y, text)
  term.setCursorPos(math.max(1, math.floor((w - #text) / 2)), y)
  term.write(text)
end

local function askLine(y, label, secret)
  term.setCursorPos(2, y)
  term.clearLine()
  term.write(label .. ": ")
  return secret and read("*") or read()
end

local function askNumber(y, label)
  while true do
    local s = askLine(y, label)
    if s == nil or s == "" then return nil end
    local n = tonumber(s)
    if n then return n end
    term.setCursorPos(2, y + 1)
    term.clearLine()
    term.write("Enter a number.")
    sleep(1)
    term.setCursorPos(2, y + 1)
    term.clearLine()
  end
end

local function waitMsg(y, text, sec)
  term.setCursorPos(2, y)
  term.clearLine()
  term.write(text)
  sleep(sec or 2)
end

local function showBalance(items)
  term.setCursorPos(2, 4)
  term.write("Items (balance):")
  local row = 5
  local any = false
  for item, count in pairs(items or {}) do
    term.setCursorPos(4, row)
    term.write("- " .. tostring(item) .. " x " .. tostring(count))
    any = true
    row = row + 1
    if row > h - 4 then break end
  end
  if not any then
    term.setCursorPos(4, 5)
    term.write("(empty)")
  end
end

-- ---------- optional physical chest ----------
local function findChestSide()
  for _, side in ipairs(peripheral.getNames()) do
    local t = peripheral.getType(side)
    if t == "chest" or t == "minecraft:chest" or t == "barrel" or t == "minecraft:barrel" then
      return side
    end
  end
  return nil
end

local CHEST_SIDE = findChestSide()
-- The chest is used for user feedback only in this version; the ledger is the
-- source of truth. Wire a turtle/vault later to move real items server-side.

-- ---------- session ----------
local function accountLoop(id, pin)
  curId, curPin = id, pin
  while true do
    clear()
    centerPrint(2, "=== ACCOUNT " .. tostring(id) .. " ===")
    local reply, err = bankRequest { type = "balance", id = id, pin = pin }
    term.setCursorPos(2, 4)
    if reply and reply.type == "balance" then
      showBalance(reply.items)
    else
      term.write("Unable to fetch balance: " .. tostring(err or (reply and reply.err) or "unknown"))
    end

    local bottom = h - 2
    term.setCursorPos(2, bottom)
    term.write("1) Deposit item   2) Withdraw item   3) Logout")
    term.setCursorPos(2, h)
    term.write("Choose: ")
    local choice = read()
    if choice == "1" then
      local item = askLine(bottom + 1, "Item name", false)
      if item and item ~= "" then
        local amount = askNumber(bottom + 2, "Amount")
        if amount then
          local r, e = bankRequest { type = "deposit", id = id, pin = pin, item = item, amount = amount }
          if r and r.type == "credited" then
            waitMsg(bottom + 4, "Deposited " .. amount .. " x " .. item, 2)
          else
            waitMsg(bottom + 4, "Deposit failed: " .. tostring(e or (r and r.err) or "unknown"), 2)
          end
        end
      end
    elseif choice == "2" then
      local item = askLine(bottom + 1, "Item name", false)
      if item and item ~= "" then
        local amount = askNumber(bottom + 2, "Amount")
        if amount then
          local r, e = bankRequest { type = "withdraw", id = id, pin = pin, item = item, amount = amount }
          if r and r.type == "debited" then
            waitMsg(bottom + 4, "Withdrew " .. amount .. " x " .. item, 2)
          else
            waitMsg(bottom + 4, "Withdraw failed: " .. tostring(e or (r and r.err) or "unknown"), 2)
          end
        end
      end
    elseif choice == "3" then
      curId, curPin = nil, nil
      return
    end
  end
end

local function menu()
  while true do
    clear()
    centerPrint(2, "=== COMPUTERCRAFT ATM ===")
    term.setCursorPos(2, 4)
    term.write("1) Register new account")
    term.setCursorPos(2, 5)
    term.write("2) Login")
    term.setCursorPos(2, 6)
    term.write("3) Exit / shutdown")
    term.setCursorPos(2, h)
    term.write("Choose: ")
    local choice = read()
    if choice == "1" then
      local username = askLine(8, "New username", false)
      if not username or username == "" then
        waitMsg(10, "Cancelled.", 1.5)
      else
        local pin = askLine(10, "New PIN (hidden)", true)
        if not pin or pin == "" then
          waitMsg(10, "Cancelled.", 1.5)
        else
          local reply, err = bankRequest { type = "register", username = username, pin = pin }
          if reply and reply.type == "registered" then
            waitMsg(10, "Account created for " .. tostring(reply.username or username), 3)
          else
            waitMsg(10, "Register failed: " .. tostring(err or (reply and reply.err) or "unknown"), 2)
          end
        end
      end
    elseif choice == "2" then
      local username = askLine(8, "Account username", false)
      if not username or username == "" then
        waitMsg(10, "Cancelled.", 1.5)
      else
        local pin = askLine(10, "PIN (hidden)", true)
        local reply, err = bankRequest { type = "login", username = username, pin = pin }
        if reply and reply.type == "ok" then
          accountLoop(username, pin)
        else
          waitMsg(12, "Login failed: " .. tostring(err or (reply and reply.err) or "unknown"), 2)
        end
      end
    elseif choice == "3" then
      return
    else
      waitMsg(8, "Invalid choice.", 1)
    end
  end
end

-- ---------- boot ----------
local function boot()
  openModem()
  print("ATM online. Modem: " .. tostring(findModemSide()))
  print(" Chest: " .. tostring(CHEST_SIDE or "none (ledger only)"))
  if not resolveBank() then
    print("WARNING: bank server not found on the network yet. Keep trying...")
  end
  while true do
    local ok, err = pcall(menu)
    if not ok then
      print("menu error: " .. tostring(err))
      sleep(2)
    end
    -- menu() returns only when user chooses Exit; restart menu.
  end
end

local ok, err = pcall(boot)
if not ok then print("FATAL: " .. tostring(err)) end
