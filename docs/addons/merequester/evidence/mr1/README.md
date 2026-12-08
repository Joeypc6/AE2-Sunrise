# ME Requester slice 1: in-game evidence

One clean singleplayer in-game session against the slice 1 requester, run with the kit's local `sunrise-ctl` socket (the kit starts and stops its own game; no shared or live server was touched).

**Result: `RESULT pass=18 fail=0 skip=0`**

## What was run

| Item | Value |
|---|---|
| Source | `int/mr1` at `f600380` (includes the `"owned_slots": []` menu fix) |
| Release gate | `RELEASED = &["merequester"]` in `src/addons/mod.rs`, set for this run only and reverted before the evidence commit |
| Sunrise Dev build | `814d486` |
| Platform | Linux x86_64, game offscreen (radv Vulkan) |
| Date | 2026-12-08 |
| Game log | clean: the only warning is `radv is not a conformant Vulkan implementation` |

Commands:

```sh
# src/addons/mod.rs temporarily edited to: pub const RELEASED: &[&str] = &["merequester"];
cargo sunrise-mod build
EVIDENCE=docs/addons/merequester/evidence/mr1 EVIDENCE_NAME=mr1 bash tests/ingame.sh docs/addons/merequester/evidence/mr1/run.sh
```

`run.sh` is the slice 1 driver. The two pattern fixture lines use AE2's `id|damage|max|components` keys (for example `"1*minecraft:oak_log|0|0|"`).

## Files

| File | What it is |
|---|---|
| `run.sh` | the test driver that was run |
| `ingame.log` | the run's output; the kit names it `mr1-f600380-dirty.log` because `src/addons/mod.rs` was edited, and the file and screenshot names here drop that prefix |
| `requester-placed.png` | requester placed and joined to the ME cable |
| `requester-screen-empty.png` | the requester menu on first open |
| `requester-screen-configured.png` | row 0: ghost oak planks, amount 16, batch 4, after submit |
| `requester-screen-missing.png` | row 1: ghost birch planks, amount 4, batch 4, set while birch logs are absent |
| `requester-after-relaunch.png` | the same two rows after `kit_relaunch` (world saved, game restarted) |

## The 18 checks

| Section | Checks |
|---|---|
| Fixture | controller, drive, crafting CPU and pattern provider online; oak logs inserted into ME storage |
| Block, grid, channel | requester joins the grid, uses 1 channel, starts `active=false`, goes offline when the cable is removed and online when it is restored |
| UI and autocrafting | requester menu opens; autocrafting reaches at least 16 oak planks; requester returns to `active=false` |
| Missing and retry | requester goes `active=true` with birch logs absent; after logs are inserted it crafts at least 4 birch planks and returns to `active=false` |
| Persistence | requester is online after `kit_relaunch`; the menu shows the saved rows |
| Cleanup | breaking the requester removes its grid node |

## What the screenshots show and don't show

- Ghost items, amount and batch fields, and the submit flow are visible in `requester-screen-configured.png`.
- The relaunch screenshot shows both configured rows (items, amounts, batches) restored.
- `requester-screen-missing.png` shows the configured row. The `MISSING` state itself is proven by the `active=true` block-state check, not by the screenshot: the mouse tooltip ("Submit Changes") covers row 1's status icon in that frame.
- Only items were used as ghost keys; no fluid key was tested.

## Platform note

This run was on native Linux, not the Windows PC. `docs/addon-templates/PARITY.md` says Linux VM runs are not counted as evidence. `PARITY.md` was updated from this run as the task directed; a Windows re-run is the way to settle that if the rule is meant to hold for this run.
