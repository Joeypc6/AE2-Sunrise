# AE2 Base Slice S6: dedicated-server multiplayer audit and sync fixes

Scope: every `src/*.rs` module of the AE2 base and ME Requester slice 1 (`src/addons/merequester/**`).
Base: `int/ae2-base` @ `11e7e83`. All `file:line` anchors are at that commit. Effort is given in lines of Rust only.

Severity:

- **P0**: a crash, or a desync that persists on a dedicated server.
- **P1**: a two-player bug, a security or authorization gap, a leak, or a dedicated-only desync that the server corrects.
- **P2**: polish, or a bounded leak.

---

## 0. Summary

| Id | Sev | Finding | Fix LOC |
|---|---|---|---|
| P0-1 | P0 | `bus::cell()` caches client reads in the server's `CELLS` map. On a dedicated client nothing ever invalidates them, so prediction and slot rules use stale parts | 15 |
| P1-1 | P1 | `autocraft` screen dedupe (`sent`) and per-player plans survive close, logout and client restart, so a screen can open blank | 20 |
| P1-2 | P1 | ME Requester menu has no reach check: it can be edited from anywhere in the level | 10 |
| P1-3 | P1 | ME Requester `merequester:ui` has no size cap or rate limit, and each message broadcasts to every viewer | 4 |
| P1-4 | P1 | `ticks::wake_all()` runs on every serverbound payload, including the bus aim stream, so sleeping devices wake once per player per aim change | 12 |
| P1-5 | P1 | Client slot-rule prediction reads server-only maps (`STORE.viewers`, `OPEN.players`), and the server's no-pos fallback reads another player's or the LAN host's open part | 20 |
| P1-6 | P1 | `LADDERS` is one set for both sides, keyed by `Pos` with no dimension, so server climbing disagrees with the client across levels | 12 |
| P1-7 | P1 | `storage::quick_move` with no acting player credits the first viewer of the terminal (wrong player's inventory) | 3 |
| P1-8 | P1 | Every payload registrar declares version `"1"` forever, so builds with different wire grammars join each other and misparse | 6 |
| P2-1 | P2 | No `client_player_logging_out` reset: client statics carry over to the next server or world | 40 |
| P2-2 | P2 | Logout leaves per-player server state (bus aims and opens, encoder amounts, Ctrl held); `AIMS` has no dimension | 20 |
| P2-3 | P2 | ME Requester `STATES` and `SESSIONS` are never reset on `server_stopped` | 8 |
| P2-4 | P2 | ME Requester session replace race: `menu_removed` of the old window deletes the new session | 8 |
| P2-5 | P2 | Config is per process: a dedicated client shows its own battery sizes, `power_tr` and requester count, not the server's | 40 |
| P2-6 | P2 | Server-thread terminal layouts read the client's GUI size (LAN host) | 6 |
| | | **Total** | **≈224** |

The base was written with LAN guests in mind (`screens::on_server_thread`, `bus::Open::client`, per-player session
maps everywhere), so most of it is already separated by side. What is left are the places where a client-side hook
(`menu_slot_rules`, `use_*` prediction, `is_ladder`) reaches a map that only the server fills, plus cleanup and
authorization gaps.

---

## 1. Method and ground truth

- **Hook sides** come from the pinned SDK's hook declarations (`sunrise-mod-vocab/src/hooks/*.rs`, `side = ...`):
  - server only: `block_changed`, `menu_quick_move`, `menu_clicked`, `menu_button`, `menu_still_valid`,
    `menu_removed`, `clone_item_stack`, `block_signal`, `player_logged_out`, `player_container_close`;
  - both sides: `menu_slot_rules` ("Runs on server and client prediction"), `is_ladder`, `collision_shape`,
    `use_without_item`, `use_item_on`, `right_click_block`;
  - client only: `client_player_logging_out` (present in the SDK, not implemented here).
- **Payload handlers** run on the receiving main thread by default (`HandlerThread::Main`). A serverbound handler
  therefore never races a level tick. A panicking handler is disabled for that session.
- **Disconnect order**: `PlayerList.remove` posts `player_logged_out`, then `Player.remove` closes the menu, so
  `menu_removed` and `player_container_close` follow the logout.
- **Statics**: every `static` was listed (`rg '^\s*(pub(\(crate\))? )?static '`), and each module's client entry
  points were traced (`client_tick_post`, `FromServer`, render, screen and tooltip hooks, both-sided Part hooks).

### Checked and sound (no action)

| Area | Why it is fine | Anchor |
|---|---|---|
| Wireless sessions and inbox | Per player, cleared on logout, 64-message cap per player | `src/wireless.rs:469`, `:1205-1219`, `:821-829` |
| Sub-menus (amount, confirm, priority) | Per player, cleared on logout; host reach checked each player tick | `src/submenu.rs:327`, `:357-359`, `:840-842` |
| Terminal viewers and streaming | Per player; `viewer_checked` drops stale or far records, including after logout | `src/storage.rs:1001-1046`, `:1634-1700` |
| Button and serverbound authorization | `viewer_for_button` checks the record, the level and 8-block reach | `src/storage.rs:1051-1066`; `src/parts.rs:2208-2220` |
| Bus aim from client | 64-byte cap, 8-block reach check | `src/bus.rs:2371-2390` |
| Sky chest lid | Openers counted per player and re-checked by reach and window | `src/sky_chest.rs:64-120` |
| Knife and hand tools | Sessions per player, cleared on logout | `src/handtools.rs:926-935` |
| Crafting start with two players | `start` re-checks the CPU at submit (`StartError::CpuBusy`) | `src/autocraft.rs:1401-1411` |
| Jade lines | Built server-side from `ServerHost` | `src/jade.rs:44` |
| Requester tick against payload | Both run on the server main thread, so `mutate_state` and the tick's write-back don't interleave | `src/addons/merequester/block/mod.rs:325-395` |
| Requester slot input | Index bounds and `batch.max(1)` are enforced server-side | `src/addons/merequester/logic/mod.rs:126-152` |
| `side = "both"` | `sunrise-mod.toml:8`. Every channel is registered in `register`, which runs on both sides | `src/lib.rs:419-447`, `src/commands_menu.rs:35-37`, `src/addons/merequester/ui/mod.rs:780-787` |

### Channel inventory

| Channel | Direction | Server-side guard |
|---|---|---|
| `bus::NET_BUS`, `parts::NET_PART`, `wireless::NET_WIRELESS`, `handtools::NET_TOOLS` | bidirectional (`src/lib.rs:427-429`) | 64 / 64 / 128 / 160-byte caps; `rate_ok` on parts and wireless |
| `autocraft::NET_CRAFT` | to server (`:430`) | 64-byte cap and `rate_ok` (`src/autocraft.rs:1196`) |
| `NET_PLAN`, `NET_CPU`, `NET_ENC`, `NET_PAT`, `NET_ASM`, `storage::NET_ITEMS`, `NET_EXTRAS`, `tool::NET_STATUS`, `priority::NET_PRIORITY`, `submenu::NET_SUB` | to client (`:431-445`) | n/a |
| commands menu channel | to client (`src/commands_menu.rs:36`) | n/a |
| `merequester:ui` | bidirectional (`src/addons/merequester/ui/mod.rs:786`) | **none** (P1-3) |

---

## 2. Findings and fix specs

### P0-1: the `CELLS` cache is shared across sides and never invalidated on a dedicated client

- `static CELLS` (`src/bus.rs:124`) is the server's cell cache. `cell()` (`src/bus.rs:137-149`) fills it on a miss
  from whatever host calls it.
- Client callers:
  - `bus::predict_claims` (`src/bus.rs:1748-1751`), through `devices::predict_use` (`src/devices.rs:357-366`) from
    `use_without_item` and `use_item_on` (`src/devices.rs:478-505`, `src/world.rs:650`, `:659`);
  - `bus::slot_rules` (`src/bus.rs:1783-1785`), through `menu_slot_rules`, which runs on both sides
    (`src/devices.rs:279-298`).
- Invalidation is server-only. The removals at `src/bus.rs:940`, `:1315` and `:1540` are reached from server
  paths (`block_changed` is server-only). The reset is `forget_all` at `server_stopped` (`src/lib.rs:722-746`),
  which a remote client never runs.
- **Dedicated client**: the first read of a cell stays forever, across part changes, dimension changes and even
  joins to other servers. After a part on a known cell is swapped or removed:
  - the client predicts the old part's use. It predicts Success on a removed terminal, so no block is placed, or
    Pass on a new screen part, so a ghost block appears until the server corrects it;
  - it applies the old part's slot rules in the cable-bus menu.
- **Integrated singleplayer**: the render thread inserts client-read cells into the server's map.

**Fix (`src/bus.rs`, `src/screens.rs`):**

1. Make `screens::on_server_thread()` `pub(crate)`. This is the seam; the function is at `src/screens.rs:144-146`.
2. In `cell()`, only the server thread reads or writes `CELLS`. Any other thread reads its own `DRAWN` entry
   (`src/bus.rs:1883`, kept fresh by `data_received` at `:1905-1919` and by `submit` at `:1983-1986`). When there
   is no entry, it falls back to `read_cell(&host.block_entity(level, pos)?.data(host)?)` with no insert.

**15 LOC.**

### P1-1: `autocraft` per-player screen dedupe and plans outlive the screen and the session

`State.sent: HashMap<(u128, channel), hash>` (`src/autocraft.rs:324`) suppresses a send equal to the last one
(`send_changed`, `:1739-1751`). It is cleared only by `resend` (`:1735`, access terminal clicks) and by the
`status` and `prefs` messages (`:1235`, `:1260`). By contrast, `parts::opened` clears its own `sent` on every open
(`src/parts.rs:2316-2320`).

If a client restarts and rejoins a dedicated server, then opens the same idle crafting CPU, encoding terminal,
pattern access terminal or assembler, the server sends nothing: the hash matches what the dead client was sent.
The screen stays blank until the data changes. Also:

- `plans` (a full `CraftingPlan`), `status_view` and `prefs` (`:320`, `:340`, `:344`) are never removed on logout;
- `player_logged_out` (`src/lib.rs:696-701`) has no autocraft call.

**Fix:**

- `src/autocraft.rs`: add `pub(crate) fn opened(player)`, which removes every `sent` entry of that player, and
  `pub(crate) fn logged_out(player)`, which drops `plans`, `sent`, `status_view` and `prefs` for the player.
  `requesters` stays: it is keyed by craft id and notifies on finish.
- `src/storage.rs:895-915`: `opened` and `opened_remote` call `crate::autocraft::opened(player)`.
- `src/lib.rs:696-701`: call `autocraft::logged_out` (fan-in lane L8).

**20 LOC.**

### P1-2: the ME Requester menu has no reach check

- `open_menu` builds `ModMenuOpen::new(key, title)` with no position (`src/addons/merequester/ui/mod.rs:206-216`),
  so the engine treats it as a blockless menu, whose `valid` starts true.
- `menu_still_valid` only checks that the requester's state exists (`:315-320`).
- `handle_client_payload` (`:273-298`) and `menu_button` (`:304-308`) then act on the session's position from
  any distance in the same level. AE2's menus close beyond 8 blocks (the base's equivalent is
  `src/storage.rs:1018-1024`).

**Fix:** in `menu_still_valid`, also require that `event.eye` is within 8 blocks of the session position's centre:

```rust
let c = [sess.pos[0] as f64 + 0.5, sess.pos[1] as f64 + 0.5, sess.pos[2] as f64 + 0.5];
let d2: f64 = (0..3).map(|i| (event.eye[i] - c[i]).powi(2)).sum();
d2 <= 64.0
```

A failed check closes the menu. `menu_removed` then drops the session, so payload and button handlers need no
change. Also set `request.pos = Some(pos)`, which tells the screen where the requester is.

**10 LOC.**

### P1-3: `merequester:ui` is unbounded and amplifies

- `FromClient::handle` → `handle_client_payload` (`src/addons/merequester/ui/mod.rs:273-280`, `:330-337`) has no
  length cap and no rate limit. Every other serverbound channel has both (see the channel inventory).
- Each accepted `toggle` or `submit` calls `sync_viewers` (`:170-185`), which sends to every viewer of that
  requester.

**Fix:** first line of `handle_client_payload`:
`if data.len() > 64 || !crate::storage::rate_ok(player) { return; }`. **4 LOC.**

### P1-4: `wake_all` on every serverbound payload

- `FromClient::handle` calls `ticks::wake_all()` before dispatching (`src/lib.rs:120`).
- `bus::draw_outline` sends an `aim` message every time the crosshair's cell or part changes
  (`src/bus.rs:2393-2403`, sent from `client_tick` at `:2360-2363`).
- `wake_all` bumps the global epoch (`src/ticks.rs:29`, `:44-46`), so every sleeping device in every level runs
  next tick.
- With several players looking around cable buses, device sleep is effectively off. The cost scales with the
  number of players.

**Fix (`src/lib.rs`, `src/parts.rs`):**

- Remove the blanket wake.
- `NET_BUS` (aim) and `NET_TOOLS` wake nothing.
- `NET_PART` wakes the emitter it changed: `crate::ticks::wake(dim, pos)` after `src/parts.rs:2219`.
- `NET_CRAFT` and `NET_WIRELESS` keep `wake_all`. They are rate-limited (`rate_ok`), and opening a menu already
  wakes everything (`src/lib.rs:652`, `:675`).

**12 LOC.**

### P1-5: client slot prediction reads server maps; the server's no-pos fallback reads the wrong player

- `devices::hidden_slot` (`src/devices.rs:1184-1190`) asks `storage::chest_term_open(player)`
  (`src/storage.rs:995-997`), which reads `STORE.viewers`, filled only by the server. On a dedicated client it is
  false, so while the ME chest is in terminal mode the client predicts its hidden cell slot can take a shift-clicked
  cell.
- `bus::on_open_side` (`src/bus.rs:1806-1815`) reads `OPEN.players`, which only the server fills. On a client it
  is always "no refusal", so other sides' slots are predicted placeable. The server corrects both, so the player
  sees a ghost item.
- `bus::slot_rules` with `pos == None` (`src/bus.rs:1786-1792`) falls back to:
  - `o.client`: on a LAN host, that is the host's own client part, applied to a guest's server-side check;
  - `o.last` / `o.last_side`: the cell any player opened last.

**Fix:**

- `hidden_slot`: off the server thread, use `crate::screens::chest_term_open()` (`src/screens.rs:246-249`).
- `on_open_side`: off the server thread, compare against `OPEN.client`'s side (`src/bus.rs:1608-1612`).
- `slot_rules` with no position: on the server thread, use `players[player]` when `context.player` is known, else
  refuse (return false); never `client` or `last`. Off the server thread, use only `client`.
- Remove the then-unused `Open::last` and `last_side` writes (`src/bus.rs:1667-1671`, `:1730-1734`).

**20 LOC.**

### P1-6: `LADDERS` is one set for both sides, keyed by `Pos` alone

- `LADDERS` (`src/misc_blocks.rs:86-109`) is written by the server (`src/bus.rs:809`, `src/lib.rs:590`) and by
  the client (`src/bus.rs:1908`, `:1986`).
- `is_ladder` runs on both sides (`src/devices.rs:568-572`).
- The server's answer is the union of all levels. A cable bus at the same coordinates in another level counts as a
  ladder there, so server-side `onClimbable` and fall distance disagree with the client's. In integrated
  singleplayer, both sides also write one set.

**Fix:**

- Two sets: `LADDERS_SERVER` and `LADDERS_CLIENT`. `note_cell(client: bool, …)` takes the side; the callers know
  theirs. `is_ladder` picks the set by `context.side()`.
- The client set is cleared on disconnect (P2-1).
- The server set's level key needs `IsLadderEvent` to carry a dimension; today its fields are `entity`, `pos`,
  `state` and `ladder`. That is decision **D2**.

**12 LOC.**

### P1-7: `quick_move` without an acting player picks any viewer

`storage::quick_move` (`src/storage.rs:1446-1453`) does
`None => s.viewers.iter().find(|(_, v)| is_term(v))`. With two players at one terminal, the pending move
(`PendingMove.player`) is settled against the other player's inventory slot, so items can be lost or duplicated.

I have not proven that the hook can run without an acting player; this finding is plausible, not confirmed.

**Fix:** with `None`, return `false` and let the game route the click. **3 LOC.**

### P1-8: the payload version never changes

- Every registrar uses `"1"`: `src/lib.rs:426`, `src/commands_menu.rs:36`, `src/addons/merequester/ui/mod.rs:784`.
- The payloads are hand-written text grammars that change between commits.
- The engine refuses a join on a version mismatch, but only if the version changes, so builds with different
  grammars currently join each other and misparse.

**Fix:**

- Add `pub(crate) const PROTOCOL: &str` to `src/lib.rs`, for example `"ae2-s6-1"`, and use it in all three
  registrars.
- Rule in its doc comment: bump it whenever any payload grammar, menu `extra` or `ModMenuOpen.data` layout
  changes.

**6 LOC.**

### P2-1: client statics survive a disconnect

The SDK has `client_player_logging_out`, which fires once per disconnect and not on a dimension change. It is not
implemented. These client caches carry over to the next server or world:

| Module | Statics | Anchors |
|---|---|---|
| `bus` | `DRAWN`, `EXTRA_SET`, `EXTRA_QUEUE`, `OPEN.client`, `AIM_OUT` | `src/bus.rs:1883`, `:1899-1900`, `:1612`, `:2358` |
| `screens` | `CLIENT`, `RETURNING` | `src/screens.rs:99`, `:103` |
| `craft_screens` | `CLIENT` | `src/craft_screens.rs:148` |
| `part_screens` | `CLIENT` | `src/part_screens.rs:47` |
| `encoder` | `VIEW` | `src/encoder.rs:746` |
| `access_term` | `CLIENT` | `src/access_term.rs:337` |
| `wireless` | `CLIENT_LOCK`, `QUEUED` | `src/wireless.rs:1388-1391` |
| `ct_transfer` | `CTRL` | `src/ct_transfer.rs:262` |
| `sky_chest` | `LIDS` | `src/sky_chest.rs:234`; today only reset by the server's `forget_all` |
| `anchor` | `SHOWN` | `src/anchor.rs:452` |
| `misc_blocks` | client `LADDERS` | P1-6 |
| ME Requester | `CLIENT_UI` | `src/addons/merequester/ui/mod.rs:483` |

Visible effects:

- stale lists or panels on the first open after joining;
- `ct_transfer::CTRL` stuck true, so the server never hears the next press;
- stale ladders and outlines at reused coordinates.

**Fix:** `pub(crate) fn client_forget()` in each module (2-4 lines each), and `fn client_player_logging_out` in
`src/lib.rs` calling them. **40 LOC.**

### P2-2: per-player server state left after logout

- `bus`:
  - `AIMS` (`src/bus.rs:2369`) is keyed by player, but its value `(Pos, which)` has **no dimension**, so a
    leftover aim can name the same coordinates in another level;
  - `LAST_OPEN` (`:1699`) and `OPEN.players` (`:1608`) are not cleared on logout.
- `encoder::AMOUNTS` (`src/encoder.rs:319`) is not cleared on logout.
- `ct_transfer::Pending.ctrl` (`src/ct_transfer.rs:29-50`): a player who logs out holding Ctrl keeps `true`. Their
  next "+" with Ctrl up crafts the missing items, as if Ctrl were held.

**Fix:**

- `bus::logged_out`, `encoder::logged_out` and `ct_transfer::logged_out` remove the player's entries.
- `AIMS` stores `(&'static str dim, Pos, usize)`, and its readers (`src/bus.rs:1139`, `:1468`, `:1481`) compare
  the dimension.
- Wire the three into `src/lib.rs:696-701`.

**20 LOC.**

### P2-3: ME Requester state is never reset

`STATES` (`src/addons/merequester/block/mod.rs:26`) and `SESSIONS` (`src/addons/merequester/ui/mod.rs:153`) have
no `forget_all`. `server_stopped` (`src/lib.rs:722-746`) resets every base module but not the addon, so a second
singleplayer world starts with the first world's sessions and entries.

**Fix:** `merequester::forget_all()` clears both, called from `server_stopped`. **8 LOC.**

Noted but out of scope: requester state is only removed by `on_destroyed_by_player` (`block/mod.rs:304-313`).
Explosions, pistons and `/setblock` keep its entry, its device node and its craft links. That is not a multiplayer
issue; it is recorded here for slice 2.

### P2-4: ME Requester session replace race

`open_menu` inserts the session with `window: None` before `open_mod_menu` (`ui/mod.rs:216-218`).
`menu_removed` deletes a session whose window `is_none_or(== closed window)` (`:310-314`). If a requester menu
replaces another requester menu, the old window's removal deletes the new session, and the new screen is dead.
Normal input can't reach this today; slice 2's terminal can.

**Fix:** keep the previous session's window while opening (`prev_window`); `menu_removed` removes only on an
exact window match, or `None` with no `prev_window`. **8 LOC.**

### P2-5: config values the client shows come from the client's own files

- `CONFIG` is one value per process (`src/config.rs:198`). A dedicated client loads its own files at join
  (`src/lib.rs:712-714`).
- Server rules the client displays:
  - battery capacities in tooltips and item bars (`src/powered.rs:45-50`, `src/lib.rs:1059-1066`);
  - `power_tr` in the network tool (`src/tool.rs:197`);
  - the requester count fallback (`src/addons/merequester/ui/mod.rs:747`);
  - `unsupportedDeveloperTools` in the creative tab (`src/lib.rs` `build_creative_mode_tab_contents`).

**Fix:**

- A clientbound `ae2:cfg` payload, sent once at login and after `/ae2 reloadconfig`, carrying the
  server-authoritative fields.
- The client keeps a `ServerRules` overlay, which `config()` callers on the client consult.

**40 LOC.**

### P2-6: server-thread layouts read the client's GUI size

`screens::screen` computes terminal rows with `with_client(...)` (`src/screens.rs:197-230`) on the server thread
too. On a LAN host, a guest's server-side layout uses the host's GUI height. Slot positions are cosmetic on the
server.

**Fix:** on the server thread, use a fixed row count (`term_rows` of the default 240 px). **6 LOC.**

---

## 3. Lanes (seam first, then parallel)

**Seam S0** (`src/screens.rs`, `src/lib.rs`; 8 LOC): make `on_server_thread` `pub(crate)` and add `PROTOCOL`
(P1-8's constant only). It lands first.

| Lane | Owned files | Findings | LOC |
|---|---|---|---|
| L1 | `src/bus.rs`, `src/misc_blocks.rs` | P0-1, P1-5 (bus half), P1-6, P2-2 (bus half), P2-1 (bus `client_forget`) | 55 |
| L2 | `src/devices.rs`, `src/storage.rs` | P1-5 (`hidden_slot`), P1-7, P1-1 (`storage::opened` call) | 10 |
| L3 | `src/autocraft.rs` | P1-1 (`opened`, `logged_out`) | 15 |
| L4 | `src/addons/merequester/ui/mod.rs`, `src/addons/merequester/block/mod.rs`, `src/addons/merequester/mod.rs` | P1-2, P1-3, P2-3, P2-4, requester `client_forget`, `PROTOCOL` use | 32 |
| L5 | `src/screens.rs`, `src/craft_screens.rs`, `src/part_screens.rs`, `src/encoder.rs` | P2-1 `client_forget` ×4, P2-2 `encoder::logged_out`, P2-6 | 25 |
| L6 | `src/access_term.rs`, `src/wireless.rs`, `src/ct_transfer.rs`, `src/sky_chest.rs`, `src/anchor.rs` | P2-1 `client_forget` ×5, P2-2 `ct_transfer::logged_out` | 20 |
| L7 | `src/config.rs`, `src/powered.rs`, `src/tool.rs` | P2-5 | 40 |
| L8 (fan-in) | `src/lib.rs`, `src/parts.rs`, `src/commands_menu.rs` | P1-4; logout, `server_stopped` and `client_player_logging_out` wiring; `PROTOCOL` use | 25 |
| L9 | `tests/lib/kit.sh`, `tests/mp/*.sh` (new) | test plan §4 (shell, not Rust) | — |

L1 through L7 are disjoint and run in parallel after S0. L8 lands last: it only adds calls to functions L1 through
L7 add. L9 can start with S0.

---

## 4. Local dedicated-server test plan

**Rule:** everything runs on this machine, on the loopback interface. Each process gets a fresh `sunrise-ctl`
socket. Never point a client or `sunrise-ctl` at a server this run did not start. The existing kit already refuses
an existing socket (`tests/lib/README.md`).

### 4.1 Harness (lane L9)

Extend `tests/lib/kit.sh` with `kit_dedicated`:

1. Start a local dedicated server on `127.0.0.1` with a fresh world under `target/ingame/server/`, `online-mode`
   off, and its own socket `SOCK_S`.
2. Start two clients, `A` and `B`, each with its own game dir (`target/ingame/client-a`, `client-b`), its own
   offline username and its own socket (`SOCK_A`, `SOCK_B`). Both join `127.0.0.1`.
3. `ca`, `cb` and `cs` are `c` bound to each socket. `cmd` goes to the server socket. `face` and `hand` take a
   client argument.
4. Evidence: `docs/evidence/mp-<commit>.log`, with each client's screenshots beside it.
5. Teardown stops all three processes and deletes the sockets.

Decision **D1** covers the exact dedicated-server launch command of the pinned Sunrise Dev (814d486).

### 4.2 Scenarios

| # | Setup | Steps | Pass criterion | Covers |
|---|---|---|---|---|
| T1 | Controller, drive with cell, terminal | A and B open the same terminal; A inserts 64 cobblestone; B extracts 32 | Both lists show 32 within 2 s; B's inventory has 32; no ghost | viewers, streaming |
| T2 | Cable bus with an interface on side N | A looks at the bus (outline). Server: `setblock`/part swap to a storage bus. A right-clicks with a block in hand | A's screen is the storage bus's, and no ghost block is placed | P0-1 |
| T3 | Same bus | A opens the part screen; shift-click a cell from inventory | No item flicker in hidden slots (screenshot diff before/after) | P1-5 |
| T4 | ME chest with cell | A opens the chest top (terminal mode); shift-click a storage cell | The cell goes into the network, not the hidden cell slot; no flicker | P1-5 |
| T5 | Crafting CPU idle, encoding terminal | A opens the CPU and the encoding terminal, closes them, quits; relaunch client A; rejoin; reopen both | Both screens show data on the first frame | P1-1 |
| T6 | ME Requester online | A opens it; teleport A 20 blocks away (`/tp`) | The menu closes; a `toggle` sent after the tp changes nothing (server state is the same) | P1-2 |
| T7 | Same | A and B open it; A toggles slot 0, B submits amount 64 on slot 1 | Both screens show both changes; server NBT agrees | sync_viewers |
| T8 | Same | A sends 200 `toggle 0` payloads in one tick (debug command or kit helper) | ≤ `BUTTONS_PER_SECOND` applied; B receives ≤ that many syncs | P1-3 |
| T9 | 200 import buses asleep | A and B sweep the crosshair over cable buses for 10 s; `/ae2 tickmonitor` | AE2's tick time does not rise with the sweep (compare with no sweep) | P1-4 |
| T10 | Cable bus with an anchor at (x,y,z) in the Nether; a plain bus at the same (x,y,z) in the overworld | A stands against the overworld bus and jumps | No climbing on either side; no "moved wrongly" in the server log | P1-6 |
| T11 | Two crafting jobs | A and B confirm a plan for the single CPU in the same tick | One starts; the other shows "CPU busy" and keeps its plan (Retry works) | crafting concurrency |
| T12 | A holds Ctrl in the crafting terminal | A disconnects with Ctrl held; rejoins; clicks JEI "+" without Ctrl | Items go into the grid; no craft is started | P2-2 |
| T13 | A at server X (the test server) | A disconnects; joins a second fresh local dedicated server; opens a terminal | No stale items, outline or ladder from the first server | P2-1 |
| T14 | Build mismatch | Client built with `PROTOCOL` "x", server with "y" | Join refused with a payload-version message | P1-8 |
| T15 | Server config `wirelessTerminalBattery` changed | A hovers a wireless terminal | The tooltip capacity equals the server's value | P2-5 |
| T16 | Every serverbound channel | Send each channel 1 KiB of random bytes from A | No handler panics (`grep` the server log for "disabled"); A stays connected | payload robustness |

Each scenario logs `check`/`same` lines. A T-number fails the run if any check fails.

---

## 5. Open decisions (owner)

1. **D1: how the harness launches a dedicated server.**
   - Recommended: use the pinned Sunrise Dev's own dedicated-server entry point, launched by `cargo sunrise-mod run`
     or a sibling subcommand. Its exact flag must be confirmed against 814d486 before lane L9 starts.
   - Alternative: the integrated host plus one LAN guest. This would not catch P0-1, because the host shares its
     process with the server, so it can't stand in for the dedicated run.
2. **D2: `LADDERS` per level on the server.**
   - Recommended: file a Sunrise API request to add `dimension` to `IsLadderEvent`, and ship P1-6's side split now.
   - Alternative: encode "climbable" as a cable-bus block state property. This costs block states, which S2 just
     cut.
3. **D3: P2-5 config sync.**
   - Recommended: ship it in S6 (40 LOC).
   - Alternative: defer it to a polish slice. Only display values are affected.
