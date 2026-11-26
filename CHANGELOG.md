# Changelog

## Unreleased

Closer to Java AE2 15.4.12:

- Pinned to Sunrise Dev 2026-11-26 (`ba1f24e`).
- The annihilation plane keeps its enchantments (and its name) when it is broken or dismantled.
- The formation plane uses items as Java's fake player does: seeds, carrots, redstone and string are planted or
  placed, blocks take their facing and keep their components, and an item that places nothing is no longer thrown.
  It replaces whatever the game calls replaceable, throws at most a stack's maximum, and counts every entity within
  8 blocks for its entity limit.
- Terminals fill and empty any fluid container on the cursor (mod tanks, cells and buckets), not only buckets.
- Planes pick up and place fluids as a bucket does: waterlogged blocks, bubble columns and mod fluids.
- "Sync with JEI search" works both ways, and "Clear JEI search on open" clears JEI's search.
- The terminal style is saved; `terminalMargin`, `useTerminalUseLargeFont` and `useColoredCraftingStatus` are
  honoured.
- Crafting CPUs take the name of a renamed crafting block; the crafting screens use AE2's translated lines.
- Spatial pylons light up while powered, as in Java.
- Removed two workarounds the pinned build no longer needs.
