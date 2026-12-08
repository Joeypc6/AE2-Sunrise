#!/bin/bash
# ExtendedAE in-game test suite; runs via tests/ingame.sh against a local singleplayer game only.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  exec "$(cd "$(dirname "$0")/../../.." && pwd)/tests/ingame.sh" "$0"
fi

section "extendedae: ME network fixture"
pad 20 -4 36 12 100
c tp 28 101 8 >/dev/null; w 20
me_network 24 100 0
# shellcheck disable=SC2086
me_online "extendedae fixture controller is online" $ME_CONTROLLER
# shellcheck disable=SC2086
me_online "extendedae fixture drive is online" $ME_DRIVE

section "extendedae: slice 1 (extended blocks and buses)"
skip "slice 1: extendedae:ex_pattern_provider joins the ME network at ME_PORT with 36 pattern slots"
skip "slice 1: extendedae:ex_interface joins the ME network at ME_PORT with 36 config slots"
skip "slice 1: extendedae:ex_import_bus_part and ex_export_bus_part move 8x the AE2 bus rate"
skip "slice 1: extended block state persists across kit_relaunch"

section "extendedae: slice 2 (infinity cells and pattern access)"
skip "slice 2: extendedae:infinity_water_cell and infinity_cobblestone_cell supply unlimited stock to the network"
skip "slice 2: extendedae:ex_pattern_access_part lists and edits grid pattern providers"

section "extendedae: slice 3 (remaining 1.20.1-forge features)"
skip "slice 3: remaining 1.20.1-forge features, one check each as PARITY.md lists them"
