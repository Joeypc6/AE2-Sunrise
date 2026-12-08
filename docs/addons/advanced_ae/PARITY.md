# AdvancedAE for Sunrise: parity with Java AdvancedAE 1.3.6-1.20.1

Audited 2026-12-08 against AdvancedAE 1.3.6-1.20.1 (`forge/1.20.1` @ `3137d63403`, AE2 15.4.9, AE2AddonLib
1.0.4), on `int/aae1` @ `ab6832a` (slice 1 wired).

**Parity: 15%** (19 of 129 rows are Same).

| Status | Rows |
|---|---:|
| Same | 19 |
| deliberate difference | 4 |
| engine-blocked | 9 |
| missing | 90 |
| untested | 7 |

Statuses: **Same** works as in Java, from code and a recorded in-game test. **deliberate difference** works, but
differs from Java on purpose. **engine-blocked** needs something Sunrise doesn't offer yet. **missing** is not there.
**untested** is ported but has no recorded in-game test, or changed since its last one.

Parity counts only Same rows, so untested rows count against it. A row leaves untested only on in-game evidence;
`cargo test` and `cargo build` alone don't count.

Evidence: `tests/addons/advanced_ae/ingame.sh` on `ab6832a` with `advanced_ae` added to `RELEASED` locally, Sunrise Dev
`814d486`, native Linux x86_64: `pass=138 fail=1 skip=9`. The failure is the render bug named in the In-world render
row. The kit writes the log and screenshots to `docs/evidence/`; they are not committed. Block, item and fluid
rows are matched id by id against upstream's `AAEBlocks`, `AAEItems`, `AAEFluids` and `AAEMenus`
(`common/definitions/*.java`). Recipe rows are matched against `src/generated/resources/data/advanced_ae/recipes/`
(95 files).

Every row uses exactly one of the five statuses above. Notes for deliberate difference, engine-blocked and missing rows
say what differs or what is needed. Deliberate difference rows count as not Same. Of them, only Directional output has
been checked in game.

## Block

| Feature | Status | Notes |
|---|---|---|
| Reaction Chamber (`advanced_ae:reaction_chamber`) | Same | Slice 1; placed by hand facing the player, joins the grid, crafts, drops itself |
| Quantum Alloy Block (`advanced_ae:quantum_alloy_block`) | missing | Slice 2 |
| Quantum Alloy Stairs (`advanced_ae:quantum_alloy_stairs`) | missing | Slice 2 |
| Quantum Alloy Wall (`advanced_ae:quantum_alloy_wall`) | missing | Slice 2 |
| Quantum Alloy Slab (`advanced_ae:quantum_alloy_slab`) | missing | Slice 2 |
| Quantum Infusion fluid block (`advanced_ae:quantum_infusion_block`) | missing | Slice 2 |
| Advanced Pattern Provider (`advanced_ae:small_adv_pattern_provider`) | missing | Slice 3 |
| Advanced Extended Pattern Provider (`advanced_ae:adv_pattern_provider`) | missing | Slice 3 |
| Quantum Crafting Unit (`advanced_ae:quantum_unit`) | missing | Slice 4 |
| Quantum Computer Core (`advanced_ae:quantum_core`) | missing | Slice 4 |
| 128M Quantum Computer Storage (`advanced_ae:quantum_storage_128`) | missing | Slice 4 |
| 256M Quantum Computer Storage (`advanced_ae:quantum_storage_256`) | missing | Slice 4 |
| Quantum Data Entangler (`advanced_ae:data_entangler`) | missing | Slice 4 |
| Quantum Computer Accelerator (`advanced_ae:quantum_accelerator`) | missing | Slice 4 |
| Quantum Computer Multi-Threader (`advanced_ae:quantum_multi_threader`) | missing | Slice 4 |
| Quantum Computer Structural Glass (`advanced_ae:quantum_structure`) | missing | Slice 4 |
| Quantum Crafter (`advanced_ae:quantum_crafter`) | missing | No slice yet |

## Item

| Feature | Status | Notes |
|---|---|---|
| Quantum Infusion Bucket (`advanced_ae:quantum_infusion_bucket`) | missing | Slice 2 |
| Quantum Infused Dust (`advanced_ae:quantum_infused_dust`) | missing | Slice 2 |
| Quantum Alloy (`advanced_ae:quantum_alloy`) | missing | Slice 2 |
| Quantum Alloy Plate (`advanced_ae:quantum_alloy_plate`) | missing | Slice 2 (epic rarity) |
| Shattered Singularity (`advanced_ae:shattered_singularity`) | missing | Slice 2 |
| Inscriber Quantum Press (`advanced_ae:quantum_processor_press`) | missing | Slice 2 |
| Printed Quantum Circuit (`advanced_ae:printed_quantum_processor`) | missing | Slice 2 |
| Quantum Processor (`advanced_ae:quantum_processor`) | missing | Slice 2 |
| Quantum Storage Component (`advanced_ae:quantum_storage_component`) | missing | Slice 2 |
| Advanced Pattern Provider part (`advanced_ae:small_adv_pattern_provider_part`) | missing | Slice 3 (9 slots fits the cable-bus limit) |
| Advanced Extended Pattern Provider part (`advanced_ae:adv_pattern_provider_part`) | engine-blocked | 36 slots; D-1: cable-bus parts are capped at 9 slots (`docs/addon-api.md` §6) |
| Advanced Pattern Provider Upgrade (`advanced_ae:adv_pattern_provider_upgrade`) | missing | Slice 3 |
| Advanced Pattern Provider Capacity Upgrade (`advanced_ae:adv_pattern_provider_capacity_upgrade`) | missing | Slice 3 |
| Advanced Processing Pattern (`advanced_ae:adv_processing_pattern`) | missing | Slice 3 |
| Advanced Pattern Encoder (`advanced_ae:adv_pattern_encoder`) | missing | Slice 3 |
| Quantum Helmet (`advanced_ae:quantum_helmet`) | missing | Slice 5 |
| Quantum Chestplate (`advanced_ae:quantum_chestplate`) | missing | Slice 5 |
| Quantum Leggings (`advanced_ae:quantum_leggings`) | missing | Slice 5 |
| Quantum Boots (`advanced_ae:quantum_boots`) | missing | Slice 5 |
| Quantum Upgrade Base Card (`advanced_ae:quantum_upgrade_base`) | missing | Slice 5 |
| Walk Speed Card (`advanced_ae:walk_speed_card`) | missing | Slice 5 |
| Sprint Speed Card (`advanced_ae:sprint_speed_card`) | missing | Slice 5 |
| Step Assist Card (`advanced_ae:step_assist_card`) | missing | Slice 5 |
| Jump Height Card (`advanced_ae:jump_height_card`) | missing | Slice 5 |
| Lava Immunity Card (`advanced_ae:lava_immunity_card`) | missing | Slice 5 |
| Flight Card (`advanced_ae:flight_card`) | missing | Slice 5 |
| Water Breathing Card (`advanced_ae:water_breathing_card`) | missing | Slice 5 |
| Auto Feeding Card (`advanced_ae:auto_feeding_card`) | missing | Slice 5 |
| Auto Stock Card (`advanced_ae:auto_stock_card`) | missing | Slice 5 |
| Magnet Card (`advanced_ae:magnet_card`) | missing | Slice 5 |
| HP Buffer Card (`advanced_ae:hp_buffer_card`) | missing | Slice 5 |
| Evasion Card (`advanced_ae:evasion_card`) | missing | Slice 5 |
| Regeneration Card (`advanced_ae:regeneration_card`) | missing | Slice 5 |
| Strength Card (`advanced_ae:strength_card`) | missing | Slice 5 |
| Attack Speed Card (`advanced_ae:attack_speed_card`) | missing | Slice 5 |
| Luck Card (`advanced_ae:luck_card`) | missing | Slice 5 |
| Reach Card (`advanced_ae:reach_card`) | missing | Slice 5 |
| Swim Speed Card (`advanced_ae:swim_speed_card`) | missing | Slice 5 |
| Night Vision Card (`advanced_ae:night_vision_card`) | missing | Slice 5 |
| Flight Drift Card (`advanced_ae:flight_drift_card`) | missing | Slice 5 |
| ME Recharging Card (`advanced_ae:recharging_card`) | missing | Slice 5 |
| Portable Workbench Card (`advanced_ae:portable_workbench_card`) | missing | Slice 5 |
| Pick Craft Card (`advanced_ae:pick_craft_card`) | missing | Slice 5 |
| ME Stock Export Bus (`advanced_ae:stock_export_bus_part`) | missing | No slice yet |
| ME Import Export Bus (`advanced_ae:import_export_bus_part`) | missing | No slice yet |
| ME Advanced IO Bus (`advanced_ae:advanced_io_bus_part`) | missing | No slice yet |
| ME Throughput Monitor (`advanced_ae:throughput_monitor`) | missing | No slice yet |
| Throughput Monitor Configurator (`advanced_ae:throughput_monitor_configurator`) | missing | No slice yet |
| Quantum Crafter Terminal (`advanced_ae:quantum_crafter_terminal`) | missing | No slice yet |
| Wireless Quantum Crafter Terminal (`advanced_ae:wireless_quantum_crafter_terminal`) | engine-blocked | Registered upstream only with AE2WTLib, which Sunrise doesn't have |

## Fluid

| Feature | Status | Notes |
|---|---|---|
| Quantum Infusion source (`advanced_ae:quantum_infusion_source`) | missing | Slice 2 |
| Quantum Infusion flowing (`advanced_ae:quantum_infusion_flowing`) | missing | Slice 2 |

## Recipe type

| Feature | Status | Notes |
|---|---|---|
| `advanced_ae:reaction` recipe type and serializer (items with amounts, one fluid, energy, item or fluid output) | untested | Slice 1; items, fluid, energy and item output ran in game, but no slice 1 recipe has a fluid output |

## Reaction Chamber

| Feature | Status | Notes |
|---|---|---|
| 9 item input slots (3×3), 1 output slot, 64 per slot | Same | Slice 1; slot places checked, 64 in one slot in and 64 out, 32 + 32 over two slots does not match |
| Input fluid tank and output fluid tank, 16 000 mB each, fluids only | untested | Slice 1; both tanks and their gauges checked, the 16 000 mB limit and fluids-only rule not exercised |
| 4 upgrade slots taking up to 4 Speed Cards; 2/3/5/10/50 progress per tick of 200 | Same | Slice 1; 100, 67, 40, 20 and 4 ticks for 0 to 4 cards, one card a slot, other cards refused |
| Recipe energy spread over the run (`floor(energy / ceil(200 / speed))` AE a tick), ×AE2's power usage multiplier | untested | Slice 1; a craft drew its 20 000 AE from the grid at the default multiplier of 1, no other multiplier tried |
| 500 000 AE internal buffer filled through its FE face; draws from the buffer or the grid, whichever has more | untested | Slice 1; stored FE became AE at 2 per FE and the buffer paid for a craft (both set by command), nothing fed the FE face |
| Partial progress and the Insufficient Power alert when power runs short | Same | Slice 1; a short grid gave 16 of 50 steps, the alert drew, and the craft finished once power returned |
| Grid node on all six sides, no channel, no idle power | Same | Slice 1; an interface on each free face came online through it, no channel, idle draw unchanged |
| `working` blockstate and the animated rod model while it works | untested | Slice 1; the blockstate and the changed model checked, the rod's animation not |
| Auto-Export toggle (default on) pushing the output item and output fluid to adjacent blocks | Same | Slice 1; item into a chest and fluid into a sky stone tank, nothing moves with the toggle off |
| Directional output: choose which of the six relative sides auto-export may push to | deliberate difference | Slice 1; a panel inside the chamber's screen instead of a second screen (D-2). All six sides and clear checked in game |
| Menu `advanced_ae:reaction_chamber`: progress bar, two fluid tank gauges with tooltips, flush-fluid buttons, toolbar, upgrade panel | Same | Slice 1; progress bar, both gauges, flush and bucket clicks checked, tank tooltip seen in the screenshot |
| Input slots in the menu take only items some reaction recipe uses | Same | Slice 1; dirt stays on the cursor and is not shift-moved, printed silicon goes in |
| Filled or empty bucket used on the block fills the input tank or empties the output tank | Same | Slice 1; water bucket into the input tank, empty bucket takes lava from the output tank |
| Automation: items in to the input slots and out of the output slot, fluid in to the input tank and out of the output tank, from every side | untested | Slice 1; hopper in and out and an import bus taking output item and fluid checked, fluid insertion and the other faces not |
| In-world render of the input fluid and input items (`ReactionChamberTESR`), switchable with the client option `enableEffects` | untested | Slice 1; fluid and `enableEffects` work. Bug: inputs a hopper inserts are not drawn until something else resyncs the block (`reaction/block.rs`, `tick`) |
| Breaking it drops the block, its items and its cards; fluid is lost | Same | Slice 1; block, inputs, output and 4 cards dropped, no fluid |
| Settings, slots, tanks, cards and progress kept across save and reload | Same | Slice 1; unchanged over two restarts, then the craft resumed from its saved `processing_time` |
| Memory card copies the allowed output sides | engine-blocked | Sunrise's memory card handles only `ae2:` ids (`src/wrench.rs`, finding F-2 of `eae1`) |
| Wrench rotation and sneak-dismantle | engine-blocked | Same as above (F-2) |
| Recharging the internal buffer from AppliedFlux FE cells on the grid | engine-blocked | AppliedFlux is not ported to Sunrise |
| Recipe `reactionchamber`: condenser, vibration chamber, bucket, fluix dust, glowstone dust | Same | Slice 1; crafted by a crafter |

## Reaction recipes

| Feature | Status | Notes |
|---|---|---|
| `certuscharger`: 64 certus quartz crystal + 1000 mB water → 64 charged certus quartz crystal (1 300 000 AE) | Same | Slice 1; ran in game |
| `quartzcrystal`: 16 charged certus + 16 certus dust + 500 mB water → 64 certus quartz crystal | Same | Slice 1; ran in game |
| `fluixcrystals`: 16 charged certus + 16 redstone + 16 nether quartz + 500 mB water → 64 fluix crystal | Same | Slice 1; ran in game |
| `fluixcrystalfromdust`: 32 charged certus + 32 fluix dust + 500 mB water → 64 fluix crystal | Same | Slice 1; ran in game |
| `damagedbudding`, `chippedbudding`, `flawedbudding`: the budding quartz chain from quartz blocks | Same | Slice 1; all three ran in game |
| `singularity`: 64 matter balls + 100 mB lava → 1 singularity | Same | Slice 1; ran in game |
| `logic_`, `calculation_`, `engineering_processor_chamber`: 4 printed circuits + 4 printed silicon + 4 redstone dust + 100 mB water → 4 processors | Same | Slice 1; all three ran in game |
| `shatteredsingularity`: singularity + ender dust + sky dust + 100 mB lava → 2 shattered singularity | missing | Slice 2 (its output is a slice 2 item) |
| `quantum_infusion`: quantum infused dust + 4000 mB water → 1000 mB Quantum Infusion (fluid output) | missing | Slice 2 |
| `quantum_alloy`, `quantum_alloy_plate`, `quantum_processor_chamber` | missing | Slice 2 |
| `energy_processor_chamber`, `chargedredstone`, `redstonecrystal` (AppliedFlux) | engine-blocked | Conditional on AppliedFlux, which Sunrise doesn't have |
| `accumulation_processor_chamber`, `skysteel` (MEGA Cells) | engine-blocked | Conditional on MEGA Cells, which Sunrise doesn't have |

## Other recipes

| Feature | Status | Notes |
|---|---|---|
| Inscriber recipes: quantum press (two), printed quantum circuit, quantum processor, quantum infused dust | missing | Slice 2 (`ae2:inscriber` type) |
| Quantum alloy block, stairs, wall, slab (crafting and stonecutting) and alloy from block | missing | Slice 2 |
| Quantum storage component | missing | Slice 2 |
| Pattern provider recipes (`smalladvpatpro`, `smalladvpatpro2`, `smalladvpatpropart`, `advpatpro2`, `advpatpropart`), upgrades, encoder | missing | Slice 3 |
| `eaeadvpatpro` (ExtendedAE) and `quantum_processor_print_eae` (ExtendedAE circuit cutter) | missing | Slice 3 / 2; ExtendedAE is ported in this fork, so these can ship once `extendedae:circuit_cutter` exists |
| Quantum computer recipes | missing | Slice 4 |
| Quantum armor, base card and 23 upgrade card recipes; armor reset recipes | missing | Slice 5 |
| `quantum_infused_dust_crushed` (Mekanism crushing) | engine-blocked | Mekanism is not ported here (workstream decision) |
| Quantum crafter, terminals, buses, throughput monitor recipes | missing | No slice yet |

## Pattern Provider and Encoder

| Feature | Status | Notes |
|---|---|---|
| Advanced Pattern Provider: 9 slots, directional pushes per input | missing | Slice 3 (`hosts::register_pattern_extension`) |
| Advanced Extended Pattern Provider block: 36 slots | missing | Slice 3 |
| Advanced Pattern Encoder: assigns an input face per ingredient | missing | Slice 3 |
| Provider upgrades turn an AE2/ExtendedAE provider in place | missing | Slice 3 |

## Quantum Computer

| Feature | Status | Notes |
|---|---|---|
| Multiblock forms from the quantum blocks around one core; shows as a crafting CPU | missing | Slice 4 |
| Several crafting jobs at once (multi-threaders, data entanglers) | engine-blocked | D-2: Sunrise's CPU runs one job (`docs/addon-api.md` §6) |
| Config: max size, accelerator threads, multi-threader and entangler limits and multipliers | missing | Slice 4 |

## Quantum Armor

| Feature | Status | Notes |
|---|---|---|
| Four powered, grid-linked armor pieces with upgrade slots and their config screens | missing | Slice 5 |
| Upgrade effects (movement, flight, magnet, auto feed and stock, combat, regeneration, recharging) and hotkeys | missing | Slice 5 |
| Curios slot for the pattern encoder and armor integration | missing | Slice 5; Curios is not on Sunrise |

## Integration

| Feature | Status | Notes |
|---|---|---|
| Ids under the `advanced_ae` namespace, paths as upstream's | deliberate difference | Matches upstream's own mod id; listed so the namespace is checked as ported (`sunrise-mod.toml` `namespaces`) |
| Creative tab "Advanced AE" | deliberate difference | Upstream's icon is the Advanced Extended Pattern Provider; until slice 3 the tab's icon is the Reaction Chamber |
| Menu screens drawn from AE2's helpers instead of AE2's JSON screen styles (`assets/ae2/screens/*.json`) | deliberate difference | Sunrise has no screen-style loader; positions are upstream's |
| Recipe viewer category "Reaction Chamber" (EMI and JEI) | missing | Needs a recipe viewer seam for addon recipe types |
| Jade tooltip for the Reaction Chamber and providers | missing | Needs a Jade seam for addon blocks |
| GuideME pages (`aae_intro/*`) | missing | No slice yet |
| Translations other than `en_us` | missing | Upstream ships 17 more languages |
