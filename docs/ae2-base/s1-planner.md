# AE2 Base Slice S1: tick-spread crafting planner and `craftingSimulatedExtraction`

Spec for two `Missing` rows in `PARITY.md` (Autocrafting, lines 457-458):

| Row | Today | Target |
|---|---|---|
| `craftingCalculationTimePerTick`: plans worked out over several ticks | Missing | Same |
| `craftingSimulatedExtraction`: the planner simulates extraction | Missing | Same |

Base: `main` @ `44be1e1`. All `file:line` anchors below are at that commit.

---

## 0. Decision in one paragraph

Each crafting calculation runs **on its own worker thread over an owned snapshot** (the `PatternBook` and the
stock `KeyCounter` that the server thread already builds today). The planner algorithm in `src/crafting.rs` stays
recursive and unchanged. Only its existing step hook (`calculation_step`, `src/crafting.rs:432`) gains a **gate**:
a worker parks there until the server grants it a time slice. Every level tick, the server grants each calculation
of that level `max(1 µs, craftingCalculationTimePerTick ms / jobs in the level)`, which is AE2's
`TickHandler.simulateCraftingJobs` split. The server thread **does not wait** for the slice. A player's
CraftConfirm screen shows the "Calculating" state it already has until the result arrives. Machine requests,
including `ae2::api::crafting::request`, become poll-until-ready, as AE2's `MultiCraftingTracker` and upstream ME
Requester's `PLAN` state are. `craftingSimulatedExtraction` applies where AE2 applies it: when the network snapshot
is built (`NetworkCraftingSimulationState`'s constructor). With the option on, each listed key's amount becomes what
a simulated extraction of it answers.

---

## 1. Where things stand (evidence)

| Fact | Anchor |
|---|---|
| The player's plan is worked out synchronously on the server thread, capped at 1,000,000 steps | `src/autocraft.rs:1313-1356` (`plan_for`; `limit_calculation(1_000_000, None)` at `:1330`) |
| A machine's plan is the same, capped at 200,000 steps (`MACHINE_PLAN_STEPS`) | `src/autocraft.rs:1577`, `:1583-1627` (`request_for_machine`; the cap applies at `:1611`) |
| When the cap is hit, the calculation fails with "That is too much to work out at once: ask for fewer." | `src/crafting.rs:432-440` (`calculation_step`) |
| Step and cancel plumbing already exist but are thread-local and only half used (`CANCEL` is never set; `PLAN_THREAD_STEPS` is never used) | `src/crafting.rs:415-430` |
| The planner is pure. It touches only `&dyn CraftingService` and an owned `SimulationStack`, with no host calls | `src/crafting.rs:736-816` |
| The inputs are owned and `Send`: `PatternBook` (`Arc<Pattern>`, `KeyCounter`, `Vec<AeKey>`) and `KeyCounter` (a `HashMap`). `AeKey` is `Arc<str>` plus integers | `src/crafting.rs:100-105`, `src/core.rs:316-322`, `src/core.rs:534-536` |
| The player's plan starts in CraftConfirmMenu's tick, where `plan_due` triggers `plan_for` and the reply is sent the same tick | `src/submenu.rs:552-574` (`confirm_tick`) |
| The client already has the "Calculating" state: `Overlay::Waiting` on open, with Start and the CPU button disabled and Cancel enabled | `src/craft_screens.rs:57`, `:689-695`, `:915-918`, `:935-951`, `:1000-1003` |
| The `#plan` line replaces Waiting with Plan | `src/craft_screens.rs:1449-1464` |
| Machine requests are drained from a queue, `PER_TICK = 2` per level tick, each planned synchronously | `src/craft_cards.rs:25`, `:209-251` |
| The addon API's `request` answers synchronously with `(CraftingLink, i64)`, and its signature is frozen | `src/api/crafting.rs:116-128`; `docs/addon-api.md:9` |
| ME Requester already models upstream's `PLAN` state, but nothing produces it | `src/addons/merequester/logic/mod.rs:33-41`, `:221-247`, `:271-276` |
| `craftingCalculationTimePerTick` is read and discarded | `src/config.rs:315` |
| `craftingSimulatedExtraction` is read into `AeConfig` but never used | `src/config.rs:22`, `:87`, `:349` |
| The planner's stock comes from `storage::contents`, which is the listed (cached) inventory | `src/autocraft.rs:1326-1329`, `:1607-1610`; `src/storage.rs:845-850` |
| Native mod: std threads are available (the SDK's own crates spawn threads). The default panic strategy is unwind | `Cargo.toml` (no `panic =` setting) |

### Upstream behaviour (AE2 source, `appeng.crafting` / `appeng.hooks.ticking`)

- `CraftingService.beginCraftingCalculation` submits `CraftingCalculation::run` to a cached thread pool and returns a
  `Future<ICraftingPlan>`.
- `CraftingCalculation.run` registers with `TickHandler`, then calls `handlePausing()` **before** computing. A
  calculation therefore does nothing until its first tick grant.
- `handlePausing()` is called from `CraftingTreeNode.request` and `CraftingTreeProcess.request`. It checks the clock
  every 100 calls and parks the worker once its slice has run out.
- `TickHandler.simulateCraftingJobs(level)`: `microSecondsPerTick = craftingCalculationTimePerTick * 1000`,
  `simTime = max(1, microSecondsPerTick / jobsInThisLevel)`. Each job gets `simulateFor(simTime)`, and the main
  thread **blocks** until the worker parks.
- `CraftConfirmMenu.planJob` cancels an earlier future and starts a new one. `broadcastChanges` waits for
  `job.isDone()`, then auto-starts or sends the plan. `removed()` cancels the future.
- `MultiCraftingTracker.handleCrafting` starts a future if none exists. On a later call it submits once
  `isDone()`, and `cancel()` cancels futures.
- `NetworkCraftingSimulationState(storage, src)` reads every entry of `storage.getCachedInventory()`. The amount is
  `isCraftingSimulatedExtraction() ? inventory.extract(key, amount, SIMULATE, src) : amount`, and only `> 0` is kept.

The upstream reference read for this spec is the AE2 source tree of the same 15.x line. The port's header names
`appliedenergistics2-fabric-15.4.12.jar`. Before L8 moves the rows to `Same`, the implementer must check the four
classes above against the jar (`javap -c` on `NetworkCraftingSimulationState` and `TickHandler`).

---

## 2. Why a worker thread with a gate

| Option | Verdict |
|---|---|
| **A. Worker thread per calculation, gated per level tick, non-blocking (chosen)** | Reuses the recursive planner byte for byte, so results equal today's `calculate` for the same inputs. The worker owns its inputs and makes no host calls, so it has no shared mutable state with the game. Pausing is AE2's own mechanism (`handlePausing`), moved to the existing `calculation_step` hook. The server never waits, so its tick cost is only the snapshot, which it already pays today. Tests stay deterministic: the plan depends only on the inputs, and tests drive the gate in step-counted slices (`Slice::Steps`) and wait for the worker to park (`Gate::wait_settled`). |
| B. Resumable planner on the server thread (explicit frame stack) | Rejected. `Node::request → craft → try_one_by_one → Process::request → Node::request` (`src/crafting.rs:525-722`) interleaves loops, child-layer push and truncate, and `?` unwinding. Turning that into explicit continuation frames rewrites the whole calculator, and any slip changes plans (parity risk). It also still spends the budget on the server thread. |
| C. AE2-exact lockstep (the server thread blocks for the slice) | Not chosen. It costs N ms of server tick per level for no benefit: AE2 blocks only because its worker reads the live grid, and ours reads a snapshot. This is open decision D1. |
| D. Free-running worker (ignores the option) | Rejected. `craftingCalculationTimePerTick` would have no effect, so the row could not be `Same`. |

What makes A safe in Sunrise:

1. The worker calls nothing in `mod_api`, takes no global mutex except its own `Gate`, and does not call `debug()`.
   Logging happens on the server thread when results are collected.
2. `Request: Send + 'static` is asserted at compile time.
3. A worker panic unwinds inside its thread. `JoinHandle::join` turns it into `CraftError::Bug`. Today the same
   panic would unwind through the server tick.
4. Every thread is cancelled and joined in `server_stopped`, so no worker outlives the server.
5. Running workers are capped (`MAX_RUNNING`). Extra requests queue.

---

## 3. End state by file

### 3.1 `src/crafting.rs` (seam S1-0)

Replace `:414-440` (the stray doc line, `SERVER_THREAD_STEPS`, `PLAN_THREAD_STEPS`, the thread-locals,
`limit_calculation` and `calculation_step`) with:

```rust
/// How far one calculation may go before it is refused (AE2 has no cap; the port keeps one against requests that
/// loop for ever). On the calling thread for `calculate`; a worker's is `PLAN_THREAD_STEPS`.
pub const SERVER_THREAD_STEPS: u64 = 20_000;
pub const PLAN_THREAD_STEPS: u64 = 20_000_000;
/// Steps between two looks at the gate (AE2's handlePausing looks every 100 calls).
pub(crate) const PAUSE_EVERY: u64 = 128;

thread_local! {
    static STEPS: Cell<u64> = const { Cell::new(SERVER_THREAD_STEPS) };
    static STEPS_LEFT: Cell<u64> = const { Cell::new(0) };
    static GATE: RefCell<Option<Arc<Gate>>> = const { RefCell::new(None) };
}

/// The next calculations on this thread: how many steps each may take.
pub fn limit_calculation(steps: u64);            // cancel parameter removed: the gate carries it

pub(crate) fn calculation_step() -> Result<(), CraftError> {
    // left == 0 → Err(CraftError::TooBig)
    // STEPS_LEFT -= 1
    // every PAUSE_EVERY steps: if a GATE is set, gate.pause_point()?   (Cancelled comes from here)
}
```

Add two variants to `CraftError` (`:147-153`) with `Display` arms:

```rust
/// The calculation was cancelled (its screen closed, its owner replaced it, the server stopped).
Cancelled,                    // Display: "Cancelled"
/// More steps than the calculation may take.
TooBig,                       // Display: "That is too much to work out at once: ask for fewer." (today's text)
```

Both propagate like `Bug`. `Node::craft` (`:609-613`) and `Calculation::attempt` (`:793-800`) already handle every
non-`Branch` error by truncating and returning it, so they need no change.

The gate (new code, placed after `CraftError`):

```rust
/// What a running calculation may do now (AE2's CraftingCalculation monitor: handlePausing / simulateFor).
pub struct Gate { state: Mutex<GateState>, changed: Condvar }

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum GatePhase {
    /// Parked at a pause point (or not yet at its first), waiting for a slice.
    Waiting,
    /// Inside a slice.
    Running,
    /// `calculate_gated` returned (planned, failed, cancelled or panicked).
    Done,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Slice {
    /// Wall-clock time from the grant (the server's per-tick budget).
    For(std::time::Duration),
    /// This many pause points, PAUSE_EVERY steps each (tests, `/ae2debug plan`).
    Steps(u64),
    /// To the end (tests).
    Unbounded,
}

struct GateState { phase: GatePhase, slice: Option<(Slice, Instant)>, steps_left: u64, cancelled: bool, pauses: u64 }

impl Gate {
    pub fn new() -> Arc<Gate>;                      // phase Waiting, no slice
    /// Server side, never blocks: a Waiting gate runs for `slice`; a Running one gets its slice replaced.
    pub fn grant(&self, slice: Slice);
    /// Wakes a parked worker; its next pause point answers Err(Cancelled).
    pub fn cancel(&self);
    pub fn is_cancelled(&self) -> bool;
    pub fn phase(&self) -> GatePhase;
    /// Pause points passed (progress: about pauses * PAUSE_EVERY steps).
    pub fn pauses(&self) -> u64;
    /// Blocks until the worker is not Running (parked or done). Tests and shutdown only, never the server tick.
    pub fn wait_settled(&self) -> GatePhase;
    /// Worker side. Cancelled → Err(Cancelled). Inside its slice → Ok. Slice used up → phase Waiting,
    /// notify, wait for grant or cancel.
    pub(crate) fn pause_point(&self) -> Result<(), CraftError>;
    fn finish(&self);                               // phase Done, notify (called by a drop guard)
}

/// `calculate` on a worker: waits at a first pause point for its first slice (AE2's run() calls handlePausing first),
/// then plans with `max_steps`, gated by `gate`. Marks the gate Done however it returns, panics included.
pub fn calculate_gated(
    service: &dyn CraftingService,
    storage: &KeyCounter,
    output: &AeKey,
    amount: i64,
    strategy: CalculationStrategy,
    gate: &Arc<Gate>,
    max_steps: u64,
) -> Result<CraftingPlan, CraftError>;
```

`calculate` (`:736`) keeps its signature and behaviour. All existing callers stay valid: the unit tests in
`eta.rs`, `execution.rs`, `storage.rs` and `autocraft.rs`, and the `crafting.rs` tests. Update the module header
(`:7-8`) to describe the gated worker in place of "runs to the end in one call".

### 3.2 `src/planner.rs` (new; API in seam S1-0, body in lane L1)

```rust
//! The crafting calculations in flight (AE2's CraftingService.CRAFTING_POOL and TickHandler.craftingJobs): each on
//! its own worker thread over a snapshot, granted `craftingCalculationTimePerTick` ms a level tick, split among that
//! level's calculations.

pub(crate) const MAX_RUNNING: usize = 4;                 // D3
pub(crate) const UNCLAIMED_TTL: u64 = 200;               // level ticks a Ready result waits for its owner's poll
pub(crate) const STACK_BYTES: usize = 16 << 20;           // worker stack (recursion is MAX_DEPTH = 128 levels deep)

/// Who a calculation is for: one at a time each (a new begin cancels the old one).
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub(crate) enum Owner {
    /// CraftConfirmMenu of this player.
    Player(u128),
    /// A machine's request: crafting card, interface, or `api::crafting::request` (its requester's position).
    Machine { dim: &'static str, pos: Pos, key: AeKey },
    /// `/ae2debug plan` at this position.
    Debug { dim: &'static str, pos: Pos },
}

/// Everything a worker needs, owned (taken on the server thread when the calculation begins).
pub(crate) struct Request {
    pub owner: Owner,
    pub dim: &'static str,                    // the level whose ticks grant its slices
    pub book: PatternBook,
    pub stock: KeyCounter,
    pub output: AeKey,
    pub amount: i64,
    pub strategy: CalculationStrategy,
}
const _: fn() = || { fn send<T: Send + 'static>() {} send::<Request>(); };

pub(crate) enum Poll {
    /// Queued or computing.
    Calculating,
    /// Finished; taken out of the planner by this poll.
    Ready(Result<CraftingPlan, CraftError>),
    /// Nothing for this owner (never begun, cancelled, or expired).
    Nothing,
}

/// One calculation in the debug listing.
pub(crate) struct Progress { pub owner: Owner, pub dim: &'static str, pub phase: GatePhase, pub steps: u64, pub ticks: u64 }

/// The registry. A plain value, so that tests own their own; the server's is a static.
#[derive(Default)]
pub(crate) struct Planner { /* jobs: HashMap<Owner, Job>, dying: Vec<(Arc<Gate>, JoinHandle<..>)>, ticks: HashMap<&'static str, u64> */ }

enum JobState {
    Queued(Box<Request>),
    Running(JoinHandle<Result<CraftingPlan, CraftError>>),
    Ready(Result<CraftingPlan, CraftError>, u64 /* level tick it became ready */),
}
struct Job { dim: &'static str, gate: Arc<Gate>, state: JobState, begun: u64 }

impl Planner {
    /// Replaces `req.owner`'s calculation (the old one is cancelled and joined later). Spawns the worker now if
    /// fewer than MAX_RUNNING run, else queues it. A spawn error becomes Ready(Err(Bug)), never silent.
    pub(crate) fn begin(&mut self, req: Request);
    /// Ready is answered once. A Running job whose thread finished is joined here, so a result is ready the same
    /// tick the worker ends.
    pub(crate) fn poll(&mut self, owner: &Owner) -> Poll;
    /// Cancels and forgets; true if there was one.
    pub(crate) fn cancel(&mut self, owner: &Owner) -> bool;
    pub(crate) fn is_calculating(&self, owner: &Owner) -> bool;
    /// One level tick of `dim`: reap finished workers into Ready, drop Ready results older than UNCLAIMED_TTL,
    /// join finished `dying` threads, start Queued jobs up to MAX_RUNNING, then grant `slice_for(n)` to each
    /// unfinished job of `dim` (n = how many of them run).
    pub(crate) fn tick_with(&mut self, dim: &'static str, slice_for: impl Fn(usize) -> Slice);
    /// Cancel every gate and join every thread (server stop).
    pub(crate) fn shutdown(&mut self);
    pub(crate) fn progress(&self) -> Vec<Progress>;
}

/// AE2's split: max(1, ms * 1000 / jobs) microseconds. Pure, unit-tested.
pub(crate) fn budget(ms_per_tick: i32, jobs: usize) -> Slice;

// The server's planner (static Mutex<Option<Planner>>), as the other modules keep their state:
pub(crate) fn begin(req: Request);
pub(crate) fn poll(owner: &Owner) -> Poll;
pub(crate) fn cancel(owner: &Owner) -> bool;
pub(crate) fn is_calculating(owner: &Owner) -> bool;
pub(crate) fn level_tick(dim: &'static str);   // tick_with(dim, |n| budget(config().crafting_calculation_time_per_tick, n))
pub(crate) fn progress() -> Vec<Progress>;
pub(crate) fn forget_all();                    // shutdown, then None
```

The worker body is `crafting::calculate_gated(&req.book, &req.stock, &req.output, req.amount, req.strategy, &gate,
crafting::PLAN_THREAD_STEPS)`. It runs in a thread named `ae2-crafting-calculation` with `STACK_BYTES`.

`join()` maps `Err(panic)` to `CraftError::Bug("The crafting calculation failed (panic).")`.

Locking rule: the static `Mutex<Option<Planner>>` is taken only on the server thread. Workers touch only their
`Gate`. `shutdown` releases no lock while joining, and that cannot deadlock because workers never take the planner
lock.

Job states:

```
          begin (slot free)            grant/park ...              thread ends
 (none) ───────────────────► Running ─────────────────► Running ───────────────► Ready ──poll──► (none)
   │ begin (MAX_RUNNING busy)   ▲                                                  │
   └───────────► Queued ────────┘ tick_with (slot freed)                           └─ UNCLAIMED_TTL ticks ─► (none)
 any state ──cancel / begin same owner / shutdown──► (none); its thread → dying → joined on a later tick or at shutdown
```

### 3.3 `src/config.rs` (seam S1-0)

- Add the field `pub(crate) crafting_calculation_time_per_tick: i32` to `AeConfig` (`:15-77`), with the doc comment
  "AEConfig.craftingCalculationTimePerTick: ms of planning a level tick, split among its calculations."
- Set its default to `5` (`:79-…`).
- Replace the discarding call at `:315` with
  `let crafting_calculation_time_per_tick = common.int("craftingCPU", "craftingCalculationTimePerTick", 5);` and set
  the field in the struct literal at `:344-…`.
- No range: AE2's `addInt` has none, and `budget` handles `<= 0` as 1 µs (AE2's `max(1, …)`).
- `/ae2 reloadconfig` already re-reads the file (`:204-206`). Both options are read when used (each `level_tick`,
  and each snapshot), so a reload takes effect at once.

### 3.4 `src/autocraft.rs` (signatures in seam S1-0, bodies in lane L2)

State (`:299-303`, `:319-320`): `PlanReq` stays. Add to `State`:

```rust
/// Players' calculations in flight: where their terminal was when it began (as PlanReq keeps it).
planning: HashMap<u128, (&'static str, Pos)>,
```

Player path. `plan_for` (`:1313-1356`) is split into three functions and then removed:

```rust
/// CraftConfirmMenu.planJob: the snapshot taken now; the calculation begins (a running one of this player's is
/// cancelled). Err for no terminal / not a terminal / "Network offline", as plan_for answered.
pub(crate) fn begin_plan(host: &mut dyn ServerHost, player: u128, key: &AeKey, amount: i64, strategy: CalculationStrategy) -> Result<(), String>;

/// CraftConfirmMenu.broadcastChanges' `job.isDone()`: None while calculating (or nothing begun); Some(Ok(text))
/// with the `#plan` text, the PlanReq kept for `start`; Some(Err(text)) when it failed (Cancelled answers None).
pub(crate) fn poll_plan(player: u128) -> Option<Result<String, String>>;

/// The `#plan` text (today's `:1332-1353`, unchanged).
fn plan_reply(plan: &CraftingPlan) -> String;
```

- `drop_plan` (`:1414-1416`) also calls `planner::cancel(&Owner::Player(player))` and removes `planning[player]`.
- `plan_state` (`:1358`) is unchanged. It answers `None` while calculating, so Start and Enter stay no-ops
  (`src/submenu.rs:601-604`).

Snapshot, shared by every path (`craftingSimulatedExtraction`, §4):

```rust
/// NetworkCraftingSimulationState's source: the grid's listed contents, each amount replaced by a simulated
/// extraction when `craftingSimulatedExtraction` is on; only > 0 kept.
fn planning_stock(host: &mut dyn ServerHost, pos: Pos) -> KeyCounter;

/// The pure half, unit-tested.
pub(crate) fn stock_from(listed: Vec<(AeKey, i64)>, simulated: bool, extract: impl FnMut(&AeKey, i64) -> i64) -> KeyCounter;
```

Machine path. `request_for_machine` (`:1583-1627`) becomes poll-or-begin, and `MACHINE_PLAN_STEPS` (`:1576-1577`)
goes:

```rust
pub(crate) enum MachinePlan {
    /// The job's id and how many it makes (today's Ok).
    Started { id: u128, amount: i64 },
    /// Its calculation is in flight: ask again on a later tick.
    Calculating,
}

pub(crate) fn request_for_machine(host: &mut dyn ServerHost, pos: Pos, key: &AeKey, amount: i64) -> Result<MachinePlan, String>;
```

Body, with owner = `Owner::Machine { dim, pos, key }`:

1. `parts.is_empty()` → `"Network offline"`. `amount <= 0` → `"nothing to craft"`. This order is unchanged
   (`:1586-1595`).
2. `planner::poll(&owner)`:
   - `Calculating` → `Ok(Calculating)`.
   - `Ready(Err(e))` → `Err(e.to_string())`.
   - `Ready(Ok(plan))` → the tail of today's function. `plan.simulation || amount <= 0` → `"Missing ingredients"`.
     Then `grid_crafting` → `"already crafting"` (re-checked: another job may have started meanwhile). Then pick a
     CPU, `CpuNet`, `submit` and `debug` as at `:1614-1626` → `Ok(Started { id, amount })`.
   - `Nothing` → today's pre-checks (`:1596-1606`: already crafting, not craftable, no free CPU), then
     `planner::begin(Request { owner, dim, book, stock: planning_stock(host, pos), output: key, amount:
     amount.min(i32::MAX), strategy: CraftLess })` → `Ok(Calculating)`.

A calculation in flight keeps the amount it began with, as `MultiCraftingTracker` keeps its future.

Debug command (lane L2 writes the handler; lane L3 registers it):

```rust
/// `/ae2debug plan <x> <y> <z> <key> <amount> [less]`: begins Owner::Debug at the grid of that position.
/// `/ae2debug plan <x> <y> <z>`: polls it: `calculating phase=<Waiting|Running> steps=<n>`,
///   `ready amount=<n> bytes=<n> simulation=<0|1> used=<k>:<n>,… missing=<k>:<n>,…`, `error <text>` or `none`.
///   A ready plan is kept as the position's debug plan.
/// `/ae2debug plan <x> <y> <z> cancel`: `cancelled` or `none`.
/// `/ae2debug plan <x> <y> <z> start`: submits the kept debug plan as a machine's (pick_cpu for automation):
///   `started <cpu number>` or `error <StartError::encode()>`.
/// `/ae2debug plans`: one `Progress` line per calculation in flight.
pub(crate) fn debug_plan(host: &mut dyn ServerHost, at: [f64; 3], words: &[&str]) -> Vec<String>;
```

### 3.5 `src/submenu.rs` (lane L3): CraftConfirmMenu on the server

- Add `calculating: bool` to `Sub` (`:279-…`, default `false` at `:317`).
- `confirm_tick` (`:552-574`) becomes:

```text
if s.plan_due && key:
    plan_due = false
    drop_plan(player)                                   // planJob: an earlier job cancelled, its result gone
    match begin_plan(host, player, key, amount, strategy):
        Ok  → calculating = true
        Err(e) → send "#error other {e}"                // as today's failed plan_for
if s.calculating:
    match poll_plan(player):
        None            → (still calculating; nothing sent: the client shows Calculating)
        Some(Ok(reply)) → calculating = false; then today's :561-573 unchanged (autoStart, else send #plan)
        Some(Err(e))    → calculating = false; send "#error other {e}"
(CPU list and #cpusel as today, :575-585)
```

- `"replan"` (`:733-742`) is unchanged. It sets `plan_due`, so the next tick cancels and begins again. As in AE2,
  the client keeps showing the old plan until the new one arrives (`CraftConfirmMenu.replan` does not clear it).
- `"cancel"` (`:744-…`), `end_host` (`:485-…`) and `close` already call `drop_plan`, which now cancels the
  calculation (AE2 `removed()`).
- `logged_out` (`:357-359`) also calls `crate::autocraft::drop_plan(player)`. Today a logged-out player's `PlanReq`
  is never dropped. That is an existing leak (finding F2), and it would now also leave a worker running.

### 3.6 `src/craft_screens.rs` (lane L6): CraftConfirmScreen on the client

No behaviour change is needed. The Calculating state already exists and already matches AE2:

| State | Shown | Anchor |
|---|---|---|
| Opened | `Overlay::Waiting`: title `"Crafting Plan - Calculating Please Wait..."`, empty table | `:689-695`, `:915-918` |
| Calculating | Start disabled (`startable` false), CPU button disabled, no CPU status line, **Cancel enabled** | `:935-951` |
| Cancel clicked | sends `cancel`; the server's `drop_plan` cancels the worker and reopens CraftAmount | `:1000-1003`; `src/submenu.rs:744-753` |
| Enter while calculating | sends `start`; the server ignores it (no plan) | `:1016-1024`; `src/submenu.rs:601-604` |
| Plan arrives | `#plan …` → `Overlay::Plan` | `:1449-1464` |
| Calculation fails | `#error other <text>` → CraftErrorScreen | `:1425-1438` |

Lane L6 only makes the Waiting → Plan transition unit-testable. It extracts
`fn plan_overlay(head: &str, rows: std::str::Lines<'_>) -> Option<Overlay>` from `:1449-1456`, and `from_server`
calls it. No drawing changes.

### 3.7 `src/craft_cards.rs` (lane L4): export bus and interface crafting cards

- Add `planning: HashMap<At, (i64, Who)>` to `Requests` (`:45-60`). These are machine requests whose calculation is
  in flight.
- `may_ask` (`:68-73`) adds `&& !self.planning.contains_key(&(dim, pos, key.clone()))`.
- `level_tick` (`:209-251`):
  1. First, re-poll every `planning` entry of `dim` through `request_for_machine`. These polls do not count against
     `PER_TICK`: a poll that is still calculating does no work. `Ok(Started)` → `jobs.insert` (as at `:239-241`) and
     remove from `planning`. `Ok(Calculating)` → keep. `Err` → `retry.insert` (as at `:243-245`) and remove.
  2. Then drain up to `PER_TICK` new requests from `queue` (`:221-231`). `Ok(Calculating)` → `planning.insert`.
- Change the `PER_TICK` comment (`:24`) to "begun (snapshotted) in one level tick". `forget_all` is unchanged: the
  planner's own `forget_all` cancels the workers.

### 3.8 `src/api/mod.rs` and `src/api/crafting.rs` (seam S1-0): `ae2::api::crafting` compatibility

- `ApiError` (`src/api/mod.rs:206-226`, `#[non_exhaustive]`) gains a variant, so adding it is not a breaking change:

```rust
/// The grid is still working the request out (AE2's crafting calculation future not done): ask again later.
Calculating,                  // Display: "crafting calculation in progress"
```

- `request` keeps its exact frozen signature (`src/api/crafting.rs:116`).
  - `Ok(MachinePlan::Started { id, amount })` → `Ok((record_request(id, requester), amount))`, as today.
  - `Ok(MachinePlan::Calculating)` → `Err(ApiError::Calculating)`.
  - Calling again with the same `pos` and `key` polls the same calculation.
- Change the module doc (`:3-6`) from "Requests are answered at once …" to: "The first call begins the calculation
  and answers `Calculating`. Later calls with the same position and key answer it once it is planned and
  started, as AE2's `MultiCraftingTracker` polls its future."
- `docs/addon-api.md:201` gets the same sentence in its `request` row.
- Old callers stay correct without changes. Any caller that treats an `Err` as "try again later" (ME Requester does)
  ends up with the job.

### 3.9 `src/addons/merequester/logic/mod.rs` (lane L5)

`try_request_slot` (`:221-247`, the match at `:237-246`): add `Err(ApiError::Calculating) => slot.status = RequestStatus::Plan`. This is
upstream's state exactly (REQUEST → PLAN while the future runs → LINK). `tick_slot` already re-polls `Plan`
(`:271-276`), and `Plan.to_client()` is already `Idle` (`:58`). Update the PARITY row in
`docs/addons/merequester/PARITY.md:53` once in-game evidence shows `PLAN`.

### 3.10 `src/storage.rs` (lane L2)

Next to `contents` (`:845-850`), add:

```rust
/// The listed contents with each amount replaced by `extract(Simulate)` from the same storage (one open, no power
/// check: AE2's storage service inventory, not StorageHelper.poweredExtraction). Only > 0 kept.
pub(crate) fn contents_extractable(host: &mut dyn ServerHost, scope: Scope, own: Own<'_>) -> Vec<(AeKey, i64)>;
```

It is implemented inside a single `with_storage` closure. `planning_stock` calls `contents(...)` when the option is
off and `contents_extractable(...)` when it is on. Its logic stays testable through `stock_from`.

### 3.11 `src/lib.rs` (lane L3): wiring

- `mod planner;` (seam S1-0).
- `level_tick_post` (`:488-…`): add `{ let _s = crate::perf::sub("planner"); planner::level_tick(dim); }` right
  after the `autocraft` line (`:505`). Grants follow the level's own ticks (AE2: per level).
- `server_stopped` (`:722-…`): `planner::forget_all();` **first**, before `autocraft::forget_all()`.
- `player_logged_out` (`:696-701`): `autocraft::drop_plan(event.player);`.
- `server_starting` (`:703-…`): `commands::add_debug("plan", autocraft::debug_plan);` and
  `commands::add_debug("plans", autocraft::debug_plan);`. The handler reads its name from `words`. If it cannot,
  register `plans` to a second fn.

---

## 4. `craftingSimulatedExtraction`

Upstream (`NetworkCraftingSimulationState` constructor): for each `(key, amount)` of the cached inventory, the
amount is `simulated ? extract(key, amount, SIMULATE, src) : amount`, and only `> 0` is kept. It runs once per
calculation, on the server thread, when the calculation begins.

Port:

| Where | What |
|---|---|
| `autocraft::planning_stock` | `stock_from(contents or contents_extractable, config().crafting_simulated_extraction, …)`. It is called by `begin_plan`, by `request_for_machine` on begin, and by `debug_plan`, on the server thread |
| `crafting::SimulationStack::new` (`src/crafting.rs:225-233`) | unchanged: still keeps only `amount > 0`, so a key that extracts 0 drops out, as upstream |
| Not here | `stored_amount` (`src/autocraft.rs:1363`, CraftAmountMenu's "craft missing") reads `getCachedInventory()` upstream too, so it stays on `contents` |

Effect, concrete: a storage bus with **Access: Insert only** and **Storage filter: Show all** (`report_all`) lists a
chest's 4 oak logs, but `extract` answers 0 (`src/parts.rs:1058-1060`). Requesting 16 oak planks then gives:

| `craftingSimulatedExtraction` | Plan | Start |
|---|---|---|
| `false` (default) | `simulation=0`, uses 4 logs from storage | `submit` fails: `MissingIngredient(4 oak_log)` (`src/execution.rs:306-313`) → CraftErrorScreen |
| `true` | `simulation=1`, missing 4 logs ("Partial Plan") | disabled |

This matches AE2 with the same bus settings, where `MEInventoryHandler` with WRITE access lists but does not extract.

---

## 5. Lanes

Seam first, then six parallel lanes. Each lane owns its files. The line counts are rough sizes of the Rust each lane
adds or changes.

| Lane | Owns | Does | Depends on |
|---|---|---|---|
| **S1-0 seam** | `src/crafting.rs`, `src/planner.rs` (new: types and signatures, bodies `todo!("s1-l1")`), `src/config.rs`, `src/api/mod.rs`, `src/api/crafting.rs`, `src/lib.rs` (`mod planner;` only), `src/autocraft.rs` (new signatures with `todo!("s1-l2")` bodies, `MachinePlan` and the new `request_for_machine` return type), `src/craft_cards.rs` (match `MachinePlan`; `Calculating` handled as a retry until L4) | §3.1 in full with tests T1-T6, §3.2 API, §3.3, §3.8. The tree compiles and `cargo test` passes except `todo!` paths, which no test reaches | — (~220 lines) |
| **L1 planner** | `src/planner.rs` | §3.2 bodies, tests P1-P8 | S1-0 (~300) |
| **L2 autocraft** | `src/autocraft.rs`, `src/storage.rs` | §3.4 bodies, §3.10, §4, `debug_plan`, tests A1-A5 | S1-0 (~220) |
| **L3 wiring** | `src/submenu.rs`, `src/lib.rs` | §3.5, §3.11 | S1-0 (~60) |
| **L4 crafting cards** | `src/craft_cards.rs` | §3.7, tests C1-C2 | S1-0 (~60) |
| **L5 requester** | `src/addons/merequester/logic/mod.rs`, `docs/addon-api.md` | §3.9, §3.8 doc row, test M1 | S1-0 (~20) |
| **L6 confirm screen** | `src/craft_screens.rs` | §3.6 refactor, test S1 | S1-0 (~40) |
| **L7 in-game** | `tests/ae2/planner.sh` (new), `tests/lib/kit.sh`, `tests/lib/README.md` | §7 suite. Fix `ae2_config` to edit `config/ae2/common.json` (finding F1) | none for writing; running needs L1-L4 |
| **Integrate** | — | Merge S1-0 then L1-L6. `cargo test`, `cargo clippy`, `cargo test --release -- --ignored` (T6b). Run `tests/ingame.sh tests/ae2/planner.sh` and `tests/ingame.sh merequester` | all |
| **L8 parity** (after a Windows PC run) | `PARITY.md` | rows 457-458 → `Same`, with the evidence log name. Line 17: Linux VM runs do not count | Integrate + PC evidence |

---

## 6. Unit tests

### `src/crafting.rs` (S1-0)

Shared fixture `tool_chain()`. Pattern `plate`: inputs `test:hammer ×1`, `test:ingot ×1`; outputs `test:plate ×1`,
`test:hammer ×1`. Giving back its input sets `limit_qty`, so it crafts one at a time, about 2 steps per plate.
Storage: `test:hammer ×1` and `test:ingot ×N`.

| Test | Asserts |
|---|---|
| T1 `gated_plan_equals_direct` | `calculate_gated` with `grant(Unbounded)` and `calculate` give the same `pattern_times`, `used_items`, `missing_items`, `bytes` and `simulation` on every existing fixture (`book()`, cake, gold/iron) |
| T2 `pauses_and_resumes` | N = 50,000, on a spawned thread. `grant(Steps(1))` → `wait_settled() == Waiting`, the thread is not finished, `pauses() >= 1`. Loop `grant(Steps(64))` + `wait_settled` until `Done`. The result equals direct `calculate` (with `limit_calculation(PLAN_THREAD_STEPS)`). More than one pause was needed |
| T3 `no_slice_no_progress` | spawn, `wait_settled() == Waiting`, `pauses() == 0`: nothing runs before the first grant (AE2 `run()` → `handlePausing()` first) |
| T4 `cancel_mid_plan` | N = 50,000, `grant(Steps(1))`, `wait_settled`, `cancel()`. Joining gives `Err(CraftError::Cancelled)`, and the phase is `Done` |
| T5 `too_big_keeps_its_text` | `max_steps = 10` → `Err(TooBig)`. `to_string()` is today's sentence |
| T6 `worker_cap_covers_old_machine_cap` | N = 120,000 (about 240k steps). With `limit_calculation(200_000)`, direct `calculate` → `Err(TooBig)`: the old machine cap at `:1577` really refused it. `calculate_gated(..., PLAN_THREAD_STEPS)` → `Ok`, `times_of("plate") == N`, `used ingot == N` |
| T6b `#[ignore]` `worker_cap_covers_old_player_cap` | as T6 with N = 600,000 against `limit_calculation(1_000_000)` (release-only: `cargo test --release -- --ignored`) |

### `src/planner.rs` (L1). Each test owns a `Planner` value, not the static one, and uses distinct owners

| Test | Asserts |
|---|---|
| P1 `begin_tick_poll` | `begin`; `poll == Calculating`; `tick_with(d, \|_\| Unbounded)` + settle → `poll == Ready(Ok(plan))` equal to direct; next `poll == Nothing` |
| P2 `begin_replaces` | two begins for one owner. The first gate is cancelled, and only the second result is answered |
| P3 `cancel_forgets` | `cancel` → true, `poll == Nothing`. After `shutdown` the thread is joined (gate `Done`) |
| P4 `max_running_queues` | `MAX_RUNNING + 2` begins → `MAX_RUNNING` Running and 2 Queued. After the running ones finish and a tick passes, the queued ones run |
| P5 `budget_split` | `budget(5, 1) == For(5000µs)`, `budget(5, 2) == For(2500µs)`, `budget(0, 3) == For(1µs)`, `budget(-4, 1) == For(1µs)` |
| P6 `levels_granted_apart` | jobs in `"a"` and `"b"`. `tick_with("a", Steps(1))` advances only `a` (`b`'s `pauses() == 0`) |
| P7 `unclaimed_expires` | Ready, then `UNCLAIMED_TTL + 1` ticks without a poll → `poll == Nothing` |
| P8 `shutdown_joins_all` | 3 begins (one Waiting, one mid-slice, one Queued) → `shutdown` returns, and no `JoinHandle` remains |

### `src/autocraft.rs` (L2)

| Test | Asserts |
|---|---|
| A1 `stock_cached_when_not_simulated` | `stock_from(listed, false, \|_, _\| panic!())` equals `listed` (> 0 only) |
| A2 `stock_simulated_extraction` | listed `log ×4`, `dirt ×10`; extract answers `0` and `6` → stock has no log and `dirt ×6` |
| A3 `simulated_extraction_changes_the_plan` | `book()` with `log ×4` listed and unextractable. `false` → `calculate(planks, 16)` gives `simulation == false`, used logs 4. `true` → `simulation == true`, missing logs 4 |
| A4 `plan_reply_format` | golden text of `plan_reply` for the `crafts_from_storage` plan: `#plan <bytes> 0 8 <key>` + rows, byte for byte today's format |
| A5 `machine_outcome` | the extracted "Ready(Ok)" tail: `simulation` → `"Missing ingredients"`; `final_output.amount <= 0` → the same |

### `src/craft_cards.rs` (L4)

| Test | Asserts |
|---|---|
| C1 `planning_blocks_a_second_ask` | after `planning.insert`, `want` for the same machine and key → false; for another key → true |
| C2 `planning_ends_in_job_or_retry` | `Started` moves it to `jobs`; `Err` moves it to `retry` |

### `src/addons/merequester/logic/mod.rs` (L5)

| Test | Asserts |
|---|---|
| M1 `calculating_is_plan` | the backend answers `Err(Calculating)` then `Ok`. The slot goes `Request → Plan → Link`, and `Plan.to_client() == Idle` still |

### `src/api/crafting.rs` (S1-0)

| Test | Asserts |
|---|---|
| X1 `request_signature_frozen` | `let _: fn(&mut dyn ServerHost, Pos, &AeKey, i64, Requester) -> Result<(CraftingLink, i64), ApiError> = request;` |
| X2 `error_mapping_covers_machine_errors` | unchanged (`:217`) and still passing |

### `src/craft_screens.rs` (L6)

| Test | Asserts |
|---|---|
| S1 `plan_overlay` | `#plan 128 0 8 <key>` + a row → `Overlay::Plan` with bytes 128, not simulation, 1 row. `#cpusel …` and `#started 1` → `None`, so the overlay stays Waiting |

---

## 7. In-game test plan (`tests/ae2/planner.sh`, run with `tests/ingame.sh tests/ae2/planner.sh`)

This suite runs only on a local singleplayer game started by the kit. Its fixture uses its own pad, away from the
selftest and merequester pads.

**Fixture.** `pad 40 -4 56 12 100`, then `me_network 44 100 0`. Place a 1k crafting storage block (one-block CPU)
and a pattern provider on the cables. Put two processing patterns in the provider with `item replace block
<provider> container.<i> with ae2:processing_pattern[...]`. Lane L7 derives the exact component text from
`pattern_stack_subs` (`src/autocraft.rs:134`) and `read_entries` (`:114`), and checks it with
`/ae2debug plan … minecraft:iron_nugget 1`, which must answer `ready`:

- P-chain: `minecraft:bucket ×1` + `minecraft:iron_ingot ×1` → `minecraft:iron_nugget ×1` + `minecraft:bucket ×1`.
  It gives back its input, so it crafts one at a time.
- P-planks: `minecraft:oak_log ×1` → `minecraft:oak_planks ×4`.

Nothing needs to run: these tests only plan, and submit where noted.

### 7.1 `craftingCalculationTimePerTick`

| # | Steps | Check |
|---|---|---|
| 1 | `/ae2debug plan $ME_PORT minecraft:iron_nugget 600000` (empty storage, so the simulated attempt walks every iteration: about 1.2M steps, over the old 1,000,000 cap) | the reply is `calculating` |
| 2 | `w 1`, then `/ae2debug plans` | one line, `phase=Waiting` or `Running`, `steps` below the total: the plan is spread over ticks |
| 3 | `eventually "plan ready" 200 5 "ready" say "ae2debug plan $ME_PORT"` | `ready … simulation=1 … missing=minecraft:iron_ingot:600000`. On `main` this answers the "too much to work out" error, and the evidence log records both |
| 4 | Edit `craftingCPU.craftingCalculationTimePerTick` to `1` (fixed `ae2_config`), then `/ae2 reloadconfig`. Repeat 1-3 and count the ticks to ready (`T1`). Set it to `20`, reload, and repeat (`T20`) | `T1 > T20`: the option governs the pace |
| 5 | Begin again, then `/ae2debug plan $ME_PORT cancel` | `cancelled`; within 2 ticks `/ae2debug plans` lists nothing |
| 6 | Begin again, then `kit_relaunch` | the game stops without hanging (`server_stopped` joins). After the relaunch `/ae2debug plans` is empty |
| 7 | `/ae2 tickmonitor true` during step 1 at `20` ms, then `false` | evidence only: AE2's logged time per tick stays at the fixture's baseline (the server thread does not wait for the slice) |
| 8 | Machine path: `tests/ingame.sh merequester` (existing slice 1: 16 planks crafted) | still passes. The requester now goes through `PLAN`. If the suite exposes slot state, assert `Plan` was seen once |

### 7.2 `craftingSimulatedExtraction`

**Setup.** Place a chest beside the network with a storage bus (cable part) facing it, and `item replace block
<chest> container.0 with minecraft:oak_log 4`. Open the bus (`c interact`) and set **Access: Insert only** and
**Storage filter: Show all** with `c click-at`. Lane L7 takes the button positions from the storage bus screen layout
in `src/parts.rs` (`BTN_ACCESS = 9` at `:42`, `BTN_REPORT = 7` at `:40`) and confirms the tooltips with `c ui`.

| # | Steps | Check |
|---|---|---|
| 1 | Default config: `/ae2debug plan <bus-grid pos> minecraft:oak_planks 16`, then poll | `ready … simulation=0 … used=minecraft:oak_log:4` |
| 2 | `/ae2debug plan <pos> start` | `error missing 4 minecraft:oak_log`; the chest still holds 4 logs (`c container <chest>`) |
| 3 | `craftingSimulatedExtraction` → `true` (`ae2_config`), `/ae2 reloadconfig`, then repeat 1 | `ready … simulation=1 … missing=minecraft:oak_log:4` |
| 4 | Set it back to `false` and reload | step 1's answer again |

### 7.3 Player screen (manual; done on the Windows PC and recorded with `shot`)

The terminal's entry list is not exposed to `sunrise-ctl`, so this part is done by hand. On a terminal with
P-chain, ask for 600000 iron nuggets (CraftAmount → Next).

1. CraftConfirm shows "Crafting Plan - Calculating Please Wait..." with Start disabled (`shot confirm-calculating`).
2. Click **Cancel**. CraftAmount reopens, and `/ae2debug plans` is empty.
3. Next again and wait. The plan shows "Partial Plan (Missing Ingredients)" (`shot confirm-ready`).
4. With the simulated-extraction setup from §7.2 and the option on, ask for 16 planks. The plan is partial with
   4 logs missing. With the option off, the plan is complete, and Start shows CraftErrorScreen "missing ingredient"
   (`shot extraction-off-error`).

All 7.1 and 7.2 checks passing on the Windows PC, plus the 7.3 screenshots, move both rows to `Same` (lane L8).

---

## 8. Divergences kept (written into the PARITY notes)

1. The server does not block for the slice. AE2 blocks its main thread for `simulateFor`. The budget means the
   same thing (at most N ms of planning a level tick, split among the level's calculations), at no server tick
   cost. See D1.
2. Patterns are snapshotted when a calculation begins. AE2's worker reads the live crafting service while the main
   thread waits. Storage is a snapshot in both. A pattern removed mid-calculation is still caught when the job is
   submitted.
3. At most `MAX_RUNNING` workers run at once, and the rest queue. AE2 uses an unbounded cached pool, serialized by
   the lockstep. See D3.
4. The `PLAN_THREAD_STEPS` cap stays: an error instead of a calculation that never ends. AE2 has no cap. See D2.
5. A machine removed while its request is calculating does not cancel it. The result expires unclaimed
   (`UNCLAIMED_TTL`), or a crafting card's entry submits once and the output goes into the network. AE2's
   `MultiCraftingTracker.cancel()` cancels on removal. This is acceptable for S1, and a follow-up can call
   `planner::cancel` from the machines' removal hooks.

## 9. Open decisions (recommended option first)

- **D1. Slice style.** (a) Non-blocking grants: the server never waits; this is the spec as written. (b)
  AE2-exact lockstep: `level_tick` calls `wait_settled()` after granting, so the server pays the N ms itself. That
  is a one-line switch inside `Planner::tick_with` if the owner wants exact tick-time parity.
- **D2. Step cap.** (a) Keep `PLAN_THREAD_STEPS = 20_000_000` on workers, so a runaway request ends with the "too
  much" error. (b) No cap, as AE2: only Cancel or the server stopping ends it, and a machine's runaway calculation
  occupies a worker for good.
- **D3. Concurrency.** (a) `MAX_RUNNING = 4`. (b)
  `std::thread::available_parallelism().saturating_sub(1).clamp(1, 8)`. (c) Unbounded, as AE2.
- **D4. Addon API shape.** (a) `request` answers `Err(ApiError::Calculating)` until ready: no new function, the
  frozen signature is kept, and old callers retry naturally. (b) Add `begin_request` and `poll_request` and keep
  `request` synchronous. That needs a synchronous planner path on the server thread, the degraded fallback this
  design removes.

## 10. Findings (recorded, not in S1's scope unless noted)

- **F1.** `tests/lib/kit.sh:85-97` (`ae2_config`) edits `config/ae2/common.toml`. The mod reads and writes
  `config/ae2/common.json` (`src/config.rs:11`), so the helper returns 1 ("no … yet") on every run.
  `tests/lib/README.md` has the same mistake. Lane L7 fixes it because §7 needs it.
- **F2.** `autocraft::State.plans` is never dropped when a player logs out (`src/lib.rs:696-701` does not call
  `drop_plan`). Lane L3 fixes this, because a running worker would now leak with it.
- **F3.** `crafting.rs:414-415` has a stray doc line ("What a request carries down the tree.") above the step
  constants. The seam rewrites that block.
- **F4.** The plan for a player on the server thread silently inherits whatever `limit_calculation` the last
  machine request set, because the thread-local persists (`:1330` vs `:1611`). This goes away with the seam.
