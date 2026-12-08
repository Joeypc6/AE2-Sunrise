# ExtendedAE — Slice 3d + 3e Spec (`eae3d`): Wireless, Tools, Terminals, Oversize Interface and Misc

This spec covers Slices 3d and 3e of the port of GlodBlock's **ExtendedAE** (`1.20.1-forge` @ `35d6c10`, version
`1.20-1.4.22-forge`, LGPL-3.0), the same upstream commit as Slices 1 to 3b. It adds the thirteen ids that
`PARITY.md` lists as "Slice 3d" and "Slice 3e":

- **3d Wireless & Tools:** `wireless_connect`, `wireless_hub`, `wireless_tool`, `wireless_advanced_tool`,
  `me_packing_tape`, `package`, `pattern_modifier`, `ex_crafting_terminal`, `wireless_ex_ct`, `wireless_ex_pat`.
- **3e Misc:** `oversize_interface`, `silicon_block` (and the `cutter/silicon` recipe that Slice 3b held back, F-19),
  `fishbig`.

Plan node `eae3d-spec`. Base: `int/eae3b` @ `53e67fd` (Slice 3b integrated, API 1.4). All `file:line` references are to
that commit. Upstream paths are under `src/main/java/com/glodblock/github/extendedae/` unless they start with
`assets/` (under `src/main/resources/`). Upstream facts were read from a shallow clone at `35d6c10` that was deleted
before this commit.

## 0. Scope and verdict

All thirteen ids stay in 3d/3e. None is engine-blocked. Four need a core seam; the rest are self-contained addon code:

| Id(s) | Upstream builds it as | Port | Core seam |
|---|---|---|---|
| `wireless_connect`, `wireless_hub` | `AENetworkBlockEntity`, `DENSE_CAPACITY` node exposed on all six sides, `GridHelper.createConnection` to the paired node | **Self-contained addon block entities** reporting a dense **external node** (`report_external_node`), plus a new **grid link** seam | `net.rs` rebuild connects two reported positions (§3.1, `api::device::report_grid_link`) |
| `wireless_tool`, `wireless_advanced_tool` | plain `Item`s writing `freq` / `bind` / `connections` NBT | Self-contained items | none |
| `me_packing_tape`, `package` | `Item` that serializes a whitelisted block entity or cable-bus part into a `package` item and places it back | Self-contained items (blocks through `mod_api`) | a **pack/unpack part** seam for cable-bus parts (§3.4) |
| `pattern_modifier` | `ItemMenuHost` with 35 item-owned slots; decodes and re-encodes patterns | Self-contained item menu | a **pattern read/encode** seam (§3.3) |
| `ex_crafting_terminal` | `AbstractTerminalPart` (ME storage terminal) + 4 crafting modes (crafting, stonecutting, smithing, anvil) | **Core host variant** `HostKind::CraftingTerminal` + an addon `TerminalModes` extension | §3.2 (rebases of ~20 raw `"ae2:crafting_terminal"` sites) |
| `wireless_ex_ct`, `wireless_ex_pat` | `WirelessTerminalItem` subclasses (AE2's, **not** AE2WTLib) | **Wireless item-host variants** over `src/wireless.rs` | §3.5 (`register_item_host`), `eae2.md` D-4 |
| `oversize_interface` | `TileExInterface` subclass whose config/storage inventories multiply AE2's slot capacity ×16 | **Core host variant** (`HostKind::Interface { slots: 36 }` + `with_stack_multiplier(16)`) | §3.6: item storage above 99 cannot live in game container slots |
| `silicon_block`, `fishbig` | plain blocks | Content only | none |

### 0.1 The two questions the brief asked to settle (with evidence)

- **AE2WTLib is not needed.** `wireless_ex_ct` is always `new ItemWirelessExCT()` (`common/EPPItemAndBlock.java:195`),
  a subclass of AE2's own `appeng.items.tools.powered.WirelessTerminalItem`
  (`common/items/tools/ItemWirelessExCT.java:4`). `wireless_ex_pat` is `ItemWirelessExPAT extends WirelessTerminalItem`
  unless `ModList.isLoaded("ae2wtlib")`, which swaps in the `xmod/wt/ItemUWirelessExPAT` universal-terminal variant
  (`EPPItemAndBlock.java:196-206`; `xmod/wt/WTCommonLoad.java` registers it with `WUTHandler` and adds the quantum
  bridge card). Sunrise has no ae2wtlib, so upstream's own no-wtlib path is the faithful port. What *is* missing is a
  wireless item-host seam: Sunrise's item menus are a closed `Kind` enum (`src/wireless.rs:64-159`,
  `Kind::of_item` `:74-84`, `open_as` `:634-714` opening `storage::opened_remote(.., "ae2:crafting_terminal")` at
  `:702`), and `powered.rs:13-35` lists AE2's two terminals by raw id. **Not engine-blocked; core seam §3.5.**
- **`oversize_interface` needs a capacity seam, and more than a multiplier.** Upstream replaces both interface
  inventories with `OversizeConfigInv` (`common/inventory/OversizeConfigInv.java:15-36`): every registered key type's
  slot capacity is multiplied by `EPPConfig.getOversizeMultiplier` (default **16**, range 2..=4096,
  `config/EPPConfig.java:48-50`), and an item slot holds `min(maxStackSize × 16, capacity)`, i.e. **1,024** of a
  64-stack item and **64,000 mB** (16 × AE2's 4 buckets) of a fluid. Sunrise keeps an interface's stored items in the
  block entity's game container (`fields.items`, `src/parts.rs:1312-1356`, target capped by `max_stack` at `:1342`)
  and its fluids in mod tanks capped by `iface_fluids::TANK_MB = 4000` (`src/iface_fluids.rs:17-19`). The pinned SDK
  caps a container slot at **1..=99** (`sunrise-mod-vocab/src/host/items.rs:135`, `:457` `container_set_stack_limit`
  "in 1..=99"). So the ×16 item slots cannot be game slots at all: the interface needs an NBT-backed generic storage
  for a variant with a multiplier (§3.6). A degraded "cap at 99" would be a silent fallback and is rejected.

## 1. Verified upstream facts

Read at `35d6c10`: `common/me/wireless/{WirelessConnect,WirelessNode,WirelessStatus,WirelessFail}.java`,
`common/me/FreqGenerator.java`, `common/tileentities/{TileWirelessConnector,TileWirelessHub,TileOversizeInterface}.java`,
`common/blocks/{BlockWirelessConnector,BlockWirelessHub,BlockOversizeInterface,BlockFishbig}.java`,
`common/items/{ItemWirelessConnectTool,ItemWirelessAdvancedConnectTool,ItemMEPackingTape,ItemPackedDevice,
ItemPatternModifier}.java`, `common/items/tools/{ItemWirelessExCT,ItemWirelessExPAT}.java`,
`common/me/itemhost/{HostWirelessExCT,HostWirelessExPAT}.java`, `common/parts/PartExCraftingTerminal.java`,
`common/inventory/{PatternModifierInventory,OversizeConfigInv}.java`, `container/{ContainerWirelessConnector,
ContainerWirelessHub,ContainerPatternModifier,ContainerExCraftingTerminal,ContainerWirelessExCT,ContainerWirelessExPAT,
ContainerExInterface}.java`, `client/gui/{GuiWirelessConnector,GuiWirelessHub,GuiPatternModifier,
GuiExCraftingTerminal}.java`, `util/{WirelessHelpers,EPPTags}.java`, `mixins/MixinAEBasePart.java`,
`config/EPPConfig.java`, `common/{EPPItemAndBlock,EAERegistryHandler}.java`, `datagen/{EPPRecipeProvider,
EPPBlockTagProvider,EPPItemTagsProvider}.java`, `assets/ae2/screens/*.json`, `assets/expatternprovider/**`.

### 1.1 Wireless connector and hub

| | `wireless_connect` | `wireless_hub` |
|---|---|---|
| Node | `AENetworkBlockEntity`, `GridFlags.DENSE_CAPACITY` (32 channels, carries them through), exposed on all 6 sides, cable type `DENSE_SMART`, no channel needed | same |
| Links | 1 (`freq` long) | `MAX_PORT = 8` ports (`freq0`..`freq7`), each a `WirelessConnect` over the same node |
| Cards | 4 slots, `ae2:energy_card` ×4 (`EAERegistryHandler.java:223`) | same (`:224`) |
| Idle power (AE/t) | connected: `max(1, d·ln d·(1 − 0.1·cards)) × mult`, `d = max(distance, e)`; not connected: `mult` (`TileWirelessConnector.java:44-54`) | sum of the connected ports' terms, or `mult` if none (`TileWirelessHub.java:69-84`) |
| NBT | `freq` (long), `upgrades`, `color` (AEColor name) | `freq0..7`, `upgrades`, `color` |
| Blockstate | `connected` bool, `color` 0..=16 (16 = transparent); multipart model per colour (`wireless_connect_<colour>`, `_off`, `_fluix`) | same, `wireless_hub_<colour>` |
| Colour | `recolourBlock` (applicator): sets the node's grid colour | same |
| Menu | `wireless_connector` (`UpgradeableMenu`): `@GuiSync` power use (double), used/max channels, other side (`BlockPos.asLong`), status | `wireless_hub`: power use, used/max channels, 8 × (pos, status); action `disconnect <port>` (`killPort`) |
| Screen | 176×251 `guis/wireless_connector.png`; status line, power `%.2f`, channels `used/max`, a 3D `WorldDisplay` of the remote block (129×63 at (24,76)), highlight button | 176×251 `guis/wireless_hub.png`; power, channels; 8 port cells (cols x 37/120, y 44 + 28·row), each with highlight and disconnect buttons |

**Pairing rule** (`WirelessConnect.updateStatus`, `:50-119`). Each end registers in a per-level locator under `±freq`:
the first end to claim takes `-f` if free else `+f`, the other end takes the opposite sign. A link is up when both
ends are registered, not destroyed, **in the same level**, and at distance `≤ wirelessMaxRange` (default **1000.0**,
`EPPConfig.java:17-19`). Then a `GridConnection` joins the two nodes (one per pair; re-created only when the nodes
changed). Otherwise `shutdown = true` and any connection is destroyed. Status recomputed on node state change,
`onReady`, neighbour change and `setFrequency`.

**Status** (`ContainerWirelessConnector.broadcastChanges`): `UNCONNECTED` (freq 0), `REMOTE_ERROR` (freq set, no live
other side), `WORKING`, `NO_POWER` (working but node unpowered).

**Frequencies** (`FreqGenerator.LongFreqGen`): random non-zero `long`s, a process-wide "used" set filled from loaded
and saved tiles (`markUsed`).

**Setup kits** (`BlockWirelessConnector.check` / `BlockWirelessHub.check`, `util/WirelessHelpers.java`):

- `wireless_tool` (stack 1). Use on a connector/hub with no `freq` in the tool: bind — the tool NBT gets `freq` (a new
  frequency) and `bind` (`GlobalPos` codec: `{dimension, pos}`), action bar `chat.wireless_bind`. Use on a second
  connector/hub: `connectWireless` — fails with `MISSING` (no bind / other gone), `SELF_REFERENCE`, `CROSS_DIMENSION`,
  `OUT_OF_RANGE`, `OUT_OF_PORT` (hub with all 8 ports connected); on success both ends get the frequency (a hub
  allocates its first unconnected port), the tool NBT is cleared, `chat.wireless_connect`. Sneak-use in air clears the
  tool (`chat.wireless_connect.clear`).
- `wireless_advanced_tool` (stack 1). Use in air toggles `addMode` (`wireless_advanced.mode.swapped`); sneak-use in air
  clears. In add mode, use on a connector/hub appends `{freq, bind}` to `connections` (max `wirelessMaxQueueSize`,
  default **10**, range 10..=100; a connector already queued is refused with `chat.wireless_advanced_duplicate`, a hub
  may be queued many times). In use mode, use on a connector/hub connects it to `connections[0]` and pops it (also
  popped when the queued end is loaded but gone). Tooltip: mode, the first 10 queued positions.

### 1.2 Packing tape and packaged device

- `me_packing_tape`: `durability(64)`. `useOn` a block entity:
  - cable bus: the part under the hit point; its **item** id must be in the whitelist; writes
    `{part: true, id: <part item id>, ctx: part.writeToNBT}` and removes the part;
  - any other block: its **block** id must be in the whitelist; writes
    `{part: false, id: <block entity type id>, block_id, state: NbtUtils.writeBlockState, ctx: be.serializeNBT}` and
    removes the block entity and block **without drops**;
  - spawns one `package` with that NBT at the position and damages the tape by 1.
- Whitelist (`EPPConfig.java:29-42`, `tapeWhitelist`): `ex_interface_part`, `ex_pattern_provider_part`,
  `ex_interface`, `ex_pattern_provider`, `ex_drive`, `ae2:cable_interface`, `ae2:cable_pattern_provider`,
  `ae2:interface`, `ae2:pattern_provider`, `ae2:drive`.
- `package` (`AEBaseItem`, stack 1, **not in the creative tab**): tooltip `packaged_device.tooltip` with the device's
  name, else `packaged_device.error.tooltip`. `useOn`: a part is placed with AE2's part placement and reads `ctx`
  **with `BYPASS_EXTENDEDAE` set**, which `MixinAEBasePart` uses to skip loading the old grid node (a fresh node);
  a block is placed as its `BlockItem` would place it (the clicked face's neighbour) and its block entity loads `ctx`.
  The package is consumed.

### 1.3 Pattern modifier

`ItemPatternModifier` (stack 1) opens `pattern_modifier` from the hand. Item NBT inventories
(`PatternModifierInventory`): `patternInv` 27 encoded patterns, `targetInv` 1, `blankPatternInv` 4 blank patterns,
`clonePatternInv` 1 (output), `replaceInv` 2 (fake slots). Three pages (`@GuiSync page`, cycled by a toolbar button):

| Page | Visible slots | Action |
|---|---|---|
| 0 Multiply | the 27 patterns | `×2`, `×10`, `÷2`, `÷10`: for each **processing** pattern, every input and output amount × or ÷ the scale, only if all fit (`÷`: every amount divisible; `×`: every amount ≤ `999999 × amountPerUnit`); `Clear` turns every encoded pattern into a blank pattern |
| 1 Replace | 27 patterns, `replace` fake (8,16), `with` fake (62,16) | every pattern: each input (and processing output) equal to `replace` becomes `with` (empty `with` removes it). Crafting patterns are re-encoded through the recipe and kept only if still valid |
| 2 Clone | target (58,35), clone output (101,35), 4 blank (53,67) | copies the target into the clone slot, using up one blank pattern when the clone slot was empty |

Screen: 176×192, backgrounds `guis/pattern_editor_{1,3,2}.png` for pages 0/1/2, title
`gui.expatternprovider.pattern_modifier` with the page name, patterns at (8,39) 9 columns, buttons at y 19
(x 7/37/67/97 for ×2/×10/÷2/÷10, 130 for clear; replace button 46×18 at (120,19); clone arrow at (79,35)).

### 1.4 Extended crafting terminal and the wireless terminals

- `ex_crafting_terminal`: a **part only** (`PartItem<PartExCraftingTerminal>`), `AbstractTerminalPart` (ME storage
  terminal with view cells). Its own inventories (`PartExCraftingTerminal.java:23-26`): crafting grid 9, stonecutting
  1, smithing 3 (template, base, addition), anvil 2. NBT `craftingMode` (0 CRAFTING, 1 STONECUTTER, 2 SMITHING,
  3 ANVIL), `craftingGrid`, `stonecuttingGrid`, `smithingGrid`, `anvilGrid`, `stonecuttingRecipe`. Models
  `part/ex_crafting_terminal_{off,on}`.
- Menu `ex_crafting_terminal` (`ContainerExCraftingTerminal extends MEStorageMenu`): per mode an output slot
  (crafting result; stonecutter result for the selected recipe; smithing result; anvil result); actions `set_mode`,
  `stonecutter_select <recipe id>`, `clearCraftingGrid`, `clearToPlayerInv`, `anvil_rename <name>`. Anvil: vanilla
  anvil rules (enchant merge, repair, rename cost) and the level cost is paid **first from XP fluids in the network**
  (`#c:experience`/xp liquid tags, 20 mB per XP point), then the player's levels. Screen
  `assets/ae2/screens/ex_crafting_terminal.json`: AE2's terminal with `guis/ex_crafting_terminal.png` (195 wide), four
  mode tab buttons at right (x 173, bottom 170/150/130/110), the mode panel at (9, bottom 164), stash buttons at
  (153, bottom 156) and (153, bottom 120).
- `wireless_ex_ct`: `WirelessTerminalItem` (AE2's battery), menu `wireless_ex_ct` = the ex crafting terminal menu with a
  toolbox and the item's card slots; the grids live on the **item** NBT under the part's keys
  (`HostWirelessExCT.java:17-25`). Cards: `ae2:energy_card` ×2 (`EAERegistryHandler.java:245`); linkable in AE2's
  wireless access point (`GridLinkables.register`, `:282`).
- `wireless_ex_pat`: `WirelessTerminalItem`, menu `wireless_ex_pat` = the extended pattern access terminal with a
  toolbox; config `TERMINAL_SHOW_PATTERN_PROVIDERS` on the item NBT. Cards `ae2:energy_card` ×2 (`:244`), linkable
  (`:281`).

### 1.5 Oversize interface, silicon block, fishbig

- `oversize_interface`: `TileOversizeInterface extends TileExInterface` (36 config + 36 storage, 2 pages), both
  inventories `OversizeConfigInv` with every key type's capacity × the multiplier (16; `appbot:mana` 2 and
  `appflux:flux` 4 by default, neither exists here). Cards: fuzzy 1, crafting 1 (`EAERegistryHandler.java:209-210`).
  Menu `oversize_interface` (`ContainerExInterface.TYPE_OVERSIZE`), screen = `ex_interface.json` with title
  `gui.expatternprovider.oversize_interface`. The part form `oversize_interface_part` stays D-1 (cable-bus 18-slot cap).
- `silicon_block`: plain `Block(metalProps().requiresCorrectToolForDrops())`; tags `#c:storage_blocks/silicon`
  (upstream `forge:`) on block and item, and `#c:storage_blocks` (`EPPBlockTagProvider.java:39-42`,
  `EPPItemTagsProvider.java:39-42`).
- `fishbig`: `AEBaseBlock`, `SoundType.WOOL`, no occlusion, waterloggable, `horizontalFacing` orientation, light block 2,
  full collision box, `block/orientable`-parented model with 8 textures `block/fishbig/{arm,body,button,hair,hair2,head,
  leg,leg2}`. No block entity, no behaviour.

### 1.6 Recipes (`datagen/EPPRecipeProvider.java`)

| File (upstream name) | Shape / ingredients | Result |
|---|---|---|
| `tape` (`:175-185`) | `FG `/`PIP`/` GF` — I iron ingot (tag), P paper, G slime ball, F fluix dust (tag) | `me_packing_tape` |
| `wireless_connector` (`:188-198`) | `DWD`/`CEC`/`DWD` — D `ae2:sky_dust`, W `ae2:wireless_receiver`, C smart cable (tag), E engineering processor | `wireless_connect` ×2 |
| `wireless_hub` (`:200-210`) | `SQS`/`EWE`/`SES` — S smart cable (tag), Q `ae2:quantum_link`, E engineering processor, W `wireless_connect` | `wireless_hub` |
| `wireless_tool` (`:212-221`) | ` W `/`ICI`/` I ` — W wireless receiver, I iron ingot (tag), C calculation processor | `wireless_tool` |
| `wireless_advanced_tool` (`:223-231`) | ` N `/`NWN`/` N ` — N nether star, W `wireless_tool` | `wireless_advanced_tool` |
| `pattern_modifier` (`:269-277`) | `GPG`/` L ` — G green dye (tag), P blank pattern, L logic processor | `pattern_modifier` |
| `wireless_ex_pat` (`:409-418`) | `A`/`B`/`C` — A wireless receiver, B `ex_pattern_access_part`, C `ae2:dense_energy_cell` | `wireless_ex_pat` |
| `ex_crafting_terminal` (`:602-610`) | shapeless `ae2:crafting_terminal`, anvil, smithing table, stonecutter, engineering processor | `ex_crafting_terminal` |
| `wireless_ex_ct` (`:612-621`) | `A`/`B`/`C` — A wireless receiver, B `ex_crafting_terminal`, C `ae2:dense_energy_cell` | `wireless_ex_ct` |
| `oversize_interface` (`:576-589`) | `ABF`/`LCE`/`AIF` — A annihilation core, B `ingredient_buffer`, F formation core, L/C/E logic/calculation/engineering processors, I `#extendedae:extended_interface` | `oversize_interface` |
| `silicon_block` (`:532-541`) | `###`/`#S#`/`###` — # `#c:silicon`, S `ae2:silicon` | `silicon_block` |
| `silicon_block_disassembler` (`:542-546`) | shapeless `silicon_block` | `ae2:silicon` ×9 |
| `fishbig` (`:566-574`) | `FFF`/`F F`/`FFF` — F pufferfish | `fishbig` |
| `cutter/silicon` (`:716-719`) | cutter: `#c:storage_blocks/silicon` + water 100 mB | `ae2:printed_silicon` ×9 |

`oversize_interface_part`/`oversize_interface_alt` conversions wait for D-1.

### 1.7 Config defaults ported as constants

`wirelessMaxRange = 1000.0`, `wirelessPowerMultiplier = 1.0`, `wirelessMaxQueueSize = 10`, `oversizeMultiplier = 16`,
`tapeWhitelist` (§1.2). Slice 1 shipped no ExtendedAE config file (`PARITY.md` "exBusMultiplier" row); these stay
constants too (F-31).

## 2. Hard rules (all lanes)

Slices 1–3b rules apply (`eae1.md` §1, `eae2.md` §1, `eae3.md` §2, `eae3b.md` §2): the path boundary
(`crate::api::…` / `crate::addons::…` / `mod_api` only), `src/addons/extendedae/mod.rs` edited only by
`eae3d-integrate`, `src/api/**` edited only by `eae3d-seam`, panics on registration errors, upstream pixels byte for
byte, ids under `extendedae:` (upstream `expatternprovider:` in NBT strings and the whitelist are rewritten). In
addition:

1. **Nothing registered means AE2 is unchanged.** Every new hook answers AE2's current value with an empty registry
   (no grid links, the crafting terminal's 11 slots and AE2's screen, the wireless terminals' kinds, an interface's
   64-per-item and 4,000 mB caps), and each lane proves it with a unit test.
2. **Grid links are reported every server tick**, as nodes are, and expire 40 ticks after the last report or at once on
   removal; a link never crosses levels (upstream refuses `CROSS_DIMENSION`).
3. **Item NBT keeps upstream's key names** (`freq`, `bind`, `addMode`, `connections`, `part`, `id`, `block_id`,
   `state`, `ctx`, `patternInv`, `craftingMode`, …), with `bind` stored as `{dimension: "<id>", pos: [I; x, y, z]}`
   (the `GlobalPos` codec's shape).

## 3. Core seam check (API 1.5): lane `eae3d-seam` (serial, small) then core lanes

`API_VERSION` `(1, 4)` → `(1, 5)`; `docs/addon-api.md` gets §13 "Amendment eae3d (API 1.5)". Measured gaps:

### 3.1 Grid link (wireless connector/hub) — `src/net.rs`, `src/api/device.rs`

Evidence: a wireless end is a dense, channel-carrying, power-drawing node with no AE2 block. `ExternalNode`
(`src/api/mod.rs:58-74`) with `dense: true` is exactly `NodeKind::DENSE_CABLE` plus its idle draw
(`net::ext_kind`, `src/net.rs:151-154`), and reported nodes start walks (`net.rs:1197`, `expire_external` `:142-149`).
What is missing is an edge between two non-adjacent nodes: the rebuild only connects cable neighbours (`:1263-1290`),
ME tunnels (`:1291-1308`), quantum bridge pairs (`:1309-1316`, `graph.connect` at `:1314`) and toggle buses
(`:1317-1322`). `DeviceNode` cannot be used: "a device node carries no channels through itself"
(`src/api/device.rs:8`).

```rust
// src/api/device.rs (seam lane)
/// A grid connection between two reported nodes of the host's level (GridHelper.createConnection), there this tick.
/// Call it every server tick from one end; it joins at the next rebuild and leaves 40 ticks after the last report.
/// Refused (no-op) for a == b. Order does not matter: (a, b) and (b, a) are one link.
pub fn report_grid_link(host: &mut dyn ServerHost, a: Pos, b: Pos);
/// The link is gone (an end broken, unpaired, out of range): it leaves at once.
pub fn remove_grid_link(host: &mut dyn ServerHost, a: Pos, b: Pos);
/// Whether the link (a, b) joined two nodes of one grid at the last rebuild (both ends on it).
pub fn grid_link_up(host: &dyn Host, a: Pos, b: Pos) -> bool;
```

Core (`eae3d-core-net`, `src/net.rs` only): `ExtLevel` (`:78-82`) gets `links: HashMap<(Pos, Pos), u64>` (ordered pair,
last seen); `report_grid_link`/`remove_grid_link` mark the level dirty only on a change (as `report_external`,
`:95-104`). `rebuild` expires links like nodes and, after the quantum bridge pairs (`:1314`), `graph.connect(pack(a),
pack(b))` for every link whose two ends are in `blocks`. `rebuild` records the links it made in `LevelNet` for
`grid_link_up`. Channel capacity follows from the dense nodes (32 each, `grid.rs:55`), as upstream's
`DENSE_CAPACITY` connection. Tests: an empty link set leaves `rebuild`'s grids unchanged (existing tests pass); two
dense external nodes 20 blocks apart, each beside a cable to a controller-less device group, become one grid with a
link and two without; expiry after 40 ticks; `(a, b)` and `(b, a)` dedupe.

Colour: Sunrise's external nodes join every colour (`api/mod.rs:55-56`), so upstream's `recolourBlock` grid colour is
not reproduced (F-26).

### 3.2 Crafting terminal variant — `HostKind::CraftingTerminal` + `TerminalModes`

Evidence: AE2's crafting terminal is hard-wired by raw id at `storage.rs:58`, `:989`, `:1147`, `:1152`, `:1662`,
`:1774`, `:1788`; `lib.rs:347`, `:684`; `ticks.rs:136`; `devices.rs:95`, `:275`, `:408`, `:1292`, `:1353`;
`screens.rs:238`, `:263`, `:1031`; `bus.rs:2574`; `ct_transfer.rs:133`; `jei_extra.rs:62`, `:195`. Its slots are
`own_slots = 11 + VIEW_CELLS` (`bus.rs:2574`, `storage.rs:47` `VIEW_CELLS = 5`; grid `CT_GRID = 1..10`,
`storage.rs:46`). A cable-bus side holds 18 (`bus.rs:24`). The three extra modes' 6 input stacks would make it 22: **over
the cable-bus cap**, and upstream's ex CT is a part only. So the extra modes' inputs reuse the crafting grid's slots
(D-3 (a)): stonecutting reads grid slot 1, smithing slots 1-3, anvil slots 1-2, all through the same 16 own slots.

```rust
// src/api/hosts.rs (seam lane)
pub enum HostKind { /* … */
    /// A crafting terminal part (`ae2:crafting_terminal`): AE2's storage terminal, crafting grid and view cells (its
    /// flat block form and cable bus placement, as `TerminalPart`); with a `TerminalModes` the grid also serves the
    /// registered modes.
    CraftingTerminal,
}
// base_id "ae2:crafting_terminal"; base_menu "ae2:crafting_terminal"; is_part true; has_block true (flat block).

/// What an extended crafting terminal adds to AE2's (ExtendedCraftingTerminal): modes beyond crafting, served by the
/// same grid slots (1..=9). Mode 0 is AE2's crafting and is never asked.
pub trait TerminalModes: Send + Sync {
    /// Mode count including crafting (upstream 4).
    fn modes(&self) -> u8;
    /// Grid slots mode `m` uses (stonecutting [1], smithing [1, 2, 3], anvil [1, 2]).
    fn inputs(&self, mode: u8) -> &'static [usize];
    /// The result shown in the output slot for mode `m` (server; `selected` = the part's `x:stonecuttingRecipe`,
    /// `name` = `x:itemName`). None: no result.
    fn result(&self, host: &dyn Host, level: LevelRef, mode: u8, grid: &[Option<ItemStack>], selected: Option<&str>, name: Option<&str>) -> Option<ItemStack>;
    /// The craft is taken: use up the inputs (grid updated in place) and pay costs (anvil XP: network fluid first, then
    /// the player's levels). false: refused (not enough XP), nothing changes.
    fn take(&self, host: &mut dyn ServerHost, pos: Pos, player: u128, mode: u8, grid: &mut [Option<ItemStack>]) -> bool;
}
pub fn register_terminal_modes(id: &'static str, modes: &'static dyn TerminalModes) -> Result<(), ApiError>;
pub(crate) fn terminal_modes(block: &str) -> Option<&'static dyn TerminalModes>;   // None for AE2's
```

```rust
// src/api/menu.rs (seam lane): the open terminal's mode and stonecutter choices as streamed; send a mode/selection.
pub fn client_terminal_mode() -> u8;                           // 0 for AE2's terminal
pub fn client_terminal_choices() -> Vec<(String, AeKey, i64)>; // stonecutting (recipe id, output, count)
pub const TERMINAL_MODE_BASE: i32;  // button id | mode
pub fn send_terminal_choice(recipe: &str);                     // `set stonecuttingRecipe\n<id>` on ae2:part
```

Core lanes:

- **`eae3d-seam` mechanical rebases** (each `x == "ae2:crafting_terminal"` → `base_of(x) == …`): the 21 sites above.
  No logic change.
- **`eae3d-core-terminal`** (`src/storage.rs`, `src/screens.rs`, `src/ct_transfer.rs`): `crafting_take`
  (`storage.rs:1147`) asks `terminal_modes(block)` for a mode ≠ 0 (`result`/`take` instead of the crafting recipe);
  the stream adds `mode`, `x:` settings and the stonecutter choices (from `encoder::stonecut_options`,
  `src/encoder.rs:228`); `screens.rs:238-263` draws the variant's mode tabs and the mode panel's labels above the grid
  from `client_terminal_mode`, and a stonecutter recipe strip (the encoder's stonecutting picker, `encoder.rs:822-997`,
  reused); recipe transfer (`ct_transfer.rs:133`) targets mode 0 only. Settings ride Slice 3a's `set <key>\n<value>`
  (`parts.rs` `from_client`) with declared keys `craftingMode`, `stonecuttingRecipe`, `itemName`.
- Tests: AE2's terminal unchanged (golden stream, `own_slots` 16); a test modes impl's mode 1 result replaces the
  grid result; `take` false leaves grid and carried untouched.

### 3.3 Pattern read/encode — `src/api/crafting.rs`

Evidence: decoding is `autocraft::decode` / `pattern_lists` (`src/autocraft.rs:220-240`), encoding is
`encoder::make_pattern` over the encoding terminal's cell NBT (`src/encoder.rs:573-670`, `load` `:499`), all
`pub(crate)` or private. The pattern modifier needs both on the server.

```rust
/// An encoded pattern's editable form (PatternEncodingLogic's cells).
pub struct PatternCells { pub mode: PatternMode, pub inputs: Vec<Option<(AeKey, i64)>>, pub outputs: Vec<Option<(AeKey, i64)>>,
                          pub substitute: bool, pub fluid_substitute: bool, pub stonecut_recipe: Option<String> }
pub enum PatternMode { Crafting, Processing, Smithing, Stonecutting }
/// PatternDetailsHelper.decodePattern, as cells; None for a non-pattern.
pub fn pattern_cells(host: &dyn Host, stack: &ItemStack) -> Option<PatternCells>;
/// PatternDetailsHelper.encode*Pattern: a new encoded pattern; None when invalid (a crafting grid no recipe matches).
pub fn encode_pattern(host: &dyn Host, level: LevelRef, cells: &PatternCells) -> Option<ItemStack>;
```

Wraps `encoder::load` + `make_pattern` (made `pub(crate)`, no logic moves). Tests: round trip of a processing pattern
(sparse slots kept), a crafting pattern, and a crafting grid made invalid by a replace returns None.

### 3.4 Pack/unpack a cable-bus part — `src/api/hosts.rs` over `src/bus.rs`

Evidence: a part's data lives inside the cable bus cell (`bus.rs` `cell`/`write_cell`, used by `swap_part`
`:1443-1455`), and its slots are its side's run of the cell container (`own_slots` `:2568-2579`). Addons can move a
whole block with `mod_api` (`BlockEntity::data`/`replace_data`, `item_slot`/`set_item_slot`, `LevelRef::set_block`
with `SUPPRESS_DROPS`, as `devices::swap_block` does, `src/devices.rs:175-213`), but not a part.

```rust
/// A cable-bus part lifted out with its data (ItemMEPackingTape on a CableBusBlockEntity).
pub struct PackedPart { pub id: String, pub nbt: Compound, pub slots: Vec<Option<ItemStack>> }
/// Removes the part on `side` at `pos` without drops, returning it; None (world untouched) for no part there.
pub fn take_part(host: &mut dyn ServerHost, pos: Pos, side: usize) -> Option<PackedPart>;
/// Places `part` on `side` (a fresh grid node, as `BYPASS_EXTENDEDAE`): false (world untouched) when that side is
/// taken, the cell can't host it, or the id is not a registered part.
pub fn put_part(host: &mut dyn ServerHost, pos: Pos, side: usize, part: &PackedPart) -> bool;
```

`eae3d-core-bus` (`src/bus.rs` only) implements both over `cell`/`write_cell`/`own_slots` and marks the level dirty.
Tests: take then put round-trips a `cable_pattern_provider`'s nbt and 18 slots; put on an occupied side refuses.

### 3.5 Wireless item hosts — `src/wireless.rs`, `src/powered.rs`

```rust
// src/api/hosts.rs
/// A wireless terminal item of the addon's (WirelessTerminalItem subclass): AE2's link, range, battery, 2 energy
/// cards, access-point linking and drain; its menu shows `screen` (a terminal menu registered by the addon or AE2's).
pub struct ItemHostSpec { pub id: &'static str, pub base: &'static str /* "ae2:wireless_terminal" | WCT */,
                          pub menu: &'static str, pub own_slots: usize }
pub fn register_item_host(r: &mut dyn Registrar, spec: ItemHostSpec) -> Result<(), ApiError>;
pub(crate) fn item_host(item: &str) -> Option<ItemHostSpec>;
```

`eae3d-core-wireless` (`src/wireless.rs`, `src/powered.rs`, `src/access_term.rs`):
`Kind::of_item` (`wireless.rs:74-84`) maps a registered item by its base, `Kind` gains `Addon(&'static ItemHostSpec)`
whose `screen()` is `spec.menu`, `own_slots` `spec.own_slots`, card rules the base's; `open_as` (`:700-705`) calls
`storage::opened_remote(.., base_of(menu))` for a crafting-terminal menu and the new `access_term::opened_remote` for
a pattern-access menu (viewer keyed by the access point, as `storage::opened_remote`, `storage.rs:923-929`);
`register` (`:1364-1390`) adds registered items' `item_part`. `powered.rs:13-35` `POWERED_ITEMS` and
`is_wireless_terminal` include registered items; `world.rs:191` battery by base. The access point's link slot accepts
them (`wireless.rs` `wap_use`). Tests: an empty registry keeps the five kinds; a registered item opens with its menu;
battery = AE2's wireless battery.

The ex CT's grid on the item (`own_slots = 9`, as WCT, `wireless.rs:120-125`) keeps upstream's per-mode inputs in the
same 9 slots (D-3).

### 3.6 Oversize interface storage — `HostSpec::with_stack_multiplier`

Evidence in §0.1. `HostKind::Interface { slots: 36 }` already covers the 36-slot interface (Slice 1). Add:

```rust
impl HostSpec { /// Interface only: each storage slot holds `m` × AE2's (an item's max stack, 4 buckets of fluid).
                pub fn with_stack_multiplier(self, m: u32) -> Self; }
pub(crate) fn stack_multiplier(block: &str) -> u32;   // 1 for AE2's and every other host
```

`eae3d-core-iface` (`src/parts.rs`, `src/iface_fluids.rs`, `src/part_screens.rs`): with `m > 1` the storage is
**generic NBT stacks** (`nbt["oversize"]`: per slot `{key, amount}` — items and fluids alike, as AE2's
`GenericStackInv`), `interface_stock` (`parts.rs:1310-1356`) targets `min(amount, max_stack × m)` for items and
`TANK_MB × m` for fluids, the `ITEMS`/`FLUIDS` capabilities (`InterfaceItems`, `parts.rs:1360-1410`;
`iface_fluids.rs:174-206`) serve that list with `u32` capacities, the menu's storage cells become display cells
(click takes up to a stack to the cursor, shift-click to the inventory, as AE2's interface's generic slots), break
drops whole stacks, and `m == 1` keeps today's container and tanks byte for byte. Tests: AE2's interface unchanged;
`m = 16` stocks 1,024 cobblestone and 64,000 mB water in one slot; a hopper pulls from it; save/load round trip.

### 3.7 Seam lane file ownership and tests (`eae3d-seam`)

Owns `src/api/{hosts,menu,device,crafting,mod}.rs` (mod: `API_VERSION` only), `docs/addon-api.md` §13, the §3.2
mechanical rebases (one expression each), and **stub bodies** giving AE2's answer for every `pub(crate)` hook
(`terminal_modes`, `item_host`, `stack_multiplier`) and `todo!`-free no-op bodies for `report_grid_link`/
`remove_grid_link`/`grid_link_up` that the core lane fills. Tests: empty-registry answers; `register_terminal_modes`
refuses a non-`CraftingTerminal` id and a second different value; `register_item_host` refuses a base other than the
two terminals; `with_stack_multiplier` refused on non-interface kinds and for 0; `HostKind::CraftingTerminal`
`base_of`/`menu_of`.

## 4. Addon lanes (parallel after `eae3d-seam`; each owns its directory under `src/addons/extendedae/`)

Each exposes `pub(crate) fn register(r, cx)` (and `client_forget`/`forget_all` where it caches) and keeps its ids
private until `eae3d-integrate` swaps in `crate::addons::extendedae::*`.

| Lane | Owns | Builds | Unit tests |
|---|---|---|---|
| `eae3d-wireless` | `wireless/**` | `wireless_connect` + `wireless_hub` block entities: report `ExternalNode { dense: true, sides: 0b111111, idle_power }` each tick; the pairing rule of §1.1 (`±freq` locator per level, range 1000, same level) → `report_grid_link(self, other)` from the lower-packed end; power formula with energy cards; `connected` and `color` blockstate; NBT §1.1; card slots (4 energy); menus `extendedae:wireless_connector` / `extendedae:wireless_hub` with data slots (power ×100, used, max, status, other pos / 8 ports); hub `disconnect <port>`; screens (status text, power, channels; remote block shown as its item icon — D-6) | pairing sign rule; range/level refusal; power formula at d = 1, e, 100, 1000 with 0..4 cards; hub port allocation and `OUT_OF_PORT`; save/load |
| `eae3d-wireless-tools` | `wireless_tools/**` | `wireless_tool` and `wireless_advanced_tool` items: bind/connect/clear and add/use modes, queue cap 10, duplicate check, the five `WirelessFail` messages, tooltips; calls into `wireless::set_frequency(host, pos, freq)` (cross-lane contract) | NBT shapes; every failure path; queue pop on success and on a broken end |
| `eae3d-tape` | `tape/**` | `me_packing_tape` (durability 64) and `package`: whitelist §1.2 (as `extendedae:` ids); block path through `mod_api` (state string, `data`, item slots, `set_block` with `SUPPRESS_DROPS`); part path through `take_part`/`put_part`; place on the clicked face's neighbour; tooltips | whitelist; NBT shape `{part,id,block_id,state,ctx,slots}`; refuse a non-whitelisted id; package not in creative tab |
| `eae3d-modifier` | `modifier/**` | `pattern_modifier` item menu (`open_mod_menu`, 35 owned slots on the item NBT under upstream's names), 3 pages (client page + server `page` setting as Slice 3b D-5 (a)), multiply/divide/clear/replace/clone on `pattern_cells`/`encode_pattern`, screen §1.3 | ×2 overflow guard at `999999 × unit`; ÷ divisibility; replace removes with empty `with`; crafting replace invalid → unchanged; clone uses one blank |
| `eae3d-terminal` | `terminal/**` | `register_host(HostSpec::new(EX_CRAFTING_TERMINAL, CraftingTerminal).with_menu("extendedae:ex_crafting_terminal"))`; `TerminalModes` impl: stonecutting (`recipes_of_type("minecraft:stonecutting")`, `LevelRef::recipe_for`), smithing (`recipe_for` on `minecraft:smithing`), anvil (`PlayerRef::anvil_update`, rename, XP: network `#c:experience` fluid at 20 mB/point, then `set_experience_levels`); mode tab icons and panel drawing | each mode's result for a known recipe; anvil cost paid fluid-first; refusal without XP leaves grid |
| `eae3d-wireless-terms` | `wireless_terms/**` | `register_item_host` for `wireless_ex_ct` (base WCT, menu `extendedae:wireless_ex_ct`, own 9) and `wireless_ex_pat` (base `ae2:wireless_terminal`, menu `extendedae:wireless_ex_pat`, own 0); their screens reuse `terminal` and `pattern_access` drawing | specs; menu ids |
| `eae3d-oversize` | `oversize/**` | `HostSpec::new(OVERSIZE_INTERFACE, Interface { slots: 36 }).with_menu("extendedae:oversize_interface").with_stack_multiplier(16).with_extra_cards(fuzzy 1, crafting 1)`; screen = Slice 1's ex interface screen with its own title and amounts up to 1,024 | spec; title key |
| `eae3d-content` | `assets/extendedae/**`, `data/extendedae/**`, `data/c/tags/{item,block}/storage_blocks/silicon.json`, `data/c/tags/{item,block}/storage_blocks.json` (one line each), `data/minecraft/tags/block/mineable/pickaxe.json` | blockstates/models/textures: `wireless_connect_*`, `wireless_hub_*` (17 colours + off, multipart on `connected`/`color`), `oversize_interface`, `silicon_block`, `fishbig` (8 textures); item models/textures `me_packing_tape`, `package`, `pattern_modifier`, `wireless_tool`, `wireless_advanced_tool`, `wireless_ex_ct`, `wireless_ex_pat`; part models `ex_crafting_terminal_{off,on}` + 3 textures; GUI textures `wireless_connector.png`, `wireless_hub.png`, `ex_crafting_terminal.png`, `pattern_editor_{1,2,3}.png` → `textures/gui/`; `sunrise/menu/*.json` for the seven menus; loot tables; lang (`item.*`, `block.*`, `gui.expatternprovider.*`, `gui.wireless_connect.*`, `gui.wireless_hub.*`, `chat.wireless*`, `wireless*`, `packaged_device.*`); §1.6 recipes incl. **`cutter/silicon`** (same JSON shape as `data/extendedae/recipe/cutter/logic.json`, input `#c:storage_blocks/silicon`, output `ae2:printed_silicon` ×9) and the oversize recipe with `extendedae:ex_interface` in place of the tag (F-30) | JSON parses; every texture/model referenced exists; every recipe key resolves; `fishbig` waterloggable state list |

Cross-lane contracts (Rust paths after integrate):

```rust
// crate::addons::extendedae::wireless
pub(crate) const WIRELESS_CONNECTOR_MENU: &str = "extendedae:wireless_connector";
pub(crate) const WIRELESS_HUB_MENU: &str = "extendedae:wireless_hub";
/// The setup kit's write: a connector takes `freq`; a hub gives it to its first unconnected port.
pub(crate) enum SetFreq { Done, NoPort, NotWireless }
pub(crate) fn set_frequency(host: &mut dyn ServerHost, pos: Pos, freq: i64) -> SetFreq;
pub(crate) fn new_frequency() -> i64;          // FreqGenerator: random, non-zero, unused in this process
pub(crate) fn is_wireless_block(id: &str) -> bool;
// crate::addons::extendedae::terminal
pub(crate) const EX_CRAFTING_TERMINAL_MENU: &str = "extendedae:ex_crafting_terminal";
pub(crate) fn draw_modes(host: &dyn ClientHost, d: &mut dyn DrawContext, o: [f32; 2]);  // reused by wireless_ex_ct
```

## 5. Lane order

```
eae3d-seam ──► eae3d-core-net ∥ eae3d-core-terminal ∥ eae3d-core-bus ∥ eae3d-core-wireless ∥ eae3d-core-iface
           └─► eae3d-wireless ──► eae3d-wireless-tools
           └─► eae3d-tape ∥ eae3d-modifier ∥ eae3d-terminal ──► eae3d-wireless-terms
           └─► eae3d-oversize ∥ eae3d-content
                                   all ──► eae3d-integrate ──► eae3d-ingame
```

Five core lanes share no file (`net.rs`; `storage.rs`+`screens.rs`+`ct_transfer.rs`; `bus.rs`;
`wireless.rs`+`powered.rs`+`access_term.rs`; `parts.rs`+`iface_fluids.rs`+`part_screens.rs`). The §3.2 rebases in the
seam lane touch `storage.rs`/`screens.rs`/`bus.rs` lines that the core lanes do not edit; the seam lands first.

## 6. Integration (`eae3d-integrate`)

`src/addons/extendedae/mod.rs`: modules `wireless`, `wireless_tools`, `tape`, `modifier`, `terminal`,
`wireless_terms`, `oversize`, plus a `misc` registration for `silicon_block` and `fishbig` (plain blocks, no module
needed beyond two `register_block` calls); thirteen id consts (`WIRELESS_CONNECT`, `WIRELESS_HUB`, `WIRELESS_TOOL`,
`WIRELESS_ADVANCED_TOOL`, `ME_PACKING_TAPE`, `PACKAGE`, `PATTERN_MODIFIER`, `EX_CRAFTING_TERMINAL`, `WIRELESS_EX_CT`,
`WIRELESS_EX_PAT`, `OVERSIZE_INTERFACE`, `SILICON_BLOCK`, `FISHBIG`); `SLICE_IDS` grows to 5 groups (3d+3e together)
and `namespace_and_ids_are_consistent` covers them; `register_slice3d` calls each `register`; `client_forget` /
`forget_all` add the wireless locator reset. Then `cargo test`, `cargo sunrise-mod check`, and `PARITY.md`: the
thirteen rows to `untested`, the `circuit_cutter` note's F-19 sentence removed, and new rows for F-26..F-29.

## 7. In-game tests (`eae3d-ingame`: `tests/addons/extendedae/ingame.sh`, world `WORLD=AE2TestEAE3D`)

Fixture: Slice 1's `me_network 24 100 0` (controller, creative energy cell, drive with 1k cells), `me_insert`,
`me_count`, `eae_count`, `eae_open_up`, a free row at `z = 32..48`, plus a second controller-less network B at
`x = 60` (an `ae2:drive` with a cell holding 64 `minecraft:diamond`, an `ae2:terminal`, cable). Network A stocked with
64 each of iron, gold, cobblestone, oak planks, sticks, and 4,000 mB of `#c:experience` fluid if a mod provides one
(else that step `skip`s).

1. **Wireless connector pair.** Place `wireless_connect` beside A's cable and one beside B's cable 36 blocks away.
   `wireless_tool` on the first (action bar `chat.wireless_bind`, tool NBT has `freq` and `bind`), on the second
   (`chat.wireless_connect`, tool NBT cleared). Within 2 rebuilds both blockstates `connected=true`; `me_count` at A's
   terminal sees B's 64 diamonds. Menu `extendedae:wireless_connector`: status Working, channels `n/32`, power
   `d·ln d ≈ 129.0` AE/t; with 4 energy cards ≈ 77.4.
2. **Failures.** Tool bound in the overworld, used in the nether: `CROSS_DIMENSION` message; a connector 1,200 away:
   `OUT_OF_RANGE`; the same block twice: `SELF_REFERENCE`.
3. **Break.** Break B's connector: A's diamonds disappear within 2 rebuilds; A's `connected=false`, status
   Remote Error.
4. **Hub.** A `wireless_hub` on A and three connectors on three small networks; `wireless_advanced_tool` add mode on
   the hub ×3, then use mode on each connector: three ports Working; hub disconnect port 1 → that network leaves;
   ninth connection with 8 ports busy → `OUT_OF_PORT`.
5. **Packing tape.** Tape on an `ae2:pattern_provider` with 2 patterns: block gone, a `package` drops (no provider
   item, no patterns dropped), tape damage 1. Use the package on another block's face: the provider stands with both
   patterns and its priority; it joins the grid. Same for a cable `ae2:cable_interface` with config cells (part path).
   Tape on a non-whitelisted block (`ae2:charger`): nothing happens.
6. **Pattern modifier.** Put a processing pattern `2 iron → 1 gold` in slot 0: `×10` → `20 → 10`; `÷2` → `10 → 5`;
   `÷2` again refused (5 not divisible), unchanged. Replace page: iron → copper; a crafting stick pattern with planks →
   oak log is refused (no recipe), stays planks. Clone page with 1 blank: clone slot gets a copy, blank count 0.
7. **Extended crafting terminal.** Place on a cable; `c menu` names `extendedae:ex_crafting_terminal`. Crafting mode
   crafts sticks from the grid. Stonecutter mode: cobblestone in grid slot 1, pick `minecraft:stone_slab` → 2 slabs,
   one cobblestone used. Smithing: (none in vanilla without netherite) `skip` unless the world stocks a template.
   Anvil: rename a stick to "Wand": costs 1 level, paid from network XP fluid (20 mB) when present, else player
   level −1; with 0 levels and no fluid refused. Mode and grid persist after `kit_relaunch`.
8. **Wireless terminals.** Link `wireless_ex_ct` and `wireless_ex_pat` in A's access point; opening each in range
   shows A's items / A's providers; out of range: `chat.ae2.OutOfRange`; 2 energy cards accepted.
9. **Oversize interface.** Config cobblestone ×1024 in cell 0 and water ×64,000 mB in cell 1: `data get block` shows
   `oversize` with 1,024 cobblestone and 64,000 water; a hopper below pulls cobblestone; config 2,000 cobblestone is
   held to 1,024.
10. **Silicon block and cutter.** `silicon_block` placed and mined with a pickaxe drops itself; in a circuit cutter
    with 100 mB water it gives 9 `ae2:printed_silicon`; tags `#c:storage_blocks/silicon` resolve (`sunrise-ctl` tag
    query).
11. **Fishbig.** Placed facing the player; placed in water it is waterlogged; no menu.
12. **Persistence.** After `kit_relaunch`: link frequencies and Working status, hub ports, tool queues, modifier
    inventories, terminal mode/grid, oversize stock.
13. **Recipes.** `skip` (no recipe-craft command), as earlier slices.

## 8. Findings (recorded, not acted on unless a lane owns it)

- **F-26** Sunrise external nodes join every cable colour (`src/api/mod.rs:55-56`), so the connector's/hub's
  `recolourBlock` grid colour has no grid effect; the blockstate colour (model) is kept. PARITY `deliberate
  difference` unless `ExternalNode` grows a colour.
- **F-27** Upstream's `wireless_connector` screen renders the remote block in a live 3D `WorldDisplay` and can highlight
  it in the world. Sunrise has a world overlay hook (`api::menu::register_world_overlay`, `menu.rs:425`) for the
  highlight, but no off-screen world render for the 129×63 preview: the port draws the remote block's item icon
  (D-6). PARITY `deliberate difference`.
- **F-28** Upstream's `FreqGenerator` used-set is per process; frequencies are random 64-bit values, so a clash between
  worlds is negligible. Ported as is.
- **F-29** The ex crafting terminal's stonecutting/smithing/anvil inputs share the crafting grid slots (D-3), because
  a cable-bus side holds 18 slots (`bus.rs:24`) and separate inputs would need 22. PARITY `deliberate difference`.
- **F-30** Upstream's oversize recipe uses `#expatternprovider:extended_interface` (ex interface block + part); the part
  is D-1, so the recipe names `extendedae:ex_interface`.
- **F-31** No ExtendedAE config file: range 1000, power multiplier 1.0, queue 10, oversize ×16 and the tape whitelist
  are constants (as Slice 1's bus multiplier).
- **F-32** Packing a block uses `mod_api` only; packing a part needs `take_part`/`put_part` (§3.4). Whitelisted
  `ex_*_part` ids are kept in the list for when D-1 ships them.
- **F-33** Smithing mode has no vanilla test without a smithing template in the world fixture; step 7 skips it unless
  stocked.

## 9. Open decisions (recommended option first)

- **D-1 Seam set (API 1.5).** (a) Approve the five seams of §3 behind one serial `eae3d-seam` lane, then five disjoint
  core lanes. (b) Split 3d into 3d-1 (wireless connector/hub/tools, tape, modifier, silicon, fishbig: seams §3.1, §3.3,
  §3.4) and 3d-2 (ex CT, wireless terminals, oversize: seams §3.2, §3.5, §3.6) — smaller reviews, a second seam pass.
- **D-2 Grid link shape.** (a) `report_grid_link` pairs per tick in `net.rs` (an edge in the rebuild, as quantum
  bridges). (b) A `HostKind::WirelessConnector` core variant with the pairing logic inside `net.rs`: ExtendedAE logic
  in AE2's core (rejected in earlier slices).
- **D-3 Ex crafting terminal mode inputs.** (a) Share the crafting grid slots across modes (fits the 18-slot cable-bus
  side; deliberate difference F-29). (b) Keep the 6 mode inputs in part NBT behind virtual menu slots (exact parity;
  a new menu-slot-in-NBT mechanism in core). (c) Ship the ex CT only after the D-1 cable-bus migration.
- **D-4 Oversize storage.** (a) Generic NBT stacks for interfaces with a multiplier > 1 (§3.6), AE2's interface
  unchanged. (b) Move every interface to generic NBT storage (one code path, but changes AE2's saved data — against
  `addon-api.md` §1 rule 4). (c) Cap at 99 a slot — rejected (silent fallback).
- **D-5 Wireless terminal kinds.** (a) `register_item_host` with a base kind (§3.5). (b) Add the two ExtendedAE items to
  `wireless.rs`'s `Kind` by raw id: ExtendedAE ids in AE2's core.
- **D-6 Connector remote preview.** (a) The remote block's item icon plus the world-overlay highlight (F-27). (b) Ask
  Sunrise for an off-screen world render; the screen waits on it.
