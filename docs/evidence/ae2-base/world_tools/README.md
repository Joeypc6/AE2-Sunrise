# AE2 base: world, tools and developer behaviours in game

- **Date:** 2026-12-08
- **Mod:** `ae2` built with `cargo sunrise-mod`, base `int/ae2-base` `2a7d342`
- **Test commit:** `1406262` (`tests/ae2/world_tools.sh`; no `src/**` or `data/**` change)
- **Sunrise Dev build:** `814d486`
- **Platform:** native Linux x86_64, local singleplayer started and stopped by `tests/ingame.sh`, offscreen. No shared or live server was touched. This is not a Windows PC run.

```sh
WORLD=AE2TestWorld EVIDENCE=docs/evidence/ae2-base/world_tools EVIDENCE_NAME=ae2-world-tools tests/ingame.sh tests/ae2/world_tools.sh
```

**Result: pass=109 fail=5 skip=0** ([`ae2-world-tools-1406262.log`](ae2-world-tools-1406262.log)). The command exits 1 because of the failures, which are bugs 1 to 3 below. The same commit was run twice with the same counts and the same five failures; the log is from the second run.

## Per-row verdicts

| `PARITY.md` row | Checks | Verdict |
|---|---|---|
| Paint balls and painted surfaces | 19 pass | Ready for `Same` |
| Meteorites placed during world generation, mysterious cube, meteorite compass | 13 pass | Ready for `Same` |
| Cutting knife and name press | 4 pass, 4 fail | Stays `Untested`: bugs 1 and 2 |
| Crank, light detector, quartz fixture (sparks) | 10 pass, 1 fail | Stays `Untested`: bug 3 |
| Spatial anchor | 8 pass | Stays `Untested`: chunk loading works, bug 4 on its screen (no check; screenshot) |
| Advancements | 9 pass | Ready for `Same` for the five triggered |
| `/ae2 chunklogger` output and `/ae2 spatial` info, tp, tpback and givecell | 28 pass | Ready for `Same` |
| Developer test commands and test plots | 18 pass | Commands work. Only 5 of Java's plots exist, so this fits `Deliberate difference` better than `Same` |

## Bugs (not fixed here)

1. **The cutting knives have no durability.** In survival, taking a name press uses the ingot and leaves the knife without a `minecraft:damage` component. Both `data/ae2/sunrise/item/*_cutting_knife.json` are a `minecraft:paper` template with `max_stack_size` 1 only. Java gives the knife durability 50 (`Item.Properties.durability(50)` in `AEItems`, read with `javap` from the 19.2.16 jar, not 15.4.12).
2. **The name press can get a name one character short.** The knife screen shows `Sparky` ([screenshot](ae2-world-tools-1406262-knife-screen.png)), the press and the inscribed diamond say `Spark`. This is three of the four knife failures. It happened in both runs of `1406262` and not in the earlier runs of this suite, whose row 3 steps were the same, so it is intermittent. The cause was not found. `sunrise-ctl type` sends the whole name at once; typing at a player's pace was not tried.
3. **The quartz fixture throws no sparks.** Particles seen in 40 frames: empty scene 0, powered growth accelerator 9 (the control), quartz fixture 0. Java's `QuartzFixtureBlock.animateTick` adds AE2 lightning particles (same jar). `src/effects.rs` `client_ticks` lists the assembler, charger, growth accelerator and vibration chamber, not the fixture. Screenshots: [control](ae2-world-tools-1406262-sparks-growth-accelerator.png), [fixture](ae2-world-tools-1406262-sparks-quartz-fixture.png).
4. **The spatial anchor screen prints `%s`.** Under Network Statistics it reads `Loading: %s chunks in %s worlds` and `Spanning: %s chunks in %s worlds` ([screenshot](ae2-world-tools-1406262-spatial-anchor-screen.png)). `assets/ae2/lang/en_us.json` writes `%d`, and `src/anchor.rs` (`two`) replaces only `%d`; the text it gets has `%s`.

## What the run shows

**Paint.** Matter cannon paint balls leave splotches saved as Java's `dots` bytes on the face hit. Lumen splotches give block light 12, then 15. Removing the painted block removes the splotch. The colour applicator recolours a glass cable, a cable bus's cable and wool, using one dye and 100 AE each; a sneaking use cycles to the snowball, which uncolours the cable and cleans a splotch. Screenshots: [splotches](ae2-world-tools-1406262-paint-splotches.png), [cables and wool](ae2-world-tools-1406262-painted-cables-and-wool.png).

**Meteorites.** In a new default world (seed 12345) `/locate` finds a vanilla village (control) and an `ae2:meteorite`; there is a mysterious cube with 2227 sky stone blocks within 32 ([screenshot](ae2-world-tools-1406262-meteorite.png)). The cube goes on the compass's saved list, the needle holds still while the player does and turns when the player turns around ([facing](ae2-world-tools-1406262-compass-facing-meteorite.png), [away](ae2-world-tools-1406262-compass-facing-away.png)). Mined with a diamond pickaxe it drops all four presses and leaves the list.

**Knife.** The screen opens, gives nothing without a name, and with one gives an `ae2:name_press`, using one ingot. The inscriber renames a diamond with the press's name and keeps the press.

**Light.** The light detector's wire reads 9 in daylight, 0 at midnight, 0 in a closed box and 6 with a quartz fixture in the box. The fixture gives block light 14. The crank passed in S0.

**Spatial anchor.** It lights, holds the two chunks its network is in and draws 83 AE/t. With the player about 2800 blocks away, both stay loaded and a hopper in the second moved 76 items in 600 ticks; the same layout without an anchor unloaded (3 items). With the anchor broken the chunk unloads.

**Advancements.** Root (copper ingot), Presses (the cube's drops), Charger, Network Apprentice (8 channels in use) and Spatial Explorer (a transition) go from not earned to earned; Controller, not triggered, stays unearned.

**Chunk logger and spatial commands.** The game log gets `[AE2] Unloaded chunk 63 75 in minecraft:overworld` and `[AE2] Loaded chunk ...`. A 2×2×2 volume (diamond block, gold block, chest with 17 emeralds) goes into plot 1. `/ae2 spatial` lists it, `info` gives size, origin, region file and source, `tp` goes to the plot where the blocks are, `tpback` returns to the source, and the cell from `givecell` brings the blocks back. Screenshots: [before](ae2-world-tools-1406262-spatial-before.png), [after](ae2-world-tools-1406262-spatial-after.png), [info](ae2-world-tools-1406262-spatial-info.png), [in the plot](ae2-world-tools-1406262-spatial-in-plot.png).

**Developer tools.** With `unsupportedDeveloperTools` off, `setuptestworld` is not a command. On, it refuses a world that is not superflat; `testmeteorites` lists the generated meteorite, `compass` reports the chunk's sections and the debug meteorite placer builds sky stone. In a superflat world `setuptestworld ae2:inscriber` builds the 9 inscribers and gives a colour applicator, an unknown id is refused, and the full set builds ([one plot](ae2-world-tools-1406262-testplot-inscriber.png), [all](ae2-world-tools-1406262-testplots-all.png)).

## Not covered

- Applicator mouse wheel, middle-click colour pick and sheep dyeing; paint from a dispenser.
- The nether quartz knife.
- Meteorites in one world and seed only; crater and biome variants were not compared with Java.
- The spatial anchor across a restart, its overlay button and its random tick option.
- The other advancements.
- Spatial plots with entities, and the 16 and 128 cells.
- Whether each test plot works once built.

## Notes on the suite

- `/locate` found no village in a world made while the game runs with `--test-terrain`, so the meteorite part relaunches without it, using the kit's `kit_launch` with that flag removed.
- `kit_launch` truncates the game log, so the log's closing warnings cover only the last game. The chunk logger lines are copied into the log before that.
- `tests/lib/kit.sh` runs `gamerule do_tile_drops true`, which this build rejects as an incorrect argument. Block drops were on anyway (the cube dropped).
