# AdvancedAE — Slice 2 Spec (`aae2`)

This spec covers Slice 2 of the port of pedroksl's **AdvancedAE** (`forge/1.20.1` @ `3137d63403`, version
`1.3.6-1.20.1`, AE2 15.4.9, LGPL-3.0). Slice 2 adds the **Quantum Infusion** fluid and its bucket, the quantum
materials (dust, alloy, plate, shattered singularity, press, printed circuit, processor, storage component), the
quantum alloy block and its stairs, wall and slab, and every recipe that makes them: 5 reaction recipes (one with a
**fluid output**), 5 inscriber recipes and 9 crafting and stonecutting recipes.

Plan node `aae2-spec`. Base: `main` @ `703ffcd` (slice 1 merged, `advanced_ae` in `RELEASED`). The full catalogue
is `../PARITY.md`; slice 1's spec is `aae1.md`, whose hard rules (§1) still apply.

## 0. Verified upstream facts and corrections

These were checked against the upstream source at `3137d63403`: `common/definitions/AAEFluids.java`,
`AAEItems.java:86-101`, `AAEBlocks.java:34-47`, `common/fluids/QuantumInfusion{Block,Fluid,FluidType}.java`,
`datagen/AAERecipeProvider.java`, the generated `assets/advanced_ae/**` and `data/{advanced_ae,c,forge,minecraft}/**`,
and `src/main/resources/assets/advanced_ae/{blockstates,models,textures}/**`. The Sunrise side was checked against
this repo at `703ffcd` and the pinned SDK's `sunrise-mod-api` (`parts/fluids.rs`, `world/world_fluid.rs`,
`block/fluid_model.rs`, `hooks/register_fluid_models.rs`, `hooks/contained_fluid.rs`) and `surface.json`.

### 0.1 The fluid

| Fact | Upstream | Sunrise |
|---|---|---|
| Ids | AddonLib `FluidRegistry.fluid("quantum_infusion")`: source `advanced_ae:quantum_infusion_source`, flowing `…_flowing`, block `…_block`, bucket `…_bucket` (the constants in `src/addons/advanced_ae/mod.rs:17-20`) | Same ids, from `r.declare_world_fluid("advanced_ae:quantum_infusion_source", WorldFluid { flowing, block, bucket_item, .. })` (§3) |
| Fluid type | `QuantumInfusionFluidType extends WaterBasedFluidType` (AddonLib): `density(300)`, `viscosity(1000)`, bucket fill/empty sounds `BUCKET_FILL`/`BUCKET_EMPTY`, `tintColor = 0xFF7362D3`, `canConvertToSource` false | Look `data/advanced_ae/sunrise/fluid/quantum_infusion_source.json`: `density` 300, `viscosity` 1000, `tint` 4285752019 (= `0xFF7362D3`); `WorldFluid.source_conversion = false`. Temperature 300 and light 0 are the defaults, as upstream's |
| Flow | `ForgeFlowingFluid.Properties` with no `tickRate`, `levelDecreasePerBlock` or `slopeFindDistance` set: Forge's defaults 5, 1, 4 | `WorldFluid::default()` is exactly 5, 1, 4 (`world_fluid.rs:28-41`) |
| Textures | `WaterBasedFluidType` draws AddonLib's `ae2addonlib:block/water_still` / `water_flowing` / `water_overlay`, tinted. The block model's particle is `ae2addonlib:block/water_still` | Vanilla's own `minecraft:block/water_still`, `water_flow`, `water_overlay`, tinted by the look (D-2). Nothing from AddonLib, nothing copied |
| Liquid block | `LiquidBlock`, `strength(20)`, `noLootTable`, `replaceable`, `noCollission`, `PushReaction.DESTROY`, `MapColor.COLOR_PURPLE` | The game's generated liquid block. Its properties are the game's, not settable through `WorldFluid` (deliberate difference row, §7) |
| Bucket | AddonLib's bucket item; model `forge:fluid_container`, parent `forge:item/bucket`, fluid the source | `WorldFluid.bucket = true`: the game registers it under `bucket_item`. Item model `neoforge:fluid_container` (§3.3) plus an `ItemPart` answering `contained_fluid` so the mask is tinted |
| Lang | `fluid.advanced_ae.quantum_infusion_source`/`_flowing` "Quantum Infusion", `fluid_type.advanced_ae.quantum_infusion_type`, `block.advanced_ae.quantum_infusion_block` "Quantum Infusion", `item.advanced_ae.quantum_infusion_bucket` "Quantum Infusion Bucket" | All upstream keys, plus `fluid_type.advanced_ae.quantum_infusion_source` (the name a Sunrise-declared fluid type is assumed to carry; `aae2-ingame` §6.6 checks the tank tooltip reads "Quantum Infusion") |

### 0.2 Items and blocks

| Id | Upstream | Sunrise |
|---|---|---|
| `quantum_infused_dust`, `quantum_alloy`, `shattered_singularity`, `quantum_processor_press`, `printed_quantum_processor`, `quantum_processor`, `quantum_storage_component` | `MaterialItem` | `data/advanced_ae/sunrise/item/<id>.json`: `{"template": "minecraft:paper"}`, as AE2's own materials (`data/ae2/sunrise/item/singularity.json`) |
| `quantum_alloy_plate` | `MaterialItem`, `Rarity.EPIC` | `{"template": "minecraft:paper", "rarity": "epic"}` (`mod_api::Item.rarity`, `content_declarations.rs:556`) |
| `quantum_alloy_block` | `AEDecorativeBlock(stoneProps().strength(25, 150).requiresCorrectToolForDrops())` | Template `minecraft:quartz_block` (AE2's stoneProps blocks use it: `data/ae2/sunrise/block/sky_stone_block.json`), `hardness` 25.0, `explosion_resistance` 150.0, `requires_tool` true |
| `quantum_alloy_stairs` | `StairBlock(alloy block state, metalProps())` | Template `minecraft:quartz_stairs`, `hardness` 2.2, `explosion_resistance` 11.0, `sounds` `minecraft:iron_block`, `requires_tool` false. These are AE2's metalProps numbers as `data/ae2/sunrise/block/energy_acceptor.json` (a metalProps block) records them |
| `quantum_alloy_wall` | `WallBlock(metalProps())` | Template `minecraft:cobblestone_wall`, same properties |
| `quantum_alloy_slab` | `SlabBlock(metalProps())` | Template `minecraft:smooth_quartz_slab`, same properties |
| Alloy block model | Blockstate with an `athena:ctm` loader (connected textures when Athena is installed), else `minecraft:block/cube_all` of `quantum_alloy_block` | The plain `cube_all` model, upstream's look without Athena (D-4). The 4 CTM textures are not copied |
| Loot | `createSingleItemTable` + `survives_explosion` for the 4 blocks; none for the liquid block | Same, in the repo's loot form (`data/advanced_ae/loot_table/blocks/reaction_chamber.json`). The slab drops 1 even when double, as upstream's and as AE2's own `sky_stone_slab` |

### 0.3 Recipes

Every file is upstream's `data/advanced_ae/recipes/<name>.json`, converted to 26.x JSON forms (string ingredients,
`result.id`), keeping the name and numbers. `forge:` tags become this repo's `c:` tags:
`forge:dusts/redstone` → `#c:dusts/redstone` (`data/c/tags/item/dusts/redstone.json`), `forge:dusts/ender_pearl` →
`#c:ender_pearl_dusts` (`data/c/tags/item/ender_pearl_dusts.json`, which holds `ae2:ender_dust`).

**Reaction** (`advanced_ae:reaction`, slice 1's format, `aae1.md` §4.1):

| File | Inputs | Fluid | Output | Energy |
|---|---|---|---|---|
| `shatteredsingularity` | 1 `ae2:singularity`, 2 `#c:ender_pearl_dusts`, 2 `ae2:sky_dust` | 100 lava | 2 `advanced_ae:shattered_singularity` | 200 000 |
| `quantum_infusion` | 1 `advanced_ae:quantum_infused_dust` | 4000 water | **1000 mB `advanced_ae:quantum_infusion_source`** (`"#c": "ae2:f"`) | 20 000 |
| `quantum_alloy` | 4 `minecraft:copper_ingot`, 4 `advanced_ae:shattered_singularity`, 4 `ae2:singularity` | 1000 quantum infusion | 1 `advanced_ae:quantum_alloy` | 200 000 |
| `quantum_alloy_plate` | 8 `advanced_ae:quantum_alloy`, 2 `minecraft:netherite_ingot`, 1 `minecraft:nether_star` | 1000 quantum infusion | 1 `advanced_ae:quantum_alloy_plate` | 1 000 000 |
| `quantum_processor_chamber` | 4 `advanced_ae:printed_quantum_processor`, 4 `ae2:printed_silicon`, 4 `#c:dusts/redstone` | 100 water | 4 `advanced_ae:quantum_processor` | 20 000 |

**Inscriber** (`ae2:inscriber`, AE2's format: `data/ae2/recipe/inscriber/logic_processor.json`):

| File | Top | Middle | Bottom | Mode | Result |
|---|---|---|---|---|---|
| `quantum_infused_dust` | — | `advanced_ae:shattered_singularity` | — | `press` | `advanced_ae:quantum_infused_dust` |
| `quantum_processor_press` | `ae2:engineering_processor_press` | `advanced_ae:shattered_singularity` | `ae2:logic_processor_press` | `press` (uses up both presses) | `advanced_ae:quantum_processor_press` |
| `quantum_processor_press_from_iron` | `advanced_ae:quantum_processor_press` | `minecraft:iron_block` | — | `inscribe` | `advanced_ae:quantum_processor_press` |
| `quantum_processor_print` | `advanced_ae:quantum_processor_press` | `advanced_ae:quantum_alloy` | — | `inscribe` | `advanced_ae:printed_quantum_processor` |
| `quantum_processor` | `advanced_ae:printed_quantum_processor` | `#c:dusts/redstone` | `ae2:printed_silicon` | `press` | `advanced_ae:quantum_processor` |

**Crafting and stonecutting** (`category` `misc`; `show_notification` true on the shaped ones, as upstream):

| File | Type | Recipe | Result |
|---|---|---|---|
| `quantum_alloy_block` | shaped | `###`/`###`/`###`, `#` quantum alloy | 1 alloy block |
| `quantum_alloy_from_block` | shapeless | 1 alloy block | 9 quantum alloy |
| `quantum_alloy_block_stair` | shaped | `#  `/`## `/`###`, `#` alloy block | 4 stairs |
| `quantum_alloy_block_wall` | shaped | `###`/`###` | 6 walls |
| `quantum_alloy_block_slab` | shaped | `###` | 6 slabs |
| `quantum_alloy_stairs` | stonecutting | alloy block | 1 stairs |
| `quantum_alloy_wall` | stonecutting | alloy block | 1 wall |
| `quantum_alloy_slab` | stonecutting | alloy block | 2 slabs |
| `quantum_storage_component` | shaped | `PSP`/`CQC`/`PCP`; P `advanced_ae:quantum_processor`, S `ae2:spatial_cell_component_2`, C `ae2:cell_component_256k`, Q `ae2:quartz_vibrant_glass` | 1 storage component |

Every item id above was checked against `assets/ae2/items/` (sky dust, ender dust, singularity, both presses,
printed silicon, spatial component 2, 256k component, vibrant glass) or is vanilla.

**Not in slice 2:**
- `quantum_infused_dust_crushed` (`mekanism:crushing`): engine-blocked, Mekanism is not ported (workstream decision).
- `quantum_processor_print_eae` (`expatternprovider:circuit_cutter`, 1 alloy block + 100 mB water → 9 printed
  circuits): `extendedae:circuit_cutter` does not exist on `main` @ `703ffcd` (`src/addons/extendedae/mod.rs` has no
  constant for it). It ships with the cutter (D-6).

### 0.4 Tags (upstream's generated `data/*/tags`, as 26.x paths `tags/block/` and `tags/item/`)

| Tag | Values |
|---|---|
| `minecraft:mineable/pickaxe` (block) | the 4 alloy blocks |
| `minecraft:needs_iron_tool` (block) | the 4 alloy blocks |
| `minecraft:walls` (block) | `quantum_alloy_wall` |
| `minecraft:stairs` (block, item) | `quantum_alloy_stairs` |
| `minecraft:slabs` (block, item) | `quantum_alloy_slab` |
| `c:storage_blocks/quantum_alloy` (block, item) | `quantum_alloy_block`; and `#c:storage_blocks/quantum_alloy` in `c:storage_blocks` (both) |
| `c:plates/quantum_alloy` (item) | `quantum_alloy_plate`; and `#c:plates/quantum_alloy` in `c:plates` |
| `c:dusts/shattered_singularity` (item) | `quantum_infused_dust` (sic, D-5) |
| `c:ingots` (item, from `forge:ingots`) | `quantum_alloy` |
| `c:dusts` (item, from `forge:dusts`) | `quantum_infused_dust` |

## 1. Seam check

**Inscriber recipes need no seam.** AE2's inscriber reads every `ae2:inscriber` recipe the game holds, in any
namespace (`host.recipes_of_type("ae2:inscriber")`, `src/inscriber.rs:57-77`). Slots resolve through
`world::ingredient_ids` (`src/world.rs:155-170`): a bare id, `{"item"}`, a list, or a `#tag` through the game's
`recipe_ingredient`. The result must be the 26.x `{"id": …}` form (`src/inscriber.rs:70`); upstream's
`{"item": …}` would be skipped. A recipe with no presses (`quantum_infused_dust`) matches empty press slots:
`fits(&None, None)` is true (`src/inscriber.rs:102-116`). `can_insert` (`:118`) then takes the quantum press in
a press slot and the shattered singularity and alloy in the middle, because the recipes name them. So files under
`data/advanced_ae/recipe/inscriber/` work as they are.

**The fluid itself needs no seam.** `declare_world_fluid` is on `mod_api`'s `FluidsRegistrar`, a supertrait of
`Registrar` (`generated/parts_modules.rs:112`), so `advanced_ae::register`'s `r` reaches it within hard rule 1. An
explicit `advanced_ae:` id is allowed because `sunrise-mod.toml:10` lists `advanced_ae` in `namespaces`
(`sunrise-mod-vocab/src/parts/fluids.rs:32-35`). The flowing name, block and bucket must share the fluid's namespace, which they do.
`WorldFluid` names all four upstream ids (`flowing`, `block`, `bucket_item`), so the ids match upstream's exactly.

**One tiny seam is needed (`aae2-seam`, D-1).** A world fluid's flowing and overlay sprites come only from a
`FluidModel` given to the client hook `register_fluid_models` (`hooks/register_fluid_models.rs:4-22`). Without one,
"a fluid without one draws its look's sprite on every surface": still water on the flowing sides. Hooks are
implemented only by AE2's `impl Hooks for Mod` (`src/lib.rs:403-404`), which has no `register_fluid_models` today, so
an addon cannot register a `FluidModel`. Hard-coding "still everywhere" would be a silent visual fallback.

**No seam for anything else.** Items, blocks, models, tags and crafting recipes are data. The Reaction Chamber
already parses, crafts, exports and renders a fluid output (`recipes/mod.rs:151`, `reaction/logic.rs:161-180`,
`reaction/render.rs` `draw.fluid_box` through `host.fluid_key`). Its bucket exchange goes through
`fluid_util::interact_with_fluid_handler` (`reaction/block.rs:25-39`), which finds the bucket through
`fluid.bucket()` → `bucket_item`.

## 2. Lane `aae2-seam` (lands first; the other lanes branch after it)

**Owns:** `src/api/fluids.rs` (new), `src/api/mod.rs` (one `pub mod` line and the version line), `src/lib.rs`
(one hook method), `docs/addon-api.md` (§11).

```rust
// src/api/fluids.rs
//! World fluid looks an addon registers: NeoForge's RegisterFluidModelsEvent (IClientFluidTypeExtensions'
//! still, flowing and overlay textures).

/// Add (or replace, by `model.fluid`) the model AE2 gives `register_fluid_models` for an addon's world fluid.
/// Call it from the addon's `register`; it applies from the next client resource load.
pub fn register_fluid_model(model: mod_api::FluidModel);

/// Every registered model, in registration order (one per fluid).
pub(crate) fn fluid_models() -> Vec<mod_api::FluidModel>;
```

- Storage is a `static RwLock<Vec<FluidModel>>`, as `api::menu`'s `SERVER_TICKS` (`src/api/menu.rs:177-185`).
- `src/api/mod.rs`:
  - Add `/// World fluid models (RegisterFluidModelsEvent).` and `pub mod fluids;` after `pub mod menu;` (`:190`).
  - `API_VERSION` (`:199`) becomes `(1, 3)`.
- `src/lib.rs`: in `impl Hooks for Mod`, beside `register_item_tint_sources` (`:1080`):

```rust
/// The addons' world fluid models (api::fluids).
fn register_fluid_models(&self, _context: &RegistrationContext, event: &mut RegisterFluidModelsEvent<'_>) {
    for model in crate::api::fluids::fluid_models() {
        event.register(model);
    }
}
```

- `FluidModel` is `#[non_exhaustive]` (`block/fluid_model.rs:4`): build it as `FluidModel::default()` and set the
  fields.
- `docs/addon-api.md`: add **§11 Amendment aae2 (API 1.3)** with one row: `fluids` / `register_fluid_model` /
  NeoForge `RegisterFluidModelsEvent` (`IClientFluidTypeExtensions.getStillTexture`, `getFlowingTexture`,
  `getOverlayTexture`).

**Tests:**
- Registering two fluids lists both, in order.
- Registering the same fluid again replaces its model.
- `api_version() == (1, 3)`.

**Assumption to check in game:** the addons' `register` runs before the client's first `register_fluid_models`. The
hook runs "at startup and on resource reload before baking", after registration. `aae2-ingame` §6.5 checks the
flowing sprite in a screenshot.

## 3. Lane `aae2-fluid`: `src/addons/advanced_ae/fluid.rs` and the fluid's data and assets

The only Rust lane of the slice, so it also wires `mod.rs` (hard rule 2 is relaxed for this one file).

**Owns:**
- `src/addons/advanced_ae/fluid.rs` (new).
- `src/addons/advanced_ae/mod.rs`: `pub(crate) mod fluid;`, and `register_slice2` becomes
  `{ fluid::register(r, cx); }` (rename `_r`, `_cx`).
- `data/advanced_ae/sunrise/fluid/quantum_infusion_source.json`.
- `assets/advanced_ae/blockstates/quantum_infusion_block.json` and `assets/advanced_ae/models/block/quantum_infusion_block.json`.
- `assets/advanced_ae/items/quantum_infusion_bucket.json`.

### 3.1 Registration

```rust
pub(crate) fn register(r: &mut dyn Registrar, _cx: &RegistrationContext) {
    let mut fluid = WorldFluid::default();          // tick_delay 5, drop_off 1, slope_find_distance 4, as Forge's
    fluid.source_conversion = false;                // canConvertToSource false
    fluid.bucket = true;
    fluid.bucket_item = Some(QUANTUM_INFUSION_BUCKET.into());
    fluid.flowing = Some(QUANTUM_INFUSION_FLOWING_FLUID.into());
    fluid.block = Some(QUANTUM_INFUSION_BLOCK.into());
    let key = r.declare_world_fluid(QUANTUM_INFUSION_SOURCE_FLUID, fluid);

    let bucket = r.item_key(QUANTUM_INFUSION_BUCKET);
    r.item_part(bucket, Bucket { fluid: key });     // contained_fluid → Some(key)

    let mut model = FluidModel::default();
    model.fluid = QUANTUM_INFUSION_SOURCE_FLUID.into();
    model.still = Some("minecraft:block/water_still".into());
    model.flowing = Some("minecraft:block/water_flow".into());
    model.overlay = Some("minecraft:block/water_overlay".into());
    crate::api::fluids::register_fluid_model(model);
}
```

- `WorldFluid` and `FluidModel` are built by field assignment from `default()`, since both are non-exhaustive or may
  become so.
- `Bucket: ItemPart` implements only `contained_fluid` (client): it sets `event.fluid = Some(self.fluid)`. Without it
  the bucket's mask draws "the model's declared fluid untinted" (`hooks/contained_fluid.rs:19-20`): grey water.
- A refused declaration panics at load (`aae1.md` hard rule 3); `declare_world_fluid` reports through the registrar,
  so check its diagnostics in the lane's own load test.

### 3.2 The look (`data/advanced_ae/sunrise/fluid/quantum_infusion_source.json`)

```json
{ "sprite": "minecraft:block/water_still", "tint": 4285752019, "density": 300, "viscosity": 1000 }
```

- `sprite` is what the GUI gauge, the Reaction Chamber's in-world tank (`draw.fluid_box`) and the bucket mask
  draw. A look with no sprite would draw the chamber's tank as a flat tint (`surface.json`, `fluid_box`).
- `tint` is ARGB as a decimal integer, as other Sunrise fluid looks write it.
- No `world` key: the fluid is declared in code (D-3).

### 3.3 Assets

| File | Content |
|---|---|
| `assets/advanced_ae/blockstates/quantum_infusion_block.json` | `{"variants": {"": {"model": "advanced_ae:block/quantum_infusion_block"}}}` (upstream's) |
| `assets/advanced_ae/models/block/quantum_infusion_block.json` | `{"textures": {"particle": "minecraft:block/water_still"}}` (upstream's, with vanilla's sprite instead of AddonLib's) |
| `assets/advanced_ae/items/quantum_infusion_bucket.json` | `{"model": {"type": "neoforge:fluid_container", "fluid": "advanced_ae:quantum_infusion_source", "textures": {"base": "minecraft:item/bucket", "fluid": "neoforge:item/mask/bucket_fluid", "cover": "neoforge:item/mask/bucket_fluid_cover"}}}` |

No `data/advanced_ae/sunrise/item/quantum_infusion_bucket.json`: the game registers the bucket, and declaring it too
would be a duplicate. No loot table: upstream's liquid block has `noLootTable`.

**Unit tests:**
- The `WorldFluid` built in `register` (factored into `fn world_fluid() -> WorldFluid`) passes `check()`, keeps 5,
  1 and 4, has `source_conversion` false, and names the three upstream ids.
- The look JSON parses, its `tint` is `0xFF7362D3`, and its `sprite` is the model's `still`.
- The fluid model names `water_still`, `water_flow` and `water_overlay` under `minecraft:block/`.

## 4. Lanes `aae2-items`, `aae2-blocks`, `aae2-recipes` (data only; parallel with `aae2-fluid`)

The three lanes are disjoint in their files. Shared files (lang, creative tab, tags) belong to `aae2-integrate` (§5).
Textures are byte for byte from upstream's `src/main/resources/assets/advanced_ae/textures/` (LGPL-3.0, pedroksl;
art by Jm3), with their `.mcmeta` where upstream has one.

### 4.1 `aae2-items`: the 8 material items

For each of `quantum_infused_dust`, `quantum_alloy`, `quantum_alloy_plate`, `shattered_singularity`,
`quantum_processor_press`, `printed_quantum_processor`, `quantum_processor` and `quantum_storage_component`:

| File | Content |
|---|---|
| `data/advanced_ae/sunrise/item/<id>.json` | `{"template": "minecraft:paper"}`; the plate adds `"rarity": "epic"` |
| `assets/advanced_ae/models/item/<id>.json` | Upstream's generated model, verbatim: `{"parent": "minecraft:item/generated", "textures": {"layer0": "advanced_ae:item/<id>"}}` |
| `assets/advanced_ae/items/<id>.json` | `{"model": {"type": "minecraft:model", "model": "advanced_ae:item/<id>"}}` (as `items/reaction_chamber.json`) |
| `assets/advanced_ae/textures/item/<id>.png` (+ `.png.mcmeta`) | Upstream's. All but `quantum_processor_press` (16×16, static) are animated strips: 16×32 with frames 32 + 4 ticks, interpolated; `shattered_singularity` is 16×144, 9 frames |

### 4.2 `aae2-blocks`: the 4 alloy blocks

| File | Content |
|---|---|
| `data/advanced_ae/sunrise/block/quantum_alloy_block.json` | §0.2: `minecraft:quartz_block`, 25.0 / 150.0, `requires_tool` true |
| `data/advanced_ae/sunrise/block/quantum_alloy_{stairs,wall,slab}.json` | §0.2: `minecraft:quartz_stairs` / `minecraft:cobblestone_wall` / `minecraft:smooth_quartz_slab`, 2.2 / 11.0, `minecraft:iron_block` sounds, `requires_tool` false |
| `assets/advanced_ae/blockstates/quantum_alloy_block.json` | `{"variants": {"": {"model": "advanced_ae:block/quantum_alloy_block"}}}` (upstream's, without the `athena:*` keys) |
| `assets/advanced_ae/blockstates/quantum_alloy_{stairs,wall,slab}.json` | Upstream's generated files, verbatim (40 stair variants, the wall multipart, 3 slab variants with `type=double` → the alloy block model) |
| `assets/advanced_ae/models/block/quantum_alloy_block.json` | `{"parent": "minecraft:block/cube_all", "textures": {"all": "advanced_ae:block/quantum_alloy_block"}}` |
| `assets/advanced_ae/models/block/quantum_alloy_{slab,slab_top,stairs,stairs_inner,stairs_outer,wall_post,wall_side,wall_side_tall}.json` | Upstream's generated files, verbatim (vanilla parents, every face `advanced_ae:block/quantum_alloy_block`) |
| `assets/advanced_ae/models/item/quantum_alloy_{block,slab,stairs,wall}.json` | Upstream's: block, slab and stairs parent the block model; the wall is `minecraft:block/wall_inventory` with `wall` the alloy texture |
| `assets/advanced_ae/items/quantum_alloy_{block,stairs,wall,slab}.json` | `{"model": {"type": "minecraft:model", "model": "advanced_ae:item/<id>"}}` |
| `assets/advanced_ae/textures/block/quantum_alloy_block.png` + `.mcmeta` | Upstream's (16×32, frames 32 + 4, interpolated). Not `_center`, `_empty`, `_h`, `_v` (D-4) |
| `data/advanced_ae/loot_table/blocks/quantum_alloy_{block,stairs,wall,slab}.json` | Self-drop with `survives_explosion`, in `reaction_chamber.json`'s form |

### 4.3 `aae2-recipes`: 19 recipe files

- `data/advanced_ae/recipe/reaction/<name>.json`: the 5 reaction recipes of §0.3, in the form of the slice 1 files
  in that folder (string ingredients, `fluid.fluidStack`, `output` with `"#"`, `"#c"`, `id`). `quantum_infusion`'s
  output is `{"#": 1000, "#c": "ae2:f", "id": "advanced_ae:quantum_infusion_source"}`.
- `data/advanced_ae/recipe/inscriber/<name>.json`: the 5 inscriber recipes, in `data/ae2/recipe/inscriber/`'s form.
  Omit an absent press key; don't write `null`.
- `data/advanced_ae/recipe/<name>.json`: the 9 crafting and stonecutting recipes, in AE2's 26.x forms
  (`data/advanced_ae/recipe/reactionchamber.json`; stonecutting as `data/ae2/recipe/` writes it:
  `{"type": "minecraft:stonecutting", "ingredient": "…", "result": {"id": "…", "count": n}}`).

**Check:** each file is valid JSON and every id in it is either vanilla, under `assets/ae2/items/`, or a slice 2
constant. Add a test in `src/addons/advanced_ae/recipes/tests.rs`, owned by this lane, that parses the 5 new
reaction files with `include_str!` and asserts their outputs: `quantum_infusion` is `Output::Fluid` with 1000.
Slice 1's test already covers an inlined `quantum_infusion`, so this one pins the shipped file.

## 5. Integration (`aae2-integrate`, after all lanes)

1. **Lang** (`assets/advanced_ae/lang/en_us.json`), upstream's text:

```json
"block.advanced_ae.quantum_alloy_block": "Quantum Alloy Block",
"block.advanced_ae.quantum_alloy_slab": "Quantum Alloy Slab",
"block.advanced_ae.quantum_alloy_stairs": "Quantum Alloy Stairs",
"block.advanced_ae.quantum_alloy_wall": "Quantum Alloy Wall",
"block.advanced_ae.quantum_infusion_block": "Quantum Infusion",
"fluid.advanced_ae.quantum_infusion_source": "Quantum Infusion",
"fluid.advanced_ae.quantum_infusion_flowing": "Quantum Infusion",
"fluid_type.advanced_ae.quantum_infusion_type": "Quantum Infusion",
"fluid_type.advanced_ae.quantum_infusion_source": "Quantum Infusion",
"item.advanced_ae.quantum_infusion_bucket": "Quantum Infusion Bucket",
"item.advanced_ae.quantum_infused_dust": "Quantum Infused Dust",
"item.advanced_ae.quantum_alloy": "Quantum Alloy",
"item.advanced_ae.quantum_alloy_plate": "Quantum Alloy Plate",
"item.advanced_ae.shattered_singularity": "Shattered Singularity",
"item.advanced_ae.quantum_processor_press": "Inscriber Quantum Press",
"item.advanced_ae.printed_quantum_processor": "Printed Quantum Circuit",
"item.advanced_ae.quantum_processor": "Quantum Processor",
"item.advanced_ae.quantum_storage_component": "Quantum Storage Component"
```

2. **Creative tab** (`data/advanced_ae/sunrise/creative_tab/main.json`): after `advanced_ae:reaction_chamber`, add the
   alloy block, stairs, wall and slab (`AAEBlocks` order), then the 8 items (`AAEItems` order: dust, alloy, plate,
   shattered singularity, press, printed circuit, processor, storage component), then the bucket. The icon stays the
   Reaction Chamber until slice 3.
3. **Tags**, appended to existing files or added as new `"replace": false` files, per §0.4:
   - `data/minecraft/tags/block/mineable/pickaxe.json` and `needs_iron_tool.json` (existing): add the 4 blocks.
   - `data/minecraft/tags/block/walls.json` (existing): add the wall.
   - `data/minecraft/tags/{block,item}/stairs.json` and `slabs.json` (new).
   - `data/c/tags/{block,item}/storage_blocks/quantum_alloy.json` (new), plus `#c:storage_blocks/quantum_alloy` in
     `data/c/tags/{block,item}/storage_blocks.json`.
   - `data/c/tags/item/plates/quantum_alloy.json` (new), plus `#c:plates/quantum_alloy` in
     `data/c/tags/item/plates.json` (new if absent).
   - `data/c/tags/item/dusts/shattered_singularity.json` (new).
   - `quantum_alloy` in `data/c/tags/item/ingots.json` and `quantum_infused_dust` in `data/c/tags/item/dusts.json`.
   - The alloy blocks are decorative, not grid blocks, so they go in no `ae2:cable_connects_*` tag.
4. **README** (`docs/addons/advanced_ae/README.md`): under Slice 2, name the fluid, the reaction recipes with the
   fluid output, and the inscriber recipes.
5. **PARITY** (`docs/addons/advanced_ae/PARITY.md`): move the slice 2 rows from missing to untested, and add the
   deliberate difference rows of §7. `aae2-ingame` moves them to Same on evidence.
6. `cargo test` and `cargo sunrise-mod build` pass, with `POLICY_BANNED_WORDS` exported for the policy scan.

## 6. In-game tests (`aae2-ingame`: `tests/addons/advanced_ae/ingame.sh`)

Replace the two slice 2 `skip`s (`ingame.sh:564-566`). Reuse the slice 1 helpers: `aae_new`, `aae_put`, `aae_fill`,
`aae_tank`, `aae_slot`, `aae_items`, `aae_cards`, `aae_view`, `aae_px`, `aae_diff`, `aae_open`, `aae_open`'s
`OX`/`OY`, `VIEW_BOX` and `kit_relaunch`.

**New pixel mode for `aae_px`**: `"quantum": lambda r, g, b: b > 80 and b > r * 1.4 and b > g * 1.6 and r >= g`.
It matches the infusion tint over grey water (about 56, 48, 103) and the alloy block (93, 75, 164 on average), and
not vanilla water (`r < g`), which the existing `water` mode matches.

1. **Fluid-output reaction (`quantum_infusion`).** `aae_new north`, 4 cards, `aae_fill minecraft:empty 0
   minecraft:water 4000`, 1 `advanced_ae:quantum_infused_dust` in slot 0.
   - `eventually` `aae_tank 0` is `advanced_ae:quantum_infusion_source 1000`.
   - Slot 0 is empty, `aae_tank 1` is empty, and slot 9 is still empty.
   - With 15 500 mB already in the output tank, a second run does not start (`processing_time` stays 0) because
     1000 would not fit.
   - Use an empty `minecraft:bucket` on the chamber (survival, as slice 1's bucket check): the hand holds
     `advanced_ae:quantum_infusion_bucket`, and tank 0 drops by 1000.
   - Allow FRONT and put an `ae2:sky_stone_tank` north of it: `eventually` the tank's data names the fluid.
2. **Every slice 2 reaction recipe.** Use a fluid variant of slice 1's `aae_recipe` (`ingame.sh:249`):
   - `shatteredsingularity` (lava 100) and `quantum_processor_chamber` (water 100), as slice 1's.
   - `quantum_alloy` and `quantum_alloy_plate` with `aae_fill minecraft:empty 0 advanced_ae:quantum_infusion_source
     1000`: a custom fluid as a recipe input.
   - Each makes its item and uses up its inputs and 1000 mB.
3. **Inscriber recipes.** `setblock` an `ae2:inscriber` on an `ae2:creative_energy_cell` (as
   `tests/ae2/world_tools.sh:145`). For each of the 5 recipes, `item replace` slots 0 (top), 1 (middle) and 2
   (bottom), then `eventually` slot 3 holds the result.
   - `quantum_processor_press` leaves slots 0 and 2 empty (both presses used).
   - `quantum_processor_press_from_iron` and `quantum_processor_print` keep the quantum press in slot 0.
   - `quantum_infused_dust` runs with both press slots empty.
4. **Crafting and stonecutting.**
   - A `minecraft:crafter` (slice 1's `ingame.sh:270-277` pattern) crafts the alloy block from 9 alloy, 9 alloy
     from the block, 4 stairs, 6 walls, 6 slabs and the storage component.
   - For the 3 stonecutting recipes, `recipe give @s advanced_ae:quantum_alloy_{stairs,wall,slab}` is accepted
     (unknown ids are refused), and the stonecutter screen with an alloy block in its input lists 3 results.
5. **World fluid and in-world render.**
   - Survival, `hand advanced_ae:quantum_infusion_bucket`, `use-item` looking down at a stone floor inside the pad:
     the hand holds `minecraft:bucket`, and the block above the floor is `advanced_ae:quantum_infusion_block`.
   - `eventually` a block 2 away is the liquid block with a non-zero `level` (it flows).
   - Two sources a gap apart don't fill the gap with a source (`source_conversion` false).
   - `shot` the pool from above and the side: `aae_px … quantum` counts more than 2000 pixels in the pool's box.
   - `aae_diff` between a still surface and a flowing side differs (still and flowing sprites both drawn; this
     checks `aae2-seam`).
   - An empty bucket on a source block gives back the filled bucket.
6. **Reaction Chamber render of the custom fluid.**
   - `aae_new south`, `aae_fill minecraft:empty 0 advanced_ae:quantum_infusion_source 16000`, `aae_view
     rc-world-infusion`.
   - The `quantum` pixels in `VIEW_BOX` exceed `rc-world-idle`'s by more than 500.
   - Open the screen. The input gauge (9, 21, 16×58) holds more than 300 `quantum` pixels, and hovering it shows
     "Quantum Infusion" (not a raw key) and `16 / 16 B`.
7. **Items and blocks render.**
   - Place the 4 alloy blocks in a row and `shot` them: `quantum` pixels in each block's box.
   - Hold each of the 8 items and the bucket in the hotbar and `shot` the HUD: each slot has non-missing-texture
     pixels (no magenta-black checker), and the bucket's mask counts `quantum` pixels.
8. **Persistence.**
   - Stop with quantum infusion in both chamber tanks and a placed source block.
   - After `kit_relaunch`, `aae_tank 0` and `aae_tank 1` are unchanged, and the block is still
     `advanced_ae:quantum_infusion_block`. A fluid id from an addon resolves after a reload.

## 7. New PARITY rows (deliberate difference)

| Row | Difference |
|---|---|
| Quantum Infusion liquid block properties | The game's generated liquid block. Upstream's `strength(20)`, `PushReaction.DESTROY` and `MapColor.COLOR_PURPLE` can't be set through `WorldFluid` |
| Quantum Infusion textures | Vanilla's water sprites tinted `0xFF7362D3`, not AddonLib's water textures (D-2) |
| Quantum alloy block connected textures | The plain `cube_all` model; upstream's `athena:ctm` needs Athena (D-4) |

## 8. Lane order and ownership

| Lane | After | Owns |
|---|---|---|
| `aae2-seam` | `main` @ `703ffcd` | `src/api/fluids.rs`, `src/api/mod.rs` (2 lines), `src/lib.rs` (1 method), `docs/addon-api.md` §11 |
| `aae2-fluid` | `aae2-seam` | `src/addons/advanced_ae/fluid.rs`, `src/addons/advanced_ae/mod.rs`, the fluid look, blockstate, block model and bucket item model (§3) |
| `aae2-items` | `main` | §4.1's 8 × 4 files (+ mcmeta) |
| `aae2-blocks` | `main` | §4.2's files |
| `aae2-recipes` | `main` | `data/advanced_ae/recipe/{reaction,inscriber}/` new files, the 9 top-level recipe files, `src/addons/advanced_ae/recipes/tests.rs` |
| `aae2-integrate` | all of the above | lang, creative tab, tags, README, PARITY (§5) |
| `aae2-ingame` | `aae2-integrate` | `tests/addons/advanced_ae/ingame.sh`; PARITY statuses from its evidence |

`aae2-items`, `aae2-blocks` and `aae2-recipes` can start at once. Only `aae2-fluid` waits for the seam.

## 9. Open decisions (recommended option first)

- **D-1 Flowing and overlay sprites.**
  - (a) The `aae2-seam` lane: `api::fluids::register_fluid_model` and AE2's `register_fluid_models` hook. Flowing
    sides draw `water_flow`, as upstream's draw its flowing texture. API 1.3, 1 new file and 3 small edits.
  - (b) No seam: the look's still sprite on every surface. It is cheaper, but the flowing sides look wrong, which
    is a silent visual fallback.
- **D-2 Fluid textures.**
  - (a) Vanilla's `minecraft:block/water_still`, `water_flow` and `water_overlay`, tinted by the look. Nothing is
    copied. Upstream itself draws grey water textures with this tint.
  - (b) Copy upstream's `assets/advanced_ae/textures/block/water_{still,flowing,overlay}.png`. They are 16×512 and
    32×1024 animated grey strips, the size of vanilla's water. Their origin is unclear (they look derived from
    Mojang's art), and they would add 3 files for the same look.
- **D-3 How the fluid is declared.**
  - (a) In code, with `r.declare_world_fluid` and `WorldFluid { flowing, block, bucket_item }`, documented in the
    pinned SDK. All four upstream ids come out exact.
  - (b) Data only, with a `"world": {…}` object in the look JSON, as Joeypc6's BloodMagic port does for its fluids.
    That key is not in the pinned SDK's documentation, and its defaults (`flowing_<path>`, the block named as the
    fluid) would not give upstream's `_flowing` and `_block` ids.
- **D-4 Alloy block connected textures.**
  - (a) The plain `cube_all` model, which is upstream's look without Athena. Only the base texture is copied.
  - (b) Copy the 4 CTM textures now for a later connected-texture seam. They would be unused files until then.
- **D-5 `c:dusts/shattered_singularity` holds Quantum Infused Dust.**
  - (a) Keep it verbatim, which is upstream's datagen as shipped, so packs that use the tag behave the same.
  - (b) Make it hold `shattered_singularity`, which is what the name says.
- **D-6 `quantum_processor_print_eae`.**
  - (a) Leave it out until `extendedae:circuit_cutter` is ported, then ship it with the cutter as a plain data file. PARITY's "Other recipes" row stays missing.
  - (b) Ship it now behind a load condition on the cutter's recipe type. It would be dead data on `main` today.
