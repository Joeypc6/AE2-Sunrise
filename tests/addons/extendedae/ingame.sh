#!/bin/bash
# shellcheck disable=SC2086
# ExtendedAE in-game test suite; runs via tests/ingame.sh against a local singleplayer game only.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  exec "$(cd "$(dirname "$0")/../../.." && pwd)/tests/ingame.sh" "$0"
fi
. "$KIT_ROOT/tests/ae2/lib.sh"

# X Y Z SIDE=part ...: a cable bus holding a cable (EAE_CABLE, fluix glass by default) and those parts (sides 0 down, 1 up, 2 north, 3 south, 4 west, 5 east).
eae_bus_cell(){
  local at="$1 $2 $3" nbt="cable:\"${EAE_CABLE:-ae2:fluix_glass_cable}\"" p; shift 3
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

section "extendedae: slice 3a fixture: a fresh network with a smart cable trunk and nine cable bus cells"
# Row A (z 25): tag storage 26, mod storage 29, precise storage 32, tag export 35, mod export 38. Row B (z 23): precise export 29, threshold export 32, emitter 35, plane 38. Each part is on the west side; its chest (or lamp, or air) is at x-1.
E3_TAG_ST="26 25"; E3_MOD_ST="29 25"; E3_PRE_ST="32 25"; E3_TAG_EX="35 25"; E3_MOD_EX="38 25"
E3_PRE_EX="29 23"; E3_THR_EX="32 23"; E3_EMIT="35 23"; E3_PLANE="38 23"
pad 20 15 40 45 100
c tp 28 101 28 >/dev/null; w 20
me_network 24 100 20
for z in 21 22 23; do cmd "setblock 25 100 $z ae2:fluix_smart_cable"; done
for x in $(seq 25 38); do cmd "setblock $x 100 24 ae2:fluix_smart_cable"; done
EAE_CABLE=ae2:fluix_smart_cable
me_online "the slice 3a fixture controller is online" $ME_CONTROLLER
E3_DIRT=$(python3 -c 'print(",".join("{Slot:%db,id:\"minecraft:dirt\",count:64}" % i for i in range(27)))')
# X Z: an empty chest west of the cell at X Z.
e3_chest(){ cmd "setblock $(($1 - 1)) 100 $2 minecraft:air"; cmd "setblock $(($1 - 1)) 100 $2 minecraft:chest"; }
# X Z: that chest full of dirt, so nothing else goes in and the network lists none of what it held.
e3_park(){ e3_chest "$@"; cmd "data merge block $(($1 - 1)) 100 $2 {Items:[$E3_DIRT]}"; }
# X Z PART: a cable bus cell with the part on its west side and an empty chest beside it.
e3_cell(){ eae_bus_cell "$1" 100 "$2" "4=extendedae:$3"; e3_chest "$1" "$2"; w 15; }
# X Z: the item names in the chest west of the cell.
e3_items(){ c container "$(($1 - 1))" 100 "$2" | python3 -c 'import json, sys; print(" ".join(sorted({s["item"] for s in json.load(sys.stdin).get("slots", []) if s})))'; }
# X Z: the cell's block data.
e3_data(){ ae2say data get block "$1" 100 "$2"; }
# X Z [up]: opens the cell's west part from the east (aim 100.74 clears the cable core); "up" opens its up part from above.
e3_open(){
  if [ "${3:-}" = up ]; then eae_open_up "$1" 100 "$2"; return; fi
  c tp "$(($1 + 1)).5" 100 "$2.5" >/dev/null; w 5; c look-at "$1.19" 100.74 "$2.5" >/dev/null; w 3; c interact "$1" 100 "$2" >/dev/null; w 10
}
# HEIGHT: "ox oy" of the open part screen, from the first inventory slot (inventory x 8, y HEIGHT - 82).
e3_origin(){
  c ui | python3 -c '
import json, sys
w = next((w for w in json.load(sys.stdin)["widgets"] if w["id"] == "slot-9"), None)
print(int(w["bounds"][0] - 8), int(w["bounds"][1] - (float(sys.argv[1]) - 82))) if w else print()' "$1"
}
# SLOT1 SLOT2: "yes" when the open menu has exactly the part's card slots (100072...) and nothing else.
e3_cards(){ c screen | python3 -c '
import json, sys
print(" ".join(str(s["slot"] - 100000) for s in json.load(sys.stdin)["slots"] if s["slot"] >= 100000))'; }
# X Z HEIGHT CX CY TEXT [clear]: opens the cell's text screen, clicks the box at CX CY (from the screen corner), types, presses Enter and closes.
e3_text(){
  local ox oy
  e3_open "$1" "$2"; read -r ox oy <<< "$(e3_origin "$3")"
  [ -n "$ox" ] || { no "the text screen of $1 $2 opened" "$(c screen | head -c 300)"; c close >/dev/null; return 1; }
  if [ "${7:-}" = clear ]; then c click-at "$((ox + $4))" "$((oy + $5))" right >/dev/null; w 2; else c click-at "$((ox + $4))" "$((oy + $5))" >/dev/null; w 2; fi
  if [ -n "$6" ]; then c type "$6" >/dev/null; w 3; fi
  c key enter tap >/dev/null; w 6
  c close >/dev/null; w 5
}
# X Z HEIGHT CX CY HOTBAR ITEM N [Y]: sets the config cell at CX CY (from the screen corner) from a stack of N ITEM held in the cursor.
e3_ghost(){
  local ox oy
  cmd "item replace entity @s hotbar.$6 with $7 $8"; w 3
  e3_open "$1" "$2" "${9:-}"; read -r ox oy <<< "$(e3_origin "$3")"
  [ -n "$ox" ] || { no "the screen of $1 $2 opened for a config cell" "$(c screen | head -c 300)"; c close >/dev/null; return 1; }
  c click-slot "$6" >/dev/null; w 2; c click-at "$((ox + $4))" "$((oy + $5))" >/dev/null; w 2; c click-slot "$6" >/dev/null; w 3
  c close >/dev/null; w 3
  cmd "item replace entity @s hotbar.$6 with minecraft:air"
}
# X Z HEIGHT BX BY [N] [right]: opens the screen and presses the toolbar button at BX BY (from the screen corner) N times, 6 ticks apart.
e3_press(){
  local ox oy i
  e3_open "$1" "$2" "${8:-}"; read -r ox oy <<< "$(e3_origin "$3")"
  [ -n "$ox" ] || { no "the screen of $1 $2 opened for a button" "$(c screen | head -c 300)"; c close >/dev/null; return 1; }
  for i in $(seq 1 "${6:-1}"); do c click-at "$((ox + $4))" "$((oy + $5))" ${7:+$7} >/dev/null; w 6; done
  c close >/dev/null; w 5
}
# An empty 64k cell in the drive: the network holds nothing until the next inserts.
e3_reset(){ cmd "item replace block $ME_DRIVE container.0 with ae2:item_storage_cell_64k"; w 20; }
# X Z N: waits for the cell's chest to hold at least N items, 20 ticks at a time for up to 1200 ticks; prints the total.
e3_wait_chest(){ local n i; for i in $(seq 1 60); do n=$(eae_count "$(($1 - 1))" 100 "$2"); [ "$n" -ge "$3" ] && break; w 20; done; echo "$n"; }
# X Z Y: the block state of the block west of the cell.
e3_front(){ c block "$(($1 - 1))" 100 "$2" | python3 -c 'import json, sys; print(json.load(sys.stdin)["state"])'; }
# CARD N X Z: N copies of an ae2 card in the cell's first card slots (part slot 72 is the west part's first).
e3_cards_put(){
  local card=$1 n=$2 items="" i
  for i in $(seq 0 $((n - 1))); do items="$items{Slot:$((72 + i))b,id:\"$card\",count:1},"; done
  cmd "data merge block $3 100 $4 {Items:[${items%,}]}"; w 5
}

section "extendedae: slice 3a tag storage bus: whitelist, blacklist and wildcard written by the screen"
e3_reset
e3_cell $E3_TAG_ST tag_storage_bus
me_online "the tag storage bus is on the network" 26 100 25 4
check "the cable bus holds the tag storage bus on its west side" "$(e3_data $E3_TAG_ST)" 'id: "extendedae:tag_storage_bus"'
e3_open $E3_TAG_ST
same "the tag storage bus menu has 2 card slots, 72 and 73" "$(e3_cards)" "72 73"
read -r TOX TOY _ <<< "$(e3_origin 207)"
same "the tag storage screen is 207 high (the inventory sits 125 below its top)" "$TOY" 46
shot eae3-tag-storage
c close >/dev/null; w 3
e3_text $E3_TAG_ST 207 88 39 "c:ingots"
check "the whitelist box wrote x:oreExp c:ingots" "$(e3_data $E3_TAG_ST)" 'x:oreExp": "c:ingots"'
me_insert minecraft:iron_ingot 16 || no "16 iron went into storage" "$(me_iface_items)"
eventually "the whitelisted iron ingots land in the bus's chest" 20 10 "^16$" eae_count 25 100 25
me_insert minecraft:cobblestone 16 || no "16 cobblestone went into storage" "$(me_iface_items)"
w 20
same "cobblestone is not whitelisted, so the chest still holds 16" "$(eae_count 25 100 25)" 16
e3_text $E3_TAG_ST 207 88 79 "c:ingots/gold"
check "the blacklist box wrote x:oreExp2 c:ingots/gold" "$(e3_data $E3_TAG_ST)" 'x:oreExp2": "c:ingots/gold"'
me_insert minecraft:gold_ingot 16 || no "16 gold went into storage" "$(me_iface_items)"
w 20
same "blacklisted gold stays out of the chest" "$(eae_count 25 100 25)" 16
me_insert minecraft:iron_ingot 16 || no "16 more iron went into storage" "$(me_iface_items)"
eventually "iron still passes with gold blacklisted" 20 10 "^32$" eae_count 25 100 25
e3_text $E3_TAG_ST 207 88 39 "c:ingots/*" clear
e3_text $E3_TAG_ST 207 88 79 "" clear
TAG_DATA=$(e3_data $E3_TAG_ST)
check "the wildcard whitelist is saved" "$TAG_DATA" 'x:oreExp": "c:ingots/\*"'
nocheck "the cleared blacklist is empty" "$TAG_DATA" 'x:oreExp2": "c:ingots/gold"'
me_insert minecraft:iron_ingot 16 || no "16 iron went into storage for the wildcard" "$(me_iface_items)"
eventually "the wildcard c:ingots/* passes iron" 20 10 "^48$" eae_count 25 100 25
me_insert minecraft:cobblestone 16 || no "16 cobblestone went into storage" "$(me_iface_items)"
w 20
same "the wildcard keeps cobblestone out" "$(eae_count 25 100 25)" 48
e3_reset
same "the network lists the chest's 48 whitelisted iron" "$(me_count minecraft:iron_ingot)" 48
e3_cards_put ae2:inverter_card 1 $E3_TAG_ST
w 20
same "with an inverter card in slot 72 that iron is no longer listed" "$(me_count minecraft:iron_ingot)" 0
e3_cards_put ae2:air 0 $E3_TAG_ST
e3_park $E3_TAG_ST

section "extendedae: slice 3a mod storage bus: modid"
e3_reset
e3_cell $E3_MOD_ST mod_storage_bus
me_online "the mod storage bus is on the network" 29 100 25 4
e3_open $E3_MOD_ST
same "the mod storage bus menu has 2 card slots" "$(e3_cards)" "72 73"
read -r MOX MOY _ <<< "$(e3_origin 142)"
same "the mod storage screen is 142 high" "$MOY" 79
shot eae3-mod-storage
c close >/dev/null; w 3
e3_text $E3_MOD_ST 142 68 33 "ae2"
check "the modid box wrote x:modid ae2" "$(e3_data $E3_MOD_ST)" 'x:modid": "ae2"'
me_insert ae2:certus_quartz_crystal 16 || no "16 certus quartz went into storage" "$(me_iface_items)"
eventually "an ae2 item goes into the mod bus's chest" 20 10 "^16$" eae_count 28 100 25
me_insert minecraft:cobblestone 16 || no "16 cobblestone went into storage" "$(me_iface_items)"
me_insert minecraft:iron_ingot 16 || no "16 iron went into storage" "$(me_iface_items)"
w 20
same "minecraft items stay out of the chest" "$(eae_count 28 100 25)" 16
e3_park $E3_MOD_ST

section "extendedae: slice 3a precise storage bus: config amount and the storage modes"
e3_reset
e3_cell $E3_PRE_ST precise_storage_bus
me_online "the precise storage bus is on the network" 32 100 25 4
e3_open $E3_PRE_ST
same "the precise storage bus menu has 4 card slots" "$(e3_cards)" "72 73 74 75"
read -r POX POY _ <<< "$(e3_origin 256)"
same "the precise storage screen is 256 high" "$POY" 22
shot eae3-precise-storage
c close >/dev/null; w 3
e3_ghost $E3_PRE_ST 256 16 42 7 minecraft:iron_ingot 10
check "config cell 0 holds iron with amount 10" "$(e3_data $E3_PRE_ST)" 'ghosts: "minecraft:iron_ingot|0|0| 10;'
me_insert minecraft:iron_ingot 64 || no "64 iron went into storage" "$(me_iface_items)"
eventually "the precise bus's chest takes exactly the 10 configured" 20 10 "^10$" eae_count 31 100 25
same "the other 54 iron are in storage, so the network lists all 64" "$(me_count minecraft:iron_ingot)" 64
e3_reset
same "storage mode DEFAULT lists the chest's 10 iron" "$(me_count minecraft:iron_ingot)" 10
e3_press $E3_PRE_ST 256 -12 116 2
check "two presses of the mode button set x:storageMode 2 (GREATER)" "$(e3_data $E3_PRE_ST)" 'x:storageMode": "2"'
same "GREATER with 10 stored and the threshold 10 lists none of the chest's iron" "$(me_count minecraft:iron_ingot)" 0
e3_press $E3_PRE_ST 256 -12 116 1
check "a third press sets x:storageMode 3 (EQUAL)" "$(e3_data $E3_PRE_ST)" 'x:storageMode": "3"'
same "EQUAL lists the chest's 10 iron" "$(me_count minecraft:iron_ingot)" 10
shot eae3-precise-storage-equal
e3_park $E3_PRE_ST

section "extendedae: slice 3a tag and mod export buses"
e3_reset
e3_cell $E3_TAG_EX tag_export_bus
me_online "the tag export bus is on the network" 35 100 25 4
e3_open $E3_TAG_EX
same "the tag export bus menu has 4 card slots" "$(e3_cards)" "72 73 74 75"
read -r EOX EOY _ <<< "$(e3_origin 209)"
same "the tag export screen is 209 high" "$EOY" 45
shot eae3-tag-export
c close >/dev/null; w 3
e3_text $E3_TAG_EX 209 88 39 "c:ingots"
check "the tag export whitelist wrote x:oreExp c:ingots" "$(e3_data $E3_TAG_EX)" 'x:oreExp": "c:ingots"'
e3_cards_put ae2:speed_card 4 $E3_TAG_EX
for it in minecraft:iron_ingot minecraft:gold_ingot minecraft:cobblestone minecraft:oak_log ae2:certus_quartz_crystal ae2:fluix_crystal; do me_insert $it 64 || no "64 $it went into storage" "$(me_iface_items)"; done
TAG_OUT=$(e3_wait_chest $E3_TAG_EX 64)
echo "  the tag export bus chest holds $TAG_OUT"
same "the tag export bus moved at least 64 ingots" "$([ "$TAG_OUT" -ge 64 ] && echo yes || echo no)" yes
same "and only iron and gold (no cobblestone, log or ae2 item)" "$(e3_items $E3_TAG_EX)" "minecraft:gold_ingot minecraft:iron_ingot"
same "cobblestone was not exported: the network still holds its 64" "$(me_count minecraft:cobblestone)" 64
e3_park $E3_TAG_EX
e3_cell $E3_MOD_EX mod_export_bus
me_online "the mod export bus is on the network" 38 100 25 4
e3_text $E3_MOD_EX 144 68 33 "ae2"
check "the mod export bus wrote x:modid ae2" "$(e3_data $E3_MOD_EX)" 'x:modid": "ae2"'
e3_cards_put ae2:speed_card 4 $E3_MOD_EX
MOD_OUT=$(e3_wait_chest $E3_MOD_EX 64)
echo "  the mod export bus chest holds $MOD_OUT"
same "the mod export bus moved at least 64 items" "$([ "$MOD_OUT" -ge 64 ] && echo yes || echo no)" yes
same "and only ae2 items" "$(e3_items $E3_MOD_EX | tr ' ' '\n' | grep -vc '^ae2:')" 0
e3_park $E3_MOD_EX

section "extendedae: slice 3a precise export bus: exact and batch amounts"
e3_reset
me_insert minecraft:cobblestone 64 || no "64 cobblestone went into storage" "$(me_iface_items)"
e3_cell $E3_PRE_EX precise_export_bus
me_online "the precise export bus is on the network" 29 100 23 4
e3_open $E3_PRE_EX
same "the precise export bus menu has 5 card slots" "$(e3_cards)" "72 73 74 75 76"
read -r XOX XOY _ <<< "$(e3_origin 251)"
same "the precise export screen is 251 high" "$XOY" 24
shot eae3-precise-export
c close >/dev/null; w 3
e3_ghost $E3_PRE_EX 251 16 37 7 minecraft:cobblestone 7
check "config cell 0 holds cobblestone with amount 7" "$(e3_data $E3_PRE_EX)" 'ghosts: "minecraft:cobblestone|0|0| 7;'
PRE_X=$(e3_wait_chest $E3_PRE_EX 7)
w 60
PRE_X=$(eae_count 28 100 23)
echo "  EXACT: the chest holds $PRE_X cobblestone"
same "EXACT moves whole sevens only (and at least one)" "$([ "$PRE_X" -ge 7 ] && [ $((PRE_X % 7)) -eq 0 ] && echo yes || echo no)" yes
e3_chest $E3_PRE_EX
e3_press $E3_PRE_EX 251 -12 36 1
check "the mode button set x:mode 1 (BATCH)" "$(e3_data $E3_PRE_EX)" 'x:mode": "1"'
e3_cards_put ae2:speed_card 4 $E3_PRE_EX
SEVENS=yes; LAST=0
for _ in 1 2 3 4 5 6 7 8; do
  w 5; N=$(eae_count 28 100 23)
  [ $((N % 7)) -eq 0 ] || SEVENS=no
  echo "  BATCH + 4 speed cards: chest $N (+$((N - LAST)))"; LAST=$N
done
same "BATCH with 4 speed cards still moves multiples of 7 every sample" "$SEVENS" yes
same "BATCH moved cobblestone" "$([ "$LAST" -ge 7 ] && echo yes || echo no)" yes
e3_park $E3_PRE_EX

section "extendedae: slice 3a threshold export bus: oak logs above or below 32"
e3_reset
me_insert minecraft:oak_log 64 || no "64 oak logs went into storage" "$(me_iface_items)"
e3_cell $E3_THR_EX threshold_export_bus
me_online "the threshold export bus is on the network" 32 100 23 4
e3_open $E3_THR_EX
same "the threshold export bus menu has 5 card slots" "$(e3_cards)" "72 73 74 75 76"
shot eae3-threshold-export
c close >/dev/null; w 3
e3_ghost $E3_THR_EX 251 16 37 7 minecraft:oak_log 32
check "config cell 0 holds oak logs with amount 32" "$(e3_data $E3_THR_EX)" 'ghosts: "minecraft:oak_log|0|0| 32;'
THR_CHEST=$(e3_wait_chest $E3_THR_EX 33)
w 100
THR_CHEST=$(eae_count 31 100 23); THR_NET=$(me_count minecraft:oak_log)
echo "  GREATER: the chest holds $THR_CHEST and the network $THR_NET"
same "GREATER exports until the network is below 32 (31 or fewer left)" "$([ "$THR_NET" -le 31 ] && [ "$THR_NET" -ge 24 ] && echo yes || echo no)" yes
same "and the chest holds what left the network" "$((THR_CHEST + THR_NET))" 64
e3_reset
e3_chest $E3_THR_EX
e3_press $E3_THR_EX 251 -12 36 1
check "the mode button set x:cmod 1 (LOWER)" "$(e3_data $E3_THR_EX)" 'x:cmod": "1"'
me_insert minecraft:oak_log 64 || no "64 oak logs went into storage" "$(me_iface_items)"
w 200
same "LOWER exports nothing while the network holds 64 (more than 32)" "$(eae_count 31 100 23)" 0
e3_reset
me_insert minecraft:oak_log 30 || no "30 oak logs went into storage" "$(me_iface_items)"
LOW_OUT=$(e3_wait_chest $E3_THR_EX 1)
echo "  LOWER with 30 in the network: the chest holds $LOW_OUT"
same "LOWER exports once the network holds 30 (at most 32)" "$([ "$LOW_OUT" -ge 1 ] && echo yes || echo no)" yes
e3_park $E3_THR_EX

section "extendedae: slice 3a threshold level emitter: hysteresis and emit mode"
e3_reset
me_insert minecraft:iron_ingot 64 || no "64 iron went into storage" "$(me_iface_items)"
# The emitter sits on the up side, driven through its screen and read by its saved emit_on (a lamp beside a cable bus emitter never lit in this kit, not even for ae2:energy_level_emitter).
eae_bus_cell 35 100 23 "1=extendedae:threshold_level_emitter"
w 20
e3_open $E3_EMIT up
same "the up emitter menu shows 1 card slot (part slot 19; the config cell is not a visible slot)" "$(e3_cards)" "19"
read -r LOX LOY _ <<< "$(e3_origin 184)"
same "the emitter screen is 184 high" "$LOY" 58
shot eae3-emitter
c close >/dev/null; w 3
e3_ghost $E3_EMIT 184 145 55 7 minecraft:iron_ingot 1 up
check "the emitter's config cell holds iron" "$(e3_data $E3_EMIT)" 'p1: {nbt: {[^}]*ghosts: "minecraft:iron_ingot|0|0|'
e3_text $E3_EMIT 184 61 40 "40"
e3_text $E3_EMIT 184 61 75 "20"
EMIT=$(e3_data $E3_EMIT)
check "the upper box wrote x:upperValue 40" "$EMIT" 'x:upperValue": "40"'
check "the lower box wrote x:lowerValue 20" "$EMIT" 'x:lowerValue": "20"'
# G: the interface holds G iron out of the network, so the network keeps 64 - G.
e3_hold(){
  cmd "data merge block $ME_IFACE {ghosts:\"minecraft:iron_ingot|0|0| $1;;;;;;;;\"}"
  eventually "the interface holds $1 iron, leaving $((64 - $1)) in the network" 10 20 "^$1$" eae_count $ME_IFACE
  w 40
}
e3_emit(){ e3_data $E3_EMIT | grep -o 'p1: {nbt: {[^}]*' | grep -o 'emit_on: [01]L'; }
w 40
check "64 iron: the emitter reads on (emit_on 1)" "$(e3_emit)" "emit_on: 1L"
e3_hold 34
check "30 iron: still on (hysteresis)" "$(e3_emit)" "emit_on: 1L"
e3_hold 45
check "19 iron: off" "$(e3_emit)" "emit_on: 0L"
e3_hold 34
check "30 iron again: still off" "$(e3_emit)" "emit_on: 0L"
e3_hold 24
check "40 iron: on" "$(e3_emit)" "emit_on: 1L"
e3_press $E3_EMIT 184 -12 16 1 "" up
check "the emit mode button sets below" "$(e3_data $E3_EMIT)" 'p1: {nbt: {[^}]*below: 1'
w 40
check "emit mode flipped, 40 iron: off (inverted)" "$(e3_emit)" "emit_on: 0L"
e3_hold 0
check "flipped, 64 iron: off" "$(e3_emit)" "emit_on: 0L"
e3_hold 45
check "flipped, 19 iron: on" "$(e3_emit)" "emit_on: 1L"
e3_hold 34
check "flipped, 30 iron: still on (hysteresis inverted)" "$(e3_emit)" "emit_on: 1L"
e3_hold 24
check "flipped, 40 iron: off" "$(e3_emit)" "emit_on: 0L"
e3_hold 34
check "flipped, back to 30 iron: still off" "$(e3_emit)" "emit_on: 0L"
e3_hold 45
e3_hold 34
check "flipped, 19 then 30 iron: on again" "$(e3_emit)" "emit_on: 1L"

section "extendedae: slice 3a active formation plane: place, drop and inverter"
cmd 'data merge block '"$ME_IFACE"' {ghosts:";;;;;;;;"}'; w 40
e3_reset
for it in minecraft:cobblestone minecraft:oak_log minecraft:iron_ingot; do me_insert $it 64 || no "64 $it went into storage" "$(me_iface_items)"; done
e3_cell $E3_PLANE active_formation_plane
cmd "setblock 37 100 23 minecraft:air"
me_online "the active formation plane is on the network" 38 100 23 4
e3_open $E3_PLANE
same "the plane menu has 5 card slots" "$(e3_cards)" "72 73 74 75 76"
read -r FOX FOY _ <<< "$(e3_origin 251)"
same "the plane screen is 251 high" "$FOY" 24
shot eae3-plane
c close >/dev/null; w 3
e3_ghost $E3_PLANE 251 16 37 7 minecraft:cobblestone 1
check "the plane's config cell 0 holds cobblestone" "$(e3_data $E3_PLANE)" 'ghosts: "minecraft:cobblestone|0|0|'
eventually "place mode puts a cobblestone block in front of the plane" 20 10 "cobblestone" e3_front $E3_PLANE
same "and takes one cobblestone from the network" "$(me_count minecraft:cobblestone)" 63
cmd "setblock 37 100 23 minecraft:air"
e3_cards_put ae2:speed_card 1 $E3_PLANE
e3_press $E3_PLANE 251 -12 56 1
check "the place button sets drop mode (drop_items)" "$(e3_data $E3_PLANE)" 'drop_items: 1'
w 5
c tp 30 101 36 >/dev/null; w 60
DROP_NET=$(me_count minecraft:cobblestone)
echo "  drop mode: the network holds $DROP_NET cobblestone"
DROPPED=$((63 - DROP_NET))
same "drop mode moves cobblestone from the network in multiples of 8" "$([ "$DROPPED" -ge 8 ] && [ $((DROPPED % 8)) -eq 0 ] && echo yes || echo no)" yes
ITEMS=$(c entities | python3 -c '
import json, sys
d = json.load(sys.stdin)
es = d.get("entities", d if isinstance(d, list) else [])
print(sum(e["item"]["count"] for e in es if e.get("kind") == "item" and e["item"]["item"] == "minecraft:cobblestone"))' 2>/dev/null)
echo "  cobblestone items on the ground: $ITEMS"
same "the dropped cobblestone lies in front of the plane (in eights, at least what the count saw leave)" "$([ "$ITEMS" -ge "$DROPPED" ] && [ $((ITEMS % 8)) -eq 0 ] && echo yes || echo no)" yes
cmd "kill @e[type=item]"
e3_cards_put ae2:inverter_card 1 $E3_PLANE
e3_press $E3_PLANE 251 -12 56 1
nocheck "the place button is back to place mode" "$(e3_data $E3_PLANE)" 'drop_items: 1'
cmd "setblock 37 100 23 minecraft:air"
eventually "the inverter plane places a block that is not cobblestone (an oak log)" 30 10 "oak_log" e3_front $E3_PLANE
nocheck "and that block is not cobblestone" "$(e3_front $E3_PLANE)" "cobblestone"

section "extendedae: slice 3a state persists across kit_relaunch"
e3_hold 45
same "before the restart the flipped emitter is on at 19 iron" "$(e3_emit)" "emit_on: 1L"
e3_chest $E3_TAG_ST; e3_chest $E3_MOD_ST
w 10
kit_relaunch
c tp 28 101 28 >/dev/null; w 100
for u in "tag_storage_bus 26 25" "mod_storage_bus 29 25" "precise_storage_bus 32 25" "tag_export_bus 35 25" "mod_export_bus 38 25" "precise_export_bus 29 23" "threshold_export_bus 32 23" "active_formation_plane 38 23"; do
  set -- $u
  check "after the restart the cell keeps its $1 id" "$(e3_data $2 $3)" "id: \"extendedae:$1\""
  me_online "after the restart the $1 is back on the network" $2 100 $3 4
done
check "after the restart the emitter keeps its id" "$(e3_data $E3_EMIT)" 'id: "extendedae:threshold_level_emitter"'
check "after the restart the tag storage bus keeps its whitelist" "$(e3_data $E3_TAG_ST)" 'x:oreExp": "c:ingots/\*"'
check "after the restart the mod storage bus keeps its modid" "$(e3_data $E3_MOD_ST)" 'x:modid": "ae2"'
PRE_ST=$(e3_data $E3_PRE_ST)
check "after the restart the precise storage bus keeps its mode" "$PRE_ST" 'x:storageMode": "3"'
check "after the restart the precise storage bus keeps its ghost amount" "$PRE_ST" 'ghosts: "minecraft:iron_ingot|0|0| 10;'
check "after the restart the tag export bus keeps its whitelist" "$(e3_data $E3_TAG_EX)" 'x:oreExp": "c:ingots"'
check "after the restart the mod export bus keeps its modid" "$(e3_data $E3_MOD_EX)" 'x:modid": "ae2"'
PRE_XD=$(e3_data $E3_PRE_EX)
check "after the restart the precise export bus keeps mode BATCH" "$PRE_XD" 'x:mode": "1"'
check "after the restart the precise export bus keeps its ghost amount" "$PRE_XD" 'ghosts: "minecraft:cobblestone|0|0| 7;'
THR_XD=$(e3_data $E3_THR_EX)
check "after the restart the threshold export bus keeps mode LOWER" "$THR_XD" 'x:cmod": "1"'
check "after the restart the threshold export bus keeps its ghost amount" "$THR_XD" 'ghosts: "minecraft:oak_log|0|0| 32;'
EMIT=$(e3_data $E3_EMIT)
check "after the restart the emitter keeps its upper value" "$EMIT" 'x:upperValue": "40"'
check "after the restart the emitter keeps its lower value" "$EMIT" 'x:lowerValue": "20"'
check "after the restart the emitter keeps its emit mode" "$EMIT" 'p1: {nbt: {[^}]*below: 1'
same "after the restart the emitter is on at 19 iron again" "$(e3_emit)" "emit_on: 1L"
cmd 'data merge block '"$ME_IFACE"' {ghosts:";;;;;;;;"}'; w 60
check "after the restart the plane keeps its config cell" "$(e3_data $E3_PLANE)" 'ghosts: "minecraft:cobblestone|0|0|'
me_insert minecraft:gold_ingot 16 || no "16 gold went into storage" "$(me_iface_items)"
eventually "after the restart the tag storage bus still takes gold (its wildcard whitelist works)" 20 10 "^16$" eae_count 25 100 25
me_insert ae2:certus_quartz_crystal 16 || no "16 certus quartz went into storage" "$(me_iface_items)"
eventually "after the restart the mod storage bus still takes ae2 items" 20 10 "^16$" eae_count 28 100 25

section "extendedae: slice 3a recipes"
skip "slice 3a: the nine recipes (tag/mod storage and export buses, threshold level emitter, active formation plane, precise export and storage buses, threshold export bus) are not driven (sunrise-ctl has no recipe-craft command, as in slice 2)"

section "extendedae: slice 3a emitter redstone output"
skip "slice 3a: a redstone lamp beside a cable bus level emitter never lit in this kit (ae2:level_emitter and ae2:energy_level_emitter parts included), so the emitter's output is read from its saved emit_on"
