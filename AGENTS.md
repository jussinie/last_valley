# AGENTS.md — The Last Valley Agent Guide

> **Stage: Playable Prototype (Godot 4, 2D)** — *The Last Valley* is a turn-based 2D hex strategy game (1 player vs. AI nations, 1 capital each, 15–20 min matches; hold the central landmark for 5 consecutive rounds to win).
> **First slice:** Playable greybox match on a fixed 7×7 hex map (production, mines, claim, recruit, move/attack, simple rival, win & instant restart). Launch directly into a match; keep every increment launchable.
> **Out of scope for this milestone:** Diplomacy, tech trees, multiple cities, procedural maps, multiplayer, capital conquest. Ask before adding menus, save systems (until scheduled), settings, or meta-progression.
> **Context rule:** Keep this file short. Load docs in §1 only when relevant.

## 1. On-Demand Docs

- **Designing or refactoring code:** Read `docs/coding-principles.md`.
- **Fixing bugs or adding tests (when requested):** Read `docs/testing-and-verification.md`.
- **Sticky technical choices:** Read/append `docs/decisions.md`.

## 2. Core Guardrails

- Inspect `git status` before editing; never discard or overwrite unrelated user changes.
- **YAGNI:** Build only what the current task asks for. No speculative frameworks, plugins, or abstractions "for later."
- **Tuning knobs stay sacred:** Put gameplay values (costs, yields, HP, damage, movement, victory countdown) in a centralized editable Godot `Resource` (`<src/config/tuning.*>`) with units in names where applicable. Never silently change **existing** tuning values unless asked; add new fields with sensible defaults when introducing new mechanics.
- **MVP testing stance:** Keep `sim/` and `ai/` pure and testable, but do **not** write automated tests during the MVP unless explicitly asked.
- **No faking green:** Never weaken lint, typecheck, or GDScript warning settings to make checks pass.
- **Verify dependencies:** Before adding any addon/plugin/package, verify it exists on the official registry and ask first if it is non-trivial.
- **Done means verified:** Report actual command output, not "looks good." Call out explicitly when a change affects visuals, UX, or game feel and needs manual playtesting.

## 3. Module Boundaries

```text
<src>/
  sim/        Pure rules, hex math, match state, turn/economy/combat logic, action validation
  ai/         Rival decision logic using only legal actions and visibility from sim/
  config/     Editable Godot Resource tuning data and handcrafted map/terrain definitions
  render/     Godot scenes/nodes, hex map visuals, borders, unit markers, animations, audio, camera
  input/      Screen-to-hex picking, camera controls, UI clicks -> intent commands
  ui/         HUD, tile/unit info panel, action buttons, End Turn / Restart, debug overlays
  app/        Main match scene / composition root wiring input & ai -> sim -> render & ui
```

1. **`sim/` is pure:** Use plain `RefCounted` classes (no `Node`, `SceneTree`, autoload singletons, rendering, audio, UI, or wall-clock/unseeded randomness).
2. **Deterministic turns:** `sim/` advances on discrete commands and turn steps—never `_process(delta)`. If randomness is ever used, inject a seeded `RandomNumberGenerator`.
3. **One-way data flow:** `input` / `ai` → `sim` → `render` / `ui` (via state reads and emitted events). Renderers and UI never mutate game rules.
4. **Shared rules for player and AI:** AI nations must validate and execute actions through the same `sim/` rules, costs, and visibility checks as the player.
5. **Shared tuning:** Read gameplay values from `config/`; no magic numbers scattered across `sim/`, `ai/`, or `render/`.

## 4. Verification Commands

| Command | Purpose |
| ------- | ------- |
| `<dev command>` | Launch the playable match in Godot |
| `<build command>` | Export / headless syntax & load check |
| `<typecheck command>` | Static type / strict GDScript check |
| `<lint command>` | Lint and format check |
| `<test command>` | *(Deferred post-MVP — run/add only when asked)* |

- **Before finishing any change:** Run `<typecheck command> && <lint command>` (and `<build command>` when touching scenes/wiring/assets), plus note what to verify in a quick manual playtest.

## 5. Experiments & Worktrees

- Use an isolated Git worktree only for risky mechanics, A/B balance/feel experiments, or when the root working tree is dirty: `git worktree add -b exp/<name> .worktrees/<name>` (`.worktrees/` is gitignored).
- Clean up merged/discarded worktrees with `git worktree remove .worktrees/<name> && git worktree prune`.
