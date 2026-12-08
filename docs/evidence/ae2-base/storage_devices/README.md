# AE2 base: storage devices, IO port, condenser, pattern terminal, wireless, named CPUs

- **Date:** 2026-12-08
- **Suite:** `tests/ae2/storage_devices.sh`, test commit `9ce4e60` (on `int/ae2-base` `6b04e51`)
- **Sunrise Dev build:** `814d486` (game `26.3`), native Linux x86_64, local singleplayer started and stopped by `tests/ingame.sh` on its own control socket, offscreen. No shared or live server was touched.

```sh
WORLD=AE2TestStorage EVIDENCE=docs/evidence/ae2-base/storage_devices EVIDENCE_NAME=ae2-storage-devices tests/ingame.sh tests/ae2/storage_devices.sh
```

**Result: `RESULT pass=82 fail=1 skip=0`** ([`ae2-storage-devices-9ce4e60.log`](ae2-storage-devices-9ce4e60.log)). The one failure is a bug in `src/` (row 6 below); nothing under `src/` was edited.

Two earlier runs of the same suite on a dirty tree (the suite not yet committed) had the same failure plus one test mistake: the portable fluid cell check expected exactly 1 AE, but an open cell also draws power each tick. The suite now compares the drop over a click with the drop over the same time idle. Those runs were not kept.

## Verdict per `PARITY.md` row

| Row | Verdict | What was shown |
|---|---|---|
| Portable item and fluid cells (item menus) | **ready for Same** | A charged `portable_item_cell_1k` and `portable_fluid_cell_1k` each open the "Portable Cell" screen on `use`. 64 cobblestone go into the item cell and come out again; 1000 mB of water go into the fluid cell (the bucket in hand becomes empty) and a click on the entry fills a bucket again. In creative the moves cost no charge (20000.0 stays); in survival taking the item stack cost charge (19931.0 of 20000 left with the open menu's drain), and taking one bucket cost exactly 1 AE over the idle drain. The screen closes cleanly. |
| ME IO port | **ready for Same** | Filling direction: the direction button sets filling (`mode: 1`); an empty 1k cell in the input slot took the network's 10 diamonds and 20 iron (the network then counts 0 diamonds). Fullness modes: with "empty" the filled cell stays in the input, with "work done" (`full: 1`) it moves to output slot 6, with "full" (`full: 2`) it stays while filling and moves out once full (8128 cobblestone, 33 ticks). Cards: three speed cards fill the same cell in 4 to 5 ticks against 33 with none; a redstone card set to "active with signal" does nothing until a redstone block is beside the port, then fills the cell and moves it out. Emptying was verified in S0. |
| Condenser (matter balls, singularities) | **ready for Same** | Trash mode destroys a stack and keeps no power. Matter balls: with a 1k component, 4 stacks of 64 (256 items) made exactly one `ae2:matter_ball` and left 0 power. Singularities: with a 64k component and the stored power set to 255936 by `/data merge`, 64 more items made one `ae2:singularity`; a 1k component holds at most 8192 power and never makes one. A hopper above the condenser fed its input (5 items are 5 power). See "What was not covered" for the seeded power. |
| Pattern access terminal | **ready for Same** | The terminal placed on the cable joins the network and opens a "ME Pattern Access Terminal" screen that lists the "ME Pattern Provider" with its 9 slots ([screenshot](ae2-storage-devices-9ce4e60-pattern-access-terminal-lists-provider.png)). A click on the first listed slot with a processing pattern on the cursor put the pattern into the provider's slot 0 (read back from the block entity; [screenshot with its tooltip](ae2-storage-devices-9ce4e60-pattern-access-terminal-pattern-inserted.png)), and a second click lifted it out again, leaving the provider empty. |
| Wireless terminals, wireless crafting terminal and access point range | **ready for Same** | An access point (`facing=south`, cable behind it) joins the network. Each terminal put in its link slot comes out linked to it (`ae2:link`). At 10 m both terminals open ("Wireless Terminal", "Wireless Crafting Terminal"). At 20 m with no boosters (range 16) neither opens. With 4 boosters (range 24) both open at 20 m, and the terminal does not open at 30 m. With 16 boosters (range 80) both open at 30 m. An open terminal closes by itself when the boosters are removed and the range drops below the distance. |
| Crafting CPUs named in an anvil | **still Untested: bug found** | Renaming `ae2:4k_crafting_storage` to "Big Brain" in a real anvil gives an item with `minecraft:custom_name`; placed on a network it forms a CPU (`structure=true`), keeps the name on its block entity, and opens the CPU screen. But the terminal's Crafting Status list labels it **"CPU #1"**, the same as an unnamed CPU (see the bug below). |

## Bug found (not fixed; `src/` is out of scope for this lane)

**A CPU whose first crafting block was renamed in an anvil is still listed as "CPU #1".** The block entity holds `{"minecraft:custom_name": "Big Brain"}`, but the Crafting Status tab of an ME terminal ([named](ae2-storage-devices-9ce4e60-cpu-status-named.png), [unnamed reference](ae2-storage-devices-9ce4e60-cpu-status-unnamed.png)) draws "CPU #1" in the CPU list and in the status line ("CPU #1: 4096 bytes, 0 co-processors") for both. The suite's last check crops the first CPU row's name line from both frames and fails because the two crops are pixel-identical.

Where to look: `src/autocraft.rs` `cpu_name` (line 1957) takes `host.block_entity(level, p).and_then(|b| b.name(host))` for the CPU's blocks, and `name_lines` (line 1964) turns it into the `#name <number> <name>` lines the status tab draws (`src/craft_screens.rs` around line 1493). Either `BlockEntity::name` does not read the `minecraft:custom_name` component that a placed item carries, or the placed block's name never reaches the block entity's name slot. This was not narrowed down further.

Also seen, not a failure: the pattern access terminal's title is cut to "Pattern A. Termin..." beside its search box ([screenshot](ae2-storage-devices-9ce4e60-pattern-access-terminal-lists-provider.png)); the `title` of the menu is the full "ME Pattern Access Terminal".

## What was not covered

- **Condenser singularity power is seeded.** 256000 items by hand is too slow, so the singularity case sets `storedPower` to 255936 with `/data merge` and feeds the last 64 items. The matter ball case (256 items, from 0) is fed entirely by hand. Fluid input (water into the tank) and an ME export bus into the condenser were not tried.
- **IO port:** the redstone modes low signal and pulse, and shift-click or hopper automation of the cell slots, were not tried. Emptying direction with speed cards was not repeated.
- **Pattern access terminal:** the list of providers is read from the screenshots; `sunrise-ctl` does not expose it as text. That the provider is listed is also shown by the insert click, which the server can only apply to a provider it listed. Shift-click and the display modes were not tried.
- **Wireless:** terminals were linked and opened with charge only in creative (so no `DeviceNotPowered` case), and the terminals' own screens were not driven past opening. Range was checked by teleporting along +x, the access point's distance in a straight line.
- **Anvil:** the in-game name display was only checked on the terminal's status list, not on the craft-confirm CPU button.
- The GUI click points (`click-at`) assume the kit's offscreen 534x300 GUI, like the planner suite's.
