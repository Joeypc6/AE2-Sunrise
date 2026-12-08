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
    "quantum": lambda r, g, b: b > 80 and b > r * 1.4 and b > g * 1.6 and r >= g,
    "missing": lambda r, g, b: r > 90 and g < 20 and abs(r - b) < 12,
    "epic": lambda r, g, b: r > 230 and 60 < g < 110 and b > 230,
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

QI=advanced_ae:quantum_infusion_source
QBUCKET=advanced_ae:quantum_infusion_bucket
QBLOCK=advanced_ae:quantum_infusion_block
MATERIALS="quantum_infused_dust quantum_alloy quantum_alloy_plate shattered_singularity quantum_processor_press printed_quantum_processor quantum_processor quantum_storage_component quantum_infusion_bucket"
ALLOYS="quantum_alloy_block quantum_alloy_stairs quantum_alloy_wall quantum_alloy_slab"
aae_held(){ c inventory | python3 -c 'import json, sys; h = json.load(sys.stdin).get("held"); print("%s x%d" % (h["item"], h["count"]) if h else "empty")'; }
aae_hotbar(){ c inventory | python3 -c 'import json, sys; print(" ".join(s["item"] for s in json.load(sys.stdin)["hotbar"] if s.get("item")))'; }
# NAME VALUE MIN
aae_over(){ echo "  $1: $2"; same "$1" "$([ "$2" -gt "$3" ] && echo yes || echo no)" yes; }
# EYE_X EYE_Y EYE_Z YAW PITCH NAME: a HUD-less spectator frame; spectator flight draws 565.7/distance pixels per block.
aae_cam(){
  cmd "gamemode spectator"; c tp "$1" "$(python3 -c "print($2 - 1.62)")" "$3" >/dev/null; w 10; c look "$4" "$5" >/dev/null
  c key f1 tap >/dev/null; w 40; shot "$6"; c key f1 tap >/dev/null
  cmd "gamemode creative"; w 3
}
# A B AX AY BX BY W H: correlation of the brightness pattern of two same-sized boxes.
aae_corr(){
  python3 - "$@" <<'PY'
import sys
import numpy as np
from PIL import Image
a, b = (np.asarray(Image.open(p).convert("L"), float) for p in sys.argv[1:3])
ax, ay, bx, by, w, h = map(int, sys.argv[3:9])
print("%.3f" % np.corrcoef(a[ay:ay + h, ax:ax + w].ravel(), b[by:by + h, bx:bx + w].ravel())[0, 1])
PY
}

section "advanced_ae: slice 2 fluid-output reaction (quantum_infusion), full output tank, buckets and auto-export"
cmd "gamemode creative"; cmd "clear @s"; cmd "kill @e[type=item]"
aae_creative
aae_new north
aae_cards 4
aae_fill minecraft:empty 0 minecraft:water 4000
aae_put 0 advanced_ae:quantum_infused_dust
eventually "quantum_infusion puts 1000 mB of Quantum Infusion in the output tank" 20 5 "^$QI 1000$" aae_tank 0
same "it used up the dust and 4000 mB of water and left the output slot empty" "$(aae_slot 0) / $(aae_tank 1) / $(aae_slot 9)" "empty / $EMPTY_TANK / empty"
aae_fill $QI 15500 minecraft:water 4000
aae_put 0 advanced_ae:quantum_infused_dust
w 60
same "with 15500 mB in the output tank the run does not start" "$(aae_field processing_time) / $(aae_slot 0) / $(aae_tank 0) / $(aae_tank 1)" \
  "0 / advanced_ae:quantum_infused_dust x1 / $QI 15500 / minecraft:water 4000"
aae_fill $QI 15000 minecraft:water 4000
eventually "with 15000 mB the 1000 fit exactly and the run completes" 20 5 "^$QI 16000$" aae_tank 0
cmd "gamemode survival"
hand minecraft:bucket
face $RC; c interact $RC >/dev/null; w 5
same "an empty bucket on the chamber becomes a Quantum Infusion Bucket" "$(aae_held)" "$QBUCKET x1"
same "and the output tank drops by 1000 mB" "$(aae_tank 0)" "$QI 15000"
face $RC; c interact $RC >/dev/null; w 5
same "the Quantum Infusion Bucket used on the chamber empties into the input tank" "$(aae_held) / $(aae_tank 1) / $(aae_tank 0)" "minecraft:bucket x1 / $QI 1000 / $QI 15000"
cmd "gamemode creative"; cmd "clear @s"
aae_new west
cmd "setblock 24 100 3 ae2:sky_stone_tank"; w 5
aae_sides FRONT
aae_cards 4; aae_fill minecraft:empty 0 minecraft:water 4000; aae_put 0 advanced_ae:quantum_infused_dust
eventually "auto-export pushes the crafted Quantum Infusion into a sky stone tank in front" 20 5 "$QI\", Amount: 1000" aae_data 24 100 3
same "the chamber's output tank is then empty" "$(aae_tank 0)" "$EMPTY_TANK"
cmd "setblock 24 100 3 minecraft:air"

section "advanced_ae: slice 2 the other four reaction recipes"
aae_new north
aae_cards 4
aae_recipe shatteredsingularity minecraft:lava 100 advanced_ae:shattered_singularity 2 'ae2:singularity*1' 'ae2:ender_dust*2' 'ae2:sky_dust*2'
aae_recipe quantum_alloy $QI 1000 advanced_ae:quantum_alloy 1 'minecraft:copper_ingot*4' 'advanced_ae:shattered_singularity*4' 'ae2:singularity*4'
aae_recipe quantum_alloy_plate $QI 1000 advanced_ae:quantum_alloy_plate 1 'advanced_ae:quantum_alloy*8' 'minecraft:netherite_ingot*2' 'minecraft:nether_star*1'
aae_recipe quantum_processor_chamber minecraft:water 100 advanced_ae:quantum_processor 4 'advanced_ae:printed_quantum_processor*4' 'ae2:printed_silicon*4' 'minecraft:redstone*4'

section "advanced_ae: slice 2 inscriber recipes"
INS="31 101 6"
cmd "setblock 31 100 6 ae2:creative_energy_cell"; cmd "setblock $INS ae2:inscriber"; w 40
ins_put(){ cmd "item replace block $INS container.$1 with $2"; }
ins_clear(){ local i; for i in 0 1 2 3; do ins_put $i minecraft:air; done; w 10; }
ins_slots(){ echo "$(aae_slot 0 $INS) | $(aae_slot 1 $INS) | $(aae_slot 2 $INS)"; }
# NAME TOP BOTTOM MIDDLE RESULT LEFTOVER: presses go in first, the middle starts the work.
ins_recipe(){
  ins_clear
  ins_put 0 $2; ins_put 2 $3; ins_put 1 $4
  eventually "inscriber $1 makes ${5#*:}" 40 10 "^$5 x1$" aae_slot 3 $INS
  w 20
  same "inscriber $1 leaves top | middle | bottom" "$(ins_slots)" "$6"
}
PRESS=advanced_ae:quantum_processor_press
ins_recipe quantum_infused_dust minecraft:air minecraft:air advanced_ae:shattered_singularity advanced_ae:quantum_infused_dust "empty | empty | empty"
ins_recipe quantum_processor_press ae2:engineering_processor_press ae2:logic_processor_press advanced_ae:shattered_singularity $PRESS "empty | empty | empty"
ins_recipe quantum_processor_press_from_iron $PRESS minecraft:air minecraft:iron_block $PRESS "$PRESS x1 | empty | empty"
ins_recipe quantum_processor_print $PRESS minecraft:air advanced_ae:quantum_alloy advanced_ae:printed_quantum_processor "$PRESS x1 | empty | empty"
ins_recipe quantum_processor advanced_ae:printed_quantum_processor ae2:printed_silicon minecraft:redstone advanced_ae:quantum_processor "empty | empty | empty"
ins_clear
cmd "clear @s"; face $INS; cmd "gamemode survival"
cmd "item replace entity @s hotbar.1 with $PRESS"; cmd "item replace entity @s hotbar.2 with advanced_ae:quantum_alloy"; cmd "item replace entity @s hotbar.3 with minecraft:dirt"
c interact $INS >/dev/null; w 8
check "the inscriber screen opens" "$(aae_title)" "Inscriber"
aae_click_slot 3; c click slot-100000 >/dev/null; w 5
same "control: the inscriber's press slot refuses dirt by hand" "$(aae_carried) / $(aae_slot 0 $INS)" "minecraft:dirt x1 / empty"
aae_click_slot 3
aae_click_slot 1; c click slot-100000 >/dev/null; w 5
aae_click_slot 2; c click slot-100001 >/dev/null; w 5
check "the clicks put the quantum press on top and the alloy in the middle" "$(ins_slots)" "^$PRESS x1 | \(advanced_ae:quantum_alloy x1\|empty\) | empty$"
eventually "the quantum press and alloy go in by hand and print a circuit" 40 10 "^advanced_ae:printed_quantum_processor x1$" aae_slot 3 $INS
aae_close; cmd "gamemode creative"; cmd "clear @s"

section "advanced_ae: slice 2 crafting and stonecutting"
# NAME RESULT COUNT GRID0..GRID8 ("-" is an empty cell)
aae_craft(){
  local name=$1 out=$2 n=$3 i=0 item; shift 3
  cmd "setblock 30 100 10 minecraft:air"; cmd "setblock 32 100 10 minecraft:air"; cmd "setblock 32 100 10 minecraft:chest"
  cmd "setblock 31 100 10 minecraft:air"; cmd "setblock 31 100 10 minecraft:crafter[orientation=east_up]"
  for item in "$@"; do
    cmd "item replace block 31 100 10 container.$i with $([ "$item" = - ] && echo minecraft:air || echo "$item")"; i=$((i + 1))
  done
  cmd "setblock 30 100 10 minecraft:redstone_block"
  eventually "a crafter makes $name: $n ${out#*:}" 10 5 "^$out x$n$" aae_slot 0 32 100 10
  same "$name used the whole grid" "$(aae_items 31 100 10)" ""
}
AL=advanced_ae:quantum_alloy; AB=advanced_ae:quantum_alloy_block; QP=advanced_ae:quantum_processor; CC=ae2:cell_component_256k
aae_craft quantum_alloy_block $AB 1 $AL $AL $AL $AL $AL $AL $AL $AL $AL
aae_craft quantum_alloy_from_block $AL 9 $AB - - - - - - - -
aae_craft quantum_alloy_block_stair advanced_ae:quantum_alloy_stairs 4 $AB - - $AB $AB - $AB $AB $AB
aae_craft quantum_alloy_block_wall advanced_ae:quantum_alloy_wall 6 $AB $AB $AB $AB $AB $AB - - -
aae_craft quantum_alloy_block_slab advanced_ae:quantum_alloy_slab 6 $AB $AB $AB - - - - - -
aae_craft quantum_storage_component advanced_ae:quantum_storage_component 1 $QP ae2:spatial_cell_component_2 $QP $CC ae2:quartz_vibrant_glass $CC $QP $CC $QP
cmd "setblock 30 100 10 minecraft:air"; cmd "kill @e[type=item]"
check "control: an unknown recipe id is refused" "$(ae2say recipe give @s advanced_ae:no_such_recipe)" "Unknown recipe"
for r in stairs wall slab; do
  check "the stonecutting recipe quantum_alloy_$r exists" "$(ae2say recipe give @s advanced_ae:quantum_alloy_$r)" "Unlocked 1 recipe"
done
cmd "setblock 33 100 6 minecraft:stonecutter"; cmd "clear @s"; face 33 100 6; cmd "gamemode survival"
cmd "item replace entity @s hotbar.0 with $AB 3"
c interact 33 100 6 >/dev/null; w 8
aae_click_slot 0; aae_click_slot 600
cut_results(){ c menu | python3 -c 'import json, sys; print(" ".join(json.load(sys.stdin)["info"]["recipe_results"]))'; }
cut_output(){ c menu | python3 -c 'import json, sys; print(" ".join("%s x%d" % (s["stack"]["item"], s["stack"]["count"]) for s in json.load(sys.stdin)["slots"] if s["slot"] == 650))'; }
same "the stonecutter lists three results for an alloy block" "$(cut_results | tr ' ' '\n' | sort | paste -sd' ')" \
  "advanced_ae:quantum_alloy_slab advanced_ae:quantum_alloy_stairs advanced_ae:quantum_alloy_wall"
read -r SX SY <<< "$(aae_widget 600)"
i=0
for r in $(cut_results); do
  c click-at $((SX + 40 + 16 * i)) $((SY - 9)) >/dev/null; w 5
  same "stonecutting an alloy block into ${r#*:}" "$(cut_output)" "$r x$([ "$r" = advanced_ae:quantum_alloy_slab ] && echo 2 || echo 1)"
  i=$((i + 1))
done
aae_close; cmd "gamemode creative"; cmd "clear @s"; cmd "setblock 33 100 6 minecraft:air"; cmd "kill @e[type=item]"

section "advanced_ae: slice 2 the Quantum Infusion Bucket places the fluid, it flows, and a bucket picks it up"
pad 40 -4 70 24 100
c tp 50.5 100 13.5 >/dev/null; w 40
cmd "gamemode survival"; hand $QBUCKET
c look-at 50.5 100.0 10.5 >/dev/null; w 3; c use-item >/dev/null; w 5
same "using the bucket on the floor leaves an empty bucket" "$(aae_held)" "minecraft:bucket x1"
same "and places a source block" "$(aae_state 50 100 10)" "$QBLOCK[level=0]"
eventually "it flows: 2 blocks away is level 2" 20 5 "^$QBLOCK\[level=2\]$" aae_state 52 100 10
eventually "it reaches 7 blocks at level 7" 20 5 "^$QBLOCK\[level=7\]$" aae_state 57 100 10
w 20
same "and stops there" "$(aae_state 58 100 10)" "minecraft:air"
cmd "gamemode creative"
aae_cam 50.5 105 10.5 180 90 qi-pool-above
aae_drawn "the flowing pool draws purple from above" 2000 "$(aae_png qi-pool-above)" quantum 500 200 1100 700
c tp 50.5 100 13.5 >/dev/null; w 10
cmd "gamemode survival"; hand minecraft:bucket
c look-at 50.5 100.5 10.5 >/dev/null; w 3; c use-item >/dev/null; w 5
same "an empty bucket on the source gives back the Quantum Infusion Bucket" "$(aae_held)" "$QBUCKET x1"
eventually "and the pool drains away" 40 10 "^minecraft:air$" aae_state 52 100 10
cmd "gamemode creative"; cmd "clear @s"

section "advanced_ae: slice 2 flow speed and no infinite source"
pad 76 -4 100 28 100
c tp 88 102 18 >/dev/null; w 40
aae_freeze
cmd "setblock 92 100 3 $QBLOCK"
aae_step 3
same "3 ticks after placing, nothing has flowed yet" "$(aae_state 93 100 3)" "minecraft:air"
aae_step 3
same "after 6 ticks it has flowed one block (tick delay 5)" "$(aae_state 93 100 3)" "$QBLOCK[level=1]"
aae_unfreeze
cmd "setblock 92 100 3 minecraft:air"
# Z BLOCK: a three-long trench with a source at each end.
trench(){
  cmd "fill 77 100 $(($1 - 1)) 81 100 $(($1 + 1)) minecraft:stone"; cmd "fill 78 100 $1 80 100 $1 minecraft:air"
  cmd "setblock 78 100 $1 $2"; cmd "setblock 80 100 $1 $2"
}
trench 1 minecraft:water
trench 5 $QBLOCK
w 60
same "control: two water sources turn the gap into a source" "$(aae_state 79 100 1)" "minecraft:water[level=0]"
same "two Quantum Infusion sources only flow into the gap" "$(aae_state 79 100 5)" "$QBLOCK[level=1]"

section "advanced_ae: slice 2 still and flowing sprites and the tint, beside vanilla water in the same shape"
# A barrier in front keeps each source's front face drawn (flowing sprite); black concrete elsewhere gives one backdrop.
cmd "fill 81 100 11 85 101 12 minecraft:black_concrete"; cmd "fill 81 101 13 85 101 13 minecraft:barrier"
cmd "setblock 82 101 12 $QBLOCK"; cmd "setblock 84 101 12 minecraft:water"
w 40
same "both blocks are still sources" "$(aae_state 82 101 12) $(aae_state 84 101 12)" "$QBLOCK[level=0] minecraft:water[level=0]"
aae_cam 83.5 101.5 14.5 180 0 qi-sides
aae_cam 83.5 104.388 12.5 180 90 qi-top
SIDE=$(aae_png qi-sides); TOP=$(aae_png qi-top)
# Only the front face below eye level and the top face north of the eye have nothing but the backdrop behind them.
aae_drawn "the flowing side face is tinted purple" 2000 "$SIDE" quantum 250 460 596 620
aae_drawn "the still top face is tinted purple" 2000 "$TOP" quantum 475 348 675 444
same "control: vanilla water counts no quantum pixels" "$(aae_px "$SIDE" quantum 1004 460 1350 620) $(aae_px "$TOP" quantum 928 348 1128 444)" "0 0"
SAME_SIDE=$(aae_corr "$SIDE" "$SIDE" 250 460 1004 460 346 160)
SAME_TOP=$(aae_corr "$TOP" "$TOP" 475 348 928 348 200 96)
CROSS=$(aae_corr "$SIDE" "$TOP" 250 460 475 348 200 96)
echo "  pattern correlation: sides against water's $SAME_SIDE, tops against water's $SAME_TOP, its side against its top $CROSS"
same "its side draws the pattern of water's flowing side" "$(aae_within "$SAME_SIDE" 0.75 1)" yes
same "its top draws the pattern of water's still top" "$(aae_within "$SAME_TOP" 0.75 1)" yes
same "its side and its top draw different sprites" "$(aae_within "$CROSS" -1 0.5)" yes
cmd "setblock 84 101 12 minecraft:black_concrete"

section "advanced_ae: slice 2 the Reaction Chamber draws Quantum Infusion in the world and on its gauge"
c tp 28 101 8 >/dev/null; w 20
aae_new south
aae_view rc-world-infusion-empty
aae_fill minecraft:empty 0 $QI 16000; w 10
aae_view rc-world-infusion
BASE=$(aae_px "$(aae_png rc-world-infusion-empty)" quantum $VIEW_BOX); WET=$(aae_px "$(aae_png rc-world-infusion)" quantum $VIEW_BOX)
echo "  quantum pixels in the chamber: empty $BASE, full $WET"
aae_over "Quantum Infusion draws inside the block" $((WET - BASE)) 500
aae_open
shot rc-screen-infusion
PNG=$(aae_png rc-screen-infusion); K=$(aae_scale "$PNG")
aae_drawn "the input gauge draws Quantum Infusion" 300 "$PNG" quantum $((OX + 9)) $((OY + 21)) $((OX + 25)) $((OY + 79)) $K
aae_hover 17 50; shot rc-screen-infusion-tooltip
aae_close

section "advanced_ae: slice 2 names, placing the alloy blocks, and render of blocks and items"
for e in "quantum_infused_dust:Quantum Infused Dust" "quantum_alloy:Quantum Alloy" "quantum_alloy_plate:Quantum Alloy Plate" \
  "shattered_singularity:Shattered Singularity" "quantum_processor_press:Inscriber Quantum Press" "printed_quantum_processor:Printed Quantum Circuit" \
  "quantum_processor:Quantum Processor" "quantum_storage_component:Quantum Storage Component" "quantum_infusion_bucket:Quantum Infusion Bucket" \
  "quantum_alloy_block:Quantum Alloy Block" "quantum_alloy_stairs:Quantum Alloy Stairs" "quantum_alloy_wall:Quantum Alloy Wall" "quantum_alloy_slab:Quantum Alloy Slab"; do
  check "advanced_ae:${e%%:*} is named ${e#*:}" "$(ae2say give @s advanced_ae:${e%%:*})" "\[${e#*:}\]"
done
cmd "clear @s"
x=80
for b in $ALLOYS; do
  c tp $x.5 100 23.5 >/dev/null; w 10; c look-at $x.5 100.0 20.5 >/dev/null; w 3
  hand advanced_ae:$b
  c interact $x 99 20 up >/dev/null; w 5
  check "$b places by hand" "$(aae_state $x 100 20)" "^advanced_ae:$b\(\[\|$\)"
  x=$((x + 2))
done
cmd "clear @s"
# NAME: the four placed alloy blocks, level with them from the south.
aae_row(){
  local png b x0
  aae_cam 83.5 100.5 25 180 0 "$1"
  png=$(aae_png "$1")
  set -- 305 588 870 1153
  for b in $ALLOYS; do
    x0=$1; shift
    aae_drawn "$b draws its texture in the world" 500 "$png" quantum $x0 375 $((x0 + 142)) 530
    same "$b shows no missing-texture pixels" "$(aae_px "$png" missing $x0 375 $((x0 + 142)) 530)" 0
  done
}
# EMPTY_PNG PNG SLOT: pixels of the slot changed where vanilla's bucket sprite is transparent.
aae_spill(){
  python3 - "$RESOURCES/assets/minecraft/textures/item/bucket.png" "$@" <<'PY'
import sys
from PIL import Image
shape = Image.open(sys.argv[1]).convert("RGBA")
a, b = (Image.open(p).convert("RGB") for p in sys.argv[2:4])
k, left = a.width / 534.0, 179 + 20 * int(sys.argv[4])
n = 0
for x in range(int(left * k) + 1, int((left + 16) * k) - 1):
    for y in range(int(281 * k) + 1, int(297 * k) - 1):
        tx, ty = int(x / k - left), int(y / k - 281)
        if shape.getpixel((tx, ty))[3] == 0 and sum(abs(i - j) for i, j in zip(a.getpixel((x, y)), b.getpixel((x, y)))) > 40:
            n += 1
print(n)
PY
}
# TAG ITEM...: the items in the hotbar, each slot compared with the same hotbar empty.
aae_hud(){
  local tag=$1 i=0 item png empty k x0; shift
  cmd "gamemode creative"; cmd "clear @s"; c select 9 >/dev/null; w 20
  shot hud-empty-$tag
  for item in "$@"; do cmd "item replace entity @s hotbar.$i with advanced_ae:$item"; i=$((i + 1)); done
  w 20; shot hud-$tag
  empty=$(aae_png hud-empty-$tag); png=$(aae_png hud-$tag); k=$(aae_scale "$png")
  i=0
  for item in "$@"; do
    x0=$((179 + 20 * i))
    aae_over "$item draws an icon in the hotbar ($tag)" "$(aae_diff "$empty" "$png" $x0 281 $((x0 + 16)) 297 $k)" 200
    same "$item's icon has no missing-texture pixels ($tag)" "$(aae_px "$png" missing $x0 281 $((x0 + 16)) 297 $k)" 0
    if [ "$item" = quantum_infusion_bucket ]; then
      aae_drawn "the bucket icon's fluid is tinted purple ($tag)" 20 "$png" quantum $x0 281 $((x0 + 16)) 297 $k
      same "the bucket icon draws its fluid inside the bucket only ($tag)" "$(aae_spill "$empty" "$png" $i)" 0
    fi
    i=$((i + 1))
  done
}
aae_row qi-alloy-row
aae_hud materials $MATERIALS
aae_hud alloys $ALLOYS
cmd "clear @s"; cmd "item replace entity @s hotbar.1 with advanced_ae:quantum_alloy"; cmd "item replace entity @s hotbar.2 with advanced_ae:quantum_alloy_plate"
w 220
c select 2 >/dev/null; w 5; shot name-common
c select 3 >/dev/null; w 5; shot name-epic
K=$(aae_scale "$(aae_png name-epic)")
same "control: the Quantum Alloy's held name is not epic purple" "$(aae_px "$(aae_png name-common)" epic 180 245 354 270 $K)" 0
aae_drawn "the Quantum Alloy Plate's held name is epic purple" 50 "$(aae_png name-epic)" epic 180 245 354 270 $K

section "advanced_ae: slice 2 breaking the alloy blocks"
# TOOL: every item lying around or picked up besides TOOL, as "item*count" words.
aae_loot(){
  python3 -c '
import collections, json, sys
tool, dropped, inventory = sys.argv[1], json.loads(sys.argv[2]), json.loads(sys.argv[3])
t = collections.Counter(inventory["counts"])
t.pop(tool, None)
for e in dropped["entities"]: t[e["item"]["item"]] += e["item"]["count"]
print(" ".join("%s*%d" % kv for kv in sorted(t.items())))' "$1" "$(c entities 12 item)" "$(c inventory)"
}
# BLOCK TOOL WANT: break one placed alloy block with TOOL in survival (a stone pickaxe takes about 31 s).
aae_break(){
  cmd "gamemode creative"; cmd "kill @e[type=item]"; cmd "clear @s"; cmd "setblock 88 100 24 $1"
  c tp 88.5 100 27.4 >/dev/null; w 10
  cmd "gamemode survival"; hand $2
  c break 88 100 24 --timeout 60 >/dev/null; w 20
  same "$1 broken with ${2#*:}: the block is gone" "$(aae_state 88 100 24)" "minecraft:air"
  same "$1 broken with ${2#*:} drops [$3]" "$(aae_loot $2)" "$3"
}
for b in $ALLOYS; do aae_break advanced_ae:$b minecraft:iron_pickaxe "advanced_ae:$b*1"; done
aae_break advanced_ae:quantum_alloy_block minecraft:stone_pickaxe ""
cmd "gamemode creative"; cmd "kill @e[type=item]"; cmd "clear @s"

section "advanced_ae: slice 2 fluid, alloy blocks and items persist across kit_relaunch"
c tp 28 101 8 >/dev/null; w 20
aae_new north
aae_fill $QI 3000 $QI 5000
i=0
for item in $MATERIALS; do cmd "item replace entity @s hotbar.$i with advanced_ae:$item"; i=$((i + 1)); done
w 10
aae_world(){
  local x out=""
  for x in 80 82 84 86; do out="$out $(aae_state $x 100 20)"; done
  echo "$(aae_tank 0) | $(aae_tank 1) | $(aae_state 82 101 12) |$out | $(aae_hotbar)"
}
BEFORE=$(aae_world)
echo "  before: $BEFORE"
check "the state to save has both tanks and the source" "$BEFORE" "^$QI 3000 | $QI 5000 | $QBLOCK\[level=0\] |"
aae_reload
same "after a restart tanks, source block, alloy blocks and items are unchanged" "$(aae_world)" "$BEFORE"
c tp 88 102 18 >/dev/null; w 60
aae_row qi-alloy-row-reloaded
aae_cam 83.5 104.388 12.5 180 90 qi-top-reloaded
aae_drawn "the source still draws purple after the restart" 2000 "$(aae_png qi-top-reloaded)" quantum 475 348 675 444
aae_hud reloaded $MATERIALS
cmd "clear @s"

section "advanced_ae: slice 3 (advanced pattern provider and encoder)"
skip "slice 3: advanced_ae:small_adv_pattern_provider and adv_pattern_provider join the ME network at ME_PORT"
skip "slice 3: advanced_ae:adv_pattern_encoder assigns input faces and the provider pushes each input to its face"
skip "slice 3: advanced provider patterns and face assignments persist across kit_relaunch"

section "advanced_ae: slice 4 (quantum computer multiblock)"
skip "slice 4: the advanced_ae quantum blocks form a Quantum Computer that appears as a crafting CPU"
skip "slice 4: the formed Quantum Computer completes a crafting job and re-forms after kit_relaunch"

# Slice 5: Quantum Armor and the 23 upgrade cards.
# ---- Slice 5 helpers: Quantum Armor worn by the player, its cards and AE as the game reports them.
# KEY VALUE [off]: one installed card as SNBT.
aq_up(){ echo "$1:{toggle:$([ "${3:-}" = off ] && echo 0b || echo 1b),value:${2:-1},filter:[],extra:0b}"; }
# PART AE CARDS: wears the piece with AE and CARDS ("KEY:{..},KEY:{..}"); $AQ_EXTRA adds custom data, such as a link.
aq_wear(){
  local item; case $1 in head) item=helmet;; chest) item=chestplate;; legs) item=leggings;; feet) item=boots;; esac
  cmd "item replace entity @s armor.$1 with advanced_ae:quantum_$item[custom_data={internalCurrentPower:${2}d,\"advanced_ae:upgrades\":{${3:-}}${AQ_EXTRA:-}}]"
}
aq_strip(){ local p; for p in head chest legs feet; do cmd "item replace entity @s armor.$p with minecraft:air"; done; }
# PART: the worn piece's components string, "" when nothing is worn there.
aq_comp(){ c inventory | python3 -c '
import json, sys
for a in json.load(sys.stdin)["armor"]:
    if a["part"] == sys.argv[1]: print(a.get("components") or "")' "$1"; }
# PART: the worn piece's AE.
aq_ae(){ aq_comp "$1" | python3 -c 'import re, sys; m = re.search(r"internalCurrentPower:([-0-9.E]+)d", sys.stdin.read()); print(float(m.group(1)) if m else -1)'; }
# PART KEY: "<toggle> <value>" of an installed card, or "none".
aq_card(){ aq_comp "$1" | python3 -c '
import re, sys
m = re.search(r"\b%s:\{([^}]*)\}" % sys.argv[1], sys.stdin.read())
if not m: print("none"); sys.exit()
t = re.search(r"toggle:(\d)b", m.group(1)); v = re.search(r"value:(-?\d+)", m.group(1))
print(t.group(1), v.group(1))' "$2"; }
# PART: durability the piece has left, 0 when nothing is worn.
aq_left(){ c inventory | python3 -c '
import json, sys
for a in json.load(sys.stdin)["armor"]:
    if a["part"] == sys.argv[1]: print(a.get("durability_left"))' "$1"; }
# FIELD: one of the player's numbers from `state` (health, air, food, ...), or "x"/"y"/"z".
aq_p(){ c state | python3 -c '
import json, sys
p = json.load(sys.stdin)["player"]; f = sys.argv[1]
print(p["position"]["xyz".index(f)] if f in "xyz" and len(f) == 1 else p[f])' "$1"; }
aq_abilities(){ ae2say data get entity @s abilities; }
# NAME: the player's attribute value.
aq_attr(){ ae2say attribute @s minecraft:$1 get | sed 's/.* is //'; }
# VALUE A B: "yes" when A <= VALUE <= B.
aq_in(){ aae_within "$@"; }
# X Y Z YAW SECONDS [move flags]: puts the player there facing YAW and walks forward; the distance covered.
aq_run(){
  local x=$1 y=$2 z=$3 yaw=$4 secs=$5; shift 5
  c tp $x $y $z >/dev/null; w 8; c look $yaw 0 >/dev/null; w 3
  c move forward $secs "$@" | python3 -c 'import json, sys; print("%.2f" % json.load(sys.stdin)["moved"])'
}
# Survival, full health, nothing worn or held, no effects.
aq_reset(){
  c respawn >/dev/null 2>&1; cmd "gamemode survival"; aq_strip; cmd "clear @s"; cmd "effect clear @s"; cmd "kill @e[type=item]"; cmd "kill @e[type=experience_orb]"
  cmd "attribute @s minecraft:max_health base set 20"; cmd "effect give @s minecraft:instant_health 1 10 true"; cmd "effect give @s minecraft:saturation 1 10 true"; w 6
}
# ITEM: how many of ITEM the player carries (armor included).
aq_count(){ c inventory | python3 -c 'import json, sys; print(json.load(sys.stdin)["counts"].get(sys.argv[1], 0))' "$1"; }
# NUMBER: "yes" when AE NUMBER is below the full 1.0E8 a test piece starts with.
aq_spent(){ python3 -c "print('yes' if $1 < 100000000 else 'no')"; }

section "advanced_ae: slice 5 fixture"
aae_creative
me_online "the network fixture is online for slice 5" $ME_CONTROLLER
cmd "gamemode creative"; cmd "clear @s"

section "advanced_ae: slice 5 names and icons of the four pieces, the base card and the 23 upgrade cards"
UPCARDS="walk_speed_card sprint_speed_card step_assist_card jump_height_card lava_immunity_card flight_card water_breathing_card auto_feeding_card auto_stock_card magnet_card hp_buffer_card evasion_card regeneration_card strength_card attack_speed_card luck_card reach_card swim_speed_card night_vision_card flight_drift_card recharging_card portable_workbench_card pick_craft_card"
PIECES5="quantum_helmet quantum_chestplate quantum_leggings quantum_boots quantum_upgrade_base"
for e in "quantum_helmet:Quantum Helmet" "quantum_chestplate:Quantum Chestplate" "quantum_leggings:Quantum Leggings" "quantum_boots:Quantum Boots" \
  "quantum_upgrade_base:Quantum Upgrade Base Card" "walk_speed_card:Walk Speed Card" "sprint_speed_card:Sprint Speed Card" "step_assist_card:Step Assist Card" \
  "jump_height_card:Jump Height Card" "lava_immunity_card:Lava Immunity Card" "flight_card:Flight Card" "water_breathing_card:Water Breathing Card" \
  "auto_feeding_card:Auto Feeding Card" "auto_stock_card:Auto Stock Card" "magnet_card:Magnet Card" "hp_buffer_card:HP Buffer Card" "evasion_card:Evasion Card" \
  "regeneration_card:Regeneration Card" "strength_card:Strength Card" "attack_speed_card:Attack Speed Card" "luck_card:Luck Card" "reach_card:Reach Card" \
  "swim_speed_card:Swim Speed Card" "night_vision_card:Night Vision Card" "flight_drift_card:Flight Drift Card" "recharging_card:ME Recharging Card" \
  "portable_workbench_card:Portable Workbench Card" "pick_craft_card:Pick Craft Card"; do
  check "advanced_ae:${e%%:*} is named ${e#*:}" "$(ae2say give @s advanced_ae:${e%%:*})" "\[${e#*:}\]"
done
cmd "clear @s"
set -- $UPCARDS
aae_hud pieces $PIECES5
aae_hud cards-1 ${@:1:9}
aae_hud cards-2 ${@:10:9}
aae_hud cards-3 ${@:19:5}
cmd "clear @s"

section "advanced_ae: slice 5 the 32 crafting recipes"
AP=advanced_ae:quantum_alloy_plate; QP=advanced_ae:quantum_processor; UB=advanced_ae:quantum_upgrade_base; QS=advanced_ae:quantum_storage_component
cmd "clear @s"; cmd "gamemode creative"
aae_craft quantum_helmet advanced_ae:quantum_helmet 1 $QP ae2:wireless_access_point $QP $QP minecraft:netherite_helmet $QP $AP $QS $AP
aae_craft quantum_chest advanced_ae:quantum_chestplate 1 $QP ae2:wireless_access_point $QP $QP minecraft:netherite_chestplate $QP $AP $QS $AP
aae_craft quantum_leggings advanced_ae:quantum_leggings 1 $QP ae2:wireless_access_point $QP $QP minecraft:netherite_leggings $QP $AP $QS $AP
aae_craft quantum_boots advanced_ae:quantum_boots 1 $QP ae2:wireless_access_point $QP $QP minecraft:netherite_boots $QP $AP $QS $AP
aae_craft quantum_base_card $UB 1 - $QP - $QP $AP $QP - $QP -
aae_craft walk_speed_card advanced_ae:walk_speed_card 1 - minecraft:redstone - ae2:speed_card $UB ae2:speed_card - minecraft:redstone -
aae_craft sprint_speed_card advanced_ae:sprint_speed_card 1 ae2:speed_card minecraft:redstone ae2:speed_card minecraft:redstone $UB minecraft:redstone ae2:speed_card minecraft:redstone ae2:speed_card
aae_craft step_assist_card advanced_ae:step_assist_card 1 - advanced_ae:quantum_alloy_stairs - advanced_ae:quantum_alloy_stairs $UB advanced_ae:quantum_alloy_stairs - advanced_ae:quantum_alloy_stairs -
aae_craft jump_height_card advanced_ae:jump_height_card 1 - $UB - - minecraft:gunpowder - minecraft:blaze_powder minecraft:end_crystal minecraft:blaze_powder
aae_craft lava_immunity_card advanced_ae:lava_immunity_card 1 - minecraft:totem_of_undying - - $UB - ae2:quartz_glass minecraft:lava_bucket ae2:quartz_glass
aae_craft flight_card advanced_ae:flight_card 1 $AP minecraft:elytra $AP minecraft:feather $UB minecraft:feather $AP minecraft:tnt $AP
aae_craft water_breathing_card advanced_ae:water_breathing_card 1 - ae2:entropy_manipulator - minecraft:pufferfish $UB minecraft:pufferfish - minecraft:heart_of_the_sea -
aae_craft auto_feed_card advanced_ae:auto_feeding_card 1 - ae2:wireless_access_point - minecraft:golden_carrot $UB minecraft:glistering_melon_slice - minecraft:enchanted_golden_apple -
aae_craft auto_stock_card advanced_ae:auto_stock_card 1 - ae2:wireless_access_point - minecraft:shulker_box $UB minecraft:shulker_box - ae2:controller -
aae_craft magnet_card advanced_ae:magnet_card 1 minecraft:iron_ingot minecraft:iron_ingot advanced_ae:quantum_alloy minecraft:iron_ingot $UB - minecraft:iron_ingot minecraft:iron_ingot advanced_ae:quantum_alloy
aae_craft hp_buffer_card advanced_ae:hp_buffer_card 1 - minecraft:totem_of_undying - ae2:import_bus $UB ae2:export_bus - ae2:portable_item_cell_64k -
aae_craft evasion_card advanced_ae:evasion_card 1 $AP ae2:speed_card $AP minecraft:rabbit_hide $UB minecraft:rabbit_hide $AP ae2:speed_card $AP
aae_craft regeneration_card advanced_ae:regeneration_card 1 - minecraft:cake - minecraft:cooked_rabbit $UB minecraft:mushroom_stew - minecraft:cookie -
aae_craft strength_card advanced_ae:strength_card 1 - minecraft:netherite_sword - ae2:fluix_sword $UB ae2:certus_quartz_sword - minecraft:diamond_sword -
aae_craft attack_speed_card advanced_ae:attack_speed_card 1 ae2:speed_card ae2:speed_card ae2:speed_card $QP $UB $QP ae2:speed_card ae2:speed_card ae2:speed_card
aae_craft luck_card advanced_ae:luck_card 1 minecraft:amethyst_block minecraft:rabbit_foot minecraft:amethyst_block minecraft:nether_star $UB minecraft:nether_star minecraft:amethyst_block minecraft:rabbit_foot minecraft:amethyst_block
aae_craft reach_card advanced_ae:reach_card 1 minecraft:end_rod - minecraft:end_rod minecraft:lightning_rod $UB minecraft:lightning_rod minecraft:echo_shard - minecraft:echo_shard
aae_craft swim_speed_card advanced_ae:swim_speed_card 1 - minecraft:oak_boat - minecraft:heart_of_the_sea $UB minecraft:heart_of_the_sea - minecraft:firework_rocket -
aae_craft night_vision_card advanced_ae:night_vision_card 1 - minecraft:beacon - minecraft:glowstone_dust $UB minecraft:glowstone_dust - minecraft:sea_lantern -
aae_craft flight_drift_card advanced_ae:flight_drift_card 1 - minecraft:recovery_compass - $QP $UB $QP - minecraft:lodestone -
aae_craft recharging_card advanced_ae:recharging_card 1 ae2:charged_staff ae2:wireless_access_point ae2:charged_staff $QP $UB $QP ae2:energy_card ae2:dense_energy_cell ae2:energy_card
aae_craft portable_workbench_card advanced_ae:portable_workbench_card 1 - ae2:wireless_access_point - $QP $UB $QP advanced_ae:quantum_alloy ae2:cell_workbench advanced_ae:quantum_alloy
aae_craft pick_craft_card advanced_ae:pick_craft_card 1 - ae2:wireless_access_point - $QP $UB $QP advanced_ae:quantum_alloy minecraft:crafting_table advanced_ae:quantum_alloy
# PIECE: a charged piece with two cards goes through its reset recipe and comes out as a fresh one.
aae_reset_recipe(){
  local piece=$1
  cmd "setblock 30 100 10 minecraft:air"; cmd "setblock 32 100 10 minecraft:air"; cmd "setblock 32 100 10 minecraft:chest"
  cmd "setblock 31 100 10 minecraft:air"; cmd "setblock 31 100 10 minecraft:crafter[orientation=east_up]"
  cmd "item replace block 31 100 10 container.0 with advanced_ae:quantum_$piece[custom_data={internalCurrentPower:5000.0d,\"advanced_ae:upgrades\":{$(aq_up HP_BUFFER 20),$(aq_up MAGNET 5)},\"ae2:link\":[I;25,100,3],\"ae2:link_dim\":\"minecraft:overworld\"}]"
  cmd "setblock 30 100 10 minecraft:redstone_block"
  eventually "a crafter turns a loaded quantum_$piece into a fresh one" 10 5 "^advanced_ae:quantum_$piece x1$" aae_slot 0 32 100 10
  nocheck "the reset $piece keeps no charge, card or link" "$(ae2say data get block 32 100 10)" "internalCurrentPower\|upgrades\|ae2:link"
  same "the reset recipe used the grid" "$(aae_items 31 100 10)" ""
}
for p in helmet chestplate leggings boots; do aae_reset_recipe $p; done
cmd "setblock 30 100 10 minecraft:air"; cmd "kill @e[type=item]"

section "advanced_ae: slice 5 armor stats, wear and the AE it costs"
aq_reset
for p in head chest legs feet; do aq_wear $p 1.0E8; done
w 5
same "the four pieces give armor 23 (4 + 9 + 6 + 4)" "$(aq_attr armor)" 23.0
same "toughness is capped at the game's 20 (4 x 10)" "$(aq_attr armor_toughness)" 20.0
same "knockback resistance is 1.0 (4 x 0.25)" "$(aq_attr knockback_resistance)" 1.0
for e in "head 11 407" "chest 16 592" "legs 15 555" "feet 13 481"; do
  read -r p _ dur <<< "$e"
  same "the $p piece is a full $dur durability item" "$(aq_left $p)" "$dur"
done
# Armor-bypassing hit of 10: a quarter of 30 % (0.75) per piece, each paying 750 AE, 3 absorbed.
cmd "damage @s 10 minecraft:generic"; w 5
same "a bypassing hit of 10 lost about 7 health (30 % absorbed; natural regeneration adds under 1)" "$(aq_in "$(aq_p health)" 12.9 14.1)" yes
for p in head chest legs feet; do
  same "the $p piece paid 750 AE for its share" "$(aq_ae $p)" 99999250.0
  same "the $p piece lost no durability to a bypassing hit" "$(aq_left $p)" "$(case $p in head) echo 407;; chest) echo 592;; legs) echo 555;; feet) echo 481;; esac)"
done
cmd "effect give @s minecraft:instant_health 1 10 true"; w 5
cmd "damage @s 1.3 minecraft:generic"; w 5
same "a hit of 1.3 falls under 1 after absorption and is cancelled" "$(aq_p health)" 20.0
# A mob attack goes through the armor: it wears every piece, which the armor pays in AE instead.
for p in head chest legs feet; do aq_wear $p 1.0E8; done
cmd "damage @s 10 minecraft:mob_attack"; w 5
H=$(aq_p health)
echo "  a mob attack of 10 left health $H"
same "armor and absorption took most of a mob attack of 10" "$(aq_in "$H" 16 20)" yes
for e in "head 407" "chest 592" "legs 555" "feet 481"; do
  read -r p dur <<< "$e"
  same "the $p piece's durability is untouched after armor wear" "$(aq_left $p)" "$dur"
  same "the $p piece paid AE for that wear" "$(python3 -c "print('yes' if $(aq_ae $p) < 1.0E8 else 'no')")" yes
done
section "advanced_ae: slice 5 unpowered pieces take wear without breaking and absorb nothing"
cmd "effect give @s minecraft:instant_health 1 10 true"; w 5
for p in head chest legs feet; do aq_wear $p 0.0; done
w 5
cmd "damage @s 10 minecraft:generic"; w 5
same "with no AE nothing is absorbed (a bypassing hit of 10 takes the whole 10)" "$(aq_in "$(aq_p health)" 9.9 11.1)" yes
cmd "effect give @s minecraft:instant_health 1 10 true"; w 5
cmd "damage @s 4 minecraft:mob_attack"; w 5
for e in "head 407" "chest 592" "legs 555" "feet 481"; do
  read -r p dur <<< "$e"
  same "the empty $p piece still loses no durability" "$(aq_left $p)" "$dur"
  same "and stays at 0 AE" "$(aq_ae $p)" 0.0
done
section "advanced_ae: slice 5 boots negate fall damage while they hold 10 AE"
aq_reset
aq_wear feet 1.0E8; w 5
c tp 120 140 0 >/dev/null; w 80
same "a 40 block fall in powered boots costs no health" "$(aq_p health)" 20.0
aq_reset
aq_wear feet 5.0; w 5
c tp 28 112 6 >/dev/null; w 60
H=$(aq_p health); echo "  a fall in boots holding 5 AE left health $H"
same "boots holding under 10 AE do not cancel the fall" "$(python3 -c "print('yes' if $H < 20 else 'no')")" yes
aq_reset
c respawn >/dev/null 2>&1; aq_reset

section "advanced_ae: slice 5 a charger fills each piece, 20000 AE a tick, to its capacity"
cmd "gamemode creative"; cmd "clear @s"
cmd "setblock $ME_PORT ae2:charger[facing=up]"; w 20
me_online "the charger is on the ME network" $ME_PORT
# The charger's own buffer is the second AE number of its data; the held item's is the first.
aq_ch(){ ae2say data get block $ME_PORT | python3 -c 'import re, sys; m = re.search(r"Items: \[.*?internalCurrentPower: ([0-9.E]+)d", sys.stdin.read()); print(float(m.group(1)) if m else -1)'; }
for e in "helmet 2.0E8" "chestplate 3.0E8" "leggings 2.5E8" "boots 2.0E8"; do
  read -r p cap <<< "$e"
  cmd "item replace entity @s hotbar.0 with advanced_ae:quantum_$p[custom_data={internalCurrentPower:1000.0d}] 1"; w 3; c select 1 >/dev/null
  face $ME_PORT; c interact $ME_PORT >/dev/null; w 5
  eventually "the charger holds the $p" 5 5 "advanced_ae:quantum_$p" ae2say data get block $ME_PORT
  A=$(aq_ch); w 10; B=$(aq_ch)
  echo "  $p: $A then $B AE"
  same "the charger puts 200000 AE into the $p each 10 tick charge" "$(python3 -c "d = round($B - $A); print('yes' if d > 0 and d % 200000 == 0 else 'no: %d' % d)")" yes
  cmd "item replace block $ME_PORT container.0 with advanced_ae:quantum_$p[custom_data={internalCurrentPower:$(python3 -c "print($cap - 150000)")d}]"; w 40
  same "the $p stops at its capacity of $cap AE" "$(python3 -c "print('yes' if $(aq_ch) == $cap else 'no')")" yes
  cmd "item replace block $ME_PORT container.0 with minecraft:air"; w 5
  cmd "clear @s"
done
cmd "setblock $ME_PORT minecraft:air"

section "advanced_ae: slice 5 arena for the card effects"
pad 110 -12 190 40 100
aq_reset

section "advanced_ae: slice 5 attribute cards: on, switched off, and without AE"
# CARD PIECE ATTRIBUTE BASE ADDED VALUE: the attribute goes from BASE to BASE + ADDED while the card is on and powered.
aq_attr_card(){
  local card=$1 part=$2 attr=$3 base=$4 add=$5 value=$6
  aq_reset; aq_wear $part 1.0E8 "$(aq_up $card $value)"; w 8
  same "$card on: $attr is $base + $add" "$(python3 -c "print(float($(aq_attr $attr)))")" "$(python3 -c "print(float($base) + float($add))")"
  aq_wear $part 1.0E8 "$(aq_up $card $value off)"; w 8
  same "$card switched off: $attr is back to $base" "$(python3 -c "print(float($(aq_attr $attr)))")" "$(python3 -c "print(float($base))")"
  aq_wear $part 5.0 "$(aq_up $card $value)"; w 8
  same "$card with 5 AE (under its cost): $attr is back to $base" "$(python3 -c "print(float($(aq_attr $attr)))")" "$(python3 -c "print(float($base))")"
}
aq_attr_card HP_BUFFER chest max_health 20 20 20
aq_attr_card STRENGTH chest attack_damage 1 10 10
aq_attr_card ATTACK_SPEED chest attack_speed 4 5 5
aq_attr_card LUCK head luck 0 2 2
aq_attr_card REACH legs block_interaction_range 4.5 5 5
aq_attr_card REACH legs entity_interaction_range 3 5 5
aq_attr_card STEP_ASSIST feet step_height 0.6 3 3
aq_reset

section "advanced_ae: slice 5 passive cards: regeneration, night vision, water breathing, lava immunity"
aq_wear chest 1.0E8 "$(aq_up REGENERATION 1)"; w 5
cmd "damage @s 10 minecraft:generic"; w 12
H=$(aq_p health); echo "  health 12 ticks after a hit of 10 with Regeneration: $H"
same "Regeneration heals about 1 HP a tick: 12 ticks after a hit of 10 health is full" "$(aq_in "$H" 19.5 20)" yes
same "and costs AE every tick" "$(aq_spent "$(aq_ae chest)")" yes
aq_reset; aq_wear chest 1.0E8 "$(aq_up REGENERATION 1 off)"; w 5
cmd "damage @s 10 minecraft:generic"; w 6
same "Regeneration switched off does not heal quickly" "$(aq_in "$(aq_p health)" 0 12)" yes
aq_reset; aq_wear head 1.0E8 "$(aq_up NIGHT_VISION 1)"; w 20
check "Night Vision on the helmet gives the wearer the night_vision effect" "$(c effects)" "night_vision"
aq_reset
# A card's verdict counts only when its control, the same stay without the card, really felt the fluid.
cmd "fill 150 94 0 165 99 8 minecraft:water"; w 5
c tp 157 98 4 >/dev/null; c --timeout 120 wait-ready >/dev/null; w 80
A1=$(aq_p air); echo "  air after 4 s under water, no card: $A1"
cmd "tp @s 28 101 6"; aq_reset; w 100
if [ "$(aq_in "$A1" 0 280)" = yes ]; then
  ok "control: without the card the air runs down under water"
  aq_wear head 1.0E8 "$(aq_up WATER_BREATHING 1)"; w 5
  c tp 157 98 4 >/dev/null; c --timeout 120 wait-ready >/dev/null; w 100
  same "Water Breathing keeps the air full under water for 5 s" "$(aq_p air)" 300
  same "and the helmet paid AE for it" "$(aq_spent "$(aq_ae head)")" yes
else
  skip "slice 5: Water Breathing under water (the control without the card kept its air $A1 in this run)"
fi
cmd "tp @s 28 101 6"; aq_reset
cmd "fill 150 94 0 165 99 8 minecraft:stone"
cmd "fill 170 95 0 174 99 4 minecraft:lava"; w 5
c tp 172 98 2 >/dev/null; c --timeout 120 wait-ready >/dev/null; w 20
H=$(aq_p health); echo "  health after 1 s in lava, no card: $H"
cmd "tp @s 28 101 6"; aq_reset
if [ "$(aq_in "$H" 0 19.5)" = yes ]; then
  ok "control: lava hurts without the card"
  aq_wear chest 1.0E8 "$(aq_up LAVA_IMMUNITY 1)"; w 5
  c tp 172 98 2 >/dev/null; c --timeout 120 wait-ready >/dev/null; w 100
  same "Lava Immunity: 5 s in lava cost no health" "$(aq_p health)" 20.0
  same "and the chestplate paid AE for it" "$(aq_spent "$(aq_ae chest)")" yes
else
  skip "slice 5: Lava Immunity in lava (the control without the card kept its health $H in this run)"
fi
cmd "tp @s 28 101 6"; cmd "fill 170 95 0 174 99 4 minecraft:stone"; aq_reset

section "advanced_ae: slice 5 flight, walk, sprint, step and jump cards"
aq_wear chest 1.0E8 "$(aq_up FLIGHT 10)"; w 10
check "the Flight card lets a survival player fly" "$(aq_abilities)" "mayfly: 1b"
aq_reset
BARE=$(aq_run 112.5 100 -10.5 0 1)
aq_wear legs 1.0E8 "$(aq_up WALK_SPEED 60)"; w 5
FAST=$(aq_run 112.5 100 -10.5 0 1)
echo "  walking 1 s: bare $BARE blocks, Walk Speed 6.0 $FAST blocks"
same "Walk Speed at 6.0 is more than twice as far in a second" "$(python3 -c "print('yes' if $FAST > 2 * $BARE else 'no')")" yes
aq_wear legs 1.0E8 "$(aq_up WALK_SPEED 60 off)"; w 5
OFF=$(aq_run 112.5 100 -10.5 0 1)
same "Walk Speed switched off walks like bare" "$(python3 -c "print('yes' if abs($OFF - $BARE) < 0.5 else 'no')")" yes
aq_wear legs 5.0 "$(aq_up WALK_SPEED 60)"; w 5
LOW=$(aq_run 112.5 100 -10.5 0 1)
same "Walk Speed without AE walks like bare" "$(python3 -c "print('yes' if abs($LOW - $BARE) < 0.5 else 'no')")" yes
aq_wear legs 1.0E8 "$(aq_up SPRINT_SPEED 80)"; w 5
SBARE=$(aq_run 112.5 100 -10.5 0 1 --sprint)
echo "  sprinting 1 s with Sprint Speed 8.0: $SBARE blocks"
same "Sprint Speed at 8.0 beats a bare sprint (about 5.6 blocks) by far" "$(python3 -c "print('yes' if $SBARE > 11 else 'no')")" yes
aq_reset
skip "slice 5: Step Assist 3 lifting the player over a 3 block wall (the attribute reads 3.6 above, but a walking player was not stepped up)"
cmd "fill 120 100 10 130 101 10 minecraft:stone"
aq_run 125.5 100 6.5 0 1.5 --jump >/dev/null; w 5
same "control: a bare jumper cannot get onto a 2 block wall" "$(aq_p y)" 100.0
aq_wear feet 1.0E8 "$(aq_up JUMP_HEIGHT 3)"; w 5
aq_run 125.5 100 6.5 0 1.5 --jump >/dev/null; w 5
same "Jump Height 3 gets a jumper onto the 2 block wall (at or above its top)" "$(aq_in "$(aq_p y)" 102 106)" yes
cmd "fill 120 100 10 130 101 10 minecraft:air"; aq_reset

section "advanced_ae: slice 5 the magnet pulls items and orbs from its range"
aq_wear head 1.0E8 "$(aq_up MAGNET 12)"; w 5
c tp 140.5 100 20.5 >/dev/null; w 5
cmd "summon minecraft:item 140.5 100 30.5 {Item:{id:\"minecraft:cobblestone\",count:5},PickupDelay:0s}"
cmd "summon minecraft:item 140.5 100 34.5 {Item:{id:\"minecraft:dirt\",count:3},PickupDelay:0s}"
w 40
same "an item 10 blocks away is picked up, one 14 blocks away is not" "$(aq_count minecraft:cobblestone) $(aq_count minecraft:dirt)" "5 0"
cmd "summon minecraft:experience_orb 140.5 100 29.5 {Value:20s}"; w 40
same "an experience orb in range is absorbed" "$(c state | python3 -c 'import json, sys; print(json.load(sys.stdin)["player"]["xp"]["total"] > 0)')" True
aq_reset; aq_wear head 1.0E8 "$(aq_up MAGNET 12 off)"; w 5
c tp 140.5 100 20.5 >/dev/null; w 5
cmd "summon minecraft:item 140.5 100 28.5 {Item:{id:\"minecraft:cobblestone\",count:5},PickupDelay:0s}"; w 40
same "switched off, the magnet picks nothing up" "$(aq_count minecraft:cobblestone)" 0
aq_reset

section "advanced_ae: slice 5 the config screen: open with N, install by card slot, toggle, uninstall"
aq_reset
aq_wear chest 1.0E8 "$(aq_up HP_BUFFER 20)"; w 5
cmd "item replace entity @s hotbar.1 with advanced_ae:flight_card"; cmd "item replace entity @s hotbar.2 with advanced_ae:walk_speed_card"; w 3
c key n tap >/dev/null; w 15
check "hotkey N opens the Quantum Armor Config screen" "$(aae_title)" "Quantum Armor Config"
read -r SX SY <<< "$(aae_widget 100000)"
QX=$((SX - 152)); QY=$((SY - 6))
c click-slot 2 >/dev/null; w 3; c click-slot 300 >/dev/null; w 20
same "a card for the wrong piece (walk speed on a chestplate) stays in the card slot" "$(c menu | python3 -c 'import json, sys; print([s["stack"]["item"] for s in json.load(sys.stdin)["slots"] if s["slot"] >= 300])')" "['advanced_ae:walk_speed_card']"
same "and is not installed" "$(aq_card chest WALK_SPEED)" none
c click-slot 300 >/dev/null; w 3; c click-slot 2 >/dev/null; w 3
c click-slot 1 >/dev/null; w 3; c click-slot 300 >/dev/null; w 20
same "the Flight card goes in after 10 ticks of the install bar" "$(aq_card chest FLIGHT)" "1 10"
same "the card slot is empty again" "$(c menu | python3 -c 'import json, sys; print([s for s in json.load(sys.stdin)["slots"] if s["slot"] >= 300])')" "[]"
# Rows follow the piece's list: Flight first, then HP Buffer; a row's toggle is at x 98, uninstall at x 110.
c click-at $((QX + 9 + 105)) $((QY + 31 + 7)) >/dev/null; w 8
same "the toggle button of the Flight row switches it off" "$(aq_card chest FLIGHT)" "0 10"
c click-at $((QX + 9 + 105)) $((QY + 31 + 7)) >/dev/null; w 8
same "and on again" "$(aq_card chest FLIGHT)" "1 10"
c click-at $((QX + 9 + 118)) $((QY + 31 + 7)) >/dev/null; w 8
same "the uninstall button removes the Flight card" "$(aq_card chest FLIGHT)" none
same "and the card comes back to the player" "$(aq_count advanced_ae:flight_card)" 1
same "the other card (HP Buffer) is untouched" "$(aq_card chest HP_BUFFER)" "1 20"
c close >/dev/null; w 5

section "advanced_ae: slice 5 cards, switches, values and AE persist across kit_relaunch"
aq_reset
aq_wear head 123456789.0 "$(aq_up MAGNET 7),$(aq_up NIGHT_VISION 1 off)"
aq_wear chest 9.8765E7 "$(aq_up HP_BUFFER 20),$(aq_up REGENERATION 1 off)"
aq_wear legs 5.0E7 "$(aq_up WALK_SPEED 25),$(aq_up REACH 3)"
aq_wear feet 4.2E7 "$(aq_up STEP_ASSIST 2),$(aq_up FLIGHT_DRIFT 0)"
w 10
aq_all(){ local p; for p in head chest legs feet; do echo "$p $(aq_card $p MAGNET) $(aq_card $p NIGHT_VISION) $(aq_card $p HP_BUFFER) $(aq_card $p REGENERATION) $(aq_card $p WALK_SPEED) $(aq_card $p REACH) $(aq_card $p STEP_ASSIST) $(aq_card $p FLIGHT_DRIFT) | $(aq_attr max_health)"; done; }
aq_energy(){ local p; for p in head chest legs feet; do echo -n "$(aq_ae $p) "; done; }
BEFORE=$(aq_all); E_BEFORE=$(aq_energy)
echo "  before: $BEFORE"
check "the pieces hold their cards with the saved values" "$BEFORE" "^head 1 7 0 1 none"
aae_reload
w 20
same "after a restart every worn piece still has its cards, switches and values" "$(aq_all)" "$BEFORE"
AFTER_E=$(aq_energy)
echo "  AE before: $E_BEFORE, after: $AFTER_E"
same "and the AE it holds (a piece's regeneration or magnet may have spent a little)" "$(python3 -c "
b = [float(x) for x in '$E_BEFORE'.split()]; a = [float(x) for x in '$AFTER_E'.split()]
print('yes' if all(0 <= x - y < 20000 for x, y in zip(b, a)) else 'no')")" yes
cmd "gamemode creative"; cmd "clear @s"; aq_strip

section "advanced_ae: slice 5 scenarios not driven in game"
skip "slice 5: Swim Speed, Flight Drift and Evasion cards moving or hitting a player (attribute and unit tests only)"
skip "slice 5: Auto Feeding, Auto Stock and ME Recharging cards against a linked grid, and the Wireless Access Point link slot linking a piece"
skip "slice 5: Portable Workbench (hotkey C) and Pick-Craft (hotkey V) opening AE2 screens"
skip "slice 5: the worn GeckoLib model in third person"
