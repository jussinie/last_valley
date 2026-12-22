# The Last Valley (MVP)

A turn-based 2D hex strategy prototype built in **Godot 4**. Hold the **Central Landmark** with a soldier for **5 consecutive rounds** to win.

## Launching the Game

1. Open this folder in **Godot 4** (tested on Godot 4.7) and press **Run (`F5`)**, or launch from the terminal:
   ```bash
   godot --path .
   ```
2. The project launches directly into the playable 7×7 hex match with no menu friction.

## Controls & How to Play

- **Left-click a hex:** Select the hex to inspect its terrain, feature, owner, building, and unit in the right panel.
- **Right-click / `Esc`:** Deselect the current hex.
- **Economic Actions (1 per turn):**
  - **Claim Tile (`2 Prod`):** Claim an unowned, passable hex adjacent to your territory.
  - **Build Mine (`4 Prod`):** Build a mine on one of your owned plains hexes (`+2 Prod/turn`).
  - **Recruit Soldier (`5 Prod`):** Spawn a soldier at your capital (requires an unoccupied capital).
- **Soldiers (1 action per unit per turn):**
  - Click a friendly ready soldier to highlight **legal 1-hex moves** (green) and **adjacent enemy targets** (red/orange).
  - Click a highlighted hex to **move** or **attack** for fixed damage (`4` dmg vs `10` HP). Mountains and occupied hexes block movement.
- **End Turn:** Runs the Rival AI's turn (using the exact same rules), evaluates Landmark control at round end, and starts the next round with Production income.
- **Restart:** Immediately resets the board, resources, units, and countdown without reopening the game.

## Editing Balance & Map Layout

- **Tuning:** Edit `src/config/default_tuning.tres` in the Godot Inspector (or any text editor) to adjust costs, income, soldier HP/damage, or landmark hold rounds.
- **Map Layout:** Edit `src/config/default_map.tres` (`rows` grid: `.` plains, `M` mountain, `L` landmark, `P`/`p` player capital/territory, `R`/`r` rival capital/territory).

## Verification

Run the headless rules smoke check:
```bash
godot --headless --path . --script res://tools/smoke_check.gd
```
