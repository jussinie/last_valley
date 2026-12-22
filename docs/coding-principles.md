# Coding Principles — The Last Valley (MVP)

Goal: keep the game easy to tweak, extend, and restart without breaking everything else—while staying lightweight for fast MVP iteration.

## 1. Separate Simulation from Presentation

- **`sim/` owns the truth:** Map grid, tile ownership, economy, units, combat, turn state, and victory countdown live in `sim/` as plain `RefCounted` classes and pure methods.
- **`ai/` uses `sim/` like a player:** Rival logic lives in `ai/` and queries/executes only legal actions through `sim/`.
- **`render/` and `ui/` are projections:** They read simulation state and react to emitted events/signals. Swapping placeholder visuals later should never require touching `sim/`.
- **No Autoloads for match state:** Own match state in `app/` and pass dependencies explicitly so instant Restart is just creating a fresh state. Never advance gameplay in `_process(delta)`; inject a seeded `RandomNumberGenerator` if randomness is ever needed.
- **Single source of legality:** `sim/` validates actions and returns clear failure reasons so `ui/` can explain disabled buttons without duplicating rules.

## 2. Design for Tuning & Iteration

- **One tuning resource (`config/tuning.*`):** Keep balance values in an editable Godot `Resource` with clear `snake_case` names and units (`mine_cost_prod`, `capital_prod_per_turn`, `soldier_max_hp`, `landmark_hold_rounds`).
- **Playable vertical slices:** Build thin, launchable increments (input → sim → placeholder render) before polishing visuals or expanding content.
- **Data tables on the third variant:** Keep numbers in the tuning `Resource` from day one, and generalize into data tables/resources once a category has 3+ variants (e.g. farms/mines/watchtowers, scouts/soldiers).

## 3. Keep It Simple (KISS & YAGNI)

- Write plain, direct, **statically typed GDScript** (explicit types on fields, params, and return values).
- Favor composition and small functions over deep inheritance, premature event buses, or ECS frameworks.
- **Rule of three:** Tolerate duplication in two places while iterating; extract a helper on the third.
- **No "what" comments:** Use clear names. Comment only *why* (e.g., hex coordinate conventions, tie-breaker rules).

## 4. Prototype Technical Debt

Shortcuts are fine in the MVP **when deliberate and visible**:

- **Allowed (prudent & deliberate):** Hardcoded 7×7 map layout, placeholder polygons/colors, simple linear scans over the hex grid. Mark with `# TODO(proto): <why & when to revisit>`.
- **Forbidden (reckless):** Calling `Node`/rendering/input APIs from `sim/`, letting `ai/` bypass `sim/` rules, duplicating rule checks in `ui/`, or silently swallowing errors.

## 5. Refactoring

- Avoid mixing *large* structural refactors with gameplay changes (small local cleanups while editing a file are fine).
- When a mechanic is cut, delete its dead code and unused tuning fields right away.
