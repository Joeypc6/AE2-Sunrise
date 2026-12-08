# AdvancedAE (`advanced_ae`)

Sunrise port of **AdvancedAE**, bundled in the AE2-Sunrise fork under the `advanced_ae` manifest namespace and built strictly on AE2's `crate::api` seams.

## Upstream & Attribution

- **Upstream:** [pedroksl/AdvancedAE](https://github.com/pedroksl/AdvancedAE) (`forge/1.20.1` branch at `3137d63403`, version 1.3.6, AE2 15.4 era per D3)
- **Authors:** pedroksl, with base models and textures by Jm3
- **Licence:** GNU Lesser General Public License v3.0 (`LGPL-3.0`); full licence text is in `LICENSES/AdvancedAE-LGPL-3.0.md` and attribution is recorded in the root `NOTICE` file.
- **Implementation:** Clean Rust rewrite for Sunrise; no original Java code runs.

## Planned Slices

Ids are upstream's own; every one below is a constant in `src/addons/advanced_ae/mod.rs`.

1. **Slice 1 — Reaction Chamber:** `advanced_ae:reaction_chamber`.
2. **Slice 2 — Quantum materials and Quantum Infusion:** the Quantum Infusion fluid (`advanced_ae:quantum_infusion_source`, `_flowing`, `_block`, `_bucket`), Quantum Infused Dust, Quantum Alloy and its plate, block, stairs, wall and slab, Shattered Singularity, the quantum press, printed circuit and processor, and the Quantum Storage Component, plus the 5 Slice 2 reaction recipes (including fluid output for Quantum Infusion), 5 inscriber recipes, and 9 crafting/stonecutting recipes.
3. **Slice 3 — Advanced Pattern Provider and Encoder (wired; in-game run pending):** the Advanced Pattern Provider (`advanced_ae:small_adv_pattern_provider` and `_part`), the Advanced Extended Pattern Provider (`advanced_ae:adv_pattern_provider` and `_part`), both provider upgrades, `advanced_ae:adv_processing_pattern` and `advanced_ae:adv_pattern_encoder`.
4. **Slice 4 — Quantum Computer multiblock (wired; in-game run pending):** `advanced_ae:quantum_unit`, `quantum_core`, `quantum_storage_128`, `quantum_storage_256`, `data_entangler`, `quantum_accelerator`, `quantum_multi_threader` and `quantum_structure`, plus their 8 crafting recipes (see [Quantum Computer](#quantum-computer)).
5. **Slice 5 — Quantum Armor and upgrades (wired; in-game run pending):** the four armor pieces (`advanced_ae:quantum_helmet`, `quantum_chestplate`, `quantum_leggings`, `quantum_boots`), `advanced_ae:quantum_upgrade_base` and the 23 upgrade cards upstream registers, plus their 32 crafting and reset recipes (see [Quantum Armor](#quantum-armor)).

### Upstream content in no slice yet

These upstream `1.20.1` ids are not planned in slices 1 to 5 and have no constant:

- `advanced_ae:quantum_crafter`, `quantum_crafter_terminal` and `wireless_quantum_crafter_terminal` (the last only with AE2WTLib)
- `advanced_ae:stock_export_bus_part`, `import_export_bus_part` and `advanced_io_bus_part`
- `advanced_ae:throughput_monitor` and `throughput_monitor_configurator`

## Quantum Computer

A Quantum Computer is one crafting CPU, either a lone Quantum Computer Core or a full cuboid:

- 3 to 7 blocks on every axis, with the whole outer layer made of Quantum Computer Structural Glass and no glass inside;
- exactly one core inside;
- at most one Quantum Data Entangler and one Multi-Threader inside;
- units, storages and accelerators inside only.

It takes one channel, and AE2's own crafting blocks touching it stay a separate CPU. Its capacity is:

| Value | Sum of | Multiplied by |
|---|---|---|
| Crafting storage | core 256M, 128M and 256M storages | 4 with a Data Entangler |
| Co-processors | 8 for the core and 8 per accelerator | 4 with a Multi-Threader |

The numbers are upstream's config defaults and can't be changed. **One computer runs one crafting job at a time:** Java AdvancedAE lets several jobs share a computer's storage, which Sunrise's crafting CPU can't do yet. It opens AE2's crafting CPU screen. The full spec is [`slices/aae4.md`](slices/aae4.md).

The formed connected textures, models and blockstates are generated; after changing their inputs run `python3 tools/advanced_ae/make_quantum_looks.py` (`--check` verifies the committed output).

## Quantum Armor

The four pieces hold AE, charge in AE2's charger and link to a network at a Wireless Access Point. Press **N** while wearing one to install, switch, configure and remove upgrade cards. The other keys are **G** (magnet), **J** (auto stock), **C** (Portable Workbench), **V** (Pick-Craft) and an unbound night vision toggle. The 3D worn model needs GeckoLib, which is optional. The full spec is [`slices/aae5.md`](slices/aae5.md).

Per-tick effects and their costs are in `armor/power.rs` (the grid cards in `armor/grid.rs`); `armor/effects.rs` handles movement, attributes, hits and breathing.

## Release Gating

`src/addons/mod.rs` invokes `advanced_ae::register` because `"advanced_ae"` is listed in `RELEASED`. Each slice has its own `register_slice*` hook in `src/addons/advanced_ae/mod.rs`.

## In-Game Tests

`tests/addons/advanced_ae/ingame.sh` uses the shared in-game test kit (`tests/lib/kit.sh` and `tests/lib/me.sh`) and drives a local singleplayer game started by `cargo sunrise-mod run` via `sunrise-ctl` over a fresh per-run socket (it never connects to a shared or live server). It builds an isolated ME network fixture pad and has `skip` hooks for the planned checks of slices 1 to 5; each slice replaces its hooks with real checks as it lands.

Run it through the top-level harness or directly:

```sh
tests/ingame.sh advanced_ae
# or directly:
tests/addons/advanced_ae/ingame.sh
```

Logs and screenshots are written to `docs/evidence/`.
