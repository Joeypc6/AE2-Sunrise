#!/bin/bash
# shellcheck disable=SC2086
# AdvancedAE in-game test suite; runs via tests/ingame.sh against a local singleplayer game only.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  exec "$(cd "$(dirname "$0")/../../.." && pwd)/tests/ingame.sh" "$0"
fi
. "$KIT_ROOT/tests/ae2/lib.sh"

RC="25 100 3"
CHAMBER=advanced_ae:reaction_chamber
EMPTY_TANK='minecraft:empty 0'

aae_data(){ ae2say data get block ${*:-$RC}; }
# KEY [X Y Z]: one scalar of the chamber's block data, or the list inside outputs.
aae_field(){
  local key=$1; shift
  aae_data "$@" | python3 -c '
import re, sys
text, key = sys.stdin.read(), sys.argv[1]
m = re.search(r"\b%s: \[([^\]]*)\]" % key if key == "outputs" else r"[{ ]%s: ([-0-9.E]+)" % key, text)
print(m.group(1).replace("\"", "") if m else "?")' "$key"
}
# N: tank N (0 output, 1 input) as "<fluid> <mB>".
aae_tank(){
  aae_data | python3 -c '
import re, sys
m = re.search(r"fluids: \[(.*?)\]", sys.stdin.read())
tanks = re.findall(r"\{([^}]*)\}", m.group(1)) if m else []
n = int(sys.argv[1])
if n >= len(tanks): print("?"); sys.exit()
print(re.search(r"Fluid: \"([^\"]+)\"", tanks[n]).group(1), re.search(r"Amount: (\d+)", tanks[n]).group(1))' "$1"
}
# OUT_FLUID OUT_MB IN_FLUID IN_MB
aae_fill(){ cmd "data merge block $RC {fluids:[{Fluid:\"$1\",Amount:$2},{Fluid:\"$3\",Amount:$4}]}"; }
# SLOT [X Y Z]: "item xcount" or "empty".
aae_slot(){
  local n=$1; shift
  c container ${*:-$RC} | python3 -c '
import json, sys
slots = json.load(sys.stdin).get("slots", [])
n = int(sys.argv[1])
s = slots[n] if n < len(slots) else None
print("%s x%d" % (s["item"], s["count"]) if s else "empty")' "$n"
}
# X Y Z: every stack of a container as "slot=item*count" words.
aae_items(){ c container ${*:-$RC} | python3 -c 'import json, sys; print(" ".join("%d=%s*%d" % (i, s["item"], s["count"]) for i, s in enumerate(json.load(sys.stdin).get("slots", [])) if s))'; }
aae_put(){ cmd "item replace block $RC container.$1 with $2 ${3:-1}"; }
aae_cards(){ local i; for i in 0 1 2 3; do aae_put $((10 + i)) $([ $i -lt $1 ] && echo ae2:speed_card || echo minecraft:air); done; }
aae_new(){ cmd "setblock $RC minecraft:air"; cmd "setblock $RC $CHAMBER[facing=${1:-north}]"; w 15; }
aae_state(){ c block ${*:-$RC} | python3 -c 'import json, sys; print(json.load(sys.stdin)["state"])'; }
aae_logic_inputs(){ aae_put 0 ae2:printed_logic_processor 4; aae_put 1 ae2:printed_silicon 4; aae_put 2 minecraft:redstone 4; }
aae_freeze(){ cmd "tick freeze"; w 3; }
aae_unfreeze(){ cmd "tick unfreeze"; w 3; }
# N: runs exactly N server ticks of a frozen game.
aae_step(){
  local to=$(($(gametime) + $1)) _
  cmd "tick step $1"
  for _ in $(seq 1 60); do [ "$(gametime)" -ge "$to" ] && { w 2; return 0; }; w 5; done
  no "tick step $1 finished" "gametime $(gametime), want $to"; return 1
}
# The stored AE of the fixture's energy cell.
aae_stored(){ aae_data $ME_ENERGY | python3 -c 'import re, sys; m = re.search(r"internalCurrentPower: ([0-9.E]+)d", sys.stdin.read()); print(float(m.group(1)) if m else 0.0)'; }
# AE: swaps the fixture's creative cell for a dense energy cell holding AE.
aae_cell(){ cmd "setblock $ME_ENERGY minecraft:air"; w 20; cmd "setblock $ME_ENERGY ae2:dense_energy_cell{internalCurrentPower:$1.0d}"; w 40; }
aae_creative(){ cmd "setblock $ME_ENERGY minecraft:air"; cmd "setblock $ME_ENERGY ae2:creative_energy_cell"; w 40; }
# VALUE MIN MAX
aae_within(){ python3 -c 'import sys; v, a, b = map(float, sys.argv[1:]); print("yes" if a <= v <= b else "no: %s" % v)' "$1" "$2" "$3"; }
# The item entities near the player as sorted "item*count" words.
aae_tally(){
  c entities 12 item | python3 -c '
import collections, json, sys
t = collections.Counter()
for e in json.load(sys.stdin)["entities"]: t[e["item"]["item"]] += e["item"]["count"]
print(" ".join("%s*%d" % kv for kv in sorted(t.items())))'
}

# ---- The screen: OX OY are its top-left, from where the game drew container slot 0 (42, 24).
aae_widget(){ c ui | python3 -c '
import json, sys
for w in json.load(sys.stdin)["widgets"]:
    if w["id"] == "slot-%d" % int(sys.argv[1]): print(int(w["bounds"][0]), int(w["bounds"][1]))' "$1"; }
aae_open(){
  local x y
  face $RC
  c interact $RC >/dev/null; w 8
  read -r x y <<< "$(aae_widget 100000)"
  [ -n "${x:-}" ] || { no "the chamber screen opened" "$(c screen | head -c 300)"; return 1; }
  OX=$((x - 42)); OY=$((y - 24))
}
aae_close(){ c close >/dev/null; w 5; }
aae_at(){ c click-at $((OX + $1)) $((OY + $2)) >/dev/null; w 8; }
aae_hover(){ c drag-at $((OX + 100)) $((OY + 8)) $((OX + $1)) $((OY + $2)) >/dev/null; w 5; }
aae_click_slot(){ c click-slot "$@" >/dev/null; w 5; }
aae_carried(){ c menu | python3 -c 'import json, sys; s = json.load(sys.stdin).get("carried"); print("%s x%d" % (s["item"], s["count"]) if s else "-")'; }
aae_title(){ c screen | python3 -c 'import json, sys; print("".join(t["text"] for t in json.load(sys.stdin).get("title", [])))'; }
aae_container_slots(){ c ui | python3 -c 'import json, sys; print(sum(1 for w in json.load(sys.stdin)["widgets"] if w["id"].startswith("slot-") and int(w["id"][5:]) >= 100000))'; }
# Side buttons of the directional-output panel, screen pixels.
declare -A AAE_SIDE=([FRONT]="84 86" [BACK]="104 106" [TOP]="84 66" [BOTTOM]="84 106" [LEFT]="104 86" [RIGHT]="64 86")
# NAMES...: opens the screen, clears every side, allows NAMES through the panel and closes it.
aae_sides(){
  local s
  aae_open || return 1
  aae_at -12 36; aae_at 64 106
  for s in "$@"; do aae_at ${AAE_SIDE[$s]}; done
  aae_at 115 63; aae_close
}

# ---- Screenshot pixels. PNG MODE X0 Y0 X1 Y1 [SCALE]: count of MODE pixels in the box (GUI pixels times SCALE).
aae_px(){
  python3 - "$@" <<'PY'
import sys
from PIL import Image
path, mode = sys.argv[1], sys.argv[2]
k = float(sys.argv[7]) if len(sys.argv) > 7 else 1.0
x0, y0, x1, y1 = (int(float(v) * k) for v in sys.argv[3:7])
test = {
    "panel": lambda r, g, b: (r, g, b) == (198, 198, 198),
    "white": lambda r, g, b: min(r, g, b) > 235,
    "dark": lambda r, g, b: max(r, g, b) < 90,
    "purple": lambda r, g, b: b > 60 and b > r * 1.3 and r > g * 1.5,
    "water": lambda r, g, b: b > 130 and b > r * 1.5 and b > g * 1.15,
    "lava": lambda r, g, b: r > 180 and 50 < g < 180 and b < 80,
    "green": lambda r, g, b: g > 90 and g > r * 1.8 and g > b * 1.25,
    "tinted": lambda r, g, b: g > 70 and g > r * 1.3 and g >= b * 0.9,
}[mode]
im = Image.open(path).convert("RGB")
print(sum(1 for x in range(x0, x1) for y in range(y0, y1) if test(*im.getpixel((x, y)))))
PY
}
# A B X0 Y0 X1 Y1 [SCALE]: how many pixels of the box differ between two screenshots.
aae_diff(){
  python3 - "$@" <<'PY'
import sys
from PIL import Image
a, b = (Image.open(p).convert("RGB") for p in sys.argv[1:3])
k = float(sys.argv[7]) if len(sys.argv) > 7 else 1.0
x0, y0, x1, y1 = (int(float(v) * k) for v in sys.argv[3:7])
print(sum(1 for x in range(x0, x1) for y in range(y0, y1) if sum(abs(i - j) for i, j in zip(a.getpixel((x, y)), b.getpixel((x, y)))) > 40))
PY
}
# The window pixels per GUI pixel of a screenshot.
aae_scale(){ python3 -c 'import json, sys; from PIL import Image; print(Image.open(sys.argv[1]).width / json.loads(sys.argv[2])["gui_size"][0])' "$1" "$(c ui)"; }
aae_png(){ echo "$EVIDENCE_STEM-$1.png"; }
# NAME MIN PNG MODE X0 Y0 X1 Y1 [SCALE]
aae_drawn(){
  local name=$1 min=$2 n; shift 2
  n=$(aae_px "$@")
  echo "  $name: $n $2 pixels"
  same "$name" "$([ "$n" -gt "$min" ] && echo yes || echo no)" yes
}
# NAME: a HUD-less close-up of the chamber's spot from the south.
aae_view(){
  cmd "gamemode spectator"; c tp 25.5 100.6 5.0 >/dev/null; w 10; c look-at 25.5 100.55 3.5 >/dev/null
  c key f1 tap >/dev/null; w 20; shot "$1"; c key f1 tap >/dev/null
  cmd "gamemode creative"; w 3
}
# The chamber's box in aae_view's 1600x900 frame, below the fixture blocks behind it.
VIEW_BOX="620 285 980 640"

section "advanced_ae: ME network fixture"
pad 20 -4 36 14 100
c options-set tutorialStep none >/dev/null
c tp 28 101 8 >/dev/null; w 20
me_network 24 100 0
me_online "advanced_ae fixture controller is online" $ME_CONTROLLER
me_online "advanced_ae fixture drive is online" $ME_DRIVE

section "advanced_ae: slice 1 placing the Reaction Chamber and joining the ME network"
check "before placing, the cable does not reach south" "$(aae_state 25 100 2)" "south=false"
c tp 25.5 100 5.5 >/dev/null; w 5; c look-at 25.5 100.0 3.5 >/dev/null; w 3
hand $CHAMBER
c interact 25 99 3 up >/dev/null; w 10
check "a chamber placed by hand faces back at the player" "$(aae_state)" "$CHAMBER\[facing=south,working=false\]"
me_online "the placed chamber is online at ME_PORT" $RC
check "the chamber takes no channel" "$(me_node $RC)" "channels=0 "
check "the cable connects to the chamber" "$(aae_state 25 100 2)" "south=true"
same "a fresh chamber has auto-export on" "$(aae_field auto_export)" 1
same "a fresh chamber allows no output side" "$(aae_field outputs)" ""
for p in "24 100 3" "26 100 3" "25 101 3" "25 100 4" "25 99 3"; do cmd "setblock $p ae2:interface"; done
w 30
for p in "24 100 3 west" "26 100 3 east" "25 101 3 up" "25 100 4 south" "25 99 3 down"; do
  read -r x y z side <<< "$p"
  me_online "an interface on the chamber's $side side is online through it" $x $y $z
done
cmd "setblock $RC minecraft:air"; w 20
me_offline "without the chamber the interface above it is off the network" 25 101 3
for p in "24 100 3" "26 100 3" "25 101 3" "25 100 4"; do cmd "setblock $p minecraft:air"; done
cmd "setblock 25 99 3 minecraft:stone"
aae_cell 1000000
aae_freeze; A=$(aae_stored); aae_step 100; B=$(aae_stored); aae_unfreeze
aae_new north
aae_freeze; C=$(aae_stored); aae_step 100; D=$(aae_stored); aae_unfreeze
IDLE=$(python3 -c "print(($C - $D) / 100)")
echo "  grid idle draw AE/t: without chamber $(python3 -c "print(($A - $B) / 100)"), with chamber $IDLE"
same "the chamber adds no idle power" "$(aae_within "$IDLE" "$(python3 -c "print(($A - $B) / 100 - 0.05)")" "$(python3 -c "print(($A - $B) / 100 + 0.05)")")" yes

section "advanced_ae: slice 1 bucket input and a logic processor craft on grid power"
cmd "gamemode survival"
hand minecraft:water_bucket
face $RC
c interact $RC >/dev/null; w 5
check "using a water bucket on the chamber leaves an empty bucket" "$(c inventory)" '"held":{"count":1,"item":"minecraft:bucket"}'
same "the bucket put 1000 mB of water in the input tank" "$(aae_tank 1)" "minecraft:water 1000"
cmd "gamemode creative"
aae_freeze
aae_logic_inputs
E0=$(aae_stored)
aae_step 1
same "one tick in, the craft has 2 of 200 steps" "$(aae_field processing_time)" 2
check "while it crafts the block is working=true" "$(aae_state)" "working=true"
aae_step 98
same "after 99 ticks with no cards the craft is not done" "$(aae_slot 9) $(aae_field processing_time)" "empty 198"
aae_step 1
same "tick 100 finishes: 4 logic processors in the output slot" "$(aae_slot 9)" "ae2:logic_processor x4"
same "the three input slots are used up" "$(aae_items)" "9=ae2:logic_processor*4"
same "the craft used 100 mB of water" "$(aae_tank 1)" "minecraft:water 900"
check "after the craft the block is working=false" "$(aae_state)" "working=false"
# The cell's saved charge trails the grid by a couple of ticks, so 10 idle ticks pass before reading it.
aae_step 10
E1=$(aae_stored)
aae_unfreeze
USED=$(python3 -c "print($E0 - $E1 - 110 * $IDLE)")
echo "  craft drew $USED AE beyond idle"
same "the craft drew about 20000 AE from the grid" "$(aae_within "$USED" 19500 20500)" yes
cmd "gamemode survival"
aae_fill minecraft:lava 1000 minecraft:water 900; w 5
hand minecraft:bucket
face $RC
c interact $RC >/dev/null; w 5
check "an empty bucket on the chamber takes the output tank's lava" "$(c inventory)" '"held":{"count":1,"item":"minecraft:lava_bucket"}'
same "the output tank is then empty and the input tank untouched" "$(aae_tank 0) / $(aae_tank 1)" "$EMPTY_TANK / minecraft:water 900"
cmd "gamemode creative"; cmd "clear @s"

section "advanced_ae: slice 1 each item input needs one slot holding the whole amount"
aae_creative
aae_new north
aae_fill minecraft:empty 0 minecraft:water 1900
aae_put 0 ae2:certus_quartz_crystal 32; aae_put 1 ae2:certus_quartz_crystal 32
w 200
same "32 + 32 certus in two slots makes nothing" "$(aae_slot 9) $(aae_field processing_time) $(aae_tank 1)" "empty 0 minecraft:water 1900"
aae_put 1 minecraft:air; aae_put 0 ae2:certus_quartz_crystal 64
eventually "64 certus in one slot makes 64 charged certus" 20 10 "^ae2:charged_certus_quartz_crystal x64$" aae_slot 9
same "certuscharger used 1000 mB of water" "$(aae_tank 1)" "minecraft:water 900"

section "advanced_ae: slice 1 every slice 1 reaction recipe"
aae_new north
aae_cards 4
# NAME FLUID MB OUTPUT COUNT INPUT*N...
aae_recipe(){
  local name=$1 fluid=$2 mb=$3 out=$4 n=$5 i=0 e; shift 5
  for i in 0 1 2 3 4 5 6 7 8 9; do aae_put $i minecraft:air; done
  aae_fill minecraft:empty 0 "$fluid" "$mb"
  i=0
  for e in "$@"; do aae_put $i "${e%%\**}" "${e#*\*}"; i=$((i + 1)); done
  eventually "$name makes $n $out" 20 5 "^$out x$n$" aae_slot 9
  same "$name used up its inputs and $mb mB" "$(aae_items | tr ' ' '\n' | grep -c '^[0-8]=') $(aae_tank 1)" "0 $EMPTY_TANK"
}
aae_recipe certuscharger minecraft:water 1000 ae2:charged_certus_quartz_crystal 64 'ae2:certus_quartz_crystal*64'
aae_recipe quartzcrystal minecraft:water 500 ae2:certus_quartz_crystal 64 'ae2:charged_certus_quartz_crystal*16' 'ae2:certus_quartz_dust*16'
aae_recipe fluixcrystals minecraft:water 500 ae2:fluix_crystal 64 'ae2:charged_certus_quartz_crystal*16' 'minecraft:redstone*16' 'minecraft:quartz*16'
aae_recipe fluixcrystalfromdust minecraft:water 500 ae2:fluix_crystal 64 'ae2:charged_certus_quartz_crystal*32' 'ae2:fluix_dust*32'
aae_recipe damagedbudding minecraft:water 1000 ae2:damaged_budding_quartz 8 'ae2:charged_certus_quartz_crystal*8' 'ae2:quartz_block*8'
aae_recipe chippedbudding minecraft:water 1000 ae2:chipped_budding_quartz 8 'ae2:charged_certus_quartz_crystal*8' 'ae2:damaged_budding_quartz*8'
aae_recipe flawedbudding minecraft:water 1000 ae2:flawed_budding_quartz 8 'ae2:charged_certus_quartz_crystal*8' 'ae2:chipped_budding_quartz*8'
aae_recipe singularity minecraft:lava 100 ae2:singularity 1 'ae2:matter_ball*64'
aae_recipe logic_processor_chamber minecraft:water 100 ae2:logic_processor 4 'ae2:printed_logic_processor*4' 'ae2:printed_silicon*4' 'minecraft:redstone*4'
aae_recipe calculation_processor_chamber minecraft:water 100 ae2:calculation_processor 4 'ae2:printed_calculation_processor*4' 'ae2:printed_silicon*4' 'minecraft:redstone*4'
aae_recipe engineering_processor_chamber minecraft:water 100 ae2:engineering_processor 4 'ae2:printed_engineering_processor*4' 'ae2:printed_silicon*4' 'minecraft:redstone*4'

section "advanced_ae: slice 1 the Reaction Chamber's own crafting recipe"
cmd "setblock 31 100 10 minecraft:crafter[orientation=east_up]"; cmd "setblock 32 100 10 minecraft:chest"
i=0
for item in ae2:fluix_dust ae2:condenser ae2:fluix_dust ae2:fluix_dust ae2:vibration_chamber ae2:fluix_dust minecraft:glowstone_dust minecraft:bucket minecraft:glowstone_dust; do
  cmd "item replace block 31 100 10 container.$i with $item"; i=$((i + 1))
done
cmd "setblock 30 100 10 minecraft:redstone_block"
eventually "a crafter turns the recipe's grid into a Reaction Chamber" 10 5 "^$CHAMBER x1$" aae_slot 0 32 100 10

section "advanced_ae: slice 1 speed cards"
for step in "1 67" "2 40" "3 20" "4 4"; do
  read -r cards ticks <<< "$step"
  aae_new north
  aae_freeze
  aae_cards $cards
  aae_fill minecraft:empty 0 minecraft:water 100
  aae_logic_inputs
  aae_step $((ticks - 1))
  same "$cards speed cards: not done after $((ticks - 1)) ticks" "$(aae_slot 9)" "empty"
  aae_step 1
  same "$cards speed cards: done on tick $ticks" "$(aae_slot 9)" "ae2:logic_processor x4"
  aae_unfreeze
done

section "advanced_ae: slice 1 screen, tank gauges and slot rules"
aae_new north
cmd "clear @s"; cmd "gamemode survival"
aae_open
check "the screen is titled Reaction Chamber" "$(aae_title)" "^Reaction Chamber$"
same "the menu has 14 container slots" "$(aae_container_slots)" 14
same "input 8, output and card 3 sit at upstream's places" "$(aae_widget 100008) / $(aae_widget 100009) / $(aae_widget 100013)" \
  "$((OX + 78)) $((OY + 60)) / $((OX + 118)) $((OY + 43)) / $((OX + 186)) $((OY + 62))"
shot rc-screen-idle
PNG=$(aae_png rc-screen-idle); K=$(aae_scale "$PNG")
aae_drawn "the screen background draws" 20000 "$PNG" panel $OX $OY $((OX + 176)) $((OY + 180)) $K
aae_drawn "the auto-export button draws its icon" 100 "$PNG" green $((OX - 20)) $((OY + 8)) $((OX - 4)) $((OY + 24)) $K
aae_drawn "the directional output button draws its icon" 40 "$PNG" white $((OX - 20)) $((OY + 28)) $((OX - 4)) $((OY + 44)) $K
aae_drawn "the input flush button draws its icon" 40 "$PNG" dark $((OX + 28)) $((OY + 72)) $((OX + 36)) $((OY + 80)) $K
aae_drawn "the output flush button draws its icon" 40 "$PNG" dark $((OX + 140)) $((OY + 72)) $((OX + 148)) $((OY + 80)) $K
aae_freeze
aae_fill minecraft:lava 8000 minecraft:water 8000
aae_logic_inputs
aae_step 50
same "the screen is photographed mid-craft" "$(aae_field processing_time)" 100
shot rc-screen-crafting
PNG=$(aae_png rc-screen-crafting)
WATER=$(aae_px "$PNG" water $((OX + 9)) $((OY + 21)) $((OX + 25)) $((OY + 79)) $K)
LAVA=$(aae_px "$PNG" lava $((OX + 151)) $((OY + 21)) $((OX + 167)) $((OY + 79)) $K)
BAR=$(aae_diff "$(aae_png rc-screen-idle)" "$PNG" $((OX + 140)) $((OY + 42)) $((OX + 146)) $((OY + 60)) $K)
echo "  gauge pixels: water $WATER, lava $LAVA; progress bar pixels changed: $BAR"
same "the input gauge draws water" "$([ "$WATER" -gt 1000 ] && echo yes || echo no)" yes
same "the output gauge draws lava" "$([ "$LAVA" -gt 1000 ] && echo yes || echo no)" yes
same "the progress bar draws mid-craft" "$([ "$BAR" -gt 50 ] && echo yes || echo no)" yes
aae_hover 17 50; shot rc-screen-tank-tooltip
aae_unfreeze
aae_new north
aae_open
aae_fill minecraft:lava 500 minecraft:water 3000; w 5
aae_at 32 76
same "the input flush button empties only the input tank" "$(aae_tank 0) / $(aae_tank 1)" "minecraft:lava 500 / $EMPTY_TANK"
aae_fill minecraft:lava 1500 minecraft:water 3000; w 5
aae_at 144 76
same "the output flush button empties only the output tank" "$(aae_tank 0) / $(aae_tank 1)" "$EMPTY_TANK / minecraft:water 3000"
aae_fill minecraft:lava 1500 minecraft:empty 0; w 5
cmd "item replace entity @s hotbar.1 with minecraft:bucket"; cmd "item replace entity @s hotbar.2 with minecraft:water_bucket"; w 5
aae_click_slot 2; aae_at 17 50
same "a water bucket clicked on the input gauge comes back empty" "$(aae_carried) / $(aae_tank 1)" "minecraft:bucket x1 / minecraft:water 1000"
aae_click_slot 2
aae_click_slot 1; aae_at 159 50
same "an empty bucket clicked on the output gauge takes 1000 mB of lava" "$(aae_carried) / $(aae_tank 0)" "minecraft:lava_bucket x1 / minecraft:lava 500"
aae_click_slot 1
cmd "item replace entity @s hotbar.3 with minecraft:dirt 5"; cmd "item replace entity @s hotbar.4 with ae2:capacity_card"
cmd "item replace entity @s hotbar.5 with ae2:speed_card 8"; cmd "item replace entity @s hotbar.6 with ae2:printed_silicon 6"; w 5
aae_click_slot 3; aae_click_slot 300
same "dirt clicked on an input slot stays on the cursor" "$(aae_carried) / $(aae_slot 0)" "minecraft:dirt x5 / empty"
aae_click_slot 3
aae_click_slot 6; aae_click_slot 300
same "printed silicon goes into an input slot" "$(aae_carried) / $(aae_slot 0)" "- / ae2:printed_silicon x6"
aae_click_slot 4; aae_click_slot 310
same "a capacity card is refused by a card slot" "$(aae_carried) / $(aae_slot 10)" "ae2:capacity_card x1 / empty"
aae_click_slot 4
aae_click_slot 5; aae_click_slot 310
same "a card slot takes one speed card" "$(aae_carried) / $(aae_slot 10)" "ae2:speed_card x7 / ae2:speed_card x1"
aae_click_slot 309
same "the output slot takes nothing" "$(aae_carried) / $(aae_slot 9)" "ae2:speed_card x7 / empty"
aae_click_slot 5
aae_click_slot 5 shift; aae_click_slot 3 shift
same "shift-click fills the four card slots and leaves dirt out" "$(aae_items)" "0=ae2:printed_silicon*6 10=ae2:speed_card*1 11=ae2:speed_card*1 12=ae2:speed_card*1 13=ae2:speed_card*1"
aae_at -12 16
same "the toolbar button turns auto-export off" "$(aae_field auto_export)" 0
aae_at -12 36; aae_at 84 86
same "with auto-export off there is no side panel to press" "$(aae_field outputs)" ""
aae_at -12 16
same "the toolbar button turns auto-export back on" "$(aae_field auto_export)" 1
aae_at -12 36
for s in FRONT BACK TOP BOTTOM LEFT RIGHT; do aae_at ${AAE_SIDE[$s]}; done
same "the side panel allows all six relative sides" "$(aae_field outputs)" "FRONT, BACK, TOP, BOTTOM, LEFT, RIGHT"
aae_hover 100 8
shot rc-screen-sides
PNG=$(aae_png rc-screen-sides)
aae_drawn "an allowed side's button is lit" 500 "$PNG" green $((OX + 55)) $((OY + 77)) $((OX + 73)) $((OY + 95)) $K
aae_drawn "the panel draws the chamber on its front button" 100 "$PNG" purple $((OX + 75)) $((OY + 77)) $((OX + 93)) $((OY + 95)) $K
aae_at ${AAE_SIDE[TOP]}
same "pressing an allowed side again removes it" "$(aae_field outputs)" "FRONT, BACK, BOTTOM, LEFT, RIGHT"
aae_at 64 106
same "the panel's clear button removes every side" "$(aae_field outputs)" ""
aae_at 115 63; aae_at 84 86
same "after the back button the panel is closed" "$(aae_field outputs)" ""
aae_close; cmd "gamemode creative"; cmd "clear @s"

section "advanced_ae: slice 1 directional auto-export"
aae_new west
cmd "setblock 24 100 3 minecraft:chest"
aae_cards 4; aae_fill minecraft:empty 0 minecraft:water 1000; aae_logic_inputs
eventually "with no side allowed the craft lands in the output slot" 10 5 "^ae2:logic_processor x4$" aae_slot 9
w 40
same "with no side allowed nothing reaches the chest in front" "$(aae_slot 9) / $(aae_items 24 100 3)" "ae2:logic_processor x4 / "
aae_sides FRONT
eventually "allowing FRONT sends the output to the chest in front" 10 5 "^ae2:logic_processor x4$" aae_slot 0 24 100 3
same "the output slot is then empty" "$(aae_slot 9)" "empty"
aae_open; aae_at -12 16; aae_close
aae_logic_inputs
eventually "with auto-export off the next craft lands in the output slot" 10 5 "^ae2:logic_processor x4$" aae_slot 9
w 40
same "with auto-export off the output stays there" "$(aae_slot 9) / $(aae_slot 0 24 100 3)" "ae2:logic_processor x4 / ae2:logic_processor x4"
aae_open; aae_at -12 16; aae_close
cmd "setblock 24 100 3 minecraft:air"
# SIDE X Y Z FACING WORLD: only SIDE allowed, a chest on that world side of a chamber facing FACING.
for step in "BACK 26 100 3 west east" "TOP 25 101 3 west up" "BOTTOM 25 99 3 west down" "LEFT 25 100 4 west south" "RIGHT 24 100 3 south west"; do
  read -r side x y z facing dir <<< "$step"
  aae_new $facing
  cmd "setblock $x $y $z minecraft:chest"
  aae_sides $side
  aae_put 9 ae2:logic_processor 4
  eventually "$side of a chamber facing $facing is its $dir side" 10 5 "^ae2:logic_processor x4$" aae_slot 0 $x $y $z
  cmd "setblock $x $y $z $([ $y = 99 ] && echo minecraft:stone || echo minecraft:air)"
done
aae_new west
cmd "setblock 25 101 3 ae2:sky_stone_tank"; w 5
aae_sides TOP
aae_fill minecraft:lava 3000 minecraft:empty 0
eventually "the output tank's fluid is exported into a tank on the allowed side" 10 5 'minecraft:lava", Amount: 3000' aae_data 25 101 3
same "the chamber's output tank is then empty" "$(aae_tank 0)" "$EMPTY_TANK"
cmd "setblock 25 101 3 minecraft:air"

section "advanced_ae: slice 1 hopper and import bus automation"
aae_new north
cmd "setblock 25 99 3 minecraft:hopper"
aae_put 0 ae2:printed_silicon 3; aae_put 9 ae2:logic_processor 4
cmd "setblock 25 101 3 minecraft:hopper[facing=down]"; cmd "item replace block 25 101 3 container.0 with ae2:printed_silicon 5"
w 100
same "a hopper above fills the input slots" "$(aae_slot 0)" "ae2:printed_silicon x8"
same "a hopper below takes only the output" "$(aae_items 25 99 3) / $(aae_slot 9)" "0=ae2:logic_processor*4 / empty"
cmd "setblock 25 99 3 minecraft:stone"; cmd "setblock 25 101 3 minecraft:air"
cmd "item replace block $ME_DRIVE container.1 with ae2:fluid_storage_cell_64k"
cmd "setblock 24 100 2 ae2:fluix_glass_cable"
aae_fill minecraft:water 4000 minecraft:lava 2000
aae_put 9 ae2:logic_processor 4
cmd 'setblock 24 100 3 ae2:cable_bus{cable:"ae2:fluix_glass_cable",p5:{id:"ae2:import_bus"}}'
eventually "an import bus drains the output tank" 30 10 "^$EMPTY_TANK$" aae_tank 0
eventually "an import bus takes the output slot" 30 10 "^empty$" aae_slot 9
w 60
same "the import bus leaves the input tank and input slots alone" "$(aae_tank 1) / $(aae_slot 0)" "minecraft:lava 2000 / ae2:printed_silicon x8"
cmd "setblock 24 100 3 minecraft:air"; cmd "setblock 24 100 2 minecraft:air"

section "advanced_ae: slice 1 partial power and the Insufficient Power alert"
aae_new north
aae_open
shot rc-power-ok
aae_close
aae_cell 100000
aae_freeze
aae_cards 4; aae_fill minecraft:empty 0 minecraft:water 1000; aae_put 0 ae2:certus_quartz_crystal 64
aae_step 3
PT=$(aae_field processing_time)
echo "  after a short grid: processing_time $PT of 50 steps a tick"
same "a grid short of power gives only part of a tick's steps" "$(aae_within "$PT" 2 49)" yes
same "the chamber raises the insufficient power flag" "$(aae_field show_warning)" 1
aae_open
shot rc-power-short
ALERT=$(aae_diff "$(aae_png rc-power-ok)" "$(aae_png rc-power-short)" $((OX + 117)) $((OY + 68)) $((OX + 135)) $((OY + 86)) $K)
echo "  alert box pixels changed: $ALERT"
same "the screen draws the power alert" "$([ "$ALERT" -gt 100 ] && echo yes || echo no)" yes
aae_hover 126 77; shot rc-power-tooltip
aae_close
aae_unfreeze
aae_creative
eventually "with power back the craft finishes" 20 10 "^ae2:charged_certus_quartz_crystal x64$" aae_slot 9
same "and the warning is gone" "$(aae_field show_warning)" 0

section "advanced_ae: slice 1 internal buffer, FE buffer and an off-grid chamber"
aae_cell 1000000
aae_new north
cmd "data merge block $RC {energy:1000}"; w 10
same "FE in the block's FE buffer becomes AE at 2 per FE" "$(aae_field internal_power)" 2000.0
cmd "data merge block $RC {internal_power:100000.0d}"
aae_fill minecraft:empty 0 minecraft:water 100; aae_logic_inputs
eventually "a charged chamber crafts" 30 10 "^ae2:logic_processor x4$" aae_slot 9
same "the craft was paid from the internal buffer" "$(aae_field internal_power)" 80000.0
aae_creative
cmd "setblock 33 100 8 $CHAMBER"; w 10
cmd "data merge block 33 100 8 {internal_power:500000.0d,fluids:[{Fluid:\"minecraft:empty\",Amount:0},{Fluid:\"minecraft:water\",Amount:1000}]}"
for e in "0 ae2:printed_logic_processor" "1 ae2:printed_silicon" "2 minecraft:redstone"; do read -r s item <<< "$e"; cmd "item replace block 33 100 8 container.$s with $item 4"; done
w 150
me_offline "a lone chamber is on a grid of its own or none" 33 100 8
same "the lone chamber's processing_time after 150 ticks" "$(aae_field processing_time 33 100 8)" 0
cmd "setblock 33 100 8 minecraft:air"

section "advanced_ae: slice 1 in-world model and render"
aae_new south
aae_freeze
aae_view rc-world-idle
cmd "setblock $RC $CHAMBER[facing=south,working=true]"; w 10
aae_view rc-world-working
ROD=$(aae_diff "$(aae_png rc-world-idle)" "$(aae_png rc-world-working)" $VIEW_BOX)
echo "  working model pixels changed: $ROD"
same "working=true draws a different model" "$([ "$ROD" -gt 200 ] && echo yes || echo no)" yes
aae_drawn "the idle model draws its textures" 5000 "$(aae_png rc-world-idle)" purple $VIEW_BOX
aae_drawn "the working model draws its textures" 5000 "$(aae_png rc-world-working)" purple $VIEW_BOX
aae_unfreeze
aae_new south
cmd "gamemode survival"; hand minecraft:water_bucket; face $RC; c interact $RC >/dev/null; w 5; cmd "gamemode creative"; cmd "clear @s"
aae_view rc-world-water
BASE=$(aae_px "$(aae_png rc-world-idle)" water $VIEW_BOX); WET=$(aae_px "$(aae_png rc-world-water)" water $VIEW_BOX)
echo "  water pixels in the chamber: empty $BASE, after a bucket $WET"
same "the input fluid draws inside the block" "$([ $((WET - BASE)) -gt 500 ] && echo yes || echo no)" yes
cmd "setblock 25 101 3 minecraft:hopper[facing=down]"
i=0
for item in emerald_block lime_wool lime_concrete slime_block lime_concrete_powder; do cmd "item replace block 25 101 3 container.$i with minecraft:$item"; i=$((i + 1)); done
w 80
cmd "setblock 25 101 3 minecraft:air"
same "a hopper put five items in five input slots" "$(aae_items | wc -w)" 5
aae_view rc-world-hopper-items
HOPPED=$(aae_px "$(aae_png rc-world-hopper-items)" tinted $VIEW_BOX)
cmd "data merge block $RC {processing_time:1}"; w 10
aae_view rc-world-items-resynced
SYNCED=$(aae_px "$(aae_png rc-world-items-resynced)" tinted $VIEW_BOX)
DRY=$(aae_px "$(aae_png rc-world-water)" tinted $VIEW_BOX)
echo "  green items seen through the water: none inserted $DRY, after the hopper $HOPPED, after a forced block resync $SYNCED"
same "after a block resync the input items draw inside the block" "$([ $((SYNCED - DRY)) -gt 50 ] && echo yes || echo no)" yes
same "inputs a hopper inserted draw inside the block without any other change" "$([ $((HOPPED - DRY)) -gt 50 ] && echo yes || echo no)" yes

section "advanced_ae: slice 1 state persists across kit_relaunch"
aae_new north
aae_sides FRONT RIGHT
aae_open; aae_at -12 16; aae_close
aae_freeze
aae_cards 1; aae_fill minecraft:lava 500 minecraft:water 8000; aae_put 0 ae2:certus_quartz_crystal 64; aae_put 5 ae2:fluix_dust 7
aae_step 20
cmd "setblock $ME_ENERGY minecraft:air"
aae_unfreeze; w 40
aae_snapshot(){ echo "$(aae_field processing_time) | $(aae_field auto_export) | $(aae_field outputs) | $(aae_tank 0) | $(aae_tank 1) | $(aae_items)"; }
BEFORE=$(aae_snapshot)
SAVED=${BEFORE%% *}
echo "  before: $BEFORE"
same "the state to save is mid-craft" "$(aae_within "$SAVED" 60 75)" yes
check "the state to save has the setting, sides, tanks, items and card" "$BEFORE" \
  "| 0 | FRONT, RIGHT | minecraft:lava 500 | minecraft:water 8000 | 0=ae2:certus_quartz_crystal\*64 5=ae2:fluix_dust\*7 10=ae2:speed_card\*1$"
TOML=$GAME_DIR/config/advanced_ae-client.toml
check "the client config has enableEffects on by default" "$(cat "$TOML" 2>&1)" "enableEffects = true"
printf '["reaction chamber"]\nenableEffects = false\n' > "$TOML"
aae_reload(){ kit_relaunch; c options-set tutorialStep none >/dev/null; c tp 28 101 8 >/dev/null; w 100; }
aae_reload
same "after a restart progress, setting, sides, tanks, slots and card are unchanged" "$(aae_snapshot)" "$BEFORE"
aae_view rc-world-effects-off
printf '["reaction chamber"]\nenableEffects = true\n' > "$TOML"
aae_reload
aae_view rc-world-effects-on
OFF=$(aae_px "$(aae_png rc-world-effects-off)" water $VIEW_BOX); ON=$(aae_px "$(aae_png rc-world-effects-on)" water $VIEW_BOX)
echo "  water pixels in a reloaded chamber: enableEffects=false $OFF, enableEffects=true $ON"
same "enableEffects switches the in-world fluid off and on" "$([ $((ON - OFF)) -gt 500 ] && echo yes || echo no)" yes
same "after a second restart the state is still unchanged" "$(aae_snapshot)" "$BEFORE"
aae_freeze
cmd "setblock $ME_ENERGY ae2:creative_energy_cell"
RESUMED=$(aae_field processing_time)
for _ in $(seq 1 60); do [ "$RESUMED" != "$SAVED" ] && break; aae_step 1; RESUMED=$(aae_field processing_time); done
same "with power back the craft resumes from its saved processing_time" "$RESUMED" $((SAVED + 3))
aae_unfreeze
eventually "the resumed craft finishes" 20 10 "^ae2:charged_certus_quartz_crystal x64$" aae_slot 9
me_online "after the restart the chamber is back on the network" $RC

section "advanced_ae: slice 1 breaking the chamber"
aae_new north
aae_cards 4; aae_put 0 ae2:printed_silicon 8; aae_put 5 minecraft:redstone 7; aae_put 9 ae2:logic_processor 4
aae_fill minecraft:empty 0 minecraft:water 3000
w 5; cmd "kill @e[type=item]"; cmd "clear @s"
cmd "gamemode survival"; hand minecraft:iron_pickaxe
c tp 25.5 100 7.4 >/dev/null; w 5
c break $RC >/dev/null; w 20
same "breaking drops the block, inputs, output and 4 cards, and no fluid" "$(aae_tally)" \
  "$CHAMBER*1 ae2:logic_processor*4 ae2:printed_silicon*8 ae2:speed_card*4 minecraft:redstone*7"
me_offline "the broken chamber's node is gone" $RC
cmd "gamemode creative"; cmd "kill @e[type=item]"

section "advanced_ae: slice 2 (quantum materials and Quantum Infusion)"
skip "slice 2: the advanced_ae quantum materials and alloy blocks are craftable by their upstream recipes"
skip "slice 2: advanced_ae:quantum_infusion_bucket places and picks up the Quantum Infusion fluid"

section "advanced_ae: slice 3 (advanced pattern provider and encoder)"
skip "slice 3: advanced_ae:small_adv_pattern_provider and adv_pattern_provider join the ME network at ME_PORT"
skip "slice 3: advanced_ae:adv_pattern_encoder assigns input faces and the provider pushes each input to its face"
skip "slice 3: advanced provider patterns and face assignments persist across kit_relaunch"

section "advanced_ae: slice 4 (quantum computer multiblock)"
skip "slice 4: the advanced_ae quantum blocks form a Quantum Computer that appears as a crafting CPU"
skip "slice 4: the formed Quantum Computer completes a crafting job and re-forms after kit_relaunch"

section "advanced_ae: slice 5 (quantum armor and upgrades)"
skip "slice 5: the advanced_ae quantum armor pieces equip and take upgrade cards"
skip "slice 5: installed quantum upgrades apply their effects and persist across kit_relaunch"
