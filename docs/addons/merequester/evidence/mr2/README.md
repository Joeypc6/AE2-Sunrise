# ME Requester slice 2 (Requester Terminal): in-game evidence

One singleplayer in-game session against the slice 2 terminal, run with the kit's local `sunrise-ctl` socket (the kit starts and stops its own game; no shared or live server was touched).

**Result: `RESULT pass=52 fail=0 skip=3`** (the 3 skips are the slice 1 placeholders in the suite; slice 1 evidence is in [`../mr1/`](../mr1/README.md))

## What was run

| Item | Value |
|---|---|
| Source | `fd6e16b`: `int/mr2` at `3e4b4aa` plus the slice 2 test script; clean tree |
| Release gate | `RELEASED = &["merequester"]` as committed |
| Sunrise Dev build | `814d486` |
| Platform | Linux x86_64, game offscreen (radv Vulkan) |
| World | `AE2TestMR2`, deleted and created by the run |
| Date | 2026-12-08 |
| Game log | clean: the only warning is `radv is not a conformant Vulkan implementation` |

Command (`run.sh`):

```sh
WORLD=AE2TestMR2 tests/ingame.sh tests/addons/merequester/ingame.sh
```

## Files

| File | What it shows |
|---|---|
| `run.sh` | how to repeat the run |
| `ingame.log` | the run's output; the kit names it `mr2-fd6e16b.log`, and the screenshot names here drop that prefix |
| `terminal-placed.png` | the flat terminal beside a cable, powered with a channel |
| `terminal-bus-placed.png` | the terminal placed by hand on a cable bus side |
| `terminal-two-requesters.png` | the screen on open: "Beta Stock" sorts first, with its five slots |
| `terminal-default-group.png` | scrolled down: the "ME Requester" group |
| `terminal-search-edit.png` | search `me req`; oak planks, amount 8, batch 4 set from the terminal |
| `terminal-missing-status.png` | search `beta`; the birch planks request shows the red `MISSING` icon |
| `terminal-offline.png` | "No ME Requesters found!" while the terminal's cable is removed |
| `terminal-on-cable-bus.png` | the screen opened from the cable bus form |
| `terminal-name-order.png` | two "Beta Stock" requesters under one header, the lower position first |

The screenshots are lossless crops of the 1600x900 frames.

## Differences from `slices/mr2.md` §6

- **Step 1** also loads a birch pattern. Without any pattern the request stays `IDLE`, so step 6 could never reach `MISSING`.
- **Step 8** removes the cable at `46 100 2`, not `45 100 1`. In the §6 fixture the drive and pattern provider bridge `45 100 1`, and the first run confirmed the terminal stayed online with that cable removed.
- **Step 6** reads the status icon's pixel colour: green before the edit, red afterwards, on the same open screen.

Checks added beyond §6:

- the item's name;
- row 1 mapped to "Beta Stock" before any search;
- Enter submitting a field;
- an unmatched search;
- the item placed by hand on a cable bus side;
- a named requester item placed by hand, and the order by position within one name.

## Not covered

The `LINK` / `EXPORT` lock, fluid keys, the mouse wheel, two players on one terminal, idle power, light level, the powered-without-channel model, the recipe and the drops.

## Defect found: a `MISSING` request does not stay `MISSING`

While a request's ingredients stay absent, its saved status alternates between `MISSING` (1) and `PLAN` (3) about every 20 ticks. The client shows `PLAN` as idle, so the status icon alternates red and green and the requester's `active` blockstate blinks. `slices/mr1.md` says a retry that is still missing ingredients stays `MISSING`.

A separate probe (one requester, a birch pattern, no birch logs, sampled every 7 ticks) read `MISSING` in 20 of 40 samples and `PLAN` in the other 20:

```
tick=255 active=true  status: 1b
tick=262 active=true  status: 1b
tick=269 active=true  status: 1b
tick=276 active=false status: 3b
tick=283 active=false status: 3b
tick=290 active=false status: 3b
tick=297 active=true  status: 1b
```

Cause: `try_request_slot` (`src/addons/merequester/logic/mod.rs`) sets `Plan` on `ApiError::Calculating`, also when the slot was `Missing`, and the requester asks again only after the 20-tick idle cadence. The asynchronous planner (`7c6183d`) came after the slice 1 evidence run. Not fixed here.

## Platform note

As for slice 1, this run was on native Linux, not the Windows PC, and a Windows re-run is still open.
