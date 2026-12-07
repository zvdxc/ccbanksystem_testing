# ccbanksystem

ComputerCraft banking system: server, ATMs, monitor+turtle shops, and GPS automatic doors.

## Contents
- `deploy/<role>/startup.lua` — per-computer programs (bank_server, atm, shop_monitor, shop_turtle, door, pocket_client)
- `INSTALL.md` — deployment, GPS setup, configuration, and how it works

## Quick start
1. Copy `deploy/<role>/startup.lua` to `startup.lua` on the matching ComputerCraft computer.
2. Configure `SHOP_POS`/`SHOP_ITEMS` (shop monitor) and `TARGET_POS`/`RADIUS`/`ALLOWED`/`OUTPUT_SIDE` (door).
3. Place 4+ GPS hosts (`gps host <x> <y> <z>`) and label pocket computers `label set <username>`.
4. Boot the bank server first, then the rest. Register accounts at an ATM.

See `INSTALL.md` for full details.
