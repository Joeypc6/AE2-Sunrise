# ME Requester — Slice 1 Spec (`mr1`)

Port of AlmostReliable's **ME Requester** (`1.20.1-forge` @ `411e55d`, v1.2.1, LGPL-3.0-only) — **Slice 1: Requester block and autocrafting request loop**.

> **Canonical IDs**: Upstream `1.20.1-forge` and `src/addons/merequester/mod.rs` use `merequester:requester` for the block, item, and menu (`REQUESTER_BLOCK = "merequester:requester"`). Slice 2 will add `merequester:requester_terminal`.

## 0. Hard Boundary Rules (All Lanes)

1. **AE2 API boundary**: Code under `src/addons/merequester/**` may reach `crate::` **only** via `crate::api::*` or `crate::addons::*`.
2. **No `super::super`**: The unit test `addons_reach_ae2_only_through_api` in `src/addons/mod.rs:77` rejects any occurrence of `super::super` in `src/addons/**`. Submodules (`block`, `logic`, `ui`) MUST import sibling modules via `crate::addons::merequester::{block, logic, ui}`.
3. **Parallel lane isolation**: `mr1-block`, `mr1-logic`, `mr1-ui`, and `mr1-content` run in parallel on separate branches and **must not** edit `src/addons/merequester/mod.rs`. `mr1-integrate` wires the modules together.
4. **Upstream licence**: ME Requester code and assets are LGPL-3.0-only (AlmostReliable). Attribution is already recorded in `NOTICE` and `LICENSES/Merequester-LGPL-3.0.txt`.

---

## 1. Shared Rust Interfaces (Cross-Lane Contract)

To let `mr1-block`, `mr1-logic`, and `mr1-ui` compile cleanly once `mr1-integrate` adds `pub(crate) mod block; pub(crate) mod logic; pub(crate) mod ui;` to `src/addons/merequester/mod.rs`, all three lanes agree on these exact types and function signatures.

### 1.1 Owned by `logic` (`crate::addons::merequester::logic`)

```rust
use crate::api::{AeKey, Pos};
use crate::api::crafting::CraftingLink;
use mod_api::ServerHost;

/// Default and bounds matching upstream `Config.java`.
pub(crate) const DEFAULT_REQUEST_LIMIT: usize = 5;
pub(crate) const MIN_REQUEST_LIMIT: usize = 1;
pub(crate) const MAX_REQUEST_LIMIT: usize = 64;
pub(crate) const DEFAULT_IDLE_ENERGY: f64 = 5.0;
pub(crate) const DEFAULT_REQUIRE_CHANNEL: bool = true;

/// Runtime configuration for ME Requester blocks.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct RequesterConfig {
    pub requests: usize,
    pub idle_energy: f64,
    pub require_channel: bool,
}

impl Default for RequesterConfig {
    fn default() -> Self {
        Self {
            requests: DEFAULT_REQUEST_LIMIT,
            idle_energy: DEFAULT_IDLE_ENERGY,
            require_channel: DEFAULT_REQUIRE_CHANNEL,
        }
    }
}

/// Request slot status matching upstream `RequestStatus`.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
#[repr(u8)]
pub(crate) enum RequestStatus {
    #[default]
    Idle = 0,
    Missing = 1,
    Request = 2,
    Plan = 3,
    Link = 4,
    Export = 5,
}

impl RequestStatus {
    pub(crate) fn from_u8(v: u8) -> Self { /* 0..=5, default Idle */ }
    /// Matches upstream `RequestStatus.translateToClient()`: `Request`/`Plan` display as `Idle`.
    pub(crate) fn to_client(self) -> Self {
        match self {
            Self::Request | Self::Plan => Self::Idle,
            other => other,
        }
    }
    /// Matches upstream `RequestStatus.locksRequest()`: `Link` and `Export` lock UI edits.
    pub(crate) fn locks_request(self) -> bool {
        matches!(self, Self::Link | Self::Export)
    }
}

/// One request slot (mirrors upstream `Requests.Request` + runtime link).
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct RequestSlot {
    pub enabled: bool,
    pub key: Option<AeKey>,
    pub amount: i64,
    pub batch: i64,
    pub status: RequestStatus,
    pub link: Option<CraftingLink>,
}

impl Default for RequestSlot {
    fn default() -> Self {
        Self {
            enabled: true,
            key: None,
            amount: 0,
            batch: 1,
            status: RequestStatus::Idle,
            link: None,
        }
    }
}

/// Full per-block-entity state for one ME Requester.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct RequesterState {
    pub slots: Vec<RequestSlot>,
    /// Tick counter used for cadence throttling (20-tick idle cadence, faster when active).
    pub tick_cooldown: u8,
}

impl RequesterState {
    pub(crate) fn new(slot_count: usize) -> Self;
    /// True if any slot's client-visible status is non-`Idle` (drives `active` blockstate).
    pub(crate) fn is_active(&self) -> bool;
    /// Update a slot's ghost key (resets status/link; sets default batch = `amount_per_unit` on new key).
    pub(crate) fn set_slot_key(&mut self, index: usize, key: Option<AeKey>, default_amount: i64);
    /// Update a slot's enabled flag.
    pub(crate) fn set_slot_enabled(&mut self, index: usize, enabled: bool);
    /// Update a slot's target stock amount (<= 0 resets the slot, matching upstream `updateAmount`).
    pub(crate) fn set_slot_amount(&mut self, index: usize, amount: i64);
    /// Update a slot's batch size (clamped to >= 1).
    pub(crate) fn set_slot_batch(&mut self, index: usize, batch: i64);
    /// Clear a slot back to default (key = None, amount = 0, batch = 1, status = Idle, link = None).
    pub(crate) fn reset_slot(&mut self, index: usize);
}

/// Advance all slots for the requester at `pos` on one server tick.
/// Returns `true` if any slot state/status changed (caller should mark dirty & update `active` blockstate).
pub(crate) fn tick_requester(host: &mut dyn ServerHost, pos: Pos, state: &mut RequesterState) -> bool;

/// Cancel all active crafting links owned by this requester (called on block break).
pub(crate) fn cancel_all_links(host: &mut dyn ServerHost, state: &mut RequesterState);
```

### 1.2 Owned by `block` (`crate::addons::merequester::block`)

```rust
use crate::addons::merequester::logic::{RequesterConfig, RequesterState};
use crate::api::Pos;
use mod_api::{Registrar, RegistrationContext};

/// Menu id for the ME Requester screen (`merequester:requester`).
pub(crate) const REQUESTER_MENU: &str = "merequester:requester";

/// Register the `merequester:requester` block, block item, and block entity hooks.
pub(crate) fn register(r: &mut dyn Registrar, cx: &RegistrationContext);

/// Current runtime config (loaded from mod config or defaults).
pub(crate) fn config() -> RequesterConfig;

/// Read a snapshot of the requester state at `(dimension, pos)` (used by `ui` for sync/display).
pub(crate) fn snapshot(dimension: &str, pos: Pos) -> Option<RequesterState>;

/// Mutate the requester state at `(dimension, pos)` and mark it dirty for persistence.
/// Returns `true` if the block entity existed.
pub(crate) fn mutate_state<F>(dimension: &str, pos: Pos, f: F) -> bool
where
    F: FnOnce(&mut RequesterState);
```

### 1.3 Owned by `ui` (`crate::addons::merequester::ui`)

```rust
use mod_api::{Registrar, RegistrationContext, ServerHost};
use crate::api::Pos;

/// Register the `merequester:requester` menu type and client screen.
pub(crate) fn register(r: &mut dyn Registrar, cx: &RegistrationContext);

/// Open the ME Requester menu for `player` targeting the block at `pos`.
pub(crate) fn open_menu(host: &mut dyn ServerHost, player: u128, pos: Pos) -> bool;
```

---

## 2. Lane Specifications

### 2.1 `mr1-block` (`src/addons/merequester/block/**`)

- **Block & BlockItem**: Register `merequester:requester` (`REQUESTER_BLOCK`) with metal properties (hardness/resistance matching AE2 metal blocks, requires pickaxe), 6-way `facing` + `spin` (0..3) + `active: bool` (default `false`) blockstate properties.
- **Grid Device Node**: On every server tick, report a `crate::api::device::DeviceNode` at `pos`:
  - `sides`: all 6 sides **except** the block's `facing` (front) side (matching upstream `RequesterBlockEntity.getExposedSides()`).
  - `idle_power`: `config().idle_energy` (default `5.0`).
  - `requires_channel`: `config().require_channel` (default `true`).
  - On block break/unload: call `logic::cancel_all_links(host, &mut state)` and `crate::api::device::remove_device_node(host, pos)`.
- **Ticking**:
  - Check `crate::api::device::device_status(host, pos)`: only run `logic::tick_requester(host, pos, &mut state)` when `status.is_some_and(|s| s.active)`.
  - Whenever `tick_requester` returns `true` (or `state.is_active()` differs from the current `active` blockstate), update the `active` blockstate property and mark the block entity dirty.
- **Interaction**:
  - Right-click (when not sneaking) calls `crate::addons::merequester::ui::open_menu(host, player, pos)`.
  - Memory Card support: export/import the serialized `slots` (key, amount, batch, enabled) without copying active links.
- **Persistence (Saved Data Format)**:
  - Store per-`(dimension, pos)` `RequesterState` in a thread-safe map (`Mutex<HashMap<(String, Pos), RequesterState>>`) backed by block entity NBT/data save & load hooks.
  - Serialized format per slot (deterministic string/tag fields):
    - `state` (`bool`, enabled)
    - `key` (`Option<String>` via `crate::api::storage::key_to_string` / `key_from_string`)
    - `amount` (`i64`)
    - `batch` (`i64`, clamped `>= 1`)
    - `status` (`u8`, `RequestStatus` ordinal; on load, transient `Request`/`Plan`/`Export` reset to `Idle`, and `Link` with a saved `link_id: u128` restores `CraftingLink::from_id(id)`).
- **Config**: Expose `RequesterConfig` with keys `requester.requests` (default `5`, clamped `1..=64`), `requester.idle_energy` (default `5.0`, `>= 0.0`), `requester.require_channel` (default `true`).
- **Unit tests**: Config clamping, state serialization/deserialization round-trip (including item & fluid keys and `Link` restoration), exposed-sides bitmask excluding front face.

### 2.2 `mr1-logic` (`src/addons/merequester/logic/**`)

- **State Machine**:
  - Mirrors upstream `IdleState`, `RequestState`, `PlanState`, `LinkState`, `ExportState`, `MissingState`.
  - Because `crate::api::crafting::request` plans and submits synchronously on the server thread (per `src/api/crafting.rs:5-6`), `Request` + `Plan` collapse into a single synchronous transition:
    - **`Idle`**: If `slot.enabled` and `slot.key` is `Some(ref key)` and `slot.amount > 0`:
      - Query current network stock via `crate::api::storage::amount_of(host, pos, key)`.
      - If `stored < slot.amount`, transition to `Request` (immediately evaluated in the same tick, matching upstream's recursive `handleRequest`).
    - **`Request` / `Plan`**:
      - Compute `batch = slot.batch.max(1)`.
      - If `crate::api::crafting::is_requesting(host, pos, Some(key))` is true or `is_craftable(host, pos, key)` is false, return `Idle`.
      - Call `crate::api::crafting::request(host, pos, key, batch, Requester { dimension: host.dimension(), pos })`:
        - `Ok((link, _qty))` → `slot.link = Some(link); slot.status = RequestStatus::Link`.
        - `Err(ApiError::MissingIngredients)` → `slot.status = RequestStatus::Missing`.
        - `Err(_)` (`Offline`, `NotOnGrid`, `NotCraftable`, `NoCpu`, `AlreadyCrafting`, `Invalid`) → `slot.status = RequestStatus::Idle`.
    - **`Link`**:
      - Poll `crate::api::crafting::status(link)`:
        - `JobState::Running { .. }` → stay `Link`.
        - `JobState::Done` → clear `slot.link`, transition to `Idle` (note: in AE2-Sunrise `request_for_machine` deposits final output directly into the network, so no separate internal buffer export is needed; `RequestStatus::Export` is retained in the enum for parity/UI compatibility).
        - `JobState::Cancelled | JobState::Unknown` → clear `slot.link`, transition to `Idle`.
    - **`Missing`**:
      - Re-check stock: if `!slot.enabled` or `slot.key.is_none()` or `stored >= slot.amount`, transition to `Idle`.
      - Otherwise retry `crafting::request`; if it succeeds → `Link`, if still `MissingIngredients` → stay `Missing`, on other errors → `Idle`.
    - **`Export`**:
      - Transition to `Idle` (reserved for parity; Sunrise machine crafts insert directly into network storage).
  - Also drain `crate::api::crafting::take_ended(requester)` each tick to keep the seam's pending table clean.
- **Tick Cadence**:
  - `tick_cooldown` decrements each tick; when it reaches `0`, run the slot loop and reset `tick_cooldown`:
    - `20` ticks when all slots are `Idle` or `Missing`.
    - `5` ticks when any slot is `Link`.
- **Unit tests**: Pure state-machine / `RequesterState` tests (`set_slot_key`, `set_slot_amount <= 0` resets slot, `set_slot_batch` clamps `>= 1`, `RequestStatus::to_client`, `locks_request`, `is_active`).

### 2.3 `mr1-ui` (`src/addons/merequester/ui/**`)

- **Menu**: Register `merequester:requester` (`block::REQUESTER_MENU`).
  - Layout matches upstream `assets/ae2/screens/requester.json` and `RequesterScreen.java` (title at `(8, 6)`, 5 visible request rows with scrollbar if `config().requests > 5`, player inventory below).
  - Each row renders:
    1. **Toggle checkbox** (`StateBox`): toggles `slot.enabled`, tooltip `tooltip.merequester.toggle`.
    2. **Ghost key slot** (`RequestSlot`): displays `slot.key` using `crate::api::menu::draw_key` and `key_name`; clicking with an item sets `key = key_of_stack` (or clears on right-click / empty click).
    3. **Amount field** (`NumberField`): numeric input for `slot.amount`, tooltip `tooltip.merequester.amount`.
    4. **Batch field** (`NumberField`): numeric input for `slot.batch`, tooltip `tooltip.merequester.batch`.
    5. **Submit button** (`SubmitButton`): commits edited amount/batch (also triggered by Enter), tooltip `tooltip.merequester.submit`.
    6. **Status indicator** (`StatusDisplay`): icon + tooltip for `slot.status.to_client()` (`idle`, `missing`, `link`, `export` + `_desc`).
  - When `slot.status.locks_request()` is true (`Link` or `Export`), disable editing on that row and show `tooltip.merequester.locked`.
- **Client/Server Sync**:
  - Server reads `block::snapshot(dim, pos)` to sync slot state to open menus.
  - Client button/field actions call `block::mutate_state(dim, pos, |s| ...)` on the server side, guarding against edits to locked slots.
- **Unit tests**: Button/action encoding & decoding round-trip, row index bounds check, lock guard check.

### 2.4 `mr1-content` (`assets/merequester/**`, `data/merequester/**`, `data/minecraft/tags/blocks/mineable/pickaxe.json`)

- **Assets** (copied/adapted from upstream `1.20.1-forge`, LGPL-3.0-only AlmostReliable):
  - `assets/merequester/blockstates/requester.json` (6-way `facing`, `spin`, `active=true/false`)
  - `assets/merequester/models/block/requester.json`, `requester_active.json`
  - `assets/merequester/models/item/requester.json`
  - `assets/merequester/textures/block/requester.png`, `requester_active.png`, `requester_active.png.mcmeta`, `wall_active.png`
  - `assets/merequester/textures/gui/requester.png`, `state_box.png`, `submit_button.png`
  - `assets/merequester/lang/en_us.json` (all keys from upstream `en_us.json`)
- **Data**:
  - `data/merequester/recipes/requester.json` (shaped: `eie / apa / csc` — iron ingot, `ae2:interface`, `ae2:crafting_accelerator`, `ae2:engineering_processor`, copper ingot, `minecraft:amethyst_shard` -> `merequester:requester`)
  - `data/merequester/loot_tables/blocks/requester.json` (drops `merequester:requester`)
  - `data/minecraft/tags/blocks/mineable/pickaxe.json` (appends `merequester:requester`, `"replace": false`)

---

## 3. Integration Wiring (`mr1-integrate`)

`mr1-integrate` merges `mr1-block`, `mr1-logic`, `mr1-ui`, and `mr1-content`, and updates `src/addons/merequester/mod.rs` to:

```rust
pub(crate) mod block;
pub(crate) mod logic;
pub(crate) mod ui;
```

and inside `register_requester(r, cx)`:

```rust
fn register_requester(r: &mut dyn Registrar, cx: &RegistrationContext) {
    block::register(r, cx);
    ui::register(r, cx);
}
```

(It does **not** add `"merequester"` to `RELEASED` until slice 2 / ship commit, or only enables it under the test/release gate as instructed by the coordinator.)

---

## 4. In-Game Test Scenarios (`mr1-ingame`)

Replace the three `skip` placeholders in `tests/addons/merequester/ingame.sh` under `section "merequester: slice 1 (requester block)"` with concrete singleplayer assertions:

1. **Grid join & channel**: Place `merequester:requester` at `$ME_PORT` adjacent to the ME network fixture. Wait 20 ticks; assert the block is present, online/active on the grid, and consumes 1 channel.
2. **Autocrafting loop (threshold + batch)**:
   - Provision the fixture ME network with a Crafting CPU, a Pattern Provider holding a crafting pattern (e.g., `minecraft:oak_planks` from `minecraft:oak_log`), and raw `minecraft:oak_log` in ME storage.
   - Configure slot 0 of the requester for `minecraft:oak_planks`, `amount = 16`, `batch = 4`, `enabled = true`.
   - Wait for crafting cycles; assert `active=true` while crafting, then assert ME storage reaches `>= 16` `minecraft:oak_planks` and the slot returns to `IDLE`.
3. **Missing ingredients**:
   - Configure slot 1 for a craftable item whose ingredients are absent from ME storage.
   - Wait 40 ticks; assert slot 1 enters `MISSING` status.
   - Insert the missing ingredients into ME storage; wait for crafting; assert slot 1 completes and returns to `IDLE`.
4. **Persistence across `kit_relaunch`**:
   - Call `kit_relaunch`, return to the fixture, and verify slot 0's key, `amount`, `batch`, and `enabled` state are preserved and the requester resumes maintaining stock after extracting items from ME storage.
