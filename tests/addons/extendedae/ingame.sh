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

# ---- Slices 3d and 3e: their own pad at x 96..146, away from the slice 1 and 2 fixtures.
# SHOT GUIW X Y RRGGBB: the line of the game's bitmap font drawn at GUI point X Y in that colour, read glyph by glyph.
eae_text(){
  python3 - "$RESOURCES/assets/minecraft/textures/font/ascii.png" "$@" <<'PY'
import sys
from PIL import Image
font = Image.open(sys.argv[1]).convert("RGBA")
im = Image.open(sys.argv[2]).convert("RGB")
k = im.width / float(sys.argv[3]); x0, y0 = int(float(sys.argv[4])), int(float(sys.argv[5]))
want = tuple(bytes.fromhex(sys.argv[6]))
glyphs = {}
for code in range(33, 127):
    cx, cy = code % 16 * 8, code // 16 * 8
    cols = [tuple(font.getpixel((cx + x, cy + y))[3] > 0 for y in range(8)) for x in range(8)]
    while cols and not any(cols[-1]): cols.pop()
    glyphs[chr(code)] = cols
def column(x):
    px = []
    for y in range(8):
        sx, sy = int((x + 0.5) * k), int((y0 + y + 0.5) * k)
        px.append(sx < im.width and sy < im.height and all(abs(a - b) <= 8 for a, b in zip(im.getpixel((sx, sy)), want)))
    return tuple(px)
out, x, blank = "", x0, 0
while blank < 3 and x < x0 + 260:
    if not any(column(x)):
        x += 4; blank += 1; continue
    best = None
    for ch, cols in glyphs.items():
        if all(column(x + i) == c for i, c in enumerate(cols)) and not any(column(x + len(cols))):
            if best is None or len(cols) > len(glyphs[best]): best = ch
    if best is None:
        out += "?"; x += 1; blank = 0; continue
    out += " " * (blank if out else 0) + best; blank = 0
    x += len(glyphs[best]) + 1
print(out)
PY
}
# IX IY: sets OX OY to the open screen's origin, from where its first inventory slot (declared at IX IY) was drawn.
eae_origin(){
  read -r OX OY <<< "$(c ui | python3 -c '
import json, sys
w = next((w for w in json.load(sys.stdin)["widgets"] if w["id"] == "slot-9"), None)
print(int(w["bounds"][0]) - int(sys.argv[1]), int(w["bounds"][1]) - int(sys.argv[2])) if w else print(0, 0)' "$1" "$2")"
}
# SHOT DX DY: the dark text drawn at that point of the open screen in the screenshot SHOT.
eae_line_at(){ eae_text "$EVIDENCE_STEM-$1.png" "$(eae_gui_width)" "$((OX + $2))" "$((OY + $3))" 404040; }
eae_bar(){ c messages 1 | python3 -c 'import json, sys; print(json.load(sys.stdin).get("actionbar") or "")'; }
# DX DY [right]: clicks the open screen at that offset from its origin; with no screen found, nothing (a world click breaks).
eae_click(){ [ "$OX" -gt 0 ] || return 1; c click-at "$((OX + $1))" "$((OY + $2))" ${3:-} >/dev/null; w 8; }
# N [right]: clicks the middle of the open menu's container slot N.
eae_at(){ local x y; read -r x y <<< "$(eae_widget "$1")"; c click-at "$((x + 8))" "$((y + 8))" ${2:-} >/dev/null; w 6; }
# HOTBAR N: puts the whole hotbar stack into container slot N.
eae_put(){ c click-slot "$1" >/dev/null; w 2; eae_at "$2"; }
# HOTBAR N: puts one of the hotbar stack into container slot N and the rest back.
eae_put_one(){ c click-slot "$1" >/dev/null; w 2; eae_at "$2" right; c click-slot "$1" >/dev/null; w 4; }
# The open screen's occupied slots as "slot=item*count" words, then "carried=item*count" or "carried=-".
eae_inv(){
  c screen | python3 -c '
import json, sys
d = json.load(sys.stdin)
words = ["%d=%s*%d" % (s["slot"], s["item"], s.get("count", 1)) for s in d.get("slots", []) if s["item"]]
h = d.get("carried")
print(" ".join(words + ["carried=%s" % ("%s*%d" % (h["item"], h["count"]) if h else "-")]))'
}
# The custom data and components of the held stack, or of inventory slot SLOT.
eae_held(){ ae2say data get entity @s SelectedItem.components; }
eae_inv_data(){ ae2say data get entity @s "Inventory[{Slot:${1}b}].components"; }
eae_hotbar_clear(){ local i; for i in 0 1 2 3 4 5 6 7 8; do cmd "item replace entity @s hotbar.$i with minecraft:air"; done; w 3; }
# SLOT ITEM [COUNT]
eae_give(){ cmd "item replace entity @s hotbar.$1 with $2 ${3:-1}"; w 3; }
# HOTBAR INVENTORY: moves a stack out of the hotbar into the inventory, where later steps leave it alone.
eae_stash(){ cmd "item replace entity @s inventory.$2 from entity @s hotbar.$1"; cmd "item replace entity @s hotbar.$1 with minecraft:air"; w 3; }
# X Y Z: stands 2 blocks south of a block and uses the held item on it.
eae_use_at(){ eae_stand "$1.5" "$2" "$(($3 + 2)).5"; c look-at block "$1" "$2" "$3" >/dev/null; w 3; c interact "$1" "$2" "$3" >/dev/null; w 8; }
# X Y Z: the same with an empty hand, to open the block's screen.
eae_open_at(){ c close >/dev/null; c select 9 >/dev/null; w 2; eae_use_at "$@"; w 8; }
eae_use_air(){ c look 0 -80 >/dev/null; w 2; c use-item >/dev/null; w 10; }
eae_sneak_air(){ c look 0 -80 >/dev/null; c key shift down >/dev/null; w 5; c use-item >/dev/null; w 8; c key shift up >/dev/null; w 3; }
eae_grid(){ me_node "$@" | grep -o 'grid=[0-9]*' || echo none; }
eae_is(){ ae2say execute if block "$@"; }
# "Test failed" when no item lies within 8 blocks of the player.
eae_dropped(){ ae2say "execute if entity @e[type=item,distance=..8]"; }
eae_break(){ c break "$@" | python3 -c 'import json, sys; d = json.load(sys.stdin); print(" ".join("%s*%d" % kv for kv in sorted((d.get("drops") or {}).items())) or "nothing")'; }
# PATH_X PATH_Y PATH_Z: "key amount" pairs of an oversize interface's stock, in slot order.
eae_stock(){ ae2say data get block "$@" oversize | python3 -c 'import re, sys; print(" ".join("%s:%s" % (k, a) for a, k in re.findall(r"amount: (\d+)L, key: \"([^\"|]+)", sys.stdin.read())))'; }
# The extended terminal's origin x and its crafting part's top, from the grid's first slot N.
eae_ct_geom(){ local x y; read -r x y <<< "$(eae_widget "$1")"; CT_GRID=$1; OX=$((x - 37)); CT_TOP=$((y - 16)); OY=$((CT_TOP - 71)); }
eae_ct_cell(){ eae_at "$((CT_GRID + $1))" ${2:-}; }
eae_ct_tab(){ c click-at "$((OX + 182))" "$((CT_TOP + 20 * $1 + 9))" >/dev/null; w 10; }
eae_ct_result(){ c click-at "$((OX + 139))" "$((CT_TOP + 42))" >/dev/null; w 10; }
eae_ct_choice(){ c click-at "$((OX + 102 + 18 * $1))" "$((CT_TOP + 64))" >/dev/null; w 10; }
eae_ct_part(){ ae2say data get block 98 100 2 p3; }
eae_ct_open(){ c close >/dev/null; c select 9 >/dev/null; eae_stand 98.5 100 4.5; c look-at 98.5 100.5 2.7 >/dev/null; w 3; c interact 98 100 2 south >/dev/null; w 20; eae_ct_geom 55; }
eae_levels(){ ae2result "xp query @s levels"; }
eae_mod_open(){ c close >/dev/null; w 5; eae_stand 108.5 100 16.5; c select extendedae:pattern_modifier >/dev/null; w 3; eae_use_air; w 10; eae_origin 8 110; }

section "extendedae: slice 3d fixture: network A and the controller-less network B"
c close >/dev/null; cmd "gamemode creative"; eae_hotbar_clear
pad 96 -4 124 20 100; pad 132 -4 146 14 100
c tp 104 101 8 >/dev/null; w 40
me_network 100 100 0
cmd "setblock 138 100 0 ae2:creative_energy_cell"; cmd "setblock 137 100 0 ae2:drive"; cmd "setblock 136 100 0 ae2:interface"
cmd "setblock 137 100 1 ae2:fluix_glass_cable"; cmd "setblock 137 100 2 ae2:fluix_glass_cable"
cmd "item replace block 137 100 0 container.0 with ae2:item_storage_cell_1k"
cmd "data merge block 137 100 0 {priority:10}"
w 20
c container 136 100 0 diamond 64 >/dev/null; w 40
me_online "network A is online" 101 100 2
me_online "network B is online" 137 100 2
cmd "setblock 101 100 3 extendedae:wireless_connect"; cmd "setblock 137 100 3 extendedae:wireless_connect"; w 20
same "before pairing, A holds none of B's diamonds" "$(me_count minecraft:diamond)" 0

section "extendedae: slice 3d wireless connector pair"
eae_hotbar_clear; eae_give 0 extendedae:wireless_tool; c select 1 >/dev/null
eae_use_at 101 100 3
same "the wireless tool binds the first connector" "$(eae_bar)" "Bound to X: 101, Y: 100, Z: 3"
check "the tool carries the bound position" "$(eae_held)" 'bind: {[^}]*pos: \[I; 101, 100, 3\]'
check "and a frequency" "$(eae_held)" 'freq: -\?[0-9]\+L'
eae_use_at 137 100 3
same "using it on the second connector connects them" "$(eae_bar)" "Connected to X: 101, Y: 100, Z: 3"
nocheck "and clears the tool" "$(eae_held)" 'bind'
eventually "the first connector turns connected" 10 10 "Test passed" eae_is 101 100 3 'extendedae:wireless_connect[connected=true]'
eventually "the second connector turns connected" 10 10 "Test passed" eae_is 137 100 3 'extendedae:wireless_connect[connected=true]'
check "the connector keeps its link frequency" "$(ae2say data get block 101 100 3)" 'freq: -\?[0-9]\+L'
same "the two networks are one grid" "$(eae_grid 137 100 2)" "$(eae_grid 101 100 2)"
same "A's terminal side sees B's 64 diamonds" "$(me_count minecraft:diamond)" 64
cmd "gamemode creative"; eae_hotbar_clear
eae_open_at 101 100 3; eae_origin 8 169; shot connector
same "the connector screen title" "$(eae_line_at connector 8 6)" "ME Wireless Connector"
same "its status is Working" "$(eae_line_at connector 8 20)" "Status: Working"
same "its power for 36 blocks" "$(eae_line_at connector 8 32)" "Power Usage: 129.01 AE/t"
check "its channels are out of 32" "$(eae_line_at connector 8 44)" '^Channel: [0-9]*/32$'
same "its screen names the other end" "$(eae_line_at connector 8 56)" "Position X: 137, Y: 100, Z: 3"
eae_give 0 ae2:speed_card; eae_give 1 ae2:energy_card 4
c click-slot 0 shift >/dev/null; w 5
check "a speed card is refused" "$(eae_inv)" '\b0=ae2:speed_card\*1'
c click-slot 1 shift >/dev/null; w 30; shot connector-cards
same "four energy cards go into its card slots" "$(eae_inv | grep -o '10000[0-3]=ae2:energy_card' | wc -l)" 4
same "and bring the power down" "$(eae_line_at connector-cards 8 32)" "Power Usage: 77.40 AE/t"
eae_click -10 16
check "the highlight button points at the other connector" "$(eae_bar)" 'highlighted at: \[137, 100, 3\].*36 blocks away'
c close >/dev/null

section "extendedae: slice 3d wireless tool failures"
eae_hotbar_clear; eae_give 0 extendedae:wireless_tool; c select 1 >/dev/null
eae_use_at 101 100 3; eae_use_at 101 100 3
same "the same connector twice is refused" "$(eae_bar)" "Can't connect to itself"
cmd "forceload add 1301 3"; cmd "fill 1298 99 1 1304 99 7 minecraft:stone"; cmd "setblock 1301 100 3 extendedae:wireless_connect"; w 20
eae_sneak_air; eae_use_at 101 100 3; eae_use_at 1301 100 3; w 20
[ "$(eae_bar)" = "The Wireless Node is too far" ] || eae_use_at 1301 100 3
same "a connector 1,200 blocks away is out of range" "$(eae_bar)" "The Wireless Node is too far"
cmd "setblock 1301 100 3 minecraft:air"; cmd "forceload remove 1301 3"
eae_sneak_air; eae_use_at 101 100 3
cmd "execute in minecraft:the_nether run forceload add 0 0 16 16"; w 20
cmd "execute in minecraft:the_nether run fill 4 99 4 12 99 12 minecraft:stone"
cmd "execute in minecraft:the_nether run fill 4 100 4 12 103 12 minecraft:air"
cmd "execute in minecraft:the_nether run setblock 8 100 6 extendedae:wireless_connect"
cmd "execute in minecraft:the_nether run tp @s 8.5 100 8.5"; w 60
c look-at block 8 100 6 >/dev/null; w 3; c interact 8 100 6 >/dev/null; w 10
same "a connector in another dimension is refused" "$(eae_bar)" "The Wireless Connectors must in the same dimension"
cmd "execute in minecraft:the_nether run forceload remove all"
cmd "execute in minecraft:overworld run tp @s 101.5 100 5.5"; w 60
eae_sneak_air
same "sneak-use in the air clears the tool" "$(eae_bar)" "The setting is cleared"
cmd "setblock 108 100 6 extendedae:wireless_connect"; cmd "setblock 110 100 6 extendedae:wireless_connect"; w 10
eae_use_at 108 100 6; cmd "setblock 108 100 6 minecraft:air"; w 5; eae_use_at 110 100 6
same "a bound connector that is gone is reported" "$(eae_bar)" "The Wireless Connector is missing"
cmd "setblock 110 100 6 minecraft:air"

section "extendedae: slice 3d breaking one end"
cmd "gamemode creative"; eae_hotbar_clear
eae_stand 137.5 100 5.5; c break 137 100 3 >/dev/null; w 10
eventually "the remaining connector turns off" 10 10 "Test passed" eae_is 101 100 3 'extendedae:wireless_connect[connected=false]'
nocheck "the networks are two grids again" "$(eae_grid 137 100 2)" "^$(eae_grid 101 100 2)\$"
same "A no longer sees B's diamonds" "$(me_count minecraft:diamond)" 0
cmd "gamemode creative"; eae_hotbar_clear
eae_open_at 101 100 3; eae_origin 8 169; shot connector-broken
same "its status is Remote Error" "$(eae_line_at connector-broken 8 20)" "Status: Remote Error"
same "it draws 1 AE/t" "$(eae_line_at connector-broken 8 32)" "Power Usage: 1.00 AE/t"
same "and uses no channel" "$(eae_line_at connector-broken 8 44)" "Channel: 0/32"
c close >/dev/null
cmd "setblock 137 100 3 extendedae:wireless_connect"; w 10
eae_give 0 extendedae:wireless_tool; c select 1 >/dev/null; eae_use_at 101 100 3; eae_use_at 137 100 3
eventually "a replaced connector pairs again" 10 10 "Test passed" eae_is 101 100 3 'extendedae:wireless_connect[connected=true]'

section "extendedae: slice 3d wireless hub and the advanced tool"
eae_hotbar_clear
cmd "setblock 100 100 1 extendedae:wireless_hub"
for i in 0 1 2 3 4 5 6 7 8; do
  cmd "setblock $((106 + 2 * i)) 100 10 extendedae:wireless_connect"; cmd "setblock $((106 + 2 * i)) 100 11 ae2:creative_energy_cell"
done
w 20
eae_give 0 extendedae:wireless_advanced_tool; c select 1 >/dev/null; eae_stand 110.5 100 14.5; eae_use_air
same "the advanced tool starts to add" "$(eae_bar)" "Swapped Mode to: §bAdd"
eae_use_at 106 100 10; eae_use_at 106 100 10
same "a connector is queued only once" "$(eae_bar)" "§4Cant add a duplicate connector"
eae_sneak_air
same "sneak-use in the air empties the queue" "$(eae_bar)" "Cleared all saved connections"
eae_use_at 100 100 1; eae_use_at 100 100 1; eae_use_at 100 100 1
same "the hub can be queued once per port" "$(eae_bar)" "Added to list X: 100, Y: 100, Z: 1"
eae_stand 110.5 100 14.5; eae_use_air
same "the next air use swaps to use" "$(eae_bar)" "Swapped Mode to: §dUse"
for x in 106 108 110; do
  eae_use_at $x 100 10
  same "the connector at $x connects to the hub" "$(eae_bar)" "Connected to X: 100, Y: 100, Z: 1"
done
w 30
HUB=$(ae2say data get block 100 100 1)
for i in 0 1 2; do check "hub port $i holds a link" "$HUB" "freq$i: -\\?[1-9]"; done
same "the first small network joins A" "$(eae_grid 106 100 11)" "$(eae_grid 101 100 2)"
same "the third small network joins A" "$(eae_grid 110 100 11)" "$(eae_grid 101 100 2)"
nocheck "an unlinked one does not" "$(eae_grid 112 100 11)" "^$(eae_grid 101 100 2)\$"
eae_open_at 100 100 1; eae_origin 8 169; shot hub
same "the hub screen title" "$(eae_line_at hub 8 6)" "ME Wireless Hub"
check "its power line" "$(eae_line_at hub 8 18)" '^Power Usage: [0-9.]* AE/t$'
check "its channel line" "$(eae_line_at hub 8 30)" '^Channel: [0-9]*/32$'
eae_click 63 52; w 30
check "the first port's button disconnects it" "$(ae2say data get block 100 100 1)" 'freq0: 0L'
nocheck "that network leaves" "$(eae_grid 106 100 11)" "^$(eae_grid 101 100 2)\$"
eventually "and its connector turns off" 10 10 "Test passed" eae_is 106 100 10 'extendedae:wireless_connect[connected=false]'
c close >/dev/null
c select 1 >/dev/null; eae_stand 110.5 100 14.5; eae_use_air
same "back to adding" "$(eae_bar)" "Swapped Mode to: §bAdd"
for _ in 1 2 3 4 5 6 7; do eae_use_at 100 100 1; done
eae_stand 110.5 100 14.5; eae_use_air
for x in 112 114 116 118 120 122; do eae_use_at $x 100 10; done
w 30
same "six more connectors fill the eight ports" "$(ae2say data get block 100 100 1 | grep -o 'freq[0-7]: -\?[1-9]' | wc -l)" 8
eae_use_at 106 100 10
same "a ninth connection is refused" "$(eae_bar)" "The Wireless Hub has no available ports"
HUB_LINKS=$(ae2say data get block 100 100 1 | grep -o 'freq[0-7]: -\?[0-9]*L' | sort | tr '\n' ' ')
TOOL_DATA=$(eae_held)
check "the advanced tool keeps the entry it could not use" "$TOOL_DATA" '100, 100, 1'
eae_stash 0 1

section "extendedae: slice 3d packing tape and package: a block"
for x in $(seq 102 114); do cmd "setblock $x 100 2 ae2:fluix_glass_cable"; done
cmd "setblock 105 100 3 ae2:pattern_provider"; w 10
put_pattern "105 100 3" 0 "1*minecraft:oak_log" "4*minecraft:oak_planks"
put_pattern "105 100 3" 5 "1*minecraft:birch_log" "4*minecraft:birch_planks"
cmd "data merge block 105 100 3 {priority:7,blocking:1b}"; w 20
cmd "gamemode survival"; eae_hotbar_clear; cmd "kill @e[type=item]"
eae_give 0 extendedae:me_packing_tape; c select 1 >/dev/null
eae_sneak_block x 105 100 3
check "the tape takes the pattern provider away" "$(eae_is 105 100 3 minecraft:air)" "Test passed"
check "the tape wears by one" "$(eae_held)" '"minecraft:damage": 1'
eae_stand 105.5 100 3.5; w 30
same "one package comes of it" "$(eae_have extendedae:package)" 1
check "and no item is left lying" "$(eae_dropped)" "Test failed"
same "no provider item" "$(eae_have ae2:pattern_provider)" 0
same "no loose pattern" "$(eae_have ae2:processing_pattern)" 0
c select extendedae:package >/dev/null; eae_stand 107.5 100 5.5; c look-at 107.5 100.0 3.5 >/dev/null; w 3
c interact 107 99 3 up >/dev/null; w 40
UNPACKED=$(ae2say data get block 107 100 3)
check "the package puts the provider down" "$(eae_is 107 100 3 ae2:pattern_provider)" "Test passed"
check "with its first pattern" "$UNPACKED" 'Slot: 0b, id: "ae2:processing_pattern"'
check "with its second pattern" "$UNPACKED" 'Slot: 5b, id: "ae2:processing_pattern"'
check "with its priority" "$UNPACKED" 'priority: 7'
check "with blocking mode" "$UNPACKED" 'blocking: 1b'
same "and the package is used up" "$(eae_have extendedae:package)" 0
me_online "the unpacked provider joins the grid" 107 100 3
cmd "setblock 104 100 3 ae2:1k_crafting_storage"; w 30
plan_begin 101 100 2 minecraft:oak_planks 4 >/dev/null
check "the grid plans with the unpacked pattern" "$(plan_wait 101 100 2 200)" 'minecraft:oak_log|0|0|:1'
cmd "setblock 104 100 3 minecraft:air"

section "extendedae: slice 3d packing tape and package: a cable part"
me_insert minecraft:cobblestone 64
eae_bus_cell 105 100 3 "4=ae2:cable_interface"
cmd 'data merge block 105 100 3 {p4:{nbt:{ghosts:"minecraft:cobblestone|0|0| 32;;;;;;;;",priority:5}}}'; w 60
check "the interface part stocks 32 cobblestone" "$(ae2say data get block 105 100 3)" 'count: 32.*id: "minecraft:cobblestone"'
c select 1 >/dev/null; cmd "kill @e[type=item]"; eae_sneak_west 105 100 3
nocheck "the tape takes the part off the cable" "$(ae2say data get block 105 100 3)" 'cable_interface'
check "the part's node is gone" "$(me_node 105 100 3 4)" 'no grid'
eae_stand 105.5 100 3.5; w 30
same "one package comes of it" "$(eae_have extendedae:package)" 1
check "and no item is left lying" "$(eae_dropped)" "Test failed"
same "no loose cobblestone" "$(eae_have minecraft:cobblestone)" 0
PACK=$(ae2say data get entity @s 'Inventory[{id:"extendedae:package"}].components')
check "the package holds the part" "$PACK" 'id: "ae2:cable_interface"'
check "its config" "$PACK" 'minecraft:cobblestone|0|0| 32'
check "and its stock" "$PACK" 'count: 32'
cmd 'setblock 107 100 3 minecraft:air'; cmd 'setblock 107 100 3 ae2:cable_bus{cable:"ae2:fluix_glass_cable"}'; cmd "setblock 105 100 3 minecraft:air"; w 10
c select extendedae:package >/dev/null; eae_stand 105.5 100 3.5; c look-at 107.38 100.5 3.5 >/dev/null; w 3
c interact 107 100 3 west >/dev/null; w 60
PART=$(ae2say data get block 107 100 3)
check "the package puts the part on the cable's west side" "$PART" 'p4: {.*ae2:cable_interface'
check "with its config and priority" "$PART" 'priority: 5'
check "and its stock" "$PART" 'count: 32'
me_online "the unpacked part joins the grid" 107 100 3 4
same "the package is used up" "$(eae_have extendedae:package)" 0
same "placing it opens no screen" "$(eae_title)" ""
c close >/dev/null; w 5

section "extendedae: slice 3d packing tape refusals"
cmd "setblock 109 100 3 ae2:charger"; w 10
c select 1 >/dev/null; w 5; cmd "kill @e[type=item]"; TAPE=$(eae_held)
check "the tape in hand has worn by two uses" "$TAPE" '"minecraft:damage": 2'
eae_sneak_block x 109 100 3
check "the tape leaves a charger alone" "$(eae_is 109 100 3 ae2:charger)" "Test passed"
check "nothing drops" "$(eae_dropped)" "Test failed"
same "and the tape does not wear" "$(eae_held)" "$TAPE"
cmd "setblock 109 100 3 minecraft:air"; eae_bus_cell 111 100 3 "4=ae2:storage_bus"; w 20
eae_sneak_west 111 100 3
check "a storage bus part is not packed" "$(ae2say data get block 111 100 3)" 'ae2:storage_bus'
check "and nothing drops for it" "$(eae_dropped)" "Test failed"
eae_sneak_west 107 100 3; eae_stand 107.5 100 3.5; w 20
same "the interface part is packed again" "$(eae_have extendedae:package)" 1
c select extendedae:package >/dev/null; eae_stand 109.5 100 3.5; c look-at 111.05 100.5 3.5 >/dev/null; w 3
c interact 111 100 3 west --sneak >/dev/null; w 20
check "a package does not replace an occupied side" "$(ae2say data get block 111 100 3)" 'ae2:storage_bus'
same "and is kept" "$(eae_have extendedae:package)" 1

section "extendedae: slice 3d pattern modifier"
eae_hotbar_clear
eae_give 0 extendedae:pattern_modifier
cmd 'item replace entity @s hotbar.1 with ae2:processing_pattern[minecraft:custom_data={"ae2:pattern":{in:["2*minecraft:iron_ingot|0|0|"],out:["1*minecraft:gold_ingot|0|0|"]}}]'
cmd 'item replace entity @s hotbar.2 with ae2:crafting_pattern[minecraft:custom_data={"ae2:pattern":{in:["1*minecraft:oak_planks|0|0|","1*minecraft:oak_planks|0|0|"],out:["4*minecraft:stick|0|0|"],grid:"0,3"}}]'
eae_give 3 ae2:blank_pattern
eae_mod_open; shot modifier
same "the modifier opens on the multiply page" "$(eae_line_at modifier 8 6)" "Pattern Modifier (Multiply Mode)"
eae_put 1 0; eae_put 2 1
eae_click 48 28
check "x10 makes 20 iron into 10 gold" "$(eae_held)" '20\*minecraft:iron_ingot.*10\*minecraft:gold_ingot'
eae_click 78 28
check "/2 makes 10 into 5" "$(eae_held)" '10\*minecraft:iron_ingot.*5\*minecraft:gold_ingot'
eae_click 78 28
check "/2 of an odd amount is refused" "$(eae_held)" '10\*minecraft:iron_ingot.*5\*minecraft:gold_ingot'
check "the crafting pattern is left alone" "$(eae_held)" 'in: \["1\*minecraft:oak_planks|0|0|", "1\*minecraft:oak_planks|0|0|"\]'
eae_click -12 16
eae_give 4 minecraft:iron_ingot; eae_give 5 minecraft:copper_ingot
eae_put 4 33; c click-slot 4 >/dev/null; w 4; eae_put 5 34; c click-slot 5 >/dev/null; w 4
eae_click 143 28
check "replace turns iron into copper" "$(eae_held)" 'in: \["10\*minecraft:copper_ingot|0|0|"\]'
eae_give 4 minecraft:oak_planks; eae_give 5 minecraft:oak_log
eae_put 4 33; c click-slot 4 >/dev/null; w 4; eae_put 5 34; c click-slot 5 >/dev/null; w 4
eae_click 143 28
check "a replacement with no recipe leaves the crafting pattern" "$(eae_held)" 'in: \["1\*minecraft:oak_planks|0|0|", "1\*minecraft:oak_planks|0|0|"\]'
eae_click -12 16
cmd 'item replace entity @s hotbar.1 with ae2:processing_pattern[minecraft:custom_data={"ae2:pattern":{in:["3*minecraft:cobblestone|0|0|"],out:["1*minecraft:stone|0|0|"]}}]'; w 5
eae_put 1 27; eae_put 3 28
check "the clone page takes the blank pattern" "$(eae_held)" 'blankPatternInv: \[{count: 1'
eae_click 87 43
check "clone writes a copy" "$(eae_held)" 'clonePatternInv: \[{components.*3\*minecraft:cobblestone'
nocheck "and uses the blank pattern up" "$(eae_held)" 'blankPatternInv'
eae_mod_open; w 40
same "a modifier with filled slots opens again" "$(eae_title)" "Pattern Modifier"
check "with its clone still in it" "$(eae_held)" 'clonePatternInv'
eae_click 148 28
check "clear blanks both patterns" "$(eae_held)" 'patternInv: \[{count: 1, Slot: 0, id: "ae2:blank_pattern"}, {count: 1, Slot: 1, id: "ae2:blank_pattern"}\]'
c close >/dev/null; w 10
MOD_DATA=$(eae_held)
eae_stash 0 0

section "extendedae: slice 3d extended crafting terminal"
cmd "gamemode survival"; eae_hotbar_clear
cmd "setblock 100 100 2 ae2:fluix_glass_cable"; cmd "setblock 99 100 2 ae2:fluix_glass_cable"
cmd 'setblock 98 100 2 ae2:cable_bus{cable:"ae2:fluix_glass_cable"}'; w 20
eae_give 0 extendedae:ex_crafting_terminal; c select 1 >/dev/null
eae_stand 98.5 100 4.5; c look-at 98.5 100.5 2.7 >/dev/null; w 3; c interact 98 100 2 south >/dev/null; w 30
check "the terminal part is placed by hand" "$(eae_ct_part)" 'extendedae:ex_crafting_terminal'
me_online "and joins the grid" 98 100 2 3
eae_hotbar_clear; eae_ct_open
same "using it opens its screen" "$(eae_widget 55 | grep -c .)" 1
shot ex-ct
eae_give 0 minecraft:oak_planks 4
c click-slot 0 >/dev/null; w 3; eae_ct_cell 0 right; eae_ct_cell 3 right; c click-slot 0 >/dev/null; w 8
eae_ct_result
check "crafting mode makes sticks" "$(eae_inv)" 'carried=minecraft:stick\*4'
c click-slot 1 >/dev/null; w 8
eae_give 2 minecraft:stone 3; eae_ct_tab 1
check "the stonecutter tab is kept on the part" "$(eae_ct_part)" '"x:craftingMode": "1"'
eae_put 2 55; w 8; eae_ct_choice 2; eae_ct_result
check "stonecutting gives two slabs" "$(eae_inv)" 'carried=minecraft:cobblestone_slab\*2'
check "for one stone" "$(eae_inv)" '100055=minecraft:stone\*2'
c click-slot 3 >/dev/null; w 8; eae_ct_cell 0; c click-slot 2 >/dev/null; w 8
eae_give 4 minecraft:netherite_upgrade_smithing_template; eae_give 5 minecraft:diamond_sword; eae_give 6 minecraft:netherite_ingot
eae_ct_tab 2; eae_put 4 55; eae_put 5 56; eae_put 6 57; w 8; eae_ct_result
check "smithing upgrades a diamond sword" "$(eae_inv)" 'carried=minecraft:netherite_sword\*1'
c click-slot 7 >/dev/null; w 8
cmd "xp set @s 0 levels"; cmd "xp set @s 0 points"
eae_ct_tab 3; eae_put_one 1 55
c click-at "$((OX + 141))" "$((CT_TOP + 19))" >/dev/null; w 5; c type Wand >/dev/null; w 15
check "the anvil's name is kept on the part" "$(eae_ct_part)" '"x:itemName": "Wand"'
eae_ct_result
check "with no levels and no fluid the rename is refused" "$(eae_inv)" '100055=minecraft:stick\*1 carried=-'
cmd "xp set @s 3 levels"; w 10; eae_ct_result
check "with levels it is taken" "$(eae_inv)" 'carried=minecraft:stick\*1'
c click-slot 8 >/dev/null; w 8
same "for one level" "$(eae_levels)" 2
WAND=$(ae2say data get entity @s 'Inventory[{Slot:8b}]')
check "and named Wand, with no damage or other component added" "$WAND" 'components: {"minecraft:custom_name": "Wand"}'
c close >/dev/null; w 5
# No mod here ships an experience fluid, so a world data pack tags water as one.
XPPACK="$GAME_DIR/saves/$WORLD/datapacks/eae3d_xp"
mkdir -p "$XPPACK/data/c/tags/fluid"
echo '{"pack":{"description":"test: water counts as experience","min_format":1,"max_format":999,"pack_format":999}}' > "$XPPACK/pack.mcmeta"
echo '{"values":["minecraft:water"]}' > "$XPPACK/data/c/tags/fluid/experience.json"
cmd "reload"; w 100
cmd 'item replace block 102 100 0 container.1 with ae2:fluid_storage_cell_1k[custom_data={"ae2:cell":{a:[L;1000L],k:["~minecraft:water|0|0|"]}}]'; w 30
eae_ct_open; eae_put_one 1 55; w 8; eae_ct_result
check "the rename is taken with experience fluid in the network" "$(eae_inv)" 'carried=minecraft:stick\*1'
c click-slot 7 >/dev/null; w 10
same "the player's levels are untouched" "$(eae_levels)" 2
check "and the network pays 140 mB (7 points at 20 mB)" "$(ae2say data get block 102 100 0)" 'a: \[L; 860L\], k: \["~minecraft:water|0|0|"\]'
eae_put_one 1 55; c close >/dev/null; w 10
rm -rf "$XPPACK"; cmd "reload"; w 100
cmd "item replace block 102 100 0 container.1 with minecraft:air"

section "extendedae: slice 3d wireless extended terminals"
cmd "gamemode creative"; eae_hotbar_clear
cmd "setblock 100 100 3 ae2:wireless_access_point[facing=south]"; w 30
me_online "the access point is online" 100 100 3
me_insert minecraft:emerald 5
cmd "setblock 113 100 3 ae2:pattern_provider"; w 20
eae_give 0 extendedae:wireless_ex_ct; eae_give 1 extendedae:wireless_ex_pat
eae_open_at 100 100 3; eae_origin 8 84
for s in 0 1; do
  c click-slot $s >/dev/null; w 3; eae_click 201 18; w 10; eae_click 201 76; c click-slot $s >/dev/null; w 5
done
check "the access point links the crafting terminal" "$(eae_inv_data 0)" '"ae2:link": \[I; 100, 100, 3\]'
check "and the pattern access terminal" "$(eae_inv_data 1)" '"ae2:link": \[I; 100, 100, 3\]'
c close >/dev/null; w 5
cmd "gamemode survival"; c select extendedae:wireless_ex_ct >/dev/null; eae_use_air
same "an uncharged terminal says so in survival" "$(eae_bar)" "Device is low on power."
cmd "gamemode creative"; w 5; eae_use_air; w 10
same "in range the wireless extended crafting terminal opens" "$(eae_title)" "Wireless Extended Crafting Terminal"
eae_ct_geom 0
eae_click 130 10; c type emerald >/dev/null; w 15; eae_click 16 26
check "it shows network A's items" "$(eae_inv)" 'carried=minecraft:emerald\*5'
eae_click 16 26; c close >/dev/null; w 5; eae_use_air; w 10; eae_ct_geom 0
eae_give 2 ae2:energy_card 2; eae_give 3 ae2:speed_card; eae_give 4 minecraft:stone 3
c click-slot 2 >/dev/null; w 2; eae_at 9 right; eae_at 10 right
same "it takes two energy cards" "$(eae_inv | grep -o '1000\(09\|10\)=ae2:energy_card' | wc -l)" 2
eae_ct_tab 1; eae_put 4 0; w 8; eae_ct_choice 2; eae_ct_result
check "its stonecutter mode works" "$(eae_inv)" 'carried=minecraft:cobblestone_slab\*2'
c click-slot 5 >/dev/null; w 8; c close >/dev/null; w 10
WCT=$(eae_inv_data 0)
check "the mode is saved on the item" "$WCT" 'craftingMode: "1"'
check "the chosen recipe is saved on the item" "$WCT" 'stonecuttingRecipe: "minecraft:cobblestone_slab'
check "the grid is saved on the item" "$WCT" '"ae2:craft_grid": \[{count: 2, id: "minecraft:stone"}'
check "the cards are saved on the item" "$WCT" '"ae2:upgrades": \["ae2:energy_card", "ae2:energy_card"\]'
c select extendedae:wireless_ex_pat >/dev/null; eae_use_air; w 20
same "the wireless extended pattern access terminal opens" "$(eae_title)" "Wireless Extended Pattern Access Terminal"
read -r OX OY _ <<< "$(eae_pat_geom ex)"; shot ex-pat
same "it lists network A's provider" "$(eae_line_at ex-pat 34 57)" "ME Pattern Provider"
eae_give 2 ae2:energy_card 2; c click-slot 2 >/dev/null; w 2; eae_at 0 right; eae_at 1 right; c close >/dev/null; w 10
check "it takes two energy cards" "$(eae_inv_data 1)" '"ae2:upgrades": \["ae2:energy_card", "ae2:energy_card"\]'
cmd "setblock 160 99 3 minecraft:stone"; eae_stand 160.5 100 3.5; w 20
c select extendedae:wireless_ex_pat >/dev/null; eae_use_air
same "out of range the pattern access terminal refuses" "$(eae_bar)" "Wireless Out Of Range."
c select extendedae:wireless_ex_ct >/dev/null; eae_use_air
same "out of range the crafting terminal refuses" "$(eae_bar)" "Wireless Out Of Range."
c tp 104 101 8 >/dev/null; w 20
WCT=$(eae_inv_data 0)
eae_stash 0 2

section "extendedae: slice 3d oversize interface"
eae_hotbar_clear
cmd 'item replace block 102 100 0 container.2 with ae2:item_storage_cell_64k[custom_data={"ae2:cell":{a:[L;4096L],k:["minecraft:cobblestone|0|0|"]}}]'
cmd 'item replace block 102 100 0 container.3 with ae2:fluid_storage_cell_64k[custom_data={"ae2:cell":{a:[L;100000L],k:["~minecraft:water|0|0|"]}}]'
cmd "setblock 108 100 1 extendedae:oversize_interface"; w 30
me_online "the oversize interface is online" 108 100 1
# North of it: the cable row runs along its south side.
eae_oversize_open(){ c close >/dev/null; c select 9 >/dev/null; eae_from_north 108 100 1; c interact 108 100 1 >/dev/null; w 15; eae_origin 8 169; }
# DY: in the amount screen, the "+1000" (-14) or "Set" (7) button beside the window's middle.
eae_amount_button(){ local x y; read -r x y <<< "$(c ui | python3 -c 'import json, sys; w, h = json.load(sys.stdin)["gui_size"]; print(int(w // 2), int(h // 2))')"; c click-at "$((x + 51))" "$((y + $1))" >/dev/null; w 6; }
eae_oversize_open
same "its screen title" "$(eae_title)" "ME Oversize Interface"
eae_give 0 minecraft:cobblestone; eae_give 1 minecraft:water_bucket
c click-slot 0 >/dev/null; w 3; eae_click 16 61; c click-slot 0 >/dev/null; w 3
c click-slot 1 >/dev/null; w 3; eae_click 34 61 right; c click-slot 1 >/dev/null; w 10
eae_click 16 43; w 8
same "the wrench opens the amount screen" "$(eae_title)" "Select Amount"
eae_amount_button -14; eae_amount_button -14; eae_amount_button 7; w 40
check "2,001 cobblestone is held to 1,024" "$(ae2say data get block 108 100 1)" 'ghosts: "minecraft:cobblestone|0|0| 1024;'
eae_origin 8 169; eae_click 34 43; w 8; c type 00 >/dev/null; w 5; eae_amount_button 7; w 60
eventually "it stocks 1,024 cobblestone and 64,000 mB of water" 20 10 "^minecraft:cobblestone:1024 ~minecraft:water:64000$" eae_stock 108 100 1
eae_origin 8 169; w 10; shot oversize; GW=$(eae_gui_width)
check "the screen draws the stored cobblestone" "$(eae_slot_look "$EVIDENCE_STEM-oversize.png" "$GW" "$((OX + 8))" "$((OY + 71))")" ' [1-9]'
check "and the stored water" "$(eae_slot_look "$EVIDENCE_STEM-oversize.png" "$GW" "$((OX + 26))" "$((OY + 71))")" ' [1-9]'
check "while the next cell is empty" "$(eae_slot_look "$EVIDENCE_STEM-oversize.png" "$GW" "$((OX + 44))" "$((OY + 71))")" ' 0$'
eae_hotbar_clear
eae_click 16 79
check "a click on the stored cell takes a stack" "$(eae_inv)" 'carried=minecraft:cobblestone\*64'
c click-slot 0 >/dev/null; w 6; eae_click 16 79 right
check "a right click takes half" "$(eae_inv)" 'carried=minecraft:cobblestone\*32'
c click-slot 1 >/dev/null; w 6; c key shift down >/dev/null; w 3; eae_click 16 79; c key shift up >/dev/null; w 10
same "a shift click moves a stack to the inventory" "$(eae_have minecraft:cobblestone)" 160
eae_click -10 36
eae_give 8 minecraft:cobblestone 40; c click-slot 8 >/dev/null; w 3; eae_click 16 61; c click-slot 8 >/dev/null; w 3
eventually "page 2 stocks its own cell" 20 10 "minecraft:cobblestone:1024 ~minecraft:water:64000 minecraft:cobblestone:40" eae_stock 108 100 1
eae_hotbar_clear; eae_click 16 79
check "a click on page 2's stored cell takes from it" "$(eae_inv)" 'carried=minecraft:cobblestone\*40'
c click-slot 0 >/dev/null; w 6; c close >/dev/null
cmd "setblock 108 99 1 minecraft:hopper[facing=down]"
eventually "a hopper below pulls cobblestone" 20 10 'minecraft:cobblestone' ae2say data get block 108 99 1 Items
cmd "setblock 108 99 1 minecraft:stone"
eventually "and the stock is refilled" 20 10 "minecraft:cobblestone:1024 ~minecraft:water:64000 minecraft:cobblestone:40" eae_stock 108 100 1
skip "oversize interface: a middle click opening the amount screen (menu screens receive left and right clicks only; the wrench is driven instead)"

section "extendedae: slice 3e silicon block"
eae_hotbar_clear; cmd "gamemode survival"
cmd "setblock 110 100 16 extendedae:silicon_block"; w 10
check "the block is in #c:storage_blocks/silicon" "$(eae_is 110 100 16 '#c:storage_blocks/silicon')" "Test passed"
eae_stand 110.5 100 18.5; c look-at block 110 100 16 >/dev/null; w 3
eae_give 0 minecraft:diamond_pickaxe; c select 1 >/dev/null
same "mined with a pickaxe it drops itself" "$(eae_break 110 100 16)" "extendedae:silicon_block*1"
eae_give 2 extendedae:silicon_block
check "the item is in #c:storage_blocks/silicon" "$(ae2say 'execute if items entity @s container.* #c:storage_blocks/silicon')" "Test passed"
# At the cable row's east end: the cutter connects on its sides, not its front or back.
cmd "setblock 115 100 2 extendedae:circuit_cutter"; w 20
cmd 'data merge block 115 100 2 {fluids:[{Fluid:"minecraft:water",Amount:1000}]}'
cmd "item replace block 115 100 2 container.0 with extendedae:silicon_block"
eventually "the circuit cutter makes 9 printed silicon of it" 40 10 'count: 9, Slot: 1b, id: "ae2:printed_silicon"' ae2say data get block 115 100 2
check "for 100 mB of water" "$(ae2say data get block 115 100 2)" 'Amount: 900'

section "extendedae: slice 3e fishbig"
cmd "gamemode creative"; eae_hotbar_clear; eae_give 0 extendedae:fishbig; c select 1 >/dev/null
# X FACING PX PZ: places fishbig at X 100 16 from the viewer at PX PZ.
eae_fish(){
  eae_stand "$3" 100 "$4"; c look-at "$1.5" 100.0 16.5 >/dev/null; w 5; c interact "$1" 99 16 up >/dev/null; w 10
  check "fishbig placed from the $2 faces $2" "$(eae_is "$1" 100 16 "extendedae:fishbig[facing=$2]")" "Test passed"
}
eae_fish 112 south 112.5 18.5
eae_fish 114 north 114.5 14.5
eae_fish 116 west 114.5 16.5
cmd "setblock 119 100 16 minecraft:water"; w 5
eae_fish 119 east 121.5 16.5
check "placed in water it is waterlogged" "$(eae_is 119 100 16 'extendedae:fishbig[waterlogged=true]')" "Test passed"
check "placed in air it is not" "$(eae_is 112 100 16 'extendedae:fishbig[waterlogged=false]')" "Test passed"
cmd "setblock 118 100 16 minecraft:air"; cmd "setblock 120 100 16 minecraft:air"
eae_hotbar_clear; eae_open_at 112 100 16
check "it has no screen" "$(c screen)" '"screen": *"playing"'

section "extendedae: slice 3d/3e state persists across kit_relaunch"
c close >/dev/null; c tp 104 101 8 >/dev/null; w 40
CT_PART=$(eae_ct_part); STOCK=$(eae_stock 108 100 1)
kit_relaunch
c tp 104 101 8 >/dev/null; w 100
eventually "after the restart the connector pair is still connected" 20 10 "Test passed" eae_is 101 100 3 'extendedae:wireless_connect[connected=true]'
eventually "and still one grid" 20 10 "^$(eae_grid 101 100 2)\$" eae_grid 137 100 2
cmd "gamemode creative"; eae_open_at 101 100 3; eae_origin 8 169; shot connector-restart
same "its status is Working" "$(eae_line_at connector-restart 8 20)" "Status: Working"
c close >/dev/null
same "the hub keeps its eight links" "$(ae2say data get block 100 100 1 | grep -o 'freq[0-7]: -\?[0-9]*L' | sort | tr '\n' ' ')" "$HUB_LINKS"
same "the advanced tool keeps its queue" "$(eae_inv_data 10)" "$TOOL_DATA"
same "the pattern modifier keeps its inventories" "$(eae_inv_data 9)" "$MOD_DATA"
same "the wireless terminal keeps its settings" "$(eae_inv_data 11)" "$WCT"
check "the extended terminal part was in anvil mode" "$CT_PART" '"x:craftingMode": "3"'
same "and keeps its mode and name" "$(eae_ct_part)" "$CT_PART"
eae_hotbar_clear; eae_ct_open
check "and its grid" "$(eae_inv)" '100055=minecraft:stick\*1'
c close >/dev/null
same "the oversize interface keeps its stock" "$(eae_stock 108 100 1)" "$STOCK"
cmd "gamemode survival"; eae_hotbar_clear; eae_give 0 minecraft:diamond_pickaxe; c select 1 >/dev/null
cmd "kill @e[type=item]"; eae_from_north 108 100 1
same "breaking it drops the stock as items, with itself" "$(eae_break 108 100 1)" "extendedae:oversize_interface*1 minecraft:cobblestone*1064"
cmd "kill @e[type=item]"; cmd "gamemode creative"; eae_hotbar_clear; c tp 104 101 8 >/dev/null; w 10

section "extendedae: slice 3d/3e recipes"
skip "slices 3d/3e: crafting-table recipes are not driven (sunrise-ctl has no recipe-craft command)"

section "extendedae: slices 3a to 3c"
skip "slices 3a to 3c: one check each as PARITY.md lists them is not part of this suite yet"
