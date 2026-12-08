# Backrooms: No Way Out — read-only autosplitter

`BackroomsNoWayOut.asl` is a LiveSplit Scriptable Auto Splitter for
**Backrooms: No Way Out**. It reads the game process without injecting,
patching, or writing to the game.

## Install

1. LiveSplit → right-click → **Edit Layout** → **+** → **Control** →
   **Scriptable Auto Splitter**.
2. Set **Script Path** to `BackroomsNoWayOut.asl`.
3. Start the game. The script attaches to
   `BackroomsNoWayOut-Win64-Shipping` automatically.

## What it does

- Starts the timer when a playable level world becomes live.
- Splits when the next playable level world becomes live; empty and loading
  worlds are ignored, so a death reload does not add a split.
- **Level 8:** splits when every living player is in the exit, before the final
  cutscene.
- **Level 37:** splits at cutscene start from a player pawn's cutscene-start
  signal. Entering Level 37 does not split.
- Pauses Game Time whenever the current map is not playable. The layout must use
  **Game Time**.
- Resets on the main menu or level select after a level, but only while the run is
  active. A finished run remains finished when the game returns to the menu.
  The **Reset on main menu** option is enabled by default and can be turned off.
- Map changes are printed in LiveSplit's debug log.
