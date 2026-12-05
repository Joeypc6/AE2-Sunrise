# Applied Energistics 2 for Sunrise (Early Access)

<p align="center"><img src="icon.png" alt="Applied Energistics 2" width="128"></p>

Applied Energistics 2 (TeamAppliedEnergistics, LGPL-3.0; textures, models, sounds and guide CC BY-NC-SA 3.0; see
`LICENSE`, `NOTICE`) as a native mod on Sunrise's mod API. The Rust code is a rewrite; no Java code runs.

**Early Access:** most of AE2 works as in Java (see [PARITY.md](PARITY.md): 91% of 434 audited features), but it is
a large mod on a young modding API. Expect rough edges, and report what you find in this repository's issues.

- **Mod id** `ae2`, **version** 15.4.16.
- **Game build:** pinned to Sunrise Dev 2026-12-02, game commit `814d486a73389a36d02a4e5b1e04e43edd13a439`,
  Minecraft 26.3. The launcher compiles the mod from this source against that build; a newer build needs a repinned
  release.
- **Native code is not sandboxed:** the launcher asks you to trust it before building it.
- **Optional:** built-in `jei` (AE2's recipe categories and the terminal's recipe transfer), `jade` (network and part details),
  `guideme` (the W guide). AE2 works without them.

## Screenshots

| | |
|---|---|
| ![An ME network: controller, drives, crafting CPU, assemblers and terminals](docs/images/1-network.jpg) | ![The ME terminal with stored and craftable items](docs/images/2-terminal.jpg) |
| ![A crafting plan](docs/images/3-plan.jpg) | ![A meteorite crater with its sky stone core](docs/images/4-meteorite.jpg) |

![Formation Plane menu with wheat seeds in the first filter slot and a Wheat Seeds tooltip](docs/images/5-formation-plane.png)

*Formation Plane filter with wheat seeds selected (unreleased Sunrise Dev cffe922 test build).*

## What is in it

- **ME network:** controllers, cables (glass, covered, smart, dense, in every colour), channels, energy acceptors and
  cells, the network tool's status screen and its upgrade toolbox.
- **Storage:** ME drives and chests, item and fluid cells of every size, portable cells, partitioning, fuzzy cards,
  the IO port, storage and import/export buses, level emitters.
- **Terminals:** ME terminal, crafting terminal (with JEI "+" transfer), pattern encoding terminal, pattern access
  terminal, wireless terminals and the wireless access point.
- **Autocrafting:** crafting CPUs (storage, co-processors, monitors), crafting, processing and smithing patterns,
  pattern providers, molecular assemblers, the crafting status screen with a time-left estimate.
- **The cable bus:** parts and facades sharing one cable block, with their own hit boxes and menus.
- **P2P tunnels** (ME, items, fluids, redstone, light, FE), **spatial storage** (pylons, IO port, cells, anchor), the
  **quantum network bridge**.
- **World:** meteorites with their mysterious cubes and presses, certus quartz growth and the growth accelerator,
  in-world crafting (fluix crystals in water, and the rest), the charger, the inscriber, the entropy manipulator, the
  matter cannon, the Fluix Researcher villager and its trades.
- **Config files** in `config/ae2/`, with AE2's own keys and defaults.

## Not yet as in Java AE2

The full list, feature by feature, is in [PARITY.md](PARITY.md).

- About 900 helper blocks (`ae2:hz_*`) stay registered so that worlds saved before the single cable block still
  load; they add block states and loading time, and show in `/setblock` suggestions.
- When its owner is online, a formation plane places as AE2's default fake player instead of as its owner.
- The matter cannon's default ammo is built in: a data pack can add ammo but can't remove a default entry.
- 27 of the 120 guide pages are missing their box, line and diamond annotations.
- On Sunrise Dev 814d486, builds have no JEI integration
  ([sunrise#8081](https://github.com/sunrise-org/sunrise/issues/8081)); JEI's transformation, entropy, certus growth
  and condenser pages don't follow data packs.
- A crafting plan is worked out in one go (`craftingCalculationTimePerTick` has no effect), and
  `craftingSimulatedExtraction` has no effect.
- Spatial storage moves a region over a few ticks rather than one, and a plot's entities move only once the spatial
  dimension is active ([sunrise#6121](https://github.com/sunrise-org/sunrise/issues/6121)).

## Building it yourself

`cargo sunrise-mod check` and `cargo sunrise-mod build` in this folder, with the Sunrise mod tool for the pinned build.
