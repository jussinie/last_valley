# The Last Valley

A turn-based 2D hex strategy prototype built in **Godot 4**. Hold the **Central Landmark** with a soldier for **5 consecutive rounds** to win.

## Launching the Game

1. Open this folder in **Godot 4** (tested on Godot 4.7) and press **Run (`F5`)**, or launch from the terminal:
   ```bash
   godot --path .
   ```
2. The project launches directly into the playable 7×7 hex match with no menu friction.

## Controls & How to Play

- **Left-click a hex:** Select the hex to inspect its terrain, defence bonus, feature, owner, building, and unit in the right panel.
- **Hover an enemy target (with a ready soldier selected):** View the **Combat Preview** (predicted damage, terrain/watchtower defence, and retaliation) before committing an attack.
- **Right-click / `Esc`:** Deselect the current hex.
- **Terrain:**
  - **Plains (`+0 Def`), Forest (`+1 Def`), Hills (`+2 Def`):** Passable terrain.
  - **Mountains:** Impassable.
- **Economy, Food & Population:**
  - Hover **Prod** or **Food** in the top bar for a per-turn income breakdown.
  - **Food** grows **Population** at the configured threshold (`6 Food`), and **Population** sets your **Army Capacity** (`1` soldier per Population).
- **Economic Actions (1 per turn):**
  - **Claim Tile (`2 Prod`):** Claim an unowned, passable hex adjacent to your territory.
  - **Build Farm (`3 Prod`):** Build a farm on an owned tile (`+2 Food/turn`).
  - **Build Mine (`4 Prod`):** Build a mine on an owned tile (`+2 Prod/turn`).
  - **Build Watchtower (`3 Prod`):** Build a watchtower on an owned tile (`+1 Def`).
  - **Recruit Soldier (`5 Prod`):** Spawn a soldier at your capital (requires an unoccupied capital and available army capacity).
- **Soldiers (1 action per unit per turn):**
  - Click a friendly ready soldier to highlight **legal 1-hex moves** (green) and **adjacent enemy targets** (red/orange).
  - Click a highlighted hex to **move** or **attack**. Surviving defenders **retaliate**, and both sides benefit from terrain and watchtower defence bonuses.
- **End Turn:** Runs the Rival AI's turn (using the exact same rules), evaluates Landmark control at round end, and starts the next round with Production & Food income.
- **Restart:** Immediately resets the board, resources, units, and countdown without reopening the game.

## Editing Balance & Map Layout

- **Tuning:** Edit `src/config/default_tuning.tres` in the Godot Inspector (or any text editor) to adjust costs, income, food/population growth, terrain/watchtower defence, retaliation, soldier HP/damage, or landmark hold rounds.
- **Map Layout:** Edit `src/config/default_map.tres` (`rows` grid: `.` plains, `F` forest, `H` hills, `M` mountain, `L` landmark, `P`/`p` player capital/territory, `R`/`r` rival capital/territory).

## Verification

Run the headless rules smoke check:
```bash
godot --headless --path . --script res://tools/smoke_check.gd
```
