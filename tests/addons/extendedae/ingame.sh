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
# N: the drive's cell N look string, as `data get` shows it ("1k_item_cell:1", "extendedae:block/drive/infinity_cell:2").
eae_cell_look(){ ae2say data get block $ME_DRIVE | python3 -c 'import re, sys; m = re.search(r"cells: \[([^\]]*)\]", sys.stdin.read()); print([s.strip().strip("\"") for s in m.group(1).split(",")][int(sys.argv[1])])' "$1"; }
# ITEM: how many the player carries.
eae_have(){ c inventory | python3 -c 'import json, sys; print(json.load(sys.stdin)["counts"].get(sys.argv[1], 0))' "$1"; }
# KIND: the open access terminal screen's "ox oy rows", worked out from the first inventory slot (ex: 209 wide, inventory at 22; ae2: 195 wide, inventory at 8).
eae_pat_geom(){
  c ui | python3 -c '
import json, sys
d = json.load(sys.stdin)
W, H = d["gui_size"]
kind = sys.argv[1]
w9 = next((w for w in d["widgets"] if w["id"] == "slot-9"), None)
if not w9:
    sys.exit()
x9, y9 = w9["bounds"][:2]
for rows in range(2, 40):
    h = 148 + 18 * rows if kind == "ex" else 114 + 18 * rows
    oy = int((H - h) / 2)
    y = oy + h - 82 if kind == "ex" else oy + 32 + 18 * rows
    if int(y) == int(y9):
        print(int(x9 - (22 if kind == "ex" else 8)), oy, rows)
        break' "$1"
}
# SHOT GUIW X Y: "green", "dim" or "plain" for the 16x16 slot at GUI point X Y by its four corner pixels, then the count of pixels unlike them ("ink": an item is drawn).
eae_slot_look(){
  python3 - "$@" <<'PY'
import sys
from PIL import Image
path, gw, x, y = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4])
im = Image.open(path).convert("RGB")
k = im.width / gw
def px(dx, dy): return im.getpixel((int((x + dx + 0.5) * k), int((y + dy + 0.5) * k)))
corners = [px(0, 0), px(15, 0), px(0, 15), px(15, 15)]
r, g, b = (sum(c[i] for c in corners) / 4 for i in range(3))
look = "green" if g - r > 40 and g - b > 40 else "dim" if r < 110 and abs(r - g) < 12 else "plain"
ink = sum(1 for ix in range(2, 14) for iy in range(2, 14) if sum(abs(px(ix, iy)[i] - (r, g, b)[i]) for i in range(3)) > 90)
print(look, ink)
PY
}
# SHOT: the count of pure red pixels in the whole frame.
eae_red(){ python3 - "$1" <<'PY'
import sys
from PIL import Image
print(sum(1 for r, g, b in Image.open(sys.argv[1]).convert("RGB").getdata() if r > 200 and g < 40 and b < 40))
PY
}
# SHOT GUIW X0 Y0 X1 Y1: a short hash of a GUI-pixel box of a screenshot.
eae_crop_hash(){ python3 - "$@" <<'PY'
import hashlib, sys
from PIL import Image
path, gw, x0, y0, x1, y1 = sys.argv[1], float(sys.argv[2]), *map(float, sys.argv[3:7])
im = Image.open(path).convert("RGB")
k = im.width / gw
print(hashlib.md5(im.crop((int(x0 * k), int(y0 * k), int(x1 * k), int(y1 * k))).tobytes()).hexdigest()[:10])
PY
}
# X Y Z: teleports the player to the point, retrying until the game's own state reports its block (a tp can be dropped while a screen closes).
eae_stand(){
  local i bp want="$(python3 -c 'import math, sys; print([math.floor(float(sys.argv[1])), math.floor(float(sys.argv[3]))])' "$@")"
  for i in 1 2 3 4 5; do
    c release >/dev/null; cmd "tp @s $1 $2 $3"; w 6
    bp=$(c state | python3 -c 'import json, sys; p = json.load(sys.stdin)["player"]["block_pos"]; print([p[0], p[2]])')
    [ "$bp" = "$want" ] && return 0
  done
  echo "  eae_stand: wanted $want, the player is at $bp"; return 1
}
# X Y Z: stands on top of a cable bus and opens the part on its up side.
eae_open_up(){ eae_stand "$1.5" 101 "$3.5"; c look-at "$1.5" 100.97 "$3.5" >/dev/null; w 3; c interact "$1" "$2" "$3" >/dev/null; w 15; }
# SIDE X Y Z: faces a cable bus from 3 blocks west (WEST of x, on the pad) at the part's plate on the west side, and sneak-uses the held item.
eae_sneak_west(){ eae_stand "$(($1 - 2)).5" 100 "$3.5"; c look-at "$1.1" 100.5 "$3.5" >/dev/null; w 3; c interact "$1" "$2" "$3" --sneak >/dev/null; w 8; }
# X Y Z: stands on top of a cable bus and sneak-uses the held item on the up side.
eae_sneak_up(){ eae_stand "$1.5" 101 "$3.5"; c look-at "$1.5" 100.97 "$3.5" >/dev/null; w 3; c interact "$1" "$2" "$3" --sneak >/dev/null; w 8; }
# N: the line of an access terminal's rows the provider's slot row at offset N shows on, scrolled to the bottom, with ROWS lines: after one header line.
eae_line(){ if [ "$2" -ge 5 ]; then echo $((1 + $1 / 9)); else echo $(($2 - 1 - (27 - $1) / 9)); fi; }
# X Y Z: stands 2 blocks north of a block and faces it.
eae_from_north(){ eae_stand "$1.5" "$2" "$(($3 - 2)).5"; c look-at block "$1" "$2" "$3" >/dev/null; w 3; }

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

section "extendedae: slice 2 infinity cells (water and cobblestone records) in the drive"
cmd "gamemode creative"
c tp 28 101 8 >/dev/null; w 5
cmd "item replace block $ME_DRIVE container.0 with ae2:item_storage_cell_1k"
cmd "setblock 29 100 3 minecraft:air"; cmd "setblock 29 100 3 minecraft:chest"
w 20
me_insert minecraft:cobblestone 64 || no "64 cobblestone went into storage" "$(me_iface_items)"
c save >/dev/null; w 20
same "control: with no infinity cell the 1k cell takes the cobblestone (its look turns to not empty)" "$(eae_cell_look 0)" "1k_item_cell:2"
cmd "item replace block $ME_DRIVE container.0 with ae2:item_storage_cell_1k"
cmd "item replace block $ME_DRIVE container.1 with extendedae:infinity_cell[minecraft:custom_data={record:\"minecraft:cobblestone|0|0|\"}]"
cmd "item replace block $ME_DRIVE container.2 with extendedae:infinity_cell"
w 30
same "the fresh 1k cell is empty" "$(eae_cell_look 0)" "1k_item_cell:1"
same "the cobblestone infinity cell draws the addon's drive sprite" "$(eae_cell_look 1)" "extendedae:block/drive/infinity_cell:2"
same "the water infinity cell (no record) draws the addon's drive sprite" "$(eae_cell_look 2)" "extendedae:block/drive/infinity_cell:2"
DRIVE_DATA=$(ae2say data get block $ME_DRIVE)
check "the cobblestone cell keeps its record on the stack" "$DRIVE_DATA" 'record: "minecraft:cobblestone|0|0|"'
same "the network lists the cobblestone the cell holds (a full stack read)" "$(me_count minecraft:cobblestone)" 64
me_insert minecraft:cobblestone 64 || no "64 more cobblestone went into storage" "$(me_iface_items)"
c save >/dev/null; w 20
same "the insert voided into the infinity cell: the 1k cell stays empty" "$(eae_cell_look 0)" "1k_item_cell:1"
CHEST0=$(eae_count 29 100 3); w 200; CHEST1=$(eae_count 29 100 3)
echo "  the export bus chest held $CHEST0, then $CHEST1 cobblestone after 200 ticks"
same "the export bus keeps pulling cobblestone out of the infinity cell (64+ in the chest, and growing)" "$([ "$CHEST1" -ge 64 ] && [ "$CHEST1" -gt "$CHEST0" ] && echo yes || echo no)" yes
same "the network still has a full stack of cobblestone after the exports" "$(me_count minecraft:cobblestone)" 64
eae_from_north 26 100 0
shot eae2-drive
GUI_W=$(eae_gui_width)
read -r WHITE MAGENTA <<< "$(eae_pixels "$EVIDENCE_STEM-eae2-drive.png" "$GUI_W" 232 120 298 178)"
same "the drive front draws no missing-texture pixels" "$MAGENTA" 0
eae_from_north 25 100 0
c interact 25 100 0 >/dev/null; w 15
shot eae2-netstat-with
USE_WITH=$(eae_crop_hash "$EVIDENCE_STEM-eae2-netstat-with.png" "$GUI_W" 175 190 340 220)
c close >/dev/null; w 3
cmd "item replace block $ME_DRIVE container.1 with minecraft:air"
cmd "item replace block $ME_DRIVE container.2 with minecraft:air"
w 60
eae_from_north 25 100 0
c interact 25 100 0 >/dev/null; w 15
shot eae2-netstat-without
USE_WITHOUT=$(eae_crop_hash "$EVIDENCE_STEM-eae2-netstat-without.png" "$GUI_W" 175 190 340 220)
c close >/dev/null; w 3
echo "  usage row hashes: with $USE_WITH, without $USE_WITHOUT"
if [ "$USE_WITH" != "$USE_WITHOUT" ]; then ok "the network status usage row changes when the two infinity cells (8 AE/t each) leave"; else no "the network status usage row changes when the two infinity cells leave" "$USE_WITH"; fi
cmd "item replace block $ME_DRIVE container.1 with extendedae:infinity_cell[minecraft:custom_data={record:\"minecraft:cobblestone|0|0|\"}]"
cmd "item replace block $ME_DRIVE container.2 with extendedae:infinity_cell"
w 20

section "extendedae: slice 2 extended pattern access terminal on a cable bus"
eae_bus_cell 26 100 2 "1=extendedae:ex_pattern_access_part"
eae_bus_cell 27 100 2 "1=ae2:pattern_access_terminal"
cmd "setblock 27 100 3 minecraft:air"
w 30
me_online "the ex pattern access terminal part is on the network" 26 100 2 1
me_online "the AE2 pattern access terminal part is on the network" 27 100 2 1
check "the cable bus holds the ex terminal part" "$(ae2say data get block 26 100 2)" 'id: "extendedae:ex_pattern_access_part"'
eae_open_up 26 100 2
same "the cable bus opens a container screen" "$(c screen | python3 -c 'import json, sys; print(json.load(sys.stdin)["screen"])')" container
read -r OX OY ROWS <<< "$(eae_pat_geom ex)"
echo "  ex screen origin $OX $OY, $ROWS lines"
if [ -n "$OX" ]; then ok "the ex terminal screen is 209 wide (inventory slots at left 22, solved from the widgets)"; else no "the ex terminal screen is 209 wide" "$(c ui | head -c 300)"; fi
GUI_W=$(eae_gui_width)
# Scroll the rows to the bottom (5 steps is more than any listing here needs) or top.
eae_pat_scroll(){ local i; for i in 1 2 3 4 5; do c scroll-at "$((OX + 100))" "$((OY + 90))" "$1" >/dev/null; done; w 2; }
# LINE COL: the GUI point of a slot of the open ex terminal.
eae_ex_slot(){ echo "$((OX + 22 + 18 * $2)) $((OY + 52 + 18 * $1))"; }
# SHOT LINE COL: "look ink" of that ex terminal slot.
eae_ex_look(){ eae_slot_look "$1" "$GUI_W" $(eae_ex_slot "$2" "$3"); }
eae_pat_scroll -1
L20=$(eae_line 18 "$ROWS"); L35=$(eae_line 27 "$ROWS")
shot eae2-ex-terminal
read -r _ INK20 <<< "$(eae_ex_look "$EVIDENCE_STEM-eae2-ex-terminal.png" "$L20" 2)"
read -r _ INK35 <<< "$(eae_ex_look "$EVIDENCE_STEM-eae2-ex-terminal.png" "$L35" 8)"
read -r _ INK0 <<< "$(eae_ex_look "$EVIDENCE_STEM-eae2-ex-terminal.png" "$L35" 0)"
if [ "$INK20" -gt 40 ] && [ "$INK35" -gt 40 ] && [ "$INK0" -lt 5 ]; then ok "the provider's 4 slot rows are listed: slot 20 (row 3) and slot 35 (row 4, last column) draw patterns, an empty slot does not"; else no "slot 20 and 35 patterns are drawn on the 36-slot provider's rows" "ink20=$INK20 ink35=$INK35 ink0=$INK0 rows=$ROWS"; fi
OUTBOX="$((OX + 40)) $((OY + 30))"; INBOX="$((OX + 40)) $((OY + 43))"
eae_clear(){ c click-at $OUTBOX right >/dev/null; c click-at $INBOX right >/dev/null; w 3; }
# NAME EXPECT20 EXPECT35: the search's tints of slot 20 and slot 35 at the bottom of the list.
eae_tints(){
  local l20 l35
  eae_pat_scroll -1; shot "$1" >/dev/null
  l20=$(eae_ex_look "$EVIDENCE_STEM-$1.png" "$L20" 2 | cut -d' ' -f1); l35=$(eae_ex_look "$EVIDENCE_STEM-$1.png" "$L35" 8 | cut -d' ' -f1)
  same "$2" "$l20 $l35" "$3 $4"
}
eae_clear
c click-at $OUTBOX >/dev/null; c type oak >/dev/null; w 3
eae_tints eae2-search-oak "search_out 'oak': only the oak pattern's slot (35) is green, the birch one is dimmed" dim green
c click-at $INBOX >/dev/null; c type log >/dev/null; w 3
eae_tints eae2-search-oak-log "adding search_in 'log' keeps it" dim green
eae_clear
c click-at $INBOX >/dev/null; c type birch >/dev/null; w 3
eae_tints eae2-search-in-birch "search_in 'birch' alone: only the birch pattern's slot (20) is green" green dim
c click-at $OUTBOX >/dev/null; c type oak >/dev/null; w 3
eae_tints eae2-search-oak-birch "oak outputs with birch inputs match no pattern: nothing is drawn" plain plain
eae_clear
c click-at $OUTBOX >/dev/null; c type zzz >/dev/null; w 3
eae_tints eae2-search-zzz "search_out 'zzz' lists nothing" plain plain
eae_clear
eae_tints eae2-search-cleared "right-click clears both boxes and lists the provider again" plain plain
read -r _ INK35 <<< "$(eae_ex_look "$EVIDENCE_STEM-eae2-search-cleared.png" "$L35" 8)"
if [ "$INK35" -gt 40 ]; then ok "with the searches cleared slot 35's pattern is drawn again"; else no "with the searches cleared slot 35's pattern is drawn again" "ink=$INK35"; fi
S35=$(eae_ex_slot "$L35" 8)
c click-at $S35 >/dev/null; w 5
check "clicking slot 35 picks its pattern up (the cursor holds it)" "$(c menu)" '"carried":{[^}]*"item":"ae2:processing_pattern"'
nocheck "the provider's slot 35 is empty after the pickup" "$(ae2say data get block $ME_PORT)" 'Slot: 35b'
c click-at $S35 >/dev/null; w 5
check "clicking slot 35 again puts it back into the provider" "$(ae2say data get block $ME_PORT)" 'Slot: 35b, id: "ae2:processing_pattern"'
cmd "item replace entity @s hotbar.0 with ae2:processing_pattern 1"; w 3
c click-slot 0 >/dev/null; w 3
c click-at $(eae_ex_slot "$L35" 7) >/dev/null; w 5
check "an encoded pattern dropped on an empty slot of row 4 goes into the provider" "$(ae2say data get block $ME_PORT)" 'Slot: 34b'
cmd "item replace block $ME_PORT container.34 with minecraft:air"; cmd "item replace entity @s hotbar.0 with minecraft:air"; w 5
eae_pat_scroll 1
c click-at "$((OX + 12))" "$((OY + 52 + 18 + 8))" >/dev/null; w 3
check "the highlight button puts the position on the action bar" "$(c messages 3)" '"actionbar":"The pattern provider is now highlighted at: \[25, 100, 3\]'
c close >/dev/null; w 3
c look-at block $ME_PORT >/dev/null; w 2
RED=0
for i in 1 2 3 4 5 6; do shot eae2-highlight >/dev/null; r=$(eae_red "$EVIDENCE_STEM-eae2-highlight.png"); [ "$r" -gt "$RED" ] && RED=$r; w 6; done
echo "  most red pixels in a blinking frame: $RED"
if [ "$RED" -gt 500 ]; then ok "the highlight draws a red box around the provider in the world"; else no "the highlight draws a red box around the provider in the world" "red=$RED"; fi

section "extendedae: slice 2 AE2's access terminal lists all 36 slots (F-5 fix)"
eae_open_up 27 100 2
read -r AX AY AROWS <<< "$(eae_pat_geom ae2)"
echo "  ae2 screen origin $AX $AY, $AROWS lines"
if [ -n "$AX" ]; then ok "AE2's access terminal screen is open (195 wide, inventory at left 8)"; else no "AE2's access terminal screen is open" "$(c screen | head -c 300)"; fi
for _ in 1 2 3 4 5; do c scroll-at "$((AX + 90))" "$((AY + 90))" -1 >/dev/null; done; w 2
A20=$(eae_line 18 "$AROWS"); A35=$(eae_line 27 "$AROWS")
shot eae2-ae2-terminal
read -r _ INK20 <<< "$(eae_slot_look "$EVIDENCE_STEM-eae2-ae2-terminal.png" "$GUI_W" "$((AX + 8 + 18 * 2))" "$((AY + 18 + 18 * A20))")"
read -r _ INK35 <<< "$(eae_slot_look "$EVIDENCE_STEM-eae2-ae2-terminal.png" "$GUI_W" "$((AX + 8 + 18 * 8))" "$((AY + 18 + 18 * A35))")"
if [ "$INK20" -gt 40 ] && [ "$INK35" -gt 40 ]; then ok "AE2's terminal draws slot 20 and slot 35 of the 36-slot provider"; else no "AE2's terminal draws slot 20 and slot 35 of the 36-slot provider" "ink20=$INK20 ink35=$INK35"; fi
c click-at "$((AX + 8 + 18 * 8 + 8))" "$((AY + 18 + 18 * A35 + 8))" >/dev/null; w 5
nocheck "a click on AE2's slot 35 takes the pattern out of the provider" "$(ae2say data get block $ME_PORT)" 'Slot: 35b'
c click-at "$((AX + 8 + 18 * 8 + 8))" "$((AY + 18 + 18 * A35 + 8))" >/dev/null; w 5
check "and a second click puts it back" "$(ae2say data get block $ME_PORT)" 'Slot: 35b, id: "ae2:processing_pattern"'
c close >/dev/null; w 3

section "extendedae: slice 2 extended pattern access terminal as a flat block"
cmd "setblock 24 100 2 extendedae:ex_pattern_access_part[facing=west]"
w 40
me_online "the flat ex terminal joins the network" 24 100 2
c tp 22.5 101 2.5 >/dev/null; w 5
c look-at block 24 100 2 >/dev/null; w 3
c interact 24 100 2 >/dev/null; w 15
FLAT_SCREEN=$(c screen | python3 -c 'import json, sys; print(json.load(sys.stdin)["screen"])')
same "using the flat ex terminal opens its screen" "$FLAT_SCREEN" container
if [ "$FLAT_SCREEN" = container ]; then
  read -r FX FY FROWS <<< "$(eae_pat_geom ex)"
  if [ -n "$FX" ]; then ok "the flat ex terminal screen is the 209 wide ex screen"; else no "the flat ex terminal screen is the 209 wide ex screen" "$(c screen | head -c 200)"; fi
fi
c close >/dev/null; w 3
cmd "setblock 24 100 2 minecraft:air"

section "extendedae: slice 2 in-place upgrade items (survival, sneak-use)"
cmd "setblock 21 100 9 ae2:pattern_provider"
put_pattern "21 100 9" 3 "1*minecraft:oak_log" "4*minecraft:oak_planks"
cmd "data merge block 21 100 9 {blocking:1b,priority:7}"
cmd "setblock 20 100 12 ae2:interface"
cmd 'data merge block 20 100 12 {ghosts:"minecraft:cobblestone|0|0| 64;;;;;;;;"}'
eae_bus_cell 22 100 6 "4=ae2:export_bus"
cmd 'data merge block 22 100 6 {p4:{nbt:{ghosts:"minecraft:cobblestone|0|0| 1;;;;;;;;"}}}'
cmd 'data merge block 22 100 6 {Items:[{Slot:72b,id:"ae2:speed_card",count:1}]}'
eae_bus_cell 22 100 4 "4=ae2:import_bus"
eae_bus_cell 22 100 13 "1=ae2:pattern_access_terminal"
eae_bus_cell 22 100 2 "1=merequester:requester_terminal"
eae_bus_cell 22 100 0 "4=ae2:cable_pattern_provider"
w 10
c tp 23 100 8 >/dev/null; w 10
cmd "gamemode survival"
HOLD(){ cmd "item replace entity @s hotbar.0 with $1 $2"; w 3; c select 1 >/dev/null; }
# ITEM X Y Z: sneak-use ITEM on the block's face from the south, standing on the pad.
eae_sneak_block(){ eae_stand "$2.5" 100 "$(($4 + 2)).5"; c look-at block "$2" "$3" "$4" >/dev/null; w 3; c interact "$2" "$3" "$4" --sneak >/dev/null; w 8; }

HOLD extendedae:pattern_provider_upgrade 3
eae_sneak_block x 21 100 9
PROV=$(ae2say data get block 21 100 9)
check "pattern_provider_upgrade turns the AE2 provider into the extended one" "$PROV" 'id: "ae2:ex_pattern_provider"'
check "the pattern in slot 3 is kept" "$PROV" 'Slot: 3b, id: "ae2:processing_pattern"'
check "blocking mode is kept" "$PROV" 'blocking: 1b'
check "the priority is kept" "$PROV" 'priority: 7'
same "one upgrade is used up in survival" "$(eae_have extendedae:pattern_provider_upgrade)" 2
check "the world block is the extended pattern provider" "$(c block 21 100 9)" 'extendedae:ex_pattern_provider'

HOLD extendedae:interface_upgrade 3
eae_sneak_block x 20 100 12
IFACE=$(ae2say data get block 20 100 12)
check "interface_upgrade turns the AE2 interface into the extended one" "$IFACE" 'id: "ae2:ex_interface"'
check "the config cell is kept" "$IFACE" 'ghosts: "minecraft:cobblestone|0|0| 64;'
same "one interface upgrade is used up" "$(eae_have extendedae:interface_upgrade)" 2

HOLD extendedae:io_bus_upgrade 3
eae_sneak_west 22 100 6
BUS=$(ae2say data get block 22 100 6)
check "io_bus_upgrade turns the cable bus's AE2 export bus part into the extended one" "$BUS" 'p4: {.*id: "extendedae:ex_export_bus_part"'
check "the export bus filter is kept" "$BUS" 'ghosts: "minecraft:cobblestone|0|0| 1;'
check "the speed card in its slot is kept" "$BUS" 'id: "ae2:speed_card"'
same "one io bus upgrade is used up" "$(eae_have extendedae:io_bus_upgrade)" 2
eae_sneak_west 22 100 4
check "io_bus_upgrade turns an import bus part into the extended import bus" "$(ae2say data get block 22 100 4)" 'id: "extendedae:ex_import_bus_part"'
same "a second io bus upgrade is used up" "$(eae_have extendedae:io_bus_upgrade)" 1

HOLD extendedae:pattern_terminal_upgrade 3
eae_sneak_up 22 100 13
check "pattern_terminal_upgrade turns an AE2 terminal part into the ex terminal part" "$(ae2say data get block 22 100 13)" 'p1: {.*id: "extendedae:ex_pattern_access_part"'
same "one terminal upgrade is used up" "$(eae_have extendedae:pattern_terminal_upgrade)" 2
eae_sneak_up 22 100 2
check "the ME requester terminal part is left alone" "$(ae2say data get block 22 100 2)" 'id: "merequester:requester_terminal"'
same "and the upgrade item is kept" "$(eae_have extendedae:pattern_terminal_upgrade)" 2

HOLD extendedae:pattern_provider_upgrade 2
eae_sneak_west 22 100 0
check "sneak-use on a cable pattern provider part does nothing" "$(ae2say data get block 22 100 0)" 'id: "ae2:cable_pattern_provider"'
same "and keeps the upgrade item" "$(eae_have extendedae:pattern_provider_upgrade)" 2
eae_bus_cell 22 100 8 "4=ae2:export_bus"
HOLD extendedae:io_bus_upgrade 2
c tp 20.5 100 8.5 >/dev/null; w 5; c look-at 22.1 100.5 8.5 >/dev/null; w 3
c interact 22 100 8 >/dev/null; w 8; c close >/dev/null; w 3
check "without sneaking the upgrade does nothing to the bus" "$(ae2say data get block 22 100 8)" 'id: "ae2:export_bus"'
same "and the item is kept" "$(eae_have extendedae:io_bus_upgrade)" 2
cmd "item replace entity @s hotbar.0 with minecraft:air"
cmd "gamemode creative"
c tp 28 101 8 >/dev/null; w 10

section "extendedae: slice 2 recipes and names"
skip "slice 2: the water_cell, cobblestone_cell, epa, epa_upgrade, epp_upgrade, ei_upgrade and ebus_upgrade recipes and the 'ME Infinity Water Cell' hover name are not driven (sunrise-ctl has no recipe-craft or hover-name command)"

section "extendedae: slice 2 state persists across kit_relaunch"
cmd "item replace block $ME_DRIVE container.0 with ae2:item_storage_cell_1k"
w 10
kit_relaunch
c tp 28 101 8 >/dev/null; w 100
me_online "after the restart the drive is back on the network" $ME_DRIVE
same "after the restart the cobblestone infinity cell still draws its sprite" "$(eae_cell_look 1)" "extendedae:block/drive/infinity_cell:2"
same "after the restart the water infinity cell still draws its sprite" "$(eae_cell_look 2)" "extendedae:block/drive/infinity_cell:2"
check "after the restart the cobblestone cell keeps its record" "$(ae2say data get block $ME_DRIVE)" 'record: "minecraft:cobblestone|0|0|"'
eventually "after the restart the network still supplies cobblestone" 20 10 "^64$" me_count minecraft:cobblestone
check "after the restart the upgraded provider keeps its id" "$(ae2say data get block 21 100 9)" 'id: "ae2:ex_pattern_provider"'
check "after the restart the upgraded provider keeps blocking mode" "$(ae2say data get block 21 100 9)" 'blocking: 1b'
check "after the restart the upgraded provider keeps slot 3" "$(ae2say data get block 21 100 9)" 'Slot: 3b'
check "after the restart the upgraded interface keeps its id" "$(ae2say data get block 20 100 12)" 'id: "ae2:ex_interface"'
check "after the restart the upgraded export bus part keeps its id" "$(ae2say data get block 22 100 6)" 'id: "extendedae:ex_export_bus_part"'
check "after the restart the ex terminal part is still on its cable bus" "$(ae2say data get block 26 100 2)" 'id: "extendedae:ex_pattern_access_part"'
me_online "after the restart the ex terminal part is back on the network" 26 100 2 1

section "extendedae: slice 3c recipes (real crafting table)"
cmd "gamemode creative"
pad 34 16 62 46 100
c tp 40 104 24 >/dev/null; w 20
cmd "setblock 35 100 17 minecraft:crafting_table"
# B I G CELLS: crafts in the table at 35 100 17 (CELLS is 9 letters of B, I, G) and prints the result as "item xN".
eae_craft(){
  local items=("$1" "$2" "$3") cells=$4 keys=BIG i s
  cmd "clear @s"
  for i in 0 1 2; do cmd "item replace entity @s hotbar.$i with ${items[$i]} 64"; done
  w 3; face 35 100 17; c interact 35 100 17 >/dev/null; w 8
  for i in 0 1 2; do
    c click-slot $i >/dev/null
    for s in 0 1 2 3 4 5 6 7 8; do [ "${cells:$s:1}" = "${keys:$i:1}" ] && c click-slot $((100 + s)) right >/dev/null; done
    c click-slot $i >/dev/null
  done
  w 5
  c menu | python3 -c 'import json, sys; print(next(("%s x%d" % (s["stack"]["item"], s["stack"]["count"]) for s in json.load(sys.stdin)["slots"] if s["slot"] == 200 and s["stack"]), "nothing"))'
  c close >/dev/null; w 3
}
same "the frame recipe makes 1 frame" "$(eae_craft minecraft:lapis_lazuli minecraft:iron_ingot ae2:quartz_glass BIBIGIBIB)" "extendedae:assembler_matrix_frame x1"
same "the wall recipe makes 1 wall" "$(eae_craft ae2:fluix_smart_cable minecraft:quartz ae2:logic_processor BIBIGIBIB)" "extendedae:assembler_matrix_wall x1"
same "the glass recipe makes 2 glass" "$(eae_craft ae2:fluix_smart_cable ae2:quartz_glass ae2:logic_processor BIBIGIBIB)" "extendedae:assembler_matrix_glass x2"
same "the speed core recipe makes 2" "$(eae_craft ae2:red_lumen_paint_ball ae2:speed_card extendedae:assembler_matrix_wall BIBBGBBIB)" "extendedae:assembler_matrix_speed x2"
same "the craft core recipe makes 2" "$(eae_craft ae2:purple_lumen_paint_ball extendedae:ex_molecular_assembler extendedae:assembler_matrix_wall BIBBGBBIB)" "extendedae:assembler_matrix_crafter x2"
same "the pattern core recipe makes 2" "$(eae_craft ae2:blue_lumen_paint_ball extendedae:ex_pattern_provider extendedae:assembler_matrix_wall BIBBGBBIB)" "extendedae:assembler_matrix_pattern x2"
cmd "clear @s"

section "extendedae: slice 3c survival drops and cable arms"
cmd "gamemode survival"
for kind in frame wall glass pattern crafter speed; do
  cmd "clear @s"; cmd "kill @e[type=minecraft:item]"
  cmd "setblock 36 100 17 extendedae:assembler_matrix_$kind"; w 3
  face 36 100 17
  DROPS=$(c break 36 100 17 --timeout 30 | python3 -c 'import json, sys; print(" ".join("%s x%d" % kv for kv in sorted(json.load(sys.stdin).get("drops", {}).items())))')
  same "a survival player breaking the matrix $kind gets it back" "$DROPS" "extendedae:assembler_matrix_$kind x1"
done
cmd "gamemode creative"; cmd "clear @s"; cmd "kill @e[type=minecraft:item]"
cmd "setblock 36 102 43 ae2:fluix_glass_cable"
cmd "setblock 36 101 43 extendedae:assembler_matrix_frame"
cmd "setblock 36 103 43 extendedae:assembler_matrix_wall"
cmd "setblock 36 102 42 extendedae:assembler_matrix_glass"
cmd "setblock 36 102 44 extendedae:assembler_matrix_pattern"
cmd "setblock 35 102 43 extendedae:assembler_matrix_crafter"
cmd "setblock 37 102 43 extendedae:assembler_matrix_speed"
w 20
check "a cable draws an arm to each of the six matrix blocks" "$(c block 36 102 43)" "down=true,east=true,north=true,south=true,up=true,west=true"
cmd "setblock 36 103 43 minecraft:stone"; w 5
check "control: it draws no arm to stone" "$(c block 36 102 43)" "up=false"
c fill 35 101 42 37 103 44 minecraft:air >/dev/null; w 5

# X Y Z DX DY DZ GLASS CORE...: a matrix box (frame edges, wall faces, GLASS face of glass, cores inside, the last repeating).
eae_matrix(){
  local line
  while read -r line; do cmd "$line"; done < <(python3 - "$@" <<'PY'
import sys
x0, y0, z0, dx, dy, dz = map(int, sys.argv[1:7])
glass, cores = sys.argv[7], sys.argv[8:]
faces = {"west": (0, 0), "east": (0, dx - 1), "down": (1, 0), "up": (1, dy - 1), "north": (2, 0), "south": (2, dz - 1)}
groups = [[], [], [], []]
inner = 0
for y in range(dy):
    for z in range(dz):
        for x in range(dx):
            p = (x, y, z)
            n = sum(p[a] in (0, (dx, dy, dz)[a] - 1) for a in range(3))
            if n >= 2:
                group, kind = (0 if n == 2 else 1), "frame"
            elif n == 1:
                group, kind = 2, "glass" if glass in faces and p[faces[glass][0]] == faces[glass][1] else "wall"
            else:
                group, kind = 3, cores[min(inner, len(cores) - 1)]
                inner += 1
            groups[group].append("setblock %d %d %d extendedae:assembler_matrix_%s" % (x0 + x, y0 + y, z0 + z, kind))
print("\n".join(line for g in groups for line in g))
PY
)
}
# X Y Z DX DY DZ: "total formed powered badshape" over the matrix blocks of a box; badshape counts frames not shaped as their edge.
eae_box(){
  python3 - "$CTL" "$SOCK" "$@" <<'PY'
import json, subprocess, sys
ctl, sock = sys.argv[1:3]
x0, y0, z0, dx, dy, dz = map(int, sys.argv[3:9])
total = formed = powered = bad = 0
for x in range(dx):
    for y in range(dy):
        for z in range(dz):
            reply = subprocess.run([ctl, "--socket", sock, "block", str(x0 + x), str(y0 + y), str(z0 + z)], capture_output=True, text=True).stdout
            state = json.loads(reply)["state"]
            if "assembler_matrix_" not in state:
                continue
            total += 1
            formed += "formed=true" in state
            powered += "powered=true" in state
            if "assembler_matrix_frame" in state:
                inside = [a for a, (v, n) in enumerate(zip((x, y, z), (dx, dy, dz))) if v not in (0, n - 1)]
                want = "column_" + "xyz"[inside[0]] if len(inside) == 1 else "block"
                bad += ("shape=" + want) not in state
print(total, formed, powered, bad)
PY
}
# ITEM INPUTS OUTPUTS: an encoded pattern item with its component, inputs and outputs as "N*item" words.
eae_pattern(){
  local kind=$1 list part e out=""
  for list in "$2" "$3"; do
    part=""
    for e in $list; do part="$part\"${e%%\**}*${e#*\*}|0|0|\","; done
    out="$out$([ -z "$out" ] && echo in || echo out):[${part%,}],"
  done
  echo "${kind}[minecraft:custom_data={\"ae2:pattern\":{${out%,}}}]"
}
# The channels the controller's first cable carries.
eae_channels(){ me_node 41 100 19 | sed 's/.*channels=\([0-9]*\).*/\1/'; }
eae_screen(){ c screen | python3 -c 'import json, sys; print(json.load(sys.stdin)["screen"])'; }
# POS: a core's filled pattern slots as "0 1 ..." from its block data.
eae_core_slots(){ ae2say data get block $* | grep -o 'Slot: [0-9]*b' | sed 's/Slot: \([0-9]*\)b/\1/' | sort -n | paste -sd' '; }
# SHOT GUIW X0 Y0 X1 Y1: the count of red-orange pixels (the crossed-out icon's ring) in a GUI-pixel box.
eae_box_red(){ python3 - "$@" <<'PY'
import sys
from PIL import Image
path, gw, x0, y0, x1, y1 = sys.argv[1], float(sys.argv[2]), *map(float, sys.argv[3:7])
im = Image.open(path).convert("RGB")
k = im.width / gw
print(sum(1 for r, g, b in im.crop((int(x0 * k), int(y0 * k), int(x1 * k), int(y1 * k))).getdata() if r > 200 and g < 110 and b < 60))
PY
}
# X Y Z FROMX FROMZ: stands at FROMX FROMZ on the pad, uses the matrix block, and sets MX MY to the 195x199 screen's origin.
eae_mtx_open(){
  eae_stand "$4" 100 "$5"; c look-at block "$1" "$2" "$3" >/dev/null; w 3
  c interact "$1" "$2" "$3" >/dev/null; w 15
  read -r MX MY <<< "$(c ui | python3 -c 'import json, sys; w = next((w for w in json.load(sys.stdin)["widgets"] if w["id"] == "slot-9"), None); print(int(w["bounds"][0]) - 8, int(w["bounds"][1]) - 117) if w else print(0, 0)')"
}
eae_mtx_a(){ eae_mtx_open 45 101 27 42.5 27.5; }
# LINE COL: the centre of a core slot of the open matrix screen.
eae_mtx_slot(){ echo "$((MX + 16 + 18 * $2)) $((MY + 39 + 18 * $1))"; }
# SHOT LINE COL: "look ink" of that slot in a screenshot.
eae_mtx_look(){ eae_slot_look "$EVIDENCE_STEM-$1.png" "$GUI_W" "$((MX + 8 + 18 * $3))" "$((MY + 31 + 18 * $2))"; }
# Moves the pointer off every tooltip (the title area takes no click).
eae_mtx_park(){ c click-at "$((MX + 150))" "$((MY + 7))" >/dev/null; w 3; }
# NAME: a shot of the open matrix screen, then the hash of its "Running Jobs: N" line.
eae_jobs_hash(){ shot "$1" >/dev/null; eae_crop_hash "$EVIDENCE_STEM-$1.png" "$GUI_W" "$((MX + 80))" "$((MY + 19))" "$((MX + 168))" "$((MY + 28))"; }
eae_toggle(){ c click-at "$((MX - 10))" "$((MY + 36))" >/dev/null; w 5; }
eae_cancel(){ c click-at "$((MX - 10))" "$((MY + 16))" >/dev/null; }
eae_idle(){ ae2say ae2debug eta | grep -q "No crafting CPU" && echo idle || echo busy; }
# ITEM AMOUNT: plans at the 3c network and prints the finished plan line.
eae_plan(){ plan_begin 41 100 19 "$1" "$2" >/dev/null; plan_wait 41 100 19 200; }
eae_start(){ ae2say ae2debug plan 41 100 19 start; }
# Waits until no CPU has a job and prints the game ticks that took since T0.
eae_finish(){
  local t0=$1 i
  for i in $(seq 1 300); do [ "$(eae_idle)" = idle ] && break; w 1; done
  echo $(($(gametime) - t0))
}
# OUTPUT: the matrix pushes of that output in the debug log, as "count|cards-ticks kinds|crafter positions|distinct threads|highest thread".
eae_pushes(){
  python3 - "$GAME_DIR/ae2-debug.log" "$1" <<'PY'
import re, sys
rows = []
for line in open(sys.argv[1]):
    m = re.match(r"push (\S+) to the assembler at \S+ (\[[^\]]*\]) thread (\d+) from \[[^\]]*\], (\d+) cards, (\d+) ticks", line)
    if m and m.group(1) == sys.argv[2]:
        rows.append(m.groups()[1:])
print("%d|%s|%d|%d|%d" % (len(rows), ",".join(sorted({"%s-%s" % (r[2], r[3]) for r in rows})), len({r[0] for r in rows}),
    len({(r[0], r[1]) for r in rows}), max((int(r[1]) for r in rows), default=-1)))
PY
}
eae_log_reset(){ : > "$GAME_DIR/ae2-debug.log"; }
# OUTPUT: "pushes|distinct threads" of that output in the debug log.
eae_pushed(){ eae_pushes "$1" | cut -d'|' -f1,4; }
touch "$GAME_DIR/ae2-debug"

section "extendedae: slice 3c fixture: ME network, crafting CPU, pattern access terminal"
me_network 40 100 18
cmd "fill 37 100 20 40 102 23 ae2:crafting_accelerator"
cmd "setblock 37 100 23 ae2:64k_crafting_storage"
eae_bus_cell 41 100 21 "1=ae2:pattern_access_terminal"
for x in 42 43 44 45; do cmd "setblock $x 100 21 ae2:fluix_glass_cable"; done
for z in 22 23 24 25; do cmd "setblock 45 100 $z ae2:fluix_glass_cable"; done
for z in $(seq 24 35); do cmd "setblock 37 100 $z ae2:fluix_glass_cable"; done
for x in $(seq 38 53); do cmd "setblock $x 100 35 ae2:fluix_glass_cable"; done
w 40
me_online "the 3c crafting CPU is online" 40 100 20
me_online "the 3c pattern access terminal is online" 41 100 21 1
CH0=$(eae_channels)

section "extendedae: slice 3c boxes that do not form"
eae_matrix 40 100 36 3 3 3 north pattern
eae_matrix 45 100 36 3 3 4 north crafter
eae_matrix 50 100 36 8 3 4 north pattern crafter
w 40
same "a 3x3x3 box does not form: 27 blocks, none formed or powered" "$(eae_box 40 100 36 3 3 3 | cut -d' ' -f1-3)" "27 0 0"
same "a 3x3x4 box with no pattern core does not form" "$(eae_box 45 100 36 3 3 4 | cut -d' ' -f1-3)" "36 0 0"
same "an 8x3x4 box (edge over 7) does not form" "$(eae_box 50 100 36 8 3 4 | cut -d' ' -f1-3)" "96 0 0"
me_offline "an unformed frame beside a powered cable is on no network" 40 100 36
me_offline "an unformed wall beside a powered cable is on no network" 41 101 36
same "the unformed boxes take no channel" "$(eae_channels)" "$CH0"
eae_stand 41.5 100 33.5; c look-at block 41 101 36 >/dev/null; w 3; c interact 41 101 36 >/dev/null; w 10
same "using an unformed block opens no screen" "$(eae_screen)" playing
c close >/dev/null; w 3
c fill 40 100 36 57 102 39 minecraft:air >/dev/null; w 10

section "extendedae: slice 3c a 3x3x4 matrix forms on one channel"
eae_matrix 45 100 26 3 3 4 west pattern crafter
w 40
read -r TOTAL FORMED POWERED BAD <<< "$(eae_box 45 100 26 3 3 4)"
same "all 36 blocks are formed and powered" "$TOTAL $FORMED $POWERED" "36 36 36"
same "frame shapes: edge middles are columns along their edge, corners are blocks" "$BAD" 0
check "an x edge middle is column_x" "$(c block 46 100 26)" "shape=column_x"
check "a y edge middle is column_y" "$(c block 45 101 26)" "shape=column_y"
check "a z edge middle is column_z" "$(c block 45 100 27)" "shape=column_z"
me_online "the near corner is online" 45 100 26
me_online "the far corner is online" 47 102 29
same "the whole matrix takes exactly one channel" "$(($(eae_channels) - CH0))" 1
eae_from_north 46 100 26; c tp 42.5 100 28.0 >/dev/null; w 5; c look-at 45 101.5 28.0 >/dev/null; w 10
shot eae3c-glass
GUI_W=$(eae_gui_width)
read -r _ MAGENTA <<< "$(eae_pixels "$EVIDENCE_STEM-eae3c-glass.png" "$GUI_W" 60 20 440 260)"
same "the formed matrix draws no missing-texture pixels" "$MAGENTA" 0

section "extendedae: slice 3c matrix menu"
eae_mtx_a
GUI_W=$(eae_gui_width)
same "using a glass block opens a container screen" "$(eae_screen)" container
same "it is the 195x199 matrix screen, centred" "$MX $MY" "$(c ui | python3 -c 'import json, sys; w, h = json.load(sys.stdin)["gui_size"]; print(int((w - 195) // 2), int((h - 199) // 2))')"
eae_mtx_park
shot eae3c-menu-empty
check "slot 0 and slot 35 are drawn empty (4 rows of 9)" "$(eae_mtx_look eae3c-menu-empty 0 0) / $(eae_mtx_look eae3c-menu-empty 3 8)" "^plain 0 / plain 0$"
c close >/dev/null; w 3
AT="$MX $MY"
eae_mtx_open 46 101 26 46.5 23.5
same "a wall block opens the same menu" "$(eae_screen) $MX $MY" "container $AT"
c close >/dev/null; w 3
eae_mtx_open 45 102 26 42.5 26.5
same "a frame block opens it too" "$(eae_screen)" container
c close >/dev/null; w 3

section "extendedae: slice 3c patterns in by hopper and by hand"
STICK=$(eae_pattern ae2:crafting_pattern "1*minecraft:oak_planks 1*minecraft:oak_planks" "4*minecraft:stick")
BIRCH=$(eae_pattern ae2:crafting_pattern "1*minecraft:birch_planks" "1*minecraft:birch_button")
PROC=$(eae_pattern ae2:processing_pattern "1*minecraft:oak_log" "4*minecraft:oak_planks")
cmd "setblock 46 103 27 minecraft:hopper[facing=down]"
cmd "item replace block 46 103 27 container.0 with $PROC"
cmd "item replace block 46 103 27 container.1 with $STICK"
w 60
same "the hopper's crafting pattern lands in core slot 0" "$(eae_core_slots 46 101 27)" 0
check "and it is the stick pattern" "$(ae2say data get block 46 101 27)" '4\*minecraft:stick'
same "the processing pattern stays in the hopper" "$(eae_slot 46 103 27 0)" "ae2:processing_pattern x1"
cmd "setblock 46 103 27 minecraft:air"; cmd "kill @e[type=minecraft:item]"; cmd "clear @s"
cmd "item replace entity @s hotbar.0 with $BIRCH"
cmd "item replace entity @s hotbar.1 with $PROC"
w 3
eae_mtx_a
c click-slot 0 >/dev/null; w 3; c click-at $(eae_mtx_slot 0 1) >/dev/null; w 8
same "a click puts a carried crafting pattern into core slot 1" "$(eae_core_slots 46 101 27)" "0 1"
c click-slot 1 >/dev/null; w 3; c click-at $(eae_mtx_slot 0 2) >/dev/null; w 8
same "a click with a processing pattern is refused" "$(eae_core_slots 46 101 27)" "0 1"
c click-slot 1 >/dev/null; w 3
c click-slot 1 shift >/dev/null; w 8
same "shift-clicking the processing pattern in the inventory moves nothing into the matrix" "$(eae_core_slots 46 101 27)" "0 1"
c key shift down >/dev/null; w 2; c click-at $(eae_mtx_slot 0 1) >/dev/null; w 3; c key shift up >/dev/null; w 8
same "shift-clicking core slot 1 takes the pattern out" "$(eae_core_slots 46 101 27)" 0
same "and into the inventory" "$(eae_have ae2:crafting_pattern)" 1
BIRCH_SLOT=$(c inventory | python3 -c '
import json, sys
def walk(v):
    if isinstance(v, dict):
        if v.get("item") == "ae2:crafting_pattern" and "slot" in v:
            yield v["slot"]
        v = list(v.values())
    if isinstance(v, list):
        for x in v:
            yield from walk(x)
print(next(walk(json.load(sys.stdin)), ""))')
echo "  the pattern is in inventory slot ${BIRCH_SLOT:-none}"
c click-slot "${BIRCH_SLOT:-0}" shift >/dev/null; w 8
same "shift-clicking it in the inventory sends it back to the first empty core slot" "$(eae_core_slots 46 101 27)" "0 1"
same "and out of the inventory" "$(eae_have ae2:crafting_pattern)" 0
cmd "clear @s"

section "extendedae: slice 3c matrix menu search"
c close >/dev/null; w 3
eae_mtx_a
c type stick >/dev/null; w 5; eae_mtx_park; shot eae3c-search-stick
check "search 'stick': slot 0 green, the birch button slot dimmed" "$(eae_mtx_look eae3c-search-stick 0 0 | cut -d' ' -f1) $(eae_mtx_look eae3c-search-stick 0 1 | cut -d' ' -f1)" "^green dim$"
c click-at "$((MX + 30))" "$((MY + 22))" right >/dev/null; w 3
c type button >/dev/null; w 5; eae_mtx_park; shot eae3c-search-button
check "right-click clears, and 'button' turns the fills round" "$(eae_mtx_look eae3c-search-button 0 0 | cut -d' ' -f1) $(eae_mtx_look eae3c-search-button 0 1 | cut -d' ' -f1)" "^dim green$"
c click-at "$((MX + 30))" "$((MY + 22))" right >/dev/null; w 3; eae_mtx_park; shot eae3c-search-cleared
check "a cleared search tints nothing" "$(eae_mtx_look eae3c-search-cleared 0 0 | cut -d' ' -f1) $(eae_mtx_look eae3c-search-cleared 0 1 | cut -d' ' -f1)" "^plain plain$"

section "extendedae: slice 3c show or hide in the pattern access terminal"
RED_SHOWN=$(eae_box_red "$EVIDENCE_STEM-eae3c-search-cleared.png" "$GUI_W" "$((MX - 18))" "$((MY + 28))" "$((MX - 2))" "$((MY + 44))")
same "while shown the toggle draws the show icon, not the crossed-out one (red pixels)" "$RED_SHOWN" 0
eae_toggle; eae_mtx_park; shot eae3c-menu-hidden
check "the toggle writes the hide flag on the pattern core" "$(ae2say data get block 46 101 27)" 'pat_hide: 1L'
RED_HIDDEN=$(eae_box_red "$EVIDENCE_STEM-eae3c-menu-hidden.png" "$GUI_W" "$((MX - 18))" "$((MY + 28))" "$((MX - 2))" "$((MY + 44))")
if [ "$RED_HIDDEN" -gt 50 ]; then ok "while hidden the toggle draws the crossed-out icon"; else no "while hidden the toggle draws the crossed-out icon" "red=$RED_HIDDEN"; fi
c close >/dev/null; w 3
# NAME: opens the terminal, shoots it, and sets AX AY and TINK0 TINK1 (ink of the first two slots under the group header).
eae_term(){
  eae_open_up 41 100 21
  read -r AX AY _ <<< "$(eae_pat_geom ae2)"
  shot "$1" >/dev/null
  read -r _ TINK0 <<< "$(eae_slot_look "$EVIDENCE_STEM-$1.png" "$GUI_W" "$((AX + 8))" "$((AY + 36))")"
  read -r _ TINK1 <<< "$(eae_slot_look "$EVIDENCE_STEM-$1.png" "$GUI_W" "$((AX + 26))" "$((AY + 36))")"
}
eae_term eae3c-terminal-hidden
if [ "$TINK0" -lt 5 ] && [ "$TINK1" -lt 5 ]; then ok "the hidden pattern core is not listed in the terminal"; else no "the hidden pattern core is not listed" "ink=$TINK0 $TINK1"; fi
c close >/dev/null; w 3
eae_mtx_a; eae_toggle
check "toggling again clears the hide flag" "$(ae2say data get block 46 101 27)" 'pat_hide: 0L'
c close >/dev/null; w 3
eae_term eae3c-terminal-shown
if [ "$TINK0" -gt 40 ] && [ "$TINK1" -gt 40 ]; then ok "the terminal lists the pattern core's patterns under its group"; else no "the terminal lists the pattern core's patterns" "ink=$TINK0 $TINK1"; fi
c click-at "$((AX + 16))" "$((AY + 44))" >/dev/null; w 8
same "a click in the terminal takes the pattern out of the core" "$(eae_core_slots 46 101 27)" 1
c click-at "$((AX + 16))" "$((AY + 44))" >/dev/null; w 8
same "and a second click puts it back" "$(eae_core_slots 46 101 27)" "0 1"
cmd "item replace entity @s hotbar.0 with $PROC"; w 3
c click-slot 0 >/dev/null; w 3; c click-at "$((AX + 52))" "$((AY + 44))" >/dev/null; w 8
same "the terminal refuses a processing pattern in a core slot" "$(eae_core_slots 46 101 27)" "0 1"
c click-slot 0 >/dev/null; w 3; c close >/dev/null; w 3; cmd "clear @s"

section "extendedae: slice 3c crafting with no speed cores: 8 threads, 5 ticks, CPU ETA"
for _ in 1 2 3 4; do me_insert minecraft:oak_planks 64 || no "oak planks went into storage" "$(me_iface_items)"; done
check "the plan for 512 sticks is complete" "$(eae_plan minecraft:stick 512)" "simulation=0"
eae_log_reset
T0=$(gametime)
check "the job starts" "$(eae_start)" "^started "
ETA=$(ae2say ae2debug eta)
echo "  $ETA"
LEFT=$(echo "$ETA" | sed -n 's/.* left \([0-9.]*\)s stall \([0-9]*\) .*/\1 \2/p')
same "the CPU's ETA is real time over the craft cores (1.5 to 5 s for 128 crafts, not stalled)" "$(python3 -c 'import sys; w = sys.argv[1].split(); print("yes" if len(w) == 2 and 1.5 <= float(w[0]) <= 5 and w[1] == "0" else "no")' "$LEFT")" yes
TOOK=$(eae_finish "$T0")
echo "  512 sticks took $TOOK ticks"
same "128 crafts all ran at 0 cards and 5 ticks on the one craft core, on threads 0..7" "$(eae_pushes minecraft:stick)" "128|0-5|1|8|7"
same "128 crafts on 8 threads of 5 ticks take at least 80 ticks and under 130" "$([ "$TOOK" -ge 80 ] && [ "$TOOK" -lt 130 ] && echo yes || echo no)" yes
same "the network holds the sticks (a full stack read)" "$(me_count minecraft:stick)" 64
same "and the planks are used up" "$(me_count minecraft:oak_planks)" 0

section "extendedae: slice 3c Running Jobs"
# NAME KNOWN...: "changed" once the Running Jobs line differs from every KNOWN hash; the menu view is sent every 5 ticks.
eae_jobs_changed(){
  local h k name=$1; shift
  h=$(eae_jobs_hash "$name")
  for k in "$@"; do [ "$h" = "$k" ] && { echo same; return; }; done
  echo changed
}
me_insert minecraft:oak_planks 64 || no "oak planks went into storage" "$(me_iface_items)"
check "the plan for 128 sticks is complete" "$(eae_plan minecraft:stick 128)" "simulation=0"
eae_mtx_a; eae_mtx_park
JOBS0=$(eae_jobs_hash eae3c-jobs-idle)
cmd "tick rate 1"
check "the job starts" "$(eae_start)" "^started "
eventually "Running Jobs changes while crafts run (see eae3c-jobs-running)" 8 1 "^changed$" eae_jobs_changed eae3c-jobs-running "$JOBS0"
JOBS8=$(eae_jobs_hash eae3c-jobs-running)
cmd "tick rate 20"
eventually "the sticks finish" 20 10 "^idle$" eae_idle
w 10
same "and Running Jobs returns to 0" "$(eae_jobs_hash eae3c-jobs-done)" "$JOBS0"
c close >/dev/null; w 3

section "extendedae: slice 3c cancel returns the ingredients"
me_insert minecraft:birch_planks 8 || no "birch planks went into storage" "$(me_iface_items)"
check "the plan for 8 birch buttons is complete" "$(eae_plan minecraft:birch_button 8)" "simulation=0"
eae_mtx_a; eae_mtx_park
cmd "tick rate 1"
eae_log_reset
check "the job starts" "$(eae_start)" "^started "
eventually "all 8 crafts are in flight at once" 8 1 "^8|8$" eae_pushed minecraft:birch_button
eae_cancel; w 2
cmd "tick rate 20"
eae_mtx_park; w 20
same "after the cancel button Running Jobs is 0" "$(eae_jobs_hash eae3c-cancel-after)" "$JOBS0"
c close >/dev/null; w 40
check "the CPU still waits for the 8 buttons that were cancelled" "$(ae2say ae2debug eta)" 'owed \["minecraft:birch_buttonx8"\]'
same "the 8 birch planks are back in the network" "$(me_count minecraft:birch_planks)" 8
same "and no button was made" "$(me_count minecraft:birch_button)" 0
me_insert minecraft:birch_button 8 || no "birch buttons went into storage" "$(me_iface_items)"
eventually "the waiting CPU takes the buttons inserted by hand and ends the job" 10 10 "^idle$" eae_idle

section "extendedae: slice 3c break and re-form"
cmd "setblock 45 102 27 minecraft:air"; w 30
same "without one edge frame all 35 blocks left are unformed and unpowered" "$(eae_box 45 100 26 3 3 4 | cut -d' ' -f1-3)" "35 0 0"
same "the channel is released" "$(eae_channels)" "$CH0"
me_offline "a block of the broken matrix is on no network" 47 102 29
same "the pattern core keeps its patterns" "$(eae_core_slots 46 101 27)" "0 1"
eae_stand 43.5 100 27.5; c look-at block 45 101 27 >/dev/null; w 3; c interact 45 101 27 >/dev/null; w 10
same "the broken matrix opens no menu" "$(eae_screen)" playing
c close >/dev/null; w 3
hand extendedae:assembler_matrix_frame; w 3
eae_stand 43.5 100 27.5; c place 45 102 27 >/dev/null; w 30
check "a frame placed by hand into the edge takes column_z" "$(c block 45 102 27)" "shape=column_z"
same "and the matrix is formed and powered again" "$(eae_box 45 100 26 3 3 4)" "36 36 36 0"
same "on one channel again" "$(($(eae_channels) - CH0))" 1
cmd "clear @s"; cmd "kill @e[type=minecraft:item]"
cmd "setblock 45 101 27 minecraft:air"; cmd "gamemode survival"; w 10
eae_stand 43.5 100 27.5
DROPS=$(c break 46 101 27 --timeout 30 | python3 -c 'import json, sys; print(" ".join("%s x%d" % kv for kv in sorted(json.load(sys.stdin).get("drops", {}).items())))')
same "breaking the pattern core drops it and its two patterns" "$DROPS" "ae2:crafting_pattern x2 extendedae:assembler_matrix_pattern x1"
cmd "gamemode creative"; cmd "clear @s"; cmd "kill @e[type=minecraft:item]"
cmd "setblock 45 101 27 extendedae:assembler_matrix_glass"
cmd "setblock 46 101 27 extendedae:assembler_matrix_pattern"
w 20
cmd "item replace block 46 101 27 container.0 with $STICK"
cmd "item replace block 46 101 27 container.1 with $BIRCH"
w 30
same "rebuilt, the matrix forms again" "$(eae_box 45 100 26 3 3 4)" "36 36 36 0"

section "extendedae: slice 3c one speed core: 4 ticks a craft"
for x in $(seq 46 54); do cmd "setblock $x 100 25 ae2:fluix_glass_cable"; done
eae_matrix 49 100 26 3 3 5 west pattern crafter speed
w 40
same "the 3x3x5 matrix forms" "$(eae_box 49 100 26 3 3 5)" "45 45 45 0"
same "two matrices take two channels" "$(($(eae_channels) - CH0))" 2
cmd "item replace block 50 101 27 container.0 with $(eae_pattern ae2:crafting_pattern "1*minecraft:oak_planks 1*minecraft:oak_planks 1*minecraft:oak_planks 1*minecraft:oak_planks" "1*minecraft:crafting_table")"
w 30
for _ in 1 2; do me_insert minecraft:oak_planks 64 || no "oak planks went into storage" "$(me_iface_items)"; done
check "the plan for 32 crafting tables is complete" "$(eae_plan minecraft:crafting_table 32)" "simulation=0"
eae_log_reset
T0=$(gametime)
check "the job starts" "$(eae_start)" "^started "
TOOK=$(eae_finish "$T0")
echo "  32 crafts with 1 speed core took $TOOK ticks"
same "32 crafts ran at 1 card and 4 ticks" "$(eae_pushes minecraft:crafting_table)" "32|1-4|1|8|7"
same "the network holds the 32 crafting tables" "$(me_count minecraft:crafting_table)" 32

section "extendedae: slice 3c 5x5x5: 23 speed cores cap at 5, two craft cores run 16 jobs"
eae_matrix 54 100 26 5 5 5 north pattern pattern crafter crafter speed
w 60
same "the 5x5x5 matrix forms" "$(eae_box 54 100 26 5 5 5)" "125 125 125 0"
same "three matrices take three channels" "$(($(eae_channels) - CH0))" 3
cmd "item replace block 55 101 27 container.0 with $(eae_pattern ae2:crafting_pattern "1*minecraft:oak_planks" "1*minecraft:oak_button")"
cmd "item replace block 56 101 27 container.0 with $(eae_pattern ae2:crafting_pattern "1*minecraft:oak_planks 1*minecraft:oak_planks" "1*minecraft:oak_pressure_plate")"
cmd "item replace block 56 101 27 container.35 with $(eae_pattern ae2:crafting_pattern "1*minecraft:jungle_planks" "1*minecraft:jungle_button")"
w 30
for _ in 1 2 3 4; do me_insert minecraft:oak_planks 64 || no "oak planks went into storage" "$(me_iface_items)"; done
check "the plan for 256 oak buttons is complete" "$(eae_plan minecraft:oak_button 256)" "simulation=0"
eae_mtx_open 56 102 26 56.5 23.5
eae_mtx_park
cmd "tick rate 1"
eae_log_reset
check "the job starts" "$(eae_start)" "^started "
eventually "Running Jobs shows a third value with two craft cores (see eae3c-jobs-16)" 8 1 "^changed$" eae_jobs_changed eae3c-jobs-16 "$JOBS0" "$JOBS8"
cmd "tick rate 20"
eventually "the 256 crafts finish" 20 10 "^idle$" eae_idle
same "all ran at 5 cards and 1 tick, on 16 threads over the two craft cores" "$(eae_pushes minecraft:oak_button)" "256|5-1|2|16|7"
same "the network holds the oak buttons (a full stack read)" "$(me_count minecraft:oak_button)" 64

section "extendedae: slice 3c two pattern cores: 8 rows, scroll and search"
c close >/dev/null; w 3
eae_mtx_open 56 102 26 56.5 23.5
eae_mtx_park; shot eae3c-scroll-top
read -r _ TOP00 <<< "$(eae_mtx_look eae3c-scroll-top 0 0)"
read -r _ TOP38 <<< "$(eae_mtx_look eae3c-scroll-top 3 8)"
if [ "$TOP00" -gt 40 ] && [ "$TOP38" -lt 5 ]; then ok "at the top the first core's slot 0 is drawn and its slot 35 is empty"; else no "the first core's rows are at the top" "ink=$TOP00 $TOP38"; fi
for _ in 1 2; do c scroll-at "$((MX + 90))" "$((MY + 60))" -1 >/dev/null; done; w 3
shot eae3c-scroll-bottom
read -r _ BOT00 <<< "$(eae_mtx_look eae3c-scroll-bottom 0 0)"
read -r _ BOT38 <<< "$(eae_mtx_look eae3c-scroll-bottom 3 8)"
if [ "$BOT00" -gt 40 ] && [ "$BOT38" -gt 40 ]; then ok "scrolled down, the second core's slot 0 and slot 35 are drawn"; else no "scrolling shows the second core" "ink=$BOT00 $BOT38"; fi
c click-at "$((MX + 30))" "$((MY + 22))" >/dev/null; c type plate >/dev/null; w 5
for _ in 1 2; do c scroll-at "$((MX + 90))" "$((MY + 60))" -1 >/dev/null; done; w 3
shot eae3c-search-plate
check "search 'plate' over two cores: the plate pattern is green, the jungle button dimmed" "$(eae_mtx_look eae3c-search-plate 0 0 | cut -d' ' -f1) $(eae_mtx_look eae3c-search-plate 3 8 | cut -d' ' -f1)" "^green dim$"
eae_toggle
check "hiding sets the flag on the first pattern core" "$(ae2say data get block 55 101 27)" 'pat_hide: 1L'
check "and on the second" "$(ae2say data get block 56 101 27)" 'pat_hide: 1L'
c close >/dev/null; w 3

section "extendedae: slice 3c state persists across kit_relaunch"
kit_relaunch
c tp 44 104 24 >/dev/null; w 100
me_online "after the restart the 3x3x4 matrix is back on the network" 47 102 29
same "after the restart the 3x3x4 matrix is formed, powered and shaped" "$(eae_box 45 100 26 3 3 4)" "36 36 36 0"
same "after the restart the 5x5x5 matrix is formed and powered" "$(eae_box 54 100 26 5 5 5)" "125 125 125 0"
same "after the restart the matrices still take one channel each" "$(($(eae_channels) - CH0))" 3
same "after the restart the 3x3x4 core keeps its patterns" "$(eae_core_slots 46 101 27)" "0 1"
same "after the restart the second large core keeps slots 0 and 35" "$(eae_core_slots 56 101 27)" "0 35"
check "after the restart the hide flag stays on" "$(ae2say data get block 56 101 27)" 'pat_hide: 1L'
touch "$GAME_DIR/ae2-debug"
me_insert minecraft:birch_planks 4 || no "birch planks went into storage" "$(me_iface_items)"
BUTTONS=$(me_count minecraft:birch_button)
eventually "after the restart the matrix pattern is planned again" 10 10 "simulation=0" eae_plan minecraft:birch_button 8
check "and the job starts" "$(eae_start)" "^started "
eventually "and finishes" 20 10 "^idle$" eae_idle
eventually "after the restart the matrix crafted 8 more buttons" 5 20 "^$((BUTTONS + 8))$" me_count minecraft:birch_button
rm -f "$GAME_DIR/ae2-debug" "$GAME_DIR/ae2-debug.log"

section "extendedae: slice 3 (remaining 1.20.1-forge features)"
skip "slice 3: remaining 1.20.1-forge features, one check each as PARITY.md lists them"
