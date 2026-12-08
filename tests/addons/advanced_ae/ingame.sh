#!/bin/bash
# AdvancedAE in-game test suite; runs via tests/ingame.sh against a local singleplayer game only.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  exec "$(cd "$(dirname "$0")/../../.." && pwd)/tests/ingame.sh" "$0"
fi

section "advanced_ae: ME network fixture"
pad 20 -4 36 12 100
c tp 28 101 8 >/dev/null; w 20
me_network 24 100 0
# shellcheck disable=SC2086
me_online "advanced_ae fixture controller is online" $ME_CONTROLLER
# shellcheck disable=SC2086
me_online "advanced_ae fixture drive is online" $ME_DRIVE

section "advanced_ae: slice 1 (reaction chamber)"
skip "slice 1: advanced_ae:reaction_chamber joins the ME network at ME_PORT and runs a reaction recipe"
skip "slice 1: reaction chamber inventory, fluid and progress persist across kit_relaunch"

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
