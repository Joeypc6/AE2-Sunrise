# AE2 base: network, power, buses and quantum bridge in game

- **Date:** 2026-12-08
- **Mod:** `ae2` built with `cargo sunrise-mod`, base `int/ae2-base` `6b04e51`
- **Test commit:** `b2ce35f` (`tests/ae2/net_power.sh`; no `src/**` change)
- **Sunrise Dev build:** `814d486`
- **Platform:** native Linux x86_64, local singleplayer started and stopped by `tests/ingame.sh`, offscreen. No shared or live server was touched. This is not a Windows PC run.

```sh
WORLD=AE2TestNet EVIDENCE=docs/evidence/ae2-base/net_power EVIDENCE_NAME=ae2-net-power tests/ingame.sh tests/ae2/net_power.sh
```

**Result: pass=104 fail=2 skip=0** ([`ae2-net-power-b2ce35f.log`](ae2-net-power-b2ce35f.log)). The command exits 1 because of the two failures, both the bug below.

## Per-row verdicts

| `PARITY.md` row | Checks | Verdict |
|---|---|---|
| Channel modes (`channels` option, `/ae2 channelmode`) | 20 pass | Ready for `Same` |
| Energy cells and dense cells: storage, fill look, comparator output | 23 pass, 2 fail | Stays `Untested`: bug found |
| Parts and facades placed onto a cable bus from the block beside it | 7 pass | Ready for `Same` |
| Quantum network bridge | 20 pass | Ready for `Same` |
| Idle devices sleep until they have work (TickRates) | 7 pass | Ready for `Same` |
| Toggle buses and quartz fiber | 18 pass | Ready for `Same` |
| Vibration chamber | 9 pass | Ready for `Same` |

"Ready" rests on these Linux runs. Two of the rows' current notes say "not yet tested on the PC" or name a Linux VM run; if `Same` needs a PC run, they still lack one.

## Bug: an empty energy cell on a creative-powered network reads full

A new `ae2:energy_cell` beside an `ae2:creative_energy_cell` holds no AE (no `internalCurrentPower`), but its block state is `fullness=4` and a comparator reads 15. Removing the creative cell turns the same cell to `fullness=0`, comparator 0. Screenshot: [`beside a creative cell`](ae2-net-power-b2ce35f-energy-cell-beside-creative.png).

Expected: `fullness=0`, comparator 0. Upstream AE2 (`main`, `EnergyCellBlockEntity.updateStateForPowerLevel`) takes the fill level from the cell's own storage (`stored.getAmount() / stored.getMaximum()`), and the creative cell does not fill other cells.

Cause, from reading `src/net.rs` (not changed here):

- line 1483: a power group with a creative cell has its pooled energy set to the group's whole capacity;
- line 1522: no share of that energy is written to the group's cells, so they stay empty;
- lines 1587 to 1594 (`apply_looks`): each cell's fill and comparator come from the pooled energy over the pooled capacity, not from what the cell holds.

Only the energy cell was run beside a creative cell; the dense cell goes through the same lines.

## What the run shows

**Channel modes.** A smart cable behind a controller with 11 interfaces: `default` gives 8 a channel (the first cable carries 8), `x2` and `infinite` give all 11, and `default` again gives 8. The same run with no controller: `default` has `too_many=true` and 0 active, `x2` and `infinite` have `too_many=false` and 11 active. Setting `channels` in `common.json` and running `/ae2 reloadconfig` has the same effect. In the bus section, `infinite` also runs 40 import buses behind one glass cable, more than `x4` would carry. `x3` and `x4` were not run.

**Energy cells.** Both cells start empty (0 AE, `fullness=0`, comparator 0). Vibration chambers charge them: the energy cell to 117,004 AE (`fullness=2`, comparator 9), the dense cell to 448,217 AE (`fullness=1`, comparator 4). Both keep AE, look and comparator reading without the generators and after a game restart. A device running on a charged cell drains it (row 7's network, 32,000 to 31,734 AE).

**Part placement.** With real item uses, and the crosshair target logged before each: a terminal used on the floor under a cable bus goes onto its down side, a facade used on the block to the east goes onto its east side, and an export bus used on the block to the west goes onto its west side. Both parts are then active nodes.

**Quantum bridge.** Two flat 3×3 bridges 31 blocks apart form (chamber, edges, corners). With singularities of one frequency, the far interface joins the near controller's grid, counts items stored on the near side, and the near side counts items stored from the far side. Taking one singularity out cuts it off. The same holds for a far bridge in the nether: online, powered from the overworld, counting the overworld's items.

**Idle devices.** AE2's own timing (`AE2_PERF`) counts block entity runs per tick: 4.5 with no buses, 6.7 with 40 idle import buses, 12.1 with the same 40 working. Buses that ran every tick would add 40. An idle bus took a newly inserted item after 30 ticks and it reached network storage.

**Toggle buses and quartz fiber.** The toggle bus joins its front side only with redstone, the inverted one only without it. A quartz fiber powers a second network that stays a separate grid: neither side sees the other's items. AE generated on one side is stored in an energy cell on the other.

**Vibration chamber.** Four coal burn and deliver 32,000 AE into an energy cell on a network that had none, and that AE then powers an interface.

## Not covered

- Toggle buses, quartz fiber and the idle buses were set with `setblock` cable bus data, not placed by hand. Hand placement is the part placement row.
- Singularities were given a frequency by command, not made by a blast or inserted through the chamber's screen. A bridge was not checked after a restart or with its far chunk unloaded.
- Sleep was measured with import buses only; export buses, storage buses and interfaces were not measured separately.
- How AE is split between several cells on one network was not compared with AE2.
- Vibration chamber fuels other than coal, and the effect of its cards, were not measured.
- Part placement ran in creative mode, so item consumption was not checked.
- The log's closing warnings list covers only the game after the restart (`kit_launch` truncates the game log).

## Earlier runs

Not kept. The first had 5 failures: the 2 above and 3 test mistakes (a pattern that stopped at a part's empty `nbt: {}`, twice, and an exact comparison of a floating-point AE total).

Screenshots: [`channel runs`](ae2-net-power-b2ce35f-channel-runs.png), [`charged cells`](ae2-net-power-b2ce35f-energy-cells-charged.png), [`part and facade`](ae2-net-power-b2ce35f-part-and-facade-on-bus.png), [`quantum bridge`](ae2-net-power-b2ce35f-quantum-bridge.png), [`nether side`](ae2-net-power-b2ce35f-quantum-bridge-nether.png), [`quartz fiber`](ae2-net-power-b2ce35f-quartz-fiber.png), [`vibration chamber`](ae2-net-power-b2ce35f-vibration-chamber.png).
