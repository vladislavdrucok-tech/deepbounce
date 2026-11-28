# Deep Bounce — update v0.2: development progress

Branch: `release/v0.2` (from `release/1.2.2`). Engine/stack unchanged: Godot 4.5.1, GDScript, Kotlin plugins.
Store version for this update: versionName **1.3.0**, versionCode **11** ("v0.2" is the update name — the store already
shows 1.2.x to testers, so a 0.2 versionName would look like a downgrade).

## Key decisions
- **New rules only in Endless.** Levels (50 designed levels with solver routes and stars) keep rules 1.
- **Rules versioning in the save.** `Sim.rules`: new Endless runs = 2; a run saved by 1.2.x has no `rules` field and
  continues by rules 1 — no lost or broken run after the update.
- **Determinism kept.** Every random choice of a run (card offers, mystery outcome, events, stone types) comes from
  the run seed and a saved draw counter (`rnd_n`); stone types from `mix(seed, id)`. A run saved mid-volley continues
  bit-for-bit (tested).
- **One damage queue** (`Sim._queue` + `_flush`) for hits, explosions, chains, zaps, fire, nova: a stone is removed
  before it explodes, chain damage never chains again, explosions per volley are capped → always terminates.
- **All balance numbers in `config/balance.json`** (cards, rarity, evolutions, stones, bosses, events, biomes, combo,
  workshop, quests, caps). Whole numbers are normalised to int on load.
- Visuals for faces, icons and effects are drawn in code (no third-party assets).

## Phase status
| Phase | Status |
|---|---|
| 1 Audit, branch, architecture, balance config, rules versioning | done |
| 2 Cards (10) with rarity, 5 evolutions — simulation | done; UI in progress |
| 3 Special stones (7) + bosses (3) — simulation | done; visuals pending |
| 4 Living blocks, game feel, combo | pending |
| 5 Biomes, random events | events: simulation done; biome visuals pending |
| 6 Workshop (meta), quests, collection | pending |
| 7 UI/UX, results screen, tutorial | pending |
| 8 Analytics interface, share card, monetization review | pending |
| 9 Optimisation, balance, full testing | pending |
| 10 Build, docs (TECHNICAL_AUDIT.md, changelog) | pending |

## Tests
- `tests/v2_test.tscn` (new): rules versions, offers, every card, every evolution, every stone type, bosses, events,
  saves mid-volley, stress (48 balls + all cards/evolutions), bot runs. **V2 PASS**.
- Existing: SELFTEST (legacy-upgrade tests pinned to rules 1), LEVELS — PASS.

## How to continue
1. `git checkout release/v0.2`
2. Run: `godot --headless --path . res://tests/v2_test.tscn`, `res://tests/selftest.tscn`, `res://tests/levels_test.tscn`.
3. Next: card UI (screens.gd `show_upgrade`), HUD progress via `sim.upgrade_progress()`, stone/boss visuals (world.gd).
