# ME Requester — Slice 2 Spec (`mr2`): the Requester Terminal

Port of AlmostReliable's **ME Requester** (`1.20.1-forge` @ `411e55d`, v1.2.1, LGPL-3.0-only), **Slice 2: the ME
Requester Terminal** (`merequester:requester_terminal`). Upstream classes mirrored: `terminal/RequesterTerminalPart`
(an `AbstractDisplayPart`, copied from AE2's `PatternAccessTerminalPart`), `terminal/RequesterTerminalMenu` (copied from
`PatternAccessTermMenu`), `client/RequesterTerminalScreen`, `client/abstraction/AbstractRequesterScreen`,
`client/abstraction/RequesterReference`, `requester/RequesterBlockEntity.getTerminalName` / `getSortValue`.

All `file:line` anchors are to `main` @ `f128bdb`. Slice 1 (`mr1.md`) stays as it is: the `merequester:requester`
menu, its payload channel `merequester:ui` and its grammar do not change.

## 0. Rules for every lane

1. The rules of `mr1.md` §0 hold: code under `src/addons/merequester/**` reaches `crate::` only through
   `crate::api::*` or `crate::addons::*`, never `super::super` (test `addons_reach_ae2_only_through_api`,
   `src/addons/mod.rs`).
2. Each lane edits only the files it owns (§2). No lane but `mr2-integrate` edits `src/addons/merequester/mod.rs`.
3. Every signature in §4 is fixed. A lane fills in bodies and may add private items and tests; a change to a
   shared signature goes back to the coordinator.
4. Sizes below are lines of Rust (or JSON/Markdown) only.

## 1. Target end state (what a player sees)

1. A **ME Requester Terminal** item (`merequester:requester_terminal`), crafted shapeless from an illuminated panel
   (`#ae2:illuminated_panel`), a logic processor and an ME Requester.
2. Used on a cable bus side it becomes a part there; used on a plain cable or block it stands as a flat part block
   beside it (as AE2's pattern access terminal does on Sunrise). Either way it is a display part: one channel,
   0.5 AE/t, AE2's display model depth, light 9 while powered, off / on / has-channel models.
3. A right-click (not sneaking) opens the **ME Requ. Terminal** screen: 195 wide, six list rows, a search box and the
   player inventory. It lists every **active** `merequester:requester` on the terminal's grid (upstream
   `grid.getActiveMachines(RequesterBlockEntity.class)`), grouped under a header row per display name (the anvil
   name, else "ME Requester"); names sorted; within a name, requesters by `getSortValue`; under the header every
   request row of every requester of that name.
4. Each request row works as in the requester's own screen: toggle, ghost key, amount, batch, submit (button and
   Enter), status icon and tooltip, locked while `LINK` / `EXPORT`.
5. The search box (focused on open) filters requesters by their display name or the name of any requested
   item or fluid (lowercase substring); right-click clears it; a leading space is ignored.
6. With no requester to show (none on the grid, all filtered out, or the terminal offline) the list shows
   "No ME Requesters found!".
7. Edits made in the terminal reach the requester at once (its own open screens update) and drive its autocrafting.
   Status changes of listed requesters show in the terminal within 10 ticks.
8. The screen closes beyond 8 blocks of the terminal, when the terminal part is removed, or on a dimension change.

## 2. Node order and file ownership

```
mr2-spec (this) ──► mr2-seam (serial) ──► mr2-terminal ┐
                                         mr2-ui       ├─► mr2-integrate ──► mr2-ingame
                                         mr2-compat   ┘
```

| Node | Owns (edits or creates) | Rust size |
|---|---|---|
| `mr2-seam` | `src/api/hosts.rs`, `src/api/device.rs`, `src/api/menu.rs`, `src/devices.rs`, `src/bus.rs`, `src/lib.rs`, `docs/addon-api.md`, `src/addons/merequester/block/mod.rs` | ~330 incl. tests |
| `mr2-terminal` | `src/addons/merequester/terminal/mod.rs` | ~380 incl. tests |
| `mr2-ui` | `src/addons/merequester/ui/mod.rs`, `src/addons/merequester/ui/terminal.rs` | ~950 incl. tests |
| `mr2-compat` | `src/addons/merequester/compat/mod.rs`, the new files of §5.3, `assets/merequester/lang/en_us.json`, `data/minecraft/tags/block/mineable/pickaxe.json`, `assets/ae2/ae2guide/merequester/**` | ~120 (tests only) |
| `mr2-integrate` | `src/addons/merequester/mod.rs`, `docs/addons/merequester/README.md` | ~10 |
| `mr2-ingame` | `tests/addons/merequester/ingame.sh`, `docs/addons/merequester/evidence/mr2/**`, `docs/addons/merequester/PARITY.md` | — |

`mr2-seam` lands first because three lanes compile against it. The three parallel lanes share no file. `mr2-ui`
and `mr2-terminal` call each other only through the signatures in §4.

## 3. Findings that shape the design (evidence)

| # | Finding | Evidence | Design answer |
|---|---|---|---|
| F1 | `HostKind` has no display/terminal part; a part variant gets only `register_part_items`, so a flat (standalone) part block would have no block entity and never join a grid. | `src/api/hosts.rs:226-240`, `:287-301`; flat parts are blocks beside the cable: `tests/ae2/storage_devices.sh:207-210` | `HostKind::TerminalPart` (seam S1) registers both forms. |
| F2 | No addon hook takes a part's use: `bus::use_cell` opens only AE2 menus (`MENU_BLOCKS`/`has_screen`), `devices::use_block` the same for the flat form; monitors are special-cased the same way. | `src/bus.rs:1673-1681`, `:1774-1784`; `src/devices.rs:361-386`, `:388-410` | `hosts::register_part_use` + four call sites (seam S2). |
| F3 | The API names no grid; `GridStatus` has only `online`/`active`. AE2's own access terminal compares grid indices. | `src/api/storage.rs:19-26`; `src/access_term.rs:112-115`, `:153-154`, `:218` | `device::same_grid` (seam S3). |
| F4 | Nothing tells an addon a part was removed; a menu's `menu_still_valid` gets no host. | SDK `hooks/menu_still_valid.rs`; `src/addons/merequester/ui/mod.rs:352-357` | `device::node_block` (seam S3) read from the server tick. |
| F5 | Addons get no server tick for an open menu (AE2's terminals refresh from `player_tick_post`). Upstream refreshes in `broadcastChanges`. | `src/lib.rs:696-708`; upstream `RequesterTerminalMenu.broadcastChanges` | `menu::register_server_tick` (seam S4). |
| F6 | Addon screens get keys, chars and ticks but no mouse wheel. | `src/api/menu.rs:656-708`; `src/lib.rs:967-980` | `menu::register_screen_scroll` (seam S4). |
| F7 | A blockless mod menu has no quick-move hook (`menu_quick_move` is a block-entity hook), so upstream's `transferStackToMenu` (shift-click a stack into the first free request) has nowhere to run. | SDK `hooks/menu_quick_move.rs` | Not in slice 2: PARITY row `missing`. |
| F8 | AE2's client terminal style (`TerminalStyle` rows) is not exposed through `api::menu`. | `src/api/menu.rs` | Fixed six rows (upstream default height, footer at y 133); PARITY row `missing`. |
| F9 | Requester state survives `/setblock`, explosions and pistons (S6 P2-3 note "for slice 2"). | `docs/ae2-base/s6-multiplayer.md:308-318` | The terminal lists only requesters whose node is **active on the terminal's grid**, so a stale entry is never listed; the leak itself stays recorded, not fixed here. |
| F10 | The brief's `data/merequester/sunrise/item/requester_terminal.json` is not needed: a Sunrise block JSON makes its block item, and neither AE2's `pattern_access_terminal` nor slice 1's requester has an item JSON. | `data/ae2/sunrise/item/` (no terminal parts), `data/merequester/sunrise/` | The block JSON of §5.3 makes the item. |
| F11 | `merequester:requester` is not in `minecraft:mineable/pickaxe` although `mr1.md` §2.4 lists it. | `rg merequester data/minecraft` is empty | Recorded only (slice 1 content). |
| F12 | JEI is engine-blocked on Sunrise Dev `814d486`: no `jei` feature, AE2's own JEI code is not built. | `PARITY.md:503`, `Cargo.toml` (no `[features]`), [sunrise#8081](https://github.com/sunrise-org/sunrise/issues/8081) | No JEI code in slice 2 (§5.3). |

## 4. Shared interfaces (frozen by this spec)

### 4.1 `mr2-seam`: the API additions (`crate::api`)

All additions; nothing existing changes behaviour when nothing registers them. The lane adds a section
"Amendment mr2" to `docs/addon-api.md` listing these items with their Java mirrors.

**S1. `src/api/hosts.rs`: a terminal part kind.**

```rust
pub enum HostKind {
    // ... existing variants unchanged ...
    /// A display part with its own screen (AbstractDisplayPart): AE2 runs it as `ae2:pattern_access_terminal`'s node
    /// (a channel, 0.5 AE/t, light 9 while powered, the display model depth, cable bus placement and the flat part
    /// block). It has no AE2 menu: the addon opens its own through `register_part_use`. `HostSpec.menu` must be None.
    TerminalPart,
}
```

- `base_id` and `base_menu`: `"ae2:pattern_access_terminal"`. `is_part`: true. `slots`: None.
- `validate_host_spec`: `TerminalPart` with `menu.is_some()` → `ApiError::Invalid("terminal part <id> opens its own
  menu through register_part_use")`.
- `register_host` for `TerminalPart` calls **both** `devices::register_device_blocks(r, <path of id>, &[id])` (the
  flat part block, as the block branch does today) and `devices::register_part_items(r, &[id])` (cable bus
  placement). No `declare_storage_for`, no `register_menu`.
- Why `pattern_access_terminal` as base: every `base_of`/`ae2_name` site that matters gives a display part's answer
  (`net.rs:241-251` is_part, `:283` node kind 0.5, `bus.rs:612-618` light 9, `:2325-2335` model depth,
  `ticks.rs:127-140` sleeps), while the access terminal's own behaviour is keyed on the raw id
  (`autocraft.rs:91`, `:1886`, `:2125`, `lib.rs:307`, `bus.rs:1853`), so a variant does not inherit it.

**S2. `src/api/hosts.rs`: part use.**

```rust
/// What a use of a registered terminal part does: `node` is the part's grid node (its own block, or its hosted node
/// on a cable bus), `anchor` the block the player used (the part's block, or the cable bus cell). True: the use was
/// taken (SuccessServer); false: it passes.
pub type PartUseFn = fn(host: &mut dyn ServerHost, player: u128, node: Pos, anchor: Pos) -> bool;

/// Lets `id` (registered with `HostKind::TerminalPart`) take a player's use. Refused for an id not registered as
/// one; the same function again is a no-op; another function for the same id is `AlreadyRegistered`.
pub fn register_part_use(id: &'static str, f: PartUseFn) -> Result<(), ApiError>;

// Hook:
pub(crate) fn part_use(id: &str) -> Option<PartUseFn>;
```

Registry `static PART_USES: Mutex<Vec<(&'static str, PartUseFn)>>`; compare functions by address, as
`register_machine` does (`src/api/mod.rs`, `registering_twice_keeps_one`).

Call sites (no behaviour change while nothing is registered):

| Site | Insert |
|---|---|
| `src/bus.rs:1673-1677` (`use_cell`, after the monitor branch) | `if let Some(f) = crate::api::hosts::part_use(&id) { if sneaking(&*host, click.player) { return None; } return Some(if f(host, click.player, hosted(pos, side), pos) { InteractionResult::SuccessServer } else { InteractionResult::Pass }); }` |
| `src/bus.rs:1774-1783` (`predict_claims`, before `let screen`) | `if crate::api::hosts::part_use(&id).is_some() { return !sneaking(host, click.player); }` |
| `src/devices.rs:388-410` (`use_block`, after the controller branch) | the same as `use_cell` with `node = anchor = pos` and the player's sneak read as at `:415-418` |
| `src/devices.rs:361-385` (`predict_claims`, before `b if has_screen(b)`) | `b if crate::api::hosts::part_use(b).is_some() => !sneak,` |

**S3. `src/api/device.rs`: grid identity and node block.**

```rust
/// Whether the nodes at `a` and `b` in the host's level are on the same grid as of the last rebuild
/// (IGridNode.getGrid() equality): false when either is on none.
pub fn same_grid(host: &dyn Host, a: Pos, b: Pos) -> bool;   // net::device_state(dim, a).0 == (..b).0, both Some

/// The block or part standing at a node position in the host's level (a hosted part by its node position), as
/// AE2's grid walk names it; None for air, nothing, or an unloaded level.
pub fn node_block(host: &dyn Host, pos: Pos) -> Option<String>;   // net::block_id(host, level, pos), empty/air → None
```

**S4. `src/api/menu.rs`: server tick and mouse wheel for addon menus.**

```rust
/// Called on the server for every player every tick (`player_tick_post`); the addon checks its own sessions.
pub type ServerTickFn = fn(&mut dyn ServerHost, u128);
/// Registering the same function twice keeps one.
pub fn register_server_tick(f: ServerTickFn);
pub(crate) fn dispatch_server_tick(host: &mut dyn ServerHost, player: u128);

/// The mouse wheel over a screen of `menu` (vertical delta); true: taken.
pub type ScreenScrollFn = fn(&mut dyn ClientHost, &ScreenView<'_>, f64) -> bool;
/// First registration for a menu wins, as `register_screen_input`.
pub fn register_screen_scroll(menu: &'static str, f: ScreenScrollFn);
pub(crate) fn dispatch_screen_scroll(host: &mut dyn ClientHost, screen: &ScreenView<'_>, dy: f64) -> bool;
```

| Site | Insert |
|---|---|
| `src/lib.rs:704` (`player_tick_post`, after `access_term::player_tick`) | `api::menu::dispatch_server_tick(host, player);` |
| `src/lib.rs:975` (`screen_mouse_scrolled_pre`, the `if` chain) | `\|\| api::menu::dispatch_screen_scroll(host, event.screen, event.scroll[1])` |
| `src/lib.rs:114` (`PROTOCOL`) | `"ae2-mr2-1"`: slice 2 adds a payload channel and grammar (S6 P1-8 rule in its doc comment). |

**S5. `src/addons/merequester/block/mod.rs`: listing and names.**

```rust
/// Every requester this module holds state for in `dimension` (loaded or not yet unloaded), any order.
pub(crate) fn requesters_in(dimension: &str) -> Vec<Pos>;
/// The requester's anvil name (RequesterBlockEntity.hasCustomName), None for the default name.
pub(crate) fn display_name(dimension: &str, pos: Pos) -> Option<String>;
/// The plain text of `components."minecraft:custom_name"` in a block entity's NBT: a string (plain text, or JSON
/// text `"..."` / `{"text": ...}`) or a compound with `text`; None when absent or empty.
pub(crate) fn custom_name_of(nbt: &Compound) -> Option<String>;
```

`Entry` gains `name: Option<String>`, set from `custom_name_of(&nbt)` in `load_from_nbt` (`:226-235`) and
`ensure_loaded` (`:237-250`) and kept by the tick's write-back (`:375-384`). Sunrise fills the placed item's
components into the block entity (`src/autocraft.rs:1966-1979` reads the same field). Unit tests: string, JSON
string, JSON object and compound forms; absent; `requesters_in` filters by dimension.

Seam tests (in the owning files): `TerminalPart` `base_of`/`is_part`/menu refusal; `register_part_use` refuses an
unregistered id, is idempotent, refuses a second function; `part_use` of an unregistered id is None; `same_grid`
is false off a grid; `register_server_tick` twice keeps one; `dispatch_screen_scroll` with nothing registered is
false.

### 4.2 `mr2-terminal`: `crate::addons::merequester::terminal`

Server model and rules; no statics, no payloads, no drawing.

```rust
use crate::addons::merequester::{REQUESTER_TERMINAL_PART, block, logic::{RequestSlot, RequesterState}, ui};
use crate::api::{AeKey, Pos};
use crate::api::device::{device_status, node_block, same_grid};
use crate::api::hosts::{HostKind, HostSpec, register_host, register_part_use};
use mod_api::{Host, Registrar, RegistrationContext, ServerHost};

/// Menu id of the terminal screen (same string as the part item; different registry).
pub(crate) const TERMINAL_MENU: &str = "merequester:requester_terminal";
/// The most requesters one view lists (AE2's access terminal: 1023).
pub(crate) const MAX_REQUESTERS: usize = 1023;
/// The longest requester name sent (chars).
pub(crate) const MAX_NAME_CHARS: usize = 64;

/// One requester as a view lists it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Listed {
    pub pos: Pos,
    /// Sanitized anvil name; None: the client shows `block.merequester.requester`.
    pub name: Option<String>,
    pub sort: i64,
    pub slots: Vec<RequestSlot>,
}

/// An edit a terminal sends for one slot of one listed requester.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) enum RemoteEdit {
    Toggle { slot: usize },
    /// Some: the cursor's key (default batch as `ui::apply_slot_key`); None: clear the slot.
    SetKey { slot: usize, key: Option<AeKey> },
    Submit { slot: usize, amount: i64, batch: i64 },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum EditRefused {
    /// The terminal is not active on a grid.
    TerminalOffline,
    /// The target is not an active requester on the terminal's grid (or its state is gone).
    NotListed,
    BadSlot,
    /// The slot is `LINK` or `EXPORT` (`ui::can_edit_slot`).
    Locked,
}

/// A list row (upstream `lines`): a name header, or one slot of a requester given by its index in the view.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) enum Line {
    Header(String),
    Request { requester: usize, slot: usize },
}

/// Registers the part: `register_host(r, HostSpec::new(REQUESTER_TERMINAL_PART, HostKind::TerminalPart))` and
/// `register_part_use(REQUESTER_TERMINAL_PART, on_use)`, each `.expect(..)` (a conflict is a programming error, as
/// `devices.rs:100`).
pub(crate) fn register(r: &mut dyn Registrar, cx: &RegistrationContext);

/// The part's use: `ui::terminal::open(host, player, node, anchor)` (upstream opens even while offline).
fn on_use(host: &mut dyn ServerHost, player: u128, node: Pos, anchor: Pos) -> bool;

/// RequesterBlockEntity.getSortValue: `(z << 24) ^ (x << 8) ^ y` as i64.
pub(crate) fn sort_value(p: Pos) -> i64;
/// Control characters to spaces, trimmed, at most MAX_NAME_CHARS chars; empty → None.
pub(crate) fn sanitize_name(raw: &str) -> Option<String>;
/// The terminal node is active (channel and power): `device_status(host, node).is_some_and(|s| s.active)`.
pub(crate) fn terminal_active(host: &dyn Host, node: Pos) -> bool;
/// A requester terminal part still stands at `node`: `node_block(host, node) == Some(REQUESTER_TERMINAL_PART)`.
pub(crate) fn is_terminal_at(host: &dyn Host, node: Pos) -> bool;
/// `target` is a requester the terminal lists: held by `block`, `same_grid(node, target)`, and active.
pub(crate) fn listable(host: &dyn Host, node: Pos, target: Pos) -> bool;
/// The view: None while the terminal is not active; else every listable requester in the host's dimension
/// (`block::requesters_in` + `block::snapshot` + `block::display_name`), sorted by `(sort, pos)`, at most
/// MAX_REQUESTERS.
pub(crate) fn list(host: &dyn Host, node: Pos) -> Option<Vec<Listed>>;

/// Applies `edit` to the requester at `target` after `terminal_active` and `listable`, through
/// `block::mutate_state` and `apply_edit_to_state`. The caller syncs viewers on Ok.
pub(crate) fn apply_edit(host: &mut dyn ServerHost, node: Pos, target: Pos, edit: RemoteEdit) -> Result<(), EditRefused>;
/// The state rule alone: BadSlot past the slots, Locked unless `ui::can_edit_slot`; Toggle flips `enabled`;
/// SetKey → `ui::apply_slot_key`; Submit → `ui::apply_submit` (amount ≤ 0 resets, batch clamped ≥ 1).
pub(crate) fn apply_edit_to_state(state: &mut RequesterState, edit: &RemoteEdit) -> Result<(), EditRefused>;

/// Upstream search: `query` (already lowercase) empty, or contained in `name` or in any of `key_names`
/// (all lowercase).
pub(crate) fn matches_query(name: &str, key_names: &[String], query: &str) -> bool;
/// Upstream refreshList: of the requesters with `shown[i]`, group by `display[i].0` (the display name), names in
/// `str` order; per name, requesters by `display[i].1` (sort value) then index; a Header per name, then a Request
/// per slot (`display[i].2` slots) of each requester of that name.
pub(crate) fn build_lines(display: &[(String, i64, usize)], shown: &[bool]) -> Vec<Line>;
```

Unit tests: `sort_value` matches upstream on three positions (one negative coordinate); `sanitize_name`;
`apply_edit_to_state` for each edit, `BadSlot`, `Locked` on `Link` and `Export`; `matches_query` (empty, name,
key, no match); `build_lines` (two names out of order, two requesters under one name merged, a filtered-out
requester, empty input).

### 4.3 `mr2-ui`: `crate::addons::merequester::ui`

`ui/mod.rs` gains `pub(crate) mod terminal;` and these changes, and nothing else changes in slice 1's behaviour:

- `sync_viewers` (`ui/mod.rs:175-189`) ends with `terminal::mark_dirty(dimension);`.
- `forget_all` / `client_forget` (`:191-197`) also call `terminal::forget_all()` / `terminal::client_forget()`.
- The row-local rects (`:22-28`), colours (`:31-33`), `MAX_INPUT_DIGITS`, `status_color`, `status_keys`,
  `SyncSlot` and one-slot line codec used by `encode_sync`/`decode_sync` become `pub(crate)` (moved into private
  helpers `encode_slot_line(&RequestSlot) -> String` / `decode_slot_line(&str) -> Option<SyncSlot>` that
  `encode_sync`/`decode_sync` call, so slice 1's bytes stay identical; its tests prove it).

`ui/terminal.rs`:

```rust
/// Menu part, screen factory, screen input + scroll, payload channel, server tick.
pub(crate) fn register(r: &mut dyn Registrar, cx: &RegistrationContext);
/// Opens the terminal screen for `player` (called by `terminal::on_use`).
pub(crate) fn open(host: &mut dyn ServerHost, player: u128, node: Pos, anchor: Pos) -> bool;
/// Every open terminal in `dimension` resends its view on its next tick if the view changed.
pub(crate) fn mark_dirty(dimension: &str);
pub(crate) fn forget_all();
pub(crate) fn client_forget();
```

## 5. Lane specifications

### 5.1 `mr2-terminal`

Exactly §4.2 in `src/addons/merequester/terminal/mod.rs`. `list` reads `host.dimension()`; it never reads
another dimension (AE2's access terminal does the same, `access_term.rs:153`). `apply_edit` never trusts a client
position: the ui lane resolves the target from its own `sent` list first.

### 5.2 `mr2-ui` (`ui/terminal.rs`)

**Registration** (mirrors `ui/mod.rs:811-818`): `r.menu_part(TERMINAL_MENU, TerminalMenu)`,
`r.register_menu_screen(TERMINAL_MENU, Arc::new(menu_screen))`,
`register_screen_input(TERMINAL_MENU, on_key, on_char, Some(on_client_tick))`,
`register_screen_scroll(TERMINAL_MENU, on_scroll)`, `register_server_tick(server_tick)`, and
`payloads.registrar(PROTOCOL).play_bidirectional(PayloadId("merequester:terminal"), FromClient, Some(FromServer))`.

**Server session** (per player, its own map; slice 1's `SESSIONS` untouched):

```rust
struct TermSession {
    dimension: String, node: Pos, anchor: Pos,
    window: Option<i32>, prev_window: Option<i32>,   // S6 P2-4 replace rule, as slice 1's Session
    sent: Vec<Pos>,          // the requesters of the last full view, by index R
    last_hash: u64, seq: u32, dirty: bool, ticks: u32,
}
static TERM_SESSIONS: Mutex<Option<HashMap<u128, TermSession>>>;
```

- `open`: menu key by id `TERMINAL_MENU` as `open_menu` (`ui/mod.rs:233-268`); title
  `Text::translate("gui.merequester.requester_terminal")`; `extra` empty; `pos` None (the anchor may be a cable bus,
  whose block entity hooks must not see this menu); insert the session with `prev_window`, record the window,
  then send the first view at once.
- `menu_still_valid`: the session exists and `in_reach(event.eye, sess.anchor)` (8 blocks, `ui/mod.rs:207-209`).
- `menu_removed`: `removes_session` rule (`ui/mod.rs:199-205`).
- `server_tick(host, player)`: no session → return. Dimension changed, or `!terminal::is_terminal_at(host, node)` →
  close the player's menu (`container_menu(..).close_container(host)`, as `src/knife.rs:224-227`); `menu_removed`
  then drops the session. Else `ticks += 1`; when `dirty || ticks % 10 == 0`, build the view; send it when `dirty`
  or its hash differs from `last_hash`; then `dirty = false`.
- `mark_dirty(dim)`: sets `dirty` on every session in `dim`. A burst of edits costs at most one view per session
  per tick.

**Wire format** (channel `merequester:terminal`, UTF-8 text, registrar version `PROTOCOL`):

Client → server, one command per payload, `≤ 64` bytes and `rate_ok(player)` else dropped (S6 P1-3), parsed with
exact arity as slice 1's `decode_submit`:

| Text | Meaning |
|---|---|
| `key R S` | slot S of requester R: the ghost key of the cursor stack, read on the server from the player's open menu (`container_menu(..).carried(..)`, the window must be the session's); an empty cursor clears, as slice 1 |
| `clear R S` | clear the slot |
| `toggle R S` | flip enabled |
| `submit R S AMOUNT BATCH` | as slice 1's submit |

`R` indexes the session's `sent`; out of range is dropped. The handler checks the player's open window equals
`sess.window`, maps to `RemoteEdit`, calls `terminal::apply_edit(host, sess.node, target, edit)`, and on `Ok` calls
`ui::sync_viewers(host, dim, target)` (the requester's own screens, and through it `mark_dirty`).

Server → client, one view in `n` chunks (`n ≤ 64`), each payload:

```
#mrt <seq> <i> <n>
#off                                   (only when the terminal is not active; then n = 1 and nothing else)
#r <R> <sort> <slots> <name>           (name may be empty: the default name; it is the rest of the line)
<enabled>|<amount>|<batch>|<status>|<key>   × <slots>   (slice 1's slot line; status = to_client())
```

A requester block is never split; each chunk's text is at most 28 000 bytes (the access terminal's bound,
`access_term.rs:176`). The client ignores a payload over 32 768 bytes, a malformed chunk (drops that view), and
older `seq`s; it applies a view only when all `n` chunks of one `seq` arrived.

**Client state**:

```rust
struct TermClient {
    requesters: Vec<ClientRequester>,       // by R
    offline: bool,
    lines: Vec<terminal::Line>,             // rebuilt on a new view or a search change
    search: String, search_focus: bool,     // focused on open
    scroll: usize,
    focus: Option<(usize, usize, FocusField)>,             // (R, slot, field)
    drafts: HashMap<(usize, usize, FocusField), String>,   // dropped for an R whose sort changed or is gone
    pending: Vec<String>,                   // sent from on_client_tick
    assembling: Option<(u32, Vec<Option<String>>)>,
}
struct ClientRequester { sort: i64, name: Option<String>, slots: Vec<SyncSlot> }
```

Display name: `name` or `translate("block.merequester.requester", "ME Requester")`. `lines` =
`terminal::build_lines` with `shown[i] = terminal::matches_query(display.to_lowercase(), key names via
menu::key_name lowercased, search.to_lowercase())`.

**Screen** (upstream `requester_terminal.json`, `AbstractRequesterScreen`): `SCREEN_W 195`, `SCREEN_H 231`, header
19, `ROWS 6`, row height 19, list rows at `y = 19 + i × 19`, title `gui.merequester.requester_terminal` at (8, 6),
search box (104, 4, 65, 12), scrollbar (175, 18, 12, 114), inventory at (8, 150). Background from
`merequester:textures/gui/requester_terminal.png`: header (0, 0, 195, 19), name row (0, 19, 195, 19), request row
(0, 38, 195, 19), footer (0, 133, 195, 98). A header row draws its name at (10, row + 6), fit to 156. A request row
uses slice 1's row-local rects and drawing. Empty `lines` (or `offline`): `gui.merequester.no_requesters` centred
at y 25.

**Input**: clicks return `CLIENT_ONLY` and queue commands (ghost slot left → `key`, right → `clear`; toggle; submit
button). Clicking the search box focuses it, right-click clears it. Chars go to a focused amount/batch field
(digits only, `MAX_INPUT_DIGITS`), else to the search box (≤ 64 chars, a space into an empty box ignored). Enter
submits the focused row, Tab switches field, Backspace deletes; Escape is not consumed (the screen closes). The
wheel scrolls one row a notch. Locked rows take no field focus and show `tooltip.merequester.locked`.

Unit tests: chunk encode/decode round trip with a split across chunks, `#off`, a name with spaces, an empty
name; refusal of >64-byte and bad-arity commands; the assembler's ordering, stale `seq` and 64-chunk bound; draft
drop on a changed sort; search char rules.

### 5.3 `mr2-compat`: content, guide pages, asset tests

**Rust** `src/addons/merequester/compat/mod.rs`: a module doc that records the JEI ghost-ingredient target as
engine-blocked (F12, sunrise#8081) and REI as absent from Sunrise, and `#[cfg(test)] mod tests` that read the files
below with `include_str!` and assert: the blockstate names only models that exist; the item definition's model
exists; every `tooltip.`/`gui.` key the ui lanes use and `block.merequester.requester_terminal` are in `en_us.json`;
the recipe's result is the part id; the menu JSON has `"owned_slots": []`; each guide page's `item_ids` names the
two ids. No JEI code is written while the feature cannot be built.

**Files** (upstream assets are LGPL-3.0-only, attribution already in `NOTICE`):

| File | Content |
|---|---|
| `data/merequester/sunrise/block/requester_terminal.json` | copy of `data/ae2/sunrise/block/pattern_access_terminal.json` (shulker box template, `powered`/`with_channel`/`x_front`, shapes) |
| `data/merequester/sunrise/menu/requester_terminal.json` | `{"slots": 0, "data_slots": 0, "owned_slots": []}` |
| `data/merequester/recipe/requester_terminal.json` | `crafting_shapeless`, category `misc`: `#ae2:illuminated_panel`, `ae2:logic_processor`, `merequester:requester` → `merequester:requester_terminal` |
| `data/merequester/loot_table/blocks/requester_terminal.json` | drops itself (the flat form), as AE2's |
| `data/minecraft/tags/block/mineable/pickaxe.json` | append `merequester:requester_terminal` (as `ae2:pattern_access_terminal`, `:969`) |
| `assets/merequester/blockstates/requester_terminal.json` | AE2's `pattern_access_terminal.json` (60 multipart cases) with its own `hz_part/requester_terminal{,_off}` models; the three status models stay AE2's `ae2:block/hz_part/pattern_access_terminal_status_*` |
| `assets/merequester/models/block/hz_part/requester_terminal.json`, `_off.json`, `_item.json` | AE2's three with `front` → `merequester:block/hz/requester_terminal_front` |
| `assets/merequester/items/requester_terminal.json` | model `merequester:block/hz_part/requester_terminal_item` |
| `assets/merequester/textures/block/part/requester_terminal{,_bright,_medium,_dark}.png` | upstream `textures/part/*` |
| `assets/merequester/textures/block/hz/requester_terminal_front.png` | the four layers composited as AE2's `hz/pattern_access_terminal_front.png` is from its `part/pattern_access_terminal*` layers (the lane derives the layer tints by comparing those AE2 files) |
| `assets/merequester/textures/gui/requester_terminal.png` | upstream GUI texture |
| `assets/merequester/lang/en_us.json` | add `block.merequester.requester_terminal`: "ME Requester Terminal" (a block item's name key); the upstream keys are already there |
| `assets/ae2/ae2guide/merequester/requester.md`, `requester_terminal.md` | GuideME pages (Sunrise-only; upstream has none), parent `items-blocks-machines/items-blocks-machines-index.md`, `item_ids` the two ids; loaded by GuideME from AE2's guide folder, no Rust hook |

### 5.4 `mr2-integrate`

`src/addons/merequester/mod.rs`:

```rust
pub(crate) mod compat;
pub(crate) mod terminal;

fn register_terminal(r: &mut dyn Registrar, cx: &RegistrationContext) {
    terminal::register(r, cx);
    ui::terminal::register(r, cx);
}
```

`forget_all`/`client_forget` need no change (§4.3). README: slice 2 landed. `cargo test`, `cargo sunrise-mod check`
and `cargo sunrise-mod build` pass.

## 6. In-game scenarios (`mr2-ingame`)

Replace the slice 2 `skip` in `tests/addons/merequester/ingame.sh` with this section; it builds its own fixture
on its own pad, so it does not depend on slice 1's section. Helpers defined in the file: `blk X Y Z` (`data get
block`, as `tests/ae2/storage_devices.sh:11`), `screen_title` (`:12`), `bus_cell` (copy of
`tests/ae2/net_power.sh:17-21`), and `term_xy DX DY` (as slice 1's `req_xy` with a 195×231 GUI). Row `i` of the list
is at `y = 19 + 19 i`; in a request row the ghost slot centre is (33, +9), amount (67, +9), batch (110, +9), submit
(138, +9), toggle (16, +9); the search box centre is (136, 10).

1. **Fixture**: `pad 40 -4 56 12 100`; `me_network 44 100 0` (controller 45 100 0, cables 45 100 1-2); 4k crafting
   storage 44 100 1, pattern provider 46 100 1 with the oak pattern of slice 1's `run.sh`, molecular assembler
   47 100 1; `me_insert minecraft:oak_log 8`.
2. **Two requesters**: `setblock 45 100 3 merequester:requester[facing=south]`; cable 46 100 2;
   `setblock 46 100 3 merequester:requester[facing=south]{components:{"minecraft:custom_name":"Beta Stock"}}`.
   Check both `me_online`, and `blk 46 100 3` contains `Beta Stock` (fails visibly if the name did not take).
3. **Flat terminal placed**: `hand merequester:requester_terminal`; stand at 49.5 100 2.5 looking at cable
   46 100 2; `c interact 46 100 2`. Check `c block 47 100 2` names `merequester:requester_terminal`;
   `me_online` 47 100 2; `me_node 47 100 2` shows `channels=1`. Screenshot `terminal-placed`.
4. **Opens and lists**: empty hand, `c interact 47 100 2`; `screen_title` is `ME Requ. Terminal`. Screenshot
   `terminal-two-requesters` (row 0 header "Beta Stock", rows 1-5 its slots; the default-named group below).
5. **Search, then remote edit drives autocrafting**: `c type "me req"` (search is focused on open). Row 1 is now
   requester 45 100 3's slot 0: ghost `minecraft:oak_planks` (cursor via hotbar 7 as slice 1), amount 8, batch 4,
   submit. Check `blk 45 100 3` contains `minecraft:oak_planks|0|0|` and `amount: 8L`; `blk 46 100 3` does **not**
   contain `oak_planks` (the search hid it). `eventually` ME oak planks ≥ 8 (`me_count`); `eventually` 45 100 3
   `active=false`. Screenshot `terminal-search-edit`.
6. **Second requester by name search; status shown**: right-click the search box (clears), `c type "beta"`; row 1 is
   46 100 3's slot 0: ghost `minecraft:birch_planks`, amount 4, batch 1, submit (no birch pattern inputs in
   storage → `MISSING`). Check `blk 46 100 3` contains `birch_planks`; `eventually` `c block 46 100 3` `active=true`.
   Screenshot `terminal-missing-status` (mouse moved off the row first, slice 1's lesson).
7. **Search by item name, toggle**: clear, `c type "oak"`; row 1 is 45 100 3 slot 0; click its toggle. Check
   `blk 45 100 3` slot 0 `state: 0b`; click again, `state: 1b`.
8. **Offline**: `setblock 45 100 1 minecraft:air`; `me_offline` 47 100 2; screenshot `terminal-offline` ("No ME
   Requesters found!"); restore the cable; `me_online` 47 100 2.
9. **Reach closes**: `c tp 70 101 8`; `eventually` `c screen` is no longer the terminal container; return.
10. **Cable bus form**: `bus_cell 45 100 2 4=merequester:requester_terminal`; `me_online` "hosted terminal online"
    `45 100 2 4`; stand at 43.5 100 2.5 facing 45 100 2, empty hand, `c interact 45 100 2`; `screen_title` is
    `ME Requ. Terminal`. Screenshot `terminal-on-cable-bus`. Restore with `setblock 45 100 2 ae2:fluix_glass_cable`.
11. **Removal**: with the flat terminal's screen open, `setblock 47 100 2 minecraft:air` from the server; `eventually`
    the screen closed; `me_offline` 47 100 2.

Evidence goes to `docs/addons/merequester/evidence/mr2/` as slice 1's (`run.sh`, `ingame.log`, screenshots,
`README.md` with the result line). Not covered in game (stay `untested`): the lock guard while `LINK` (crafting is
too quick to click into reliably), fluid keys, the wheel, two players on one terminal.

## 7. PARITY rows this slice moves

`docs/addons/merequester/PARITY.md` lists every slice 2 row, all `missing` (or `engine-blocked`) until
`mr2-ingame` brings evidence. `mr2-ingame` moves a row to `Same` only from a recorded in-game check of §6, and to
`untested` when it is implemented but not shown in game.

| Row | Moves on |
|---|---|
| Terminal part item | 3 |
| Display part on the grid (channel, 0.5 AE/t) | 3 (`channels=1`); idle power stays `untested` unless measured |
| Cable bus and flat placement | 3, 10 |
| Models, light | 3, 10 screenshots (models); light stays `untested` |
| Menu and screen listing active requesters | 4 |
| Grouping and order | 4 screenshot |
| Search | 5, 6, 7 |
| Empty / offline text | 8 |
| Remote toggle / ghost key / amount and batch | 5, 6, 7 |
| Lock guard in the terminal | stays `untested` |
| Live status | 6 |
| Reach and removal close | 9, 11 |
| Recipe, loot, lang | recipe only by a crafting check if added; else `untested` once the files exist |

## 8. Open decisions (owner; recommended option first)

- **D-mr2-1 `API_VERSION` for the seam additions.** (a) Bump to `(1, 1)` in `src/api/mod.rs` (a frozen file: one
  line, coordinator-approved), since `addon-api.md` says a minor bump adds; external addons can then test for
  `register_part_use`. (b) Leave `(1, 0)`, as `register_screen_input` was added without a bump.
- **D-mr2-2 Shift-click into the terminal (F7).** (a) Leave `missing` in slice 2 and file the hook need with
  Sunrise (a quick-move hook for a mod menu with no block entity). (b) A seam that lets an addon take a quick move
  of a menu it opened, through AE2's own menu routing: a core change outside this slice.
- **D-mr2-3 Terminal style rows (F8).** (a) Fixed six rows now; a later seam exposes AE2's client terminal style.
  (b) The addon keeps its own style toggle, which would disagree with AE2's terminals.
