# Deep Bounce — update v0.2: development progress

Branch: `release/v0.2` (from `release/1.2.2`, not merged into `main`, not published). Engine/stack unchanged: Godot
4.5.1, GDScript, Kotlin plugins. Store version: versionName **1.3.0**, versionCode **11** ("v0.2" is the update name;
testers already have 1.2.x, so a 0.2 versionName would look like a downgrade). Package ID, signing key, ad IDs and
payment details are unchanged; ads stay in test mode.

## Phase status
| Phase | Status | Verified by |
|---|---|---|
| 1 Audit, branch, architecture, balance config, rules versioning | done | `TECHNICAL_AUDIT.md`, v2_test "rules" |
| 2 10 cards (levels, rarity) + 5 evolutions, card UI | done | v2_test (every card/evolution), QA `v2`, `tour` |
| 3 7 special stones + 3 bosses (faces, HP bar, fairness, rewards) | done | v2_test "blocks", "bosses", QA `v2` |
| 4 Living stones, game feel (hit-stop, shake, trails, particles, numbers, crits, combo words) | done | QA `v2` screenshots |
| 5 5 biomes, 5 random events | done | v2_test "events", QA `v2` biome shots |
| 6 Workshop (6 upgrades), 3 daily quests, collection | done | v2_test "progression", QA `tour` |
| 7 Results screen (PLAY AGAIN first), UI refresh, hints | done | QA `tour`, `money`, `flow` |
| 8 Analytics interface (local), share card, monetization review | done | v2_test, monetization_test, code review |
| 9 Optimisation, balance, full testing | done (phone FPS **not measured**) | numbers below |
| 10 Build 1.3.0 / 11, docs | done | build checks below |

## Key decisions
- **New rules only in Endless.** Levels (50 designed levels with solver routes and stars) keep rules 1.
- **Rules versioning in the save** (`Sim.rules`): new Endless runs = 2; a run saved by 1.2.x has no `rules` field and
  continues by rules 1. Save format stays 4; v0.2 data is an optional `prog` section, validated on load.
- **Determinism kept.** Card offers, mystery outcomes, events: run seed + saved draw counter (`rnd_n`); stone types:
  `mix(seed, id)`. A run saved mid-volley continues bit-for-bit (tested, incl. split balls and burning stones).
- **One damage queue** (`Sim._queue` + `_flush`) — a stone is removed before it explodes, chain damage never chains,
  explosions per volley ≤ 60, split children never split, live balls ≤ 96 → every volley ends.
- **All balance numbers in `config/balance.json`** (see `docs/BALANCE_GUIDE.md`).
- Faces, icons, effects are drawn in code: no third-party assets or licences.
- Analytics are **local only** (no network, no identifiers); share goes through the Android share sheet only when the
  player picks an app.

## Architecture (short)
`sim.gd` (rules, deterministic, saveable) → events → `main.gd` (loop, input, effects/sound/haptics, flow) → view
(`world.gd`, `fx.gd`, `block_deco.gd`, `card_icon.gd`) and UI (`screens.gd`, `hud.gd`, `cards_ui.gd`). Profile and
saves: `game_state.gd` (autoload `G`). Services with fake/none backends: `store.gd`, `ads.gd`, `play_services.gd`,
`analytics.gd`. Details: `TECHNICAL_AUDIT.md` §2.

## Files
New: `config/balance.json`, `scripts/analytics.gd`, `scripts/block_deco.gd`, `scripts/card_icon.gd`,
`scripts/cards_ui.gd`, `scripts/qa_prof.gd`, `tests/v2_test.gd/.tscn`, `tools/i18n/v02_strings.py`,
`tools/i18n/merge_v02.py`, `TECHNICAL_AUDIT.md`, `DEVELOPMENT_PROGRESS.md`, `docs/BALANCE_GUIDE.md`,
`docs/CHANGELOG_v0.2.md`.
Changed: `scripts/sim.gd`, `main.gd`, `world.gd`, `fx.gd`, `screens.gd`, `hud.gd`, `game_state.gd`, `qa.gd`,
`play_services.gd`, `play_android.gd`, `play_fake.gd`, `play_none.gd`, `DeepBouncePlay.kt` (+ rebuilt AARs),
`i18n/*.json` (12 languages, +122 keys each, nothing removed), CJK font subsets, `project.godot` (Analytics autoload),
`export_presets.cfg` (1.3.0 / 11), `tests/selftest.gd`, `tests/balance.gd`.

## Test results (28.11.2026, this container)
| Suite | Result |
|---|---|
| `tests/v2_test.tscn` | **83 / 83 PASS** |
| `tests/selftest.tscn` | 36 / 36 PASS |
| `tests/levels_test.tscn` | 52 / 52 PASS (50 levels, 3-star routes) |
| `tests/monetization_test.tscn` | 173 / 173 PASS (the "purchase check FAILED" log lines are expected rejections of forged purchases) |
| `tests/play_test.tscn` | 34 / 34 PASS |
| QA `tour` (all screens × 12 languages) | PASS |
| QA `v2`, `flow`, `money`, `speed`, `perf`, `perf2` | PASS |
| Emulator update 1.2.2 → 1.3.0 (Android 11, x86_64) | **not completed** — emulator system crashes (see "Emulator") |

## Performance report (measured)
Machine: cloud container, 4 vCPU, **software rendering** (Mesa llvmpipe, Xvfb, 720×1280). This is much slower than a
phone GPU for drawing and is **not** a phone FPS number. **FPS on real phones: NOT MEASURED.**

| Scenario | Frame time | Notes |
|---|---|---|
| `perf` (32 balls, normal field) | avg 22.0 ms, p95 25.8 ms, max 29.4 ms | simulation 0.16 ms per tick avg, worst 2.7 ms |
| `perf2` sparse deep field, 48 balls, every card + evolution at max | avg 27.9 ms, p95 32.5 ms | live balls 96 (cap holds), ~357 draw calls |
| `perf2` dense deep field (70 stones on screen, many special) | avg 39.8 ms, p95 48.3 ms, max 63.9 ms | 798 draw calls — rendering is the cost |
| v2_test stress (25 volleys, all cards/evolutions max) | worst simulation tick 4.1 ms | longest volley 740 ticks (12.3 s game time) |

Optimisations done: live-ball cap counts balls still in the cannon (found 109 > 96, fixed); stones synced once per
frame instead of per step; ≤ 8 simulation steps per frame; adaptive trails (> 40 balls); living-stone overlays redraw
at ~30 Hz; fewer sparks in explosion storms; particle/number/creature caps; Battery saver (30 FPS) setting; reduced
effects setting. Drawing cost grows with stones on screen (faces and overlays are drawn per stone) — see known issues.

## Balance (bots, 16 runs each, after the Crystal King fix)
| Bot | Depth avg (min–max) | Time avg | Crystals/run |
|---|---|---|---|
| average | 65.6 m (18–161) | 10.9 min | 594 |
| good | 99.6 m (29–231) | 18.7 min | 1199 |
| 1.2.x rules (reference) | avg 35.8 m / good 58 m | 4.9 / 8.8 min | — |

Found and fixed: a wall at 30 m — in 7 of 16 average runs the first Crystal King reached the red line while its shards
clogged the field. Now the first King is gentler (HP ×1.35, shards every 3rd turn, ≤ 3 alive); later Kings keep their
strength with ≤ 6 shards. King deaths at ~30 m: 7 → 1 of 16.

## Emulator
Update test on the Android 11 emulator (AVD db30, software CPU emulation): install 1.2.2 → save with crystals →
install 1.3.0 over it → launch, kill, relaunch.
**Result: NOT COMPLETED.** Two attempts (28.11, ~3 h): 1.2.2 installed and started (`start 1.2.2` in the app log),
but the emulated Android system itself kept dying (`DeadSystemException`, system_server watchdog; load average 13–17
on 4 vCPUs without hardware acceleration) — the first time before any install, the second time while 1.3.0 was being
installed (the game was not running). This is a limit of this container, not an app crash, but the 1.2.2 → 1.3.0
update is therefore **verified only by automated save tests**, not on Android. To do before Closed testing: install
1.2.2 on a phone, play a little, install the 1.3.0 APK over it, check crystals/records/skins and that a started run
continues.

## Known issues and limits
1. **Dense fields are expensive to draw** (798 draw calls with 70 stones in the software renderer). Phones are not
   measured; budget phones may drop frames deep in a run. Mitigations: Battery saver, reduced effects. Fix in v0.3:
   batch faces/overlays into one draw per frame.
2. **Strong runs can be long**: good bots' best runs last 30–46 min (bot limit 600 volleys); late Stone Guardians
   (2 damage per hit cap) become the practical end of a run and may feel like a wall. Needs Closed-test data.
3. Weak builds still often end at 29–34 m (6 of 16 average runs).
4. For strong bots the field is "nearly empty" in 24–30 % of turns at 10–19 m and 40+ m — pacing gaps.
5. Card rarity is Common / Rare / Epic; **Legendary is used for the 5 evolutions** (no Legendary basic card).
6. The boss occupies the middle three columns; central shots hit it first (intended, but players may find it blocking).
7. v0.2 translations (12 languages) were written without native-speaker review.
8. **Not tested on Android at all for 1.3.0** (the emulator in this container crashed) and not on physical devices:
   update from 1.2.2, frame rate, share sheet, real ads, real purchases, Android 15/16 back gesture.
9. Retention (D1/D3/D7/D30) is counted only locally on each device; no remote collection is connected.
10. `sim.gd` (≈ 2.5 k lines) holds both rule sets — refactor planned.

## Five questions for the tester feedback form
1. How far did your best run go, and what ended it (a boss, a crowded field, something else)? Did it feel fair?
2. Which card or evolution did you enjoy most, and was any card useless or confusing?
3. Did the game ever stutter, freeze or get hot? (Phone model, and roughly at what depth.)
4. Were the bosses, special stones and events clear without explanation? Which one was not?
5. How long was a typical run for you, and did you want to play "one more run" right away?

## Recommendations for v0.3
1. Batch drawing of faces/overlays (one canvas pass) and measure FPS on 2–3 real phones (budget, mid, flagship).
2. Late-game curve: scale Guardian/field strength smoothly instead of the hard hit cap; target 12–20 min runs for
   good players; tune with Closed-test analytics.
3. Opt-in remote analytics (with consent and privacy-policy/Data safety update) to get real D1/D7 and card stats.
4. A Legendary basic card tier or more evolutions; card bans/rerolls bought with crystals.
5. Split `sim.gd` into `sim_core` + `rules_v2`; CI running all test suites on each push.
6. Native-speaker review of the 12 translations; weekly challenge seed with a local leaderboard.

## How to continue
1. `git checkout release/v0.2`
2. Tests: `godot --headless --path . res://tests/v2_test.tscn` (also `selftest`, `levels_test`, `monetization_test`,
   `play_test`); bots: `res://tests/balance.tscn -- --runs=16`; rendering QA: `godot --path . -- --qa=tour --out=DIR`.
3. Build: `tools/android/build_release.sh both` with the release key environment (see README).
