# Why AE2 adds 113k block states, and how to cut them (proposal, nothing changed yet)

The game reports 148,810 block states with AE2 + Jade and 35,723 with Jade alone. AE2 adds 113,087; resource
loading goes 21.5 s → 36.1 s (`load items` 20.8 s → 32.3 s).

Counted from the content's block definitions (`data/ae2/sunrise/block/*.json`): each block's own `state_properties`
times its template's vanilla properties. The total is 113,055, within 32 of the engine's own count.

## Where they come from

| Group | Blocks | States | What they are |
|---|---|---|---|
| `hz_fcb*` | 768 | 24,576 | Legacy shape twins of the cable bus from before W1, kept only so old worlds load. Template `skeleton_skull` (rotation 16 × powered 2 = 32 each, none used). |
| `hz_fcable_*` | 85 | 22,848 | Legacy smart/covered/glass stand-ins from before W1. Template `beacon`; 7 booleans each (`x_*` arms and lights), up to 2^7 = 128 states. |
| `hz_fcl*` | 64 | 2,048 | Legacy light twins from before W1. Template `skeleton_skull` (32 each). |
| Plain cables | 85 | 10,880 | Template `chorus_plant` (6 booleans = 64) × their own `x_core` (2). Still used: a cell's cable id, drawing before meshing, and guide scenes. |
| Quantum ring and link | 2 | 12,288 | `facing` 6 × `power` 2 × `qnb` 4 × six `side_*` booleans 64 × `update` 2. Java's ring and link have `FORMED` only (2 states each). |
| Crafting blocks (on `barrel`) | 8 | 25,344 | Six `side_*` booleans (the formed multiblock's connected look), `structure`, `powered`; the monitor also has `spin` (12,288 alone). Then ×12 for the barrel's `facing` and `open`, which AE2 never uses. Java: `FORMED` and `POWERED` (4; the monitor 24 with `FACING`). |
| Other AE2 blocks | 130 | about 15,000 | Mostly real properties (controller 432, spatial pylon 360), some with template extras. |

Three causes, in order of size:
1. **Legacy migration twins: 49,472 states (44%).** They exist only so a world saved before W1 finds its blocks;
   `bus::migrate` then turns each into today's cable bus from its block entity data.
2. **Connected-texture booleans as block states: about 37,000.** Crafting blocks and the quantum ring/link have six
   `side_*` booleans (×64). Java draws these from model data (`IModelData` / `ModelData`, its baked models'
   connected textures), not block states.
3. **Template properties AE2 doesn't use: ×12 on the barrel blocks, ×32 on the skull ones.**
   - Most of the barrel's ×12 shows in the crafting row above.
   - The skull's ×32 is the bulk of the legacy rows.

## Proposal (cheapest and safest first)

1. **Legacy twins: about −48,500 states (−43%), no gameplay change.**
   - Put `hz_fcb*` and `hz_fcl*` on a single-state template that has a block entity, as `hz_fcable_*` already
     are (`beacon`: one state, keeps a block entity). 832 × 32 → 832 states.
   - Drop the `x_*` booleans on `hz_fcable_*`: migration reads the block entity's compound, not the state; a saved
     state naming a property the block no longer has loads as the default. 22,848 → 85.
   - Before the change, test that a pre-W1 world still converts:
     - a saved state with unknown properties must still resolve to the block;
     - the block entity's data must still be read.
     If the template change also changes the block entity's type id, the old data can't be read; then keep the
     template and only drop properties.
   - Better still, a Sunrise block-id alias or remap would let these blocks go entirely. Missing API; file it
     through Missing APIs.
2. **Crafting blocks off the barrel template: about −23,000.**
   - The barrel's `facing`/`open` mean nothing to them.
   - A template with a block entity and no state properties (`beacon`) divides those blocks by 12.
   - Same caution as above: the saved block entity type must still match. If the barrel's item slots are used
     (the crafting blocks keep no items in Java), keep them.
3. **Connected textures out of block states: about −14,000 more after step 2, the 1:1 way.**
   - Draw the formed look (the six neighbour sides) from the block entity, as the cable bus already does, or from
     model data once Sunrise has a block-model-from-block-entity API.
   - That API is related to sunrise#6579, the tint-from-block-entity request.
   - Leaves crafting blocks with `formed`/`powered` (and the monitor's `facing`), and the quantum ring/link with
     `formed`: Java's sets.

Steps 1 and 2 bring AE2's added states from 113k to about 41k. Step 3 brings it to about 27k: the plain cables
(10.9k) and the other blocks' real properties (about 15k). Step 1 alone should
take most of the 15 s of added load time, since the legacy blocks are 44% of the states.
