extends Node2D
## Drawn on top of a stone (under its number): the look of special stones, burning, the boss face and HP bar,
## and the faces of "living" stones — eyes that follow the nearest ball, blink, widen when a ball comes close,
## squint when hit and look surprised when a neighbour breaks. View only: never touches the simulation.

const T_COLORS := {
	Sim.T_BOMB: Color("3b3d44"), Sim.T_TREASURE: Color("c99a3a"), Sim.T_ICE: Color("bfefff"), Sim.T_REGEN: Color("6dff9a"),
	Sim.T_GOLD: Color("ffd04a"), Sim.T_CHAIN: Color("c8d2d8"), Sim.T_MYSTERY: Color("8a55e0"), Sim.T_SHARD: Color("7ff0ff"),
}

var world: Node2D
var id := 0
var ty := 0
var alive := false
var sz := Vector2(86, 86)
var t := 0.0
var blink_at := 2.0
var blink := 0.0
var hurt := 0.0
var surprise := 0.0
var look := Vector2.ZERO
var scared := 0.0
var bk := 0
var seed := 0

func setup(w: Node2D, b: Dictionary, size: Vector2) -> void:
	world = w
	id = int(b.id)
	ty = int(b.get("t", 0))
	bk = int(b.get("bk", 0))
	sz = size
	seed = int(b.id) * 7919
	# about one plain stone in five has a face; every special stone and every boss has one
	alive = ty != Sim.T_NORMAL or ((Sim.mix(int(b.id), 0x51F15E) >> 7) % 100) < 20
	blink_at = 1.0 + float(Sim.mix(seed, 3) % 300) / 100.0
	t = float(Sim.mix(seed, 5) % 100) / 10.0

func on_hit() -> void:
	hurt = 0.4

func on_neighbour_break() -> void:
	surprise = 0.6

var _acc := 0.0

func _process(dt: float) -> void:
	# faces and overlays animate at ~30 Hz: half the redraws, no visible difference
	_acc += dt
	if _acc < 1.0 / 30.0:
		return
	dt = _acc
	_acc = 0.0
	t += dt
	hurt = maxf(0.0, hurt - dt)
	surprise = maxf(0.0, surprise - dt)
	if alive:
		blink_at -= dt
		if blink_at <= 0.0:
			blink = 0.12
			blink_at = 2.0 + float(Sim.mix(seed, int(t * 10.0)) % 300) / 100.0
		blink = maxf(0.0, blink - dt)
		var gp := global_position
		var near: Vector2 = world.nearest_ball(gp)
		var d := gp.distance_to(near) if near != Vector2.INF else 99999.0
		var want := Vector2.ZERO
		if d < 600.0:
			want = (near - gp).normalized()
		look = look.lerp(want, 1.0 - exp(-dt * 10.0))
		scared = move_toward(scared, 1.0 if d < 150.0 else 0.0, dt * 6.0)
	queue_redraw()

func _draw() -> void:
	var b: Dictionary = world.sim.blocks.get(id, {})
	if b.is_empty():
		return
	var half := sz * 0.5
	var r := Rect2(-half, sz)
	match ty:
		Sim.T_BOMB:
			draw_rect(r, Color(0.08, 0.08, 0.1, 0.35))
			var fp := Vector2(half.x * 0.55, -half.y * 0.62)
			draw_circle(Vector2(0, half.y * 0.1), minf(sz.x, sz.y) * 0.18, Color(0.12, 0.12, 0.14, 0.55))
			draw_line(fp, fp + Vector2(10, -12), Color("c9a26b"), 3.0)
			var fl := 0.6 + 0.4 * sin(t * 18.0)
			draw_circle(fp + Vector2(11, -14), 5.0 * fl + 2.0, Color(1.0, 0.75, 0.2, 0.9))
			draw_circle(fp + Vector2(11, -14), 2.5, Color(1, 1, 0.8))
			draw_rect(r, Color(1.0, 0.25, 0.15, 0.10 + 0.10 * sin(t * 6.0)), false, 4.0)
		Sim.T_TREASURE:
			draw_rect(Rect2(-half.x, -6, sz.x, 12), Color(0.85, 0.65, 0.2, 0.75))
			draw_rect(Rect2(-6, -half.y, 12, sz.y), Color(0.85, 0.65, 0.2, 0.75))
			draw_circle(Vector2.ZERO, 7.0, Color("ffe08a"))
		Sim.T_ICE:
			if int(b.get("ice", 0)) > 0:
				draw_rect(r, Color(0.72, 0.93, 1.0, 0.45))
				draw_line(-half + Vector2(8, 22), -half + Vector2(26, 6), Color(1, 1, 1, 0.8), 3.0)
				draw_line(-half + Vector2(8, 36), -half + Vector2(40, 6), Color(1, 1, 1, 0.5), 2.0)
				draw_rect(r, Color(0.85, 0.97, 1.0, 0.9), false, 3.0)
				if int(b.ice) > 1:
					draw_rect(r.grow(-6), Color(0.85, 0.97, 1.0, 0.7), false, 2.0)
		Sim.T_REGEN:
			var pulse := 0.5 + 0.5 * sin(t * 3.0)
			draw_rect(r, Color(0.35, 1.0, 0.55, 0.10 + 0.08 * pulse), false, 5.0)
			var cp := Vector2(half.x - 16, half.y - 16)
			draw_rect(Rect2(cp - Vector2(3, 9), Vector2(6, 18)), Color(0.4, 1.0, 0.6, 0.9))
			draw_rect(Rect2(cp - Vector2(9, 3), Vector2(18, 6)), Color(0.4, 1.0, 0.6, 0.9))
		Sim.T_GOLD:
			draw_rect(r, Color(1.0, 0.82, 0.25, 0.42))
			var sp := fmod(t * 0.7 + float(seed % 10) * 0.1, 1.0)
			var sx := -half.x + sz.x * sp
			draw_line(Vector2(sx - 10, -half.y), Vector2(sx + 10, half.y), Color(1, 1, 0.85, 0.35), 8.0)
			draw_rect(r, Color(1.0, 0.9, 0.5, 0.95), false, 3.0)
		Sim.T_CHAIN:
			var col := Color(0.82, 0.86, 0.9, 0.9)
			for i in 4:
				var cx := -half.x + 10.0 + i * (sz.x - 20.0) / 3.0
				draw_arc(Vector2(cx, -half.y + 6), 6.0, 0, TAU, 10, col, 2.5)
				draw_arc(Vector2(cx, half.y - 6), 6.0, 0, TAU, 10, col, 2.5)
		Sim.T_MYSTERY:
			draw_rect(r, Color(0.45, 0.2, 0.85, 0.42))
			var bob := sin(t * 3.0) * 3.0
			_q_mark(Vector2(half.x - 16, -half.y + 18 + bob), 9.0)
		Sim.T_SHARD:
			draw_rect(r, Color(0.5, 0.95, 1.0, 0.35))
		Sim.T_BOSS:
			_boss(b, half)
	if int(b.get("burn", 0)) > 0:
		for i in 3:
			var x := -half.x * 0.6 + i * half.x * 0.6
			var h := 14.0 + 6.0 * sin(t * 12.0 + i * 2.0)
			var base := Vector2(x, half.y - 4)
			draw_colored_polygon(PackedVector2Array([base + Vector2(-8, 0), base + Vector2(0, -h), base + Vector2(8, 0)]), Color(1.0, 0.45, 0.1, 0.85))
			draw_colored_polygon(PackedVector2Array([base + Vector2(-4, 0), base + Vector2(0, -h * 0.55), base + Vector2(4, 0)]), Color(1.0, 0.9, 0.3, 0.9))
	if alive and ty != Sim.T_BOSS:
		_face(half, minf(sz.x, sz.y))

func _q_mark(p: Vector2, s: float) -> void:
	draw_arc(p + Vector2(0, -s * 0.4), s * 0.6, PI, TAU + 0.9, 12, Color("ffe36b"), 3.0)
	draw_line(p + Vector2(0, s * 0.2), p + Vector2(0, s * 0.6), Color("ffe36b"), 3.0)
	draw_circle(p + Vector2(0, s * 1.0), 2.0, Color("ffe36b"))

func _face(half: Vector2, m: float) -> void:
	## Small eyes peeking above the number.
	var er := m * 0.09 * (1.0 + 0.3 * scared + 0.2 * surprise)
	var y := -half.y * 0.58
	var dx := m * 0.17
	for side in [-1, 1]:
		var c := Vector2(dx * side, y)
		if hurt > 0.0:
			# > < squint
			var s := float(side)
			draw_line(c + Vector2(-er * s, -er * 0.7), c + Vector2(er * 0.6 * s, 0), Color(0.08, 0.04, 0.02), 2.5)
			draw_line(c + Vector2(er * 0.6 * s, 0), c + Vector2(-er * s, er * 0.7), Color(0.08, 0.04, 0.02), 2.5)
			continue
		if blink > 0.0:
			draw_line(c + Vector2(-er, 0), c + Vector2(er, 0), Color(0.08, 0.04, 0.02), 2.5)
			continue
		draw_circle(c, er + 1.5, Color(0.08, 0.04, 0.02))
		draw_circle(c, er, Color(1, 0.98, 0.94))
		var pr := er * (0.45 - 0.15 * scared)
		draw_circle(c + look * (er - pr) * 0.8, pr, Color(0.06, 0.03, 0.02))
		draw_circle(c + look * (er - pr) * 0.8 + Vector2(-pr * 0.3, -pr * 0.3), pr * 0.3, Color(1, 1, 1, 0.9))
		if surprise > 0.0:
			draw_line(c + Vector2(-er, -er * 1.8), c + Vector2(er, -er * 2.1), Color(0.08, 0.04, 0.02), 2.0)

func _boss(b: Dictionary, half: Vector2) -> void:
	var kind: String = Sim.BOSS_IDS[bk % 3]
	var m := minf(sz.x, sz.y)
	var tint := Color(0.55, 0.58, 0.62, 0.35)
	if kind == "king":
		tint = Color(0.35, 0.85, 1.0, 0.35)
	elif kind == "lava":
		var molten := int(b.get("bp", 0)) == 0
		tint = Color(1.0, 0.35, 0.1, 0.45 + 0.15 * sin(t * 5.0)) if molten else Color(0.35, 0.2, 0.15, 0.45)
	draw_rect(Rect2(-half, sz), tint)
	draw_rect(Rect2(-half, sz), tint.lightened(0.4), false, 5.0)
	# face: angry brows, glowing eyes for lava, a crown for the king
	var y := -half.y * 0.45
	var er := m * 0.11 * (1.0 + 0.25 * scared)
	for side in [-1, 1]:
		var c := Vector2(m * 0.42 * side, y)
		var eye_col := Color(1.0, 0.85, 0.3) if kind == "lava" else Color(1, 0.98, 0.94)
		if hurt > 0.0:
			draw_line(c + Vector2(-er, 0), c + Vector2(er, 0), Color(0.05, 0.02, 0.01), 4.0)
		else:
			draw_circle(c, er + 2.0, Color(0.05, 0.02, 0.01))
			draw_circle(c, er, eye_col)
			draw_circle(c + look * er * 0.45, er * 0.42, Color(0.05, 0.02, 0.01))
		draw_line(c + Vector2(-er * 1.3 * side, -er * 1.6), c + Vector2(er * 1.1 * side, -er * 0.9), Color(0.05, 0.02, 0.01), 5.0)
	var mouth_y := half.y * 0.62
	if hurt > 0.0:
		draw_arc(Vector2(0, mouth_y + 8), m * 0.12, PI + 0.3, TAU - 0.3, 12, Color(0.05, 0.02, 0.01), 4.0)
	else:
		draw_line(Vector2(-m * 0.16, mouth_y), Vector2(m * 0.16, mouth_y), Color(0.05, 0.02, 0.01), 5.0)
		for i in 4:
			var x := -m * 0.12 + i * m * 0.08
			draw_colored_polygon(PackedVector2Array([Vector2(x - 4, mouth_y), Vector2(x, mouth_y + 7), Vector2(x + 4, mouth_y)]), Color(1, 1, 0.95))
	if kind == "king":
		var cy := -half.y - 4.0
		draw_colored_polygon(PackedVector2Array([Vector2(-30, cy), Vector2(-30, cy - 22), Vector2(-15, cy - 10), Vector2(0, cy - 28),
			Vector2(15, cy - 10), Vector2(30, cy - 22), Vector2(30, cy)]), Color("ffd34a"))
	# HP bar above the boss
	var frac := clampf(float(b.hp) / maxf(1.0, float(b.mhp)), 0.0, 1.0)
	var bar := Rect2(-half.x + 8, -half.y - 22, sz.x - 16, 12)
	draw_rect(bar.grow(2), Color(0.05, 0.02, 0.01, 0.85))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), Color(1.0, 0.25, 0.2).lerp(Color(1.0, 0.85, 0.2), frac))
