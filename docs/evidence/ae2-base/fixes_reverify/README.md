# AE2 base: the eight items fixed after the first runs, checked again in game

- **Date:** 2026-12-08
- **Suite:** `tests/ae2/fixes_reverify.sh`, test commit `3b310bd` (on `int/ae2-base` `bb1bb13`, which holds the fixes `d104913` and `e9a61a7`; no `src/**` or `data/**` change here)
- **Sunrise Dev build:** `814d486` (game `26.3`), native Linux x86_64, local singleplayer started and stopped by `tests/ingame.sh` on its own control socket, offscreen. No shared or live server was touched. This is not a Windows PC run.

```sh
WORLD=AE2TestFixes EVIDENCE=docs/evidence/ae2-base/fixes_reverify EVIDENCE_NAME=ae2-fixes-reverify tests/ingame.sh tests/ae2/fixes_reverify.sh
```

**Result: `RESULT pass=62 fail=1 skip=0`** ([`ae2-fixes-reverify-3b310bd.log`](ae2-fixes-reverify-3b310bd.log)). The command exits 1 because of the one failure, item 7 below.

An earlier run of the same suite on a dirty tree (not kept) had two failures: item 7, and a test mistake (the knife check expected a `damage` value on a new knife, but the game omits it at 0; the suite now reads it as 0).

## Verdict per item

| # | Item | Checks | Verdict |
|---|---|---|---|
| 1 | Crafting CPU named in an anvil | 9 pass | **Fixed.** Renaming `ae2:4k_crafting_storage` to "Big Brain" in an anvil gives an item with `minecraft:custom_name`; placed on a network it forms a CPU, keeps the name on its block entity, and the Crafting Status tab lists it as **"Big Brain"** and says "Big Brain: 4096 bytes" in the status line ([named](ae2-fixes-reverify-3b310bd-cpu-status-named.png)). The unnamed reference reads "CPU #1" ([unnamed](ae2-fixes-reverify-3b310bd-cpu-status-unnamed.png)); the first CPU row's name line differs by 637 pixels. |
| 2 | Energy cell beside a creative cell | 11 pass | **Fixed.** An empty `ae2:energy_cell` and an empty `ae2:dense_energy_cell` beside an `ae2:creative_energy_cell` hold 0 AE, show `fullness=0` and a comparator reading 0 ([screenshot](ae2-fixes-reverify-3b310bd-energy-cell-beside-creative.png)). A cell charged to about 100000 AE on its own network and then joined to a creative cell keeps its AE and shows its own fill (`fullness` at least 1, comparator at least 1; [screenshot](ae2-fixes-reverify-3b310bd-energy-cell-charged-beside-creative.png)). |
| 3 | Textured fluid sprites in screens | 18 pass (6 are the sprite checks, the rest the fixture and the clicks) | **Fixed.** Lava and water in the terminal grid, lava in craft amount, craft confirm, crafting status and the pattern encoding terminal's processing output each have 9 to 49 distinct colours, no missing-texture magenta and are not grey cells ([terminal](ae2-fixes-reverify-3b310bd-terminal-list.png), [amount](ae2-fixes-reverify-3b310bd-craft-amount-lava.png), [confirm](ae2-fixes-reverify-3b310bd-craft-confirm-lava.png), [status](ae2-fixes-reverify-3b310bd-crafting-status-lava.png), [encoder](ae2-fixes-reverify-3b310bd-encoder-processing-pattern-fluid-output.png)). The first run had them as one flat colour. |
| 4 | Facade preview on a real `ae2:cable_bus` | 4 pass | **Shown.** The cable item used on the floor makes an `ae2:cable_bus`; a facade in hand with the crosshair on its free west side draws the preview with `showPlacementPreview` on (1218 pixels differ from the same frame with it off; [on](ae2-fixes-reverify-3b310bd-preview-facade-on-cable-bus-on.png), [off](ae2-fixes-reverify-3b310bd-preview-facade-on-cable-bus-off.png)). A terminal on the same side draws its preview (2722 pixels), a facade aimed at the floor draws none (0). `src/bus.rs` was not changed between the first run (which showed no facade preview, on a cable set with `setblock`) and this one (a cable bus made by using the cable item); why the first run showed none was not established. |
| 5 | Sky stone tank fluid after a bucket | 4 pass | **Fixed.** In survival, with no restart, one water bucket on `ae2:sky_stone_tank` gives `Amount: 1000` and the frame taken right after has 7722 blue pixels against 0 in the empty tank's frame ([after](ae2-fixes-reverify-3b310bd-tank-after-bucket.png), [empty](ae2-fixes-reverify-3b310bd-tank-empty.png)). Eight buckets (8000 mB) draw more (17929 blue pixels, [screenshot](ae2-fixes-reverify-3b310bd-tank-8-buckets.png)) than seven after one was taken out (16307, [screenshot](ae2-fixes-reverify-3b310bd-tank-7-buckets.png)). |
| 6 | Cutting knife durability and name order | 13 pass | **Fixed.** A new certus knife has `damage=0 max_damage=50`. In survival five presses in a row, each with `Sparky` typed and the output clicked at once, give `InscribeName:"Sparky"` every time (no truncation) and take the knife to `damage=1` to `damage=5` with `max_damage=50` ([screen](ae2-fixes-reverify-3b310bd-knife-screen.png)). An inscriber given that press renames a diamond to "Sparky" and keeps the press. |
| 7 | Quartz fixture sparks | 2 pass, **1 fail** | **Still failing.** 45 `ae2:quartz_fixture` blocks (a 9 by 5 block on stone, in front of black concrete, spectator camera 4 to 9 blocks away) gave 0 of 80 frames with particles; the empty scene also gave 0 ([frames](ae2-fixes-reverify-3b310bd-sparks-quartz-fixtures.png) shows the fixtures, no sparks). See below. |
| 8 | Spatial anchor screen text | 1 pass | **Fixed** (one screenshot check). The Network Statistics lines read "Loading: 1 chunks in 1 worlds" and "Spanning: 1 chunks in 1 worlds"; no `%s` ([screenshot](ae2-fixes-reverify-3b310bd-spatial-anchor-screen.png)). `sunrise-ctl` does not expose screen text, so the suite checks that the screen opens and the absence of `%s` was read from the screenshot. |

## Item 7: the quartz fixture throws no sparks

The fix `e9a61a7` adds `QuartzFixture::animate_tick` to `src/effects.rs` (one pick in fifty, three `ae2:lightning` particles 0.3 under the middle). In game none appears. Findings:

- The detector works: a powered `ae2:growth_accelerator` in the same scene (the control used by the world tools suite) showed particles in 17 of 80 frames in a manual run on the same build.
- Exploratory runs on the same build, not kept as suite checks: 45 fixtures gave 0 of 80 frames, 285 fixtures (a 19 by 15 field around the camera) gave 0 of 80, and 30 fixtures within 5 blocks of the camera gave 0 of 80. At the engine's pick odds (`animate_chance`, 667 tries in a 16 radius and 667 in a 32 radius per tick) the near cases should give tens of sparks, so this is not luck.
- Not narrowed down further. Where to look: whether the engine calls a `BlockPart::animate_tick` registered with `r.block_part(fixture, QuartzFixture)` for `ae2:quartz_fixture` (a `minecraft:end_rod` template block with an `odd` property, `data/ae2/sunrise/block/quartz_fixture.json`), or whether the `ae2:lightning` particle options from `particle_key` draw nothing there.

## Not covered

- The knife was only used in survival with the certus knife; the nether knife and a knife breaking at its 50th use were not tried.
- The charged energy cell was set to 100000 AE with `/data merge` and then raised by a vibration chamber before the creative cell was joined; a creative cell next to a charging chamber does not fill the cell (the creative cell takes the energy), which was seen in a manual run and not asserted.
- Facade preview was tried on one side of one cable bus and only with a stone facade.
- The anchor screen is checked by screenshot only.
- The GUI click points assume the kit's offscreen 534x300 GUI and 1600x900 frame.
