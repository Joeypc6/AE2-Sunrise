# ExtendedAE for Sunrise: parity with Java ExtendedAE 1.20-1.4.22-forge

Audited 2026-12-08 against ExtendedAE 1.20-1.4.22-forge (`1.20.1-forge` @ `35d6c10`), on the current source for Sunrise Dev 2026-12-02 (`814d486`).

**Parity: 0%** (0 of 72 rows are Same).

| Status | Rows |
|---|---:|
| Same | 0 |
| deliberate difference | 2 |
| engine-blocked | 6 |
| missing | 48 |
| untested | 16 |

Statuses: **Same** works as in Java, from code and a recorded in-game test. **deliberate difference** works, but differs from Java on purpose. **engine-blocked** needs something Sunrise doesn't offer yet. **missing** is not there. **untested** is ported but has no recorded in-game test, or changed since its last one.

Parity counts only Same rows, so untested rows count against it. A row leaves untested only on in-game evidence; `cargo test` and `cargo build` alone don't count.

Evidence: none yet. Slice 1 is specified in [`slices/eae1.md`](slices/eae1.md) and not yet implemented, so its rows are untested. Linux VM runs are not counted as evidence; in-game tests count only on the Windows PC. Block and item rows are matched id by id against the jar.

Every row uses exactly one of the five statuses above. Notes for deliberate difference, engine-blocked and missing rows say what differs or what is needed, with a link to the Sunrise issue where there is one.

## Block

| Feature | Status | Notes |
|---|---|---|
| ME Extended Pattern Provider (`extendedae:ex_pattern_provider`) | untested | Slice 1 |
| ME Extended Interface (`extendedae:ex_interface`) | untested | Slice 1 |
| ME Extended Drive (`extendedae:ex_drive`) | missing | Slice 3b |
| Extended Molecular Assembler (`extendedae:ex_molecular_assembler`) | missing | Slice 3b |
| Extended Inscriber (`extendedae:ex_inscriber`) | missing | Slice 3b |
| Extended Charger (`extendedae:ex_charger`) | missing | Slice 3b |
| Extended IO Port (`extendedae:ex_io_port`) | missing | Slice 3b |
| Crystal Fixer (`extendedae:crystal_fixer`) | missing | Slice 3b |
| Caner (`extendedae:caner`) | missing | Slice 3b |
| Circuit Cutter (`extendedae:circuit_cutter`) | missing | Slice 3b |
| ME Ingredient Buffer (`extendedae:ingredient_buffer`) | missing | Slice 3b |
| Assembler Matrix Frame (`extendedae:assembler_matrix_frame`) | missing | Slice 3c |
| Assembler Matrix Wall (`extendedae:assembler_matrix_wall`) | missing | Slice 3c |
| Assembler Matrix Glass (`extendedae:assembler_matrix_glass`) | missing | Slice 3c |
| Assembler Matrix Pattern Core (`extendedae:assembler_matrix_pattern`) | missing | Slice 3c |
| Assembler Matrix Crafter Core (`extendedae:assembler_matrix_crafter`) | missing | Slice 3c |
| Assembler Matrix Speed Core (`extendedae:assembler_matrix_speed`) | missing | Slice 3c |
| ME Wireless Connector (`extendedae:wireless_connect`) | missing | Slice 3d |
| ME Wireless Hub (`extendedae:wireless_hub`) | missing | Slice 3d |
| ME Oversize Interface (`extendedae:oversize_interface`) | missing | Slice 3e |
| Silicon Block (`extendedae:silicon_block`) | missing | Slice 3e |
| Fishbig (`extendedae:fishbig`) | missing | Slice 3e |

## Item

| Feature | Status | Notes |
|---|---|---|
| ME Extended Import Bus (`extendedae:ex_import_bus_part`) | untested | Slice 1 |
| ME Extended Export Bus (`extendedae:ex_export_bus_part`) | untested | Slice 1 |
| ME Extended Pattern Provider part (`extendedae:ex_pattern_provider_part`) | missing | D-1: cable-bus parts are capped at 9 slots (`docs/addon-api.md` §7); it waits for the core cable-bus migration. The block is shipped instead. |
| ME Extended Interface part (`extendedae:ex_interface_part`) | missing | D-1, as above |
| ME Oversize Interface part (`extendedae:oversize_interface_part`) | missing | D-1, as above |
| ME Infinity Cell (`extendedae:infinity_cell`) | missing | Slice 2. One item; water and cobblestone are NBT records on it |
| ME Extended Pattern Access Terminal (`extendedae:ex_pattern_access_part`) | missing | Slice 2 |
| Wireless Extended Pattern Access Terminal (`extendedae:wireless_ex_pat`) | missing | Slice 2 |
| Pattern Provider Upgrade (`extendedae:pattern_provider_upgrade`) | missing | Slice 2 |
| Interface Upgrade (`extendedae:interface_upgrade`) | missing | Slice 2 |
| Import/Export Bus Upgrade (`extendedae:io_bus_upgrade`) | missing | Slice 2 |
| Pattern Access Terminal Upgrade (`extendedae:pattern_terminal_upgrade`) | missing | Slice 2 |
| ME Tag Storage Bus (`extendedae:tag_storage_bus`) | missing | Slice 3a |
| ME Tag Export Bus (`extendedae:tag_export_bus`) | missing | Slice 3a |
| ME Mod Storage Bus (`extendedae:mod_storage_bus`) | missing | Slice 3a |
| ME Mod Export Bus (`extendedae:mod_export_bus`) | missing | Slice 3a |
| ME Precise Storage Bus (`extendedae:precise_storage_bus`) | missing | Slice 3a |
| ME Precise Export Bus (`extendedae:precise_export_bus`) | missing | Slice 3a |
| ME Threshold Export Bus (`extendedae:threshold_export_bus`) | missing | Slice 3a |
| ME Threshold Level Emitter (`extendedae:threshold_level_emitter`) | missing | Slice 3a |
| ME Active Formation Plane (`extendedae:active_formation_plane`) | missing | Slice 3a |
| Drive Upgrade (`extendedae:drive_upgrade`) | missing | Slice 3b |
| ME Wireless Setup Kit (`extendedae:wireless_tool`) | missing | Slice 3d |
| ME Wireless Advanced Setup Kit (`extendedae:wireless_advanced_tool`) | missing | Slice 3d |
| ME Packing Tape (`extendedae:me_packing_tape`) | missing | Slice 3d |
| Packaged Device (`extendedae:package`) | missing | Slice 3d |
| Pattern Modifier (`extendedae:pattern_modifier`) | missing | Slice 3d |
| ME Extended Crafting Terminal (`extendedae:ex_crafting_terminal`) | missing | Slice 3d |
| Wireless Extended Crafting Terminal (`extendedae:wireless_ex_ct`) | missing | Slice 3d |
| Transmutation (EMC) interface, buses and upgrades (`ex_emc_interface`, `ex_emc_interface_part`, `emc_interface_upgrade`, `ex_emc_import_bus_part`, `ex_emc_export_bus_part`, `emc_io_bus_upgrade`) | engine-blocked | Registered upstream only with ProjectE/AppliedE, which Sunrise doesn't have |

## Pattern Provider

| Feature | Status | Notes |
|---|---|---|
| 36 pattern slots in a 4×9 grid, all scanned for autocrafting | untested | Slice 1 |
| 9 return slots, filled by machines and hoppers from any side | untested | Slice 1 |
| Blocking mode, lock mode, show-in-access-terminal and priority, as AE2's provider | untested | Slice 1 |
| Push direction turned with a wrench (`push_direction` blockstate) | engine-blocked | `src/wrench.rs:437` handles only `ae2:` ids (finding F-2) |
| Recipe `epp`: pattern provider + 2 capacity cards + engineering processor | untested | Slice 1 |

## Interface

| Feature | Status | Notes |
|---|---|---|
| 36 config and 36 storage slots, stocked from the network | untested | Slice 1 |
| Two pages of 18 cells, with next and previous page buttons | deliberate difference | Slice 1. Upstream saves the page on the block entity (`IPage`); Sunrise keeps it per screen on the client, so it is not saved |
| Set stock amount per config cell; fuzzy card; crafting card | untested | Slice 1 (needs the `eae1-seam-menu` lane) |
| All 36 storage slots reachable by adjacent pipes and hoppers | untested | Slice 1 (`eae1-seam-menu` widens `reach`) |
| Recipe `ei`: interface + 2 capacity cards + logic processor | untested | Slice 1 |

## Import / Export Bus

| Feature | Status | Notes |
|---|---|---|
| 8× AE2's items (or buckets) per run, for the same speed cards | untested | Slice 1 (`HostSpec::with_speed(8)`) |
| Configurable multiplier (`exBusMultiplier`, 2..=128) | missing | No ExtendedAE config file in slice 1; fixed at the default of 8 |
| 8 upgrade card slots | engine-blocked | Sunrise's I/O bus menu has 5 slots and no seam changes it (`parts::upgrade_slots`) |
| Own screen title ("ME Extended Import/Export Bus") | engine-blocked | The buses open AE2's `ae2:io_bus` screen, whose title follows the base kind |
| Recipes `ebus_in` / `ebus_out`: bus + 2 speed cards + calculation processor | untested | Slice 1 |

## Integration

| Feature | Status | Notes |
|---|---|---|
| Ids under the `extendedae` namespace instead of upstream's `expatternprovider` | deliberate difference | `sunrise-mod.toml` `namespaces`; paths are upstream's |
| Ex blocks dismantled by a sneaking wrench, and placement orientation and owner set | engine-blocked | `src/wrench.rs:191`, `:437` (finding F-2) |
| Part↔block conversion recipes (`epp_part`, `epp_alt`, `ei_part`, `ei_alt`) | engine-blocked | They wait for the D-1 parts |
| Creative tab "Extended AE2" | untested | Slice 1 |
| Saved state (patterns, config, cards) kept across save and reload | untested | Slice 1 |
