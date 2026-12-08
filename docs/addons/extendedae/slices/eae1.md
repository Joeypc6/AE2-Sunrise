# ExtendedAE — Slice 1 Spec (`eae1`)

This spec covers Slice 1 of the port of GlodBlock's **ExtendedAE** (`1.20.1-forge` @ `35d6c10`, version
`1.20-1.4.22-forge`, LGPL-3.0). Slice 1 adds the Extended Pattern Provider, the Extended Interface, and the Extended
Import and Export Buses.

Plan node `eae1-spec`. Base: `main` @ `f128bdb`, `int/eae1` @ `7039c81` (the scaffold).

## 0. Verified upstream facts and corrections

These were checked against the upstream source at `35d6c10`: `EPPItemAndBlock.java`, `EAERegistryHandler.java`,
`EPPConfig.java`, `datagen/EPPRecipeProvider.java`, the `common/parts/*`, `common/tileentities/*` and `container/*`
classes, and `assets/{ae2,expatternprovider}/**`.

| Fact | Upstream | Sunrise |
|---|---|---|
| Mod id | `expatternprovider` (`gradle.properties` `mod_id`) | Namespace `extendedae` (`sunrise-mod.toml` `namespaces`). Every id below keeps upstream's path under `extendedae:`; this is a **deliberate difference** recorded in PARITY. |
| Extended Pattern Provider block | `expatternprovider:ex_pattern_provider`, `PatternProviderLogic(…, 36)`, 9 return slots (AE2's) | `extendedae:ex_pattern_provider`, `HostKind::PatternProvider { slots: 36 }` |
| Extended Pattern Provider part | `expatternprovider:ex_pattern_provider_part` (36 slots) | **missing** (D-1: parts are capped at 9 slots) |
| Extended Interface block | `expatternprovider:ex_interface`, `InterfaceLogic(…, 36)`, two pages of 18 | `extendedae:ex_interface`, `HostKind::Interface { slots: 36 }` |
| Extended Interface part | `expatternprovider:ex_interface_part` | **missing** (D-1) |
| Extended Import Bus | part item `expatternprovider:ex_import_bus_part` | `extendedae:ex_import_bus_part`, `HostKind::ImportBus`, speed 8 |
| Extended Export Bus | part item `expatternprovider:ex_export_bus_part` | `extendedae:ex_export_bus_part`, `HostKind::ExportBus`, speed 8 |
| Bus multiplier | `getOperationsPerTick() = super × EPPConfig.busSpeed`, config `exBusMultiplier` default **8**, range 2..=128 | `HostSpec::with_speed(8)`. There is no config in slice 1. |
| Bus upgrade slots | `getUpgradeSlots() = 8` (AE2's: 5) | AE2's 5 slots: `parts::upgrade_slots` is fixed, and no seam sets it. **engine-blocked** |
| Bus cards | Same as AE2's I/O bus (`InitUpgrades`: capacity 5, speed 4, fuzzy, redstone, inverter (import) / crafting (export)) | `extra_cards: &[]` (AE2's limits apply) |
| Menus | Registered in the **`ae2`** namespace: `ae2:ex_pattern_provider`, `ae2:ex_interface`, `ae2:ex_import_bus`, `ae2:ex_export_bus` | `extendedae:ex_pattern_provider` and `extendedae:ex_interface`. The buses use AE2's `ae2:io_bus` (no custom menu). |
| Infinity cell | **One** item, `expatternprovider:infinity_cell`; water and cobblestone are NBT records on it (`getRecordCell`) | The scaffold's `infinity_water_cell` / `infinity_cobblestone_cell` are **wrong**. Use `extendedae:infinity_cell` (slice 2). |
| Pattern access terminal | `expatternprovider:ex_pattern_access_part` | Correct as scaffolded (slice 2) |

Two notes on the brief:

- **API names.** The brief names `register_provider`, `register_interface` and `register_bus_speed`. These do not
  exist. The frozen seam is `ae2::api::hosts::register_host(r, HostSpec)` (`src/api/hosts.rs:287`) with `HostKind` and
  `HostSpec::{with_menu, with_speed}`. Every lane below uses it.
- **Seam lane.** The coordinator approved the extra seam lane `eae1-seam-menu` (§2) on question `q-a76c061972`.

## 1. Hard rules (all lanes)

1. **Path boundary.** Code under `src/addons/extendedae/**` reaches `crate::` only as `crate::api::…` or
   `crate::addons::…`. Write the full path: the scanner (`src/addons/mod.rs`, `addons_reach_ae2_only_through_api`)
   flags `use crate::{api, …}` and `super::super`. Sibling modules are reached as
   `crate::addons::extendedae::{provider, interface, bus}`.
2. **Ownership.** Lanes never edit `src/addons/extendedae/mod.rs` (only `eae1-integrate` does) or `src/api/**`
   (only `eae1-seam-menu` does).
3. **State is AE2's.** Slots, patterns, config ghosts, cards, NBT and ticking all belong to AE2's host code through
   `base_of`. The lanes add **no** saved state and **no** `forget_all`. The only state a lane adds is the
   interface screen's client-side page index.
4. **Registration errors are bugs.** `register_host` returns `Result`. Each `register` fn handles it with
   `if let Err(e) = … { panic!("extendedae: register_host {id}: {e:?}") }`. A wrong spec must fail loudly at load,
   never degrade. Each lane also asserts its spec in a unit test, through a private
   `fn spec() -> HostSpec` that `register` uses.
5. **Licence.** Upstream code and assets are LGPL-3.0 (GlodBlock; textures and models by Sea_Kerman). `NOTICE` and
   `LICENSES/ExtendedAE-LGPL-3.0.txt` already record this. Every copied asset keeps upstream's pixels.

## 2. Lane `eae1-seam-menu` (lands on `int/eae1` first; the 4 lanes branch after it)

**Owns:** `src/api/menu.rs`, `src/part_screens.rs`, `src/lib.rs`, `src/submenu.rs`. These are only the edits below;
nothing else in those files changes. Size: about 40 lines of Rust.

### 2.1 New public items in `src/api/menu.rs`

Add them after `PROVIDER_PRIORITY`, at `src/api/menu.rs:31`:

```rust
/// A config cell's click on an interface (or bus) screen, as AE2's own screen sends it:
/// `CONFIG_CELL | cell << 3 | action` (action 0 left, 1 right, 2 wheel up, 3 wheel down).
pub const CONFIG_CELL: i32 = crate::parts::GHOST;
/// An interface's fuzzy-mode toggle (the left toolbar's button with a Fuzzy Card installed).
pub const INTERFACE_FUZZY: i32 = crate::parts::BTN_FUZZY;

/// The open host screen's config cell `cell` as the server last streamed it (`ae2:part`): its key and amount.
/// None when it is empty or no host screen is open. Client side.
pub fn client_config(cell: usize) -> Option<(AeKey, i64)> {
    crate::part_screens::client_ghost(cell)
}

/// Asks the server to open the priority screen for the open host's screen (the priority tab). Client side.
pub fn open_priority() {
    crate::craft_screens::send("subopen priority".to_owned());
}

/// Asks the server to open the set-stock-amount screen for config cell `cell` of the open interface's screen
/// (InterfaceMenu.openSetAmountMenu). Client side.
pub fn open_set_amount(cell: usize) {
    crate::craft_screens::send(format!("subopen stock {cell}"));
}
```

### 2.2 Core edits

| Site | Now | After |
|---|---|---|
| `src/part_screens.rs`, after `with_client` (`:53-56`) | — | `pub(crate) fn client_ghost(i: usize) -> Option<(AeKey, i64)> { with_client(\|c\| c.ghosts.get(i).cloned().flatten().map(\|(k, n, _)\| (k, n))) }` |
| `src/lib.rs:269` (interface container `reach`) | `(0..9).collect()` | `(0..crate::api::hosts::interface_slots(block)).collect()`, so pipes and hoppers reach all 36 storage slots |
| `src/submenu.rs:696-698` (`subopen stock`) | `.filter(\|s\| *s < 9)` … `ghosts(&nbt, 9)` | `let n = crate::api::hosts::interface_slots(&block)` (the `MenuHost::Block`'s block); `.filter(\|s\| *s < n)` … `ghosts(&nbt, n)` |

### 2.3 Tests

- `menu.rs`: `CONFIG_CELL == 1 << 20` and `INTERFACE_FUZZY == 4` (golden values, so AE2's ids stay stable).
- `part_screens.rs`: `client_ghost` returns None on an empty client state, and the key and amount after
  `from_server(NET_PART, "#part extendedae:ex_interface\ng 20 64 <key>")`. This proves cells ≥ 9 survive.
- With nothing registered, `interface_slots("ae2:interface") == 9`, so `reach` is unchanged for AE2 (existing
  tests).

## 3. Cross-lane Rust contract

`eae1-integrate` adds `pub(crate) mod provider; pub(crate) mod interface; pub(crate) mod bus;`. Each module exposes
exactly the items below, and no lane reads another lane's items. The ids come from `crate::addons::extendedae`
(`mod.rs`).

```rust
// crate::addons::extendedae::provider   (src/addons/extendedae/provider/mod.rs)
pub(crate) const EX_PATTERN_PROVIDER_MENU: &str = "extendedae:ex_pattern_provider";
pub(crate) const PATTERN_SLOTS: usize = 36;
pub(crate) const RETURN_SLOTS: usize = 9;
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);

// crate::addons::extendedae::interface  (src/addons/extendedae/interface/mod.rs)
pub(crate) const EX_INTERFACE_MENU: &str = "extendedae:ex_interface";
pub(crate) const INTERFACE_SLOTS: usize = 36;
pub(crate) const PAGE_CELLS: usize = 18;
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);

// crate::addons::extendedae::bus        (src/addons/extendedae/bus/mod.rs)
pub(crate) const BUS_SPEED: u32 = 8;
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
```

The menu ids are the `extendedae:` form of upstream's `ae2:ex_pattern_provider` / `ae2:ex_interface`. The menu JSONs
in §4.4 must use the same paths.

## 4. Lanes (run in parallel after `eae1-seam-menu`)

### 4.1 `eae1-provider`: `src/addons/extendedae/provider/**`

**Registration:**

```rust
fn spec() -> HostSpec {
    HostSpec::new(crate::addons::extendedae::EX_PATTERN_PROVIDER_BLOCK, HostKind::PatternProvider { slots: PATTERN_SLOTS })
        .with_menu(EX_PATTERN_PROVIDER_MENU)
}
// register: crate::api::hosts::register_host(r, spec()), then
// r.register_menu_screen(EX_PATTERN_PROVIDER_MENU, Arc::new(menu_screen)).
```

`register_host` gives the block AE2's device block entity, a container of `36 + 9 = 45` slots (patterns
`0..36`, returns `36..45`; `src/lib.rs:282-293`), the menu Part, and pattern scanning over 36 slots
(`autocraft::scan_patterns` reads `provider_slots`). AE2's server side also keeps each slot's rules:
`slot_rules` maps the menu to `ae2:pattern_provider` with `pat = 36` (`autocraft.rs:2424`).

**Screen** (a `MenuScreen` built from `mod_api::MenuScreenLayout`, as `craft_screens.rs:257-299` builds AE2's):

- Background `extendedae:gui/ex_pattern_provider`, src `[0, 0, 176, 243]`. Size 176×243.
- Slots 0..36: `[8 + 18·(i % 9), 42 + 18·(i / 9)]` (upstream `ENCODED_PATTERN`, top 42, `BREAK_AFTER_9COLS`).
- Slots 36..45: `[8 + 18·(i − 36), 127]` (`STORAGE`, top 127).
- Player inventory at `inventory_x = 8`, `inventory_y = 243 − 82 = 161`. `own_labels` and `own_background` are true.
- Text: the title `gui.expatternprovider.ex_pattern_provider` at (8, 6); `gui.ae2.Patterns` at (8, 31);
  `gui.ae2.ReturnInventory` at (8, 116); `container.inventory` at (8, 243 − 93). Use `crate::api::menu::translate`.
- Each empty pattern slot shows AE2's faded pattern icon: `ae2:gui/states` src `[240, 112, 16, 16]`, tint
  `0x60FF_FFFF` (as `craft_screens.rs:306-308`).
- The left toolbar uses `crate::api::menu::state_button` at `[-18, 8]`, `[-18, 28]`, `[-18, 48]`, reading menu data
  exactly as AE2's (`craft_screens.rs:308-312`): data 0 is blocking, data 1 is the lock (0..=4), data 3 is
  show-in-access-terminal. A click returns `Some(Some(PROVIDER_BLOCKING | PROVIDER_LOCK |
  PROVIDER_SHOW_IN_ACCESS_TERMINAL))`.
- The priority tab sits at `[154, 0, 22, 22]` (upstream `openPriority` at 154, 0). A click calls
  `crate::api::menu::open_priority()` and returns `Some(Some(-1))`, the client-only id that AE2's screens use.
- Keys and amounts in slots are drawn by the game (they are real item slots). Nothing is ghosted.

**Unit tests:** `spec()` equals `HostSpec::new(..., PatternProvider { slots: 36 }).with_menu(MENU)`. The layout has 45
slots; slot 35 sits at (152, 96) and slot 44 at (152, 127). No two slot rects overlap, and every slot fits inside
176×(243 − 83).

### 4.2 `eae1-interface`: `src/addons/extendedae/interface/**`

**Registration:** `HostSpec::new(EX_INTERFACE_BLOCK, HostKind::Interface { slots: 36 }).with_menu(EX_INTERFACE_MENU)`,
then `r.register_menu_screen(EX_INTERFACE_MENU, …)`.

The container has 37 slots: storage `0..36`, then the upgrade card at 36 (`parts::menu_of` /
`upgrade_slots`: `(36, 1)`). The 36 config cells are AE2's NBT ghosts (`config_cells` gives `(36, 36)`), which the
server streams on `ae2:part`.

**Screen** (upstream `ex_interface.json`, `GuiExInterface`). It has two pages of 18 cells. The page is a client-side
`static PAGE: AtomicUsize`, reset to 0 when the screen is built.

- Background `extendedae:gui/ex_interface`, src `[0, 0, 176, 251]`. Inventory at y `251 − 82 = 169`, label at
  `251 − 93`.
- On page `p`, page cell `j` (0..18) is cell `i = 18p + j`. Its row is `r = j / 9` and its column is `x = 8 + 18·(j % 9)`.
  - The config ghost is at `(x, [53, 113][r])`. Draw it with `menu::draw_key(…, client_config(i))`, labelled with
    its amount.
  - The storage slot (container slot `i`) is at `(x, [71, 131][r])`. Slots of the other page are laid out off
    screen (the `HIDDEN` convention: `[-10000, -10000]`). The layout is rebuilt on a page change by reopening the
    screen layout. **If `MenuScreen` cannot change slot positions without a reopen, the lane asks its parent; it
    does not ship a fallback.**
  - The set-amount wrench `ae2:gui/states` `[48, 64, 16, 16]` is at `(x, [35, 95][r])` when cell `i` is set. A click
    calls `menu::open_set_amount(i)`.
- Text: the title `gui.expatternprovider.ex_interface` at (8, 6). `gui.expatternprovider.ex_interface.config` with
  `p + 1` at (8, 24).
- The left toolbar has three buttons:
  - The fuzzy toggle, only when data 1 ≥ 0 (AE2's interface data layout, `part_screens.rs:172`). Its click is
    `INTERFACE_FUZZY`.
  - The next page `[-18, 28]`, shown on page 0, icon `extendedae:gui/nicons` `[48, 0, 16, 16]`.
  - The previous page, shown on page 1, `[32, 0, 16, 16]`.
  - The page buttons are client-only (`Some(Some(-1))`) and carry the tooltips
    `gui.expatternprovider.ex_interface.next/.pre`.
- The priority tab is at `[154, 0, 22, 22]`, as in the provider. `menu::side_panel(d, o, 176, 1)` draws the card
  slot.
- A config cell click returns `Some(Some(CONFIG_CELL | (i as i32) << 3 | right as i32))`. Clicks on the other page's
  cells cannot happen.

**Unit tests:** the spec equals what is registered. `cell_at(page, j)` maps page 1, j 0 to cell 18. `cell_under`
round-trips all 36 cells. The button id for cell 35 right-click is `(1 << 20) | 35 << 3 | 1`.

### 4.3 `eae1-bus`: `src/addons/extendedae/bus/**`

```rust
HostSpec::new(EX_IMPORT_BUS_PART, HostKind::ImportBus).with_speed(BUS_SPEED)   // 8
HostSpec::new(EX_EXPORT_BUS_PART, HostKind::ExportBus).with_speed(BUS_SPEED)
```

There is no menu, so they open AE2's `ae2:io_bus` screen. The run size is `bus_per_run(block, [1, 8, 32, 64, 96][speed
cards])` × 8 (`parts.rs:510`). The parts are placed by `devices::register_part_items` (`BusPlace`). The cable bus
draws each part as its own block (`bus.rs` `submit`: `facing`, `powered`, `with_channel`), so content must ship them
as blocks (§4.4). The part's boxes, `part_boxes_local`, come through `ae2_name` → `base_of`, so they match AE2's.

**Unit tests:** both specs, `BUS_SPEED == 8`, and (after `register_host` in a test registrar)
`crate::api::hosts::host_slots(EX_IMPORT_BUS_PART) == None`.

### 4.4 `eae1-content`: `assets/extendedae/**`, `data/extendedae/**`, `data/minecraft/tags/block/mineable/pickaxe.json`

Upstream paths `assets/expatternprovider/…` become `assets/extendedae/…`, with every `expatternprovider:` id inside
rewritten to `extendedae:`. Upstream `recipes/` and `loot_tables/` become Sunrise's `recipe/` and `loot_table/`.

**Sunrise block definitions** (`data/extendedae/sunrise/block/`):

| File | Content |
|---|---|
| `ex_pattern_provider.json` | Copy of `data/ae2/sunrise/block/pattern_provider.json`: `minecraft:barrel` template, `push_direction` (all/down/up/north/south/west/east, default `all`), `!minecraft:cooking_fuel` |
| `ex_interface.json` | Copy of `data/ae2/sunrise/block/interface.json` |
| `ex_import_bus_part.json` | Copy of `data/ae2/sunrise/block/import_bus.json`: `shulker_box`, `powered`, `with_channel`, the same `shapes` |
| `ex_export_bus_part.json` | Copy of `data/ae2/sunrise/block/export_bus.json` |

**Menus** (`data/extendedae/sunrise/menu/`). These are block menus, so they have no `owned_slots`; AE2's
`pattern_provider.json` has none either.

- `ex_pattern_provider.json`: `{"slots": 45, "data_slots": 4}`
- `ex_interface.json`: `{"slots": 37, "data_slots": 2}`

**Creative tab:** `data/extendedae/sunrise/creative_tab/main.json`, in the format of `data/ae2/sunrise/creative_tab/main.json`.
The title is `"Extended AE2"` (upstream `itemGroup.epp`), the icon is `extendedae:ex_pattern_provider`, and the items
are the 4 slice-1 ids.

**Blockstates and models:**

| File | Content |
|---|---|
| `blockstates/ex_pattern_provider.json` | Upstream's 7 `push_direction` variants verbatim (namespace rewritten) |
| `blockstates/ex_interface.json` | `""` → `extendedae:block/ex_interface` |
| `blockstates/ex_import_bus_part.json` | Copy of `assets/ae2/blockstates/import_bus.json` (multipart). Each `ae2:block/hz_part/import_bus` becomes `extendedae:block/part/ex_import_bus`. The `_status_off/_on/_has_channel` models stay AE2's. |
| `blockstates/ex_export_bus_part.json` | The same, from `export_bus.json` |
| `models/block/ex_pattern_provider_all.json`, `ex_pattern_provider_oriented.json`, `ex_interface.json` | Upstream verbatim (namespace rewritten) |
| `models/block/part/ex_import_bus.json` | `{"parent": "ae2:block/hz_part/import_bus", "textures": {"front": "extendedae:block/part/ex_import_bus"}}` |
| `models/block/part/ex_import_bus_item.json` | Parent `ae2:block/hz_part/import_bus_item`, the same `front` |
| `models/block/part/ex_export_bus.json`, `…_item.json` | The same for export |
| `models/item/ex_pattern_provider.json`, `ex_interface.json` | Upstream verbatim |
| `items/<id>.json` ×4 | `{"model": {"type": "minecraft:model", "model": …}}`: the provider and interface use `extendedae:item/<id>`; the buses use `extendedae:block/part/ex_<x>_bus_item` |

**Textures** (copied byte for byte):

| Upstream | Sunrise |
|---|---|
| `assets/expatternprovider/textures/block/ex_pattern_provider{,_alternate,_alternate_front,_alternate_arrow}.png`, `ex_interface.png` | `assets/extendedae/textures/block/` (same names) |
| `assets/expatternprovider/textures/part/ex_import_bus.png`, `ex_export_bus.png` | `assets/extendedae/textures/block/part/`. These are on the block atlas, as AE2's `ae2:block/part/*` are. |
| `assets/ae2/textures/guis/ex_pattern_provider.png`, `ex_interface.png` (256×256) | `assets/extendedae/textures/gui/` |
| `assets/expatternprovider/textures/guis/nicons.png` (64×64) | `assets/extendedae/textures/gui/nicons.png` |

**Recipes** (`data/extendedae/recipe/`; ids are upstream's `ExtendedAE.id(...)` names). Each is `minecraft:crafting_shaped`,
`"category": "misc"`, and has a result `{"id": …}` with count 1.

| File | Pattern | Key | Result |
|---|---|---|---|
| `epp.json` | `PC`, `CZ` | P `#ae2:pattern_provider`, C `ae2:capacity_card`, Z `ae2:engineering_processor` | `extendedae:ex_pattern_provider` |
| `ei.json` | `PC`, `CZ` | P `#ae2:interface`, C `ae2:capacity_card`, Z `ae2:logic_processor` | `extendedae:ex_interface` |
| `ebus_out.json` | `PS`, `SZ` | P `ae2:export_bus`, S `ae2:speed_card`, Z `ae2:calculation_processor` | `extendedae:ex_export_bus_part` |
| `ebus_in.json` | `PS`, `SZ` | P `ae2:import_bus`, S `ae2:speed_card`, Z `ae2:calculation_processor` | `extendedae:ex_import_bus_part` |

Upstream's part↔block conversion recipes `epp_part`, `epp_alt`, `ei_part` and `ei_alt` wait for D-1.

**Loot tables:** `data/extendedae/loot_table/blocks/<id>.json` ×4. These are self-drops, in the format of
`data/merequester/loot_table/blocks/requester.json`. Upstream's `EPPLootTableProvider` is `createSingleItemTable`.

**Pickaxe tag:** append the 4 ids to `data/minecraft/tags/block/mineable/pickaxe.json` (`"replace": false`).

**Lang** (`assets/extendedae/lang/en_us.json`). The text is upstream's. `block.`/`item.` keys move to the `extendedae`
namespace. The `gui.expatternprovider.*` keys keep upstream's spelling, so upstream's other languages can be dropped in
later.

```json
{
  "itemGroup.extendedae.main": "Extended AE2",
  "block.extendedae.ex_pattern_provider": "ME Extended Pattern Provider",
  "block.extendedae.ex_interface": "ME Extended Interface",
  "block.extendedae.ex_import_bus_part": "ME Extended Import Bus",
  "block.extendedae.ex_export_bus_part": "ME Extended Export Bus",
  "item.extendedae.ex_import_bus_part": "ME Extended Import Bus",
  "item.extendedae.ex_export_bus_part": "ME Extended Export Bus",
  "gui.expatternprovider.ex_pattern_provider": "ME Extended Pattern Provider",
  "gui.expatternprovider.ex_interface": "ME Extended Interface",
  "gui.expatternprovider.ex_interface.config": "Config Page %s",
  "gui.expatternprovider.ex_interface.next": "Next Page",
  "gui.expatternprovider.ex_interface.pre": "Previous Page",
  "gui.expatternprovider.ex_export_bus_part": "ME Extended Export Bus",
  "gui.expatternprovider.ex_import_bus_part": "ME Extended Import Bus",
  "group.ex_io_bus_part": "ME Extended Import/Export Bus"
}
```

## 5. Integration (`eae1-integrate`, after all 4 lanes)

`src/addons/extendedae/mod.rs` (scaffold at `int/eae1`) needs these changes:

1. After the `use` line, add `pub(crate) mod bus;`, `pub(crate) mod interface;` and `pub(crate) mod provider;`.
2. Replace `INFINITY_WATER_CELL` and `INFINITY_COBBLESTONE_CELL` with one
   `pub const INFINITY_CELL: &str = "extendedae:infinity_cell";`, documented as the infinity cell (slice 2): a single
   item, with its water and cobblestone records kept as NBT on it.
3. `SLICE_IDS[1]` becomes `&[INFINITY_CELL, EX_PATTERN_ACCESS_PART]`. In the test, replace the two cell asserts with
   `assert_eq!(id("infinity_cell"), INFINITY_CELL);`.
4. `fn register_slice1(r, cx) { provider::register(r, cx); interface::register(r, cx); bus::register(r, cx); }`.
   Rename the parameters from `_r` and `_cx`.
5. Update the module doc's upstream line to say "upstream mod id `expatternprovider`".

`"extendedae"` stays out of `RELEASED` (`src/addons/mod.rs:21`) on `int/eae1`. The in-game run enables it locally,
as `mr1` did (`RELEASED = &["merequester", "extendedae"]`, not committed to the lane).

## 6. In-game tests (`eae1-ingame`: `tests/addons/extendedae/ingame.sh`)

Replace the four slice-1 `skip`s. Also reword the slice-2 skip to `extendedae:infinity_cell`. Source `tests/ae2/lib.sh`
for `ae2say`, `gametime`, `put_pattern`, `plan_begin` and `plan_wait`. The fixture is the existing
`me_network 24 100 0`, which gives the port `ME_PORT = 25 100 3`.

1. **Provider joins and holds 36.** Run `setblock $ME_PORT extendedae:ex_pattern_provider` and
   `setblock 26 100 3 ae2:1k_crafting_storage`. Then:
   - `me_online` for both.
   - `put_pattern $ME_PORT 35 "1*minecraft:oak_log" "4*minecraft:oak_planks"` (slot 35, the last of 36) and
     `put_pattern $ME_PORT 20 "1*minecraft:birch_log" "4*minecraft:birch_planks"`.
   - `eventually` that `plan_begin 25 100 3 minecraft:oak_planks 4` reports `missing=…minecraft:oak_log`. This proves
     slot 35 is scanned.
   - Place `minecraft:chest` at `25 101 3` as the machine. `me_insert minecraft:oak_log 4`, then
     `ae2debug plan 25 100 3 minecraft:oak_planks|0|0| 4 start`. Check that the chest receives 1 `minecraft:oak_log`
     (pushed from slot 35's pattern).
   - Put 4 `minecraft:oak_planks` into the provider's return slot 36 (`item replace block $ME_PORT container.36`).
     Check that the job ends and `me_count minecraft:oak_planks` is ≥ 4.
2. **Provider screen.** `c interact $ME_PORT`, then `c menu` names `extendedae:ex_pattern_provider` with 45 slots.
   Take a `shot ex-pattern-provider`.
3. **Interface stocks 36.** Run `setblock 24 100 3 extendedae:ex_interface` (cabled from the port side), then
   `me_online`.
   - Set config cells 0 and 35 by clicking (`c interact`, the page-1 button, then the cell click with
     `minecraft:cobblestone` and `minecraft:dirt` held).
   - `me_insert` 64 of each.
   - `c container 24 100 3` shows `minecraft:dirt` in **slot 35** and cobblestone in slot 0.
   - A hopper under the interface pulls from slot 35. This proves the seam lane's `reach` fix.
4. **8× bus rate.**
   - `bus_cell 30 100 3 "4=extendedae:ex_export_bus_part"` and `bus_cell 30 100 6 "4=ae2:export_bus"`, both cabled to
     the network. Chests go at `29 100 3` and `29 100 6`.
   - Configure both buses for `minecraft:cobblestone`, with no cards. `me_insert minecraft:cobblestone` 4096.
   - Wait 200 ticks and read both chests' counts.
   - Pass when `ex / ae2` is in `[6, 10]` and `ae2 > 0`.
   - Repeat with the import bus pair (chests pre-filled with 2048 cobblestone, ratio taken on what left them).
5. **Persistence.** After `kit_relaunch`:
   - The provider still lists both patterns (`data get block` shows slots 20 and 35).
   - The interface's config cell 35 still shows dirt.
   - The bus part ids are unchanged on both cable buses.

## 7. Catalogue (upstream `1.20.1-forge` @ `35d6c10`, `EPPItemAndBlock.init` and `APECommonLoad`)

| Slice | Ids (`extendedae:` + upstream path) |
|---|---|
| **1** | blocks `ex_pattern_provider`, `ex_interface`; part items `ex_import_bus_part`, `ex_export_bus_part` |
| **1, D-1 blocked** | part items `ex_pattern_provider_part`, `ex_interface_part` (36-slot parts) |
| **2** | `infinity_cell` (item, NBT-recorded water and cobblestone); `ex_pattern_access_part`; `wireless_ex_pat`; upgrade items `pattern_provider_upgrade`, `interface_upgrade`, `io_bus_upgrade`, `pattern_terminal_upgrade` |
| **3a buses and parts** | `tag_storage_bus`, `tag_export_bus`, `mod_storage_bus`, `mod_export_bus`, `precise_storage_bus`, `precise_export_bus`, `threshold_export_bus`, `threshold_level_emitter`, `active_formation_plane` |
| **3b machines** | `ex_drive` + `drive_upgrade`, `ex_molecular_assembler`, `ex_inscriber`, `ex_charger`, `ex_io_port`, `crystal_fixer`, `caner`, `circuit_cutter`, `ingredient_buffer` |
| **3c assembler matrix** | `assembler_matrix_frame`, `assembler_matrix_wall`, `assembler_matrix_glass`, `assembler_matrix_pattern`, `assembler_matrix_crafter`, `assembler_matrix_speed` |
| **3d networking and tools** | `wireless_connect` (block id; the class is `BlockWirelessConnector`), `wireless_hub`, `wireless_tool`, `wireless_advanced_tool`, `me_packing_tape`, `package`, `pattern_modifier`, `ex_crafting_terminal`, `wireless_ex_ct` |
| **3e misc** | `oversize_interface` (block), `oversize_interface_part` (D-1 blocked), `silicon_block`, `fishbig` |
| **Out of scope** (ProjectE / AppliedE only) | `ex_emc_interface`, `ex_emc_interface_part`, `emc_interface_upgrade`, `ex_emc_import_bus_part`, `ex_emc_export_bus_part`, `emc_io_bus_upgrade` |

That is 22 blocks and 29 items, plus 6 conditional ids.

## 8. Findings (recorded, not acted on)

- **F-1 (fixed by `eae1-seam-menu`):** the interface container's `reach` (`src/lib.rs:269`) and `subopen stock`
  (`src/submenu.rs:696`) were hard-coded to 9.
- **F-2 wrench and placement are not `base_of`-aware.** `src/wrench.rs:437` (`use_on`) and `:191` (`placed`) return
  early for any id not starting with `ae2:`. As a result, the Extended Pattern Provider's `push_direction` cannot be
  turned with a wrench, the ex blocks cannot be sneak-dismantled, and placement orientation and owner are not set.
  This needs a core node; PARITY marks it engine-blocked.
- **F-3 Sunrise's AE2 I/O bus keeps 9 config cells and caps capacity cards at 2.** `src/parts.rs:130` and `:230`
  differ from AE2 15.4's `IOBusPart` (63 cells, 5 capacity cards). The ex buses inherit this; it is an AE2-base
  parity item.
- **F-4 The provider block pushes to all six sides.** `autocraft::targets` ignores `push_direction`, for AE2's
  provider too. This is also an AE2-base item.
