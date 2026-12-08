# AE2-Sunrise Addon Seams — `s0-ingame` Evidence

- **Base commit:** `0b80e1c4bcf7410d791ff3500f7238dbaab807bd` (`int/seams`)
- **Mod:** `ae2` (`15.4.16`, `src/addons::RELEASED = &[]`)
- **Sunrise Dev build:** `814d486` (game `26.3`, `Linux x86_64`)

## 1. In-Game AE2 Regression Check

Command:

```sh
EVIDENCE=docs/evidence/seams EVIDENCE_NAME=ingame-ae2-regression tests/ingame.sh kit
```

Result: **PASS** (`pass=14 fail=0 skip=0`, exit code `0`).

Artifacts:
- Log: [`ingame-ae2-regression-0b80e1c.log`](ingame-ae2-regression-0b80e1c.log)
- Screenshot: [`ingame-ae2-regression-0b80e1c-fixture.png`](ingame-ae2-regression-0b80e1c-fixture.png)

Checks verified in singleplayer Sunrise (`AE2Ingame` fresh world + `kit_relaunch` persistence):
- ME network fixture comes up online (controller, drive with 64k cell, cable port)
- Storing and counting items through the ME interface (10 diamonds, 5 emeralds)
- Unpowered state transitions (removing creative energy cell takes drive offline; restoring brings it online)
- World save and restart persistence (`kit_relaunch`: drive online, 10 diamonds preserved)
- No AE2 warnings, errors, or panics in the game log.

## 2. External Seam Probe (`tests/probe/main.rs`)

Because D1=in-fork bundles addons inside `ae2` (with `RELEASED = &[]` at this commit), `tests/probe/main.rs` is an external Cargo integration test crate that imports `mod_ae2::api` from outside the crate and exercises every public seam:

| Seam | Test | What is verified |
|---|---|---|
| Shared (`api`) | `probe_shared_api_surface` | `API_VERSION`, `api_version()`, `ExternalNode`, `MachineTime`, `register_machine`, `GenericStack`, `Actionable`, `AmountFormat`, `FuzzyMode`, `ApiError` |
| 1 `storage` | `probe_seam_storage_keys_and_signatures` | `key_to_string`/`key_from_string` round-trips for items and fluids + all public function signatures (`grid_status`, `list`, `amount_of`, `insert`, `extract`, `energy`, `extract_energy`, `inject_energy`, `key_of_stack`, `stack_of_key`) |
| 2 `crafting` | `probe_seam_crafting_links_and_signatures` | `CraftingLink`, `Requester`, `JobState::Unknown`, `status`, `links_of`, `take_ended` + public signatures (`is_craftable`, `craftables`, `is_requesting`, `request`, `cancel`) |
| 3 `keys` | `probe_seam_keys_registry_and_roundtrip` | Registering `probe:gas` with `KeyTypeSpec` and `KeyBridge`, idempotency, conflict/built-in rejection, `key_type`, `key_types`, `spec_of`, `keys::key`, and `^probe:gas^...` save-string round-trip |
| 4 `hosts` | `probe_seam_hosts_registries_and_signatures` | `HostSpec`/`HostKind`, `host_slots`, `register_cell_handler` (accepts `probe:infinity_cell`, rejects built-in AE2 cell), `register_cluster_rule`, `register_pattern_extension`, `CpuRole`, plus `register_host`, `register_cpu_block`, `basic_cell` signatures |
| 5 `device` | `probe_seam_device_builders_and_signatures` | `DeviceNode::new`, `.without_channel()`, `.owned_by()`, plus `report_device_node`, `remove_device_node`, `device_status` signatures |
| 6 `menu` | `probe_seam_menu_consts_and_signatures` | `PROVIDER_*` button consts + all 9 public menu/screen helper signatures |

Command:

```sh
cargo test --test probe
```

Result: **PASS** (`7 passed; 0 failed; 0 ignored`).

## 3. Unit Tests & Manifest Check

- `cargo sunrise-mod check`: **PASS** (exit code `0`)
- `cargo test --no-fail-fast`: **PASS** (`316 passed; 0 failed` unit tests + `7 passed; 0 failed` probe integration tests)
