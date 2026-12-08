# AdvancedAE — Slice 3 Spec (`aae3`)

This spec covers Slice 3 of the port of pedroksl's **AdvancedAE** (`forge/1.20.1` @ `3137d63403`, version
`1.3.6-1.20.1`, AE2 15.4.9, LGPL-3.0). Slice 3 adds the **Advanced Pattern Providers** (9-slot block, 36-slot block,
9-slot cable-bus part), the two **in-place upgrade items**, the **Advanced Processing Pattern** (a processing pattern
that names the machine face each input goes into) and the handheld **Advanced Pattern Encoder** that assigns those
faces.

Plan node `aae3-spec`. Written on `lane/aae3-spec` from `int/aae2` @ `4312638`. **`int/aae3` branches from `main`
after `aae2` is merged there**: `int/aae2` does not have ExtendedAE slice 2 (`api::hosts::upgrade_host`,
`aimed_host`, `devices::remap_slot`, `bus::swap_part`), which this slice needs (§1.3). The full catalogue is
`../PARITY.md`; `aae1.md` §1's hard rules still apply. The 36-slot part `advanced_ae:adv_pattern_provider_part` stays
**engine-blocked** (`docs/addon-api.md` §6/§7 D-1: a cable bus side holds 18 slots).

## 0. Verified upstream facts

Checked against upstream at `3137d63403`: `common/definitions/AAE{Blocks,Items}.java`,
`common/blocks/{Small,}AdvPatternProviderBlock.java`, `common/entities/{Small,}AdvPatternProviderEntity.java`,
`common/parts/SmallAdvPatternProviderPart.java`, `common/logic/AdvPatternProviderLogic.java`,
`AdvPatternProviderTargetCache.java`, `common/inventory/{AdvPatternProviderReturnInventory,AdvPatternEncoderHost}.java`,
`common/patterns/*.java`, `common/items/{AdvPatternProviderUpgradeItem,AdvPatternProviderCapacityUpgradeItem,
BlockUpgradeItem,AdvPatternEncoderItem}.java`, `gui/patternencoder/AdvPatternEncoderMenu.java`,
`client/gui/{AdvPatternEncoder,SmallAdvPatternProvider,AdvPatternProvider}Screen.java`,
`network/packet/AdvPatternEncoderChangeDirectionPacket.java`, `mixins/{MixinPatternProviderLogic,
MixinPatternEncodingTermMenu}.java`, `api/AAESettings.java`, `assets/ae2/screens/{small_adv_pattern_provider,
adv_pattern_provider,adv_pattern_encoder}.json`, and the generated `assets/advanced_ae/**` and `data/**`.

### 0.1 Ids

| Id | Upstream class | Notes |
|---|---|---|
| `advanced_ae:small_adv_pattern_provider` | `SmallAdvPatternProviderBlock` / `SmallAdvPatternProviderEntity` (`super(…, 9)`) | "Advanced Pattern Provider"; 9 pattern + 9 return slots |
| `advanced_ae:adv_pattern_provider` | `AdvPatternProviderBlock` / `AdvPatternProviderEntity` (36) | "Advanced Extended Pattern Provider"; upstream's creative tab icon |
| `advanced_ae:small_adv_pattern_provider_part` | `PartItem<SmallAdvPatternProviderPart>` (9) | Lang "Advanced Pattern Provider" |
| `advanced_ae:adv_pattern_provider_part` | `PartItem<AdvPatternProviderPart>` (36) | **engine-blocked** (D-1 of `addon-api.md`) |
| `advanced_ae:adv_pattern_provider_upgrade` | `AdvPatternProviderUpgradeItem extends BlockUpgradeItem` | Tooltip `gui.tooltips.advanced_ae.PatternProviderUpgrade` |
| `advanced_ae:adv_pattern_provider_capacity_upgrade` | `AdvPatternProviderCapacityUpgradeItem` | Tooltip `gui.tooltips.advanced_ae.PatternProviderCapacityUpgrade` |
| `advanced_ae:adv_processing_pattern` | `AdvProcessingPatternItem extends ProcessingPatternItem`, `stacksTo(1)` | Decoder `AdvPatternDetailsDecoder` registered with `PatternDetailsHelper.registerDecoder` (`AdvancedAE.java:76`) |
| `advanced_ae:adv_pattern_encoder` | `AdvPatternEncoderItem`, `stacksTo(1)`, `IMenuItem` | Menu `ADV_PATTERN_ENCODER`; also a Curios slot and a hotkey (`key.advanced_ae.pattern_encoder_action`) |

Blocks: `metalProps()`, state `push_direction` (AE2's `PatternProviderBlock.PUSH_DIRECTION`, default `all`) and
`connection_state` (boolean, default false, set to "grid powered" by the entity; **no model or behaviour reads it**:
the generated blockstates have 7 `push_direction` variants only). A wrench sets `push_direction` exactly as AE2's
provider (`setSide`). Grid-connectable sides: all, or all but the push side. Loot: `survives_explosion`, drops itself.

### 0.2 The pattern's data (`AdvPatternEncoding`)

- Root tag `in` / `out`: AE2's processing lists (`GenericStack` compounds, at most 81 and 27).
- Root tag `dir`: a list of `{aekey: <AEKey.toTagGeneric>, dir: Int}`; `dir` is `Direction.get3DDataValue()` (0 down,
  1 up, 2 north, 3 south, 4 west, 5 east) or **-1** for "no face" (the default). Keyed by **input key**, not input
  index (`LinkedHashMap<AEKey, Direction>`).
- `getInputDirections` has `Preconditions.checkArgument(tag.size() <= 9)`; `decode` catches the exception and returns
  null. So a pattern with more than 9 distinct input keys, which the encoder happily writes, is **unusable** upstream
  (D-4).
- Tooltip (`AdvProcessingPatternItem.appendHoverText`): AE2's "Produces:/with:/and" lines, each input followed by
  ` (X)` where X is the first letter of the face's name upper-cased (N, S, E, W, U, D), nothing for no face.

### 0.3 How an Advanced provider pushes (`AdvPatternProviderLogic.pushPattern`, `:370-478`)

1. Refused while the send list is non-empty, the node is inactive or the provider is crafting-locked.
2. Active sides: `host.getTargets()` minus sides whose in-world grid connection is another (adv or AE2) pattern
   provider or an interface on the same grid. (`MixinPatternProviderLogic` makes AE2's providers skip sides touching
   an Advanced provider too.)
3. A crafting machine (`ICraftingMachine`, the molecular assembler) on a side takes the pattern first.
4. Other targets, round-robin. For each: blocking mode checks the **default-face** adapter
   (`containsPatternInput`). Then, **if the pattern is an `AdvPatternDetails` with a non-empty map**,
   `pushInputsDirectionally`: every input list's first key gets the adapter of the same neighbour on face
   `dir` (or the default face for `null`); every list must be accepted (simulated insert > 0) on its adapter, else
   the directional attempt is dropped. **If the directional attempt fails, the normal attempt follows on the same
   target**: `adapterAcceptsAll` on the default face and all inputs go there.
5. What does not fit goes on the send list with `sendDirection` and (directional push only) the `directionMap`.
   `sendStacksOut` offers each leftover to the face its key maps to, or the default face when that face has no
   adapter.
6. Only an Advanced provider reads directions. An AE2 (or ExtendedAE) provider decodes the item as an ordinary
   `AEProcessingPattern` and pushes everything to the touching face.
7. Upstream bug: `readFromNBT` reads the saved `directionMap` from the key `sendDirection` (a byte) instead of
   `directionMap`, so after a reload leftovers go to the default face. Sunrise persists the faces (§2.3).

### 0.4 Filtered Import (`AAESettings.FILTERED_IMPORT`, default NO)

`AdvPatternProviderReturnInventory`'s filter: with the setting on, the return inventory admits a key only if it is an
output of one of the provider's patterns (`outputCache`, which contains `trackedCrafts`). Items and fluids alike.
Screen button: the fourth on the left toolbar, `AAEIcon.FILTERED_IMPORT_ON` (144, 0) / `_OFF` (160, 0) of
`advanced_ae:textures/guis/states.png` (already ported in slice 1 as `assets/advanced_ae/textures/gui/states.png`);
tooltip `gui.tooltips.advanced_ae.FilteredImport` + `…FilteredImportOn` / `…FilteredImportOff`.

### 0.5 Screens

| Screen | Size, texture | Slots | Labels |
|---|---|---|---|
| `small_adv_pattern_provider` | 176×213, AE2's `guis/pattern_provider.png` | patterns (8, 45) 9 across; returns (8, 97) | title `gui.advanced_ae.AdvPatternProvider` "ME Adv. Pattern Provider" (8, 6); Patterns (8, 34); Return Inventory (8, 86) |
| `adv_pattern_provider` | 176×243, AAE's `ae2:textures/guis/adv_pattern_provider.png` | patterns (8, 42) 4 rows of 9; returns (8, 127) | same title (8, 6); Patterns (8, 31); Return Inventory (8, 116) |
| `adv_pattern_encoder` | 176×204, AAE's `ae2:textures/guis/adv_pattern_encoder.png` | encoded pattern (53, 15); output (107, 15) | `gui.advanced_ae.AdvPatternEncoder` (10, 5) |

Provider toolbar (both): blocking mode, lock crafting mode, show in pattern access terminal, filtered import; priority
tab (154, 0); lock reason widget (5, 15). The 36-slot layout is ExtendedAE's `ex_pattern_provider` layout exactly.

Encoder list: rows of 18 from (20, 35), at most 4 visible, AE2 `Scrollbar.SMALL` at (149, 35). A row is the input's
icon at (+1, +1) then 7 buttons 13×15, x = 20 + 1 + 18 + (col + 1)·2 + col·13: any, N, E, S, W, U, D
(`textures/guis/{any,north,east,south,west,up,down}_button.png`, 16×16), the selected one ringed by
`selection_ring.png` (32×32 sheet, 15×17 region). A row's background is the texture's slot frame at (7, 121, 18, 18).

### 0.6 The encoder's behaviour (`AdvPatternEncoderMenu`, `AdvPatternEncoderHost`)

- Use (either hand) opens the menu from the hand; the item also opens from an inventory slot (hotkey, Curios).
- Two slots, kept **on the encoder item** (`inOutInventory`): 0 takes any encoded pattern, 1 is output-only.
- Pattern put in slot 0 (and slot 1 empty): decoded; only processing patterns continue. The row list is the distinct
  input keys in first-occurrence order of the sparse inputs, each with its current face (none for an AE2 pattern).
  Output = a copy if it is already advanced, else a new advanced pattern with the same inputs, outputs and an
  all-`null` map.
- Slot 0 emptied: output cleared. Output taken (slot 1 emptied): **slot 0 is cleared too** (the input is consumed).
- Direction button: client sends `(AEKey, Direction|null)`; the server re-encodes the output with that key's face
  changed and sends the new list back.
- `MixinPatternEncodingTermMenu`: re-encoding a processing pattern in AE2's encoding terminal while the encoded-pattern
  slot holds an advanced pattern keeps the faces of inputs still present and writes an advanced pattern.

### 0.7 Upgrades (`useOn`, effectively sneak-use: a provider's `onActivated` opens its menu otherwise)

| Item | On | Becomes |
|---|---|---|
| `adv_pattern_provider_upgrade` | `ae2:pattern_provider` block | `small_adv_pattern_provider` |
| | ExtendedAE `ex_pattern_provider` block | `adv_pattern_provider` |
| | `ae2:cable_pattern_provider` part | `small_adv_pattern_provider_part` |
| | ExtendedAE `ex_pattern_provider_part` | `adv_pattern_provider_part` (blocked here; the EAE part isn't ported either) |
| `adv_pattern_provider_capacity_upgrade` | `small_adv_pattern_provider` block | `adv_pattern_provider` |
| | `small_adv_pattern_provider_part` | `adv_pattern_provider_part` (blocked) |

Contents move by `serializeNBT`/`deserializeNBT` (blocks) or `writeToNBT`/`readFromNBT` (parts); shared block-state
properties are copied; the item shrinks by one (creative too).

### 0.8 Recipes, tags, lang

| File | Recipe | Sunrise |
|---|---|---|
| `smalladvpatpro` | shaped `PR`/`EL`: P `ae2:pattern_provider`, R redstone, E ender pearl, L `ae2:logic_processor` → small block | ship |
| `smalladvpatpro2` | shapeless small part → small block | ship |
| `smalladvpatpropart` | shapeless small block → small part | ship |
| `eaeadvpatpro` | `forge:conditional` on `expatternprovider`; shaped `PR`/`EL` with P = ex provider → 36 block | ship as plain shaped with `extendedae:ex_pattern_provider` (ExtendedAE is in `RELEASED`) |
| `smallappupgrade` | shaped `IR`/`EL`, I `#forge:ingots` → `adv_pattern_provider_upgrade` | ship, `#c:ingots` |
| `largeappupgrade` | shaped `IC`/`CE`, I `#forge:ingots`, C `ae2:capacity_card`, E `ae2:engineering_processor` → capacity upgrade | ship, `#c:ingots` |
| `advpartenc` | shaped `QRQ`/`RER`/`QRQ`, Q charged certus, R redstone, E engineering processor → encoder | ship |
| `advpatpro2`, `advpatpropart` | 36 part ↔ 36 block | engine-blocked (36 part) |

There is no recipe for `adv_processing_pattern`: it only comes out of the encoder. Tags: `advanced_ae:adv_pattern_provider`
(items) and `ae2:pattern_provider` (items) each list the 4 provider ids (Sunrise: the 3 shipped);
`minecraft:mineable/pickaxe` lists the two blocks. Lang (en_us): `block.advanced_ae.{small_adv_pattern_provider,
adv_pattern_provider}`, `item.advanced_ae.{small_adv_pattern_provider_part, adv_pattern_provider_upgrade,
adv_pattern_provider_capacity_upgrade, adv_processing_pattern, adv_pattern_encoder}`, `gui.advanced_ae.{AdvPatternProvider,
AdvPatternEncoder}`, `gui.tooltips.advanced_ae.{FilteredImport, FilteredImportOn, FilteredImportOff,
PatternProviderUpgrade, PatternProviderCapacityUpgrade}`.

### 0.9 Assets (all AdvancedAE's own, LGPL-3.0; nothing from AE2AddonLib)

- Block textures `textures/block/{small_,}adv_pattern_provider{,_alt,_back,_front}.png` (8); models `block/X` =
  `cube_all`, `block/X_oriented` = `cube_bottom_top` (bottom `_back`, side `_alt`, top `_front`); blockstate 7
  `push_direction` variants (copy verbatim).
- Part textures `textures/block/part/small_adv_pattern_provider{,_back,_sides}.png` (3). Upstream's part model parents
  `ae2:part/pattern_provider_base`; in Sunrise the equivalent is `ae2:block/hz_part/cable_pattern_provider` (same
  texture variables `front`, `back`, `sides`, `particle`, `sidesStatus`).
- Item textures `textures/item/{adv_pattern_encoder,adv_pattern_provider_upgrade,
  adv_pattern_provider_capacity_upgrade,adv_processing_pattern}.png` (`adv_pattern_encoder_curio.png` is Curios-only).
- GUI: `assets/ae2/textures/guis/{adv_pattern_provider,adv_pattern_encoder}.png` (AAE files placed in AE2's
  namespace upstream; Sunrise puts them under `advanced_ae`, as slice 1 did with `reaction_chamber.png`),
  `textures/guis/{any,north,east,south,west,up,down}_button.png` and `selection_ring.png`.
- Not copied: upstream's overrides of AE2's own `assets/ae2/models/{item/cable_pattern_provider,
  part/pattern_provider_base}.json` (they restyle AE2's part, not AAE's).

## 1. Seam check (Sunrise side, `int/aae2` @ `4312638` unless marked `main`)

The brief named `src/patterns.rs`, `src/provider.rs`, `src/craft.rs` and `src/api/patterns.rs`: **none exist**. The
pattern code is in `src/autocraft.rs` (decode, providers, push), `src/encoder.rs` (encoding terminal),
`src/crafting.rs` (`Pattern`, planner) and `src/api/hosts.rs` (the extension seam).

### 1.1 What already exists

| Need | Where | Verdict |
|---|---|---|
| Register a pattern item AE2 decodes | `PatternExtension` + `register_pattern_extension`, `src/api/hosts.rs:478-505` | Exists (API 1.0, frozen) |
| Providers take and decode it | `is_pattern` `src/autocraft.rs:80-83`; `decode` treats it as processing `:202` | Wired |
| Per-input face | `hosts::input_face` `src/api/hosts.rs:630-637`, called at `src/autocraft.rs:867` (simulate) and `:884` (modulate) with `f` = the face the provider touches | Wired, **but wrong semantics** (§1.2) |
| N-slot provider blocks and 9-slot parts | `HostKind::PatternProvider{slots}` / `PatternProviderPart{slots}` `src/api/hosts.rs:242-260`; return slots `n..n+9` `src/lib.rs:282-292`; fluid return tanks `src/lib.rs:392-398`; `provider_tick` `src/autocraft.rs:2147` | Exists (ExtendedAE uses it: `src/addons/extendedae/provider/mod.rs`) |
| A custom provider screen | `HostSpec::with_menu` + `r.register_menu_screen`, the AE2 button ids `api::menu::PROVIDER_*` `src/api/menu.rs:27-31` | Exists |
| In-place upgrade | `main`: `api::hosts::upgrade_host` (`src/api/hosts.rs:456`), `aimed_host` (`:492`), `devices::swap_block` + `remap_slot` (patterns stay, returns `9..18` → `36..45`), `bus::swap_part` (`src/bus.rs:1443`) | Exists on `main` only; ExtendedAE's `src/addons/extendedae/upgrades/mod.rs` is the template |
| Blockless item menu with owned slots and button events | `PlayerRef::open_mod_menu`, `ModMenuOpen`, `menu_part` (`menu_clicked`, `menu_button`, `menu_removed`), menu JSON `owned_slots`; template `src/knife.rs` | Exists in mod_api; no AE2 seam needed |
| Screen scrolling for the encoder list | `api::menu::register_screen_scroll` `src/api/menu.rs:200` | Exists |

### 1.2 Gaps the seam must close

| # | Gap | Evidence |
|---|---|---|
| G1 | **Every** provider applies `input_face`; upstream only an Advanced provider does (§0.3.6). An AE2 provider holding an advanced pattern must push it plain. | `src/autocraft.rs:867,884` pass no provider; `hosts::input_face` has no provider argument |
| G2 | No fallback: a refused directional push skips the machine (`continue`), upstream then tries all inputs on the default face of the same machine (§0.3.4). | `src/autocraft.rs:861-877` |
| G3 | The send list forgets faces: `flush_sends` derives one face from the positions, upstream re-targets each leftover to its key's face. | `State::send` type `src/autocraft.rs:333`; `flush_sends` `:766-786`; saved as `"x y z\n<n> <key>…"` in `provider_tick` `:2200-2240` |
| G4 | No Filtered Import: no setting, button id, data slot or admission rule on return slots. Items can be filtered through `BlockEntityPart::can_place_item` (today only the drive answers it, `src/devices.rs:984`). **Fluids cannot**: the pinned SDK has no tank-fill admission hook (`sunrise-mod-vocab/src/hooks/` has `can_place_item` only). | as cited |
| G5 | The addon cannot read or re-tag an AE2-encoded pattern: `autocraft::pattern_lists` (`:155`), `pattern_stack_subs` (`:128`) and `pattern_tooltip` (`:232`) are `pub(crate)`; AE2's pattern look (`PatternLook`, shift shows the output) is registered only for the four AE2 ids (`src/encoder.rs:1444`). | as cited |
| G6 | The encoding terminal always writes `ae2:processing_pattern` (`src/encoder.rs:589`), so re-encoding over an advanced pattern loses its faces (§0.6 last point). | as cited |

Not gaps (pre-existing, recorded as findings F-1..F-3, not acted on): `targets` ignores `push_direction`
(`src/autocraft.rs:597-602`); the wrench handles only `ae2:pattern_provider` (`src/wrench.rs:452`); the pattern access
terminal shows AE2's provider icon for variants (`src/access_term.rs:179`).

### 1.3 Branching

`main` is `API_VERSION (1, 2)` with ExtendedAE slice 2's `upgrade_host`/`aimed_host` added without an amendment
(F-4); `int/aae2` is `(1, 3)` (§11 `fluids`). After `aae2` merges into `main`, `aae3-seam` bumps to **`(1, 4)`** and
adds `docs/addon-api.md` **§12 Amendment aae3**.

## 2. Lane `aae3-seam` (lands on `int/aae3` first; every other lane branches after it)

**Owns:** `src/api/hosts.rs`, `src/api/menu.rs` (one const), `src/api/mod.rs` (version line), `src/autocraft.rs`,
`src/devices.rs` (`can_place_item`), `src/bus.rs` (return-slot admission on a cable bus side only),
`src/encoder.rs` (`register_parts`, processing encode), `docs/addon-api.md` (§12), `src/addons/advanced_ae/wire.rs`
(additions), `src/addons/advanced_ae/mod.rs` (no change unless `wire` needs re-export).

### 2.1 `HostSpec` gains the advanced provider logic (G1, G4)

```rust
// src/api/hosts.rs, HostSpec (non_exhaustive, so additive):
/// AdvancedAE's AdvPatternProviderLogic: reads pattern extensions' input faces when it pushes, and has the
/// Filtered Import setting. Pattern providers (block or part) only.
pub advanced: bool,
pub fn with_advanced_logic(self) -> Self { Self { advanced: true, ..self } }
```

`validate_host_spec` refuses `advanced` on any kind but `PatternProvider`/`PatternProviderPart`. Crate-internal:
`pub(crate) fn is_advanced(block: &str) -> bool`, and `input_face` becomes
`input_face(provider: &str, definition, input, key, default)`, returning `default` unless `is_advanced(provider)`.

### 2.2 Directional push with fallback (G1, G2): `CpuNet::push_pattern`, `src/autocraft.rs:858-903`

For each machine `(q, f)` (order and blocking check `holds_input(q, f, …)` unchanged):

1. If `is_advanced(&prov.block)` and the pattern is an extension's (`hosts::pattern_item(def.id()).is_some()`):
   faces `face[j] = input_face(&prov.block, &def, j, k, f)`. Simulate every input into `(q, face[j])`; if every one
   inserts > 0, modulate the same way, leftovers go on the send list with their `face[j]`, success.
2. Otherwise (or when step 1 refused): today's all-on-`f` attempt, leftovers with face `f`.

The extension's `input_face` is called with the pattern's key; AdvancedAE answers by key, as upstream.

### 2.3 Faces on the send list (G3)

- `State::send: HashMap<Loc, (Pos, Vec<(AeKey, i64, Direction)>)>`. `flush_sends` inserts each entry at its own face.
  When `insert_into` finds no item or fluid handler on that face, the entry goes to the default face (upstream's
  `newAdapter != null` rule).
- Saved line format becomes `"<n> <key> <face>"`; `<face>` is a lower-case `Direction` name. A line with two tokens
  (saves from before) reads as the default face. `key_to_string` never contains a space (`src/cells.rs:118-124`).

### 2.4 Filtered Import (G4)

- `src/autocraft.rs`: `PP_FILTERED_IMPORT = ENC | 37` (35 and 36 are `access_term`'s). `menu_button` toggles NBT
  `filtered` on an advanced provider only. `provider_tick` grows `fields.data` to 5 for an advanced provider and sets
  `data[4] = filtered`.
- `src/api/menu.rs`: `pub const PROVIDER_FILTERED_IMPORT: i32 = crate::autocraft::PP_FILTERED_IMPORT;` and its
  assertion in the existing test.
- `src/devices.rs:984` `can_place_item`: for an advanced provider block with `filtered = 1` and `slot` in its return
  range `n..n+9`, `Some(admits)` where `admits` is true iff the offered stack's item and components equal an output of
  one of the patterns in slots `0..n` (read with `pattern_lists`, no Host). Same rule in `src/bus.rs` for a cable bus
  side whose part is an advanced provider (slot `side * 18 + 9 + i`).
- Fluid return tanks stay unfiltered: **engine-blocked**, PARITY row (D-3). Not a silent fallback: the row and the
  button's tooltip line say "items only".

### 2.5 Pattern access for the addon (G5), in `src/api/hosts.rs` "Processing-pattern extensions"

```rust
/// The encoded lists of any pattern item AE2 decodes (AE2's or an extension's): inputs and outputs as written,
/// in order, merged by key. None for anything else. (AEProcessingPattern.getSparseInputs/Outputs, condensed.)
pub fn pattern_lists(stack: &ItemStack) -> Option<(Vec<(AeKey, i64)>, Vec<(AeKey, i64)>)>;
/// The same encoded pattern as another pattern item (an extension's, or AE2's processing pattern): AE2's data is
/// copied, every other custom data key of `stack` is dropped. None unless both are processing pattern items.
pub fn retag_pattern(host: &dyn Host, stack: &ItemStack, to: &str) -> Option<ItemStack>;
/// AE2's pattern tooltip lines (EncodedPatternItem.appendHoverText), one per output then input, in order.
pub fn pattern_tooltip(host: &dyn ClientHost, stack: &ItemStack) -> Vec<String>;
```

AE2's `register_parts` (`src/encoder.rs:1443-1448`) runs before addons register, so it cannot see extension items.
The seam adds `pub fn register_pattern_look(r: &mut dyn Registrar, item: &'static str)`, which puts `PatternLook`
on `item`; the addon calls it with `ADV_PATTERN` from its `register` hook.

### 2.6 Re-encoding keeps the extension (G6)

`PatternExtension` gains a defaulted method (additive to the frozen trait):

```rust
/// The encoding terminal re-encodes a processing pattern while `previous` (this extension's item) sits in its
/// encoded-pattern slot: return the new item, or None for AE2's plain processing pattern.
fn reencode(&self, host: &dyn Host, previous: &ItemStack, encoded: &ItemStack) -> Option<ItemStack> { None }
```

`src/encoder.rs` `encode` (`:672-695`): when slot 2 holds an extension's item and the mode is processing, the made
`ae2:processing_pattern` is passed to `reencode`; `Some` replaces it.

### 2.7 Wire additions (`src/addons/advanced_ae/wire.rs`)

```rust
pub(crate) const SMALL_PROVIDER: &str = "advanced_ae:small_adv_pattern_provider";
pub(crate) const PROVIDER: &str = "advanced_ae:adv_pattern_provider";
pub(crate) const SMALL_PROVIDER_PART: &str = "advanced_ae:small_adv_pattern_provider_part";
pub(crate) const PROVIDER_UPGRADE: &str = "advanced_ae:adv_pattern_provider_upgrade";
pub(crate) const CAPACITY_UPGRADE: &str = "advanced_ae:adv_pattern_provider_capacity_upgrade";
pub(crate) const ADV_PATTERN: &str = "advanced_ae:adv_processing_pattern";
pub(crate) const ENCODER: &str = "advanced_ae:adv_pattern_encoder";
pub(crate) const SMALL_PROVIDER_MENU: &str = "advanced_ae:small_adv_pattern_provider";
pub(crate) const PROVIDER_MENU: &str = "advanced_ae:adv_pattern_provider";
pub(crate) const PART_MENU: &str = "advanced_ae:small_adv_pattern_provider_part";
pub(crate) const ENCODER_MENU: &str = "advanced_ae:adv_pattern_encoder";
pub(crate) const D_FILTERED: usize = 4;           // provider menus: data slot 4
pub(crate) const ENC_IN: usize = 0;               // encoder menu slots
pub(crate) const ENC_OUT: usize = 1;
/// Encoder button: `row * 7 + col`, col 0 = no face, 1..=6 = N, E, S, W, U, D (upstream's button order).
pub(crate) const ENC_COLS: [Option<mod_api::Direction>; 7];
pub(crate) fn enc_button(row: usize, col: usize) -> i32;
pub(crate) fn enc_decode(id: i32) -> Option<(usize, usize)>;

/// The pattern's faces: custom data key `advanced_ae:dirs`, a list of `{key: String (api::storage::key_to_string),
/// dir: Int (-1, or 0..=5 as Direction.get3DDataValue)}`, in row order.
pub(crate) const DIRS_KEY: &str = "advanced_ae:dirs";
pub(crate) fn read_dirs(stack: &mod_api::ItemStack) -> Vec<(AeKey, Option<mod_api::Direction>)>;
pub(crate) fn write_dirs(stack: &mut mod_api::ItemStack, dirs: &[(AeKey, Option<mod_api::Direction>)]);
/// The same from a pattern key's components (hex of the item's component patch, `AeKey::components`), for the
/// push path, which has no Host. Cached by the components string.
pub(crate) fn dirs_of_key(definition: &AeKey) -> std::sync::Arc<Vec<(AeKey, Option<mod_api::Direction>)>>;
/// The row list (§0.6): `pattern_lists` inputs' distinct keys in order, each with its face from `dirs`.
pub(crate) fn rows(stack: &mod_api::ItemStack) -> Vec<(AeKey, Option<mod_api::Direction>)>;
```

### 2.8 Seam tests

- `hosts`: `with_advanced_logic` refused on an interface/bus; `input_face("ae2:pattern_provider", …)` is the default
  for a registered extension, the extension's face for an advanced host.
- `autocraft` (test net as `xlink_craft_tests`): a machine taking item A only on `Up` and B only on `North`; advanced
  provider + directional pattern pushes A up and B north; AE2 provider + same pattern refuses (both on the touching
  face); a pattern whose face is refused falls back to the touching face; send-list leftovers keep their face and
  survive `provider_tick`'s save/load; an old two-token line loads with the default face.
- Filtered Import: the admission answer for an output, a non-output, a pattern slot, and with the setting off.
- `wire`: `read_dirs(write_dirs(x)) == x`; `dirs_of_key` agrees with `read_dirs`; `enc_decode(enc_button(r, c))`
  round-trips for `r < 81, c < 7`; the menu ids are distinct.
- `docs/addon-api.md` §12 lists `HostSpec::advanced`/`with_advanced_logic`, `pattern_lists`, `retag_pattern`,
  `pattern_tooltip`, `register_pattern_look`, `PatternExtension::reencode`, `menu::PROVIDER_FILTERED_IMPORT`, with
  their Java mirrors (`AdvPatternProviderLogic`, `PatternDetailsHelper`, `EncodedPatternItem.appendHoverText`,
  `PatternEncodingTermMenu.encodeProcessingPattern`, `AAESettings.FILTERED_IMPORT`).

## 3. Cross-lane contract

`aae3-integrate` adds `pub(crate) mod pattern; pub(crate) mod provider; pub(crate) mod upgrades; pub(crate) mod
encoder;` to `src/addons/advanced_ae/mod.rs` and calls each `register(r, cx)` from `register_slice3`. Lanes read only
`wire` and `crate::api::…`. No lane calls another lane's module.

```rust
// crate::addons::advanced_ae::pattern   (src/addons/advanced_ae/pattern/mod.rs)
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
// crate::addons::advanced_ae::provider  (src/addons/advanced_ae/provider/{mod.rs,screen.rs})
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
// crate::addons::advanced_ae::upgrades  (src/addons/advanced_ae/upgrades.rs)
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
// crate::addons::advanced_ae::encoder   (src/addons/advanced_ae/encoder/{mod.rs,screen.rs})
pub(crate) fn register(r: &mut dyn mod_api::Registrar, cx: &mod_api::RegistrationContext);
pub(crate) fn forget_all();          // sessions, called from the addon's server-stop hook
```

## 4. Lanes (parallel after `aae3-seam`)

### 4.1 `aae3-pattern`: `src/addons/advanced_ae/pattern/mod.rs` (new)

- `struct AdvPattern; impl PatternExtension`: `item() = ADV_PATTERN`, `processing() = true`,
  `input_face(def, _, key, default)`: `dirs_of_key(def)`'s face for `key`, else `default`;
  `reencode(previous, encoded)`: `retag_pattern(encoded, ADV_PATTERN)` with `write_dirs` keeping the faces of
  `previous` whose keys are still inputs; None when no face survives (upstream: `!newDirMap.isEmpty()`).
- `register`: `register_pattern_extension(&ADV)`, `register_pattern_look(r, ADV_PATTERN)`, and an `ItemPart` whose
  tooltip is `pattern_tooltip` with ` (X)` appended to each input line that has a face (§0.2).
- **Tests:** faces by key; unknown key → default; `reencode` keeps, drops and returns None per the rule; the
  tooltip suffix letters for all six faces.

### 4.2 `aae3-provider`: `src/addons/advanced_ae/provider/{mod.rs,screen.rs}` (new)

- `register_host` ×3, all `.with_advanced_logic()`:
  `HostSpec::new(SMALL_PROVIDER, PatternProvider{slots: 9}).with_menu(SMALL_PROVIDER_MENU)`,
  `HostSpec::new(PROVIDER, PatternProvider{slots: 36}).with_menu(PROVIDER_MENU)`,
  `HostSpec::new(SMALL_PROVIDER_PART, PatternProviderPart{slots: 9}).with_menu(PART_MENU)`. Panic on error.
- Screens per §0.5: the 36-slot one is `src/addons/extendedae/provider/mod.rs`'s layout and drawing with
  `advanced_ae:gui/adv_pattern_provider`; the 9-slot ones are `src/craft_screens.rs:298-317`'s (texture
  `ae2:gui/pattern_provider`, 176×213, patterns at y 45, returns at y 97, inventory at 131). Title
  `gui.advanced_ae.AdvPatternProvider`. Toolbar 4 buttons: the 3 AE2 ids plus `PROVIDER_FILTERED_IMPORT` at
  (-18, 68), icon `advanced_ae:gui/states` (144, 0) on / (160, 0) off from `data[D_FILTERED]`; priority tab. No lock
  reason widget (Sunrise's AE2 provider screen has none either; PARITY row).
- **Tests:** the three specs; 18 / 45 slot layouts at upstream positions, disjoint, above the inventory; toolbar
  clicks give the four ids.

### 4.3 `aae3-upgrades`: `src/addons/advanced_ae/upgrades.rs` (new)

ExtendedAE's `upgrades/mod.rs` on `main`, with `target(item, current, side)` per §0.7 (ExtendedAE's block id
`crate::addons::extendedae::EX_PATTERN_PROVIDER_BLOCK`; the 36 part rows give None). Sneak-use only; one item used
unless creative. **Note:** upstream shrinks in creative too; this lane follows ExtendedAE's Sunrise behaviour (keeps it
in creative) for consistency (D-6). **Tests:** every row of §0.7, AE2/EAE/AAE ids that are not targets, wrong side
form (block vs part).

### 4.4 `aae3-encoder`: `src/addons/advanced_ae/encoder/{mod.rs,screen.rs}` (new)

Template `src/knife.rs` (blockless mod menu, owned slots, session per player, slot lock, close when the item moves).

- `ItemPart` on `ENCODER`: use opens `ENCODER_MENU` (`ModMenuOpen`, title `gui.advanced_ae.AdvPatternEncoder`).
- Slots live on the encoder item, custom data `advanced_ae:encoder` `{in, out}` (upstream `inOutInventory`): loaded
  into the menu on open, written back on every slot change.
- Menu rules (§0.6): slot 0 takes `ae2:processing_pattern` or `ADV_PATTERN` (another encoded pattern goes in and
  produces nothing, as upstream); on put: output = a copy if advanced, else `retag_pattern(…, ADV_PATTERN)` with
  `write_dirs(rows with None)`. Slot 0 emptied → output cleared. Output taken → slot 0 cleared.
- Button `enc_button(row, col)`: validated (`api::menu::rate_ok`, row < rows), output re-written with that row's face.
  No payload: the client reads the rows from the output slot's stack (`wire::rows`), which the menu already syncs.
- Screen (§0.5): 176×204 `advanced_ae:gui/adv_pattern_encoder`, rows from (20, 35), 4 visible, scroll through
  `register_screen_scroll`, scrollbar at (149, 35), 7 button sprites, the ring on the selected one.
- **Tests:** put/take/clear transitions; button decode and bounds; row order is first occurrence; slots survive the
  item round trip.

### 4.5 `aae3-content`: data and assets (no Rust)

- `data/advanced_ae/sunrise/block/{small_adv_pattern_provider,adv_pattern_provider}.json`: as
  `data/extendedae/sunrise/block/ex_pattern_provider.json` (barrel template, `push_direction`).
  `…/small_adv_pattern_provider_part.json`: as `data/ae2/sunrise/block/cable_pattern_provider.json` (shulker template,
  `powered`/`with_channel`/`x_front`, AE2's shapes).
- `data/advanced_ae/sunrise/item/{adv_pattern_provider_upgrade,adv_pattern_provider_capacity_upgrade,
  adv_processing_pattern,adv_pattern_encoder}.json` (`stacksTo(1)` for the pattern and encoder).
- `data/advanced_ae/sunrise/menu/`: `small_adv_pattern_provider.json` and `small_adv_pattern_provider_part.json`
  `{slots: 18, data_slots: 5}`, `adv_pattern_provider.json` `{slots: 45, data_slots: 5}`, `adv_pattern_encoder.json`
  `{slots: 2, owned_slots: [1, 1]}`.
- Blockstates and models per §0.9; part blockstate = AE2's `cable_pattern_provider.json` multipart with the main
  model `advanced_ae:block/part/small_adv_pattern_provider` (parent `ae2:block/hz_part/cable_pattern_provider`,
  AAE textures) and AE2's status models; item model parents `ae2:block/hz_part/cable_pattern_provider_item`.
- `assets/advanced_ae/items/*.json` for the 7 items; loot tables for the 2 blocks; textures per §0.9 under
  `textures/{block,part,item,gui}`.

### 4.6 `aae3-recipes`: 7 files in `data/advanced_ae/recipe/` (§0.8), plus `src/addons/advanced_ae/recipes/tests.rs`
assertions that each parses and names only registered ids.

## 5. Integration (`aae3-integrate`)

`mod.rs` wiring (§3); lang (§0.8); creative tab: add the 7 ids and set the icon to `advanced_ae:adv_pattern_provider`
(PARITY's integration row leaves deliberate difference); tags `advanced_ae:adv_pattern_provider`,
`ae2:pattern_provider` (items) and `minecraft:mineable/pickaxe` plus AE2-Sunrise's `ae2:cable_connects_*` block tags
for both blocks; README; PARITY rows (§7); `NOTICE` lists the copied files.

## 6. In-game tests (`aae3-ingame`: `tests/addons/advanced_ae/ingame.sh`, `WORLD=AE2TestAAE3`)

Fixture: a powered grid with a controller, a creative energy cell, a drive with an item cell, and a furnace whose
north face touches the provider (furnace: top = input slot, sides = fuel, bottom = output only).

1. **Blocks, part, items render.** The 2 blocks (all 7 `push_direction` states), the part on a cable, the 7 items in
   the HUD: no missing-texture pixels.
2. **Small provider.** Open: title "ME Adv. Pattern Provider", 18 container slots, 4 toolbar buttons and the priority
   tab; an AE2 processing pattern crafts through a chest beside it.
3. **Directional push.** Encode (encoder, step 7) `iron_ore + coal → iron_ingot` with ore `U`, coal none. Request 1
   ingot: ore lands in the furnace's input slot, coal in its fuel slot, the ingot comes back. The plain AE2 pattern of
   the same recipe in the same provider: ore is refused on the side face, the job stays waiting. The advanced pattern
   in an AE2 `ae2:pattern_provider` in the same spot: also waits (§0.3.6).
4. **Send list keeps faces.** Request 80 ingots with the ore pattern (64 fit): the rest of the ore reaches the input
   slot, never the fuel slot; repeat across `kit_relaunch` mid-send.
5. **Blocking mode** with the directional pattern: no second push while ore is still in the furnace.
6. **Filtered Import.** Setting on: a hopper into the provider cannot insert dirt, can insert iron ingot (an output);
   off: dirt goes in. Fluid return tanks: unfiltered (row engine-blocked).
7. **Encoder.** Use opens the screen (title, 2 slots, 4 rows visible). Put the AE2 pattern: the output is an
   `advanced_ae:adv_processing_pattern`; click `U` on the ore row: the output tooltip shows `(U)`. Take it: the input
   is gone. Close and reopen with a pattern left in slot 0: it is still there.
8. **Encoding terminal** re-encode with the advanced pattern in its output slot keeps the ore's `(U)` (G6).
9. **Upgrades.** Sneak-use the provider upgrade on an AE2 provider holding 3 patterns, 2 return items and
   `push_direction=up`: it becomes `small_adv_pattern_provider` with all of them; on an `extendedae:ex_pattern_provider`
   with a pattern in slot 30 → `adv_pattern_provider`, slot 30 kept; on an `ae2:cable_pattern_provider` part → the
   small part. Capacity upgrade on the small block: patterns stay in 0..9, returns move 9..18 → 36..45. Not sneaking:
   the menu opens, the item stays. Survival uses one item.
10. **Pattern access terminal** lists the 9- and 36-slot providers with their slot counts.
11. **Recipes** by crafter: the 7 recipes.
12. **Persistence**: patterns, faces, filtered setting, send list over `kit_relaunch`.

## 7. New PARITY rows

| Row | Status after the slice |
|---|---|
| Advanced Pattern Provider block / Extended block / small part / upgrades / processing pattern / encoder | from the in-game run |
| Directional push, fallback, send list faces | from the run (steps 3, 4) |
| Faces saved with the send list across a reload | deliberate difference (upstream's `readFromNBT` key bug, §0.3.7) |
| Pattern data format (`ae2:pattern` + `advanced_ae:dirs` with key strings) | deliberate difference (Sunrise AE2 patterns are not Java NBT either) |
| More than 9 distinct inputs | deliberate difference if D-4 (a) |
| Filtered Import for fluid returns | engine-blocked (no SDK tank admission hook) |
| Lock reason widget on the provider screens | missing (Sunrise's AE2 provider screen has none) |
| `connection_state` block property | deliberate difference: not declared (no model or rule reads it) |
| Encoder hotkey / Curios slot | missing / engine-blocked (Curios) |
| Advanced Extended part, `advpatpro2`, `advpatpropart` | engine-blocked (D-1) |
| Wrench on the advanced providers | engine-blocked (F-2 of `eae1`) |

## 8. Lane order and ownership

| Lane | After | Owns |
|---|---|---|
| `aae3-seam` | `main` with `aae2` merged | §2's files |
| `aae3-pattern` | seam | `src/addons/advanced_ae/pattern/**` |
| `aae3-provider` | seam | `src/addons/advanced_ae/provider/**` |
| `aae3-upgrades` | seam | `src/addons/advanced_ae/upgrades.rs` |
| `aae3-encoder` | seam | `src/addons/advanced_ae/encoder/**` |
| `aae3-content` | `main` (no code dependency) | §4.5's data and assets |
| `aae3-recipes` | `main` | 7 recipe files, `recipes/tests.rs` |
| `aae3-integrate` | all of the above | `mod.rs`, lang, tags, creative tab, README, PARITY, NOTICE |
| `aae3-ingame` | integrate | `tests/addons/advanced_ae/ingame.sh`; PARITY statuses from evidence |

## 9. Findings

- **F-1** `targets` ignores `push_direction` (`src/autocraft.rs:597-602`): every block provider, AE2's included, pushes
  to all six sides even after a wrench sets one. Pre-existing core bug; it also affects the advanced blocks. Not in
  this slice's scope.
- **F-2** The wrench handles only `raw == "ae2:pattern_provider"` (`src/wrench.rs:452`), so the advanced (and
  ExtendedAE) providers can't be wrenched (as `eae1` F-2).
- **F-3** The pattern access terminal's icon for any provider variant is AE2's (`src/access_term.rs:179`); upstream
  shows the advanced block (`getTerminalIcon`).
- **F-4** ExtendedAE slice 2 added `upgrade_host` and `aimed_host` to the public API on `main` with no
  `docs/addon-api.md` amendment and no `API_VERSION` bump.
- **F-5** The brief's `src/patterns.rs`, `src/provider.rs`, `src/craft.rs`, `src/api/patterns.rs` do not exist (§1).
- **F-6** Upstream writes advanced patterns with more than 9 distinct inputs that it then cannot decode (§0.2).

## 10. Open decisions (recommended option first)

- **D-1 Where faces are honoured.**
  - (a) Only on providers registered `with_advanced_logic()`; AE2 and ExtendedAE providers push advanced patterns
    plain (upstream, §0.3.6). Needs §2.1.
  - (b) Keep today's hook: every provider honours faces. Simpler, but an AE2 provider would behave unlike Java.
- **D-2 Refused directional push.**
  - (a) Fall back to all inputs on the touching face of the same machine (upstream, §2.2).
  - (b) Skip the machine (today). Patterns whose faces are wrong for one machine would then never push there.
- **D-3 Filtered Import.**
  - (a) Items through `can_place_item` now; fluid returns engine-blocked with a PARITY row and an SDK request for a
    tank admission hook.
  - (b) Defer the whole setting until the SDK has the hook (no 4th button; row missing).
- **D-4 More than 9 distinct inputs.**
  - (a) No cap: such advanced patterns work (deliberate difference; upstream's would be unusable).
  - (b) The encoder refuses them (output stays empty), matching what upstream can use.
- **D-5 Re-encoding in AE2's encoding terminal (G6).**
  - (a) Ship `PatternExtension::reencode` in the seam (a defaulted method, additive to the frozen trait).
  - (b) Leave it out; re-encoding writes a plain AE2 pattern and the row is missing.
- **D-6 Upgrade item in creative.**
  - (a) Keep it, as ExtendedAE's Sunrise upgrades do.
  - (b) Use one, as upstream's `shrink(1)` does.
- **D-7 Encoder slot storage.**
  - (a) On the encoder item (`advanced_ae:encoder`), as upstream's `inOutInventory`.
  - (b) Give slot 0 back on close, as the quartz knife does. Simpler, but a pattern left in the encoder would leave it.
