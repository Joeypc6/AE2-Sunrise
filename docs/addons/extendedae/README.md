# ExtendedAE (`extendedae`)

Sunrise port of **ExtendedAE**, bundled in the AE2-Sunrise fork under the `extendedae` manifest namespace and built strictly on AE2's `crate::api` seams.

## Upstream & Attribution

- **Upstream:** [GlodBlock/ExtendedAE](https://github.com/GlodBlock/ExtendedAE) (`1.20.1-forge` branch, AE2 15.4 era per D3)
- **Authors:** GlodBlock and the ExtendedAE contributors; textures and models by Sea_Kerman
- **Licence:** GNU Lesser General Public License v3.0 (`LGPL-3.0`); full licence text is in `LICENSES/ExtendedAE-LGPL-3.0.txt` and attribution is recorded in the root `NOTICE` file.
- **Implementation:** Clean Rust rewrite for Sunrise; no original Java code runs.

## Planned Slices

1. **Slice 1 — Extended blocks and buses:** `extendedae:ex_pattern_provider` (36-slot block), `extendedae:ex_interface` (36-slot block), and the Extended Import and Export Buses (`extendedae:ex_import_bus_part`, `extendedae:ex_export_bus_part`, 8x the throughput of the AE2 buses), via `crate::api::{device, storage, crafting, menu}`, with content (recipes, loot tables, models, textures, lang).
2. **Slice 2 — Infinity cells and pattern access:** `extendedae:infinity_water_cell` and `extendedae:infinity_cobblestone_cell`, and the Extended Pattern Access Terminal (`extendedae:ex_pattern_access_part`).
3. **Slice 3 — Remaining `1.20.1-forge` features:** the rest of upstream's blocks, parts and items, each one listed in `PARITY.md` as it lands.

## Release Gating

`src/addons/extendedae/mod.rs` is compiled as part of the crate, but `src/addons/mod.rs` only invokes `extendedae::register` once `"extendedae"` is listed in `RELEASED`. While the port is in progress, `"extendedae"` stays out of `RELEASED` so nothing is registered in game until the addon is ready to ship. Each slice has its own `register_slice*` hook in the module.

## In-Game Tests

`tests/addons/extendedae/ingame.sh` uses the shared in-game test kit (`tests/lib/kit.sh` and `tests/lib/me.sh`) and drives a local singleplayer game started by `cargo sunrise-mod run` via `sunrise-ctl` over a fresh per-run socket (it never connects to a shared or live server). It builds an isolated ME network fixture pad and has one `skip` hook per planned check for slices 1 to 3; each slice replaces its hooks with real checks as it lands.

Run it through the top-level harness or directly:

```sh
tests/ingame.sh extendedae
# or directly:
tests/addons/extendedae/ingame.sh
```

Logs and screenshots are written to `docs/evidence/`.
