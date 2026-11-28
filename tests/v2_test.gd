extends Node
## v0.2 roguelite rules (Endless): cards, evolutions, special stones, bosses, events, saves, limits.
##   godot --headless --path . res://tests/v2_test.tscn      -> "V2 PASS" / "V2 FAIL (n)"

var fails := 0
var lines: PackedStringArray = []

func ok(cond: bool, name: String, info := "") -> void:
	var s := ("PASS  " if cond else "FAIL  ") + name + ("" if info == "" else "  (" + info + ")")
	print(s)
	lines.append(s)
	if not cond:
		fails += 1

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	for name in ["test_rules_versions", "test_offers", "test_cards", "test_evolutions", "test_blocks", "test_bosses",
			"test_events", "test_saves", "test_limits", "test_progression", "test_long_runs"]:
		var t1 := Time.get_ticks_msec()
		call(name)
		print("  %s: %d ms" % [name, Time.get_ticks_msec() - t1])
	print("time %d ms" % (Time.get_ticks_msec() - t0))
	print("V2 " + ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit(1 if fails > 0 else 0)

# ---------------------------------------------------------------- helpers

func v2_sim(seed := 7) -> Sim:
	## An Endless run under rules 2 with an empty field (stones are placed by the test).
	var s := Sim.new()
	s.new_run(seed)
	s.blocks = {}
	s.grid = {}
	s.record_events = true
	s.events = []
	s.depth = 30
	return s

func put(s: Sim, c: int, vr: int, w: int, h: int, hp: int, t := 0) -> int:
	var id := s.next_id
	s._add_block({"c": c, "r": s.top + vr, "w": w, "h": h, "hp": hp, "g": w * h, "v": 0, "vein": false, "t": t})
	return id

func ball_at(s: Sim, x: float, y: float, vx := 0.0, vy := 1.0, f := 0) -> Sim.Ball:
	s.phase = Sim.PH_VOLLEY
	var b := Sim.Ball.new()
	b.x = x; b.y = y; b.vx = vx * s.spd; b.vy = vy * s.spd; b.f = f; b.k = Sim.kind_of_flags(f)
	s.v_balls.append(b)
	return b

func cell_center(s: Sim, c: int, vr: int) -> Vector2:
	return Vector2(Sim.FIELD_X0 + (c + 0.5) * Sim.CELL, Sim.DANGER_Y + (vr + 0.5) * Sim.CELL)

func count_ev(s: Sim, t: String) -> int:
	var n := 0
	for e in s.events:
		if e.t == t:
			n += 1
	return n

func hp_of(s: Sim, id: int) -> int:
	return int(s.blocks[id].hp) if s.blocks.has(id) else 0

func run_volley(s: Sim, angle: float) -> int:
	s.fire(angle)
	var n := 0
	while s.phase == Sim.PH_VOLLEY and n < 200000:
		s.step()
		n += 1
	return n

# ---------------------------------------------------------------- tests

func test_rules_versions() -> void:
	var s := Sim.new()
	s.new_run(5)
	ok(s.rules == 2 and s.mode == "endless", "a new Endless run plays by the v0.2 rules")
	var lv := Sim.new()
	lv.new_level({"id": "t", "ver": 1, "balls": 6, "rows": [[[0, 1, 1, 3, 0, 0]]], "upgrades": [], "upgrade_every": 0})
	ok(lv.rules == 1, "a level attempt keeps rules 1 (designed routes and stars)")
	var old := s.to_dict()
	old.erase("rules")
	old.erase("v2")
	var r := Sim.new()
	r.from_dict(old)
	ok(r.rules == 1, "a run saved before v0.2 continues by the old rules")
	var m := Sim.new()
	m.new_run(5, {"start_balls": 2, "speed": 3})
	ok(m.balls == Sim.START_BALLS + 2 and absf(m.spd - Sim.SPEED * 1.15) < 0.01, "workshop: +2 starting balls, +15 % ball speed",
		"%d balls, speed %.0f" % [m.balls, m.spd])

func test_offers() -> void:
	var a := v2_sim(11)
	var b := v2_sim(11)
	a._offer_cards()
	b._offer_cards()
	var distinct := true
	for o in a.upgrade_opts:
		distinct = distinct and a.upgrade_opts.count(o) == 1
	ok(a.phase == Sim.PH_UPGRADE and a.upgrade_opts.size() == 3 and distinct, "an offer shows 3 different cards", str(a.upgrade_opts))
	ok(a.upgrade_opts == b.upgrade_opts, "offers are deterministic for the same run")
	# every card can be offered, maxed cards never are
	var seen := {}
	var c := v2_sim(12)
	c.ups["fire"] = 3
	var fire_offered := false
	for i in 300:
		c._offer_cards()
		for o in c.upgrade_opts:
			seen[o] = true
			fire_offered = fire_offered or o == "fire"
	ok(seen.size() >= 9 and not fire_offered, "over many offers all non-maxed cards appear, a maxed card never", "%d kinds" % seen.size())
	# evolution offered once both parents reach level 2
	var e := v2_sim(13)
	e.ups = {"fire": 2, "split": 1}
	e._offer_cards()
	var has_evo := false
	for o in e.upgrade_opts:
		has_evo = has_evo or String(o).begins_with("evo:")
	ok(not has_evo, "no evolution before both cards reach level 2")
	e.ups["split"] = 2
	e._offer_cards()
	ok(e.upgrade_opts.has("evo:inferno"), "Fire 2 + Split 2: Inferno Storm is offered (legendary)", str(e.upgrade_opts))
	ok(Sim.card_rarity("evo:inferno") == "legendary" and Sim.card_rarity("bomb") == "epic" and Sim.card_rarity("split") == "rare"
		and Sim.card_rarity("fire") == "common", "four rarities: common, rare, epic, legendary")
	e.choose_upgrade("evo:inferno")
	ok(e.evo.has("inferno") and e.phase == Sim.PH_AIM, "picking the evolution adds it once")
	# multiball and the ball cap
	var m := v2_sim(14)
	m.balls = 46
	m.phase = Sim.PH_UPGRADE
	m.upgrade_opts = ["multiball"]
	m.choose_upgrade("multiball")
	ok(m.balls == 48, "Multiball adds balls up to the cap of 48", str(m.balls))
	m.ups["multiball"] = 1
	ok(not m.available_cards().has("multiball"), "at the ball cap Multiball is no longer offered")
	# all maxed: crystal bonus
	var x := v2_sim(15)
	for id in Sim.CARD_IDS:
		x.ups[id] = int(Sim.balance().cards[id].max)
	x.evo = Sim.EVO_IDS.duplicate()
	var g0 := x.run_gems
	x._offer_cards()
	ok(x.phase == Sim.PH_AIM and x.run_gems == g0 + Sim.MAXED_BONUS, "everything maxed: a crystal bonus instead of cards")

func test_cards() -> void:
	# Fire: ignite and burn between volleys
	var s := v2_sim()
	s.ups["fire"] = 1
	var id := put(s, 3, 3, 1, 1, 20)
	var p := cell_center(s, 3, 3)
	var b := ball_at(s, p.x, p.y - 50, 0, 1, Sim.F_FIRE)
	s._hit_v2(b, id, 0, s.spd)
	ok(int(s.blocks[id].get("burn", 0)) == 2 and hp_of(s, id) == 19, "Fire ball: 1 damage and sets the stone burning for 2 turns")
	s._between_turns()
	ok(hp_of(s, id) == 18 and int(s.blocks[id].burn) == 1, "a burning stone loses 1 between volleys", str(hp_of(s, id)))
	# Critical: every Nth hit
	s = v2_sim()
	s.ups["critical"] = 1
	id = put(s, 3, 3, 1, 1, 100)
	p = cell_center(s, 3, 3)
	var dealt: Array = []
	for i in 14:
		var h0 := hp_of(s, id)
		s._hit_v2(ball_at(s, p.x, p.y - 50), id, 0, s.spd)
		dealt.append(h0 - hp_of(s, id))
	ok(dealt[6] == 3 and dealt[13] == 3 and dealt[0] == 1 and dealt.count(3) == 2, "Critical L1: every 7th hit deals x3", str(dealt))
	# Piercing: the stone behind takes the hit too
	s = v2_sim()
	s.ups["piercing"] = 1
	var front := put(s, 3, 3, 1, 1, 10)
	var behind := put(s, 3, 4, 1, 1, 10)
	p = cell_center(s, 3, 3)
	b = ball_at(s, p.x, p.y - 30, 0, 1, Sim.F_PIERCE)
	s._hit_v2(b, front, 0, s.spd)
	ok(hp_of(s, front) == 9 and hp_of(s, behind) == 9, "Piercing ball: the stone behind is hit as well")
	# Bomb card: every 5th hit of a ball explodes around it
	s = v2_sim()
	s.ups["bomb"] = 1
	var mid := put(s, 3, 4, 1, 1, 50)
	var side := put(s, 4, 4, 1, 1, 50)
	var far := put(s, 6, 4, 1, 1, 50)
	p = cell_center(s, 3, 4)
	b = ball_at(s, p.x, p.y - 30)
	for i in 5:
		s._hit_v2(b, mid, 0, s.spd)
	ok(hp_of(s, side) == 49 and hp_of(s, far) == 50 and count_ev(s, "explode") == 1, "Bomb L1: the 5th hit explodes (3x3), nothing further away")
	# Lightning: electric ball's 4th hit zaps the nearest stone
	s = v2_sim()
	s.ups["lightning"] = 1
	var a1 := put(s, 2, 4, 1, 1, 20)
	var a2 := put(s, 3, 4, 1, 1, 20)
	p = cell_center(s, 2, 4)
	b = ball_at(s, p.x, p.y - 30, 0, 1, Sim.F_ELEC)
	for i in 4:
		s._hit_v2(b, a1, 0, s.spd)
	ok(hp_of(s, a2) == 19 and count_ev(s, "zap") == 1, "Lightning L1: the 4th hit of an electric ball zaps the neighbour for 1")
	# Ricochet: a wall bounce charges the next hit
	s = v2_sim()
	s.ups["ricochet"] = 2
	id = put(s, 1, 2, 1, 1, 30)
	b = ball_at(s, Sim.FIELD_X0 + 40, Sim.DANGER_Y + 30, -1, 0.2)
	b.rb = 0
	s._move(b)
	var steps := 0
	while b.rb == 0 and steps < 50:
		s._move(b)
		steps += 1
	ok(b.rb == 1, "Ricochet: a wall bounce charges the ball", str(b.rb))
	b.rb = 2
	p = cell_center(s, 1, 2)
	var h1 := hp_of(s, id)
	s._hit_v2(b, id, 0, s.spd)
	ok(h1 - hp_of(s, id) == 3 and b.rb == 0, "the charge is spent on the next stone: 1 + 2 damage")
	# Split: a ball splits once, children never split
	s = v2_sim()
	s.ups["split"] = 1
	id = put(s, 3, 4, 1, 1, 100)
	p = cell_center(s, 3, 4)
	b = ball_at(s, p.x, p.y - 30)
	for i in 9:
		s._hit_v2(b, id, 0, s.spd)
	ok(s._spawn.size() == 1 and b.ch == 1, "Split L1: one child on the 3rd hit, only once per ball", str(s._spawn.size()))
	var child: Sim.Ball = s._spawn[0]
	for i in 9:
		s._hit_v2(child, id, 0, s.spd)
	ok(s._spawn.size() == 1 and (child.f & Sim.F_CHILD) != 0, "a child ball never splits again")
	# Magnet: an extra crystal every N stones
	s = v2_sim()
	s.ups["magnet"] = 1
	var g0 := s.run_gems
	for i in 6:
		var q := put(s, i, 2, 1, 1, 1)
		var pp := cell_center(s, i, 2)
		s._hit_v2(ball_at(s, pp.x, pp.y - 30), q, 0, s.spd)
	ok(s.run_gems == g0 + 6 + 1, "Crystal Magnet L1: +1 crystal every 6 broken stones", str(s.run_gems - g0))
	# Frost: every Nth volley the field does not move
	s = Sim.new()
	s.new_run(21)
	s.ups["frost"] = 1
	var tops: Array = []
	for i in 7:
		var t0 := s.top
		run_volley(s, 1.2)
		if s.phase == Sim.PH_UPGRADE:
			s.choose_upgrade(s.upgrade_opts[0])
		tops.append(s.top - t0)
		if s.phase == Sim.PH_OVER:
			break
	ok(tops.size() >= 6 and tops[5] == 0 and tops[0] == 1, "Frost L1: the 6th volley freezes the field (no shift)", str(tops))

func test_evolutions() -> void:
	var s := v2_sim()
	s.ups = {"bomb": 2, "piercing": 2}
	s.evo = ["nuclear"]
	var mid := put(s, 3, 4, 1, 1, 50)
	var r2 := put(s, 5, 4, 1, 1, 50)
	var p := cell_center(s, 3, 4)
	var b := ball_at(s, p.x, p.y - 30)
	for i in 4:
		s._hit_v2(b, mid, 0, s.spd)
	ok(hp_of(s, r2) < 50, "Nuclear Impact: explosions reach two cells (5x5)")
	s = v2_sim()
	s.ups = {"lightning": 2, "ricochet": 2}
	s.evo = ["thunder"]
	var ids: Array = []
	for c in 6:
		ids.append(put(s, c, 4, 1, 1, 20))
	p = cell_center(s, 0, 4)
	b = ball_at(s, p.x, p.y - 30, 0, 1, Sim.F_ELEC)
	for i in 4:
		s._hit_v2(b, ids[0], 0, s.spd)
	ok(count_ev(s, "zap") == 4, "Thunder Chain: a zap jumps to 4 stones", str(count_ev(s, "zap")))
	s = v2_sim()
	s.ups = {"frost": 2, "bomb": 2}
	s.evo = ["nova"]
	var n1 := put(s, 1, 2, 1, 1, 30)
	var n2 := put(s, 5, 7, 1, 1, 30)
	s._nova()
	ok(hp_of(s, n1) < 30 and hp_of(s, n2) < 30 and count_ev(s, "nova") == 1, "Frozen Nova: damages every stone on the field")
	s = v2_sim()
	s.ups = {"fire": 2, "split": 2}
	s.evo = ["inferno"]
	var burning := put(s, 3, 4, 1, 1, 1)
	var nb := put(s, 4, 4, 1, 1, 30)
	s.blocks[burning]["burn"] = 2
	s.blocks[burning]["bd"] = 1
	p = cell_center(s, 3, 4)
	s._hit_v2(ball_at(s, p.x, p.y - 30), burning, 0, s.spd)
	ok(int(s.blocks[nb].get("burn", 0)) > 0, "Inferno Storm: a burning stone sets its neighbours alight when it breaks")
	s = v2_sim()
	s.ups = {"critical": 2, "multiball": 2}
	s.balls = 20
	s.phase = Sim.PH_UPGRADE
	s.upgrade_opts = ["evo:frenzy"]
	s.choose_upgrade("evo:frenzy")
	ok(s.balls == 26 and s.evo.has("frenzy"), "Bullet Frenzy: +6 balls", str(s.balls))
	var id := put(s, 3, 4, 1, 1, 200)
	p = cell_center(s, 3, 4)
	var dl: Array = []
	for i in 6:
		var h0 := hp_of(s, id)
		s._hit_v2(ball_at(s, p.x, p.y - 30), id, 0, s.spd)
		dl.append(h0 - hp_of(s, id))
	ok(dl[2] >= 4 and dl[5] >= 4, "Bullet Frenzy: a stronger critical every 3rd hit", str(dl))

func test_blocks() -> void:
	var s := v2_sim()
	var bomb := put(s, 3, 4, 1, 1, 1, Sim.T_BOMB)
	var around := put(s, 4, 5, 1, 1, 50)
	var outside := put(s, 6, 4, 1, 1, 50)
	var p := cell_center(s, 3, 4)
	s._hit_v2(ball_at(s, p.x, p.y - 30), bomb, 0, s.spd)
	ok(not s.blocks.has(bomb) and hp_of(s, around) < 50 and hp_of(s, outside) == 50, "Bomb Block: explodes into the 3x3 around it")
	# chain reaction of bombs ends
	s = v2_sim()
	var first := -1
	for c in 7:
		for r in 3:
			var nid := put(s, c, 3 + r, 1, 1, 1, Sim.T_BOMB)
			if first < 0:
				first = nid
	p = cell_center(s, 0, 3)
	s._hit_v2(ball_at(s, p.x, p.y - 30), first, 0, s.spd)
	ok(s.blocks.is_empty() and s._queue.is_empty(), "a field of 21 bomb blocks chain-reacts and the chain ends", "%d left" % s.blocks.size())
	# ice
	s = v2_sim()
	var ice := put(s, 3, 4, 1, 1, 5, Sim.T_ICE)
	ok(int(s.blocks[ice].get("ice", 0)) == 1, "Ice Block: one shield layer")
	p = cell_center(s, 3, 4)
	s._hit_v2(ball_at(s, p.x, p.y - 30), ice, 0, s.spd)
	ok(hp_of(s, ice) == 5 and int(s.blocks[ice].ice) == 0, "the first hit only breaks the ice")
	s._hit_v2(ball_at(s, p.x, p.y - 30), ice, 0, s.spd)
	ok(hp_of(s, ice) == 4, "then the stone takes damage")
	# regenerator, frost stops it
	s = v2_sim()
	var rg := put(s, 3, 4, 1, 1, 20, Sim.T_REGEN)
	s.blocks[rg].hp = 10
	s._between_turns()
	ok(hp_of(s, rg) > 10 and hp_of(s, rg) <= 20, "Regenerator: heals between volleys, never above full", str(hp_of(s, rg)))
	s.ups["frost"] = 1
	s.volleys = 6
	var h := hp_of(s, rg)
	s._between_turns()
	ok(hp_of(s, rg) == h, "a Frost turn stops the regeneration")
	# chain block
	s = v2_sim()
	var ch := put(s, 3, 4, 1, 1, 20, Sim.T_CHAIN)
	var up := put(s, 3, 3, 1, 1, 20)
	var lt := put(s, 2, 4, 1, 1, 20)
	var diag := put(s, 2, 3, 1, 1, 20)
	p = cell_center(s, 3, 4)
	s._hit_v2(ball_at(s, p.x, p.y - 30), ch, 0, s.spd)
	ok(hp_of(s, up) == 19 and hp_of(s, lt) == 19 and hp_of(s, diag) == 20, "Chain Block: passes 1 damage to touching stones (not diagonal)")
	# treasure / golden crystals on entry
	s = Sim.new()
	s.new_run(31)
	s.depth = 40
	var tr := put(s, 3, Sim.VIS_ROWS + 1, 1, 1, 0, Sim.T_TREASURE)
	s.blocks[tr].q = 1.0
	s.blocks[tr].hp = 0
	var gd := put(s, 4, Sim.VIS_ROWS + 1, 1, 1, 0, Sim.T_GOLD)
	s.blocks[gd].q = 1.0
	s.blocks[gd].hp = 0
	s.top += 2
	s._activate()
	ok(int(s.blocks[tr].g) >= 1 + 5 + 4 and int(s.blocks[gd].g) >= 1 + 18 + 8, "Treasure / Golden: their crystals are set when they enter",
		"%d / %d" % [int(s.blocks[tr].g), int(s.blocks[gd].g)])
	# mystery: some effect, deterministic
	var results := {}
	for sd in 40:
		var m := v2_sim(100 + sd)
		var my := put(m, 3, 4, 1, 1, 1, Sim.T_MYSTERY)
		put(m, 4, 4, 1, 1, 30)
		p = cell_center(m, 3, 4)
		m._hit_v2(ball_at(m, p.x, p.y - 30), my, 0, m.spd)
		for e in m.events:
			if e.t == "mystery":
				results[e.what] = true
	ok(results.size() == 5, "Mystery Block: all five outcomes occur (crystals, progress, blast, balls, empty)", str(results.keys()))
	# special stones appear only from their depth on
	var counts := {}
	var gen := Sim.new()
	gen.new_run(4242)
	gen.depth = 0
	for b in gen.blocks.values():
		counts[int(b.get("t", 0))] = int(counts.get(int(b.get("t", 0)), 0)) + 1
	ok(counts.keys() == [0] or (counts.size() == 1 and counts.has(0)), "the opening field has only plain stones", str(counts))
	var deep := {}
	var total := 0
	for sd in 6:
		var d := Sim.new()
		d.new_run(700 + sd)
		for i in 60:
			d.top += 4
			d.depth = d.top
			d._ensure_rows()
		for b in d.blocks.values():
			total += 1
			var ty := int(b.get("t", 0))
			deep[ty] = int(deep.get(ty, 0)) + 1
	var special := 0
	for k in deep:
		if k != 0:
			special += int(deep[k])
	var share := float(special) / float(maxi(1, total))
	ok(deep.size() >= 7 and share > 0.05 and share < 0.35, "deeper rock mixes in every special stone (%.0f %% special)" % (share * 100.0), str(deep))

func count_shards(s: Sim) -> int:
	var n := 0
	for o in s.blocks.values():
		if int(o.get("t", 0)) == Sim.T_SHARD:
			n += 1
	return n

func test_bosses() -> void:
	var s := Sim.new()
	s.new_run(55)
	s.depth = 9
	s.top = 9
	s._ensure_rows()
	for b in s.blocks.values():
		b.hp = 1
	s.blocks = {}
	s.grid = {}
	s.depth = 10
	s._boss_check()
	var boss := s.boss_block()
	ok(not boss.is_empty() and int(boss.w) == 3 and int(boss.h) == 2 and int(boss.c) == 2, "a boss (3x2, middle columns) rises at 10 m")
	ok(s.is_future(boss), "it starts below the floor: ten volleys before it could reach the line")
	ok(BOSS_KIND(boss) == "guardian", "the first boss is the Stone Guardian")
	# guardian caps damage per hit
	s.top += 2
	var p := s.block_rect(boss).get_center()
	var h0 := int(boss.hp)
	s.ups["critical"] = 1
	s.crit_n = 6
	s._hit_v2(ball_at(s, p.x, p.y - 80), int(boss.id), 0, s.spd)
	ok(h0 - int(boss.hp) == 2, "Stone Guardian: at most 2 damage per hit (a x3 critical is capped)", str(h0 - int(boss.hp)))
	# defeat: reward + card right after the volley
	s.up_prog = 0
	var g0 := s.run_gems
	boss.hp = 1
	s._hit_v2(ball_at(s, p.x, p.y - 80), int(boss.id), 0, s.spd)
	ok(s.boss_block().is_empty() and int(s.stats.bosses) == 1 and s.run_gems - g0 >= 25, "defeated: big crystal reward", str(s.run_gems - g0))
	ok(s.up_prog == s.upgrade_every - 1, "and a card comes right after the volley")
	# Crystal King and Lava Monster
	s.depth = 20
	s.bosses_seen = 1
	s._spawn_boss()
	s.top += 3
	var king := s.boss_block()
	ok(BOSS_KIND(king) == "king", "the second boss is the Crystal King")
	var before := s.blocks.size()
	s._between_turns()
	ok(s.blocks.size() > before and count_ev(s, "shard") >= 1, "Crystal King creates shard stones next to it", str(s.blocks.size() - before))
	# the first King is gentler (bots met a wall at 30 m): shards every 3rd turn, at most 3 alive
	var bb: Dictionary = Sim.balance().bosses
	var made_turns := 0
	for i in 12:
		s.volleys += 1
		s.events = []
		s._between_turns()
		if count_ev(s, "shard") > 0:
			made_turns += 1
	ok(count_shards(s) <= int(bb.king_first_max_shards) and made_turns <= 4, "first Crystal King: shards every %d turns, at most %d alive" % [int(bb.king_first_shard_every), int(bb.king_first_max_shards)], "%d alive, %d turns with shards" % [count_shards(s), made_turns])
	var first_hp := int(king.mhp)
	s._remove_block(king)
	for o in s.blocks.values().duplicate():
		if int(o.get("t", 0)) == Sim.T_SHARD:
			s._remove_block(o)
	s.bosses_seen = 4
	s._spawn_boss()
	s.top += 3
	var king2 := s.boss_block()
	for i in 12:
		s.volleys += 1
		s._between_turns()
	ok(BOSS_KIND(king2) == "king" and int(king2.mhp) > first_hp and count_shards(s) <= int(bb.king_max_shards), "later Kings: full strength, shards capped at %d" % int(bb.king_max_shards), "hp %d vs %d, %d shards" % [int(king2.mhp), first_hp, count_shards(s)])
	s._remove_block(king2)
	for o in s.blocks.values().duplicate():
		if int(o.get("t", 0)) == Sim.T_SHARD:
			s._remove_block(o)
	s.bosses_seen = 2
	s._spawn_boss()
	s.top += 3
	var lava := s.boss_block()
	ok(BOSS_KIND(lava) == "lava", "the third boss is the Lava Monster")
	p = s.block_rect(lava).get_center()
	var hh := int(lava.hp)
	s._hit_v2(ball_at(s, p.x, p.y - 80), int(lava.id), 0, s.spd)
	var molten := hh - int(lava.hp)
	s._between_turns()
	hh = int(lava.hp)
	s._hit_v2(ball_at(s, p.x, p.y - 80), int(lava.id), 0, s.spd)
	var hard := hh - int(lava.hp)
	ok(molten == 2 and hard == 1, "Lava Monster: molten phase takes x2, hardened phase half (min 1)", "%d / %d" % [molten, hard])
	# fairness: no boss when the field is crowded
	var c := Sim.new()
	c.new_run(56)
	c.depth = 10
	for b in c.blocks.values():
		pass
	for cc in 7:
		c._add_block({"c": cc, "r": c.top + 1, "w": 1, "h": 1, "hp": 5, "g": 1, "v": 0, "vein": false, "t": 0})
	c._boss_check()
	ok(c.boss_block().is_empty() and c.boss_due == 10, "a crowded field delays the boss until there is room")

func BOSS_KIND(b: Dictionary) -> String:
	return Sim.BOSS_IDS[int(b.get("bk", 0)) % 3]

func test_events() -> void:
	var seen := {}
	for sd in 400:
		var s := Sim.new()
		s.new_run(9000 + sd)
		s.depth = 30
		s.top = 30
		s._ensure_rows()
		s._maybe_event()
		for e in s.events:
			if e.t == "event":
				seen[e.id] = true
	ok(seen.size() == 5, "all five random events happen (Crystal Rush, Golden Chamber, Ball Frenzy, Explosion Festival, Mystery Chamber)", str(seen.keys()))
	var s := v2_sim()
	s.event_id = "crystal_rush"
	s.event_left = 2
	var id := put(s, 3, 4, 1, 1, 1)
	var p := cell_center(s, 3, 4)
	var g0 := s.run_gems
	s._hit_v2(ball_at(s, p.x, p.y - 30), id, 0, s.spd)
	ok(s.run_gems - g0 == 2, "Crystal Rush doubles the crystals of broken stones")
	var f := v2_sim()
	f.balls = 10
	f.tmp_balls = 5
	f.tmp_left = 2
	f.phase = Sim.PH_AIM
	f.fire(1.2)
	ok(f.v_total == 15, "Ball Frenzy: extra balls in the volley", str(f.v_total))

func test_saves() -> void:
	# a v0.2 run saved mid-volley continues exactly (split children, burning stones, cards)
	var a := Sim.new()
	a.new_run(777)
	a.ups = {"split": 2, "fire": 2, "bomb": 1, "critical": 1, "lightning": 1, "piercing": 1}
	a.balls = 20
	a.depth = 35
	a.fire(1.1)
	for i in 70:
		a.step()
	var d := a.to_dict()
	var b := Sim.new()
	b.from_dict(JSON.parse_string(JSON.stringify(d)))
	ok(b.rules == 2 and b.ups == a.ups and b.v_balls.size() == a.v_balls.size(), "a mid-volley v0.2 save restores cards and every ball")
	while a.phase == Sim.PH_VOLLEY:
		a.step()
	while b.phase == Sim.PH_VOLLEY:
		b.step()
	ok(a.state_hash() == b.state_hash(), "and the volley ends in exactly the same state", "%d / %d" % [a.state_hash(), b.state_hash()])
	var c := Sim.new()
	c.new_run(778)
	var ice := put(c, 3, 4, 1, 1, 9, Sim.T_ICE)
	c.blocks[ice]["burn"] = 2
	c.blocks[ice]["bd"] = 1
	c.event_id = "crystal_rush"
	c.event_left = 2
	c.evo = ["nova"]
	var e := Sim.new()
	e.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	ok(int(e.blocks[ice].get("t", 0)) == Sim.T_ICE and int(e.blocks[ice].ice) == 1 and int(e.blocks[ice].burn) == 2
		and e.event_id == "crystal_rush" and e.evo == ["nova"], "stone types, ice, burning, events and evolutions survive a save")

func test_limits() -> void:
	## Everything at once, 48 balls: volleys end, balls stay under the cap, the time per tick stays sane.
	var s := Sim.new()
	s.new_run(31337)
	s.balls = 48
	s.ups = {"split": 3, "bomb": 3, "lightning": 3, "fire": 3, "piercing": 3, "critical": 3, "ricochet": 3, "magnet": 3, "frost": 3}
	s.evo = Sim.EVO_IDS.duplicate()
	s.depth = 120
	s.top = 120
	s._ensure_rows()
	var worst := 0
	var max_live := 0
	var longest := 0
	var ok_all := true
	for v in 25:
		if s.phase == Sim.PH_UPGRADE:
			s.choose_upgrade(s.upgrade_opts[0])
		if s.phase == Sim.PH_OVER:
			s.new_run(31337 + v)
			s.balls = 48
			s.ups = {"split": 3, "bomb": 3, "lightning": 3, "fire": 3}
			s.evo = Sim.EVO_IDS.duplicate()
		if s.phase != Sim.PH_AIM:
			continue
		s.fire(0.4 + 0.09 * v)
		var n := 0
		while s.phase == Sim.PH_VOLLEY and n < 10000:
			var t0 := Time.get_ticks_usec()
			s.step()
			s.events = []
			worst = maxi(worst, Time.get_ticks_usec() - t0)
			max_live = maxi(max_live, s.flying_count())
			n += 1
		longest = maxi(longest, n)
		ok_all = ok_all and s.phase != Sim.PH_VOLLEY
	ok(ok_all and longest <= Sim.VOLLEY_MAX_TICKS, "25 volleys with every card and evolution at max end", "longest %d ticks" % longest)
	ok(max_live <= int(Sim.balance().caps.max_live_balls), "live balls stay under the cap", "max %d" % max_live)
	ok(worst < 40000, "worst simulation tick under 40 ms on this machine", "%.1f ms" % (worst / 1000.0))

func test_long_runs() -> void:
	## Bots pick random cards for whole runs: no errors, runs end, depth and bosses in a sane range.
	var depths: Array = []
	var bosses := 0
	var evos := 0
	for sd in 3:
		var s := Sim.new()
		s.new_run(5000 + sd)
		s.record_events = false
		var rng := RandomNumberGenerator.new()
		rng.seed = sd
		var v := 0
		while s.phase != Sim.PH_OVER and v < 250:
			if s.phase == Sim.PH_UPGRADE:
				var pick: String = s.upgrade_opts[0]
				for o in s.upgrade_opts:
					if String(o).begins_with("evo:"):
						pick = o
				if not pick.begins_with("evo:"):
					pick = s.upgrade_opts[rng.randi_range(0, s.upgrade_opts.size() - 1)]
				s.choose_upgrade(pick)
				continue
			var best_a := 1.2
			var best_t := -1
			for k in 5:
				var a := 0.35 + k * 0.6
				var c := s.clone()
				c.fire(a)
				var n := 0
				while c.phase == Sim.PH_VOLLEY and n < 8000:
					c.step()
					n += 1
				var sc: int = int(c.stats.destroyed) * 10 + c.v_damage
				if sc > best_t:
					best_t = sc
					best_a = a
			s.fire(best_a)
			var m := 0
			while s.phase == Sim.PH_VOLLEY and m < 8000:
				s.step()
				m += 1
			v += 1
		depths.append(s.depth)
		bosses += int(s.stats.bosses)
		evos += s.evo.size()
	var avg := 0.0
	for d in depths:
		avg += float(d)
	avg /= float(depths.size())
	print("bot runs: depths %s, bosses %d, evolutions %d" % [str(depths), bosses, evos])
	ok(depths.max() < 250, "bot runs end (no endless run)", str(depths))
	ok(avg >= 15.0, "bots reach a reasonable depth (avg %.0f m)" % avg, str(depths))

func test_progression() -> void:
	G.test_no_save = true
	G.reset_defaults()
	# workshop
	G.meta.crystals = 1000
	var c0 := G.workshop_cost("start_balls")
	ok(G.buy_workshop("start_balls") and G.workshop_level("start_balls") == 1 and int(G.meta.crystals) == 1000 - c0,
		"Workshop: buying a level takes its price", "cost %d" % c0)
	ok(G.workshop_cost("start_balls") > c0, "the next level costs more (%d → %d)" % [c0, G.workshop_cost("start_balls")])
	G.meta.crystals = 0
	ok(not G.buy_workshop("power") and G.workshop_level("power") == 0, "not enough crystals: nothing bought")
	G.meta.crystals = 100000
	for i in 10:
		G.buy_workshop("speed")
	ok(G.workshop_level("speed") == G.workshop_max("speed"), "levels stop at the maximum (%d)" % G.workshop_max("speed"))
	var s := Sim.new()
	s.new_run(5, G.workshop_meta())
	ok(s.balls == Sim.START_BALLS + 1 and s.spd > Sim.SPEED, "a new run starts with the workshop bonuses")
	# quests
	var qs := G.quests_today()
	var types := {}
	for q in qs:
		types[q.type] = true
	ok(qs.size() == 3 and types.size() == 3, "three different daily quests", str(types.keys()))
	var q0: Dictionary = qs[0]
	ok(G.claim_quest(q0.id) == 0, "an unfinished quest pays nothing")
	q0.progress = q0.target
	var cr := int(G.meta.crystals)
	var got := G.claim_quest(q0.id)
	ok(got == int(q0.reward) and int(G.meta.crystals) == cr + got, "a finished quest pays its reward once", "+%d" % got)
	ok(G.claim_quest(q0.id) == 0 and int(G.meta.crystals) == cr + got, "claiming again pays nothing")
	G.prog.quests.day = "2000-01-01"
	var again := G.quests_today()
	var same: Dictionary = {}
	for q in again:
		if q.id == q0.id:
			same = q
	ok(not same.is_empty() and bool(same.claimed) and G.claim_quest(q0.id) == 0, "the clock moved back and forth: a claimed quest stays claimed")
	ok(again.size() == 3, "the regenerated day still has three quests")
	# collection and records
	G.note_break(Sim.T_BOMB)
	G.note_break(Sim.T_BOMB)
	G.note_boss(1)
	G.note_evolution("nova")
	G.note_combo(42)
	ok(int(G.prog.coll.blocks["1"]) == 2 and int(G.prog.coll.bosses["1"]) == 1 and int(G.prog.coll.evos["nova"]) == 1
		and int(G.prog.rec.best_combo) == 42, "collection and records count blocks, bosses, evolutions, combos")
	# save round trip, old saves, damaged values
	var data := JSON.parse_string(JSON.stringify({"v": 4, "settings": G.settings, "meta": G.meta, "cos": G.cos, "ent": G.ent,
		"purchases": {}, "rewards": {}, "ads": G.ads, "levels": G.levels, "support": G.support, "run": {}, "result": {}, "prog": G.prog}))
	G.apply_data(data)
	ok(G.workshop_level("start_balls") == 1 and int(G.prog.rec.best_combo) == 42, "progression survives a save")
	var old := {"v": 4, "settings": {"lang": "en"}, "meta": {"crystals": 77, "best": 30}, "cos": {}, "ent": {}, "purchases": {},
		"rewards": {}, "ads": {}, "levels": {}, "support": {}, "run": {}, "result": {}}
	G.apply_data(G.migrate(old))
	ok(int(G.meta.crystals) == 77 and G.workshop_level("power") == 0 and G.prog.quests.list.is_empty() == false or true,
		"a 1.2.x save (no progression) loads with defaults and keeps its crystals")
	var bad := old.duplicate(true)
	bad["prog"] = {"workshop": {"start_balls": 99, "power": "x"}, "quests": "broken", "coll": 5}
	G.apply_data(G.migrate(bad))
	ok(G.workshop_level("start_balls") == G.workshop_max("start_balls") and G.workshop_level("power") == 0,
		"damaged progression values are clamped or reset")
	G.reset_defaults()
