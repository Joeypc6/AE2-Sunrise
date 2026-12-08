# Final Multiplayer Stage: specification (`mp-spec`)

Scope: AE2 base, ME Requester (slices 1–2), ExtendedAE (slices 1–3e) and AdvancedAE (slices 1–5) running on a
dedicated Sunrise server with one or two remote clients, and on a LAN host. Pinned engine: Sunrise Dev `814d486`.

Sources read for this spec: `int/eae3d` (`cd943f4`, checked out), `int/aae4` (`4dd690b2`) and `int/aae5`
(`28669ff9`, which contains `int/aae4`), `main` (`668be8e`), and the engine at `814d486`. Anchors are
`path:line` on `int/eae3d` unless written `int/aae5:path:line`. Engine anchors are `engine:path` at `814d486`.

Severity: **P0** blocks the stage. **P1** is a multiplayer bug or an unverified invariant that can break
multiplayer. **P2** is stale state or a leak that bounded play does not show.

---

## 0. Target state before step 1

The stage runs on one combined build. It does not exist yet.

- `int/eae3d` and `int/aae5` branch from different `main` commits (`53e67fd` and `55d45b9`). Neither contains
  `main`'s head `668be8e`.
- `git merge-tree int/eae3d int/aae5` reports content conflicts in 25 paths:
  - the 17 `data/ae2/tags/block/cable_connects_*.json` files and `data/minecraft/tags/block/mineable/pickaxe.json`
  - `docs/addon-api.md`
  - `src/api/hosts.rs`, `src/api/menu.rs`, `src/api/mod.rs`
  - `src/autocraft.rs`, `src/craft_screens.rs`, `src/devices.rs`, `src/net.rs`, `src/powered.rs`, `src/wireless.rs`,
    `src/world.rs`
- `int/eae3d` lacks `main`'s `41926b1` (eae3b-review). That commit wires `inscriber::client_forget()` into
  `extendedae::client_forget`, which is a multiplayer cleanup fix (see P2-1).

**Target:** `int/mp-base` = `main` + `int/eae3d` + `int/aae5`, with conflicts resolved. Then the `mp-seam` commit
(§3) goes on top. Every `mp-*` lane branches from `int/mp-base` after the seam. Decision D1 covers who does the merge.

---

## 1. Multiplayer audit

### 1.1 What already holds (checked; no change needed)

These are recorded so that fix lanes do not re-audit them.

| Area | Evidence |
|---|---|
| A C2S sender is the connection's player, never one named in the bytes | Core `FromClient` reads `cx.player()` (`src/lib.rs:126-150`). So do ME Requester's `FromClient` (`src/addons/merequester/ui/mod.rs:365-372`) and AAE's hotkeys (`int/aae5:src/addons/advanced_ae/armor/hotkeys.rs:83-97`). |
| S2C goes to one player | `util::send_to_player(host, uuid, ..)` (`src/util.rs:149`). Addon senders also take a uuid (`merequester/ui/mod.rs:159-163`, viewers filtered by `(dimension,pos)` at `:173-187`). No mod code sends menu data to every player. The only online-player loops are `advancements.rs:90`, `spatial.rs:432`, `commands.rs:186` and `dev_tools.rs:947`, which handle world and admin events. |
| C2S checks reach, dimension and rate | Core terminals use `storage::viewer_for_button` (`src/storage.rs:1080-1095`): same dimension, 8-block reach, and wireless sessions through `wireless::session_ok`. `storage::rate_ok` keeps a separate bucket per player (`src/storage.rs:1115`). ME Requester checks payload size and rate (`ui/mod.rs:212`); `menu_still_valid` checks 8-block reach (`:357-362`). AAE hotkeys cap the queue at 8 per player, run 4 per tick and check reach on the server (`hotkeys.rs:20-23`). Engine-native `MenuButtonEvent`s (caner, cutter, reaction, armor) are bound by the engine to the clicking player's open menu. |
| Menu sessions are keyed by player and end when the menu closes | ME Requester `SESSIONS` (`merequester/ui/mod.rs:152`) and `TERM_SESSIONS` (`ui/terminal.rs:89`), EAE modifier (`extendedae/modifier/menu.rs:31`), AAE encoder and armor (`int/aae5:…/encoder/mod.rs:157`, `…/armor/menu.rs:239`), and core `bus` `OPEN.players` (`src/bus.rs:1851-1857`). Per engine docs, a leaving player's menu closes before `player_logged_out`, so each open gets its close (`engine:crates/sunrise-gameplay/src/game/native_hooks/base_server.rs`, `native_player_container_close` doc). |
| Server and client code are told apart without a client | `screens::on_server_thread()` (`src/screens.rs:188-196`) is set in `level_tick_post` and `level_load` (`src/lib.rs:515`, `:586`). A pure client never sets it, so a remote client takes the client branches (`bus.rs:2038`, `:2053`, `devices.rs:1303`). |
| Dedicated server does not call client-only APIs | `register_menu_screen` is accepted for a `side = "both"` package (`sunrise-mod.toml:7`; `engine:crates/sunrise-mod-vocab/src/parts/menus.rs:156`), and the factory runs only on a client. GeckoLib armor layers register only through `RegisterEntityLayersEvent` (`int/aae5:…/armor/render.rs:52-66`), which dedicated and integrated server roles never fire (`engine:…/hooks/register_layer_definitions.rs:15`). They are also behind `cfg(feature = "geckolib")`. Key mappings are polled only in `PlayerHooks::client_tick` (`hotkeys.rs:64-77`). The engine runs its own native-mod dedicated starts the same way (`engine:crates/cargo-sunrise-mod/tests/m2m_mod_events.rs`). |
| Per-entity armor tables separate the two sides | `STANCES` and `WORN` use the key `(server_side, entity_id)` (`int/aae5:…/armor/effects.rs:263`, `…/armor/wire.rs:318`), so a LAN host's server and client halves never share an entry. Entity ids come from one server-wide counter (`engine:…/server_side/lan_entities.rs` `commit_next_entity_id`), so dimensions do not collide. |
| Client caches are cleared on disconnect | `client_player_logging_out` (`src/lib.rs:754-768`) runs every core `client_forget` and `addons::client_forget`. `server_stopped` (`:776-804`) runs every `forget_all`. |

### 1.2 Findings

#### P0-1: no combined build to test
See §0. Every scenario in §2 needs `int/mp-base`. Owner: `mp-base`.

#### P0-2: no multiplayer harness, and the kit's evidence default is inside the repo
`tests/lib/kit.sh:55-70` (`kit_launch`) can start only a single-player world. `EVIDENCE` defaults to
`docs/evidence` (`tests/lib/kit.sh:12`). Multiplayer runs must never commit screenshots or logs, so the
multiplayer kit has to require an `EVIDENCE` directory outside the checkout. §2 gives the design. Owner: `mp-harness`.

#### P1-1: payload protocol id not bumped across slices with new grammars
`PROTOCOL = "ae2-eae2-1"` (`src/lib.rs:115`, identical at `int/aae5:src/lib.rs:114` and on `main`). The comment at
`:114` says to bump it whenever a payload grammar, menu `extra` or `ModMenuOpen.data` changes. EAE 3b–3e and AAE
4–5 add channels and change grammars (AAE `NET_RC` tank payload and `NET_ARMOR`; EAE wireless, caner and cutter
`SENT` payloads). As things stand, a client built from one integration branch can join a server built from the
other. Every registrar would still match, and mismatched bytes would be decoded as if they were valid.
**Fix (seam):** bump to a new id when the combined build is made (proposed `ae2-mp-1`).

#### P1-2: addons never hear `player_logged_out`, so state not tied to a menu outlives the player
`player_logged_out` (`src/lib.rs:730-739`; `int/aae5:src/lib.rs:764`) calls only core modules. `src/addons/mod.rs`
has `forget_all` and `client_forget` but no `logged_out`. State that does not end with a menu close stays until the
server stops:

| Entry | Effect on a long-running dedicated server |
|---|---|
| `int/aae5:…/armor/effects.rs:263` `STANCES`, `…/wire.rs:318` `WORN`, `effects.rs:292` `OWED`, `effects.rs:294` `EXTINGUISH`, keyed by entity id | A rejoin gets a new entity id, so each login adds entries that are never freed. If a hit lands in the same tick as a disconnect, the `OWED` charge stays on the old id and is never billed. |
| `…/armor/menu.rs:241` `LAST_SELECTED` (by uuid) | Kept for the whole process. Harmless, but unbounded. |
| `…/armor/hotkeys.rs:25` `INBOX` (by uuid) | Actions queued in the disconnect tick run at the player's next login, for example a card toggle that replays after rejoin. |
| `extendedae/{caner,cutter,wireless}/menu.rs:12-14`, `advanced_ae/reaction/menu.rs:14` `SENT` | Removed at the player's next tick with no menu open, so this heals itself. Listed for completeness. |

**Fix:** the seam adds `addons::logged_out(player)` and calls it from `player_logged_out`. Each addon then clears
its own per-player state. Armor needs a `uuid → entity id` record, written in `server_tick`
(`effects.rs:439`), so that logout can drop the `(true, id)` rows and the `OWED` and `EXTINGUISH` entries.

#### P1-3 (unverified invariant): the server host for a C2S payload is the sender's dimension
Core C2S paths compare the session's dimension with `host.dimension()` and drop the action when they differ
(`src/storage.rs:1082`). Some also write under `host.dimension()` (`src/parts.rs:2800`). The engine's payload
context returns the server host (`engine:crates/sunrise-gameplay-common/src/game/modding/payload_transport.rs`
`MainContext::server_host`), but its docs do not say which level is swapped in. No single-player or multiplayer
test has ever put a player outside the Overworld while using a terminal. If the swapped-in level is not the
sender's, every core terminal, part and crafting action from a Nether player is silently dropped.
**Settle first** with MP-6 in §2. If it fails, the problem is at the engine boundary. Report it to the owner (D3)
rather than adding a workaround in the mod.

#### P2-1: client UI statics that `client_forget` does not reset
These survive a disconnect and the next join, so a screen reopens on the old page, text or scroll position:

- EAE `PAGE` statics:
  - `extendedae/interface/screen.rs:32`
  - `oversize/screen.rs:34`
  - `assembler/screen.rs:23`
  - `inscriber/screen.rs:33`
- Other EAE screen state:
  - `threshold/emitter_screen.rs:101` `ENTRY`
  - `storage_bus/text.rs:164` `EDITOR`
  - `export_bus/text_screen.rs:77-78` `INPUT` and `OPEN`
  - `export_bus/grid_screen.rs:173` `PRESSED`
- AAE encoder screen: `int/aae5:…/encoder/screen.rs:39,41` `SCROLL` and `LOCKED`
- Render cache: `extendedae/inscriber/render.rs:68` `PRESSES` is cleared only by `forget_all` (`inscriber/mod.rs:57-60`),
  which a remote client never runs. `main`'s `41926b1` fixes this; it must survive the merge.

#### P2-2: core `bus::DRAWN` is keyed by position only
`src/bus.rs:2135` (`HashMap<Pos, Drawn>`) is filled for each cable bus drawn on the client. When the client
changes dimension, entries stay. Two problems follow:

- `is_drawn_cell` (`:2570`) cancels the vanilla outline at the same coordinates in the new dimension.
- The map grows for the whole session.

`aimed_boxes` (`:2575-2583`) already removes an entry whose block is not a cell, but only for the block being aimed
at. **Fix:** key the map by `(dimension, pos)`, or clear it when the client's level changes.

#### P2-3: matrix shift-click queue has no dimension
`src/matrix.rs:167` `shifts: Vec<(u128, Pos, Pos, usize)>` is drained at the player's next tick under
`host.dimension()` (`:298-321`). Each entry is re-checked against an active matrix, so the only failure is a
one-tick window across a portal. Fold the fix into `mp-fix-core`.

#### Heuristic scan for shared server/client statics (for `mp-fix-core` to finish)
I listed the module statics reachable from both a `ServerHost` function and a `ClientHost` function in the same
file, with one level of helper calls. This found 19 candidates: 14 in core or EAE and 5 in AAE armor.

- Checked by hand and found to be false positives (helper names colliding): `ct_transfer::CTRL`,
  `knife::SESSIONS`, `submenu::SERVER`, `tool::VIEW`, `encoder::VIEW`, `priority::CLIENT`,
  `autocraft::STATE`, and all 5 armor statics (keyed by side, as above).
- Not yet checked: `access_term::CLIENT` (`src/access_term.rs:396`), `bus::ITEM_SHAPES` (`:748`, which already
  has a client flag), `bus::RESYNC` (`:1823`), and `handtools::{CUBES,NEEDLE,INBOX}` (`:634`, `:767`, `:865`).

Each of these must be confirmed as server-only or client-only, or split.

---

## 2. Dedicated server and client join verification (`mp-ingame`)

### 2.1 How Sunrise `814d486` runs it

- A native mod's game is built and started by `cargo sunrise-mod run --resources R -- <game args>`. The tool prints
  `Starting <exe> with …`, and the staged app sits in `target/sunrise-mod/run/app`. The engine's own tests run a
  dedicated server this way (`engine:crates/cargo-sunrise-mod/tests/m2m_mod_events.rs`,
  `dependency_identity.rs`): they stage once with `-- --dedicated --initSettings`, copy `run/app`, then start
  `<app>/<exe> --game-dir G --resources R --dedicated --nogui --port N` with `LD_LIBRARY_PATH=<app>`.
- The dedicated server reads vanilla `server.properties`, `eula.txt` and `ops.json` in its folder
  (`engine:docs/server.md` §1). Its console reads stdin.
- A client joins with `--server HOST:PORT --name NAME` (offline mode), and `--control --control-socket S` lets
  `sunrise-ctl` drive it (`connect`, `disconnect`, `wait-ready`, `command`, `menu`, `screenshot`).
  `--player-dir` and separate `--game-dir`s let two clients run side by side.

### 2.2 Harness: `tests/mp.sh` with `tests/lib/mp.sh`

The harness extends the existing kit. It reuses `tests/lib/kit.sh` and `tests/lib/me.sh` unchanged, because every kit
function reads `$SOCK` when it is called.

```sh
EVIDENCE=<dir outside the checkout> tests/mp.sh            # every tests/multiplayer/*.sh
EVIDENCE=<dir> tests/mp.sh tests/multiplayer/10-core.sh     # one suite
MP_CLIENTS=1 EVIDENCE=<dir> tests/mp.sh                     # dedicated server and one client only
```

`tests/lib/mp.sh` provides these functions:

1. `mp_require_evidence`: exits with status 2 unless `EVIDENCE` is set and resolves outside `$KIT_ROOT`. Multiplayer
   evidence is never committed.
2. `mp_stage`:
   - Runs `cargo sunrise-mod run --resources "$RESOURCES" -- --dedicated --initSettings` with
     `target/sunrise-mod/run/game/eula.txt` holding `eula=true`.
   - Parses `Starting <exe>`, copies `target/sunrise-mod/run/app` to `target/mp/app`, and records `MP_EXE`.
   - The server and every client run from this one copy, so all sides share one build and one `PROTOCOL`.
3. `mp_server_start`:
   - Builds a fresh `target/mp/server/` containing `eula.txt` and `ops.json`. The ops are `mp1` and `mp2`, each with
     its offline UUID, `UUID.nameUUIDFromBytes("OfflinePlayer:<name>")`, computed in Python.
   - Writes `server.properties` with:
     - `online-mode=false`, `server-ip=127.0.0.1`, `server-port=$MP_PORT` (a free port picked by Python)
     - `spawn-protection=0`, `gamemode=creative`, `difficulty=peaceful`
     - `level-type=minecraft:flat`, `generate-structures=false`
     - `view-distance=4`, `simulation-distance=4`
   - Starts `setsid "$MP_EXE" --game-dir target/mp/server --resources "$RESOURCES" --dedicated --nogui --port
     $MP_PORT` in the folder, with `LD_LIBRARY_PATH`, `SUNRISE_HOME` and `SUNRISE_NO_AUDIO=1` set. Stdin is the FIFO
     `target/mp/server.in` and stdout goes to `target/mp/server.log`.
   - Waits until the log shows the vanilla `Done (` line, checking about 120 times, 2 seconds apart, the same bounded
     wait `kit_launch` uses.
4. `mp_console LINE`: writes LINE to the FIFO. Used for `save-all`, `stop` and `gamerule`.
5. `mp_client_start N`:
   - Starts `"$MP_EXE" --resources "$RESOURCES" --control --offscreen` with these flags (`--control` without
     `--offscreen` when `SHOW_WINDOW=1`):
     - `--control-socket "$XDG_RUNTIME_DIR/ae2-mp-$$-$N.sock"`
     - `--game-dir target/mp/client$N`
     - `--name mp$N`
     - `--server 127.0.0.1:$MP_PORT`
   - Then runs `wait-ready`. The socket path goes in `SOCK_N`.
   - It refuses a socket that already exists, the same rule the kit applies.
6. `as N`: sets `SOCK=$SOCK_N`. After that, `cmd`, `say`, `face`, `hand`, `pad`, `me_*`, `check` and `eventually`
   act as player N.
7. `mp_client_quit N` closes the client with `c disconnect` and then `quit`. `mp_client_rejoin N` starts it again on
   the same game dir.
8. `mp_shutdown` is the trap. It quits each client, sends `stop` to the console, waits up to 60 s, then kills the
   process groups and removes the sockets and the FIFO.
9. `kit_finish` reports totals. Also fail on any `panicked` in `server.log` or a client log, and on any
   `a mod's payload handler failed` line (`engine:…/payload_transport.rs`), because that line means a client was
   disconnected for a bad payload.

Evidence goes to `$EVIDENCE/mp-<suites>-<commit>.log`, with screenshots beside it named `<stem>-p<N>-<name>.png`.
`shot` is called after `as N`.

**Step 1 of the harness lane** (a narrow probe that has to pass before any scenario is written): MP-0 and MP-6
below.

### 2.3 Scenarios (`tests/multiplayer/NN-*.sh`; each suite builds in its own pad)

Unless noted, `P1` and `P2` are clients `mp1` and `mp2` on one dedicated server. Assertions use the kit's
`check`, `eventually` and `me_*` helpers, run through `as N`.

| # | Suite | Steps and assertions |
|---|---|---|
| MP-0 | `00-boot.sh` | The server log names mod `ae2` and has no panic. P1 and P2 both get through `wait-ready`. P1 `say "list"` names both players. `mp_console "ae2 version"` (or `/ae2debug` through P1) answers. |
| MP-1 | `10-core.sh` | P1 runs `me_network` and the drive comes `me_online`. P1 `me_insert minecraft:iron_ingot 32`. P2 sees `me_count minecraft:iron_ingot` = 32. P1 and P2 open the same interface at once (`me_open_iface` from `tests/lib/me.sh` under each `as N`, then `c menu` on each). P1 sets config slot 0. P2's `menu` shows the same slot within 20 ticks. P2 closes, then P1 closes. Both clients log no errors. |
| MP-2 | `11-core-isolation.sh` | P1 opens a terminal and P2 opens the drive. P2 walks 12 blocks away (`c tp`), and P2's menu closes (`c screen` reports no menu) while P1's stays open. P1's terminal still accepts an insert. |
| MP-3 | `12-autocraft.sh` | A crafting CPU, a pattern provider with a pattern and a molecular assembler, as in the single-player ExtendedAE fixture. P1 starts the craft through the same route the ME Requester suite uses (requester slot set by `menu` click), and the output reaches storage. P2's view of the CPU (crafting status screen opened by P2) shows the job, then finishes clean. The ExtendedAE assembler matrix shows the same job count to both. |
| MP-4 | `20-merequester.sh` | P1 configures requester slot 0 (`minecraft:iron_ingot`, amount 64). P2 opens the requester terminal and sees the requester listed by name. P2 toggles slot 0 off, and P1's open requester screen shows it off within 20 ticks (`sync_viewers`). P2 out of reach closes only P2's screen. |
| MP-5 | `30-extendedae.sh` | An extended pattern provider is opened by P1 and P2 together. P1 inserts a pattern and P2's `menu` sees it. P2 uses the pattern access terminal's highlight, and only P2's client logs the highlight message. The wireless connector is linked with the setup kit by P1, and P2 reads it as linked. Extended wireless terminal: P1 holds it linked, opens it 20 blocks from the access point and inserts. Then P1 steps out of range and the terminal closes. |
| MP-6 | `40-dimensions.sh` | This settles P1-3. A pad and `me_network` are built in `minecraft:the_nether` (`execute in minecraft:the_nether run …`), and P1 is moved there by `execute in … run tp`. P1 opens the interface and sets a config slot. The slot change must reach the server (`me_iface_items` stocks the item). P2 stays in the Overworld and opens a network at the same x,y,z. Its config slot must not change. |
| MP-7 | `50-advanced_ae.sh` | AAE slices 1–4. P1 and P2 together open one Reaction Chamber, and the tank gauge payload (`NET_RC`) reaches both. A Quantum Computer multiblock is formed by P1. P2 opens its core screen and sees the formed size and storage. P1 starts a craft on the Quantum Computer CPU, and P2's crafting status shows it. When P1 breaks one structure block, both views go unformed. |
| MP-8 | `51-quantum-armor.sh` | AAE slice 5. P1 gets the full Quantum Armor set from `give`, with cards installed through the config menu, and charged. P1 runs `say "data get entity @s Inventory"` before and after 200 ticks of sprinting with a speed card. The armor's stored AE goes down on the server, and P1's client inventory shows the same value. P2 sees P1 (render check only with `SHOW_WINDOW=1` and GeckoLib; otherwise skip). P1 presses a hotkey (`c key` on the mapped key) to toggle a card, and the action bar text arrives at P1 only. |
| MP-9 | `60-reconnect.sh` | P1 opens a requester, a caner and the armor config, then disconnects mid-menu (`mp_client_quit 1`). The server log shows no panic, and P2 keeps working. P1 rejoins: the caner screen shows its tank on the first open (no stale `SENT` dedupe), EAE paged screens start at page 0 (P2-1), and armor cards keep their settings without a replayed hotkey action (P1-2). The server runs `save-all`, the whole server is restarted (`mp_shutdown`, `mp_server_start`, both clients rejoin), and all of the state above persists. |
| MP-10 | `70-mixed-geckolib.sh` | Optional, gated by D2. The server is built without the `geckolib` feature and a client with it, then the other way round. Joins succeed and armor works. Only the client with GeckoLib draws the 3D model. |

All scenarios also check, at the end of each suite, that `server.log` gained no `WARN`/`ERROR` line naming `ae2`,
`merequester`, `extendedae` or `advanced_ae` (the `kit_finish` grep, run on the server log).

---

## 3. Lane plan

The order is: `mp-base`, then `mp-seam`, then the fan-out (every lane in parallel), then `mp-ingame`, then
`mp-review`. Every lane branches from `int/mp-base` after the seam. Commits use `POLICY_BANNED_WORDS` and must pass
`tools/policy/policy_scan.py commits int/mp-base..HEAD`.

### `mp-base` (integrator, serial)
Merge `main` (`668be8e`), `int/eae3d` and `int/aae5` into `int/mp-base`, resolving the 25 conflicts listed in §0.
Then:

- confirm `41926b1`'s `inscriber::client_forget()` is still in `extendedae::client_forget`;
- run `cargo test` and `cargo sunrise-mod check`;
- run the three single-player suites (`tests/ingame.sh merequester extendedae advanced_ae`) with `EVIDENCE` outside
  the repo.

### `mp-seam` (one commit; owned: `src/lib.rs`, `src/addons/mod.rs`, the three addon `mod.rs` files)
- `src/lib.rs:115`: `PROTOCOL = "ae2-mp-1"` (P1-1).
- `src/addons/mod.rs`: `pub(crate) fn logged_out(player: u128)` calls `merequester::logged_out`,
  `extendedae::logged_out` and `advanced_ae::logged_out`. Each starts as an empty `pub(crate) fn logged_out(_: u128)
  {}` in that addon's `mod.rs`.
- `src/lib.rs:730-739`: append `addons::logged_out(event.player);`.
- `src/lib.rs`: `#[cfg(test)] mod mp_tests;` pointing to a new, empty `src/mp_tests/mod.rs`, so `mp-tests` owns that
  directory without touching other files.

### Fan-out (parallel, disjoint files)

| Lane | Owned files | Work |
|---|---|---|
| `mp-fix-aae` | `src/addons/advanced_ae/mod.rs` (body of `logged_out`), `armor/effects.rs`, `armor/wire.rs`, `armor/menu.rs`, `armor/hotkeys.rs`, `encoder/screen.rs`, `encoder/mod.rs` | P1-2: a `uuid → entity id` table written in `server_tick` (`effects.rs:439`). On logout, drop the `(true,id)` rows from `STANCES` and `WORN`, and drop the `OWED`, `EXTINGUISH`, `LAST_SELECTED` and `INBOX` entries for that player. P2-1: reset `SCROLL` and `LOCKED` from `advanced_ae::client_forget`. Unit tests for these go in the same files. |
| `mp-fix-eae` | `src/addons/extendedae/mod.rs` (body of `logged_out`, `client_forget`), `interface/screen.rs`, `oversize/screen.rs`, `assembler/screen.rs`, `inscriber/screen.rs`, `threshold/emitter_screen.rs`, `storage_bus/text.rs`, `export_bus/text_screen.rs`, `export_bus/grid_screen.rs`, `{caner,cutter,wireless}/menu.rs` | P2-1: one `client_forget` per screen module, wired into `extendedae::client_forget`. P1-2: `logged_out` drops the player's `SENT` rows. |
| `mp-fix-mr` | `src/addons/merequester/mod.rs` (body of `logged_out`), `ui/mod.rs`, `ui/terminal.rs` | `logged_out` drops the `SESSIONS` and `TERM_SESSIONS` rows as a second guard behind the engine's close-before-logout contract. Add a test that two players' sessions on one requester are independent. |
| `mp-fix-core` | `src/bus.rs`, `src/matrix.rs`, `src/access_term.rs`, `src/handtools.rs` | P2-2: key `DRAWN` by `(dimension,pos)`. `is_drawn_cell` and `aimed_*` take the client's dimension. P2-3: add the dimension to `shifts`. Finish the heuristic list (`access_term::CLIENT`, `bus::{ITEM_SHAPES,RESYNC}`, `handtools::{CUBES,NEEDLE,INBOX}`): confirm each is single-sided or split it. |
| `mp-tests` | `src/mp_tests/*.rs` (new) | Session isolation and C2S validation, without a game:<br>(1) two uuids' `storage::viewer_for_button` records do not cross; a mismatched dimension returns `None`; 8.01 blocks away returns `None`.<br>(2) `rate_ok` buckets are separate per player.<br>(3) ME Requester `handle_client_payload` from a player with no session changes nothing.<br>(4) AAE `decode_action` rejects payloads over 13 bytes and bad tails; the hotkey inbox caps at 8 per player.<br>(5) After `addons::logged_out(p)`, no per-player table holds `p` (driven through each addon's test accessors, which the fix lanes add).<br>(6) `PROTOCOL != "ae2-eae2-1"`. |
| `mp-harness` | `tests/mp.sh`, `tests/lib/mp.sh`, `tests/lib/README.md` (multiplayer section), `tests/multiplayer/00-boot.sh`, `tests/multiplayer/40-dimensions.sh` | §2.2, plus MP-0 and MP-6 as the first probe. Report the MP-6 result to the orchestrator right away: it decides P1-3 and D3. |

### `mp-ingame` (after the fan-out merges into `int/mp-base`; owned: `tests/multiplayer/10..70-*.sh`)
Write MP-1 to MP-9, and MP-10 if D2 is (a), on the harness. If needed, split this into one worker per suite file:
the files are independent and each uses its own pad.

### `mp-review`
Review the merged `int/mp-base` diff against this spec. Check that:

- each P-finding is closed or explicitly deferred;
- one MP run passes, with its evidence path and `RESULT` line reported (no evidence committed);
- `policy_scan` passes.

---

## 4. Open decisions (recommended option first)

- **D1: who builds `int/mp-base`?**
  - (a) An `mp-base` integrator lane merges `main`, `int/eae3d` and `int/aae5` now, and the multiplayer work starts
    from that merge.
  - (b) Merge `int/eae3d` and `int/aae5` into `main` the way earlier slices were (with their reviews), and then branch
    from `main`.

  Option (a) unblocks multiplayer sooner. Option (b) keeps one place where integration happens.
- **D2: GeckoLib on only one side.**
  - (a) Test both mixes in MP-10. The feature is optional and the payload grammar does not depend on it, so mixed
    installs should join, and that needs proving.
  - (b) Test only builds that match.
- **D3: if MP-6 fails** (the payload host is not the sender's dimension).
  - (a) Report it as a Sunrise engine issue with the MP-6 reproduction, and mark multiplayer as Overworld-only until
    the engine is fixed.
  - (b) Rewrite the core C2S paths to resolve the level from the session record instead of `host.dimension()`. This
    changes many call sites and reaches across the boundary the engine owns.
- **D4: new protocol id.**
  - (a) `ae2-mp-1`.
  - (b) Tie the id to the mod version string, so every release bumps it automatically.
