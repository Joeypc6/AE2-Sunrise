# Applied Energistics 2 for Sunrise (Early Access)

<p align="center"><img src="icon.png" alt="Applied Energistics 2" width="128"></p>

Applied Energistics 2 (TeamAppliedEnergistics, LGPL-3.0; textures, models, sounds and guide CC BY-NC-SA 3.0; see
`LICENSE`, `NOTICE`) as a native mod on Sunrise's mod API. The Rust code is a rewrite; no Java code runs.

**Early Access:** everything below works and is tested, but it is a large mod on a young modding API. Expect rough
edges, and report what you find in this repository's issues.

- **Mod id** `ae2`, **version** 15.4.15.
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

- Sub-screens (craft amount, the crafting plan, priority, terminal settings) are drawn over the terminal rather than
  opened as screens of their own, and the first spatial transition can take a few seconds (both wait on Sunrise).
- Wireless terminals, portable cells, the network tool's toolbox and the cutting knife use the mod's own screens, not
  item menus.
- The cable bus is many helper blocks (`ae2:hz_*`) rather than one `ae2:cable_bus`.
- Meteorites are placed just after their chunk is generated, not during generation.
- No placement preview for parts and facades; `showPlacementPreview`, `enableGuideHotkey`,
  `craftingSimulatedExtraction` and `craftingCalculationTimePerTick` are read but have no effect.
- The developer items (`debug_*`) and the test-only commands are not included.

## Building it yourself

`cargo sunrise-mod check` and `cargo sunrise-mod build` in this folder, with the Sunrise mod tool for the pinned build.
