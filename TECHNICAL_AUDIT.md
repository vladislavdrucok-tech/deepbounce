# Deep Bounce v0.2 (1.3.0, versionCode 11) — technical audit

Prepared for an independent external review. Branch `release/v0.2` (from `release/1.2.2`). Facts below are measured
or read from the code; anything not verified is marked **NOT VERIFIED / NOT TESTED**.

## 1. Stack and size
- Godot 4.5.1 (GDScript), Android export through the Godot Gradle template; Kotlin plugins `DeepBounceAds` (Google
  Mobile Ads 24.9.0 + UMP 3.2.0) and `DeepBouncePlay` (Play Games v2, in-app review, insets, share), plus the official
  GodotGooglePlayBilling plugin (Play Billing 9.1).
- `scripts/` ≈ 11.7 k lines (largest: `sim.gd` 2452, `screens.gd` 1440, `qa.gd` 1310, `main.gd` 1120).
- v0.2 diff vs 1.2.2: 50 files, +5.6 k / −0.1 k lines.

## 2. Architecture
| Layer | Files | Responsibility |
|---|---|---|
| Rules (deterministic) | `sim.gd`, `config/balance.json` | fixed-step physics (1/60 s, swept circle vs rects), generation, cards, evolutions, special stones, bosses, events; full state to/from JSON (balls in flight bit-exact) |
| View | `world.gd`, `fx.gd`, `block_deco.gd`, `card_icon.gd` | stones, faces, biomes, particles (array-based, capped), drawn icons; never changes the rules |
| Controller | `main.gd` | game loop (fixed steps × speed, hit-stop), input, event → view/sound/haptics, flow between screens |
| UI | `screens.gd`, `hud.gd`, `ui_kit.gd`, `cards_ui.gd` | menus, card choice, results, workshop, quests, collection, shop |
| Profile | `game_state.gd` (autoload `G`) | one atomic save (temp + rename + .bak), migrations, ledgers, workshop, quests, collection |
| Services | `store.gd`, `ads.gd`, `play_services.gd`, `analytics.gd` | Billing, AdMob/UMP, Play Games/review/share, local analytics — each with fake/none backends for desktop and tests |

Event flow: `Sim` appends events (`hit`, `break`, `explode`, `boss_dead`, …) → `main._consume_events()` turns them
into effects, sounds, quest/collection updates and analytics. The view reads `Sim` state but never writes it.

## 3. Key decisions (v0.2)
1. **Rules versioning (`Sim.rules`).** New Endless runs = 2. Levels = 1 (their 50 designed layouts, solver routes and
   star limits stay valid). A run saved by 1.2.x has no `rules` field → continues by rules 1.
2. **Determinism.** All randomness of a run comes from the seed: card offers, mystery outcomes and events from a
   counted stream (`rnd_n`, saved), stone types from `mix(seed, id)`. Verified: a mid-volley save restores and ends in
   the identical state hash, also with split children and burning stones.
3. **Single damage queue** (`_queue`/`_flush`) for ball hits, piercing, explosions, chain blocks, zaps, fire, nova.
   Termination: a stone is removed before it explodes; chain damage never chains; explosions per volley ≤ 60; split
   children never split; live balls ≤ 96; per-ball (20 s) and per-volley (60 s) flight limits from 1.x remain.
4. **Config-driven balance.** Every v0.2 number is in `config/balance.json`; JSON whole numbers are normalised to int
   on load (found by tests: `[1.0].has(1)` is false in Godot).
5. **Drawn assets.** Faces, card/stone/boss icons, explosions, biome particles are drawn with Godot primitives — no
   third-party art or licences. The boss uses the existing 2×2 rock texture stretched to 3×2.

## 4. Save compatibility
- Save format stays **4**. v0.2 adds an optional top-level `prog` object (workshop, quests incl. claimed ids,
  collection, records, seen-hints) and optional fields inside the run (`rules`, `v2`, extra stone columns). 1.2.x
  ignores unknown keys, so a downgrade does not corrupt the save (the v0.2 extras are just unused).
- Every `prog` field is validated on load (type checks, clamping to max levels); damaged values reset (tested).
- Tested: 1.2.1-style save without `prog` loads with defaults and keeps crystals/records; v0.2 run round trip; legacy
  run continues by rules 1. Emulator update 1.2.1 → 1.2.2 with a real save was verified in the previous task; **the
  1.2.2 → 1.3.0 update on Android is **NOT TESTED**: the emulator in this container crashed (system_server) during
  both attempts — see `DEVELOPMENT_PROGRESS.md` ("Emulator"). Must be checked on a phone before Closed testing.

## 5. Security
- Billing: SHA1withRSA signature check of `originalJson` + signed-data match; licence key still **empty** (owner
  action; production builds are refused without it); safe revocation (3 answers / 2 launches / 1 h). Unchanged in v0.2.
- No secrets in the repository or in the 1.3.0 APK/AAB: scanned for the keystore passwords, private-key blocks and
  token patterns (the only "PRIVATE KEY" strings are mbedTLS parser constants inside the Godot engine library).
- Analytics: **local only** (`user://analytics.jsonl`, ring buffer 3000 lines, counters). No network, no advertising
  ID, no device identifiers, no free text. A remote provider can be attached with `Analytics.set_provider()` only after
  updating the privacy policy, Data safety and consent.
- Share: a PNG in the app's internal files, offered through the Godot template's `FileProvider`
  (`<package>.fileprovider`, `files-path /`) with a read-only URI grant; nothing leaves the device unless the player
  picks an app.
- Quest rewards: claimed flag + crystals in one save; claimed quest ids are remembered (60) so moving the clock back
  and forth cannot pay a quest twice (found and fixed by tests).

## 6. Monetization (unchanged integrations)
- Rewarded: one revive per run, double crystals at the end of a run. Interstitial: only between runs, never during
  play, after 3 free runs, ≥3 runs and ≥180 s of play apart, never after a run with a rewarded ad. Ad-Free removes
  interstitials and gives the rewards without video. Cosmetics and Support the Author purchases unchanged.
- Workshop is bought with **crystals only** (earned in play; crystals are not sold) → no pay-to-win.
- Ads still in **test mode** (`use_test_ads=true`); real ad unit IDs unchanged.

## 7. Performance and limits
- Caps: 48 balls, 96 live balls, 60 explosions/volley, 6 chain targets, 16 temporary balls; particles ≤ 260,
  sparks ≤ 220, floating numbers ≤ 22, creatures ≤ 4; reduced-effects setting halves particles and disables hit-stop
  and creatures; Battery saver caps the frame rate at 30 FPS (fixed-step simulation keeps the game identical).
- Measured on a 4-vCPU container with software rendering (Mesa llvmpipe, 720×1280) — **not phone FPS**:
  normal field with 32 balls avg 22.0 ms (p95 25.8); deep field with 48 balls, all cards/evolutions, 96 live balls
  avg 27.9 ms (p95 32.5); dense deep field with 70 stones avg 39.8 ms (p95 48.3, 798 draw calls). Simulation: 0.16 ms
  per tick average, worst 4.1 ms under full stress. Drawing, not simulation, is the cost in dense fields.
- Fixed during measurement: the live-ball cap ignored balls still in the cannon (109 > 96); stones were synced once
  per simulation step (now once per frame); a slow frame could run unlimited steps (now ≤ 8).
- **FPS on real phones is NOT MEASURED.** Details: `DEVELOPMENT_PROGRESS.md`.

## 8. Technical debt
- `sim.gd` (2.4 k lines) holds both rule sets; a split into `sim_core` + `rules_v2` modules is the next refactor.
- Stones are Dictionaries (fast to serialise, no type safety); `screens.gd` builds all screens in code.
- Living-stone faces are drawn per stone in `_draw` (fine for ≤ 70 stones; would need batching for bigger fields).
- Translations of v0.2 strings were written by the developer for 12 languages — a native-speaker review is advised.
- The `qa.gd` scenarios call some private `main`/`sim` functions (tests are coupled to internals).
- No CI pipeline in the repository (tests are run by scripts, documented in README and here).

## 9. Risks
- Balance of the roguelite mode is tuned with bots only (a 30 m wall caused by the first Crystal King was found by bots
  and fixed; strong bots' best runs last 30–46 min); real-player difficulty curve, card popularity and boss
  fairness need Closed-test data (analytics counters are ready locally, but there is no remote collection).
- Physical Android devices (performance on budget phones, Android 15/16 back gesture, share sheet, real ads/billing)
  are **NOT TESTED**.
- Interstitial/rewarded flows were not changed, but v0.2 runs are longer (more volleys per run) → fewer interstitials
  per hour; revenue impact unknown.

## 10. Scalability
- New card: add to `CARD_IDS`, `balance.json` (`cards`, `power`), effect code in `_hit_v2`/`_between_turns`, a draw
  routine in `card_icon.gd`, strings in `tools/i18n/v02_strings.py` (`merge_v02.py`), a test in `tests/v2_test.gd`.
- New stone/boss/event/biome: same pattern (type code + config + effect + look + strings + test).
- Analytics provider, cloud saves and remote config can be attached at the existing service boundaries.

## 11. Tests
| Suite | Scope |
|---|---|
| `tests/v2_test.tscn` | v0.2 rules: versions, offers, 10 cards, 5 evolutions, 7 stones, 3 bosses, events, saves, stress, workshop, quests, collection, bot runs |
| `tests/selftest.tscn` | physics, generation, legacy upgrades (rules 1), saves, migrations |
| `tests/levels_test.tscn` | 50 levels, solver routes for 3 stars |
| `tests/monetization_test.tscn` | Billing, ads, UMP, rewards |
| `tests/play_test.tscn` | safe areas, orientation, Android activity checks, audio |
| `--qa=` scenarios | `v2` showcase, `perf2` worst case, `skins`, `soak`, `tour` (all screens × 12 languages), `money`, `flow`, `speed`, `ref`, `perf` |
