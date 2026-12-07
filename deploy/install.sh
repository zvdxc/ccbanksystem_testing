#!/usr/bin/env bash
# ccbanksystem installer
#
# Downloads a ComputerCraft banking-system role's startup.lua from GitHub raw.
#
# Usage (run on each ComputerCraft host via wget):
#   wget -qO- https://raw.githubusercontent.com/zvdxc/ccbanksystem_testing/main/deploy/install.sh | bash -s <role> [target_dir]
#
# Roles: bank_server atm shop_monitor shop_turtle door pocket_client
#
# If <role> is omitted, all roles are downloaded into ./deploy/<role>/startup.lua
# If <role> is given, that role's startup.lua is written to <target_dir>/startup.lua (default ./)
set -euo pipefail

RAW_BASE="https://raw.githubusercontent.com/zvdxc/ccbanksystem_testing/main"
ROLES="bank_server atm shop_monitor shop_turtle door pocket_client"

has_role() {
  for r in $ROLES; do [ "$r" = "$1" ] && return 0; done
  return 1
}

download_role() {
  local role="$1" dest="$2"
  local url="${RAW_BASE}/deploy/${role}/startup.lua"
  echo "-> ${role}: ${url}"
  if ! command -v wget >/dev/null 2>&1; then
    echo "ERROR: wget is required but not installed." >&2
    return 1
  fi
  mkdir -p "$dest"
  wget -q -O "${dest}/startup.lua" "$url" || {
    echo "ERROR: failed to download ${role}" >&2
    return 1
  }
  echo "   wrote ${dest}/startup.lua"
}

role="${1:-}"
target="${2:-.}"

if [ -z "$role" ]; then
  echo "ccbanksystem installer — downloading all roles into ./deploy/"
  for r in $ROLES; do
    download_role "$r" "deploy/${r}"
  done
  echo "Done. Copy deploy/<role>/startup.lua onto the matching CC computer."
  echo "Configure SHOP_POS/SHOP_ITEMS (shop_monitor) and TARGET_POS/RADIUS/ALLOWED/OUTPUT_SIDE (door) before first boot."
  exit 0
fi

if ! has_role "$role"; then
  echo "Unknown role: ${role}" >&2
  echo "Valid roles: $ROLES" >&2
  exit 1
fi

download_role "$role" "$target"
echo "Done. Place startup.lua on the CC computer for role: ${role}"
