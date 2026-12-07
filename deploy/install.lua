--[[
  ccbanksystem Installer for ComputerCraft (CC: Tweaked)
  ------------------------------------------------------
  Run this from any ComputerCraft computer with HTTP API enabled:
  
      wget run https://raw.githubusercontent.com/zvdxc/ccbanksystem_testing/main/deploy/install.lua
  
  It lists the available roles, downloads the chosen role's startup.lua from
  GitHub raw, and writes it to a path you choose (default: startup.lua).
  
  After installing, configure the role's coordinates in startup.lua before
  first boot (see INSTALL.md / README.md).
]]

local RAW_BASE = "https://raw.githubusercontent.com/zvdxc/ccbanksystem_testing/main"

local ROLES = {
  { id = "bank_server",    name = "Bank server",    desc = "Ledger + auth (username/PIN, credits)" },
  { id = "atm",            name = "ATM",            desc = "Deposit / withdraw a specifyable item" },
  { id = "shop_monitor",   name = "Shop monitor",   desc = "Touch UI shop; pays & dispenses via turtle" },
  { id = "shop_turtle",    name = "Shop turtle",    desc = "Chest behind, output front; moves items" },
  { id = "door",           name = "GPS door",       desc = "Redstone when an allowed holder is near" },
  { id = "pocket_client",  name = "Pocket client",  desc = "Broadcasts GPS position for shop/door" },
}

-- ---------- http ----------
local function httpGet(url)
  local handle, err = http.get(url)
  if not handle then return nil, err end
  local ok, content = pcall(handle.readAll)
  handle.close()
  if not ok then return nil, content end
  return content, nil
end

-- ---------- ui ----------
local function clear()
  term.clear()
  term.setCursorPos(1, 1)
end

local function header()
  clear()
  print("=== ccbanksystem Installer ===")
  print()
end

local function pause(msg)
  print(msg or "")
  print("Press any key to continue.")
  os.pullEvent("key")
end

-- ---------- download ----------
local function downloadRole(role, destPath)
  local url = RAW_BASE .. "/deploy/" .. role .. "/startup.lua"
  print("Downloading: " .. url)
  local content, err = httpGet(url)
  if not content then
    return false, "download failed: " .. tostring(err)
  end
  local f, err2 = fs.open(destPath, "w")
  if not f then
    return false, "cannot write " .. destPath .. ": " .. tostring(err2)
  end
  f.write(content)
  f.close()
  return true, nil
end

-- ---------- main ----------
local function main()
  while true do
    header()
    for i, role in ipairs(ROLES) do
      print(string.format("  %d) %s", i, role.name))
      print("      " .. role.desc)
    end
    print()
    print("  a) All roles")
    print("  q) Quit")
    print()
    write("Select role: ")
    local choice = read()

    if choice == "q" or choice == "Q" then
      print("Aborted.")
      return
    elseif choice == "a" or choice == "A" then
      for _, role in ipairs(ROLES) do
        local dest = "deploy/" .. role.id .. "/startup.lua"
        local ok, err = downloadRole(role.id, dest)
        if ok then
          print("  -> " .. dest)
        else
          print("  !! " .. role.id .. ": " .. tostring(err))
        end
      end
      pause()
      return
    else
      local n = tonumber(choice)
      if not n or n < 1 or n > #ROLES then
        print("Invalid selection.")
        pause()
      else
        local role = ROLES[n]
        write("Save to [startup.lua]: ")
        local dest = read()
        if dest == "" then dest = "startup.lua" end
        local ok, err = downloadRole(role.id, dest)
        if ok then
          print("Installed " .. role.name .. " to " .. dest)
          print("Edit " .. dest .. " to set your coordinates, then reboot.")
        else
          print("Failed: " .. tostring(err))
        end
        pause()
        return
      end
    end
  end
end

-- http API check
if not http then
  print("HTTP API is not enabled on this computer.")
  print("Enable it in cc:tweaked.cfg (http.enable) or the server config.")
  return
end

local ok, err = pcall(main)
if not ok then
  print("Installer error: " .. tostring(err))
end
