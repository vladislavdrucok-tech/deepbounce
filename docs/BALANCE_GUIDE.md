# Deep Bounce v0.2 — balance guide

All Endless (roguelite) numbers live in **`config/balance.json`**. Levels keep their own fixed rules (rules 1) and are
not affected. The game reads the file once at start; whole numbers become ints automatically.

## Workflow
1. Edit `config/balance.json` (it is plain JSON — keep it valid).
2. Run the checks:
   ```
   godot --headless --path . res://tests/v2_test.tscn        # every rule, caps, saves, bot runs
   godot --headless --path . res://tests/balance.tscn -- --runs=8   # bots: depth, time, crystals, fields
   godot --path . -- --qa=perf2 --out=/tmp/qa                # worst-case frame times (needs a renderer)
   ```
3. Look at the bot report: average depth, time per run, crystals per run, "field at N m" (stones/rows in use).
4. Commit the JSON together with the test output you looked at.

## Sections
| Section | What it controls | Typical tweak |
|---|---|---|
| `caps` | technical limits: balls (48), live balls incl. split children (96), explosions per volley (60), chain targets (6), temporary balls (16) | lower `max_live_balls` if budget phones stutter |
| `upgrade_every` | volleys per card offer (4) | 3 = more cards, faster power growth |
| `offer_size` | cards per offer (3) | |
| `rarity_weights` | chance share of common / rare / epic cards (each rarity's weight is split among its cards) | raise `epic` for flashier runs |
| `rare_meta_shift` | how much the Workshop "Rare power-ups" level boosts non-common cards | |
| `cards.<id>` | per level arrays (index = level − 1): e.g. `fire.every` (every Nth ball), `turns`, `dmg`; `max` = number of levels | shorten `every`, raise `dmg` |
| `power.<id>` | estimated extra damage per ball-hit of each card level; **rock strength follows it** (`Sim.difficulty_power`, `hp_c`) | if a card feels useless, lower its power estimate; if runs get too easy, raise it |
| `evolutions` | which two cards (and minimum level) unlock each evolution | |
| `evolution_effects` | Inferno spread turns, Nuclear radius, Thunder targets, Nova damage factor, Frenzy balls/crit | |
| `blocks.<type>` | special stones: first depth `from`, chance `start` + `ramp` per metre up to `max`, allowed sizes `areas` (1, 2, 4 cells), rewards | |
| `mystery_effects` | weights of Mystery outcomes | |
| `bosses` | every N m, first at, max rows in use before a boss may enter (fairness), HP factor per boss, rewards, Guardian hit cap, King shards, Lava multipliers | `hp_k` if bosses take too long |
| `events` | from depth, chance per volley, cooldown, weights and parameters of the five events | |
| `biomes` | depth thresholds and special-stone bias per biome | |
| `combo` | breaks per volley for NICE … GODLIKE | |
| `meta` | Workshop costs: `base * growth^level`, `max` levels | |
| `meta_effects` | Workshop effects per level (index = level) | |
| `quests` | quests per day and the pool (targets and rewards per tier) | |

## Fairness rules built into the code (not in the file)
- A boss rises from below the floor (≥ 10 volleys before it could reach the line) and is delayed while the field is
  crowded (`bosses.max_rows_in_use`).
- Crystal King shards never appear in the two rows under the red line.
- Every volley ends: a stone is removed before it explodes, chain damage never chains again, explosions per volley are
  capped, split children never split, live balls are capped, and the old volley/ball flight limits still apply.
- Card offers, stone types, mystery outcomes and events are deterministic per run (seeded) — a saved run continues
  exactly.

- The first Crystal King (20 m) uses `king_first_hp_k`, `king_first_shard_every`, `king_first_max_shards`; later
  Kings use `hp_k.king`, `king_shard_every`, `king_max_shards`. The bot report prints `bosses_met` and `boss_at_end`
  — if many runs end with the same boss alive at the line, that boss is a wall.

## Reference results (28.11.2026 build, 16 runs per bot)
| Bot | Depth avg (min–max) | Time avg | Crystals/run |
|---|---|---|---|
| average | 65.6 m (18–161) | 10.9 min | 594 |
| good | 99.6 m (29–231) | 18.7 min | 1199 |

- Before the King fix the average bot reached 49.2 m and 7 of 16 runs ended at ~30 m with the first King at the line.
- Open question: strong runs are long (30–46 min); levers: `power.*` (rock strength follows card power),
  `bosses.hp_k`, `guardian_max_hit`, `blocks.*.max`.
- `tests/v2_test` bot runs: depths 31 / 171 / 58 m (simple random-card bots).
- Stress: 48 balls, all cards and evolutions at max — longest volley 740 ticks (12.3 s of game time), worst simulation
  tick 4.1 ms.
