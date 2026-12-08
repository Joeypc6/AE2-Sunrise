#!/bin/bash
# ME Requester slice 1 in-game test driver; run via tests/ingame.sh against local singleplayer only.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  exec "$(cd "$(dirname "$0")/../../../../.." && pwd)/tests/ingame.sh" "$0"
fi

# Helper: compute screen-space (x, y) for a widget offset inside the 195x212 requester GUI.
req_xy(){
  local dx=$1 dy=$2
  c ui | python3 -c '
import json, sys
dx, dy = float(sys.argv[1]), float(sys.argv[2])
data = json.load(sys.stdin)
sw, sh = data.get("gui_size", [427.0, 240.0])
gui_x = (sw - 195.0) / 2.0
gui_y = (sh - 212.0) / 2.0
print(int(gui_x + dx), int(gui_y + dy))
' "$dx" "$dy"
}

# Helper: configure a requester row (0-indexed) while the Requester screen is open.
# Usage: req_set_row ROW ITEM AMOUNT BATCH
req_set_row(){
  local row=$1 item=$2 amount=$3 batch=$4
  local row_y=$((19 + row * 19))
  local sx sy ax ay bx by subx suby
  read -r sx sy <<< "$(req_xy 33 $((row_y + 9)))"
  read -r ax ay <<< "$(req_xy 67 $((row_y + 9)))"
  read -r bx by <<< "$(req_xy 110 $((row_y + 9)))"
  read -r subx suby <<< "$(req_xy 138 $((row_y + 9)))"

  cmd "item replace entity @s hotbar.7 with $item 1"; w 3
  c click-slot 7 >/dev/null; w 2
  c click-at "$sx" "$sy" >/dev/null; w 3
  c click-slot 7 >/dev/null; w 2
  cmd "item replace entity @s hotbar.7 with minecraft:air"; w 2

  # Right-click amount field to focus and clear, then type new amount
  c click-at "$ax" "$ay" right >/dev/null; w 2
  c type "$amount" >/dev/null; w 2

  # Right-click batch field to focus and clear, then type new batch
  c click-at "$bx" "$by" right >/dev/null; w 2
  c type "$batch" >/dev/null; w 2

  # Click submit button
  c click-at "$subx" "$suby" >/dev/null; w 5
}

section "merequester: slice 1 ME network + autocrafting fixture"
pad 20 -4 36 12 100
c tp 28 101 8 >/dev/null; w 20
me_network 24 100 0
# shellcheck disable=SC2086
me_online "fixture controller is online" $ME_CONTROLLER
# shellcheck disable=SC2086
me_online "fixture drive is online" $ME_DRIVE

# Add Crafting CPU + Pattern Provider + Molecular Assembler
cmd "setblock 24 100 1 ae2:4k_crafting_storage"
cmd "setblock 26 100 1 ae2:pattern_provider"
cmd "setblock 27 100 1 ae2:molecular_assembler"
w 20
me_online "crafting CPU is online" 24 100 1
me_online "pattern provider is online" 26 100 1

# Encode oak_log -> oak_planks and birch_log -> birch_planks patterns into the Pattern Provider
cmd 'item replace block 26 100 1 container.0 with ae2:crafting_pattern[minecraft:custom_data={"ae2:pattern":{in:["1*minecraft:oak_log|0|0|"],out:["4*minecraft:oak_planks|0|0|"]}}] 1'
cmd 'item replace block 26 100 1 container.1 with ae2:crafting_pattern[minecraft:custom_data={"ae2:pattern":{in:["1*minecraft:birch_log|0|0|"],out:["4*minecraft:birch_planks|0|0|"]}}] 1'
w 10

# Insert raw oak_log into ME storage (no birch_log yet)
me_insert minecraft:oak_log 8
same "oak_log inserted into ME storage" "$(me_count minecraft:oak_log)" "8"

section "merequester: slice 1 requester block, grid join, channel, active state"
# Place requester facing south so north face connects to fluix cable at 25 100 2
# shellcheck disable=SC2086
cmd "setblock $ME_PORT merequester:requester[facing=south]"
w 20
# shellcheck disable=SC2086
me_online "requester joins ME network at ME_PORT" $ME_PORT
# shellcheck disable=SC2086
check "requester consumes 1 channel" "$(me_node $ME_PORT)" "channels=1"
# shellcheck disable=SC2086
check "requester starts with active=false" "$(c block $ME_PORT)" "active=false"
# shellcheck disable=SC2086
face $ME_PORT 3
shot requester-placed

# Disconnect cable -> offline; reconnect -> online
cmd "setblock 25 100 2 minecraft:air"
# shellcheck disable=SC2086
me_offline "requester goes offline when disconnected from cable" $ME_PORT
cmd "setblock 25 100 2 ae2:fluix_glass_cable"
# shellcheck disable=SC2086
me_online "requester comes back online when reconnected" $ME_PORT

section "merequester: slice 1 UI + autocrafting loop (threshold + batch)"
cmd "gamemode creative"
# shellcheck disable=SC2086
face $ME_PORT 2
# shellcheck disable=SC2086
c interact $ME_PORT >/dev/null; w 10
check "requester menu opens" "$(c ui)" '"screen":"container"'
shot requester-screen-empty

# Configure slot 0: minecraft:oak_planks, amount=16, batch=4
req_set_row 0 minecraft:oak_planks 16 4
w 10
shot requester-screen-configured
c close >/dev/null; w 5

# Wait for autocrafting to complete oak_planks >= 16
eventually "autocrafting reaches >= 16 oak_planks" 15 20 "^1[6-9]$\|^[2-9][0-9]$" me_count minecraft:oak_planks
# shellcheck disable=SC2086
eventually "requester returns to active=false (IDLE) after crafting" 10 10 "active=false" c block $ME_PORT

section "merequester: slice 1 missing ingredients -> retry on restock"
cmd "gamemode creative"
# shellcheck disable=SC2086
face $ME_PORT 2
# shellcheck disable=SC2086
c interact $ME_PORT >/dev/null; w 10
req_set_row 1 minecraft:birch_planks 4 4
w 30
shot requester-screen-missing
c close >/dev/null; w 5

# Slot 1 should be MISSING -> blockstate active=true
# shellcheck disable=SC2086
eventually "requester enters active=true on MISSING ingredients" 10 10 "active=true" c block $ME_PORT

# Now supply birch_log and verify requester retries and completes
me_insert minecraft:birch_log 2
eventually "requester retries and crafts >= 4 birch_planks" 15 20 "^[4-9]$\|^[1-9][0-9]$" me_count minecraft:birch_planks
# shellcheck disable=SC2086
eventually "requester returns to active=false (IDLE) after birch_planks crafted" 10 10 "active=false" c block $ME_PORT

section "merequester: slice 1 persistence across kit_relaunch"
kit_relaunch
c tp 28 101 8 >/dev/null; w 20
# shellcheck disable=SC2086
me_online "requester online after kit_relaunch" $ME_PORT
cmd "gamemode creative"
# shellcheck disable=SC2086
face $ME_PORT 2
# shellcheck disable=SC2086
c interact $ME_PORT >/dev/null; w 10
shot requester-after-relaunch
c close >/dev/null; w 5

section "merequester: slice 1 block break cleanup"
# shellcheck disable=SC2086
cmd "setblock $ME_PORT minecraft:air"
# shellcheck disable=SC2086
me_offline "requester node removed after break" $ME_PORT
