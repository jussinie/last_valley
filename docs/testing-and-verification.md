# Testing & Verification — The Last Valley

Verification keeps the **simulation trustworthy** without burning tokens or slowing down MVP iteration.

## 1. MVP Verification (Active Now)

Automated tests are **deferred during the MVP** unless explicitly requested. For every change:

- Run the configured static/headless checks in `AGENTS.md` (`typecheck`, `lint`, and `build` when touching scenes/wiring/assets) and report actual output.
- Validate the changed interaction and nearby behavior (e.g., turn cycle, resource payout, action blocking, restart) and list what needs a quick manual playtest in Godot.
- For bug fixes: confirm the root cause, verify the fix against the failing scenario, and note any invariants to watch.

## 2. Automated Tests (When Enabled / Requested)

When adding tests (post-MVP or when asked):

- **DO test (`sim/` & `ai/`):**
  - Hex math, neighbor/pathfinding bounds, and terrain/mountain blocking.
  - Economy & turn invariants (no negative production, no duplicate turn payouts, economic action & capacity limits enforced).
  - Combat & victory transitions (unit removal, landmark 5-round countdown and reset on interruption, win/loss/restart cleanly resetting state).
  - AI legality (rivals only issue legal actions, respect visibility rules, and never stall a turn).
  - Determinism (same initial state + seed + command sequence → identical outcome).
  - Save/load round-trips (once LV-16 is implemented, using isolated temporary saves).
- **SKIP:**
  - Pixel/visual assertions, animation timing, layout/UI snapshots, and E2E harnesses for prototype UI.
  - Coverage quotas and mutation-testing gates.

## 3. Hard Rules (For Any Automated Tests)

- Never delete, skip, or loosen an existing test to make a suite pass.
- Never compute a test's expected value by calling the function under test.
- Never mock `sim/` modules when testing `sim/`. Only stub external boundaries (RNG, storage) via injected parameters.
- Every test must be deterministic: fixed seed, zero reliance on wall-clock time or test execution order.

## 4. Independent Review (Optional / Milestone)

- Skip formal review during quick prototype increments.
- At theme checkpoints or before packaging, optionally run a fresh read-only review against the diff to catch `sim/`/`render/` boundary leaks and hidden coupling.
