# ComputerCraft Banking System (ccbanksystem)

A ledger-based banking system for ComputerCraft (CC: Tweaked) with:
- a **bank server** (username/PIN accounts, item + credit balances, file-backed ledger),
- **ATMs** to deposit/withdraw a specifyable item,
- **shops** (monitor + turtle) that sell items to nearby registered pocket-computer holders and dispense from a chest behind the turtle to an output in front,
- a **GPS door computer** that outputs redstone when an allowed account holder is near.

## Computers you need

| Computer | Peripherals | Role |
|---|---|---|
| Bank server | modem | Ledger, auth, hosted as `bank` on protocol `ccbank` |
| ATM | modem, keyboard | Register, login, deposit/withdraw a specifyable item |
| Shop monitor | monitor, modem | Touch shop UI, checks GPS presence + credits, tells turtle to dispense |
| Shop turtle | modem | Chest **behind**, output **front**; moves items on request |
| Door computer | modem, redstone output | Redstone on `OUTPUT_SIDE` while an allowed holder is within `RADIUS` |
| Pocket computer (1/user) | wireless modem | Broadcasts its GPS position on `ccpos` |
| GPS hosts (4+) | modem, placed at known coords | Run `gps host <x> <y> <z>` so pocket computers can locate themselves |

## Deployment

1. On each target computer, create `startup.lua` and paste the matching file from `deploy/<role>/startup.lua`:
   - `deploy/bank_server/startup.lua` -> the bank server computer
   - `deploy/atm/startup.lua` -> each ATM
   - `deploy/shop_monitor/startup.lua` -> the shop monitor computer
   - `deploy/shop_turtle/startup.lua` -> the shop turtle
   - `deploy/door/startup.lua` -> the door computer
   - `deploy/pocket_client/startup.lua` -> each pocket computer

2. **Configure coordinates** before first use:
   - `shop_monitor/startup.lua`: set `SHOP_POS` to the monitor's block coords and `SHOP_ITEMS` to what you sell (price in credits, count dispensed).
   - `door/startup.lua`: set `TARGET_POS` (door coords), `RADIUS`, `ALLOWED` (registered usernames), and `OUTPUT_SIDE` (redstone side).

3. **GPS:** Place 4+ host computers around the area at known heights, each with a modem, and run `gps host <x> <y> <z>` on them. Pocket computers then run `gps.locate()` and broadcast their position.

4. **Identities:** On each pocket computer, `label set <username>` where `<username>` is a registered bank account (e.g. `label set alice`). The door allow-list and shop presence checks use these usernames.

5. **Boot the bank server first**, then ATMs (they look up `bank`), then the shop turtle (hosts `shop`), then the monitor and door.

## How it works

- **Accounts:** `accounts[username] = { pin, items={credits=0, ...}, created }`. Persisted to `accounts.txt` on the server.
- **ATM:** username + PIN. Deposit/withdraw any specifyable item name (e.g. `minecraft:diamond`, `credits`). Credits are the shop currency.
- **Shop:** a customer whose pocket computer recently reported a position within `RADIUS` of `SHOP_POS` touches an item on the monitor. The monitor debits `credits` (pin-less, trusted shop) and tells the turtle to dispense. The turtle pulls the item from the chest **behind** it and drops it **in front** (into a chest or onto the ground).
- **Door:** while any username in `ALLOWED` has a fresh GPS fix within `RADIUS` of `TARGET_POS`, redstone is set on `OUTPUT_SIDE` (automatic door). Turns off when no holder is nearby.

## Security note

`balance_nopin` and `purchase` are pin-less and intended only for trusted in-base computers (shop monitor, door). Physical presence via GPS is the authenticator. Do not expose these to untrusted computers.
