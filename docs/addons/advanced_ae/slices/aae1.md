# AdvancedAE — Slice 1 Spec (`aae1`)

This spec covers Slice 1 of the port of pedroksl's **AdvancedAE** (`forge/1.20.1` @ `3137d63403`, version
`1.3.6-1.20.1`, AE2 15.4.9, LGPL-3.0). Slice 1 adds the **Reaction Chamber** (`advanced_ae:reaction_chamber`), its
`advanced_ae:reaction` recipe type and the 11 reaction recipes that need nothing from later slices.

Plan node `aae1-spec`. Base: `int/aae1` @ `0c44c02` (the scaffold). The full catalogue is `../PARITY.md`.

## 0. Verified upstream facts and corrections

These were checked against the upstream source at `3137d63403`: `common/entities/ReactionChamberEntity.java`,
`common/blocks/ReactionChamberBlock.java`, `gui/ReactionChamberMenu.java`, `client/gui/ReactionChamberScreen.java`,
`client/renderer/ReactionChamberTESR.java`, `recipes/ReactionChamber*.java`, `AdvancedAE.java` (`initUpgrades`),
`assets/ae2/screens/reaction_chamber.json`, the generated `data/advanced_ae/**`, and AE2AddonLib 1.0.4
(`IngredientStack`, `FluidTankSlot`, `OutputDirectionMenu`, `AddonActionButton`), which upstream embeds with jarJar.

| Fact | Upstream | Sunrise |
|---|---|---|
| Block | `advanced_ae:reaction_chamber`, `AEBaseEntityBlock`, `metalProps().noOcclusion()`, `OrientationStrategies.horizontalFacing()`, blockstate `working` | Same id. Sunrise block JSON with `facing` (north, south, west, east) and `working` |
| Block entity | `ReactionChamberEntity extends AENetworkPowerBlockEntity`, `IGridTickable`, `IUpgradeableObject`, `IConfigurableObject`, `IDirectionalOutputHost` | An addon-owned block entity (as ME Requester's), reporting a `DeviceNode` |
| Grid node | `setIdlePowerUsage(0)`, no `setFlags`, connectable on all 6 sides, cable type `COVERED` | `DeviceNode::new(0b11_1111, 0.0).without_channel()`. Sunrise's own inscriber is also `NodeKind::passive(0.0)` (`src/net.rs:298`) |
| Item inputs | **9** slots (`MAX_INPUT_SLOTS = 9`), 64 each, menu grid `BREAK_AFTER_3COLS` at (42, 24) | **9**, not the 3 in the brief: container slots 0..9 |
| Item output | 1 slot, at (118, 43) | Container slot 9 |
| Upgrade cards | `UpgradeInventories.forMachine(REACTION_CHAMBER, 4)`; `Upgrades.add(SPEED_CARD, REACTION_CHAMBER, 4)` | Container slots 10..14, `ae2:speed_card` only, 1 a slot |
| Fluid tanks | One `GenericStackInv` of 2 slots, fluids only, 16 000 mB each. **Slot 0 is the output, slot 1 the input**: insert only into 1, extract only from 0 | `ModFluidTanks` with the same indices: tank 0 output, tank 1 input |
| Internal power | `setInternalMaxPower(500000)` AE, filled only through its FE face | 500 000 AE in the entity's NBT, fed from a `ModEnergyBuffer` (FE) each tick at AE2's FE ratio |
| Speed | `MAX_PROCESSING_STEPS = 200`; steps a tick by cards `[2, 3, 5, 10, 50]` | Same table (the inscriber's `speed_factor`, `src/inscriber.rs:39`) |
| Power per tick | `floor(energy / ceil(200 / speed) × min(1, (200 − progress) / speed))`, `PowerMultiplier.CONFIG` | Same, × AE2's power usage multiplier (seam, §2) |
| Auto-export | Setting `AUTO_EXPORT`, default **YES**; `allowedOutputs` (relative sides) default **empty** | Same defaults: nothing is exported until a side is allowed |
| Menu | `advanced_ae:reaction_chamber` (`AAEMenus`) | `advanced_ae:reaction_chamber`, Sunrise menu JSON |
| Recipe type | `advanced_ae:reaction`, serializer of the same id | `r.register_recipe_type` + `r.register_raw_recipe_serializer`, as AE2's machines (`src/lib.rs:424-427`) |
| Crafting recipe | `reactionchamber`: `EME`/`FVF`/`GBG`; E and F `ae2:fluix_dust`, M `ae2:condenser`, V `ae2:vibration_chamber`, G `minecraft:glowstone_dust`, B `minecraft:bucket` | Same, in Sunrise's string-ingredient form |
| Loot | `createSingleItemTable` with `survives_explosion` | Same, in `data/merequester/loot_table/blocks/requester.json`'s format |
| Tags | `minecraft:mineable/pickaxe` only (not `needs_iron_tool`) | Pickaxe, plus AE2-Sunrise's 17 `ae2:cable_connects_*` block tags |
| Creative tab | "Advanced AE" (`gui.advanced_ae.ModName`), icon the Advanced Extended Pattern Provider | "Advanced AE", icon the Reaction Chamber until slice 3 |

Notes on the brief:

- **Slot count.** The brief says 3 item inputs; upstream has 9. This spec uses 9.
- **Directional output and AE2AddonLib.** The output-direction screen, fluid tank widget and flush button come from
  AE2AddonLib, whose `LICENSE` file is the GPL-3.0 text although its `gradle.properties` says LGPL-3.0. No AddonLib
  asset is copied (D-3). AdvancedAE's own `assets/advanced_ae/textures/guis/states.png` (LGPL-3.0) already holds the
  `DIRECTION_OUTPUT` (32, 0) and `CLEAR_SMALL` (0, 16) icons the screen needs (`client/gui/widgets/AAEIcon.java`).
- **Upstream `main`** has moved to Minecraft 26.1.2 and renamed the type `advanced_ae:react`. This slice keeps the
  1.20.1 id `advanced_ae:reaction` (D-1).

## 1. Hard rules (all lanes)

1. **Path boundary.** Code under `src/addons/advanced_ae/**` reaches `crate::` only as `crate::api::…` or
   `crate::addons::…`; write the full path (`src/addons/mod.rs`, `addons_reach_ae2_only_through_api`). Everything
   else comes from `mod_api`.
2. **Ownership.** Lanes never edit `src/addons/advanced_ae/mod.rs` (only `aae1-seam` adds one line and
   `aae1-integrate` the rest) or `src/api/**` (only `aae1-seam`).
3. **No fallbacks.** Registration errors panic at load (`panic!("advanced_ae: …: {e}")`). A missing mod_api
   capability is a question to the parent, never a degraded path.
4. **Licence.** Upstream code and assets are LGPL-3.0 (pedroksl; base models and textures by Jm3), recorded in
   `NOTICE` and `LICENSES/AdvancedAE-LGPL-3.0.md`. Copied assets keep upstream's pixels. Nothing from AE2AddonLib is
   copied.
5. **Saved data.** The block entity keeps its own keys (§4.2). Nothing is written into AE2's stores.

## 2. Lane `aae1-seam` (lands on `int/aae1` first; the 4 lanes branch after it)

A seam is needed: the chamber must convert FE to AE at AE2's ratio, apply AE2's power usage multiplier, and keep 10
ticks of the grid's idle draw back when power runs short (`(powerReq − 10 × eg.getIdlePowerUsage())`,
`ReactionChamberEntity.java:391`). None of these is reachable through `crate::api` today; hard-coding them would be a
silent fallback when a player changes AE2's config.

**Owns:** `src/api/storage.rs`, `src/api/mod.rs` (the version line only), `src/net.rs` (one accessor),
`docs/addon-api.md` (§10), `src/addons/advanced_ae/wire.rs` (new), `src/addons/advanced_ae/mod.rs` (one line).

### 2.1 API additions (API 1.2)

In `src/api/storage.rs`, after `inject_energy` (`:103-111`):

```rust
/// AE per FE (AEConfig `PowerRatios`): what one FE that a block's FE face took is worth in AE.
pub fn ae_per_fe() -> f64 { crate::net::ae_per_fe() }

/// AEConfig `PowerRatios.UsageMultiplier` (PowerMultiplier.CONFIG): every AE a machine asks for is multiplied by it.
pub fn power_usage_multiplier() -> f64 { crate::config::config().power_usage_multiplier }

/// IEnergyService.getIdlePowerUsage: the AE a tick the grid of `pos` draws idle, its other levels' parts included,
/// as of the last rebuild. None off a grid.
pub fn idle_power(host: &dyn Host, pos: Pos) -> Option<f64> { crate::net::grid_idle(host.dimension(), pos) }
```

- `src/net.rs`: add `pub(crate) fn grid_idle(dim: &'static str, pos: Pos) -> Option<f64>`. It returns the sum of
  the members' `idle` (with the power usage multiplier) that the power pass already computes at `src/net.rs:1461`.
  Store it per grid root next to the grid's power, the same way `grid_power` (`:689`) reads its numbers.
- `src/api/mod.rs:199`: `API_VERSION` becomes `(1, 2)`.
- `docs/addon-api.md`: add **§10 Amendment aae1 (API 1.2)** listing the three functions and their Java mirrors
  (`AEConfig.getPowerRatios`, `PowerMultiplier.CONFIG`, `IEnergyService.getIdlePowerUsage`).

**Tests:** `ae_per_fe() == 2.0` and `power_usage_multiplier() == 1.0` with the default config. `idle_power` is None
off a grid. A test grid with two passive nodes of idle 1.0 and 2.0 gives `Some(3.0)`.

### 2.2 The slice's wire: `src/addons/advanced_ae/wire.rs`

The ids every lane shares. `mod.rs` gets `pub(crate) mod wire;` (the seam lane's one line there).

```rust
pub(crate) const REACTION_CHAMBER_MENU: &str = "advanced_ae:reaction_chamber";
pub(crate) const REACTION: &str = "advanced_ae:reaction";           // recipe type and serializer
pub(crate) const NET_RC: &str = "advanced_ae:reaction_chamber";     // server→client payload (fluid ids)

// Container slots.
pub(crate) const INPUTS: std::ops::Range<usize> = 0..9;
pub(crate) const OUTPUT: usize = 9;
pub(crate) const CARDS: std::ops::Range<usize> = 10..14;
pub(crate) const SLOTS: usize = 14;
// Fluid tanks (upstream's GenericStackInv indices).
pub(crate) const TANK_OUT: usize = 0;
pub(crate) const TANK_IN: usize = 1;
pub(crate) const TANK_MB: i32 = 16_000;
pub(crate) const MAX_STEPS: i32 = 200;

// Menu data slots.
pub(crate) const D_PROGRESS: usize = 0;   // 0..=200
pub(crate) const D_MAX: usize = 1;        // 200
pub(crate) const D_FLAGS: usize = 2;      // bit 0 auto-export, bit 1 insufficient power, bit 2 working
pub(crate) const D_IN_MB: usize = 3;
pub(crate) const D_OUT_MB: usize = 4;
pub(crate) const D_SIDES: usize = 5;      // allowed outputs, bit i for RELATIVE[i]
pub(crate) const DATA_SLOTS: usize = 6;

// Menu buttons (MenuButtonEvent ids).
pub(crate) const BTN_FLUSH_IN: i32 = 1;
pub(crate) const BTN_FLUSH_OUT: i32 = 2;
pub(crate) const BTN_AUTO_EXPORT: i32 = 3;
pub(crate) const BTN_TANK_IN: i32 = 4;    // a click on the input tank with the carried item
pub(crate) const BTN_TANK_OUT: i32 = 5;   // a click on the output tank with the carried item
pub(crate) const BTN_CLEAR_SIDES: i32 = 6;
pub(crate) const BTN_SIDE: i32 = 16;      // BTN_SIDE + i toggles RELATIVE[i]

/// AE2's RelativeSide, in its declaration order (EnumSet order, which auto-export walks).
pub(crate) const RELATIVE: [&str; 6] = ["FRONT", "BACK", "TOP", "BOTTOM", "LEFT", "RIGHT"];

/// The tanks' fluid ids for the open screen: `"<in id or ->\n<out id or ->"`.
pub(crate) fn encode_tanks(input: Option<&str>, output: Option<&str>) -> String;
pub(crate) fn decode_tanks(s: &str) -> Option<(Option<String>, Option<String>)>;
/// Sends `encode_tanks` to `player` on `NET_RC`.
pub(crate) fn send_tanks(host: &mut dyn mod_api::ServerHost, player: u128, input: Option<&str>, output: Option<&str>);
```

**Tests:** `decode_tanks(encode_tanks(..))` round-trips Some/None for both tanks. The ranges are disjoint and cover
`0..SLOTS`. `BTN_SIDE + 5 < 32`.

## 3. Cross-lane Rust contract

`aae1-integrate` adds `pub(crate) mod recipes; pub(crate) mod reaction; pub(crate) mod ui;`. Each module exposes
exactly the items below. Lanes read only `wire` and the items named here.

```rust
// crate::addons::advanced_ae::recipes   (src/addons/advanced_ae/recipes/mod.rs)
pub(crate) struct ItemInput { pub(crate) ids: std::collections::HashSet<String>, pub(crate) amount: u32 }
pub(crate) struct FluidInput { pub(crate) fluid: String, pub(crate) amount: i32 }
pub(crate) enum Output { Item { id: String, count: u32 }, Fluid { id: String, amount: i32 } }
pub(crate) struct Reaction { pub(crate) id: String, pub(crate) inputs: Vec<ItemInput>, pub(crate) fluid: FluidInput,
                             pub(crate) output: Output, pub(crate) energy: i64 }
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
pub(crate) fn all(host: &dyn mod_api::Host) -> std::sync::Arc<Vec<Reaction>>;
pub(crate) fn find<'a>(all: &'a [Reaction], items: &[Option<(&str, u32)>], fluid: Option<(&str, i32)>) -> Option<&'a Reaction>;
pub(crate) fn consume(r: &Reaction, items: &mut [Option<(String, u32)>], fluid: &mut Option<(String, i32)>);
pub(crate) fn is_ingredient(all: &[Reaction], item: &str) -> bool;
pub(crate) fn forget_all();

// crate::addons::advanced_ae::reaction  (src/addons/advanced_ae/reaction/mod.rs)
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
pub(crate) fn forget_all();

// crate::addons::advanced_ae::ui        (src/addons/advanced_ae/ui/mod.rs)
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
pub(crate) fn client_forget();
```

`reaction` calls `recipes::{all, find, consume, is_ingredient}`; `ui` calls `recipes::{all, is_ingredient}` only for
the slot rule's client view. Neither calls the other: they meet only through `wire`'s ids, the menu's data slots and
the `NET_RC` payload.

## 4. Lanes (run in parallel after `aae1-seam`)

### 4.1 `aae1-recipes`: `src/addons/advanced_ae/recipes/**`

**Registration:** `r.register_recipe_type(REACTION)` and `r.register_raw_recipe_serializer(REACTION, REACTION)`.

**Format** (upstream 1.20.1's, D-1):

```json
{ "type": "advanced_ae:reaction", "energy": 20000,
  "fluid": { "fluidStack": { "Amount": 100, "FluidName": "minecraft:water" } },
  "input_items": [ { "amount": 4, "ingredient": "ae2:printed_logic_processor" },
                   { "amount": 4, "ingredient": "#c:dusts/redstone" } ],
  "output": { "#": 4, "#c": "ae2:i", "id": "ae2:logic_processor" } }
```

- `ingredient` accepts a string (`"ns:id"` or `"#ns:tag"`), `{"item": …}`, `{"tag": …}` and an array of those. Items
  resolve through `host.recipe_ingredient(json)` (mod_api), as AE2's `world::ingredient_ids` does
  (`src/world.rs:155-170`). The addon cannot call that helper, so it reimplements those 15 lines.
- `output."#c"` is `"ae2:i"` (item) or `"ae2:f"` (fluid, mB). `"#"` is the amount.
- Every field is required. A file with a bad field is skipped with a `warn!` naming its id; the other recipes load.
- `all()` caches the parsed list for 10 seconds, as `inscriber::recipes` does (`src/inscriber.rs:79-93`). It keeps no
  empty list for a client.
- Recipes are sorted by id. Upstream walks the recipe manager's map, whose order is unspecified. Sorting makes the
  first match stable.

**Matching** (`ReactionChamberRecipes.findRecipe`): a recipe matches when, for each item input, **one** non-empty slot
holds a matching item with `count >= amount` (amounts are not summed across slots), and the input tank holds the
recipe's fluid with `amount >= fluid.amount`. The first match wins. `find` takes the 9 slots as `(id, count)`.

**Consuming** (`ReactionChamberEntity.java:432-448`): for each item input in order, walk slots 0..9 and take from
every matching slot until `amount` is used up; empty slots become `None`. Then take `fluid.amount` from the input
tank; an empty tank becomes `None`.

**Unit tests:** parse each of the 11 slice-1 files (inlined as strings). A tag ingredient resolves through a stub
host. 64 certus quartz split 32 + 32 over two slots does **not** match `certuscharger`, but 64 in one slot does.
`consume` takes 6 of a needed 6 from slots holding 4 and 4, leaving 2. A fluid output parses as `Output::Fluid` (the
slice-2 `quantum_infusion` file, inlined). A missing `energy` skips the file.

### 4.2 `aae1-machine`: `src/addons/advanced_ae/reaction/**`

**Registration** (the shape is ME Requester's `block/mod.rs:36-43`, plus storage):

```rust
let ty = r.block_entity_type(REACTION_CHAMBER_BLOCK).blocks(&[REACTION_CHAMBER_BLOCK]).ticker_when(|_, _, _| true).build();
r.block_entity_part(&ty, Chamber);                        // BlockPart + BlockEntityPart
let key = r.block_key(REACTION_CHAMBER_BLOCK);
r.block_container(&key, ModContainer { slots: SLOTS, faces: from_fn(|_| (0..=OUTPUT).collect()),
    inputs: INPUTS.collect(), outputs: vec![OUTPUT], insert_rules: vec![], menu: Some(REACTION_CHAMBER_MENU.into()) });
r.block_fluids(&key, /* tanks [TANK_MB; 2], faces all [0, 1], inputs [TANK_IN], outputs [TANK_OUT] */);
r.block_energy(&key, ModEnergyBuffer { capacity: FE_BUFFER, max_insert: FE_BUFFER, max_extract: 0,
    insert_faces: [true; 6], extract_faces: [false; 6] });
r.menu_part(REACTION_CHAMBER_MENU, ChamberMenu);         // server side: slot rules, buttons
api::menu::register_server_tick(sync_viewers);           // data slots and NET_RC for open screens
```

`FE_BUFFER = 250_000` (500 000 AE at AE2's default 2 AE/FE). The ratio itself is always read live from
`api::storage::ae_per_fe()`.

**Saved state** (the entity's NBT, beside mod_api's `items`, `fluids` and `energy`):
`internal_power` (double, AE, ≤ 500 000), `processing_time` (int), `auto_export` (byte, default 1), `outputs` (list
of `RELATIVE` names, default empty), `working` (byte), `show_warning` (byte, not saved across a reload).

**Tick** (`block_entity_tick`, server, every tick):

1. Report `DeviceNode::new(0b11_1111, 0.0).without_channel()` (`api::device::report_device_node`).
2. Move FE into `internal_power`, as far as it has room, at `ae_per_fe()` (the inscriber's `fe_into_buffer`,
   `src/inscriber.rs:208-221`).
3. Do nothing more while `api::device::device_status` is None. Upstream's work runs from the grid's tick manager, so
   an unconnected chamber never ticks.
4. Find the task: `recipes::find` over the slots and the input tank. With no task: `processing_time = 0`, and
   `working` stays as it was until the dirty-check below clears it. On any slot or tank change, re-find; if none,
   set `processing_time = 0` and `working = false`.
5. The task fits when the output slot takes the whole item result, or the output tank is empty or holds the same fluid
   with room for the whole fluid result. If it fits:
   - Set `working = true`.
   - Compute `speed = [2, 3, 5, 10, 50][speed cards]`, `req = ceil(200 / speed)`,
     `ratio = min(1, (200 − progress) / speed)` and `cost = floor(energy / req × ratio)`.
   - Every amount below is in "config units". The AE actually drawn is the amount × `power_usage_multiplier()`, and
     what came back is divided by it (PowerMultiplier.CONFIG).
   - Let `own = min(cost, internal)` and `grid = extract_energy(…, cost, Simulate)`. The source is whichever is
     larger; ties go to `own`.
   - If `source ≥ cost − 0.01`: extract `cost`, `progress += speed`, `show_warning = false`.
   - Else if `source > 0`: `pr = own / cost` for the buffer, or `(grid − 10 × idle_power) / cost` for the grid, and
     `factor = floor(pr × speed)`. If `factor > 1`, extract `cost × factor / speed` and
     `progress += floor(extracted / cost × speed)`. Either way `show_warning = true`.
6. When `progress ≥ 200`:
   - Set `progress = 0`.
   - If the result still fits, add it to the output slot or the output tank and call `recipes::consume`.
   - Then set `working = false`. The block flickers off for one tick between crafts, as upstream's does.
7. Auto-export (`pushOutResult`), when `auto_export` is on and the output slot or output tank is not empty:
   - Walk the allowed sides in `RELATIVE` order. Map each to a world direction from `facing` with AE2 15.4's
     horizontal `BlockOrientation`, and pin all 4 × 6 mappings in a unit test.
   - On each side, insert up to 64 of the output item through the neighbour's `ITEMS` capability, then all of the
     output tank through `FLUIDS`. Each move is one `host.transaction`, as `inscriber::export_pending` does
     (`src/inscriber.rs:326-370`).
   - Stop after the first side that took anything.
8. Set the `working` block property when it changed (flags 3), as the requester sets `active`. Mark the entity
   changed when anything saved changed.

**Block behaviour:**

- `state_for_placement`: `facing` is the player's horizontal facing, opposite (horizontalFacing).
- `use_item_on` with `minecraft:bucket` and ≥ 1000 mB in the output tank: take 1000 mB and give the filled bucket.
  With a filled bucket whose 1000 mB fit the input tank: fill it and give the empty bucket back. Play the fill or
  empty sound. Otherwise (and in `use_without_item`, when not sneaking) open the menu with `ModMenuOpen` at the
  position, as ME Requester's `ui::open_menu` does (`src/addons/merequester/ui/mod.rs:234-269`).
- Breaking it drops the block (loot table), the 10 item slots and the 4 cards. Tank fluid is lost: upstream's
  `AEFluidKey.addDrops` drops nothing.

**Menu server side (`ChamberMenu: MenuPart`):**

- `menu_slot_rules`:
  - Slots 0..9 take an item only if `recipes::is_ingredient` says so (`isValidForSlot`).
  - Slot 9 takes nothing.
  - Slots 10..14 take only `ae2:speed_card`, at most 1 each.
- `menu_button` (check `api::menu::rate_ok`):
  - `BTN_FLUSH_IN` / `BTN_FLUSH_OUT` empty a tank.
  - `BTN_AUTO_EXPORT` toggles the setting.
  - `BTN_SIDE + i` toggles `RELATIVE[i]`; `BTN_CLEAR_SIDES` empties the set.
  - `BTN_TANK_IN` / `BTN_TANK_OUT` do the bucket exchange above with the carried stack. The input tank only takes
    fluid in; either tank gives fluid out (`canInsertInto(1)`, `canExtractFromTank(any)`).
- Data slots: `D_PROGRESS`, `D_MAX = 200`, `D_FLAGS`, `D_IN_MB`, `D_OUT_MB`, `D_SIDES`. On open, and whenever a tank's
  fluid id changes, `wire::send_tanks` goes to every viewer.

**Automation** comes from `block_container` and `block_fluids` above: items go into 0..9 and come out of 9 from any
side, and fluid goes into tank 1 and comes out of tank 0. Hoppers may insert any item into the inputs; only the menu
filters (`AppEngInternalInventory` has no filter, `FilteredInternalInventory(INSERT_ONLY)`).

**In-world render** (`block_entity_submit`, client):

- Draw the input tank's fluid as upstream's `QUADS` box, turned by `facing`, using the fluid's still sprite and
  tint. Then draw each non-empty input slot's item at upstream's positions and scale (0.4), from the slots and tank
  sent in `block_entity_update_tag`.
- Skip all of it when the client option `enableEffects` (section `reaction chamber`, default true) is off. The
  option is read from `config/advanced_ae-client.toml` if Sunrise's config hook is reachable from the addon; if it
  is not, ask the parent (no hard-coded "always on").

**Unit tests:**
- The speed table.
- `cost` for each of 0..4 cards at `energy = 20000` (200, 298, 500, 1000, 5000 AE a tick at progress 0: `req` is 100, 67, 40, 20, 4) and at
  `progress = 199`.
- The partial-power branch (buffer 50, cost 100, speed 2 ⇒ factor 1 ⇒ no progress, warning set).
- The `RELATIVE` → world mapping.
- NBT round trip of every saved key.
- Auto-export stops after the first side that took items.

### 4.3 `aae1-ui`: `src/addons/advanced_ae/ui/**`

The client screen for `REACTION_CHAMBER_MENU`, built from `mod_api::MenuScreenLayout` as `extendedae`'s interface
screen is (`src/addons/extendedae/interface/screen.rs:72-82`), with `crate::api::menu` helpers.

**Layout** (upstream `reaction_chamber.json`, 176×180):

- Background: `advanced_ae:gui/reaction_chamber`, src `[0, 0, 176, 180]`.
- Inputs `i` in 0..9: `[42 + 18·(i % 3), 24 + 18·(i / 3)]`. Output: `[118, 43]`.
- Cards 10..14: `[186, 8 + 18·k]`, the inscriber's `card_slot` (`src/machines.rs:361`), drawn on
  `menu::side_panel(d, o, 176, 4)` with AE2's empty-card icon.
- Player inventory at `inventory_x = 8`, `inventory_y = 98`.
- Title `gui.advanced_ae.ReactionChamber` at (10, 5); `container.inventory` at (8, 87). Use `menu::translate`.

**Widgets:**

| Widget | Where | Source | Behaviour |
|---|---|---|---|
| Progress bar | (140, 42), 6×18 | background src `[176, 0, 6, 18]` | Fills upward by `D_PROGRESS / D_MAX`; tooltip `"N%"` |
| Power alert | (117, 68), 18×18 | src `[182, 0, 18, 18]` | Shown when `D_FLAGS` bit 1 is set; tooltip `gui.tooltips.advanced_ae.InsufficientPower` (red) then `…InsufficientPowerDetails` |
| Input tank | (9, 21), 16×58 | the fluid from `NET_RC`, amount `D_IN_MB` | Filled from the bottom to `58 × mB / 16000`, tiled with `d.with_scissor` + `d.fluid(id, …, 16)`. Tooltip: the fluid's name and `gui.tooltips.ae2addonlib.TankAmount` (`"%s / %s B"`, amount / 1000 with up to 3 decimals, capacity 16), or `…TankEmpty`. A click sends `BTN_TANK_IN` |
| Output tank | (151, 21), 16×58 | `D_OUT_MB` | As above; a click sends `BTN_TANK_OUT` |
| Flush input | (28, 72), 8×8 | `advanced_ae:gui/states` `[0, 16, 16, 16]` drawn at half size, no background | `BTN_FLUSH_IN`; tooltip `…ClearButton` + `…ClearFluidButtonHint` |
| Flush output | (140, 72), 8×8 | the same | `BTN_FLUSH_OUT` |
| Auto-export toggle | left toolbar 0, `[-20, 8]` | AE2's `AUTO_EXPORT` icons, as the inscriber's toolbar draws them (`src/inscriber.rs:466-470`) | `BTN_AUTO_EXPORT` (right-click as well) |
| Directional output | left toolbar 1, `[-20, 28]`, only while auto-export is on | `advanced_ae:gui/states` `[32, 0, 16, 16]` | Opens the overlay below; tooltip `…DirectionalOutput` / `…DirectionalOutputHint` |

**Directional-output overlay** (D-2) is a client-side panel over the screen's centre, 79×78:

- The chamber's item at the centre, with six side buttons around it: front, back, top, bottom, left and right, laid
  out as upstream's `OutputDirectionScreen`.
- Each button is lit when `D_SIDES` has its bit and sends `BTN_SIDE + i`.
- A clear button sends `BTN_CLEAR_SIDES`, and a back button closes the panel.
- Frames are AE2's `state_button`, the panel is `d.gui_nine_slice`, and nothing comes from AddonLib.

**Payload:** register `NET_RC` with `crate::api::menu::PROTOCOL` as play-to-client (ME Requester's pattern,
`ui/terminal.rs:825-827`). The client handler stores the decoded fluid ids for the open screen; `client_forget`
clears them.

**Unit tests:**
- The layout has 14 slots; input 8 is at (78, 60), the output at (118, 43), and card 3 at (186, 62).
- No two slot rects overlap.
- Tank fill height for 0, 8000 and 16000 mB (0, 29, 58).
- The tooltip amount text for 100 mB (`"0.1 / 16 B"`).
- `decode_tanks` feeds the screen state.

### 4.4 `aae1-content`: `assets/advanced_ae/**`, `data/advanced_ae/**`

**Sunrise definitions:**

| File | Content |
|---|---|
| `data/advanced_ae/sunrise/block/reaction_chamber.json` | `minecraft:beacon` template, `hardness` 2.2, `explosion_resistance` 11.0, `sounds` `minecraft:iron_block`, `light` 0 (AE2's `metalProps`, as `data/merequester/sunrise/block/requester.json`); `state_properties`: `facing` enum north/south/west/east, `working` boolean; default `facing=north, working=false` |
| `data/advanced_ae/sunrise/menu/reaction_chamber.json` | `{"slots": 14, "data_slots": 6, "results": [9]}` (as `data/ae2/sunrise/menu/inscriber.json`) |
| `data/advanced_ae/sunrise/creative_tab/main.json` | `{"title": "Advanced AE", "icon": "advanced_ae:reaction_chamber", "items": ["advanced_ae:reaction_chamber"]}` |

**Blockstate and models:**

| File | Content |
|---|---|
| `assets/advanced_ae/blockstates/reaction_chamber.json` | 8 variants `facing=<f>,working=<w>`: `working=false` → `advanced_ae:block/reaction_chamber`, `true` → `…/reaction_chamber_on`; `y` 0 / 90 / 180 / 270 for north / east / south / west (as `assets/merequester/blockstates/requester.json`) |
| `assets/advanced_ae/models/block/reaction_chamber.json`, `reaction_chamber_on.json` | Upstream verbatim (37 elements each, `render_type` `cutout`). Replace each `#missing` face with an omitted face |
| `assets/advanced_ae/models/item/reaction_chamber.json` | Upstream verbatim (`parent` `advanced_ae:block/reaction_chamber`) |
| `assets/advanced_ae/items/reaction_chamber.json` | `{"model": {"type": "minecraft:model", "model": "advanced_ae:item/reaction_chamber"}}` |

**Textures** (byte for byte):

| Upstream | Sunrise |
|---|---|
| `assets/advanced_ae/textures/block/reaction_chamber_{bottom,top,sides,details,rod}.png` and `reaction_chamber_rod.png.mcmeta` (16×112, 7 frames, `frametime` 2, `interpolate`) | `assets/advanced_ae/textures/block/` (same names) |
| `assets/ae2/textures/guis/reaction_chamber.png` (256×256) | `assets/advanced_ae/textures/gui/reaction_chamber.png` |
| `assets/advanced_ae/textures/guis/states.png` (256×256) | `assets/advanced_ae/textures/gui/states.png` |

**Recipes:**

- `data/advanced_ae/recipe/reactionchamber.json`: `minecraft:crafting_shaped`, category `misc`, pattern
  `EME`/`FVF`/`GBG`. The key is E and F `ae2:fluix_dust`, M `ae2:condenser`, V `ae2:vibration_chamber`,
  G `minecraft:glowstone_dust` and B `minecraft:bucket`. The result is `{"id": "advanced_ae:reaction_chamber"}` and
  `show_notification` is true.
- `data/advanced_ae/recipe/<name>.json`: the 11 slice-1 reaction recipes below. Each keeps upstream's file name and
  numbers, in the §4.1 format. `forge:` tags become the tags this repo already defines: `forge:dusts/redstone` →
  `#c:dusts/redstone`, and `forge:dusts/certus_quartz` → `#c:certus_quartz_dusts` (`data/c/tags/item/`, which holds
  `ae2:certus_quartz_dust`). Check each item id against `assets/ae2/items/`.

| File | Inputs | Fluid | Output | Energy |
|---|---|---|---|---|
| `certuscharger` | 64 `ae2:certus_quartz_crystal` | 1000 water | 64 `ae2:charged_certus_quartz_crystal` | 1 300 000 |
| `quartzcrystal` | 16 charged certus, 16 `#c:certus_quartz_dusts` | 500 water | 64 `ae2:certus_quartz_crystal` | 50 000 |
| `fluixcrystals` | 16 charged certus, 16 `minecraft:redstone`, 16 `minecraft:quartz` | 500 water | 64 `ae2:fluix_crystal` | 200 000 |
| `fluixcrystalfromdust` | 32 charged certus, 32 `ae2:fluix_dust` | 500 water | 64 `ae2:fluix_crystal` | 100 000 |
| `damagedbudding` | 8 charged certus, 8 `ae2:quartz_block` | 1000 water | 8 `ae2:damaged_budding_quartz` | 100 000 |
| `chippedbudding` | 8 charged certus, 8 `ae2:damaged_budding_quartz` | 1000 water | 8 `ae2:chipped_budding_quartz` | 200 000 |
| `flawedbudding` | 8 charged certus, 8 `ae2:chipped_budding_quartz` | 1000 water | 8 `ae2:flawed_budding_quartz` | 300 000 |
| `singularity` | 64 `ae2:matter_ball` | 100 lava | 1 `ae2:singularity` | 1 000 000 |
| `logic_processor_chamber` | 4 `ae2:printed_logic_processor`, 4 `ae2:printed_silicon`, 4 `#c:dusts/redstone` | 100 water | 4 `ae2:logic_processor` | 20 000 |
| `calculation_processor_chamber` | 4 `ae2:printed_calculation_processor`, 4 printed silicon, 4 redstone dust | 100 water | 4 `ae2:calculation_processor` | 20 000 |
| `engineering_processor_chamber` | 4 `ae2:printed_engineering_processor`, 4 printed silicon, 4 redstone dust | 100 water | 4 `ae2:engineering_processor` | 20 000 |

Some upstream reaction recipes are **not** in slice 1:

- Five need slice 2: `shatteredsingularity` (it makes a slice-2 item; it would use `#c:ender_pearl_dusts`),
  `quantum_infusion` (it makes a fluid), `quantum_alloy`, `quantum_alloy_plate` and `quantum_processor_chamber`.
- Five are AppliedFlux or MEGA Cells only, which are engine-blocked: `energy_processor_chamber`, `chargedredstone`,
  `redstonecrystal`, `accumulation_processor_chamber` and `skysteel`.

**Loot table:** `data/advanced_ae/loot_table/blocks/reaction_chamber.json`, a self-drop with `survives_explosion`.

**Lang** (`assets/advanced_ae/lang/en_us.json`). The text is upstream's. AddonLib's keys keep their
`gui.tooltips.ae2addonlib.*` names so upstream translations drop in.

```json
{
  "itemGroup.advanced_ae.main": "Advanced AE",
  "block.advanced_ae.reaction_chamber": "Reaction Chamber",
  "gui.advanced_ae.ModName": "Advanced AE",
  "gui.advanced_ae.ReactionChamber": "Reaction Chamber",
  "gui.tooltips.advanced_ae.InsufficientPower": "Insufficient Power",
  "gui.tooltips.advanced_ae.InsufficientPowerDetails": "Unable to extract enough power for full speed progress. Check guide for possible solutions.",
  "gui.tooltips.ae2addonlib.ClearButton": "Clear",
  "gui.tooltips.ae2addonlib.ClearFluidButtonHint": "Flush the remaining fluid from the machine.",
  "gui.tooltips.ae2addonlib.ClearSidesButtonHint": "Disable output from all sides of the machine.",
  "gui.tooltips.ae2addonlib.DirectionalOutput": "Directional Output",
  "gui.tooltips.ae2addonlib.DirectionalOutputHint": "Configure which directions are allowed for output auto-export",
  "gui.tooltips.ae2addonlib.TankAmount": "%s / %s B",
  "gui.tooltips.ae2addonlib.TankEmpty": "Empty"
}
```

## 5. Integration (`aae1-integrate`, after all 4 lanes)

1. `src/addons/advanced_ae/mod.rs`: add `pub(crate) mod reaction; pub(crate) mod recipes; pub(crate) mod ui;` after
   `wire`. `register_slice1(r, cx)` becomes `{ recipes::register(r, cx); reaction::register(r, cx); ui::register(r, cx); }`
   (rename `_r`, `_cx`). Add `pub(crate) fn forget_all() { recipes::forget_all(); reaction::forget_all(); }` and
   `pub(crate) fn client_forget() { ui::client_forget(); }`.
2. `src/addons/mod.rs:32-38`: call `advanced_ae::forget_all()` and `advanced_ae::client_forget()` beside
   ME Requester's.
3. Tags (the precedent of `a994c9a` and `3e4b4aa`): append `advanced_ae:reaction_chamber` to
   `data/minecraft/tags/block/mineable/pickaxe.json` and to each of the 17 `data/ae2/tags/block/cable_connects_*.json`.
4. `"advanced_ae"` stays out of `RELEASED` (`src/addons/mod.rs:21`). The in-game run enables it locally, uncommitted,
   as `eae1` did.
5. `docs/addons/advanced_ae/README.md`: Slice 1 lists 9 inputs and the recipe type.

## 6. In-game tests (`aae1-ingame`: `tests/addons/advanced_ae/ingame.sh`)

Replace the two slice-1 `skip`s. Source `tests/ae2/lib.sh` for `ae2say` and `gametime`. The fixture is
`me_network 24 100 0`, which gives `ME_PORT = 25 100 3`.

1. **Joins and crafts.** `setblock $ME_PORT advanced_ae:reaction_chamber[facing=north]`, then `me_online`.
   - Put 4 `ae2:printed_logic_processor`, 4 `ae2:printed_silicon` and 4 `minecraft:redstone` in `container.0..2`.
   - Use a `minecraft:water_bucket` on the block: the hand holds `minecraft:bucket`, and `data get block` shows
     1000 mB in tank 1.
   - `eventually` slot 9 holds `ae2:logic_processor x4`, slots 0..2 are empty, and tank 1 holds 900 mB.
   - Grid energy dropped by about 20 000 AE.
2. **One slot per input.** 32 + 32 `ae2:certus_quartz_crystal` in slots 0 and 1, with water: after 200 ticks
   `processing_time` is 0 and nothing is made. Then 64 in slot 0: it makes 64 charged certus.
3. **Speed cards.** With 0 cards and then 4 cards, time two `logic_processor_chamber` crafts with `gametime`. Pass
   when the 0-card craft takes 100 ± 5 ticks and the 4-card craft takes 4 ± 2.
4. **Screen.** `c interact $ME_PORT`, then `c menu` names `advanced_ae:reaction_chamber` with 14 slots.
   - `shot reaction-chamber` mid-craft shows the progress bar and the input tank.
   - Click the flush-input button: tank 1 is empty.
   - A non-ingredient (`minecraft:dirt`) clicked onto input slot 0 stays on the cursor.
5. **Auto-export.**
   - Place a chest north of the chamber (its FRONT). Before any side is allowed the output stays in slot 9.
   - Open the overlay and click FRONT (`D_SIDES` bit 0). `eventually` the chest holds the output.
   - Toggle auto-export off: the next output stays in slot 9.
6. **Automation.** A hopper above inserts printed silicon into the inputs. A hopper below pulls only slot 9's output,
   never an input.
7. **Persistence.** Stop mid-craft with cards, an allowed side, tank fluid and `auto_export` off. After
   `kit_relaunch` all of it is unchanged, and the craft finishes from its saved `processing_time`.
8. **Drops.** Break the chamber: the block item, its inputs, its output and its 4 cards drop.

## 7. Open decisions (recommended option first)

- **D-1 Recipe JSON schema.**
  - (a) Upstream 1.20.1's `advanced_ae:reaction` shape (`input_items`, `fluid.fluidStack`, `output` GenericStack,
    `energy`), with Sunrise's string ingredients and `c:` tags. It stays diffable against the version D3 targets.
  - (b) Upstream `main`'s 26.x `advanced_ae:react` shape (`input_energy`, `input_fluid`, `fluidOutput`). It is
    closer to Sunrise's Minecraft version, but `main` is not the AE2 15.4-era mod this port matches.
- **D-2 Directional-output UI.**
  - (a) A client-side overlay inside the chamber's own screen, on the same menu and its buttons. One menu, no reopen
    round trip; the look differs from upstream's separate 79×78 screen.
  - (b) A second Sunrise menu `advanced_ae:output_direction` with a back button, as upstream's `OutputDirectionMenu`.
    It needs one more menu JSON, a session hand-off, and re-opening the chamber's menu on back.
- **D-3 AE2AddonLib assets.**
  - (a) Copy nothing from AddonLib. Draw the overlay and tank gauges from AE2's and AdvancedAE's own (LGPL)
    textures. Its `LICENSE` text is GPL-3.0 even though its metadata says LGPL-3.0.
  - (b) Copy `output_direction.png` and AddonLib's `states.png` after the owner confirms the licence with the
    author.
- **D-4 Grid ticking gate.**
  - (a) Work only while the chamber is on a grid (`device_status` is Some), as upstream's `IGridTickable` and
    `getMainNode().ifPresent`. An FE-only chamber off any grid makes no progress, as upstream.
  - (b) Let it run from its internal buffer off-grid. That is friendlier, but it is not upstream's behaviour.
