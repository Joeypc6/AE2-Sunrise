#!/bin/bash
# shellcheck disable=SC2086
# ExtendedAE in-game test suite; runs via tests/ingame.sh against a local singleplayer game only.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  exec "$(cd "$(dirname "$0")/../../.." && pwd)/tests/ingame.sh" "$0"
fi
. "$KIT_ROOT/tests/ae2/lib.sh"

# X Y Z SIDE=part ...: a cable bus holding a fluix glass cable and those parts (sides 0 down, 1 up, 2 north, 3 south, 4 west, 5 east).
eae_bus_cell(){
  local at="$1 $2 $3" nbt='cable:"ae2:fluix_glass_cable"' p; shift 3
  for p in "$@"; do nbt="$nbt,p${p%%=*}:{id:\"${p#*=}\"}"; done
  cmd "setblock $at minecraft:air"; cmd "setblock $at ae2:cable_bus{$nbt}"
}
# X Y Z: the item total of a container.
eae_count(){ c container "$@" | python3 -c 'import json, sys; print(sum(s["count"] for s in json.load(sys.stdin).get("slots", []) if s))'; }
# X Y Z SLOT: "item xcount" of one container slot, or "empty".
eae_slot(){
  c container "$1" "$2" "$3" | python3 -c '
import json, sys
slots = json.load(sys.stdin).get("slots", [])
n = int(sys.argv[1])
s = slots[n] if n < len(slots) else None
print("%s x%d" % (s["item"], s["count"]) if s else "empty")' "$4"
}
eae_slots(){ c container "$@" | python3 -c 'import json, sys; print(len(json.load(sys.stdin).get("slots", [])))'; }
# N: the open menu's container slot N (id 100000 + N) as "x y", the top-left of the widget the game drew.
eae_widget(){
  c ui | python3 -c '
import json, sys
for w in json.load(sys.stdin)["widgets"]:
    if w["id"] == "slot-%d" % (100000 + int(sys.argv[1])):
        print(int(w["bounds"][0]), int(w["bounds"][1]))' "$1"
}
# N: the item the open menu holds in container slot N, or "-".
eae_menu_item(){
  c menu | python3 -c '
import json, sys
n = 100000 + int(sys.argv[1])
print(next((s["stack"]["item"] for s in json.load(sys.stdin)["slots"] if s["slot"] == n and s["stack"]), "-"))' "$1"
}
# The top-left of the open menu's lowest container slot widget, which on an io bus is the first upgrade card slot.
eae_first_widget(){
  c ui | python3 -c '
import json, sys
ws = [w for w in json.load(sys.stdin)["widgets"] if w["id"].startswith("slot-") and int(w["id"][5:]) >= 100000]
w = min(ws, key=lambda w: int(w["id"][5:]), default=None)
print(int(w["bounds"][0]), int(w["bounds"][1])) if w else print()'
}
# Number of container slots (ids 100000 and up) in the open menu's widgets.
eae_menu_slots(){ c ui | python3 -c 'import json, sys; print(sum(1 for w in json.load(sys.stdin)["widgets"] if w["id"].startswith("slot-") and int(w["id"][5:]) >= 100000))'; }
# The open screen's title text.
eae_title(){ c screen | python3 -c 'import json, sys; print("".join(t["text"] for t in json.load(sys.stdin).get("title", [])))'; }
# X Y Z HOTBAR: opens the io bus screen of the cable bus's west part and sets config cell 0 to the item in hotbar slot HOTBAR.
eae_bus_config(){
  local x=$1 y=$2 z=$3 hotbar=$4 sx sy
  c tp "$((x + 1)).5" "$y" "$z.5" >/dev/null; w 5
  c look-at "$x.19" "$y.74" "$z.5" >/dev/null; w 3
  c interact "$x" "$y" "$z" >/dev/null; w 8
  read -r sx sy _ <<< "$(eae_first_widget)"
  [ -n "$sx" ] || { no "the bus screen at $x $y $z opened" "$(c screen | head -c 300)"; c close >/dev/null; return 1; }
  c click-slot "$hotbar" >/dev/null; w 2; c click-at "$((sx - 170))" "$((sy + 29))" >/dev/null; w 2; c click-slot "$hotbar" >/dev/null; w 3
  c close >/dev/null; w 3
}
# SHOT X0 Y0 X1 Y1: counts of near-white and missing-texture magenta pixels in a GUI-pixel box of the last screenshot, scaled to the image.
eae_pixels(){
  python3 - "$1" "$2" "$3" "$4" "$5" "$6" <<'PY'
import sys
from PIL import Image
path, gw, x0, y0, x1, y1 = sys.argv[1], float(sys.argv[2]), *map(float, sys.argv[3:7])
im = Image.open(path).convert("RGB")
k = im.width / gw
white = magenta = 0
for x in range(int(x0 * k), int(x1 * k)):
    for y in range(int(y0 * k), int(y1 * k)):
        r, g, b = im.getpixel((x, y))
        white += r > 235 and g > 235 and b > 235
        magenta += r > 200 and g < 60 and b > 200
print(white, magenta)
PY
}
eae_gui_width(){ c ui | python3 -c 'import json, sys; print(json.load(sys.stdin)["gui_size"][0])'; }

section "extendedae: ME network fixture"
pad 20 -4 36 14 100
c tp 28 101 8 >/dev/null; w 20
me_network 24 100 0
me_online "extendedae fixture controller is online" $ME_CONTROLLER
me_online "extendedae fixture drive is online" $ME_DRIVE

section "extendedae: slice 1 extended pattern provider joins the network and holds 36 patterns"
cmd "setblock $ME_PORT extendedae:ex_pattern_provider"
cmd "setblock 26 100 3 ae2:1k_crafting_storage"
w 20
me_online "the extended pattern provider is online at ME_PORT" $ME_PORT
me_online "the crafting storage beside it is online" 26 100 3
same "the provider container has 36 pattern slots and 9 return slots" "$(eae_slots $ME_PORT)" 45
put_pattern "$ME_PORT" 35 "1*minecraft:oak_log" "4*minecraft:oak_planks"
put_pattern "$ME_PORT" 20 "1*minecraft:birch_log" "4*minecraft:birch_planks"
w 10
PROVIDER_DATA=$(ae2say data get block $ME_PORT)
check "slot 35, the last of 36, holds the oak pattern" "$PROVIDER_DATA" 'Slot: 35b, id: "ae2:processing_pattern"'
check "slot 20 holds the birch pattern" "$PROVIDER_DATA" 'Slot: 20b, id: "ae2:processing_pattern"'
oak_plan(){ plan_begin 25 100 3 minecraft:oak_planks 4 >/dev/null; plan_wait 25 100 3 200; }
birch_plan(){ plan_begin 25 100 3 minecraft:birch_planks 4 >/dev/null; plan_wait 25 100 3 200; }
eventually "slot 35's pattern is scanned: the plan for 4 planks misses the oak log" 10 10 "missing=minecraft:oak_log" oak_plan
eventually "slot 20's pattern is scanned: the plan for 4 birch planks misses the birch log" 10 10 "missing=minecraft:birch_log" birch_plan
cmd "setblock 25 101 3 minecraft:chest"
me_insert minecraft:oak_log 4 || no "4 oak logs went into storage" "$(me_iface_items)"
eventually "with a log in storage the plan for 4 planks is complete" 10 10 "simulation=0 used=minecraft:oak_log|0|0|:1" oak_plan
check "the job starts on the one-block CPU" "$(ae2say ae2debug plan 25 100 3 start)" "^started "
eventually "the chest receives the oak log pushed from slot 35's pattern" 20 10 "^minecraft:oak_log x1$" eae_slot 25 101 3 0
cmd "item replace block $ME_PORT container.36 with minecraft:oak_planks 4"
eventually "return slot 36 empties into the network" 20 10 "^empty$" eae_slot $ME_PORT 36
same "the network holds the 4 returned planks" "$(me_count minecraft:oak_planks)" 4
me_insert minecraft:birch_log 1 || no "a birch log went into storage" "$(me_iface_items)"
eventually "the plan for 4 birch planks is complete" 10 10 "simulation=0" birch_plan
check "the first job ended: the one-block CPU takes a second job" "$(ae2say ae2debug plan 25 100 3 start)" "^started "
eventually "slot 20's pattern pushes the birch log to the chest" 20 10 "minecraft:birch_log x1" eae_slot 25 101 3 1
cmd "item replace block $ME_PORT container.36 with minecraft:birch_planks 4"
eventually "the second job's return slot empties" 20 10 "^empty$" eae_slot $ME_PORT 36
same "the network holds the 4 birch planks" "$(me_count minecraft:birch_planks)" 4

section "extendedae: slice 1 extended pattern provider screen"
cmd "gamemode creative"
face 25 100 3 3
c interact 25 100 3 >/dev/null; w 10
check "the provider screen is the extended pattern provider's" "$(eae_title)" "Extended Pattern Provider"
same "the provider menu has 45 container slots" "$(eae_menu_slots)" 45
read -r x0 y0 _ <<< "$(eae_widget 0)"
read -r x35 y35 _ <<< "$(eae_widget 35)"
read -r x44 y44 _ <<< "$(eae_widget 44)"
same "pattern slot 35 is 8 columns and 3 rows from slot 0" "$((x35 - x0)) $((y35 - y0))" "144 54"
same "return slot 44 is 8 columns and 85 pixels below slot 0" "$((x44 - x0)) $((y44 - y0))" "144 85"
shot ex-pattern-provider
c close >/dev/null; w 3

section "extendedae: slice 1 extended interface joins the network and stocks 36 slots"
cmd "setblock 24 100 3 extendedae:ex_interface"
w 20
me_online "the extended interface is online beside the provider" 24 100 3
cmd "item replace entity @s hotbar.7 with minecraft:cobblestone 64"
cmd "item replace entity @s hotbar.6 with minecraft:dirt 64"
w 3
face 24 100 3 3
c interact 24 100 3 >/dev/null; w 10
check "the interface screen is the extended interface's" "$(eae_title)" "Extended Interface"
same "the interface menu has 36 storage slots and one upgrade slot" "$(eae_menu_slots)" 37
read -r SX SY _ <<< "$(eae_widget 0)"
OX=$((SX - 8)); OY=$((SY - 71))
PAGE_BTN_X=$((OX - 10)); PAGE_BTN_Y=$((OY + 36))
c click-slot 7 >/dev/null; w 2; c click-at "$((SX + 8))" "$((SY - 10))" >/dev/null; w 2; c click-slot 7 >/dev/null; w 3
same "on page 1 slot 0 is drawn at its storage cell" "$(eae_widget 0 | cut -d' ' -f1-2)" "$SX $SY"
same "on page 1 slot 35 is off screen" "$(eae_widget 35 | cut -d' ' -f1)" "-9821"
c click-at "$PAGE_BTN_X" "$PAGE_BTN_Y" >/dev/null; w 5
same "page 2 puts storage slot 18 where slot 0 was" "$(eae_widget 18 | cut -d' ' -f1-2)" "$SX $SY"
same "page 2 puts storage slot 35 in the last cell" "$(eae_widget 35 | cut -d' ' -f1-2)" "$((SX + 144)) $((SY + 60))"
same "page 2 moves storage slot 0 off screen" "$(eae_widget 0 | cut -d' ' -f1)" "-9821"
read -r X35 Y35 _ <<< "$(eae_widget 35)"
c click-slot 6 >/dev/null; w 2; c click-at "$((X35 + 8))" "$((Y35 - 10))" >/dev/null; w 2; c click-slot 6 >/dev/null; w 3
c click-at "$((OX + 300))" "$((OY + 230))" >/dev/null; w 3
IFACE_GHOSTS=$(ae2say data get block 24 100 3)
check "config cell 0 holds cobblestone" "$IFACE_GHOSTS" 'ghosts: "minecraft:cobblestone|0|0| 64;'
check "config cell 35 holds dirt" "$IFACE_GHOSTS" ';minecraft:dirt|0|0| 64"'
c close >/dev/null; w 3
me_insert minecraft:cobblestone 64 || no "64 cobblestone went into storage" "$(me_iface_items)"
me_insert minecraft:dirt 64 || no "64 dirt went into storage" "$(me_iface_items)"
w 40
eventually "storage slot 0 stocks 64 cobblestone" 10 10 "^minecraft:cobblestone x64$" eae_slot 24 100 3 0
eventually "storage slot 35 stocks 64 dirt" 10 10 "^minecraft:dirt x64$" eae_slot 24 100 3 35
same "the interface container has 36 storage slots and the card slot" "$(eae_slots 24 100 3)" 37
face 24 100 3 3
c interact 24 100 3 >/dev/null; w 10
c click-at "$PAGE_BTN_X" "$PAGE_BTN_Y" >/dev/null; w 5
c click-at "$((OX + 300))" "$((OY + 230))" >/dev/null; w 3
same "the open menu holds the dirt in storage slot 35" "$(eae_menu_item 35)" "minecraft:dirt"
shot ex-interface-page2
GUI_W=$(eae_gui_width)
read -r WHITE MAGENTA <<< "$(eae_pixels "$EVIDENCE_STEM-ex-interface-page2.png" "$GUI_W" "$((OX - 18))" "$((OY + 28))" "$((OX - 2))" "$((OY + 44))")"
echo "  page button box: $WHITE white pixels, $MAGENTA magenta"
if [ "$WHITE" -gt 20 ] && [ "$MAGENTA" -eq 0 ]; then ok "the previous-page button draws its icon"; else no "the previous-page button draws its icon" "white=$WHITE magenta=$MAGENTA"; fi
read -r WHITE MAGENTA <<< "$(eae_pixels "$EVIDENCE_STEM-ex-interface-page2.png" "$GUI_W" "$OX" "$OY" "$((OX + 176))" "$((OY + 251))")"
same "the interface screen draws no missing-texture pixels" "$MAGENTA" 0
c click-at "$PAGE_BTN_X" "$PAGE_BTN_Y" >/dev/null; w 5
same "turning back puts storage slot 0 on screen again" "$(eae_widget 0 | cut -d' ' -f1-2)" "$SX $SY"
same "turning back hides storage slot 35 again" "$(eae_widget 35 | cut -d' ' -f1)" "-9821"
shot ex-interface-page1
c close >/dev/null; w 3
cmd "item replace block 24 100 3 container.0 with minecraft:air"
cmd "setblock 24 99 3 minecraft:hopper"
eventually "a hopper under the interface pulls dirt from slot 35" 20 10 "minecraft:dirt x" eae_slot 24 99 3 0
cmd "setblock 24 99 3 minecraft:stone"

section "extendedae: slice 1 extended buses attach, join the network and move 8x the AE2 rate"
for x in 26 27 28 29 30; do cmd "setblock $x 100 4 ae2:fluix_glass_cable"; done
for z in 5 7 8 10 11; do cmd "setblock 30 100 $z ae2:fluix_glass_cable"; done
eae_bus_cell 30 100 3 "4=extendedae:ex_export_bus_part"
eae_bus_cell 30 100 6 "4=ae2:export_bus"
eae_bus_cell 30 100 9 "4=extendedae:ex_import_bus_part"
eae_bus_cell 30 100 12 "4=ae2:import_bus"
cmd "setblock 29 100 3 minecraft:chest"
cmd "setblock 29 100 6 minecraft:chest"
cmd "setblock 29 100 9 minecraft:chest"
cmd "setblock 29 100 12 minecraft:chest"
w 30
me_online "the extended export bus is on the network" 30 100 3 4
me_online "the AE2 export bus is on the network" 30 100 6 4
me_online "the extended import bus is on the network" 30 100 9 4
me_online "the AE2 import bus is on the network" 30 100 12 4
check "the extended export bus is the cable bus's west part" "$(ae2say data get block 30 100 3)" 'id: "extendedae:ex_export_bus_part"'
check "the extended import bus is the cable bus's west part" "$(ae2say data get block 30 100 9)" 'id: "extendedae:ex_import_bus_part"'
cmd "item replace entity @s hotbar.7 with minecraft:cobblestone 64"
eae_bus_config 30 100 3 7
eae_bus_config 30 100 6 7
check "the extended export bus is set to cobblestone" "$(ae2say data get block 30 100 3)" 'ghosts: "minecraft:cobblestone|0|0| 1;'
check "the AE2 export bus is set to cobblestone" "$(ae2say data get block 30 100 6)" 'ghosts: "minecraft:cobblestone|0|0| 1;'
for _ in 1 2 3 4 5 6 7 8; do me_insert minecraft:cobblestone 512 || no "512 cobblestone went into storage" "$(me_iface_items)"; done
w 40
EX0=$(eae_count 29 100 3); AE0=$(eae_count 29 100 6)
w 400
EX1=$(eae_count 29 100 3); AE1=$(eae_count 29 100 6)
EX_OUT=$((EX1 - EX0)); AE_OUT=$((AE1 - AE0))
echo "  export over 400 ticks: extended $EX_OUT, AE2 $AE_OUT"
same "the AE2 export bus moves items" "$([ "$AE_OUT" -gt 0 ] && echo yes || echo no)" yes
same "the extended export bus moves 6 to 10 times the AE2 export bus" "$(python3 -c 'import sys; e, a = map(float, sys.argv[1:]); print("yes" if a > 0 and 6 <= e / a <= 10 else "no")' "$EX_OUT" "$AE_OUT")" yes
FULL=$(python3 -c 'print(",".join("{Slot:%db,id:\"minecraft:cobblestone\",count:64}" % i for i in range(27)))')
cmd "data merge block 29 100 9 {Items:[$FULL]}"
cmd "data merge block 29 100 12 {Items:[$FULL]}"
w 40
EXI0=$(eae_count 29 100 9); AEI0=$(eae_count 29 100 12)
w 400
EXI1=$(eae_count 29 100 9); AEI1=$(eae_count 29 100 12)
EX_IN=$((EXI0 - EXI1)); AE_IN=$((AEI0 - AEI1))
echo "  import over 400 ticks: extended $EX_IN, AE2 $AE_IN"
same "the AE2 import bus moves items" "$([ "$AE_IN" -gt 0 ] && echo yes || echo no)" yes
same "the extended import bus moves 6 to 10 times the AE2 import bus" "$(python3 -c 'import sys; e, a = map(float, sys.argv[1:]); print("yes" if a > 0 and 6 <= e / a <= 10 else "no")' "$EX_IN" "$AE_IN")" yes
cmd "item replace entity @s hotbar.6 with minecraft:air"; cmd "item replace entity @s hotbar.7 with minecraft:air"

section "extendedae: slice 1 extended block state persists across kit_relaunch"
kit_relaunch
c tp 28 101 8 >/dev/null; w 100
PROVIDER_DATA=$(ae2say data get block $ME_PORT)
check "after the restart the provider still lists the pattern in slot 35" "$PROVIDER_DATA" 'Slot: 35b, id: "ae2:processing_pattern"'
check "after the restart the provider still lists the pattern in slot 20" "$PROVIDER_DATA" 'Slot: 20b, id: "ae2:processing_pattern"'
check "after the restart the provider is still the extended block" "$PROVIDER_DATA" 'id: "ae2:ex_pattern_provider"'
IFACE_GHOSTS=$(ae2say data get block 24 100 3)
check "after the restart interface config cell 35 still shows dirt" "$IFACE_GHOSTS" ';minecraft:dirt|0|0| 64"'
check "after the restart interface config cell 0 still shows cobblestone" "$IFACE_GHOSTS" 'ghosts: "minecraft:cobblestone|0|0| 64;'
check "after the restart the extended export bus id is unchanged" "$(ae2say data get block 30 100 3)" 'id: "extendedae:ex_export_bus_part"'
check "after the restart the AE2 export bus id is unchanged" "$(ae2say data get block 30 100 6)" 'id: "ae2:export_bus"'
check "after the restart the extended import bus id is unchanged" "$(ae2say data get block 30 100 9)" 'id: "extendedae:ex_import_bus_part"'
check "after the restart the AE2 import bus id is unchanged" "$(ae2say data get block 30 100 12)" 'id: "ae2:import_bus"'
check "after the restart the extended export bus keeps its cobblestone filter" "$(ae2say data get block 30 100 3)" 'ghosts: "minecraft:cobblestone|0|0| 1;'
me_online "after the restart the provider is back on the network" $ME_PORT
me_online "after the restart the extended interface is back on the network" 24 100 3
me_online "after the restart the extended export bus is back on the network" 30 100 3 4

section "extendedae: slice 2 (infinity cells and pattern access)"
skip "slice 2: extendedae:infinity_cell (water and cobblestone records as NBT) supplies unlimited stock to the network"
skip "slice 2: extendedae:ex_pattern_access_part lists and edits grid pattern providers"

section "extendedae: slice 3 (remaining 1.20.1-forge features)"
skip "slice 3: remaining 1.20.1-forge features, one check each as PARITY.md lists them"
