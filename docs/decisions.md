# Technical Decisions

Lightweight log of choices that are expensive to undo (engine, hex coordinate system, `sim/`/`render/` boundary, AI architecture, tuning format, save format). Append new entries; mark superseded ones rather than deleting them.

## Template

### YYYY-MM-DD — <Short Title>
- **Status:** Active | Superseded by <date>
- **Choice:** What we picked.
- **Why:** Key constraint or trade-off.
- **Revisit if:** Trigger that would make us change this.

---

### 2026-12-22 — Godot 4 (2D) with Statically Typed GDScript
- **Status:** Active
- **Choice:** Build the prototype in Godot 4 (2D) using statically typed GDScript and editable `Resource` (`.tres`) files for tuning.
- **Why:** Fast iteration for a 2D hex strategy UI/board, native Inspector tuning, and low setup overhead.
- **Revisit if:** Simulation/AI performance becomes a bottleneck or a C# library is required.

### 2026-12-22 — Pure `RefCounted` `sim/` and Shared Player/AI Rules
- **Status:** Active
- **Choice:** Keep all match rules and state in pure `RefCounted` classes under `sim/` (no `Node`/`SceneTree`/Autoloads); `ai/` acts strictly through the same `sim/` validators as the player.
- **Why:** Prevents AI cheating, makes instant Restart trivial, simplifies future save/load (LV-16), and keeps `sim/` headless-testable.
- **Revisit if:** Unlikely—core invariant of the project.

### 2026-12-22 — Defer Automated Tests During MVP
- **Status:** Active
- **Choice:** Keep `sim/` and `ai/` pure and testable, but do not write automated test suites during the MVP unless explicitly requested.
- **Why:** Preserves tokens and iteration speed while validating the core game loop first.
- **Revisit if:** Core rules stabilize after the first playable slice or regressions start costing more time than tests would.
