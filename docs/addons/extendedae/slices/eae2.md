# ExtendedAE — Slice 2 Spec (`eae2`)

This spec covers Slice 2 of the port of GlodBlock's **ExtendedAE** (`1.20.1-forge` @ `35d6c10`, version
`1.20-1.4.22-forge`, LGPL-3.0), the same upstream commit as Slice 1. Slice 2 adds the ME Infinity Cell, the ME
Extended Pattern Access Terminal, and the four in-place upgrade items. The Wireless Extended Pattern Access Terminal
moves to Slice 3d (§9, D-4).

Plan node `eae2-spec`. Base: `main` @ `b2958a8` (Slice 1 released: `"extendedae"` is in `RELEASED`,
`src/addons/mod.rs:21`).

## 0. Verified upstream facts and corrections

Checked against the upstream source at `35d6c10`: `common/items/InfinityCell.java`,
`common/inventory/InfinityCellInventory.java`, `config/EPPConfig.java`, `datagen/EPPRecipeProvider.java`,
`common/parts/PartExPatternAccessTerminal.java`, `container/ContainerExPatternTerminal.java`,
`client/gui/GuiExPatternTerminal.java`, `client/button/{HighlightButton,EPPButton,EPPIcon}.java`,
`mixins/MixinPatternAccessTermMenu.java`, `util/{FCUtil,MessageUtil}.java`, `common/items/ItemUpgrade.java` and its
four subclasses, `common/EAERegistryHandler.java`, `common/EPPItemAndBlock.java`, and
`assets/{ae2,expatternprovider}/**`.

| Fact | Upstream | Sunrise |
|---|---|---|
| Infinity cell | **One** item `infinity_cell`, `stacksTo(1)`. Its key is the stack tag `record` (`AEKey.toTagGeneric`); a missing or unreadable record reads as **water** (`InfinityCell.getRecord`) | `extendedae:infinity_cell`. The record is the string `api::storage::key_to_string(key)` under `minecraft:custom_data` → `"record"`. Missing or unreadable reads as water (`~minecraft:water\|0\|0\|`). |
| Records | Config `types` default `["minecraft:water", "minecraft:cobblestone"]`; one creative-tab stack each | The same two, fixed (there is no config). |
| Cell behaviour | `insert`/`extract` of the record return the full amount (void in, endless out), other keys 0; `getAvailableStacks` = record × `Integer.MAX_VALUE` (fluids × `AMOUNT_BUCKET` 1000); `getStatus` NOT_EMPTY; `isPreferredStorageFor` = key is the record; `persist` no-op | Same. Fluids count in mB here too (`src/core.rs:135-139`). |
| Idle drain | Config `cost`, default **8.0** AE/t, range 0.1..=64 | Fixed 8.0. |
| Name and tooltip | `item.expatternprovider.infinity_cell_name` = "ME Infinity %s Cell" (the record's display name); tooltip `infinity.tooltip` (green) and a `StorageCellTooltipComponent` showing the record | §4.1 |
| Drive model | `StorageCellModels.registerModel(INFINITY_CELL, expatternprovider:block/drive/infinity_cell)` (parent `ae2:block/drive/drive_cell`) | Sunrise draws drive and ME chest cells procedurally from `ae2:block/drive/cells/<model>` (`src/devices.rs:723-729`, `src/me_chest.rs:151-169`); an addon cell shows `default_cell` (`src/cells.rs:479-490`). Seam §2.1. |
| Cell workbench | `ICellWorkbenchItem`, fuzzy IGNORE_ALL, no config | Not ported (F-7). |
| Ex Pattern Access Terminal | Part item `ex_pattern_access_part`, an `AbstractDisplayPart` with `TERMINAL_SHOW_PATTERN_PROVIDERS`; its menu `ContainerExPatternTerminal` **is AE2's `PatternAccessTermMenu` unchanged** (registered as `ae2:ex_pattern_access_terminal`) | `extendedae:ex_pattern_access_part`, a host variant of `ae2:pattern_access_terminal` with its own menu `extendedae:ex_pattern_access_terminal`. AE2's server side (`src/access_term.rs`) serves it. |
| Ex terminal screen | `GuiExPatternTerminal`: width 209; two search boxes (outputs `search_out`, inputs `search_in`); provider-name match; matched slots tinted, others dimmed; one highlight button per provider; rows of 9 per provider | The addon draws it (§4.2) from seam accessors (§2.2). |
| Provider positions | `MixinPatternAccessTermMenu.sendTileInfo` sends `SExPatternInfo(id, pos, dim[, side])` for every container after each full update | Sunrise's `ae2:pat` stream carries no position (`src/access_term.rs:181`). Seam §2.2 appends it. |
| Highlight | Glodium `HighlightHandler`: red box (whole block, or the part's 12×12×2 plate rotated to its side), blinking every 500 ms, for `600 ms × clamp(distSq, 1, 30)`; then a chat line `chat.ex_pattern_access_terminal.pos` with click-to-suggest `/tp` | Feasible: AE2 draws world lines in `submit_custom_geometry` (`src/lib.rs:651`, `bus::draw_outline` at `src/bus.rs:2426`). Seam §2.2 adds an overlay registry. The chat line becomes an action-bar line (D-3). |
| Upgrades | `ItemUpgrade.useOn` (the guide says sneak + right-click): a block entity of an exact AE2 class is rebuilt as the ex block, with the block-state properties copied and `serializeNBT` → `deserializeNBT` (`FCUtil.replaceTile`); a cable-bus part is rebuilt with `writeToNBT` → `replacePart` → `readFromNBT`; the item shrinks by 1 | `pattern_provider_upgrade`, `interface_upgrade`: blocks only (their part targets wait for D-1). `io_bus_upgrade`, `pattern_terminal_upgrade`: parts. Seam §2.1 `upgrade_host`. |
| Wireless Ex PAT | `ItemWirelessExPAT extends WirelessTerminalItem`, menu `ContainerWirelessExPAT` with a toolbox and 2 energy cards; optional ae2wtlib variant | Sunrise's item-held menus are hard-wired to AE2's two wireless terminals (`src/wireless.rs:37-57`, `src/powered.rs:33-34`); there is no wireless item-host seam. **Deferred to Slice 3d** (D-4). |

Lang strings verified in upstream `en_us.json` (lines 28-36, 50, 61, 81-84, 183).

## 1. Hard rules (all lanes)

Slice 1's rules (`eae1.md` §1) apply unchanged: the path boundary (`crate::api::…` / `crate::addons::…` only), no
lane edits `src/addons/extendedae/mod.rs` (only `eae2-integrate`) or `src/api/**` and core files (only the seam
lanes), registration errors panic with the id, and every copied asset keeps upstream's pixels (LGPL-3.0, already in
`NOTICE`). In addition:

1. **No saved state of the addon's own** except the infinity cell's `record` on its stack. The terminal's search text,
   scroll and highlight timers are client-only statics, reset when the screen is built.
2. **Server authority stays AE2's.** The ex terminal sends only AE2's access-terminal button ids; the upgrade items
   change a world only through `api::hosts::upgrade_host`.

## 2. Exact seam check: two seam lanes are needed

The frozen surface does not cover Slice 2. Verified gaps:

- `CellInventory` has no `is_preferred_for`; `src/storage.rs:129` answers `false` for every addon cell, so network
  inserts of water or cobblestone would fill basic cells first instead of voiding into the infinity cell.
- An addon cell cannot name its drive texture (`src/cells.rs:479-490`, sprite prefix hard-coded at
  `src/devices.rs:729` and `src/me_chest.rs:169`).
- No API swaps an AE2 block or cable-bus part for a registered variant while keeping its data (needed by all four
  upgrade items).
- `HostKind` has no terminal kind. The access terminal's dispatch compares the raw id
  `"ae2:pattern_access_terminal"` at `src/autocraft.rs:91`, `:1886`, `:2125` and `src/lib.rs:307`.
- **Core bug (F-5):** AE2's own access terminal shows only 9 slots per provider. `from_server` drops slots after 9
  (`src/access_term.rs:718`), `draw` takes 9 (`:457`), and the button id packs the slot in 4 bits
  (`:212`, `:561`, `:578`). Slot 9..35 of a Slice 1 Extended Pattern Provider are invisible and unclickable in
  **both** terminals. AE2 Java lays a provider out as `ceil(n / 9)` rows.
- No client accessor exposes the terminal's records, and addon menu screens get no scroll, drag, release or
  middle-click (`src/lib.rs:967-995`, `src/craft_screens.rs:560`), and there is no world-overlay hook.

Two seam lanes with **disjoint files** land in parallel on `int/eae2` before the feature lanes. Both are additions;
each keeps "nothing registered ⇒ AE2 unchanged" and proves it with a unit test. They need the coordinator's
amendment approval for the new `pub` items (D-1).

### 2.1 `eae2-seam-hosts` — cells and upgrades

**Owns:** `src/api/hosts.rs`, `src/storage.rs`, `src/cells.rs`, `src/devices.rs`, `src/me_chest.rs`, `src/bus.rs`.

`src/api/hosts.rs` additions:

```rust
pub enum HostKind {            // #[non_exhaustive]; new variant
    // ...existing...
    /// A pattern access terminal part (`ae2:pattern_access_terminal`); AE2's server side serves its menu.
    PatternAccessTerminal,
}
// base_id → "ae2:pattern_access_terminal"; base_menu → "ae2:pattern_access_terminal"; is_part → true;
// slots → None; validate_host_spec: no slot rule (a menu is optional).

pub trait CellInventory: Send {
    // ...existing...
    /// MEStorage.isPreferredStorageFor. Default false (today's answer).
    fn is_preferred_for(&self, _key: &AeKey) -> bool { false }
}

pub trait CellHandler: Send + Sync {
    // ...existing...
    /// StorageCellModels.registerModel: the block-atlas sprite drawn for this cell in a drive or ME chest slot
    /// (a 16×16 texture in AE2's drive-cell layout). Default None: AE2's `default_cell`.
    fn drive_sprite(&self, _stack: &ItemStack) -> Option<&'static str> { None }
}

/// ItemUpgrade.useOn: replaces the AE2 host (or registered variant) at `pos` — the block, or with `side` the cable
/// bus part on that side (0 down, 1 up, 2 north, 3 south, 4 west, 5 east) — with `to`, keeping its block entity
/// data, item slots, block-state properties that `to` also has, part nbt and part slots, network node and owner.
/// Refused (false, world untouched) unless `to` is registered with `register_host` and
/// `base_of(current) == base_of(to)`, and `current != to`. No drops, no block update beyond the swap.
pub fn upgrade_host(host: &mut dyn ServerHost, pos: Pos, side: Option<usize>, to: &'static str) -> bool;

// Hook (pub(crate)): the registered handler's drive sprite for `stack`, None with nothing registered.
pub(crate) fn drive_sprite_of(stack: &ItemStack) -> Option<&'static str>;
```

Core edits:

| Site | After |
|---|---|
| `src/storage.rs:129` | `Cell::Addon(c) => c.is_preferred_for(what),` |
| `src/cells.rs:479-490` (`cell_look`) | First: `if let Some(s) = crate::api::hosts::drive_sprite_of(stack) { return format!("{s}:{}", cell_status(stack)); }` |
| `src/devices.rs:723-729`, `src/me_chest.rs:151-169` | `look.rsplit_once(':')`; the sprite is `model` as-is when it contains `':'`, else `ae2:block/drive/cells/{model}` (AE2's looks are byte-identical). |
| `src/devices.rs` (new, beside `register_device_blocks`) | `pub(crate) fn swap_block(host, level, pos, to) -> bool`: read the block entity data and every container slot, `level.set_block` to `to`'s default state with the shared properties copied (`util::set_prop` style, as `src/paint.rs:231-241` swaps blocks), then `replace_data` and the slots back; invalidate the node so the next rebuild sees `to`. |
| `src/bus.rs` (new, beside `write_cell` `:97`) | `pub(crate) fn swap_part(host, level, cell, side, to) -> bool`: set `p{side}.id` to `to`, keep `p{side}.nbt` and slots `side * 18 + i`, refresh `CELLS`, the client draw and the node. |

Tests: the empty registry still gives `default_cell` looks and `false` preference; a test handler's sprite yields
`extendedae:block/drive/infinity_cell:2` and the draw path parses it; `upgrade_host` refuses an unregistered `to`, a
different base, and `current == to`; `swap_part` keeps a part's nbt and slots (unit test on `read_cell`/`write_cell`).

### 2.2 `eae2-seam-pat` — access terminal, screen input, world overlay

**Owns:** `src/api/menu.rs`, `src/access_term.rs`, `src/autocraft.rs`, `src/craft_screens.rs`, `src/lib.rs`.

**Wire (`ae2:pat`):** each provider line becomes `#p <group> <sort> <x> <y> <z> <side>`, the provider's real
block position and its part side (0..5) or `-` for a block (`bus::host_cell` of a hosted node). The old parser reads
only the first two fields, so AE2's own screen is unaffected. Slots: all `provider_slots(b)` lines are kept by
`from_server` (cap 36).

**Core edits:**

| Site | After |
|---|---|
| `src/access_term.rs:35` | `SLOTS` removed; a record keeps `n` slots; `rows_of` emits `ceil(n / 9)` `Row::Slots(r, offset)` rows per provider (AE2 Java `SlotsRow(container, offset, slots)`); `draw`, `click`, `middle_click`, `tooltip` use the row's offset. |
| `src/access_term.rs:212`, `:561`, `:578` | `PAT_SLOT \| provider << 8 \| slot << 2 \| action` (6-bit slot, < 64). With `MAX_PROVIDERS` 1023 the range is `ENC \| 1<<16 .. ENC + (1<<16) + (1<<18)`; no other `ENC` id sits there (`src/autocraft.rs:40-71`). |
| `src/autocraft.rs:91`, `:1886`, `:2125`; `src/lib.rs:307` | Compare `crate::api::hosts::base_of(block) == "ae2:pattern_access_terminal"`; `src/lib.rs:316` menu is `hosts::menu_of(block).unwrap_or("ae2:pattern_access_terminal")`. `src/craft_screens.rs:283/336/366/410` stay raw (they draw AE2's own screen only). |
| `src/lib.rs:967-995`, `src/craft_screens.rs:560` | After AE2's own handlers: `api::menu::dispatch_screen_scroll/drag/release/middle` (below). |
| `src/lib.rs:651` (`submit_custom_geometry`) | After `anchor::draw_overlay`: `api::menu::dispatch_world_overlays(host, event.draw)`. |

**New `pub` items in `src/api/menu.rs`:**

```rust
/// The access terminal's display-mode button (ShowPatternProviders), forward and back.
pub const PATTERN_SHOW: i32 = crate::access_term::PAT_SHOW;
pub const PATTERN_SHOW_BACK: i32 = crate::access_term::PAT_SHOW_BACK;
/// A slot click on the access terminal (PatternAccessTermMenu.doAction).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PatternClick { Pickup, Split, Shift, Duplicate }
/// The button id for `click` on slot `slot` of the `provider`-th provider the server sent.
pub fn pattern_slot_button(provider: usize, slot: usize, click: PatternClick) -> i32;

/// One provider as the server last sent it to the open access terminal. Client side.
#[derive(Clone, Debug, PartialEq)]
#[non_exhaustive]
pub struct PatternProviderView {
    pub group: String,          // icon item id (PatternContainerGroup)
    pub machines: Vec<String>,  // tooltip item ids when it faces several
    pub sort: i64,
    pub pos: super::Pos,        // real block position
    pub side: Option<u8>,       // part side, None for a block
    pub slots: Vec<Option<AeKey>>, // n slots, a pattern's key or empty
}
pub fn client_pattern_providers() -> Vec<PatternProviderView>;
/// (display mode 0..=2, grid online). Client side.
pub fn client_pattern_terminal() -> (i64, bool);
/// An encoded pattern's inputs (first possible input each) and outputs, for search. None for a non-pattern.
pub fn pattern_io(host: &dyn ClientHost, pattern: &AeKey) -> Option<(Vec<AeKey>, Vec<AeKey>)>;
/// AE2's pattern tooltip lines.
pub fn pattern_tooltip(host: &dyn ClientHost, pattern: &AeKey) -> Vec<String>;
/// TerminalStyle: rows for a screen `bottom` px below its rows; the style 0..=3; the toolbar's cycle.
pub fn terminal_rows(bottom: f32) -> usize;
pub fn terminal_style() -> u8;
pub fn cycle_terminal_style(back: bool);

/// Pointer input an addon menu screen takes beyond MenuScreen's click (scroll wheel, drag, release, middle button).
pub type ScreenScrollFn = fn(&mut dyn ClientHost, &ScreenView<'_>, f64) -> bool;
pub type ScreenDragFn = fn(&mut dyn ClientHost, &ScreenView<'_>) -> bool;
pub type ScreenReleaseFn = fn();
pub type ScreenMiddleFn = fn(&mut dyn ClientHost, &ScreenView<'_>) -> Option<i32>; // a button id to send
pub fn register_screen_pointer(menu: &'static str, scroll: ScreenScrollFn, drag: ScreenDragFn,
                               release: ScreenReleaseFn, middle: ScreenMiddleFn);

/// World lines an addon draws each frame (client side), after AE2's own outline.
pub type WorldOverlayFn = fn(&dyn ClientHost, &mut dyn WorldDrawContext);
pub fn register_world_overlay(f: WorldOverlayFn);
```

Tests: golden button ids (`pattern_slot_button(1023, 35, Duplicate) == PAT_SLOT | 1023 << 8 | 35 << 2 | 3`);
`from_server` keeps 36 slots and parses the position (and an old two-field line still parses); `rows_of` gives 4 slot
rows for a 36-slot record and 1 for a 9-slot one; empty pointer/overlay registries are no-ops.

## 3. Cross-lane Rust contract

`eae2-integrate` adds `pub(crate) mod infinity; pub(crate) mod pattern_access; pub(crate) mod upgrades;`.

```rust
// crate::addons::extendedae::infinity        (src/addons/extendedae/infinity/mod.rs)
pub(crate) const IDLE_DRAIN: f64 = 8.0;
pub(crate) const DRIVE_SPRITE: &str = "extendedae:block/drive/infinity_cell";
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);

// crate::addons::extendedae::pattern_access  (src/addons/extendedae/pattern_access/mod.rs)
pub(crate) const EX_PATTERN_ACCESS_MENU: &str = "extendedae:ex_pattern_access_terminal";
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
pub(crate) fn client_forget();

// crate::addons::extendedae::upgrades        (src/addons/extendedae/upgrades/mod.rs)
pub(crate) const PATTERN_PROVIDER_UPGRADE: &str = "extendedae:pattern_provider_upgrade";
pub(crate) const INTERFACE_UPGRADE: &str = "extendedae:interface_upgrade";
pub(crate) const IO_BUS_UPGRADE: &str = "extendedae:io_bus_upgrade";
pub(crate) const PATTERN_TERMINAL_UPGRADE: &str = "extendedae:pattern_terminal_upgrade";
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
```

Ids come from `mod.rs` (`INFINITY_CELL`, `EX_PATTERN_ACCESS_PART`, and the Slice 1 host ids). No lane reads
another lane's items; `upgrades` names its targets by those `mod.rs` ids only.

## 4. Lanes (run in parallel after both seam lanes)

### 4.1 `eae2-infinity`: `src/addons/extendedae/infinity/**`

- A `static HANDLER: InfinityHandler` registered with `crate::api::hosts::register_cell_handler(&HANDLER)`
  (panic on `Err`). `is_cell(item) == (item == INFINITY_CELL)`; `open` reads the record and returns
  `InfinityCell { record }`; `status` → `CellStatus::NotEmpty`; `idle_drain` → `IDLE_DRAIN`;
  `drive_sprite` → `Some(DRIVE_SPRITE)`.
- `InfinityCell`: `insert`/`extract` give `amount` for `key == record` (either `Actionable`), else 0; `list` →
  `[(record, i32::MAX)]` for items, `i32::MAX * 1000` for fluids (`KeyType::Fluids`); `is_preferred_for(k)` →
  `k == record`; `persist` → false.
- `fn record(stack) -> AeKey`: `custom_data["record"]` through `api::storage::key_from_string`, else
  `AeKey::fluid("minecraft:water", "")`.
- An `ItemPart` on `INFINITY_CELL` (`r.item_part`): `item_name` → `item.extendedae.infinity_cell_name` with the
  record's display name (`api::menu::key_name` on the client; server falls back to the translate key of the id);
  `tooltip` → `infinity.tooltip` in green (`0xFF55FF55`) and the record's name with `2,147,483,647` (or `… B` for
  fluids) as AE2's cell tooltip lists contents.
- Unit tests: record default is water; both records round-trip; insert/extract of another key is 0; fluid list
  amount is `2_147_483_647_000`; the handler refuses `ae2:item_storage_cell_1k`.

### 4.2 `eae2-pattern-access`: `src/addons/extendedae/pattern_access/**`

**Registration:** `register_host(r, HostSpec::new(EX_PATTERN_ACCESS_PART, HostKind::PatternAccessTerminal)
.with_menu(EX_PATTERN_ACCESS_MENU))`; `r.register_menu_screen(EX_PATTERN_ACCESS_MENU, …)`;
`api::menu::register_screen_input(MENU, key, char, Some(tick))`, `register_screen_pointer(MENU, …)`,
`register_world_overlay(draw_highlights)`.

**Screen** (upstream `ex_pattern_access_terminal.json` and `GuiExPatternTerminal`; texture
`extendedae:gui/ex_pattern_access_terminal`, 256×256):

- Width 209. Rows `v = max(2, terminal_rows(97 + 51))`; height `51 + 18v + 97`. Header src `[0, 0, 209, 51]`;
  footer src `[0, 159, 209, 97]` at `y = 51 + 18v`. Row backgrounds at `y = 51 + 18i`: text rows src y 51 / 87 /
  123 (first / middle / last), slot rows 69 / 105 / 141, the slot strip cut to `22 + 18 × slots − 1` wide.
- Title `gui.expatternprovider.ex_pattern_access_terminal` at (21, 11); `container.inventory` at (21, h − 93);
  player inventory at left 22, bottom 82 (hotbar bottom 24).
- Search boxes: `search_out` `[32, 25, 65, 10]` (tooltip `…tooltip.01`), `search_in` `[32, 38, 65, 10]`
  (`…tooltip.02`); placeholder `gui.ae2.SearchPlaceholder`; right-click clears; focus starts on `search_out`; a space
  into an empty focused box is swallowed. Scroll bar at (189, 52), track `18v − 2`.
- Slot row `i`: slots at `(22 + 18c, 52 + 18i)`, drawn with `draw_key`. Header row: the group icon at
  `(24, 57 + 18i)` scaled 8, name (+ ` (n)` for several) at `(34, 57 + 18i)` cut to 145 px.
- Left toolbar: terminal style (`cycle_terminal_style`, client only) and display mode (`PATTERN_SHOW` /
  `PATTERN_SHOW_BACK`), as AE2's.
- Highlight button: `extendedae:gui/nicons` src `[16, 0, 16, 16]` at `(4, 52 + 18i)` on each provider's first slot
  row; tooltip `…tooltip.03`.

**Search** (upstream `refreshList`, `FCUtil.tokenize/compareTokens`): tokens are the box text lower-cased and
split on spaces; `compareTokens(filter, target)` is true when the filter tokens appear, each as a substring, in order
within the target tokens. A provider is listed when, for some pattern, (output tokens empty or an output's name
matches) and (input tokens empty or an input's name matches), or when its group name matches both boxes. With a
non-empty search, a matching pattern's slot is filled `0x8A00FF00`; other slots of a provider listed only through
its patterns are filled `0x6A000000`. Groups sort by lower-cased name, providers by sort value.

**Clicks:** a slot → `pattern_slot_button(r, offset + col, Pickup | Split | Shift)` (left, right, shift-left);
middle (creative) → `Duplicate` via `register_screen_pointer`. Wheel scrolls one row.

**Highlight:** a click stores `(pos, side, until = millis + 600 × clamp(dist², 1, 30))` and queues an action-bar line
(`set_overlay_message` from the screen tick) `chat.ex_pattern_access_terminal.pos` with `x, y, z`, the dimension id,
and the distance. `draw_highlights` draws, while `millis < until` and `(millis / 500) & 1 == 1`, a red
(`0xFFFF0000`) box: the whole block, or the part plate `[2, 2, 0]..[14, 14, 2]`/16 turned to its side. Depth
`WorldDepth::Always`, so it shows through walls as upstream's does.

**Unit tests:** spec; `compare_tokens` cases from upstream (`["ir", "in"]` in `["iron", "ingot"]` true, reversed
false); a 36-slot record gives 4 slot rows with offsets 0/9/18/27; the button for row offset 27, col 8 is slot 35;
highlight duration clamps at 1 and 30.

### 4.3 `eae2-upgrades`: `src/addons/extendedae/upgrades/**`

Four items, each an `ItemPart` (`r.item_part`) whose `on_item_use_first` acts only when the player sneaks, on the
server, and returns the click unchanged otherwise:

| Item | Target (current id → `to`) | Side |
|---|---|---|
| `pattern_provider_upgrade` | block `ae2:pattern_provider` → `EX_PATTERN_PROVIDER_BLOCK` | None (part `ae2:cable_pattern_provider`: PASS, D-1) |
| `interface_upgrade` | block `ae2:interface` → `EX_INTERFACE_BLOCK` | None (part: PASS, D-1) |
| `io_bus_upgrade` | part `ae2:import_bus` → `EX_IMPORT_BUS_PART`, `ae2:export_bus` → `EX_EXPORT_BUS_PART` | the aimed part's side |
| `pattern_terminal_upgrade` | part `ae2:pattern_access_terminal` → `EX_PATTERN_ACCESS_PART` | the aimed part's side |

On `upgrade_host(...) == true`: shrink the held stack by 1 and answer success; otherwise PASS. The aimed side comes
from the click's hit point (the part box under it, as upstream's `selectPartLocal`); the lane uses the click's face
when the hit point is on a part's outer plate and asks its parent if that is ambiguous.

Unit tests: the target table (pure `fn target(current: &str) -> Option<&'static str>`), and that an ex id or any
other id has no target.

### 4.4 `eae2-content`: `assets/extendedae/**`, `data/extendedae/**`, `data/minecraft/tags/block/mineable/pickaxe.json`

Upstream `assets/expatternprovider/…` and `assets/ae2/…` paths move to `assets/extendedae/…` as in Slice 1.

**Textures (byte for byte):**

| Upstream | Sunrise |
|---|---|
| `textures/item/{infinity_cell,pattern_provider_upgrade,interface_upgrade,io_bus_upgrade,pattern_terminal_upgrade}.png` | `assets/extendedae/textures/item/` |
| `textures/block/drive/infinity_cell.png` | `assets/extendedae/textures/block/drive/infinity_cell.png` |
| `textures/part/ex_pattern_access_terminal_{bright,medium,dark}.png` | `assets/extendedae/textures/block/part/` |
| `assets/ae2/textures/guis/ex_pattern_access_terminal.png` | `assets/extendedae/textures/gui/ex_pattern_access_terminal.png` |

**Terminal front.** Sunrise draws terminals from a pre-composited front, `ae2:block/hz/pattern_access_terminal_front`
(16×16), not AE2's three tinted light layers. The lane first reproduces that file byte for byte from AE2's
`part/pattern_access_terminal` and its bright/medium/dark layers with the fluix (TRANSPARENT) colours, then applies
the identical rule to upstream's three ex layers to make
`assets/extendedae/textures/block/hz/ex_pattern_access_terminal_front.png`. If the reproduction does not match, it
asks its parent (no hand-painted fallback).

**Models and blockstates:**

| File | Content |
|---|---|
| `models/item/{infinity_cell,*_upgrade}.json` ×5 | `minecraft:item/generated`, `layer0` = `extendedae:item/<id>` |
| `models/block/part/ex_pattern_access_terminal{,_off,_item}.json` | Parent `ae2:block/hz_part/pattern_access_terminal{,_off,_item}`, `front` = `extendedae:block/hz/ex_pattern_access_terminal_front` |
| `blockstates/ex_pattern_access_part.json` | Copy of `assets/ae2/blockstates/pattern_access_terminal.json` (60 multipart entries); `…/pattern_access_terminal` and `…_off` become the ex models, the `_status_*` models stay AE2's |
| `items/<id>.json` ×6 | `extendedae:item/<id>`; the terminal uses `extendedae:block/part/ex_pattern_access_terminal_item` |

**Sunrise data:** `sunrise/block/ex_pattern_access_part.json` = copy of `data/ae2/sunrise/block/pattern_access_terminal.json`;
`sunrise/menu/ex_pattern_access_terminal.json` = `{"slots": 1, "data_slots": 4}` (as AE2's); the creative tab adds
the 6 new ids (the cobblestone cell comes from crafting, F-8). Loot table and pickaxe tag for
`ex_pattern_access_part` as for Slice 1's buses.

**Recipes** (`data/extendedae/recipe/`, upstream names):

| File | Type | Pattern / ingredients | Key | Result |
|---|---|---|---|---|
| `water_cell.json` | shaped | `CWC`, `WXW`, `III` | C `ae2:quartz_glass`, W `minecraft:water_bucket`, X `ae2:cell_component_16k`, I `#c:gems/diamond` | `extendedae:infinity_cell`, components `minecraft:custom_data` `{"record": "~minecraft:water\|0\|0\|"}` |
| `cobblestone_cell.json` | shaped | `CLC`, `WXW`, `III` | as above, L `minecraft:lava_bucket` | `{"record": "minecraft:cobblestone\|0\|0\|"}` |
| `epa.json` | shaped | ` L `, `CPC`, ` C ` | L `minecraft:redstone_lamp`, P `ae2:pattern_access_terminal`, C `ae2:logic_processor` | `extendedae:ex_pattern_access_part` |
| `epa_upgrade.json` | shaped | ` L `, `CCC` | L `minecraft:redstone_lamp`, C `ae2:logic_processor` | `extendedae:pattern_terminal_upgrade` |
| `epp_upgrade.json` | shapeless | 2× `ae2:capacity_card`, `ae2:engineering_processor` | | `extendedae:pattern_provider_upgrade` |
| `ei_upgrade.json` | shapeless | 2× `ae2:capacity_card`, `ae2:logic_processor` | | `extendedae:interface_upgrade` |
| `ebus_upgrade.json` | shapeless | 2× `ae2:speed_card`, `ae2:calculation_processor` | | `extendedae:io_bus_upgrade` |

The diamond tag is upstream's `ConventionTags.DIAMOND`; the lane uses whichever diamond tag AE2's own Sunrise recipes
use (check `data/ae2/recipe/` first) and records it. Key strings use `api::storage::key_to_string`'s format; the lane
asserts both against the infinity lane's round-trip test values. Upstream's `u_terminal/upgrade` (ae2wtlib) is out.

**Lang** (`assets/extendedae/lang/en_us.json`, appended; upstream text):

```json
{
  "item.extendedae.infinity_cell": "ME Infinity Cell",
  "item.extendedae.infinity_cell_name": "ME Infinity %s Cell",
  "infinity.tooltip": "It is an infinity source.",
  "item.extendedae.ex_pattern_access_part": "ME Extended Pattern Access Terminal",
  "block.extendedae.ex_pattern_access_part": "ME Extended Pattern Access Terminal",
  "item.extendedae.pattern_provider_upgrade": "Pattern Provider Upgrade",
  "item.extendedae.interface_upgrade": "Interface Upgrade",
  "item.extendedae.io_bus_upgrade": "Import/Export Bus Upgrade",
  "item.extendedae.pattern_terminal_upgrade": "Pattern Access Terminal Upgrade",
  "gui.expatternprovider.ex_pattern_access_terminal": "ME Extended Pattern A. Terminal",
  "gui.expatternprovider.ex_pattern_access_terminal.tooltip.01": "Search by output or pattern provider name.",
  "gui.expatternprovider.ex_pattern_access_terminal.tooltip.02": "Search by input or pattern provider name.",
  "gui.expatternprovider.ex_pattern_access_terminal.tooltip.03": "Highlight the pattern provider in world.",
  "chat.ex_pattern_access_terminal.pos": "The pattern provider is now highlighted at: %s, Dim: %s (%s blocks away)"
}
```

## 5. Integration (`eae2-integrate`, after all four lanes)

`src/addons/extendedae/mod.rs`:

1. `pub(crate) mod infinity; pub(crate) mod pattern_access; pub(crate) mod upgrades;`
2. Add the four upgrade id consts (documented "slice 2") and put them in `SLICE_IDS[1]` with `INFINITY_CELL` and
   `EX_PATTERN_ACCESS_PART`; extend `namespace_and_ids_are_consistent`.
3. `fn register_slice2(r, cx) { infinity::register(r, cx); pattern_access::register(r, cx); upgrades::register(r, cx); }`
4. `src/addons/mod.rs` `client_forget` calls `extendedae::client_forget()`, which calls
   `pattern_access::client_forget()` (one line each; the only edit outside the addon, owned by this node).

## 6. In-game tests (`eae2-ingame`: `tests/addons/extendedae/ingame.sh`)

Replace the two Slice 2 `skip`s; reuse the Slice 1 fixture (`me_network 24 100 0`, `$ME_DRIVE`, `$ME_PORT`).

1. **Infinity cells list and supply.** `item replace block $ME_DRIVE container.1 with
   extendedae:infinity_cell[minecraft:custom_data={record:"minecraft:cobblestone|0|0|"}]` and `container.2` with the
   water record. `me_count minecraft:cobblestone` ≥ 2147483647. An export bus set to cobblestone fills a chest
   (64+ after 100 ticks) and the count stays ≥ 2147483647.
2. **Void and preference.** With a 1k item cell also in the drive, `me_insert minecraft:cobblestone 64`; the 1k cell
   stays empty (its `data get` shows no cobblestone): the insert went to the infinity cell.
3. **Drive look and drain.** `shot eae2-drive` shows the infinity texture in slots 1-2 (pixel check, no magenta);
   the grid's idle draw rises by 16 AE/t (two cells).
4. **Recipes.** `c craft` of `water_cell` and `cobblestone_cell` yields `extendedae:infinity_cell` whose
   `custom_data.record` is the expected string; the hover name is "ME Infinity Water Cell" / "… Cobblestone Cell".
5. **Ex terminal lists 36 slots.** With the Slice 1 provider (patterns in slots 20 and 35), place
   `extendedae:ex_pattern_access_part` on a cable bus; `c interact`; `c menu` names
   `extendedae:ex_pattern_access_terminal`; the provider shows 4 slot rows and slot 35's pattern is drawn. Repeat
   with `ae2:pattern_access_terminal` (F-5 fix).
6. **Search.** Type `oak` in `search_out`: only the oak pattern's slot is green; `log` in `search_in` keeps it;
   `zzz` lists nothing.
7. **Slot edits.** Click-move the slot 35 pattern into the inventory and back; `data get block $ME_PORT` follows.
8. **Highlight.** Click the highlight button; `shot eae2-highlight` shows red pixels at the provider; the action bar
   shows the position line.
9. **Upgrades.** Sneak-use `pattern_provider_upgrade` on an `ae2:pattern_provider` holding a pattern in slot 3 with
   blocking mode on: it becomes `extendedae:ex_pattern_provider`, slot 3 and `blocking` kept, one upgrade used.
   Same for `interface_upgrade` (config cell kept), `io_bus_upgrade` on a configured `ae2:export_bus` part (filter
   and cards kept, the rate becomes 8×), `pattern_terminal_upgrade` on an AE2 terminal part. Sneak-use on a cable
   pattern provider part does nothing and keeps the item.
10. **Persistence.** After `kit_relaunch`: the cells still list, the upgraded hosts keep ids and data, the ex
    terminal part is still there.

## 7. Scope

| Slice | Ids |
|---|---|
| **2** | `infinity_cell`, `ex_pattern_access_part`, `pattern_provider_upgrade`, `interface_upgrade`, `io_bus_upgrade`, `pattern_terminal_upgrade` |
| **2, D-1 blocked** | the part targets of `pattern_provider_upgrade` and `interface_upgrade` |
| **Moved to 3d** | `wireless_ex_pat` (with `wireless_ex_ct`; one wireless item-host seam serves both) |

PARITY rows to add on landing: infinity cell behaviour, drive look, recipes; ex terminal 36 slots, two searches,
highlight (deliberate difference: action bar), display mode; each upgrade; AE2 terminal 36-slot fix (AE2-base row).

## 8. Findings (recorded, not acted on unless a lane above owns it)

- **F-5 (fixed by `eae2-seam-pat`):** AE2's access terminal shows 9 of a provider's 36 slots (§2).
- **F-6:** AE2's cell look string is `<model>:<status>` split on the first `:`; an addon sprite id contains `:`
  (fixed by `eae2-seam-hosts` with `rsplit_once`).
- **F-7:** Upstream's infinity cell is a cell-workbench item (fuzzy IGNORE_ALL, no config). Sunrise's workbench takes
  only AE2 cells; PARITY `missing`.
- **F-8:** The creative tab lists item ids only (`data/extendedae/sunrise/creative_tab/main.json`); upstream adds one
  stack per record. Only the default (water) cell is in the tab; a creative stack seam is Slice 3 work.
- **F-9:** Upstream's search text survives a reopen with AE2's "remember last search"; Sunrise has no client
  accessor for that setting. The ex terminal resets its search on open (PARITY deliberate difference).

## 9. Open decisions (recommended option first)

- **D-1 Seam amendment.** (a) Approve `eae2-seam-hosts` and `eae2-seam-pat` (§2) as two parallel lanes with
  disjoint files. (b) One serial seam lane (slower; same surface). (c) Ship the ex terminal as AE2's screen
  (no seam-pat) — loses both searches and highlighting, and leaves F-5.
- **D-2 Terminal screen ownership.** (a) The addon draws the ex screen from `api::menu` accessors (§4.2); AE2's
  `access_term.rs` stays AE2-only. (b) Parametrise `access_term.rs` with an "extended" style — puts ExtendedAE UI into
  AE2's core.
- **D-3 Highlight message.** (a) Action-bar line (`set_overlay_message`), client only, no new wire; PARITY
  deliberate difference (no click-to-suggest `/tp`). (b) A server `tell` through a new button id, for a real chat
  line with click events.
- **D-4 Wireless Ex PAT.** (a) Defer to Slice 3d with `wireless_ex_ct` behind one wireless item-host seam over
  `src/wireless.rs`. (b) Add that seam in Slice 2 now (a third, larger seam lane).
- **D-5 Upgrades scope.** (a) In Slice 2 (seam is `upgrade_host` only; three of four items fully work, two part
  targets wait for D-1 parts). (b) Defer all four to Slice 3 with `drive_upgrade`.
