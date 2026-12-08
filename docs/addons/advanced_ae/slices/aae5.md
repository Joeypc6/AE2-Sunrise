# AdvancedAE — Slice 5 Spec (`aae5`)

This spec covers Slice 5 of the port of pedroksl's **AdvancedAE** (`forge/1.20.1` @ `3137d63403`, version
`1.3.6-1.20.1`, AE2 15.4.9, LGPL-3.0). Slice 5 adds the **Quantum Armor** (`quantum_helmet`, `quantum_chestplate`,
`quantum_leggings`, `quantum_boots`), the **Quantum Upgrade Base Card** (`quantum_upgrade_base`), the **23 upgrade
cards**, their recipes, the armor's AE battery and grid link, the card install/toggle/configure screens, and the
hotkeys.

Plan node `aae5-spec`. Base: `main` @ `ad8af29` (slices 1 and 2 merged). The full catalogue is `../PARITY.md`; the
hard rules of `aae1.md` §1 still apply (path boundary, ownership, no fallbacks, licence, own saved data).

Evidence key: **[V]** read in upstream source at `3137d63403` or in this repo / the pinned SDK at the path given;
**[A]** an assumption a lane must confirm (with how). Upstream paths are under
`src/main/java/net/pedroksl/advanced_ae/` unless they start with `src/`. SDK paths are under
`.sunrise/sdk/api/crates/sunrise-mod-vocab/` (pinned Sunrise Dev `814d486`, `sunrise-mod.toml:20`); `G` is its
`generated/mod_api_generated.rs`.

## 0. Verified upstream facts

### 0.1 The armor pieces [V]

`QuantumArmorBase extends PoweredItem extends ArmorItem` (`common/items/armors/QuantumArmorBase.java`,
`PoweredItem.java`). Properties: `fireResistant()`, `Rarity.EPIC`, `stacksTo(1)` (`QuantumArmorBase.java` ctor).
Material `AAEMaterials.QUANTUM_ALLOY` (`common/definitions/AAEMaterials.java`):

| Piece | Id | Defense | Durability (unused) | AE capacity (`MAX_POWER_STORAGE`) | Upgrades it accepts (`registerUpgrades`, in order) |
|---|---|---:|---:|---:|---|
| Helmet | `advanced_ae:quantum_helmet` | 4 | 11 × 10 | 200 000 000 | water_breathing, auto_feed, auto_stock, magnet, luck, night_vision, charging, workbench |
| Chestplate | `advanced_ae:quantum_chestplate` | 9 | 16 × 10 | 300 000 000 | flight, hp_buffer, lava_immunity, regeneration, strength, attack_speed, charging, pick_craft |
| Leggings | `advanced_ae:quantum_leggings` | 6 | 15 × 10 | 250 000 000 | walk_speed, sprint_speed, swim_speed, reach, charging |
| Boots | `advanced_ae:quantum_boots` | 4 | 13 × 10 | 200 000 000 | step_assist, jump_height, evasion, flight_drift, charging |

- Toughness **10.0**, knockback resistance **0.25**, enchantability 15, equip sound `ARMOR_EQUIP_NETHERITE`, repair
  ingredient `advanced_ae:quantum_alloy`.
- **Never breaks:** `damageItem` returns 0 and instead calls `consumeEnergy(player, stack, amount)` (the would-be
  durability loss in AE, × `PowerMultiplier.CONFIG`).
- `makesPiglinsNeutral` → true for all four.
- Tags (`src/generated/resources/data/forge/tags/items/armors/{helmets,chestplates,leggings,boots}.json`): one piece
  each, and all four in `forge:armors`.
- Upstream quirk: `inventoryTick` gates on `slotId == EquipmentSlot.X.getIndex()` (0–3), which also matches main
  inventory slots 0–3 in 1.20.1. The port gates on Sunrise's armor slot numbers 100–103 (F-4).

### 0.2 Power [V]

- `PoweredItem implements IAEItemPowerStorage`: AE in custom data `internalCurrentPower` (double, removed below
  0.0001), optional override `internalMaxPower`. These are **AE2's own keys**, the ones `src/world.rs:201-212`
  already reads and writes.
- `getPowerFlow` = `WRITE` (charge only), `getChargeRate` = **20 000** AE.
- FE capability `PoweredItemCapabilities`: receive only (`FE → AE` at AE2's ratio), `extractEnergy` 0,
  `getEnergyStored` = AE converted to FE.
- Bar: visible below 99 %, width `clamp(floor(fill × 13), 0, 13)`, colour `hsvToRgb(1/3, 1, 1)`. Tooltip: AE2's
  `Tooltips.energyStorageComponent` ("Stored Energy" line), then hotkey hint, Linked/Unlinked, and the list of
  possible upgrades (green when installed, muted + "not installed" otherwise).
- Creative tab: each piece twice, empty and fully charged (`addToMainCreativeTab`).
- **Powered check** (`IUpgradeableItem.isUpgradePowered`): FE stored (AE × 0.5 at the default ratio)
  `>= upgrade.cost`. Costs are compared in FE but charged in AE × multiplier (`consumeEnergy`); the port keeps both
  numbers exactly as upstream (F-5). Creative players are never charged.
- **Damage absorption** (`events/AAELivingEntityEvents.incomingDamage`, `LivingDamageEvent`): for a player,
  `max = amount × quantumArmorPercentageDamageAbsorption(30) / 100`, split ¼ per worn Quantum piece; each piece pays
  `share × 1000` AE and absorbs `extracted / 1000`; then if the remaining damage `< 1` the event is cancelled.
- **Fall damage** (`livingFallDamage`, server player): Quantum Boots with ≥ 10 AE (simulated extract) set the fall
  distance to 0. No card needed.
- **Break speed** (`events/AAEPlayerEvents.breakSpeed`): wearing the Quantum Chestplate, off the ground ×5 break
  speed; under water, `/ swim_speed attribute` when it is below 1. No card needed.

### 0.3 Upgrade data model [V]

`common/items/upgrades/UpgradeType.java`, `UpgradeSettings.java`, `IUpgradeableItem.java`, config
`common/definitions/AAEConfig.java:225-306`.

Each installed card is a compound under the armor's NBT (`AAENbt.UPGRADE_TAG.get(type)`) with `toggle` (bool,
default **true** on install), `value` (int, the settings' `defaultValue`), `filter` (list of `GenericStack`), and
`extra` (bool, only for types with `ExtraSettings.BLACKLIST`, default true). Settings: `UpgradeSettings(min, max,
multiplier=1, default=max)`.

| # | Card id | `UpgradeType` | Piece | Cost | Setting | Application | min / max / ×mult / default (config default) |
|---:|---|---|---|---:|---|---|---|
| 1 | `walk_speed_card` | WALK_SPEED | legs | 10 | NUM_INPUT | PASSIVE | 1 / `quantumArmorMaxWalkSpeed` 60 / ×0.1 / 60 |
| 2 | `sprint_speed_card` | SPRINT_SPEED | legs | 10 | NUM_INPUT | PASSIVE | 1 / `MaxSprintSpeed` 80 / ×0.1 / 80 |
| 3 | `step_assist_card` | STEP_ASSIST | feet | 5 | NUM_INPUT | PASSIVE_USE | 1 / `MaxStepHeight` 3 / 3 |
| 4 | `jump_height_card` | JUMP_HEIGHT | feet | 10 | NUM_INPUT | PASSIVE_USE | 1 / `MaxJumpHeight` 3 / 3 |
| 5 | `lava_immunity_card` | LAVA_IMMUNITY | chest | 10 | NONE | PASSIVE_USE | 1 |
| 6 | `flight_card` | FLIGHT | chest | 10 | NUM_INPUT | PASSIVE | 1 / `MaxFlightSpeed` 10 / 10 |
| 7 | `water_breathing_card` | WATER_BREATHING | head | 10 | NONE | PASSIVE_USE | 1 |
| 8 | `auto_feeding_card` | AUTO_FEED | head | 5 | FILTER | PASSIVE | 1 |
| 9 | `auto_stock_card` | AUTO_STOCK | head | 5 | FILTER | PASSIVE | 1 |
| 10 | `magnet_card` | MAGNET | head | 5 | NUM_AND_FILTER (+BLACKLIST) | PASSIVE | 3 / `MagnetRange` 12 / 12 |
| 11 | `hp_buffer_card` | HP_BUFFER | chest | 10 | NONE | BUFF | `HpBuffer` 20 |
| 12 | `evasion_card` | EVASION | feet | 10 | NONE | BUFF | `EvasionChance` 30 |
| 13 | `regeneration_card` | REGENERATION | chest | 10 | NONE | PASSIVE | 1 |
| 14 | `strength_card` | STRENGTH | chest | 10 | NONE | BUFF | `StrengthBoost` 10 |
| 15 | `attack_speed_card` | ATTACK_SPEED | chest | 10 | NONE | BUFF | `AttackSpeedBoost` 5 |
| 16 | `luck_card` | LUCK | head | 10 | NONE | BUFF | `LuckBoost` 2 |
| 17 | `reach_card` | REACH | legs | 10 | NUM_INPUT | BUFF | 1 / `MaxReachBoost` 5 / 5 |
| 18 | `swim_speed_card` | SWIM_SPEED | legs | 5 | NUM_INPUT | PASSIVE | 1 / `SwimSpeedBoost` 80 / ×0.1 / 80 |
| 19 | `night_vision_card` | NIGHT_VISION | head | 10 | NONE | BUFF | 1 |
| 20 | `flight_drift_card` | FLIGHT_DRIFT | feet | 10 | NUM_INPUT | BUFF | 0 / 100 / ×1 / 50 |
| 21 | `recharging_card` | CHARGING | all four | 0 | NONE | PASSIVE | 1 |
| 22 | `portable_workbench_card` | WORKBENCH | head | 0 | NONE | PASSIVE_USE | 1 |
| 23 | `pick_craft_card` | PICK_CRAFT | chest | 1000 | NONE | PASSIVE_USE | 1 |

`quantum_upgrade_base` is `UpgradeType.EMPTY` (cost 0, no ability), crafting-only. Other config defaults:
`quantumArmorRenegerationPerTick` 10 (÷10), `quantumArmorPercentageDamageAbsorption` 30.

**Ticking** (`IUpgradeableItem.tickUpgrades`, from each piece's `inventoryTick` in its own armor slot): for each
applied upgrade, a PASSIVE one that is enabled runs its ability and is charged when the ability returns true; an
enabled BUFF is charged every tick; FLIGHT's ability always runs (it also clears flight) and is charged while
flying. PASSIVE_USE cards are charged where they act (events). Note: `isUpgradeEnabledAndPowered` gates the effect;
the tick charge does not check powered (F-5).

### 0.4 What each card does upstream [V]

Abilities in `common/items/upgrades/UpgradeCards.java`, events in `events/AAELivingEntityEvents.java` and
`events/AAEPlayerEvents.java`, attributes in `QuantumArmorBase.getAttributeModifiers`.

| Card | Upstream behaviour |
|---|---|
| walk_speed / sprint_speed | Not sprinting / sprinting, not in water, and (not flying or chest has Flight): `v = value × 0.1`. If `0 < v < 1` and on ground: `deltaMovement ×= (v, 1, v)` (slow-down). Else `v /= 25`; plus `flight/25` while flying with Flight; `/4` off ground; `/2` moving backwards; `moveRelative(v, sign(xxa, yya, zza))`. Runs on both sides (`inventoryTick`) |
| swim_speed | In water: same formula without flight |
| flight | Chest enabled+powered: `mayfly = true`, persistent flag `aaeFlightCard`; off/unpowered/removed: clear mayfly and flying if the flag is set (`playerTickStart` also clears it when the chest is no longer Quantum). Speed boost `value/25` via walk/sprint ability; vertical boost `0.1 × value / 35` per tick while jump or sneak is held (client sends `KeysPressedPacket`) |
| flight_drift | Boots, flying, no movement key held (client packet `aae$nokey`): `deltaMovement.xz ×= value/100` |
| step_assist | Attribute `forge:step_height_addition` + `value` (ADDITION), feet |
| jump_height | `LivingJumpEvent`: `moveRelative(value/8 (×2 sprinting), (0,1,0))`, not in water or gliding |
| lava_immunity | `LivingAttackEvent` on `lava`, `in_fire`, `on_fire`: cancel, `setRemainingFireTicks(0)`, charge |
| water_breathing | `LivingBreatheEvent`: `canBreathe = true`, charge |
| auto_feed | Player needs food, helmet linked: for each filter key the linked grid has, extract 1, `finishUsingItem`, return the remainder (bowl) to the grid |
| auto_stock | Helmet linked, nothing on the cursor: for each filter stack (amount = target count), top the player's inventory up from the grid or push the surplus back |
| magnet | Range `value` box: item entities passing the filter (white- or blacklist by `extra`) and not thrown by this player recently are `playerTouch`ed when they fit, else moved onto the player; XP orbs absorbed |
| hp_buffer / strength / attack_speed / luck | Attributes `max_health` + 20, `attack_damage` + 10, `attack_speed` + 5, `luck` + 2 (ADDITION), chest/chest/chest/head |
| reach | `forge:block_reach` and `forge:entity_reach` + `value`, legs |
| evasion | `LivingAttackEvent`: `random(100) < quantumArmorEvasionChance` cancels the hit, charge |
| regeneration | `heal(0.1 × 10) = 1` HP every tick |
| night_vision | Helmet: Night Vision 210 ticks, amplifier 0, no particles/icon, renewed below 210; flag `NIGHT_VISION_ACTIVATED` removes it when the card stops |
| recharging | Any piece, linked: extract up to 20 000 AE (× multiplier) from the grid into the piece; the chestplate also fills every inventory and off-hand item's FE capability |
| portable_workbench | Hotkey: opens AE2's Cell Workbench hosted by the helmet (`PortableCellWorkbenchMenuHost`) |
| pick_craft | Hotkey: ray-trace the block in reach (a cable-bus part when aimed at one), its item; if the linked grid can craft it, open AE2's `CraftAmountMenu` for it |

### 0.5 Install, toggle, configure [V]

- **Config screen** `advanced_ae:quantum_armor_config` (`gui/QuantumArmorConfigMenu.java`,
  `common/inventory/QuantumArmorMenuHost.java`, style `src/main/resources/assets/ae2/screens/quantum_armor_config.json`):
  opened by the hotkey from any worn piece (item locator = that slot). The four armor slots are shown as
  `DisabledSlot`s to pick the selected piece (remembered in persistent data `aae$lastSlotIndex`); one card input
  slot (accepts any non-EMPTY card); a card in it is installed after **10 ticks** of progress (bar) if the selected
  piece allows it and lacks it, and the slot empties. Each installed card is a widget row: toggle, configure
  (NUM_INPUT → `quantum_armor_num_input_config`; FILTER → `quantum_armor_filter_config`; MAGNET →
  `quantum_armor_magnet`), uninstall (the card returns to the inventory or drops). A style button opens
  `quantum_armor_style` (tint colour, `QuantumArmorTintMenu`). The card in the input slot is saved on the item.
- **Hotkeys** (`common/definitions/AAEHotkeysRegistry.java`): `quantum_armor_config` **N**, `quantum_magnet_upgrade`
  **G**, `quantum_auto_stock_upgrade` **J**, `quantum_night_vision_upgrade` (unbound), `portable_workbench` **C**,
  `pick_craft` **V** (`pattern_encoder_action` is slice 3's). Toggle keys flip `toggle` and show "<card> ON/OFF" on
  the action bar; on a missing card "not installed".
- **Reset recipes** `quantum_{helmet,chestplate,leggings,boots}_item_reset`: shapeless, the piece alone → a fresh
  piece (all upgrades, power and link lost).
- **Grid link** (`IGridLinkedItem`): `GlobalPos` under `accessPoint`; linked by AE2's `IGridLinkableHandler` (the
  Wireless Access Point's link slot). `getLinkedGrid` has **no range check** and resolves the AP **in its own
  dimension**.

### 0.6 Recipes [V]

All `crafting_shaped`, category `misc`, `show_notification` true, count 1
(`src/generated/resources/data/advanced_ae/recipes/`). Armor: `PWP`/`PNP`/`AQA`, P quantum processor, W
`ae2:wireless_access_point`, N the netherite piece, A quantum alloy plate, Q quantum storage component; files
`quantum_helmet`, `quantum_chest` (→ chestplate), `quantum_leggings`, `quantum_boots`. Base card
`quantum_base_card`: ` Q `/`QPQ`/` Q `, Q quantum processor, P alloy plate. Cards (C = base card):

| File → item | Pattern | Keys |
|---|---|---|
| `walk_speed_card` | ` R `/`ACA`/` R ` | A `ae2:speed_card`, R `#c:dusts/redstone` |
| `sprint_speed_card` | `ARA`/`RCR`/`ARA` | A speed card, R `#c:dusts/redstone` |
| `step_assist_card` | ` S `/`SCS`/` S ` | S `advanced_ae:quantum_alloy_stairs` |
| `jump_height_card` | ` C `/` G `/`BEB` | G gunpowder, B blaze powder, E end crystal |
| `lava_immunity_card` | ` T `/` C `/`QLQ` | T totem of undying, Q `ae2:quartz_glass`, L lava bucket |
| `flight_card` | `PEP`/`FCF`/`PTP` | P alloy plate, E elytra, F feather, T tnt |
| `water_breathing_card` | ` E `/`PCP`/` H ` | E `ae2:entropy_manipulator`, P pufferfish, H heart of the sea |
| `auto_feed_card` → `auto_feeding_card` | ` W `/`ACM`/` E ` | W WAP, A golden carrot, M glistering melon slice, E enchanted golden apple |
| `auto_stock_card` | ` W `/`BCB`/` M ` | W WAP, B shulker box, M `ae2:controller` |
| `magnet_card` | `IIA`/`IC `/`IIA` | I iron ingot, A quantum alloy |
| `hp_buffer_card` | ` T `/`ICO`/` E ` | T totem, I `ae2:import_bus`, O `ae2:export_bus`, E `ae2:portable_item_cell_64k` |
| `evasion_card` | `PSP`/`HCH`/`PSP` | P alloy plate, S speed card, H rabbit hide |
| `regeneration_card` | ` A `/`RCM`/` O ` | A cake, R cooked rabbit, M mushroom stew, O cookie |
| `strength_card` | ` N `/`FCQ`/` D ` | N netherite sword, F `ae2:fluix_sword`, Q `ae2:certus_quartz_sword`, D diamond sword |
| `attack_speed_card` | `SSS`/`QCQ`/`SSS` | S speed card, Q quantum processor |
| `luck_card` | `AFA`/`NCN`/`AFA` | A amethyst block, F rabbit foot, N nether star |
| `reach_card` | `E E`/`OCO`/`S S` | E end rod, O lightning rod, S echo shard |
| `swim_speed_card` | ` B `/`HCH`/` R ` | B oak boat, H heart of the sea, R firework rocket |
| `night_vision_card` | ` B `/`GCG`/` S ` | B beacon, G glowstone dust, S sea lantern |
| `flight_drift_card` | ` R `/`QCQ`/` L ` | R recovery compass, Q quantum processor, L lodestone |
| `recharging_card` | `SWS`/`QCQ`/`EDE` | S `ae2:charged_staff`, W WAP, Q quantum processor, E `ae2:energy_card`, D `ae2:dense_energy_cell` |
| `portable_workbench_card` | ` W `/`PCP`/`ABA` | W WAP, P quantum processor, A quantum alloy, B `ae2:cell_workbench` |
| `pick_craft_card` | ` W `/`PCP`/`ABA` | as workbench with B crafting table |

Converted to 26.x forms as slice 2 did (`aae2.md` §0.3): string ingredients, `result.id`, `forge:dusts/redstone` →
`#c:dusts/redstone`. Upstream file names are kept (`quantum_chest.json`, `auto_feed_card.json`).

### 0.7 Assets [V]

- Item models: armor = `item/generated`, `layer0 advanced_ae:item/quantum_<piece>_base`, `layer1 …_tint` (16×16
  static each); the tint layer is coloured by the stack's tint (default AddonLib `Colors.PURPLE`, whose value was not
  read [A]; the worn model's default is `AAEColor.PURPLE` = `0xFF7110A5`). Cards: `layer0
  advanced_ae:item/upgrades/<id>` (16×16 static; 24 PNGs incl. `quantum_upgrade_base`; `hud_card.png` is unused).
- Worn model: GeckoLib `geo/item/quantum_armor.geo.json` (`geometry.quantum_armor`, 128×128 UV; bones include
  `hud`, `blade_left`, `blade_right`), `animations/item/quantum_armor.animation.json`
  (`animation.quantum_armor.idle`, looped only with the full set worn), base texture `textures/item/quantum_armor.png`
  (64×64), tint layer `quantum_armor_tint.png` tinted per stack, emissive `quantum_armor_tint_glowmask.png`
  (`AutoGlowingGeoLayer`). `geo/item/quantum_armor2.geo.json` is unreferenced by the renderer.
- Screens: `assets/ae2/screens/quantum_armor_*.json` and `assets/ae2/textures/guis/quantum_armor_*.png` (AdvancedAE's
  own, LGPL-3.0). Nothing from AE2AddonLib is copied (hard rule 4).

## 1. SDK feasibility (pinned SDK `814d486`)

### 1.1 What the SDK offers [V]

| Need | SDK API | Where |
|---|---|---|
| Armor item, slot, defense, toughness, KB resistance, fire resistance, rarity, stack 1 | Item declaration `template` + `components` patch (`minecraft:equippable`, `attribute_modifiers`, `damage_resistant`, `rarity`, `max_stack_size`, `enchantable`, `repairable`) | `src/content/content_declarations.rs:547-566` |
| Tick in an armor slot | `ItemPart::inventory_tick` (server; `slot` 100 feet … 103 head) | `G:11375-11384` (doc), `G:16986` |
| Per-stack attribute modifiers | `Hooks::item_attribute_modifier` (both sides, a pure function of the stack) | `G:4884` |
| Movement (walk/sprint/swim/flight speed, drift) | `Hooks::living_travel` (both peers; edits `input` and `velocity`; client prediction = server) | `G:5888`, event `G:18262` |
| Jump height | `Hooks::living_jump_power` (both; `power` writable). `living_jump` is read-only | `G:5809-5811`, `G:5731` |
| Fall negation | `Hooks::living_fall` (both; distance writable, cancellable) | `G:5663-5670` |
| Cancel a hit (lava, evasion) | `Hooks::living_incoming_damage` (server; `canceled`, `HitHost` random, source damage type) | `G:5730` |
| Absorb damage after armor | `Hooks::living_damage_pre` (server; `container.set_new_damage`) — NeoForge's `LivingDamageEvent.Pre` | `G:5392` |
| Water breathing | `Hooks::living_breathe` (server; `can_breathe`) | `G:5301` |
| Break speed | `Hooks::player_break_speed` (AE2 already implements it: `src/lib.rs:541`) | — |
| Player tick both sides | `Hooks::player_tick_pre` / `player_tick_post` (`HostSide`) | `G:3835`, `G:3846` |
| Client keys | `Registrar::register_key_mapping`, `host.mod_key_mapping(..).consume_click` (pattern: `src/wireless.rs:1381`, `:1505`); `Hooks::movement_input_update` (client; jump/sneak key presses) | `src/parts/key_mappings.rs`, `G:6254` |
| Flight | `player_abilities` / `player_set_abilities` (server, synced) | `src/host/player_modes.rs:54,74` |
| Effects, heal, fire | `living_add_effect`, `living_remove_effect`, `living_heal`, `entity_extinguish_fire` | `src/host/living.rs:376-467`, `src/host/entity_fire_frost.rs` |
| Magnet | `level_visit_entities_in`, `level_visit_experience_orbs`, `item_entity_*`, `player_touch_item`, `player_touch_orb` | `src/host/level_entities.rs`, `src/host/item_entities.rs:91-105` |
| Auto feed | `player_needs_food`, `player_feed`, `living_apply_consume_effect` | `src/host/player_food.rs:11,35`, `src/host/living.rs:359` |
| Item menus, screens, payloads | `PlayerRef::open_mod_menu` (as `src/wireless.rs`), `register_menu_screen`, `payload_handlers` (as `src/addons/advanced_ae/ui/mod.rs:40-44`) | — |
| 3D worn model | Built-in GeckoLib 5.0.0 `GeoArmorLayer` (registered from `Hooks::register_entity_layers`, `with_controllers`, static `with_tint`) | `api/builtin/geckolib/src/renderer.rs:1097-1188` |

**Finding F-1 (the gating fact).** Global `Hooks` are implemented only by AE2's `impl Hooks for Mod`
(`src/lib.rs:403-1186`); an in-fork addon gets only item/block/menu **Parts** and what `crate::api` forwards
(`aae2.md` §1 made the same finding for `register_fluid_models`). Today `api` forwards only a server player tick
(`api::menu::register_server_tick`, `src/api/menu.rs:277-295`, from `src/lib.rs:706`) and screen/overlay hooks.
`EntityPart` cannot stand in: a part on `minecraft:player` hears no tick or hurt (`src/parts/entities.rs:110-130`,
`G:12380-12470`). None of `item_attribute_modifier`, `living_travel`, `living_jump_power`, `living_fall`,
`living_incoming_damage`, `living_damage_pre`, `living_breathe`, `player_tick_pre`, `client_tick_post`,
`movement_input_update` or `register_entity_layers` reaches an addon. That is a **seam**, not an engine block.

**Finding F-2.** `living_travel`, `living_jump_power` and `living_fall` take a `LoopContext`, not a `Host`
(`src/world/phase.rs:851-883`: tags, registries, settings, side only), and `LivingView` reads hand items, not armor
(`src/entity/health.rs:494-590`). So the addon keeps a **per-side worn-state table** keyed by entity id, written in
`player_tick_pre` (which runs before travel and jump in the same tick, on both sides) from the four armor stacks,
and read by those three listeners. It is derived state, rebuilt every tick, never saved.

### 1.2 Card classification

Classes: **N** implementable now with addon-only code (`ItemPart::inventory_tick` and existing `api`); **S-hook**
needs the `aae5-seam` hook forwarding (§2.1); **S-grid** needs the wireless-link seam (§2.2); **S-menu** needs an
AE2 menu seam (§2.3). **No card is engine-blocked**: every effect has an SDK hook at `814d486`.

| # | Card | Class | Mechanism in the port |
|---:|---|---|---|
| 1 | walk_speed | S-hook | `living_travel` (both), worn table (F-2) |
| 2 | sprint_speed | S-hook | `living_travel` |
| 3 | step_assist | S-hook | `item_attribute_modifier`: `minecraft:step_height` + value (26.x attribute for Forge's `step_height_addition`) |
| 4 | jump_height | S-hook | `living_jump_power`: `power += value/8` (×2 sprinting); same vertical result as `moveRelative(…,(0,1,0))` [A: check in game] |
| 5 | lava_immunity | S-hook | `living_incoming_damage`: cancel `minecraft:lava` / `in_fire` / `on_fire`, extinguish, charge |
| 6 | flight | S-hook | mayfly in `inventory_tick` (N); speed in `living_travel`; vertical boost from `movement_input_update` jump/sneak into the client worn table, applied in the client's `living_travel` (no key packet needed: movement is client-predicted) |
| 7 | water_breathing | S-hook | `living_breathe` |
| 8 | auto_feeding | S-grid | `inventory_tick` + linked-grid extract/insert + `player_feed` + `living_apply_consume_effect` |
| 9 | auto_stock | S-grid | `inventory_tick` + linked-grid extract/insert + player inventory |
| 10 | magnet | **N** | `inventory_tick` + entity query + `player_touch_item` / `player_touch_orb` |
| 11 | hp_buffer | S-hook | attribute `minecraft:max_health` |
| 12 | evasion | S-hook | `living_incoming_damage` with the hit's random |
| 13 | regeneration | **N** | `inventory_tick` + `living_heal(1.0)` |
| 14 | strength | S-hook | attribute `minecraft:attack_damage` |
| 15 | attack_speed | S-hook | attribute `minecraft:attack_speed` |
| 16 | luck | S-hook | attribute `minecraft:luck` |
| 17 | reach | S-hook | attributes `minecraft:block_interaction_range` and `entity_interaction_range` |
| 18 | swim_speed | S-hook | `living_travel` |
| 19 | night_vision | **N** | `inventory_tick` + `living_add_effect` / `remove_effect` (toggle hotkey is S-hook) |
| 20 | flight_drift | S-hook | `living_travel` with zero input while flying |
| 21 | recharging | S-grid | linked-grid energy (cross-dimension) + other items' FE capability |
| 22 | portable_workbench | S-menu | AE2's Cell Workbench hosted by the helmet |
| 23 | pick_craft | S-menu (+S-grid) | AE2's Craft Amount screen opened from an item slot for the aimed block's key |

Totals: N 3, S-hook 15, S-grid 3, S-menu 2.

**Engine-blocked (not cards):** the worn model's **emissive glow mask** (the GeckoLib port has no
`AutoGlowingGeoLayer`/emissive layer, `renderer.rs:1097-1188`) and a **per-stack tint on the worn model**
(`with_tint` is fixed per layer). D-3 picks the substitute. Curios, Mekanism, AppliedFlux, Apothic Enchanting and Iris
hooks stay engine-blocked (not ported). Per-frame bone hiding (blades with Strength, the HUD bone) is not confirmed:
`BoneSnapshot.hidden` is public (`animation/state.rs:19-26`), but no per-stack setter was found [A, lane `aae5-render`
checks]; if absent it becomes a deliberate difference row, not a silent default.

## 2. Seams (AE2 core)

One seam lane lands first; it owns every `src/api/**`, `src/lib.rs`, `src/powered.rs`, `src/world.rs`,
`src/wireless.rs`, `sunrise-mod.toml` and `docs/addon-api.md` edit of the slice. `API_VERSION` becomes **(1, 4)**,
with **§12 Amendment aae5 (API 1.4)** in `docs/addon-api.md`. With nothing registered AE2 behaves exactly as before
(`addon-api.md` §1 rule 3), each proved by an empty-registry unit test.

### 2.1 `api::player`: hook forwarding (new `src/api/player.rs`)

```rust
/// The global hooks an addon may hear. Every method defaults to doing nothing; AE2 calls each registered
/// listener, in registration order, from its own `impl Hooks for Mod`.
pub trait PlayerHooks: Send + Sync {
    fn player_tick_pre(&self, host: HostSide, player: PlayerRef) {}
    fn client_tick(&self, host: &mut dyn ClientHost) {}
    fn movement_input(&self, host: &dyn ClientHost, event: &mut MovementInputUpdateEvent<'_>) {}
    fn attribute_modifiers(&self, event: &mut ItemAttributeModifierEvent<'_>) {}
    fn travel(&self, cx: &dyn LoopContext, event: &mut LivingTravelEvent<'_>) {}
    fn jump_power(&self, cx: &dyn LoopContext, event: &mut LivingJumpPowerEvent<'_>) {}
    fn fall(&self, cx: &dyn LoopContext, event: &mut LivingFallEvent<'_>) {}
    fn incoming_damage(&self, host: &mut dyn HitHost, event: &mut LivingIncomingDamageEvent<'_>) {}
    fn damage_pre(&self, host: &mut dyn HitHost, event: &mut LivingDamagePreEvent<'_>) {}
    fn breathe(&self, host: &mut dyn ServerHost, event: &mut LivingBreatheEvent) {}
    fn break_speed(&self, host: &dyn Host, event: &mut PlayerBreakSpeedEvent) {}
    fn entity_layers(&self, event: &mut RegisterEntityLayersEvent<'_>) {}
}
pub fn register_player_hooks(hooks: &'static dyn PlayerHooks);
```

- `src/lib.rs` adds the missing `Hooks` methods (`player_tick_pre`, `movement_input_update`,
  `item_attribute_modifier`, `living_travel`, `living_jump_power`, `living_fall`, `living_incoming_damage`,
  `living_damage_pre`, `living_breathe`, `register_entity_layers`) and appends a forward to `client_tick_post`
  (`:815`) and `player_break_speed` (`:541`). Each body is one `api::player::dispatch_*` call that returns at once
  when the registry is empty (a `OnceLock`/`RwLock<Vec<&'static dyn PlayerHooks>>`, as `src/api/menu.rs:177-185`).
- Cost: `living_travel` runs for every living entity; an addon listener must return on `kind != "minecraft:player"`
  first. The seam's empty-registry test also asserts the dispatch does not touch the event.
- Exact event type names come from `G`; the lane adjusts the signatures to the generated types without changing
  the set of hooks.

### 2.2 `api::wireless`: linkable items and the linked grid (new `src/api/wireless.rs`)

```rust
/// Let the Wireless Access Point's link slot link `item` (IGridLinkableHandler), as it links AE2's terminals.
pub fn register_linkable(item: &'static str);
/// The access point `stack` is linked to: its level and position (AE2's `ae2:link`/`ae2:link_dim` custom data).
pub fn link_of(stack: &ItemStack) -> Option<(String, Pos)>;
/// The grid behind a link: Some only when that level is loaded, the block is a WAP and it is on a grid.
/// No range check (IGridLinkedItem.getLinkedGrid). The handle is valid for this call's host only.
pub fn linked_node(host: &dyn Host, link: &(String, Pos)) -> Option<LinkedNode>;
pub fn linked_extract(host: &mut dyn ServerHost, node: LinkedNode, key: &AeKey, amount: i64, mode: Actionable) -> i64;
pub fn linked_insert(host: &mut dyn ServerHost, node: LinkedNode, key: &AeKey, amount: i64, mode: Actionable) -> i64;
pub fn linked_list(host: &mut dyn ServerHost, node: LinkedNode) -> Vec<(AeKey, i64)>;
pub fn linked_extract_energy(host: &mut dyn ServerHost, node: LinkedNode, ae: f64, mode: Actionable) -> f64;
pub fn linked_inject_energy(host: &mut dyn ServerHost, node: LinkedNode, ae: f64, mode: Actionable) -> f64;
pub fn linked_is_craftable(host: &dyn Host, node: LinkedNode, key: &AeKey) -> bool;
```

- Why a seam: `api::storage` and `api::crafting` resolve `pos` in `host.dimension()` (`src/api/storage.rs:35-80`),
  while the armor's AP may be in another level; and the WAP link slot only takes
  `powered::is_wireless_terminal` items (`src/wireless.rs:292-297`). `src/wireless.rs` gains the registry check in
  `wap_tick` and `slot_rules`; `link_of` already exists (`:383`) and is re-exported.
- `LinkedNode` is `(dimension, Pos)`; the bodies call the existing `crate::storage` / `crate::net` functions with
  that dimension instead of `host.dimension()`. [A] `crate::storage::Scope::Grid` may assume the host's level;
  the lane confirms and, if so, adds a dimension parameter internally.

### 2.3 `api::menu`: two item-hosted AE2 screens

```rust
/// AE2's Cell Workbench screen hosted by the item in `slot` of `player` (PortableCellWorkbenchMenuHost):
/// its cell slot and config live in that item's custom data.
pub fn open_item_cell_workbench(host: &mut dyn ServerHost, player: u128, slot: i32) -> bool;
/// AE2's Craft Amount screen (CraftAmountMenu.open with MenuLocators.forInventorySlot) for `key`, crafting on the
/// grid of `node`; closing returns to no screen.
pub fn open_craft_amount(host: &mut dyn ServerHost, player: u128, slot: i32, node: wireless::LinkedNode, key: &AeKey) -> bool;
```

[A] Both reuse AE2's existing screens (`src/craft_screens.rs`, the cell workbench in `src/cell_tools.rs` or
`src/misc_blocks.rs`); the seam lane reads them first and keeps their block-hosted behaviour byte-identical.

### 2.4 `api::storage`: addon powered items

```rust
/// An addon item with an AE battery (IAEItemPowerStorage): `capacity` AE, `charge_rate` AE a charger tick.
/// AE2's charger takes it, and it gets AE2's charge bar, "Stored Energy" line and a receive-only FE capability.
pub fn register_powered_item(r: &mut dyn Registrar, item: &'static str, capacity: f64, charge_rate: f64);
```

`src/world.rs:185` (`item_battery`) consults the registry after its built-in table; `src/powered.rs:155`
(`register`) attaches `PoweredBar` and `ITEM_ENERGY` to registered items as it does for `POWERED_ITEMS`. No
Energy Card logic applies to them.

### 2.5 Manifest: GeckoLib

`sunrise-mod.toml` `[dependencies]` gains `geckolib = { version = "^5.0" }` (built-in library,
`api/builtin/geckolib/sunrise-mod.toml`), required, so the armor always has a body model. [A] Built-ins resolve as
crates the way `jei` does (`use jei::api::*`, `src/jei_extra.rs:5`); the seam lane confirms with `cargo sunrise-mod
check`. D-2 records the optional alternative.

**Seam tests:** empty registries leave every forwarded event unchanged; two `PlayerHooks` run in order;
`register_linkable` makes a WAP link-slot tick link a probe item; `linked_node` is None for an unloaded level and a
non-WAP block; `item_battery("probe:x")` after `register_powered_item` is `(capacity, rate)`; `api_version() == (1, 4)`.

## 3. Shared wire: `src/addons/advanced_ae/armor/wire.rs` (owned by `aae5-seam`, lands with it)

```rust
pub(crate) enum Piece { Head, Chest, Legs, Feet }           // armor slot 103, 102, 101, 100
pub(crate) enum Setting { None, NumInput, Filter, NumAndFilter }
pub(crate) enum Apply { Passive, PassiveUse, Buff }
pub(crate) struct CardSpec { pub id: &'static str, pub key: &'static str /* UpgradeType name */, pub cost: i32,
    pub setting: Setting, pub apply: Apply, pub pieces: &'static [Piece], pub min: i32, pub max: i32,
    pub mult: f32, pub default: i32, pub blacklist: bool }
pub(crate) const CARDS: [CardSpec; 23];                       // §0.3, in UpgradeType order
pub(crate) const UPGRADE_BASE: &str = "advanced_ae:quantum_upgrade_base";
pub(crate) const PIECES: [(&str, Piece, f64 /* AE capacity */); 4];
pub(crate) const CHARGE_RATE: f64 = 20_000.0;
pub(crate) const INSTALL_TICKS: i32 = 10;
// Custom data (the port's own keys, hard rule 5): "advanced_ae:upgrades" = { "<KEY>": {toggle, value, filter, extra} },
// "advanced_ae:pending_card" (the config menu's input slot); power uses AE2's internalCurrentPower/internalMaxPower.
pub(crate) struct Installed { pub toggle: bool, pub value: i32, pub filter: Vec<(AeKey, i64)>, pub extra: bool }
pub(crate) fn installed(stack: &ItemStack) -> Vec<(usize /* CARDS index */, Installed)>;
pub(crate) fn set_installed(stack: &mut ItemStack, card: usize, v: Option<Installed>);
pub(crate) fn powered(stack: &ItemStack, card: usize) -> bool;   // FE-equivalent >= cost (F-5)
pub(crate) fn charge(stack: &mut ItemStack, ae: f64, creative: bool);
// Menus, payloads, buttons
pub(crate) const CONFIG_MENU: &str = "advanced_ae:quantum_armor_config";
pub(crate) const NUM_MENU: &str = "advanced_ae:quantum_armor_num_input_config";
pub(crate) const FILTER_MENU: &str = "advanced_ae:quantum_armor_filter_config";
pub(crate) const MAGNET_MENU: &str = "advanced_ae:quantum_armor_magnet";
pub(crate) const NET_ARMOR: &str = "advanced_ae:quantum_armor";   // client→server hotkey actions
pub(crate) enum HotkeyAction { OpenConfig = 0, ToggleMagnet, ToggleAutoStock, ToggleNightVision, Workbench, PickCraft }
pub(crate) const HOTKEYS: [(&str, &str /* default key */); 6]; // quantum_armor_config N, quantum_magnet_upgrade G, …
// The per-side worn table (F-2)
#[derive(Clone, Copy, Default)] pub(crate) struct Worn { /* per-card effective value or 0, flying, sprinting,
    jump/sneak held, boots ≥ 10 AE */ }
pub(crate) fn worn(side: LoopSide, entity: u32) -> Option<Worn>;
pub(crate) fn set_worn(side: LoopSide, entity: u32, w: Option<Worn>);
```

Unit tests: `CARDS` matches §0.3 row for row; every card id has a texture constant; `installed`/`set_installed`
round-trip; `powered` uses `AE × 0.5 >= cost` at the default ratio (`api::storage::ae_per_fe`); hotkey ids unique.

## 4. Lanes

`aae5-seam` first; then these lanes in parallel. Each owns only its files; `aae5-integrate` wires
`src/addons/advanced_ae/mod.rs` (`register_slice5`, `pub(crate) mod armor;`) and the shared data files.

| Lane | Owns | Contract |
|---|---|---|
| `aae5-items` (data) | `data/advanced_ae/sunrise/item/{quantum_helmet,quantum_chestplate,quantum_leggings,quantum_boots,quantum_upgrade_base,<23 cards>}.json`; `assets/advanced_ae/models/item/` + `items/` for the 28; `assets/advanced_ae/textures/item/quantum_*_{base,tint}.png`, `textures/item/upgrades/*.png` (not `hud_card`) | Armor: template `minecraft:netherite_<piece>`, components `equippable` (slot, `asset_id advanced_ae:quantum_armor`, netherite sound), `attribute_modifiers` (armor 4/9/6/4, toughness 10, KB 0.25), `damage_resistant #minecraft:is_fire`, `rarity epic`, `max_stack_size 1`, `enchantable 15`, `repairable advanced_ae:quantum_alloy`, `unbreakable` (D-4). Cards: template `minecraft:paper`. Item tint via `minecraft:dyed_color` with default `0x7110A5` (D-3) |
| `aae5-recipes` (data) | `data/advanced_ae/recipe/{quantum_helmet,quantum_chest,quantum_leggings,quantum_boots,quantum_*_item_reset,quantum_base_card,<23 card files>}.json`; a parse test in `src/addons/advanced_ae/recipes/tests.rs` | §0.6, 32 files (4 armor, 4 reset, 1 base card, 23 cards). Every id vanilla, under `assets/ae2/items/`, or a slice 2/5 constant |
| `aae5-armor` | `src/addons/advanced_ae/armor/{mod,item,power}.rs` | `ItemPart` per piece: `inventory_tick` in its own slot (100–103) runs `tickUpgrades` (§0.3) and the N cards (magnet, regeneration, night vision, flight mayfly); `damage_item` → `charge`, `Flow::Cancel` (never breaks); tooltip; `makes_piglins_neutral`. `register_powered_item` ×4. `register_linkable` ×4. Creative tab charged variants |
| `aae5-effects` | `src/addons/advanced_ae/armor/effects.rs` | One `PlayerHooks` impl: `player_tick_pre` fills `set_worn` on both sides; `travel` (walk/sprint/swim/flight/drift), `jump_power`, `fall`, `attribute_modifiers` (6 attribute cards), `incoming_damage` (lava, evasion), `damage_pre` (absorption 30 %), `breathe`, `break_speed`, `movement_input`. Pure helpers (`walk_delta`, `jump_bonus`, `absorb`, `evade`) unit-tested against §0.4 numbers |
| `aae5-grid` | `src/addons/advanced_ae/armor/grid.rs` | auto_feeding, auto_stock, recharging via `api::wireless::linked_*`; called from `aae5-armor`'s tick through `pub(crate) fn tick_grid_cards(host, player, slot, stack)` |
| `aae5-ui` | `src/addons/advanced_ae/armor/{menu,screen,hotkeys}.rs`; `data/advanced_ae/sunrise/menu/quantum_armor_*.json`; `assets/ae2/textures/guis/quantum_armor_{config,setting_config,filter_config,magnet}.png` | Config menu (4 disabled armor slots, 1 card slot, 10-tick install, toggle/configure/uninstall rows), num-input, filter, magnet screens; key mappings and `client_tick` polling → `NET_ARMOR`; server handler: open config, toggles with action-bar "ON/OFF", workbench and pick-craft through `api::menu` (§2.3) |
| `aae5-render` | `src/addons/advanced_ae/armor/render.rs`; `assets/advanced_ae/geckolib/{models,animations}/armor/quantum_armor*.json` (paths as the GeckoLib port resolves them [A]); `assets/advanced_ae/textures/item/quantum_armor{,_tint}.png`; the atlas entry for them | `entity_layers`: four `GeoArmorLayer`s (base) + four tint layers (`with_tint(0x7110A5)`), hiding stock armor for `minecraft:player`, `armor_stand` and humanoid mobs; idle animation when the full set is worn |

Hard rule 2 is relaxed exactly as listed: `aae5-seam` creates `armor/wire.rs` and `pub(crate) mod armor;` with an
empty `armor/mod.rs` so the other lanes add files under it without touching `mod.rs` of the addon.

## 5. `aae5-integrate`

1. `register_slice5` calls `armor::register(r, cx)` (items, parts, powered and linkable registration, hooks, menus,
   key mappings, payloads).
2. **Lang** `assets/advanced_ae/lang/en_us.json`: the 28 item names (§0.3 / `AAEItems.java:109-168`: "Quantum
   Helmet" … "ME Recharging Card", "Portable Workbench Card", "Pick Craft Card", "Quantum Upgrade Base Card"), the
   23 `gui.upgrades.advanced_ae.<Name>Upgrade` keys, the tooltips and messages used, the 6 `key.advanced_ae.*`
   labels and category. Text copied from upstream's generated `en_us.json` by the lane.
3. **Creative tab**: after slice 2's items, the four pieces (empty, then charged), the base card, the 23 cards in
   `AAEItems` order.
4. **Tags**: `c:armors` + `c:armors/{helmets,chestplates,leggings,boots}` (from `forge:`), and vanilla's
   `minecraft:head_armor`, `chest_armor`, `leg_armor`, `foot_armor` and `enchantable/*` so enchanting works [A].
5. **README** and **PARITY**: the Item rows move to untested; the Quantum Armor section is split per §8.
6. `cargo test`, `cargo sunrise-mod build`, policy scan.

## 6. In-game tests (`aae5-ingame`, `WORLD=AE2TestAAE5`, `tests/addons/advanced_ae/ingame.sh`)

Reuse the slice 1/2 helpers. New helpers: `aae_armor <piece> [cards…]` gives a charged piece with cards installed
by `item modify`/custom data, `aae_power <slot>` reads `internalCurrentPower`, `aae_attr <id>` reads
`attribute @s <id> get`.

1. **Items and recipes.** Each of the 32 recipes in a crafter yields its item; a reset recipe returns a piece with
   no `advanced_ae:upgrades`, no power, no link. Each of the 28 items has non-missing icon pixels in the HUD.
2. **Armor stats.** Full set worn: `attribute @s minecraft:armor get` = 23, `armor_toughness` = 40,
   `knockback_resistance` = 1.0 (4 × 0.25). `/damage` 10 in creative-off: health and the AE spent match the
   absorption formula (§0.2). A piece never loses durability.
3. **Power.** In an `ae2:charger` on a creative cell, a piece charges by 20 000 AE a tick [A: charger semantics] and
   stops at capacity; the bar and "Stored Energy" tooltip show.
4. **Link.** A piece in the WAP's link slot comes out linked; the tooltip says Linked; it works from another
   dimension (auto_feed in the Nether with the AP in the Overworld).
5. **Install UI.** Hotkey N opens the config screen; a card in the input slot installs after 10 ticks; a wrong-piece
   card stays; toggle, set value, uninstall (card returns) each round-trip after `kit_relaunch`.
6. **Each card** (enabled + powered, then disabled, then unpowered — the effect must stop in the last two):
   walk/sprint/swim speed (distance over 40 ticks of scripted input vs. bare), step assist (walk up a 3-block step),
   jump height (apex y), lava immunity (stand in lava 100 ticks, health unchanged), flight (`mayfly` true; removing
   the chestplate clears it), flight drift (velocity decay with no input), water breathing (air stays 300 under
   water), auto feed (food 10 → refilled from the grid, a bowl returned), auto stock (count kept at the filter
   amount both ways), magnet (items 10 blocks away picked up; blacklist respected; orbs absorbed), HP buffer
   (`max_health` 40), evasion (≈30 % of 200 `/damage` hits cancelled, 15–45 % accepted), regeneration (+1 HP/tick),
   strength/attack speed/luck/reach (attribute values), night vision (effect present, removed on toggle), recharging
   (grid AE down, piece and an inventory wireless terminal up), portable workbench (hotkey C opens the Cell Workbench
   with the helmet's cell), pick craft (hotkey V on a craftable block opens Craft Amount; on a non-craftable block
   the "not craftable" message).
7. **Render.** Full set worn in F5: GeckoLib armor pixels (tint `quantum` mode from `aae2.md` §6) on the body, no
   stock netherite texture.
8. **Persistence.** Cards, values, filters, link and power survive `kit_relaunch`; mayfly is restored only if the
   chestplate still has Flight.

## 7. Findings

- **F-1** Global hooks reach an addon only through `api` forwarding (§1.1). The `aae5-seam` hook set is the
  smallest that covers the 15 S-hook cards.
- **F-2** Travel/jump/fall listeners have no host; a per-side worn table filled in `player_tick_pre` is the
  structural answer, not a fallback.
- **F-3** Movement is client-predicted: speed, flight boost and drift must run in the client's `living_travel`
  (both peers fire it), not as server velocity writes as upstream's server half did. Upstream's
  `KeysPressedPacket` becomes unnecessary.
- **F-4** Upstream's armor-index gating also ticks a piece in main slots 0–3 (§0.1). The port gates on 100–103.
- **F-5** Upstream compares costs in FE but charges AE, and charges BUFF cards even when unpowered. Kept verbatim
  (D-5).
- **F-6** `/tmp/aae-up` was removed before this commit; Java line numbers above were not kept, file paths were.

## 8. New PARITY rows

| Row | Status after integrate | Note |
|---|---|---|
| Quantum armor 3D model (GeckoLib) | untested | `aae5-render` |
| Worn model emissive glow mask | engine-blocked | No emissive layer in the GeckoLib port (D-3) |
| Per-stack tint colour on the worn model / style screen | deliberate difference or engine-blocked | D-3 |
| Pattern encoder in a Curios slot | engine-blocked | Curios not on Sunrise |
| Mekanism / AppliedFlux armor charging | engine-blocked | Not ported |
| Flight up/down boost and drift input | deliberate difference | Read from client movement input, not a key packet (F-3) |

## 9. Lane order and ownership

| Lane | After | Owns |
|---|---|---|
| `aae5-seam` | `main` @ `ad8af29` | `src/api/{player,wireless}.rs` (new), `src/api/{menu,storage,mod}.rs`, `src/lib.rs`, `src/world.rs`, `src/powered.rs`, `src/wireless.rs`, the two AE2 screens touched by §2.3, `sunrise-mod.toml`, `docs/addon-api.md` §12, `src/addons/advanced_ae/armor/{mod,wire}.rs` |
| `aae5-items`, `aae5-recipes` | `main` | data only (§4) |
| `aae5-armor`, `aae5-effects`, `aae5-grid`, `aae5-ui`, `aae5-render` | `aae5-seam` | §4 files |
| `aae5-integrate` | all | `src/addons/advanced_ae/mod.rs`, lang, creative tab, tags, README, PARITY |
| `aae5-ingame` | `aae5-integrate` | `tests/addons/advanced_ae/ingame.sh`; PARITY statuses from evidence |

`aae5-items` and `aae5-recipes` start at once. The seam is the only serial step; it can itself split into
`aae5-seam-hooks` (§2.1, §2.5) and `aae5-seam-grid` (§2.2–§2.4) if two workers are free, since their files are
disjoint apart from `src/api/mod.rs` (two `pub mod` lines and the version line, owned by `-hooks`).

## 10. Open decisions (recommended option first)

- **D-1 How addons hear global hooks.**
  - (a) `api::player::PlayerHooks` forwarding a fixed set (§2.1). Small, typed, empty-registry safe.
  - (b) A generic forward of every `Hooks` method to addons. Wider than slice 5 needs and touches every hook.
- **D-2 Worn armor model.**
  - (a) GeckoLib (built-in) `GeoArmorLayer` with upstream's geo model, base and tint textures; required dependency.
  - (b) Vanilla equipment layers with new flat textures: no upstream art exists for them, so it would be new art.
  - (c) Optional GeckoLib dependency and no body model without it (a visible degradation; not recommended).
- **D-3 Armor colour.**
  - (a) Fixed purple `0x7110A5` on the worn tint layer and `minecraft:dyed_color` for the icon; the style screen and
    glow mask are PARITY rows (engine-blocked) until GeckoLib gains per-stack tint and emissive layers.
  - (b) Bake the glow into the tint texture: no copied pixels change meaning, but it is a modified upstream asset.
- **D-4 Durability.**
  - (a) `minecraft:unbreakable` plus `damage_item` charging AE: the same outcome as upstream's `damageItem → 0`.
  - (b) Keep `max_damage` and refill it every tick: noisy and visible in tooltips.
- **D-5 Upstream cost quirks (F-5).**
  - (a) Keep them verbatim (FE-compare, AE-charge, BUFF charged when unpowered), so balance matches.
  - (b) Compare in AE and skip charging unpowered cards.
- **D-6 Slice split.**
  - (a) One slice as specified, lanes in parallel after the seam.
  - (b) Ship the armor, the 3 N cards and the 15 S-hook cards first (`aae5`), and the 5 S-grid/S-menu cards in a
    follow-up (`aae5b`) once their AE2 seams are reviewed.
