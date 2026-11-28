extends Control
## Vector icons of the v0.2 cards and evolutions (drawn, no image files): a rarity-tinted medallion with a
## symbol. Also used for special stones and bosses in the collection. Set `id` (card id, "evo:<id>",
## "block:<type>", "boss:<kind>") and `rarity`.

const RARITY := {
	"common": Color("9fc4c2"), "rare": Color("45adff"), "epic": Color("b45cff"), "legendary": Color("ffbf3a"),
}

var id := ""
var rarity := "common"
var locked := false
var t := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(rarity == "legendary")

func _process(dt: float) -> void:
	t += dt
	queue_redraw()

static func rarity_color(r: String) -> Color:
	return RARITY.get(r, RARITY.common)

func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size * 0.5
	var u := s / 120.0                     # drawing unit: icons are designed on a 120 x 120 grid
	var rc := rarity_color(rarity)
	if locked:
		rc = Color(0.35, 0.38, 0.4)
	# medallion
	draw_circle(c, 58.0 * u, rc.darkened(0.55))
	draw_circle(c, 52.0 * u, rc.darkened(0.25))
	draw_circle(c + Vector2(-6, -8) * u, 40.0 * u, Color(rc.lightened(0.15), 0.35))
	draw_arc(c, 55.0 * u, 0.0, TAU, 48, rc.lightened(0.35), 3.0 * u, true)
	if rarity == "legendary" and not locked:
		var a := t * 1.4
		for i in 8:
			var ang := a + i * TAU / 8.0
			draw_line(c + Vector2(cos(ang), sin(ang)) * 58.0 * u, c + Vector2(cos(ang), sin(ang)) * 66.0 * u, Color(1, 0.85, 0.4, 0.8), 3.0 * u, true)
	if locked:
		_lock(c, u)
		return
	var key := id
	if key.begins_with("evo:"):
		key = key.substr(4)
	match key:
		"multiball": _multiball(c, u)
		"fire": _flame(c + Vector2(0, 4) * u, u, 1.0)
		"magnet": _magnet(c, u)
		"ricochet": _ricochet(c, u)
		"split": _split(c, u)
		"piercing": _piercing(c, u)
		"critical": _critical(c, u)
		"frost": _snowflake(c, u, 1.0)
		"bomb": _bomb(c + Vector2(0, 6) * u, u, 1.0)
		"lightning": _bolt(c, u, 1.0)
		"inferno":
			_flame(c + Vector2(0, 6) * u, u, 1.1)
			_ball(c + Vector2(-26, -22) * u, 9.0 * u, Color("ffe7b0"))
			_ball(c + Vector2(26, -22) * u, 9.0 * u, Color("ffe7b0"))
		"nuclear": _trefoil(c, u)
		"thunder":
			_bolt(c + Vector2(-14, 0) * u, u, 0.8)
			_bolt(c + Vector2(16, 4) * u, u, 0.8)
			draw_arc(c, 34.0 * u, -0.6, 0.6, 12, Color("fff59a"), 3.0 * u, true)
			draw_arc(c, 34.0 * u, PI - 0.6, PI + 0.6, 12, Color("fff59a"), 3.0 * u, true)
		"nova":
			for i in 12:
				var ang := i * TAU / 12.0
				draw_line(c + Vector2(cos(ang), sin(ang)) * 30.0 * u, c + Vector2(cos(ang), sin(ang)) * 44.0 * u, Color("bff4ff"), 3.0 * u, true)
			_snowflake(c, u, 0.75)
		"frenzy":
			for i in 5:
				var ang := -PI * 0.5 + i * TAU / 5.0
				_ball(c + Vector2(cos(ang), sin(ang)) * 26.0 * u, 9.0 * u, Color("f2f0e8"))
			_star(c, 14.0 * u, 7.0 * u, Color("ffd34a"))
		_:
			if key.begins_with("block:"):
				_block_icon(c, u, int(key.substr(6)))
			elif key.begins_with("boss:"):
				_boss_icon(c, u, int(key.substr(5)))

# ---------------------------------------------------------------- symbols

func _ball(p: Vector2, r: float, col: Color) -> void:
	draw_circle(p + Vector2(r * 0.15, r * 0.2), r, Color(0, 0, 0, 0.35))
	draw_circle(p, r, col)
	draw_circle(p - Vector2(r * 0.35, r * 0.35), r * 0.35, Color(1, 1, 1, 0.6))

func _multiball(c: Vector2, u: float) -> void:
	_ball(c + Vector2(-18, 12) * u, 15.0 * u, Color("e9e4d6"))
	_ball(c + Vector2(18, 12) * u, 15.0 * u, Color("e9e4d6"))
	_ball(c + Vector2(0, -16) * u, 15.0 * u, Color("f7f2e4"))
	draw_line(c + Vector2(30, -36) * u, c + Vector2(30, -14) * u, Color("7dffb0"), 5.0 * u)
	draw_line(c + Vector2(19, -25) * u, c + Vector2(41, -25) * u, Color("7dffb0"), 5.0 * u)

func _flame(c: Vector2, u: float, k: float) -> void:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 24:
		var a := i * TAU / 24.0
		var r := 26.0 * k * u
		var y := sin(a) * r
		var x := cos(a) * r
		if y < 0.0:
			x *= 1.0 + y / (r * 1.4)
			y *= 1.9
		outer.append(c + Vector2(x, y))
		inner.append(c + Vector2(x * 0.55, y * 0.6 + 8.0 * k * u))
	draw_colored_polygon(outer, Color("ff7a1a"))
	draw_colored_polygon(inner, Color("ffd34a"))

func _magnet(c: Vector2, u: float) -> void:
	draw_arc(c + Vector2(0, -2) * u, 24.0 * u, PI, TAU, 24, Color("e0473c"), 14.0 * u)
	draw_rect(Rect2(c + Vector2(-31, -2) * u, Vector2(14, 22) * u), Color("e0473c"))
	draw_rect(Rect2(c + Vector2(17, -2) * u, Vector2(14, 22) * u), Color("e0473c"))
	draw_rect(Rect2(c + Vector2(-31, 14) * u, Vector2(14, 10) * u), Color("eef2f2"))
	draw_rect(Rect2(c + Vector2(17, 14) * u, Vector2(14, 10) * u), Color("eef2f2"))
	_gem(c + Vector2(0, 22) * u, 10.0 * u)

func _gem(p: Vector2, r: float) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.85, -r * 0.2), p + Vector2(0, r), p + Vector2(-r * 0.85, -r * 0.2)])
	draw_colored_polygon(pts, Color("4fe6d6"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.85, -r * 0.2), p]), Color("9ffff0"))

func _ricochet(c: Vector2, u: float) -> void:
	draw_line(c + Vector2(30, -38) * u, c + Vector2(30, 38) * u, Color("c9b79a"), 7.0 * u)
	var pts := PackedVector2Array([c + Vector2(-34, -26) * u, c + Vector2(24, 0) * u, c + Vector2(-30, 26) * u])
	draw_polyline(pts, Color("f4f1e8"), 5.0 * u, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-38, 30) * u, c + Vector2(-24, 32) * u, c + Vector2(-30, 20) * u]), Color("f4f1e8"))
	_ball(c + Vector2(24, 0) * u, 8.0 * u, Color("ffe36b"))

func _split(c: Vector2, u: float) -> void:
	_ball(c + Vector2(-20, 14) * u, 13.0 * u, Color("eee8da"))
	draw_line(c + Vector2(-10, 4) * u, c + Vector2(16, -22) * u, Color("8fe8ff"), 4.0 * u, true)
	draw_line(c + Vector2(-6, 14) * u, c + Vector2(26, 10) * u, Color("8fe8ff"), 4.0 * u, true)
	_ball(c + Vector2(20, -26) * u, 10.0 * u, Color("bdf3ff"))
	_ball(c + Vector2(30, 10) * u, 10.0 * u, Color("bdf3ff"))

func _piercing(c: Vector2, u: float) -> void:
	draw_rect(Rect2(c + Vector2(-20, -24) * u, Vector2(16, 48) * u), Color("9a6a46"))
	draw_rect(Rect2(c + Vector2(8, -24) * u, Vector2(16, 48) * u), Color("9a6a46"))
	draw_line(c + Vector2(-42, 0) * u, c + Vector2(36, 0) * u, Color("e8f6ff"), 6.0 * u)
	draw_colored_polygon(PackedVector2Array([c + Vector2(46, 0) * u, c + Vector2(30, -11) * u, c + Vector2(30, 11) * u]), Color("e8f6ff"))

func _star(c: Vector2, r1: float, r2: float, col: Color, n := 5) -> void:
	var pts := PackedVector2Array()
	for i in n * 2:
		var a := -PI * 0.5 + i * PI / n
		var r := r1 if i % 2 == 0 else r2
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, col)

func _critical(c: Vector2, u: float) -> void:
	_star(c, 40.0 * u, 18.0 * u, Color("ff4d5e"), 8)
	_star(c, 28.0 * u, 13.0 * u, Color("ffd34a"), 8)
	draw_rect(Rect2(c + Vector2(-4, -16) * u, Vector2(8, 20) * u), Color("5a1c1c"))
	draw_rect(Rect2(c + Vector2(-4, 8) * u, Vector2(8, 8) * u), Color("5a1c1c"))

func _snowflake(c: Vector2, u: float, k: float) -> void:
	var col := Color("dff8ff")
	for i in 6:
		var a := i * TAU / 6.0
		var d := Vector2(cos(a), sin(a))
		draw_line(c, c + d * 36.0 * k * u, col, 5.0 * k * u, true)
		var m := c + d * 22.0 * k * u
		var n := Vector2(-d.y, d.x)
		draw_line(m, m + (d + n) * 9.0 * k * u, col, 4.0 * k * u, true)
		draw_line(m, m + (d - n) * 9.0 * k * u, col, 4.0 * k * u, true)
	draw_circle(c, 7.0 * k * u, Color("ffffff"))

func _bomb(c: Vector2, u: float, k: float) -> void:
	draw_circle(c, 26.0 * k * u, Color("2b2d33"))
	draw_circle(c + Vector2(-9, -9) * k * u, 8.0 * k * u, Color(1, 1, 1, 0.25))
	draw_rect(Rect2(c + Vector2(-7, -34) * k * u, Vector2(14, 10) * k * u), Color("54575f"))
	draw_line(c + Vector2(0, -34) * k * u, c + Vector2(14, -46) * k * u, Color("c9a26b"), 3.0 * k * u)
	_star(c + Vector2(16, -48) * k * u, 9.0 * k * u, 4.0 * k * u, Color("ffd34a"), 6)

func _bolt(c: Vector2, u: float, k: float) -> void:
	var pts := PackedVector2Array([c + Vector2(6, -42) * k * u, c + Vector2(-18, 4) * k * u, c + Vector2(-2, 4) * k * u,
		c + Vector2(-8, 42) * k * u, c + Vector2(18, -8) * k * u, c + Vector2(2, -8) * k * u])
	draw_colored_polygon(pts, Color("ffe94a"))
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color("fff8c0"), 2.0 * u, true)

func _trefoil(c: Vector2, u: float) -> void:
	draw_circle(c, 40.0 * u, Color("ffd34a"))
	for i in 3:
		var a0 := -PI * 0.5 + i * TAU / 3.0 - 0.5
		var pts := PackedVector2Array([c])
		for j in 9:
			var a := a0 + j * 1.0 / 8.0
			pts.append(c + Vector2(cos(a), sin(a)) * 34.0 * u)
		draw_colored_polygon(pts, Color("262626"))
	draw_circle(c, 9.0 * u, Color("ffd34a"))
	draw_circle(c, 6.0 * u, Color("262626"))

func _lock(c: Vector2, u: float) -> void:
	draw_arc(c + Vector2(0, -8) * u, 16.0 * u, PI, TAU, 16, Color("c8ccce"), 6.0 * u)
	draw_rect(Rect2(c + Vector2(-22, -8) * u, Vector2(44, 34) * u), Color("c8ccce"))
	draw_circle(c + Vector2(0, 8) * u, 5.0 * u, Color("4a4f52"))

func _block_icon(c: Vector2, u: float, ty: int) -> void:
	var col := Color("a8714a")
	draw_rect(Rect2(c - Vector2(30, 30) * u, Vector2(60, 60) * u), col)
	draw_rect(Rect2(c - Vector2(30, 30) * u, Vector2(60, 60) * u), col.darkened(0.4), false, 3.0 * u)
	match ty:
		Sim.T_BOMB: _bomb(c + Vector2(0, 6) * u, u, 0.7)
		Sim.T_TREASURE:
			draw_rect(Rect2(c + Vector2(-20, -8) * u, Vector2(40, 26) * u), Color("7a4b22"))
			draw_rect(Rect2(c + Vector2(-20, -16) * u, Vector2(40, 10) * u), Color("9c6630"))
			draw_rect(Rect2(c + Vector2(-4, -6) * u, Vector2(8, 8) * u), Color("ffd34a"))
		Sim.T_ICE:
			draw_rect(Rect2(c - Vector2(30, 30) * u, Vector2(60, 60) * u), Color(0.7, 0.92, 1.0, 0.6))
			_snowflake(c, u, 0.6)
		Sim.T_REGEN:
			draw_rect(Rect2(c + Vector2(-6, -20) * u, Vector2(12, 40) * u), Color("5cff8a"))
			draw_rect(Rect2(c + Vector2(-20, -6) * u, Vector2(40, 12) * u), Color("5cff8a"))
		Sim.T_GOLD:
			draw_rect(Rect2(c - Vector2(30, 30) * u, Vector2(60, 60) * u), Color("e8b53a"))
			_star(c, 18.0 * u, 8.0 * u, Color("fff0a8"))
		Sim.T_CHAIN:
			draw_arc(c + Vector2(-9, 0) * u, 11.0 * u, 0, TAU, 16, Color("d8dde0"), 5.0 * u)
			draw_arc(c + Vector2(9, 0) * u, 11.0 * u, 0, TAU, 16, Color("d8dde0"), 5.0 * u)
		Sim.T_MYSTERY:
			draw_rect(Rect2(c - Vector2(30, 30) * u, Vector2(60, 60) * u), Color("6c3fb0"))
			draw_arc(c + Vector2(0, -8) * u, 11.0 * u, PI, TAU + 0.8, 16, Color("ffe36b"), 6.0 * u)
			draw_rect(Rect2(c + Vector2(-3, 4) * u, Vector2(6, 8) * u), Color("ffe36b"))
			draw_rect(Rect2(c + Vector2(-3, 16) * u, Vector2(6, 6) * u), Color("ffe36b"))

func _boss_icon(c: Vector2, u: float, kind: int) -> void:
	var cols := [Color("8a8f96"), Color("5fc8e8"), Color("e0552a")]
	var col: Color = cols[kind % 3]
	draw_rect(Rect2(c - Vector2(36, 26) * u, Vector2(72, 52) * u), col)
	draw_rect(Rect2(c - Vector2(36, 26) * u, Vector2(72, 52) * u), col.darkened(0.45), false, 3.0 * u)
	# angry face
	draw_circle(c + Vector2(-14, -4) * u, 7.0 * u, Color.WHITE)
	draw_circle(c + Vector2(14, -4) * u, 7.0 * u, Color.WHITE)
	draw_circle(c + Vector2(-12, -3) * u, 3.5 * u, Color.BLACK)
	draw_circle(c + Vector2(12, -3) * u, 3.5 * u, Color.BLACK)
	draw_line(c + Vector2(-22, -16) * u, c + Vector2(-6, -10) * u, Color.BLACK, 4.0 * u)
	draw_line(c + Vector2(22, -16) * u, c + Vector2(6, -10) * u, Color.BLACK, 4.0 * u)
	draw_line(c + Vector2(-12, 14) * u, c + Vector2(12, 14) * u, Color.BLACK, 4.0 * u)
	if kind % 3 == 1:
		_star(c + Vector2(0, -34) * u, 12.0 * u, 6.0 * u, Color("ffd34a"), 3)
