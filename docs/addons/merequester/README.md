# ME Requester (`merequester`)

Sunrise port of **ME Requester**, bundled in the AE2-Sunrise fork under the `merequester` manifest namespace and built strictly on AE2's `crate::api` seams.

## Upstream & Attribution

- **Upstream:** [AlmostReliable/merequester](https://github.com/AlmostReliable/merequester) (`1.20.1-forge` branch, AE2 15.4 era per D3)
- **Authors:** AlmostReliable and the ME Requester contributors
- **Licence:** GNU Lesser General Public License v3.0 only (`LGPL-3.0-only`); full licence text is in `LICENSES/Merequester-LGPL-3.0.txt` and attribution is recorded in the root `NOTICE` file.
- **Implementation:** Clean Rust rewrite for Sunrise; no original Java code runs.

## Planned Slices

1. **Slice 1 — ME Requester block:** `merequester:requester` block entity, request slots and auto-crafting dispatch via `crate::api::{device, storage, crafting}`, requester UI via `crate::api::menu`, and content (recipes, loot tables, models, textures, lang).
2. **Slice 2 — ME Requester Terminal:** `merequester:requester_terminal` cable-bus part and screen for viewing and editing all ME Requesters on the grid.

## Release Gating

`src/addons/merequester/mod.rs` is compiled as part of the crate, but `src/addons/mod.rs` only invokes `merequester::register` once `"merequester"` is listed in `RELEASED`. While the port is in progress, `"merequester"` stays out of `RELEASED` so nothing is registered in game until the addon is ready to ship.

## In-Game Tests

`tests/addons/merequester/ingame.sh` uses the shared in-game test kit (`tests/lib/kit.sh` and `tests/lib/me.sh`) and drives a local singleplayer game started by `cargo sunrise-mod run` via `sunrise-ctl` over a fresh per-run socket (it never connects to a shared or live server).

Run it through the top-level harness or directly:

```sh
tests/ingame.sh merequester
# or directly:
tests/addons/merequester/ingame.sh
```

Logs and screenshots are written to `docs/evidence/`.
