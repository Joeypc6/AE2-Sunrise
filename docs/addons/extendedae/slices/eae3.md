# ExtendedAE — Slice 3a Spec (`eae3`): Specialized Buses

This spec covers Slice 3a of the port of GlodBlock's **ExtendedAE** (`1.20.1-forge` @ `35d6c10`, version
`1.20-1.4.22-forge`, LGPL-3.0), the same upstream commit as Slices 1 and 2. Slice 3a adds the nine specialized parts
that `PARITY.md` lists as "Slice 3a": `tag_storage_bus`, `mod_storage_bus`, `precise_storage_bus`, `tag_export_bus`,
`mod_export_bus`, `precise_export_bus`, `threshold_export_bus`, `threshold_level_emitter` and
`active_formation_plane`.

Plan node `eae3-spec`. Base: `main` @ `220c4e9` (Slice 2 merged; `"extendedae"` released). All `file:line` references
are to that commit.

## 0. Why 3a (buses) and not 3b (machines)

| | 3a Specialized Buses | 3b Extended Machines and Storage |
|---|---|---|
| PARITY rows | 9 items (all `missing`) | 10 blocks + `drive_upgrade` |
| AE2 code they reuse | one file holds the logic: `src/parts.rs` (storage bus `:828-1165`, I/O bus `:482-600`, emitter `:1272-1352`), plus `src/planes.rs` | the drive, assembler, inscriber, charger and IO port, each hard-wired by raw id |
| Raw-id dispatch sites to rebase | 6 (`parts.rs:443`, `:1126`, `:1351`, `:2294`; `planes.rs:39`; `submenu.rs:112`) | `rg '"ae2:<id>"' src --glob '!src/addons/**'` (measured): drive 23 hits in 13 files, molecular_assembler 20/11, charger 18/8, inscriber 15/10, io_port 6/4 |
| Fits `crate::api` | `HostKind` already has bus kinds and `base_of`; one new trait covers all nine | needs a new host kind per machine, slot-count seams in the drive and ME chest drawing, and parallel recipe processing in machine ticks |

3a gives nine items behind one seam in a few files. 3b needs a wider core change, so it gets its own spec (§7).

## 1. Verified upstream facts

Checked at `35d6c10`: `common/parts/base/{PartSpecialStorageBus,PartSpecialExportBus}.java`,
`common/parts/{PartTag*,PartMod*,PartPrecise*,PartThreshold*,PartActiveFormationPlane}.java`,
`common/me/taglist/{TagExpParser,TagPriorityList,TagStackTransferContext}.java`,
`common/me/modlist/{ModPriorityList,ModStackTransferContext}.java`, `api/{StorageMode,BatchMode,ThresholdMode}.java`,
`container/Container{Tag,Mod,Precise,Threshold,ActiveFormationPlane}*.java`, `common/EAERegistryHandler.java:135-147,
227-252`, `common/EPPItemAndBlock.java:112-124`, `datagen/EPPRecipeProvider.java:316-463`,
`assets/ae2/screens/*.json`, `assets/expatternprovider/{models,textures,lang/en_us.json}`.

| Part | Base (upstream) | Saved state (upstream NBT) | Card slots and cards (`Upgrades.add`) | Behaviour |
|---|---|---|---|---|
| `tag_storage_bus` | `PartSpecialStorageBus` (AE2 storage bus logic: access, storage filter, filter-on-extract, priority) | `oreExp` (whitelist), `oreExp2` (blacklist) strings | 2: inverter 1, void 1 | Partition list `TagPriorityList(white, black)`: both blank lets every key pass; otherwise `white` active means match `white` and not `black`, else not `black`. No config slots. |
| `mod_storage_bus` | same | `modid` string | 2: inverter 1, void 1 | `ModPriorityList`: the key's mod id (or mod display name) is in the space/comma-split list (`FCUtil.trimSplit`). |
| `precise_storage_bus` | same, `PreciseInventory` handler | `config` (63 cells with amounts), `storageMode` byte | AE2 `UpgradeablePart` default (4, assumed; lane checks AE2 15.4): capacity 5, void 1 | Insert: at most `config amount − stored`, only configured keys. Extract and listing: gated by `StorageMode` (`DEFAULT` passes; `GREATER_EQUAL`, `GREATER`, `EQUAL`, `LESS`, `LESS_EQUAL` compare the stored amount with the config amount). Config 18 + 9 per capacity card. |
| `tag_export_bus` | `PartSpecialExportBus` (`IOBusPart`, AE2 pace) | `oreExp`, `oreExp2` | 4: redstone 1, speed 4 | Each run walks the network's keys; a key the tag list passes is exported, `amount_per_operation` units an operation. |
| `mod_export_bus` | same | `modid` | 4: redstone 1, speed 4 | Same, with the mod list. |
| `precise_export_bus` | `ExportBusPart`, ops × `busSpeed` (8) | `config2` (63 cells with amounts, at most `64 × amount_per_unit`), `mode` byte (`EXACT`/`BATCH`) | 5: capacity 5, redstone 1, crafting 1, speed 4 | Per config slot (scheduling mode applies): `EXACT` moves exactly `amount` once if the run has `amount / unit` operations left; `BATCH` moves the largest multiple of `amount` the run, the network and the target allow. With a redstone card, `EXACT` is used only in pulse mode. Crafting card: craft `amount` when the target takes it all. |
| `threshold_export_bus` | `ExportBusPart` (AE2 pace) | `config2` (63 with amounts), `cmod` byte (`GREATER`/`LOWER`) | 5: capacity 5, redstone 1, speed 4 | Per config slot: exported as AE2's export bus only while the network holds `>= amount` (`GREATER`) or `<= amount` (`LOWER`). |
| `threshold_level_emitter` | `AbstractLevelEmitterPart` | `upperValue`, `lowerValue` longs, `currentState`, `config` (1 key) | 1: fuzzy 1 | Hysteresis: while on it stays on until the amount drops below `lower`, while off it turns on at `upper`; the low-signal mode inverts this; `lower > upper` never emits. With no key it counts every stack in the network; with a fuzzy card, every fuzzy match. |
| `active_formation_plane` | `UpgradeablePart`, ticks at export-bus rates (`TickRates.ExportBus`) | `config` (63 keys), `priority`, `PLACE_BLOCK`, `FUZZY_MODE` | 5: fuzzy 1, inverter 1, speed 4, capacity 5 | Not a storage. Each tick it pulls from the network and places in front: whitelist walks config keys (fuzzy-expanded with a card), inverter walks network keys not listed. Per key it takes 1 unit (place mode) or `speed multiplier × amount_per_operation` (drop mode), places, returns the rest, and stops after the first success. With place mode, it works only while the block in front is air. |

Menus: `ae2:{tag,mod,precise}_storage_bus`, `ae2:{tag,mod,precise,threshold}_export_bus`,
`ae2:threshold_level_emitter`, `ae2:active_formation_plane` (upstream registers them under AE2's namespace; Sunrise
uses `extendedae:` ids, §3). Recipes are listed in §4.7.

## 2. Hard rules (all lanes)

Slice 1's rules (`eae1.md` §1) and Slice 2's (`eae2.md` §1) apply: the path boundary, `src/addons/extendedae/mod.rs`
edited only by `eae3-integrate`, `src/api/**` and core files edited only by the seam lanes listed here, panics on
registration errors, upstream pixels byte for byte. In addition:

1. **Saved state of the addon's own goes in the part's NBT as settings.** These are `x:<key>` string tags, written
   only through `api::menu::send_part_setting` → the core queue (§3.1). Config cells reuse AE2's `ghosts` (with
   amounts). The core writes no `x:` key for any AE2 part.
2. **Server authority.** The screens send AE2's part button ids, ghost ids and `set` lines only. Every value is
   validated on the server: the setting is declared, the value is at most 256 bytes, and it has no newline.
3. **Nothing registered means AE2 is unchanged.** Every new hook answers AE2's current value with an empty registry,
   and each lane proves that with a unit test.

## 3. Exact seam check: one serial seam lane, then three parallel core lanes

Verified gaps in the frozen surface (API 1.2):

- `HostKind` (`src/api/hosts.rs:250-269`) has no storage-bus, level-emitter or formation-plane kind, so `register_host`
  cannot make those variants.
- A bus's filter is AE2's config key list only (`BusFilter` `src/parts.rs:250-276`, `bus_filter` `:282-294`); there
  is no predicate (tag or mod) filter, no per-key insert cap, and no listing gate.
- The export run's keys come only from `filter.keys` (`src/parts.rs:535`); nothing walks the network or does batches.
- The emitter rule is AE2's level rule only (`src/parts.rs:1309-1333`).
- Config cells keep an amount only for interfaces (`src/parts.rs:2110-2131`; `src/submenu.rs:112` set-amount is
  interface-only). Export-bus variants are capped at 9 cells (`src/parts.rs:236`).
- The client cannot send a text setting for a part: `from_client` takes only `level <n>` (`src/parts.rs:2212-2226`).
  The stream sends no addon state (`:2265-2320`, client parse `src/part_screens.rs:585-622`).
- A `PartScreen` draw gets no menu data slots (`src/api/menu.rs:186-195`; caller `src/craft_screens.rs:301`).
- Raw ids that would skip a variant: `parts.rs:443` (formation plane's place toggle), `:1126` (storage bus mount),
  `:1351` (signal block), `:2294` (storage bus target line), `planes.rs:39` (plane owner).

Order: **`eae3-seam-api` (serial, small) → `eae3-core-bus` ∥ `eae3-core-plane` ∥ `eae3-core-screens`**. They share no
files. The addon lanes (§5) depend only on `eae3-seam-api`, so they run in parallel with the core lanes.

### 3.1 `eae3-seam-api` — types, registry, wire, stubs (lands first)

**Owns:** `src/api/hosts.rs`, `src/api/menu.rs`, `src/api/mod.rs` (only `API_VERSION` → `(1, 3)`),
`docs/addon-api.md` (new §11 "Amendment eae3 (API 1.3)"), and **stub signatures only** in `src/planes.rs` and
`src/part_screens.rs` (bodies give AE2's answer; the core lanes fill them).

```rust
// src/api/hosts.rs
pub enum HostKind {            // #[non_exhaustive]; new variants
    // ...existing...
    /// A storage bus part (`ae2:storage_bus`): AE2's mount, container cache, priority and menu data.
    StorageBus,
    /// A storage level emitter part (`ae2:level_emitter`).
    LevelEmitter,
    /// A formation plane part (`ae2:formation_plane`). With a BusLogic it is not mounted as storage; it works from
    /// its own tick (`planes::active_plane_tick`).
    FormationPlane,
}
// base_id: "ae2:storage_bus" / "ae2:level_emitter" / "ae2:formation_plane"
// base_menu: "ae2:storage_bus" / "ae2:level_emitter" / "ae2:storage_bus" (parts::menu_of's Kind::StorageBus)
// is_part true; has_block false; slots None; validate_host_spec: no extra rule.

/// A part's state as its tick sees it (read-only). Mirrors the upstream part fields the logic reads.
pub struct PartView<'a> { /* pub(crate) block: &'a str, fields: &'a mod_api::Fields */ }
impl PartView<'_> {
    pub fn block(&self) -> &str;
    /// A declared setting (`BusLogic::settings`) as last written; None when never set.
    pub fn setting(&self, key: &str) -> Option<String>;          // NBT `x:<key>` (Tag::String)
    /// The open config cells (capacity cards counted): key and amount.
    pub fn config(&self) -> Vec<Option<(AeKey, i64)>>;           // parts::ghosts(.., config_cells)
    /// Cards of `card` that count (parts::cards).
    pub fn cards(&self, card: &str) -> usize;
    /// An AE2 part setting by its NBT name ("redstone", "schedule", "fuzzy", "access", "below", "drop_items",
    /// "no_extract_filter", "report_all", "rs", "pulse"), 0 when unset.
    pub fn flag(&self, key: &str) -> i64;
}

/// One step of a specialized export run (ExportBusPart.doBusWork), run in order until the operations are spent.
#[derive(Clone, Debug, PartialEq)]
#[non_exhaustive]
pub enum ExportStep {
    /// AE2's move: up to the run's remaining operations of `key` (`amount_per_operation` units each). No fuzzy.
    Key(AeKey),
    /// PartPreciseExportBus: whole multiples of `batch` only; one batch, or with `many` as many as the run, the
    /// network and the target allow. Nothing when one batch does not fit. With a Crafting Card, a batch that did not
    /// move is requested (craft_cards::export_bus with want = batch).
    Batch { key: AeKey, batch: i64, many: bool },
}

/// A storage bus's compiled filter (IPartitionList + PreciseInventory), rebuilt from its settings each tick.
pub trait KeyRule: Send + Sync {
    /// IPartitionList.isEmpty: an empty rule passes every key, as AE2's empty config does (parts.rs:269-272).
    fn is_empty(&self) -> bool;
    /// IPartitionList.isListed. The inverter card is applied by AE2's code, not here.
    fn allows(&self, host: &dyn Host, key: &AeKey) -> bool;
    /// MEInventoryHandler.isPreferredStorageFor. Default false.
    fn prefers(&self, _host: &dyn Host, _key: &AeKey) -> bool { false }
    /// PreciseInventory.insert: the most of `key` it takes while the container holds `stored`. Default i64::MAX.
    fn insert_cap(&self, _key: &AeKey, _stored: i64) -> i64 { i64::MAX }
    /// PreciseInventory.extract/getAvailableStacks (StorageMode): extractable and listed. Default true.
    fn shows(&self, _key: &AeKey, _stored: i64) -> bool { true }
}

/// What a specialized part does differently from its AE2 base. Every default is AE2's behaviour.
pub trait BusLogic: Send + Sync {
    /// Setting names `send_part_setting` may write.
    fn settings(&self) -> &'static [&'static str] { &[] }
    /// (total, open) config cells for `capacity` capacity cards; None: AE2's (parts::config_cells).
    fn config_cells(&self, _capacity: usize) -> Option<(usize, usize)> { None }
    /// Config cells keep amounts as the interface's do (held stack count, wheel, set-amount screen).
    fn config_amounts(&self) -> bool { false }
    /// Storage bus: the rule replacing AE2's config filter (inverter, void, access, filter-on-extract still apply).
    fn storage_rule(&self, _host: &dyn Host, _part: &PartView<'_>) -> Option<std::sync::Arc<dyn KeyRule>> { None }
    /// Whether `export_steps` needs the network's contents (built only then: AE2's buses never pay for it).
    fn wants_network(&self) -> bool { false }
    /// Export bus and active formation plane: the run's steps. None: AE2's run.
    fn export_steps(&self, _host: &dyn Host, _part: &PartView<'_>, _network: &[(AeKey, i64)]) -> Option<Vec<ExportStep>> { None }
    /// Level emitter: whether it emits, from what the network holds of its key (every stack with no key; fuzzy
    /// matches with a card) and whether it emitted last (saved). None: AE2's level rule.
    fn emits(&self, _part: &PartView<'_>, _held: i64, _was_on: bool) -> Option<bool> { None }
}

/// Gives a registered host of kind StorageBus, ExportBus, LevelEmitter or FormationPlane its logic. Refused for any
/// other id or kind, and for a second, different logic; the same logic again is Ok.
pub fn register_bus_logic(id: &'static str, logic: &'static dyn BusLogic) -> Result<(), ApiError>;

// Hooks (pub(crate)); None / false / AE2's value with nothing registered:
pub(crate) fn bus_logic(block: &str) -> Option<&'static dyn BusLogic>;
pub(crate) fn part_view<'a>(block: &'a str, fields: &'a mod_api::Fields) -> PartView<'a>;
pub(crate) fn setting_declared(block: &str, key: &str) -> bool;
```

```rust
// src/api/menu.rs — client side
/// Asks the server to write `value` (≤ 256 bytes, no '\n') into setting `key` of the open part screen.
/// Wire: `set <key>\n<value>` on `ae2:part` (crate::parts::NET_PART).
pub fn send_part_setting(key: &str, value: &str);
/// The open part screen's setting as last streamed (`s <key> <value>` line); None before the first stream.
pub fn client_part_setting(key: &str) -> Option<String>;       // -> crate::part_screens::client_setting
/// The open screen's menu data slots as last drawn (bus_data's 9 or emitter_tick's 5).
pub fn client_screen_data() -> Vec<i32>;                         // -> crate::craft_screens::screen_data
/// AE2's part toolbar button ids (parts.rs:34-50), for addon part screens.
pub const PART_REDSTONE: i32 = crate::parts::BTN_REDSTONE;  // and PART_SCHEDULE, PART_FUZZY, PART_CLEAR,
// PART_PARTITION, PART_REPORT, PART_EXTRACT_FILTER, PART_ACCESS, PART_EMIT_MODE, PART_PLACE, PART_BACK (= BACK)
```

Stubs this lane adds (bodies give AE2's answer, the owning lane fills them in):
`src/planes.rs`: `pub(crate) fn active_plane_tick(host: &mut dyn ServerHost, pos: Pos, block: &str, fields: &mut Fields,
active: bool) -> Option<u32> { None }`. `src/part_screens.rs`: `pub(crate) fn client_setting(key: &str) -> Option<String>
{ None }`. `src/craft_screens.rs`: `pub(crate) fn screen_data() -> Vec<i32> { Vec::new() }`. The last one is also a
stub-only edit to a file `eae3-core-screens` owns.

Tests: the empty registry gives `bus_logic == None` and `setting_declared == false`; `register_bus_logic` refuses
an unregistered id, an `ImportBus`, and a second different logic; the new kinds' `base_of`/`menu_of`; a `PartView`
over test fields reads `x:` settings, ghosts and cards; the `PART_*` ids are AE2's.

### 3.2 `eae3-core-bus` — `src/parts.rs` only

| Site | After |
|---|---|
| `:232-244` `config_cells` | First: `if let Some(c) = bus_logic(block).and_then(\|l\| l.config_cells(cards(block, fields, "ae2:capacity_card"))) { return c; }` |
| `:250-276` `BusFilter` | New field `rule: Option<Arc<dyn KeyRule>>` (Default None; `Clone` keeps the Arc). `allows`: with a rule, `rule.is_empty()` → true, otherwise `host_do(\|h\| rule.allows(&*h, key)) != inverted`. `prefers`: with a rule, `!inverted && !is_empty && host_do(prefers)`. `host_do` is the same per-call host the live moves at `:1045-1058` use. Outside a storage call no move happens. |
| `:282-294` `bus_filter` | Takes `host: &dyn Host`; `rule` = `storage_rule(host, &part_view(block, fields))` for `Kind::StorageBus` with a logic, else None. Caller `:390`. |
| `:1036-1060` `ExtStore::insert` | With a rule: `amount = amount.min(rule.insert_cap(what, cache.total(what)))` (items or fluids cache, `ext_cache.rs:332`); 0 → 0. |
| `:1062-1085` `extract`, `:1087-1100` `available_stacks` | With a rule, `rule.shows(key, total)` gates extract and each listed key. |
| `:1126` `open_externals` | `crate::api::hosts::base_of(block) != "ae2:storage_bus"`. |
| `:443` `bus_data` | `base_of(block) == "ae2:formation_plane"`. |
| `:383-427` `tick` | `Kind::StorageBus` whose base is `ae2:formation_plane` and that has a logic: `crate::planes::active_plane_tick(..)` replaces `storage_bus_tick`, and its wait requests the next tick as there. AE2's own plane is unchanged. |
| `:530-583` `io_bus` export | With `bus_logic(block)` and `export_steps(host, &view, net)` = `Some(steps)`. `net` is `storage::contents(host, Scope::Grid(pos), None)` only when `wants_network()`, else `&[]`. The steps replace `keys`, and the `schedule` rotation applies to them. `Key(k)` runs the existing per-key body without fuzzy. `Batch` runs a new `export_batch`: `want` = `batch` (or the largest multiple of `batch` within the remaining ops × unit when `many`). Simulate the network extract and the target insert (`fits`, `:749`, in an aborted transaction), floor both to multiples of `batch`, then do the real move. `moved += max(1, n / unit)`. |
| `:1277-1334` `emitter_tick` | With a logic: `held` is the configured key's amount (fuzzy sum with a card) or, with no key, the sum of every stack. `was_on` = NBT `emit_on`. `on = active && logic.emits(view, held, was_on).unwrap_or(false)`. Save `emit_on`. AE2's `below` flip is not applied (the logic reads `flag("below")`). |
| `:1350-1352` `is_signal_block` | `matches!(base_of(block), …)`. |
| `:2102-2131` ghost cells | `let amounts = interface \|\| bus_logic(block).is_some_and(\|l\| l.config_amounts())`. It uses the interface arms (count of the held stack, wheel ±1, right-click ±1; fluids 1000). |
| `:2160-2189` `BTN_PARTITION` | With `config_amounts`, each cell's amount is the container's total of it (precise partition). |
| `:2212-2226` `from_client` | Also `set <key>\n<value>` (cap 320 bytes for this form). It needs the viewer's open part (`viewer_for_button`), `setting_declared(block, key)`, a value of 256 bytes or less and no newline. The pair is queued in `PartState.settings: HashMap<(dim, Pos), Vec<(String, String)>>`, then `ticks::wake`. `tick` writes the queued pairs into `fields.nbt["x:<key>"]` before anything else. |
| `:2265-2320` `stream` | After `level`, one `s <key> <value>` line per declared setting that is set; `:2294` uses `base_of(&block) == "ae2:storage_bus"`. |

Tests: an empty registry keeps `config_cells`, `bus_filter`, the export keys and the emitter answer for AE2's parts
(the existing tests pass unchanged). A test logic's `config_cells` gives 63/18+9n. A test rule caps an insert at
`config − stored` and hides a key by `shows`. `export_batch` moves 0 when less than one batch fits, exactly
`batch` when `!many`, and `3 × batch` of 3.5 batches when `many`. The `set` line is refused for an undeclared key, a
257-byte value and a value with a newline. `emit_on` round-trips.

### 3.3 `eae3-core-plane` — `src/planes.rs` only

- `:39` `placed`: `crate::api::hosts::base_of(&block)` for the formation plane check (the active plane keeps its
  owner for its fake player).
- `:451` stays raw on purpose: an active plane is not a storage (upstream's has no `IStorageProvider`). Add a comment.
- Refactor `open_formations`' per-plane body (`:450-473`) into `fn formation_at(host, level, dim, pos) ->
  Option<Formation>` (no behaviour change for AE2's plane).
- Fill `active_plane_tick`. It keeps a rate and due tick like `io_bus` (5..=60, 2 faster after a success, 1 slower
  otherwise, the slowest when inactive). It needs `active`. In place mode (`drop_items == 0`) the block in front must
  be air, the same check as `Formation.open`. The steps come from `logic.export_steps` (the addon walks config or
  network). For each `Key(k)`: `n` = 1 unit (`amount_per_unit`) in place mode, otherwise
  `[1, 8, 32, 64, 96][speed] × amount_per_operation`. Extract `n` from the network (`storage::extract`), then
  `formation_at(..).insert(k, got, Modulate)` and `close_formation`. Put the rest back (`storage::insert`) and stop
  at the first success.

Tests: `formation_at` matches `open_formations`' entry for AE2's plane; a test logic plane with a cobblestone step,
air in front and a stocked fake network places one block and returns none (unit test over `Formation::insert`).

### 3.4 `eae3-core-screens` — `src/part_screens.rs`, `src/craft_screens.rs`, `src/submenu.rs`

- `src/part_screens.rs:585-622` `from_server`: parse `s <key> <value>` into a client map (cleared with the ghosts);
  fill `client_setting`.
- `src/craft_screens.rs:301`, `:355`, `:402`: before calling the `PartScreen` function, store `data` in a client
  static that `screen_data()` returns.
- `src/submenu.rs:112`: `SET_STOCK` also for `crate::api::hosts::bus_logic(block).is_some_and(|l|
  l.config_amounts())`. Check that `set_stock` (`:779-783`) writes the amount into the part's ghosts for a
  non-interface part. If it is interface-only, generalise it to any `parts::kind` part with ghosts.

Tests: a streamed `s oreExp #c:ingots` reads back, and an old stream with no `s` lines still parses. `screen_data`
returns the last draw's slots. `takes(SET_STOCK)` is false for AE2's storage bus and true for a test logic with
amounts.

## 4. Addon lanes (in parallel after `eae3-seam-api`; the bus lanes also need `eae3-filter`, §4.1)

Cross-lane contract (`eae3-integrate` adds the `mod` lines):

```rust
// crate::addons::extendedae::filter         (src/addons/extendedae/filter/mod.rs)
pub(crate) struct TagExpr;                 // compiled TagExpParser expression
impl TagExpr { pub(crate) fn compile(src: &str) -> TagExpr; pub(crate) fn is_blank(&self) -> bool;
               pub(crate) fn matches(&self, tags: &[String]) -> bool; }
pub(crate) struct TagList;                 // TagPriorityList(white, black), memoised per key id
impl TagList { pub(crate) fn new(white: &str, black: &str) -> TagList; pub(crate) fn is_empty(&self) -> bool;
               pub(crate) fn listed(&self, host: &dyn mod_api::Host, key: &crate::api::AeKey) -> bool; }
pub(crate) struct ModList;                 // ModPriorityList
impl ModList { pub(crate) fn new(src: &str) -> ModList; pub(crate) fn is_empty(&self) -> bool;
               pub(crate) fn listed(&self, key: &crate::api::AeKey) -> bool; }
pub(crate) fn forget();                    // drops memo caches (level load, data reload)

// crate::addons::extendedae::storage_bus    (src/addons/extendedae/storage_bus/mod.rs)
pub(crate) const TAG_STORAGE_BUS_MENU: &str = "extendedae:tag_storage_bus";      // and MOD_, PRECISE_
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
// crate::addons::extendedae::export_bus     (src/addons/extendedae/export_bus/mod.rs)
pub(crate) const TAG_EXPORT_BUS_MENU: &str = "extendedae:tag_export_bus";        // and MOD_, PRECISE_, THRESHOLD_
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
// crate::addons::extendedae::threshold      (src/addons/extendedae/threshold/mod.rs): emitter + active plane
pub(crate) const THRESHOLD_LEVEL_EMITTER_MENU: &str = "extendedae:threshold_level_emitter";
pub(crate) const ACTIVE_FORMATION_PLANE_MENU: &str = "extendedae:active_formation_plane";
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
```

Part ids come from `mod.rs` consts that `eae3-integrate` adds (§6); until then each lane declares
`const ID: &str = "extendedae:<id>";` privately and integrate swaps them. Every part registers
`HostSpec::new(id, kind).with_menu(MENU).with_extra_cards(CARDS)` and `register_bus_logic(id, &LOGIC)`. It registers
its screen with `register_part_screen(MENU, …)` (and `register_screen_input` for text boxes). Cards AE2's base takes
but upstream's part does not are listed with limit 0 (`extra_card_limit` overrides, `src/api/hosts.rs:662`).

### 4.1 `eae3-filter`: `src/addons/extendedae/filter/**`

- `TagExpr`: a port of `TagExpParser`. `&&`→`&`, `||`→`|`; whitespace removed. Tokens are tag, `!` (unary, prec 3,
  right), `&` (2), `^` (1), `|` (0), and parentheses; shunting-yard to RPN. A tag token matches when any tag string
  of the key equals it or matches the `*` wildcard (`*` → any run). The other regex characters are literal. A blank
  or invalid expression matches nothing. Keep a 512-entry compile cache keyed by the washed text.
- `TagList::listed`: both blank → true (`isEmpty`). The key's tag strings are, for items,
  `host.tags().item_tags(item)` plus the item id itself, as upstream adds `unwrapKey` (F-10 covers the block's tags).
  For fluids, see F-11. The result is `white.matches && !black.matches` when white is not blank, else
  `!black.matches`. Memoise per `(white, black, key id)` in a bounded map (upstream memoises per primary key).
- `ModList`: split on spaces and commas, trimmed, empties dropped. A key is listed when its namespace is in the set
  (F-12: no mod display names).
- Unit tests: upstream precedence (`a|b&c` = `a|(b&c)`), `!a&b`, `a^b`, parentheses, the wildcard `c:ingots/*`,
  unbalanced `(` → nothing, blank both → everything, whitelist and blacklist combined, mod list
  `"minecraft, ae2"`.

### 4.2 `eae3-storage-buses`: `src/addons/extendedae/storage_bus/**`

Three `HostKind::StorageBus` parts. Settings, rules and screens:

| Part | Settings | Cards (extra; others 0) | Rule | Screen (upstream `screens/*.json`) |
|---|---|---|---|---|
| `tag_storage_bus` | `oreExp`, `oreExp2` | inverter 1, void 1; capacity 0, fuzzy 0 | `TagList`; `prefers` = `!is_empty && listed` | 176×207 `extendedae:gui/tag_storage_bus`; two 160×26 text boxes at (8, 26) and (8, 66); the whitelist/blacklist labels and the three syntax lines (`…desc.01-03`); toolbar access, storage filter, filter-on-extract; priority tab; 2 card slots |
| `mod_storage_bus` | `modid` | inverter 1, void 1; capacity 0, fuzzy 0 | `ModList` | `extendedae:gui/mod_storage_bus`; one box (`mod_storage_bus.tooltip`) |
| `precise_storage_bus` | `storageMode` (`0..=5`) | capacity 5, void 1; fuzzy 0, inverter 0 | `config_amounts` true; `config_cells(c)` = `(63, 18 + 9c)`; listed = config amount > 0; `insert_cap` = `amount − stored`; `shows` per `StorageMode` | `extendedae:gui/precise_storage_bus`; AE2's storage bus config grid with amounts (`client_config`, `open_set_amount`), a mode button cycling the six `precise_storage_bus.*` labels |

Text boxes send `send_part_setting` when the screen closes and on Enter (upstream writes on `removed`). The rules are
built from `PartView::setting`. Menu data: `client_screen_data()` (AE2's 9 storage-bus slots). Menu json
`data/extendedae/sunrise/menu/<menu>.json` is `{"slots": 2|2|4, "data_slots": 9}` (content lane, §4.5).
Unit tests: each rule's `allows`, `insert_cap`, `shows` for every `StorageMode`; specs and card tables.

### 4.3 `eae3-export-buses`: `src/addons/extendedae/export_bus/**`

| Part | Kind / speed | Settings | Cards (extra; others 0) | `export_steps` |
|---|---|---|---|---|
| `tag_export_bus` | `ExportBus`, 1 | `oreExp`, `oreExp2` | redstone 1, speed 4; capacity 0, fuzzy 0, crafting 0 | `wants_network`; `Key(k)` for each network key that `TagList` lists, in list order |
| `mod_export_bus` | `ExportBus`, 1 | `modid` | as tag | `ModList` |
| `precise_export_bus` | `ExportBus`, 8 | `mode` (0 EXACT, 1 BATCH) | capacity 5, redstone 1, crafting 1, speed 4; fuzzy 0 | `config_amounts`; `config_cells(c)` = `(63, 18 + 9c)`; `Batch { key, batch: amount.min(64 × unit), many }` per set cell; `many = if redstone card { flag("redstone") != 2 } else { mode == BATCH }` (upstream `useExactAmount`: pulse mode is exact) |
| `threshold_export_bus` | `ExportBus`, 1 | `cmod` (0 GREATER, 1 LOWER) | capacity 5, redstone 1, speed 4; fuzzy 0, crafting 0 | `wants_network`; `config_amounts`; `config_cells` as precise; `Key(k)` per set cell whose network amount is `>= amount` (GREATER) or `<= amount` (LOWER) |

Screens: tag and mod export reuse the storage lane's text-box layout with their own titles (upstream
`tag_export_bus.json`, `mod_export_bus.json` use the same textures). Precise and threshold are AE2's I/O bus screen
with a 63-cell expandable grid with amounts and one mode button (`precise_export_bus.{exact,batch}`,
`threshold_export_bus.{greater,lower}`), plus the redstone, scheduling and crafting toolbar from
`client_screen_data`. Unit tests: the step lists for each part, the `useExactAmount` table, and that the 64-unit cap
applies to fluids as 64 000 mB.

### 4.4 `eae3-threshold`: `src/addons/extendedae/threshold/**`

- `threshold_level_emitter`, `HostKind::LevelEmitter`. Settings `upperValue`, `lowerValue` (decimal i64 ≥ 0).
  Cards: fuzzy 1, crafting 0. `emits(part, held, was_on)`: `lower > upper` → `Some(false)`. Let `flip = flag("below")
  != 0`, `current = flip != was_on`, and `active = if current { held >= lower } else { held >= upper }`; then
  `Some(flip != active)` (upstream `isLevelEmitterOn`/`checkState`). Screen: `extendedae:gui/threshold_level_emitter`.
  It has two number boxes (upper, lower; `threshold_level_emitter.{upper,lower}`) sent with `send_part_setting`, the
  emit-mode button (`PART_EMIT_MODE`), the fuzzy button with a card, the config cell (cell 0), and 1 card slot.
- `active_formation_plane`, `HostKind::FormationPlane`. Cards: fuzzy 1, inverter 1, speed 4, capacity 5. Its
  `config_cells(c)` is `(63, 18 + 9c)`, keys only. `export_steps`: without an inverter, `Key` per set cell. With
  fuzzy, each network key that `fuzzy_equals` the cell (`wants_network` when fuzzy or inverter). With an inverter,
  each network key not in the cells. Screen: AE2's formation plane screen (title
  `gui.expatternprovider.active_formation_plane`, place-block toggle `PART_PLACE`, fuzzy, 63-cell grid), priority tab.
- Unit tests: the hysteresis truth table (off→on at `upper`, on→off below `lower`, `below` inverted, insane bounds);
  plane steps for whitelist, fuzzy and inverter.

### 4.5 `eae3-content`: `assets/extendedae/**`, `data/extendedae/**`, `data/minecraft/tags/block/mineable/pickaxe.json`

**Textures (byte for byte):** `textures/part/{tag,mod,precise}_storage_bus_base.png`,
`{tag,mod,precise,threshold}_export_bus.png`, `threshold_level_emitter_{on,off}.png`,
`active_formation_plane{,_on}.png` (+ `.mcmeta`) → `assets/extendedae/textures/block/part/`;
`assets/ae2/textures/guis/{tag,mod,precise}_storage_bus.png`, `threshold_level_emitter.png` →
`assets/extendedae/textures/gui/`.

**Models and blockstates:** per bus, `models/block/part/<id>{,_item}.json` with parent
`ae2:block/hz_part/{storage,export}_bus{,_item}` and `front` = the part texture (as Slice 1's
`ex_export_bus.json`). Each bus also gets `blockstates/<id>.json`, a copy of AE2's
`assets/ae2/blockstates/{storage,export}_bus.json` with the front model swapped and the `_status_*` models kept, as
`ex_export_bus_part.json`. The emitter copies `ae2:block/hz_part/level_emitter_{on,off}` with `emitter` swapped. The
plane copies the 16 `formation_plane_{on,off}_*` models with the plane texture swapped. `items/<id>.json` ×9.

**Sunrise data:** `sunrise/block/<id>.json` copies `data/ae2/sunrise/block/{storage_bus,export_bus,level_emitter,
formation_plane}.json`. `sunrise/menu/<menu>.json` ×9: storage buses `{"slots": 2|2|4, "data_slots": 9}`, export
buses `{"slots": 4|4|5|5, "data_slots": 9}`, emitter `{"slots": 2, "data_slots": 5}`, plane
`{"slots": 5, "data_slots": 9}`. Also loot tables, the pickaxe tag, and the creative tab (+9 ids).

**Recipes** (`data/extendedae/recipe/`, upstream names; `R` is the redstone tag AE2's Sunrise recipes use):

| File | Pattern / ingredients | Result |
|---|---|---|
| `tag_storage_bus.json` | ` L `,`RBR`,` K ` — L `ae2:logic_processor`, R redstone, B `ae2:storage_bus`, K `minecraft:book` | `tag_storage_bus` |
| `tag_export_bus.json` | same, B `ae2:export_bus` | `tag_export_bus` |
| `mod_storage_bus.json` | ` C `,`RBR`,` K ` — C `ae2:calculation_processor`, B `ae2:storage_bus` | `mod_storage_bus` |
| `mod_export_bus.json` | same, B `ae2:export_bus` | `mod_export_bus` |
| `threshold_level_emitter.json` | `RER`,` C ` — R `minecraft:redstone_torch`, E `ae2:level_emitter`, C `ae2:calculation_processor` | `threshold_level_emitter` |
| `active_formation_plane.json` | shapeless `ae2:formation_plane`, `ae2:export_bus`, `ae2:engineering_processor` | `active_formation_plane` |
| `pre_bus.json` | `PBP` — B `extendedae:ex_export_bus_part`, P `ae2:calculation_processor` | `precise_export_bus` |
| `precise_storage_bus.json` | `PBP` — B `ae2:storage_bus`, P `ae2:calculation_processor` | `precise_storage_bus` |
| `threshold_export_bus.json` | `LCE` — L `ae2:level_emitter`, C `ae2:logic_processor`, E `ae2:export_bus` | `threshold_export_bus` |

**Lang** (`assets/extendedae/lang/en_us.json`, upstream text, `item.expatternprovider.*` → `item.extendedae.*` and a
matching `block.extendedae.*`): the nine names (upstream lines 43-52); `gui.expatternprovider.{tag_storage_bus*,
tag_export_bus, mod_storage_bus*, mod_export_bus, precise_storage_bus*, precise_export_bus*, threshold_export_bus*,
threshold_level_emitter*, active_formation_plane}` (lines 111-136, 156-162) kept under `gui.expatternprovider.`, as
Slice 2 kept its `gui.` keys.

## 5. Lane order

```
eae3-seam-api ──► eae3-core-bus     ┐
                  eae3-core-plane   │
                  eae3-core-screens ├──► eae3-integrate ──► eae3-ingame
                  eae3-filter ──► eae3-storage-buses ∥ eae3-export-buses
                  eae3-threshold    │
                  eae3-content      ┘
```

Ten lanes, each with 1-4 owned paths, and no file shared between lanes. `eae3-filter` is small and lands on
`int/eae3` before the two bus lanes branch from it.

## 6. Integration (`eae3-integrate`)

`src/addons/extendedae/mod.rs`:

1. `pub(crate) mod filter; pub(crate) mod storage_bus; pub(crate) mod export_bus; pub(crate) mod threshold;`
2. Nine id consts (documented "slice 3a"): `TAG_STORAGE_BUS`, `MOD_STORAGE_BUS`, `PRECISE_STORAGE_BUS`,
   `TAG_EXPORT_BUS`, `MOD_EXPORT_BUS`, `PRECISE_EXPORT_BUS`, `THRESHOLD_EXPORT_BUS`, `THRESHOLD_LEVEL_EMITTER`,
   `ACTIVE_FORMATION_PLANE`. Put them into `SLICE_IDS[2]` (`:45`), replace the lanes' private ids, and extend
   `namespace_and_ids_are_consistent`.
3. `register_slice3` (`:76`): `storage_bus::register`, `export_bus::register`, `threshold::register`.
4. `client_forget` (`:72`) also calls `filter::forget()`.

Then `cargo test`, `cargo sunrise-mod check`, and update `PARITY.md` rows for the nine items (to `untested`, then to
`Same` on in-game evidence).

## 7. Scope and remaining sub-slices

| Slice | Ids |
|---|---|
| **3a (this)** | `tag_storage_bus`, `mod_storage_bus`, `precise_storage_bus`, `tag_export_bus`, `mod_export_bus`, `precise_export_bus`, `threshold_export_bus`, `threshold_level_emitter`, `active_formation_plane` |
| **3b** Extended machines and storage | `ex_drive`, `drive_upgrade`, `ex_molecular_assembler`, `ex_inscriber`, `ex_charger`, `ex_io_port`, `crystal_fixer`, `caner`, `circuit_cutter`, `ingredient_buffer` (needs machine host kinds, drive slot seams, parallel machine processing) |
| **3c** Assembler matrix | `assembler_matrix_{frame,wall,glass,pattern,crafter,speed}` (multiblock cluster rule + crafting threads) |
| **3d** Wireless and tools | `wireless_connect`, `wireless_hub`, `wireless_tool`, `wireless_advanced_tool`, `me_packing_tape`, `package`, `pattern_modifier`, `ex_crafting_terminal`, `wireless_ex_ct`, `wireless_ex_pat` (one wireless item-host seam, `eae2.md` D-4) |
| **3e** Misc | `oversize_interface`, `silicon_block`, `fishbig` (`PARITY.md` places `silicon_block` in 3e, not 3b) |
| **D-1 blocked** | `ex_pattern_provider_part`, `ex_interface_part`, `oversize_interface_part` and their conversion recipes (cable-bus slot cap) |
| **Never** | the EMC interface, buses and upgrades (ProjectE/AppliedE) |

## 8. In-game tests (`eae3-ingame`: `tests/addons/extendedae/ingame.sh`)

Replace the trailing `section "extendedae: slice 3 …"` skip (`ingame.sh:582-583`) with Slice 3a sections. Use the
Slice 1 fixture (`me_network 24 100 0`), `eae_bus_cell`, `me_insert`, `me_count`, `eae_count`, `eae_open_up`, and a
new free cable row at `z = 14..20`. Fill the network with 64 each of `minecraft:iron_ingot`, `minecraft:gold_ingot`,
`minecraft:cobblestone` and `minecraft:oak_log`, plus `ae2:certus_quartz_crystal`.

1. **Tag storage bus.** Put `extendedae:tag_storage_bus` on a cable facing a chest. Open it (`c menu` names
   `extendedae:tag_storage_bus`), type `c:ingots` in the whitelist box, close. `data get block` shows
   `x:oreExp: "c:ingots"`. `me_insert minecraft:iron_ingot 16` lands in the chest (`eae_count` 16);
   `me_insert minecraft:cobblestone 16` does not. Blacklist `c:ingots/gold`, and gold now stays out. Wildcard
   `c:ingots/*` passes iron.
2. **Mod storage bus.** Set `modid` to `ae2`. `ae2:certus_quartz_crystal` goes into its chest and `minecraft:*` does
   not.
3. **Precise storage bus.** Config iron ×10. Inserting 64 iron puts 10 in its chest and the rest elsewhere. Mode
   `GREATER`: with 10 in the chest and the threshold 10, the network lists none of that chest's iron; with `EQUAL`, it
   does.
4. **Tag / mod export buses.** A tag export bus with `c:ingots` fills an empty chest with iron and gold only (64+ after
   200 ticks, no cobblestone); a mod export bus with `ae2` exports only AE2 items.
5. **Precise export bus.** Config cobblestone ×7, EXACT: after one run the chest holds exactly 7 (or a multiple of 7
   after several runs). BATCH with 4 speed cards: each run moves a multiple of 7.
6. **Threshold export bus.** Config oak log ×32, GREATER: with 64 in the network it exports until 32 remain (it
   stops at `me_count` ≤ 31). LOWER: no export while the count is above 32.
7. **Threshold level emitter.** Key iron, upper 40, lower 20. With 64 iron, `redstone` reads 15 at the emitter. Extract
   to 30: still 15 (hysteresis). Extract to 19: 0. Insert to 30: 0; to 40: 15. Emit mode flipped inverts these.
8. **Active formation plane.** Config cobblestone, place mode, air in front: a cobblestone block appears and
   `me_count` drops by 1. Drop mode with 1 speed card: 8 cobblestone items land in front per tick of work. Inverter
   with config cobblestone: it places something other than cobblestone.
9. **Persistence.** After `kit_relaunch`: each part keeps its id, `x:` settings, ghosts with amounts, and the
   emitter's state (`emit_on`).
10. **Recipes.** `skip` with the Slice 2 reason (no recipe-craft command) for the nine recipes.

## 9. Findings (recorded, not acted on unless a lane above owns it)

- **F-10:** Upstream's tag list also includes a block item's **block** tags. The SDK lists an item's tags
  (`Tags::item_tags`) but has no block-tag list, only `block_in_tag` per tag. Exact block tags could be checked one by
  one, but wildcards cannot. PARITY `deliberate difference` unless the SDK grows `block_tags`.
- **F-11:** Fluids have `fluid_in_tag` only, no list. `TagList` checks each literal (non-wildcard) tag token with
  `fluid_in_tag`, and a wildcard token matches no fluid tag. PARITY note.
- **F-12:** Upstream's mod list also matches the mod's display name (`Platform.getModName`). Sunrise has no mod
  display name lookup, so only ids match. PARITY `deliberate difference`.
- **F-13:** Upstream's precise storage bus upgrade slot count is AE2's `UpgradeablePart` default. This spec assumes 4;
  `eae3-storage-buses` checks AE2 15.4 and records the value.
- **F-14:** Text settings are written when the screen closes (upstream `removed`), so two players editing the same
  part race. The last close wins, as upstream.

## 10. Open decisions (recommended option first)

- **D-1 Seam amendment (API 1.3).** (a) Approve `eae3-seam-api` (§3.1) as a serial lane, followed by three disjoint
  core lanes. (b) One serial seam lane doing api + parts + planes + screens (slower, same surface). (c) Skip the
  `BusLogic` trait and give each part a bespoke `HostKind` (`TagStorageBus`, …): more variants, ExtendedAE logic in
  AE2's core.
- **D-2 Slice size.** (a) All nine in 3a. (b) Split: 3a-1 tag/mod buses, threshold emitter and active plane; 3a-2
  precise storage/export and threshold export (the amount-config and batch work). That saves no seam: `BusLogic`
  carries both.
- **D-3 Setting wire.** (a) `set <key>\n<value>` on AE2's `ae2:part` channel, validated by the core (§3.2). (b) An
  addon payload channel (`extendedae:bus`, as `merequester:ui` does) plus a `pub fn set_part_setting` server API;
  more surface, and the addon then needs its own viewer checks.
- **D-4 Tag-filter host access.** (a) `KeyRule::allows` gets the storage call's host through `ext_cache::host_do`,
  as the live moves do, with per-key memoisation in the addon. (b) Pre-resolve tags for every key the container and
  network hold at each tick into a set: no host in the store, but O(keys) work per tick per bus.
- **D-5 Screens.** (a) Addon-drawn screens through `register_part_screen` plus the `client_screen_data` and
  `client_part_setting` accessors. (b) Teach `part_screens.rs` an "extended" storage/export layout: ExtendedAE UI in
  AE2's core (rejected in Slice 2, `eae2.md` D-2).
