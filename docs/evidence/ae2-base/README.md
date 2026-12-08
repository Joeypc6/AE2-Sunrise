# AE2 base slice S0: in-game re-verification

- **Date:** 2026-12-08
- **Mod:** `ae2` built with `cargo sunrise-mod build` (`target/sunrise-mod/ae2.smod`), `src/addons::RELEASED = &["merequester"]`
- **Base:** `int/ae2-base` `dcc7147` (S1 planner, S2 block-state cut, S4 data-pack matter cannon ammo, ME Requester slice 1)
- **Sunrise Dev build:** `814d486` (game `26.3`)
- **Platform:** native Linux x86_64, local singleplayer started and stopped by `tests/ingame.sh` on its own control socket, offscreen. No shared or live server was touched. These are native Linux local runs, not Windows PC runs.
- **Test commits:** `aaf10fa` (the three suites, kit and planner runs) and `5b593a9` (base suite: the cannon data pack applied with `/reload`)

## Commands and results

```sh
EVIDENCE=docs/evidence/ae2-base EVIDENCE_NAME=ae2-planner         tests/ingame.sh tests/ae2/planner.sh
EVIDENCE=docs/evidence/ae2-base EVIDENCE_NAME=ae2-base-reverify   tests/ingame.sh tests/ae2/registration.sh tests/ae2/base_reverify.sh
EVIDENCE=docs/evidence/ae2-base EVIDENCE_NAME=ae2-kit-selftest    tests/ingame.sh kit
EVIDENCE=docs/evidence/ae2-base EVIDENCE_NAME=ae2-merequester     tests/ingame.sh merequester
```

| Suite | Result | Log |
|---|---|---|
| `tests/ae2/planner.sh` (S1) | pass=38 fail=0 skip=0 | [`ae2-planner-aaf10fa.log`](ae2-planner-aaf10fa.log) |
| `tests/ae2/registration.sh` + `tests/ae2/base_reverify.sh` | pass=56 fail=0 skip=0 (2 registration, 54 behaviour) | [`ae2-base-reverify-5b593a9.log`](ae2-base-reverify-5b593a9.log) |
| `tests/lib/selftest.sh` (the ME fixture, kit) | pass=14 fail=0 skip=0 | [`ae2-kit-selftest-aaf10fa.log`](ae2-kit-selftest-aaf10fa.log) |
| `tests/addons/merequester/ingame.sh` | pass=2 fail=0 skip=4 (the slice 1 checks are still `skip` lines in that suite) | [`ae2-merequester-aaf10fa.log`](ae2-merequester-aaf10fa.log) |

Two earlier base runs failed and were not kept: the first (before the suites were committed) had 3 failures, two test mistakes (the crafting unit has no `powered` property; the crank needs the player in reach) and one weak check (a cannon shot's ray breaks whichever block it meets first, so the suite now counts the wall); the run at `aaf10fa` had 1 failure, the data pack applied with `datapack enable` alone (finding 1). `5b593a9` applies it with `/reload`.

Screenshots: [`storage bus, insert only + show all`](ae2-planner-aaf10fa-storage-bus-insert-only-show-all.png), [`crafting CPU screen`](ae2-base-reverify-5b593a9-crafting-cpu-screen.png), [`all Block rows placed`](ae2-base-reverify-5b593a9-registration-blocks.png), [`ME fixture`](ae2-kit-selftest-aaf10fa-fixture.png).

## What the runs prove

**S1 (`planner.sh`).** A 600000-nugget plan (2,400,024 bytes) answers `calculating` at once, grows from 5,504 to 53,120 steps over ten ticks and is ready after 223 ticks at 5 ms. At 1, 5 and 20 ms it takes 1126, 223 and 69 ticks, so `craftingCalculationTimePerTick` sets the pace. Cancel works and leaves nothing in flight, and a game stopped mid-plan comes back with no calculation. AE2's own time per level tick stays at 0.04 ms while the plan runs. `craftingSimulatedExtraction`: with an insert-only, report-all storage bus on a chest of 4 logs, off plans from the logs (`simulation=0`) and Start answers `error missing 4 minecraft:oak_log`, with the chest untouched; on the plan is partial (`simulation=1`, 4 logs missing). A complete plan on the one-block CPU starts a job. Not run: the player screens of section 7.3 (CraftConfirm Calculating and Cancel, CraftErrorScreen), which need the terminal's entry list that `sunrise-ctl` does not expose.

**Registration rows.** All 103 Block rows' ids place with `setblock` and all 262 Item rows' ids are given with `item replace`, read from the tables of `PARITY.md` (the list is in the log).

**S2 crafting blocks.** All 8 (`1k` to `256k` storage, unit, accelerator, monitor) form (`structure=true`), are powered (all but the unit, which never had that property), open the CPU screen (not a beacon's), start a job, and are still formed after a restart. The monitor keeps its `facing`.

**`hz_*` migration.** `hz_fcable_fluix_glass_cable`, `hz_fcb0_0`, `hz_fcl0_0` and a plain `fluix_glass_cable` block become `ae2:cable_bus` after a restart, the cable kind kept.

**S4 matter cannon.** Copper nuggets (`c:copper_nuggets`) are accepted as ammo and break stone; a data pack overriding the copper recipe's weight to 1 makes the shot break nothing; a data pack removing it (a false load condition) makes an empty cannon refuse copper.

**Others.** IO port (a cell of 10 diamonds empties into the network and moves to the output), crank (three turns, 480 AE in a charger), energy level emitter (lamp on and off), vibration chamber (burns coal), sky stone chest (opens), tiny TNT (redstone-lit, destroys stone), and `/ae2` list, reloadconfig, tickmonitor, chunklogger, channelmode (get, set to x2, written to `common.json`, set back) and spatial with no plots.

## Findings (not fixed here: `src/**` is not in this slice)

1. **A data pack enabled with `datapack enable` does not change the matter cannon ammo until `/reload`** (`src/tool_cells.rs`, S4). After enabling a pack that sets copper's weight to 1, the next shot still broke a wall block (19 of 20 left); after `/reload` it broke none. The log line is `finding: after 'datapack enable' alone ...`. The same row would hold for a pack disabled the same way.
2. `docs/ae2-base/s1-planner.md` section 7 writes plan keys as `minecraft:iron_nugget`. The command takes AE2's key strings (`minecraft:iron_nugget|0|0|`), and the same applies to the pattern entries (`1*minecraft:bucket|0|0|`). The suite uses the real keys. The section's "about 1.2M steps" for 600000 nuggets is also off: the plan finishes in 223 ticks at 5 ms.
3. A part used on the plain cable blocks that `me_network` places with `setblock` is placed as its own part block beside it (the old way), not on a cable bus. The row "Parts and facades placed onto a cable bus" (PartPlacement) was therefore not exercised.
4. A pattern put in a provider with `item replace` reaches the planner only after the provider's next scan (about 60 ticks); the suite waits for it.
5. `kit_relaunch` truncates the game log (`kit_launch` writes `> $GAMELOG`), so the "warnings and errors" tail at the end of a run covers only the game after its last restart.

## Not exercised, and still `Untested` in `PARITY.md`

Portable cells, wireless terminals and the access point, the pattern access terminal, the terminal's sub-screens and client options, fluid drawing in screens, placement preview, the quantum network bridge, TickRates sleep and wake, energy cells and their comparator output, toggle buses and quartz fiber, the condenser, cutting knife and name press, paint balls, meteorites, the light detector and quartz fixture, the sky stone tank, the spatial anchor, advancements, the developer tools' behaviour, and the test plots.
