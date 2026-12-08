# ExtendedAE for Sunrise: parity with Java ExtendedAE 1.20-1.4.22-forge

Audited 2026-12-09 against ExtendedAE 1.20-1.4.22-forge (`1.20.1-forge` @ `35d6c10`), on the current source for Sunrise Dev 2026-12-02 (`814d486`).

**Parity: 37%** (33 of 89 rows are Same).

| Status | Rows |
|---|---:|
| Same | 33 |
| deliberate difference | 10 |
| engine-blocked | 6 |
| missing | 5 |
| untested | 35 |

Statuses: **Same** works as in Java, from code and a recorded in-game test. **deliberate difference** works, but differs from Java on purpose. **engine-blocked** needs something Sunrise doesn't offer yet. **missing** is not there. **untested** is ported but has no recorded in-game test, or changed since its last one.

Parity counts only Same rows, so untested rows count against it. A row leaves untested only on in-game evidence; `cargo test` and `cargo build` alone don't count.

Evidence: Slices 3d and 3e (`eae3d-ingame`, `tests/addons/extendedae/ingame.sh`, world `AE2TestEAE3D`): their sections ran 181 passed, 0 failed, 3 skipped, within a whole-suite `RESULT pass=318 fail=2 skip=4`. The 2 fails are Slice 2 checks: the `me_count` one below, and the fresh 1k cell's drive look, which passed in the run before on the same mod source. Slice 2 (`tests/addons/extendedae/ingame.sh`, world `AE2TestEAE2`) ran `RESULT pass=138 fail=1 skip=2` (all Slice 2 features passed including flat `ex_pattern_access_part`, AE2 36-slot access terminal F-5 fix, and all 4 upgrade items; the 1 fail was `me_count` returning 0 right after `kit_relaunch` while drive sprite & record persisted). Slice 1 (`tests/addons/extendedae/ingame.sh`) passed in-game (`RESULT pass=67 fail=0 skip=3` on Sunrise Dev `814d486`). Rows verified in those runs are `Same`; unexercised rows remain `untested`. Block and item rows are matched id by id against the jar.

Every row uses exactly one of the five statuses above. Notes for deliberate difference, engine-blocked and missing rows say what differs or what is needed, with a link to the Sunrise issue where there is one.

## Block

| Feature | Status | Notes |
|---|---|---|
| ME Extended Pattern Provider (`extendedae:ex_pattern_provider`) | Same | Slice 1 — verified in-game (`eae1-ingame` 67/0/3) |
| ME Extended Interface (`extendedae:ex_interface`) | Same | Slice 1 — verified in-game (`eae1-ingame` 67/0/3) |
| ME Extended Drive (`extendedae:ex_drive`) | untested | Slice 3b; `eae3b-ingame` verifies |
| Extended Molecular Assembler (`extendedae:ex_molecular_assembler`) | untested | Slice 3b; `eae3b-ingame` verifies |
| Extended Inscriber (`extendedae:ex_inscriber`) | untested | Slice 3b; `eae3b-ingame` verifies |
| Extended Charger (`extendedae:ex_charger`) | untested | Slice 3b; `eae3b-ingame` verifies |
| Extended IO Port (`extendedae:ex_io_port`) | untested | Slice 3b; `eae3b-ingame` verifies |
| Crystal Fixer (`extendedae:crystal_fixer`) | untested | Slice 3b; `eae3b-ingame` verifies |
| Caner (`extendedae:caner`) | untested | Slice 3b; `eae3b-ingame` verifies |
| Circuit Cutter (`extendedae:circuit_cutter`) | untested | Slice 3b; `eae3b-ingame` verifies. |
| ME Ingredient Buffer (`extendedae:ingredient_buffer`) | untested | Slice 3b; `eae3b-ingame` verifies |
| Assembler Matrix Frame (`extendedae:assembler_matrix_frame`) | untested | Slice 3c; `eae3c-ingame` verifies |
| Assembler Matrix Wall (`extendedae:assembler_matrix_wall`) | untested | Slice 3c; `eae3c-ingame` verifies |
| Assembler Matrix Glass (`extendedae:assembler_matrix_glass`) | untested | Slice 3c; `eae3c-ingame` verifies |
| Assembler Matrix Pattern Core (`extendedae:assembler_matrix_pattern`) | untested | Slice 3c; `eae3c-ingame` verifies |
| Assembler Matrix Crafter Core (`extendedae:assembler_matrix_crafter`) | untested | Slice 3c; `eae3c-ingame` verifies |
| Assembler Matrix Speed Core (`extendedae:assembler_matrix_speed`) | untested | Slice 3c; `eae3c-ingame` verifies |
| ME Wireless Connector (`extendedae:wireless_connect`) | Same | Slice 3d: pairing, the screen, energy cards, highlight, self, range, dimension and missing refusals, breaking one end and restart verified in-game (`eae3d-ingame`) |
| ME Wireless Hub (`extendedae:wireless_hub`) | Same | Slice 3d: eight ports, the ninth refused, per-port disconnect, the screen and restart verified in-game (`eae3d-ingame`) |
| ME Oversize Interface (`extendedae:oversize_interface`) | Same | Slice 3e: 1,024 items and 64,000 mB a slot, amounts held to the cap, both pages with their stored-cell clicks, hopper pull, restart and drops on breaking verified in-game (`eae3d-ingame`). The amount screen opens from the wrench; a middle click is not delivered to menu screens, as on AE2's interface here |
| Silicon Block (`extendedae:silicon_block`) | Same | Slice 3e: pickaxe drop, `#c:storage_blocks/silicon` block and item tags and the `cutter/silicon` recipe (9 printed silicon, 100 mB water) verified in-game (`eae3d-ingame`) |
| Fishbig (`extendedae:fishbig`) | Same | Slice 3e: faces the placer from all four sides, waterlogged when placed in water, no screen; verified in-game (`eae3d-ingame`) |

## Item

| Feature | Status | Notes |
|---|---|---|
| ME Extended Import Bus (`extendedae:ex_import_bus_part`) | Same | Slice 1 — verified in-game (`eae1-ingame` 67/0/3) |
| ME Extended Export Bus (`extendedae:ex_export_bus_part`) | Same | Slice 1 — verified in-game (`eae1-ingame` 67/0/3) |
| ME Extended Pattern Provider part (`extendedae:ex_pattern_provider_part`) | missing | D-1: cable-bus parts are capped at 9 slots (`docs/addon-api.md` §7); it waits for the core cable-bus migration. The block is shipped instead. |
| ME Extended Interface part (`extendedae:ex_interface_part`) | missing | D-1, as above |
| ME Oversize Interface part (`extendedae:oversize_interface_part`) | missing | D-1, as above |
| ME Infinity Cell (`extendedae:infinity_cell`) | Same | Slice 2 — water and cobblestone records on one item; endless export, void-on-insert preferring it over a basic cell, drive sprite and restart verified in-game (`eae2-ingame` 130/7/2). Name, tooltip and the +8 AE/t idle draw per cell are not read back (the network status usage row changes when the cells leave, no value is asserted) |
| ME Extended Pattern Access Terminal (`extendedae:ex_pattern_access_part`) | Same | Slice 2 — cable-bus part form verified in-game (`eae2-ingame` 130/7/2); the flat block form is a separate row |
| Wireless Extended Pattern Access Terminal (`extendedae:wireless_ex_pat`) | Same | Slice 3d (D-4): linking, opening in range with the network's providers, out-of-range message and two energy cards verified in-game (`eae3d-ingame`) |
| Pattern Provider Upgrade (`extendedae:pattern_provider_upgrade`) | Same | Slice 2 — sneak-use turns an `ae2:pattern_provider` into the extended one keeping pattern, blocking and priority; one item used in survival (`eae2-ingame` 130/7/2) |
| Interface Upgrade (`extendedae:interface_upgrade`) | Same | Slice 2 — keeps the config cell; one item used in survival (`eae2-ingame` 130/7/2) |
| Import/Export Bus Upgrade (`extendedae:io_bus_upgrade`) | Same | Slice 2 — import and export bus parts on a cable bus; filter and card slot kept, item used in survival, no change without sneaking (`eae2-ingame` 130/7/2) |
| Pattern Access Terminal Upgrade (`extendedae:pattern_terminal_upgrade`) | Same | Slice 2 — sneak-use turns a cable-bus `ae2:pattern_access_terminal` into `extendedae:ex_pattern_access_part` consuming 1 item in survival, while leaving `merequester:requester_terminal` alone (`eae2-ingame` 138/1/2) |
| ME Tag Storage Bus (`extendedae:tag_storage_bus`) | untested | Slice 3a; `eae3-ingame` verifies |
| ME Tag Export Bus (`extendedae:tag_export_bus`) | untested | Slice 3a; `eae3-ingame` verifies |
| ME Mod Storage Bus (`extendedae:mod_storage_bus`) | untested | Slice 3a; `eae3-ingame` verifies |
| ME Mod Export Bus (`extendedae:mod_export_bus`) | untested | Slice 3a; `eae3-ingame` verifies |
| ME Precise Storage Bus (`extendedae:precise_storage_bus`) | untested | Slice 3a; `eae3-ingame` verifies |
| ME Precise Export Bus (`extendedae:precise_export_bus`) | untested | Slice 3a; `eae3-ingame` verifies |
| ME Threshold Export Bus (`extendedae:threshold_export_bus`) | untested | Slice 3a; `eae3-ingame` verifies |
| ME Threshold Level Emitter (`extendedae:threshold_level_emitter`) | untested | Slice 3a; `eae3-ingame` verifies |
| ME Active Formation Plane (`extendedae:active_formation_plane`) | untested | Slice 3a; `eae3-ingame` verifies |
| Drive Upgrade (`extendedae:drive_upgrade`) | untested | Slice 3b; `eae3b-ingame` verifies |
| ME Wireless Setup Kit (`extendedae:wireless_tool`) | Same | Slice 3d: bind, connect, clear and every refusal message verified in-game (`eae3d-ingame`) |
| ME Wireless Advanced Setup Kit (`extendedae:wireless_advanced_tool`) | Same | Slice 3d: add and use modes, queue, duplicate refusal, clearing and restart verified in-game (`eae3d-ingame`) |
| ME Packing Tape (`extendedae:me_packing_tape`) | Same | Slice 3d: packs a block and a cable-bus part, wears by one, refuses what is not whitelisted; verified in-game (`eae3d-ingame`). A part taken off a cable bus can stay drawn until the chunk reloads, as when AE2's parts are broken by hand here |
| Packaged Device (`extendedae:package`) | Same | Slice 3d: puts a block or a part back with its settings and contents, rejoins the grid, refuses an occupied side; verified in-game (`eae3d-ingame`) |
| Pattern Modifier (`extendedae:pattern_modifier`) | Same | Slice 3d: multiply, divide, clear, replace, clone and restart verified in-game (`eae3d-ingame`) |
| ME Extended Crafting Terminal (`extendedae:ex_crafting_terminal`) | Same | Slice 3d: crafting, stonecutting, smithing and anvil modes (network experience fluid first, with water tagged `#c:experience` by a test data pack, else levels) and restart verified in-game (`eae3d-ingame`) |
| Wireless Extended Crafting Terminal (`extendedae:wireless_ex_ct`) | Same | Slice 3d: linking, opening in range, out-of-range message, two energy cards and mode, recipe and grid saved on the item across a restart verified in-game (`eae3d-ingame`) |
| Transmutation (EMC) interface, buses and upgrades (`ex_emc_interface`, `ex_emc_interface_part`, `emc_interface_upgrade`, `ex_emc_import_bus_part`, `ex_emc_export_bus_part`, `emc_io_bus_upgrade`) | engine-blocked | Registered upstream only with ProjectE/AppliedE, which Sunrise doesn't have |

## Infinity Cell and Pattern Access Terminal

| Feature | Status | Notes |
|---|---|---|
| Infinity cell drive sprite (`extendedae:block/drive/infinity_cell`) | Same | Slice 2 — drive look string and a pixel check of the drive front (`eae2-ingame` 130/7/2) |
| Infinity cell recipes `water_cell` / `cobblestone_cell` and the "ME Infinity Water Cell" hover name | untested | Slice 2; `sunrise-ctl` has no crafting or hover-name command |
| Infinity cell in the cell workbench; creative tab stacks per record | missing | F-7, F-8: only the default (water) cell is in the creative tab |
| Extended terminal: 36-slot provider as four rows, scroll, slot pick-up and put-back | Same | Slice 2 — slots 20 and 35 drawn and clicked in-game (`eae2-ingame` 130/7/2) |
| Extended terminal: output and input searches (matches green, others dimmed), right-click clears | Same | Slice 2 — `oak`, `log`, `birch`, `zzz` and cleared boxes checked by pixel (`eae2-ingame` 130/7/2) |
| Extended terminal: highlight button (blinking red box through walls, position on the action bar) | deliberate difference | Slice 2 — red box and action-bar line verified in-game; Java sends a chat line with a click-to-suggest `/tp` (D-3) |
| Extended terminal: display mode and terminal style toolbar buttons | untested | Slice 2 |
| Extended terminal as a flat block (`extendedae:ex_pattern_access_part` placed on a block) | Same | Slice 2 — flat block joins the grid and opens the 209-wide extended terminal screen (`eae2-ingame` 138/1/2) |
| AE2's access terminal shows all 36 slots of a provider (F-5 fix) | Same | Slice 2 — AE2's `ae2:pattern_access_terminal` opens, draws slots 20 & 35, and clicks slot 35 pick-up/put-back (`eae2-ingame` 138/1/2) |
| Upgrade item recipes (`epa`, `epa_upgrade`, `epp_upgrade`, `ei_upgrade`, `ebus_upgrade`) | untested | Slice 2 |

## Pattern Provider

| Feature | Status | Notes |
|---|---|---|
| 36 pattern slots in a 4×9 grid, all scanned for autocrafting | Same | Slice 1 — slots 20 & 35 verified in-game (`eae1-ingame`) |
| 9 return slots, filled by machines and hoppers from any side | Same | Slice 1 — return slot 36 drain verified in-game (`eae1-ingame`) |
| Blocking mode, lock mode, show-in-access-terminal and priority, as AE2's provider | untested | Slice 1 |
| Push direction turned with a wrench (`push_direction` blockstate) | engine-blocked | `src/wrench.rs:437` handles only `ae2:` ids (finding F-2) |
| Recipe `epp`: pattern provider + 2 capacity cards + engineering processor | untested | Slice 1 |

## Interface

| Feature | Status | Notes |
|---|---|---|
| 36 config and 36 storage slots, stocked from the network | Same | Slice 1 — cells 0 & 35 stocked and persisted in-game (`eae1-ingame`) |
| Two pages of 18 cells, with next and previous page buttons | deliberate difference | Slice 1. Upstream saves the page on the block entity (`IPage`); Sunrise keeps it per screen on the client, so it is not saved |
| Set stock amount per config cell; fuzzy card; crafting card | untested | Slice 1 (implemented & unit-tested; not yet exercised in-game) |
| All 36 storage slots reachable by adjacent pipes and hoppers | Same | Slice 1 — hopper pull from slot 35 verified in-game (`eae1-ingame`) |
| Recipe `ei`: interface + 2 capacity cards + logic processor | untested | Slice 1 |

## Import / Export Bus

| Feature | Status | Notes |
|---|---|---|
| 8× AE2's items (or buckets) per run, for the same speed cards | Same | Slice 1 — 8.0× import/export verified over 400 ticks in-game (`eae1-ingame`) |
| Configurable multiplier (`exBusMultiplier`, 2..=128) | missing | No ExtendedAE config file in slice 1; fixed at the default of 8 |
| 8 upgrade card slots | engine-blocked | Sunrise's I/O bus menu has 5 slots and no seam changes it (`parts::upgrade_slots`) |
| Own screen title ("ME Extended Import/Export Bus") | engine-blocked | The buses open AE2's `ae2:io_bus` screen, whose title follows the base kind |
| Recipes `ebus_in` / `ebus_out`: bus + 2 speed cards + calculation processor | untested | Slice 1 |

## Extended machines and storage

| Feature | Status | Notes |
|---|---|---|
| Extended Molecular Assembler: where a finished craft goes and how it looks | deliberate difference | Slice 3b (F-21). Upstream's threads push outputs to neighbours and play their own animation; as with AE2's assembler here, the crafting CPU is credited directly |
| Extended Molecular Assembler and Extended Inscriber job pages | deliberate difference | Slice 3b (F-25). Upstream syncs the page through the menu; Sunrise keeps it per screen on the client |
| ME Wireless Connector and Hub grid colour (`recolourBlock`) | deliberate difference | Slice 3d (F-26). Sunrise's external nodes join every cable colour, so a colour has no grid effect; the `color` blockstate still follows the saved colour, and nothing in the port recolours the block with an applicator |
| ME Wireless Connector remote preview | deliberate difference | Slice 3d (F-27). Upstream renders the remote block in a live 3D view; the port draws its item icon and highlights it in the world |
| Wireless frequency generator | deliberate difference | Slice 3d (F-28). Upstream's used-set is per process; frequencies are random 64-bit values, so a clash is negligible, and the port keeps it as is |
| ME Extended Crafting Terminal mode inputs | deliberate difference | Slice 3d (F-29). The stonecutting, smithing and anvil inputs share the crafting grid's slots, since a cable-bus side holds 18 slots and separate inputs would need 22 |
| ME Ingredient Buffer item access | deliberate difference | Slice 3b (F-22). Upstream exposes no item handler; Sunrise adds one so pattern providers can push items, which also lets hoppers in |

## Integration

| Feature | Status | Notes |
|---|---|---|
| Ids under the `extendedae` namespace instead of upstream's `expatternprovider` | deliberate difference | `sunrise-mod.toml` `namespaces`; paths are upstream's |
| Ex blocks dismantled by a sneaking wrench, and owner set | engine-blocked | `src/wrench.rs:191`, `:437` (finding F-2) |
| Part↔block conversion recipes (`epp_part`, `epp_alt`, `ei_part`, `ei_alt`) | engine-blocked | They wait for the D-1 parts |
| Creative tab "Extended AE2" | untested | Slice 1 |
| Saved state (patterns, config, cards) kept across save and reload | untested | Slice 1 |
