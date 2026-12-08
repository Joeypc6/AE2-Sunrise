#!/bin/bash
# ME Requester in-game test suite; runs via tests/ingame.sh against a local singleplayer game only.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  exec "$(cd "$(dirname "$0")/../../.." && pwd)/tests/ingame.sh" "$0"
fi

section "merequester: ME network fixture"
pad 20 -4 36 12 100
c tp 28 101 8 >/dev/null; w 20
me_network 24 100 0
# shellcheck disable=SC2086
me_online "merequester fixture controller is online" $ME_CONTROLLER
# shellcheck disable=SC2086
me_online "merequester fixture drive is online" $ME_DRIVE

section "merequester: slice 1 (requester block)"
skip "slice 1: merequester:requester joins the ME network at ME_PORT"
skip "slice 1: requester dispatches autocrafting to maintain threshold and batch"
skip "slice 1: requester config and state persist across kit_relaunch"

section "merequester: slice 2 (requester terminal)"
skip "slice 2: merequester:requester_terminal lists and edits grid requesters"
