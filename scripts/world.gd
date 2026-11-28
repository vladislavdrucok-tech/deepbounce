extends Node2D
## Everything drawn in the mine: shaft, walls, arch, cannon, stones with numbers, balls, aim line, danger line.
## Coordinates are the simulation's (720 wide, floor at 1170). Visual only: no rule lives here.

const FX := preload("res://scripts/fx.gd")
const BlockDeco := preload("res://scripts/block_deco.gd")
const ART := "res://assets/art/"
const BALL_SIZE := 27.0
const TRAIL_LEN := 70.0

var sim: Sim
var fx: Node2D
var fx_add: Node2D

var tex := {}
var block_nodes := {}          # id -> Node2D
var label_settings := {}       # font size -> LabelSettings
var bg: Sprite2D
var walls: Array[Sprite2D] = []
var under_node: Node2D
var ground: Sprite2D
var warn_font: Font
var cannon_base: Sprite2D
var barrel: Sprite2D
var collar: Sprite2D
var muzzle_glow: Sprite2D
var barrel_mat: ShaderMaterial
var skin := ""                 # cannon finish on screen
var ball_skin := ""            # ball finish on screen
var pending_ball := ""         # chosen during a volley: applied when the volley ends
var trail_len := TRAIL_LEN
var trail_cols := {}           # kind -> Color
var glow_tint := Color.WHITE
var theme_id := -1
var decor_root: Node2D
var blocks_root: Node2D
var balls_node: Node2D
var glow_node: Node2D
var aim_node: Node2D
var over_node: Node2D
var count_label: Label

var aim_angle := PI * 0.5
var aim_pts := PackedVector2Array()
var aim_visible := false
var aim_alpha := 0.0
var recoil := 0.0
var heat := 0.0
var scroll := 0.0
var scroll_target := 0.0
var shake := 0.0
var shake_off := Vector2.ZERO
var danger := 0
var danger_t := 0.0
var t := 0.0
var spill: Sprite2D

# ball rendering: positions before/after the last step, trails per ball index
var ball_pts := PackedVector2Array()  # balls in flight this frame (living stones look at them)
var prev_pos := {}
var trails := {}
var interp := 1.0

func _ready() -> void:
	for f in ["bg/shaft", "bg/bedrock", "bg/crust", "walls/wall_left", "walls/wall_right", "cannon/arch", "cannon/barrel_normal",
			"balls/ball_normal", "balls/ball_heavy", "balls/ball_electric", "fx/glow_warm", "fx/glow_teal",
			"fx/glow_white", "fx/gem", "fx/sparkle", "fx/dust"]:
		tex[f] = load(ART + f + ".png")
	for w in [1, 2]:
		for h in [1, 2]:
			for v in 4:
				tex["stone_%dx%d_v%d" % [w, h, v]] = load(ART + "stones/stone_%dx%d_v%d.png" % [w, h, v])
			for s in [1, 2, 3]:
				tex["crack_%dx%d_s%d" % [w, h, s]] = load(ART + "stones/crack_%dx%d_s%d.png" % [w, h, s])
			tex["vein_%dx%d" % [w, h]] = load(ART + "stones/vein_%dx%d.png" % [w, h])
	_build_static()

const BALL_LOOK := {
	# trail colour of normal / heavy / electric balls, trail length, glow tint. Heavy and electric keep their
	# own colours on every finish, so the series stays readable.
	"classic": {"trail": ["fff0cc", "ffc780", "8cfff2"], "len": 70.0, "glow": "ffffff"},
	"copper": {"trail": ["ffb070", "ffc780", "8cfff2"], "len": 74.0, "glow": "ffd0a0"},
	"teal": {"trail": ["9ff6ec", "ffc780", "8cfff2"], "len": 70.0, "glow": "c8fff8"},
	"amber": {"trail": ["ffc45a", "ffb060", "8cfff2"], "len": 78.0, "glow": "ffd890"},
	"frost": {"trail": ["e6f6ff", "ffd0a0", "a8fff6"], "len": 40.0, "glow": "e8f6ff"},
	"obsidian": {"trail": ["58f0e2", "ffb070", "8cfff2"], "len": 66.0, "glow": "9ffff4"},
}

const THEMES := [
	# chapter look: shaft / wall / ground tint, light colour, decor sprite prefix
	{"bg": "ffffff", "wall": "ffffff", "ground": "ffffff", "light": "ffcc8c", "decor": ""},                # 1 Copper Mine (the endless look)
	{"bg": "c8f0ff", "wall": "d6e8f2", "ground": "d0e4ee", "light": "9ffff0", "decor": "crystal"},         # 2 Crystal Vein
	{"bg": "a8e0d8", "wall": "a8ccc8", "ground": "9cc4c4", "light": "8fe0ff", "decor": "water"},           # 3 Flooded Tunnels
	{"bg": "8c8ca8", "wall": "8a8aa0", "ground": "84849a", "light": "6ff0e4", "decor": "obsidian"},        # 4 Obsidian Depths
	{"bg": "ffb8a0", "wall": "e8b0a0", "ground": "dca898", "light": "ffa060", "decor": "heart"},           # 5 Heart of the Mine
]

func fit_background(left: float, right: float) -> void:
	## Covers the visible world x range [left, right] (plus a margin) with the background; the texture stays
	## aligned to the same origin as on a phone, so nothing shifts when the window changes.
	var x0 := minf(-400.0, floorf(left - 80.0))
	var x1 := maxf(1120.0, ceilf(right + 80.0))
	bg.position.x = x0
	bg.region_rect.position.x = (x0 + 400.0) * 1.5
	bg.region_rect.size.x = (x1 - x0) * 1.5

static func wall_shade(k: int) -> Color:
	## the wall copies further from the field get darker (only seen on wide screens)
	if k == 0:
		return Color(1, 1, 1)
	if k == 1:
		return Color(0.62, 0.6, 0.6)
	var v := maxf(0.2, 0.42 - 0.035 * (k - 2))
	return Color(v, v * 0.97, v * 0.97)

func ball_tex(kind: int) -> Texture2D:
	var k := "normal"
	if kind == Sim.K_HEAVY:
		k = "heavy"
	elif kind == Sim.K_ELECTRIC:
		k = "electric"
	return tex["ballskin/%s_%s" % [ball_skin, k]]

func set_ball_skin(id: String, force := false) -> void:
	## A new ball finish shows from the next volley: during a volley it waits.
	if not BALL_LOOK.has(id):
		id = "classic"
	if not force and sim != null and sim.phase == Sim.PH_VOLLEY and ball_skin != "":
		pending_ball = id
		return
	pending_ball = ""
	ball_skin = id
	for k in ["normal", "heavy", "electric"]:
		var key := "ballskin/%s_%s" % [id, k]
		if not tex.has(key):
			tex[key] = load(ART + "balls/%s_%s.png" % [id, k])
	var look: Dictionary = BALL_LOOK[id]
	trail_len = float(look.len)
	trail_cols = {Sim.K_NORMAL: Color(look.trail[0]), Sim.K_HEAVY: Color(look.trail[1]), Sim.K_ELECTRIC: Color(look.trail[2]),
		Sim.K_FIRE: Color(1.0, 0.55, 0.18), Sim.K_PIERCE: Color(0.55, 0.85, 1.0)}
	glow_tint = Color(look.glow)

func apply_pending() -> void:
	if pending_ball != "":
		set_ball_skin(pending_ball, true)

# Endless biomes (v0.2): palette, wall decor and ambient particles change with depth; the first one keeps the
# classic mine colours. Thresholds come from config/balance.json "biomes".
const BIOMES := [
	{"id": "crystal", "bg": "ffffff", "wall": "ffffff", "ground": "ffffff", "light": "ffcc8c", "decor": "crystal", "amb": "sparkle", "acol": "9ffff0", "rock": "ffffff"},
	{"id": "frozen", "bg": "bcdcff", "wall": "cfe0f6", "ground": "d6e8fa", "light": "c8f4ff", "decor": "crystal", "amb": "snow", "acol": "ffffff", "rock": "d6e4fa"},
	{"id": "lava", "bg": "ffa486", "wall": "eaa28a", "ground": "dc9472", "light": "ff8040", "decor": "heart", "amb": "ember", "acol": "ffb050", "rock": "ffc6ae"},
	{"id": "toxic", "bg": "b0e8a4", "wall": "b0d6a6", "ground": "a2c896", "light": "9cff6a", "decor": "water", "amb": "bubble", "acol": "c0ff80", "rock": "d2eec2"},
	{"id": "void", "bg": "8a7ab0", "wall": "9288b0", "ground": "84789e", "light": "c08cff", "decor": "obsidian", "amb": "star", "acol": "e8d4ff", "rock": "cdbce8"},
]
var biome_i := -1

func set_biome(depth: int) -> bool:
	## Palette for this depth, blending into the next biome over the 6 m before it. Returns true when a new
	## biome has just been entered (for the banner).
	var bs: Array = Sim.balance().get("biomes", [])
	var bi := 0
	for i in bs.size():
		if depth >= int(bs[i].from):
			bi = i
	bi = mini(bi, BIOMES.size() - 1)
	var k := 0.0
	if bi + 1 < bs.size() and bi + 1 < BIOMES.size():
		var nt := int(bs[bi + 1].from)
		k = clampf(float(depth - (nt - 6)) / 6.0, 0.0, 1.0)
	var a: Dictionary = BIOMES[bi]
	var b: Dictionary = BIOMES[mini(bi + 1, BIOMES.size() - 1)]
	theme_id = -1
	bg.modulate = Color(a.bg).lerp(Color(b.bg), k)
	for w in walls:
		w.modulate = wall_shade(w.get_meta("k", 0)) * Color(a.wall).lerp(Color(b.wall), k)
	ground.modulate = Color(a.ground).lerp(Color(b.ground), k)
	spill.modulate = Color(Color(a.light).lerp(Color(b.light), k), 0.10)
	blocks_root.modulate = Color(a.rock).lerp(Color(b.rock), k)
	var entered := bi != biome_i
	if entered:
		var first := biome_i < 0
		biome_i = bi
		_decor(String(a.decor), 950 + bi)
		fx.set_ambient(String(a.amb), Color(a.acol))
		return not first
	return false

func set_theme(chapter: int) -> void:
	## Level chapters change the palette of the shaft, walls and ground and add their decor along the walls.
	chapter = clampi(chapter, 0, THEMES.size() - 1)
	if chapter == theme_id:
		return
	theme_id = chapter
	biome_i = -1
	blocks_root.modulate = Color.WHITE
	if fx:
		fx.set_ambient("", Color.WHITE)
	var th: Dictionary = THEMES[chapter]
	bg.modulate = Color(th.bg)
	for w in walls:
		var k: int = w.get_meta("k", 0)
		var base := wall_shade(k)
		w.modulate = base * Color(th.wall)
	ground.modulate = Color(th.ground)
	spill.modulate = Color(Color(th.light), 0.10)
	_decor(String(th.decor), 900 + chapter)

func _decor(prefix: String, seed_n: int) -> void:
	for c in decor_root.get_children():
		c.queue_free()
	if prefix == "":
		return
	# decor sprites scroll with the walls; positions are fixed per chapter
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	for i in 14:
		var side := i % 2
		var spr := Sprite2D.new()
		spr.texture = load(ART + "themes/%s_%d.png" % [prefix, rng.randi() % 3])
		spr.scale = Vector2(0.5, 0.5) * rng.randf_range(0.8, 1.15)
		spr.flip_h = side == 1
		var x := Sim.FIELD_X0 - 18.0 if side == 0 else Sim.FIELD_X1 + 18.0
		spr.position = Vector2(x, 160.0 + i * 190.0 + rng.randf_range(-50, 50))
		spr.set_meta("y0", spr.position.y)
		decor_root.add_child(spr)

func _build_static() -> void:
	# shaft: repeats in both directions, scrolls slower than the stones (parallax)
	bg = Sprite2D.new()
	bg.texture = tex["bg/shaft"]
	bg.centered = false
	bg.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	bg.region_enabled = true
	bg.scale = Vector2.ONE / 1.5
	# phone width by default; fit_background() widens it to the visible area on landscape tablets and unfolded
	# foldables (a fixed very wide quad doubled the frame time on software renderers)
	bg.position = Vector2(-400, -500)
	bg.region_rect = Rect2(0, 0, 1520 * 1.5, 2600 * 1.5)
	bg.z_index = -2           # behind the outer wall copies (z -1) seen on wide screens
	add_child(bg)
	# walls: two copies per side, the outer one darker, for wide screens
	for side in [0, 1]:
		for k in 10:
			var w := Sprite2D.new()
			w.texture = tex["walls/wall_left" if side == 0 else "walls/wall_right"]
			w.centered = false
			w.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			w.region_enabled = true
			w.scale = Vector2(0.5, 0.5)
			var ww := 110.0
			if side == 0:
				w.position = Vector2(Sim.FIELD_X0 + 2 - ww * (k + 1), -500)
			else:
				w.position = Vector2(Sim.FIELD_X1 - 2 + ww * k, -500)
			w.set_meta("phase", k * 337.0)
			w.set_meta("k", k)
			if k > 0:
				w.modulate = wall_shade(k)
				w.z_index = -1
			walls.append(w)
			add_child(w)
	var arch := Sprite2D.new()
	arch.texture = tex["cannon/arch"]
	arch.centered = false
	arch.position = Vector2(200, -40)
	arch.scale = Vector2(0.5, 0.5)
	add_child(arch)
	# warm light from the cannon spilling into the shaft
	spill = Sprite2D.new()
	spill.texture = tex["fx/glow_warm"]
	spill.position = Vector2(360, 230)
	spill.scale = Vector2(5.0, 2.6)
	spill.modulate = Color(1, 0.8, 0.55, 0.10)
	var addm := CanvasItemMaterial.new()
	addm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	spill.material = addm
	add_child(spill)
	# below the floor: the shaft darkens (behind the stones, never over them)
	# below the floor lies unbroken rock: a solid mass the balls bounce on, scrolling up with the stones
	ground = Sprite2D.new()
	ground.texture = tex["bg/bedrock"]
	ground.centered = false
	ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ground.region_enabled = true
	ground.scale = Vector2(0.5, 0.5)
	ground.position = Vector2(Sim.FIELD_X0, Sim.FLOOR_Y)
	ground.region_rect = Rect2(0, 0, (Sim.FIELD_X1 - Sim.FIELD_X0) * 2.0, 1600)
	add_child(ground)
	decor_root = Node2D.new()
	add_child(decor_root)
	under_node = Node2D.new()
	under_node.draw.connect(_draw_under)
	add_child(under_node)
	blocks_root = Node2D.new()
	add_child(blocks_root)
	over_node = Node2D.new()
	over_node.draw.connect(_draw_over)
	add_child(over_node)
	glow_node = Node2D.new()
	glow_node.material = addm
	glow_node.draw.connect(_draw_glow)
	add_child(glow_node)
	balls_node = Node2D.new()
	balls_node.draw.connect(_draw_balls)
	add_child(balls_node)
	# cannon on top of the field
	cannon_base = Sprite2D.new()
	cannon_base.centered = false
	cannon_base.scale = Vector2(0.5, 0.5)
	add_child(cannon_base)
	barrel = Sprite2D.new()
	barrel.centered = false
	barrel.scale = Vector2(0.5, 0.5)
	barrel_mat = ShaderMaterial.new()
	barrel_mat.shader = load("res://shaders/barrel.gdshader")
	barrel_mat.set_shader_parameter("normal_map", tex["cannon/barrel_normal"])
	barrel.material = barrel_mat
	add_child(barrel)
	collar = Sprite2D.new()
	collar.scale = Vector2(0.5, 0.5)
	collar.position = Sim.PIVOT
	add_child(collar)
	muzzle_glow = Sprite2D.new()
	muzzle_glow.texture = tex["fx/glow_warm"]
	muzzle_glow.material = addm
	muzzle_glow.scale = Vector2(0.9, 0.9)
	add_child(muzzle_glow)
	count_label = Label.new()
	count_label.label_settings = _ls(28)
	count_label.position = Vector2(400, 150)
	count_label.size = Vector2(120, 40)
	add_child(count_label)
	aim_node = Node2D.new()
	aim_node.draw.connect(_draw_aim)
	add_child(aim_node)
	fx = FX.new()
	fx.world = self
	add_child(fx)
	fx_add = fx.add_layer
	warn_font = load("res://assets/fonts/Rubik-ExtraBold.ttf")
	set_skin(G.selected("cannon"))
	set_ball_skin(G.selected("ball"), true)

func set_skin(id: String) -> void:
	if id == skin:
		return
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART + "cannon/meta.json"))
	if not meta.has(id):
		id = "classic"
	skin = id
	var m: Dictionary = meta[id]
	cannon_base.texture = load(ART + "cannon/base_%s.png" % id)
	cannon_base.offset = -Vector2(m.base_pivot[0], m.base_pivot[1])
	cannon_base.position = Sim.PIVOT
	barrel.texture = load(ART + "cannon/barrel_%s.png" % id)
	barrel.offset = -Vector2(m.barrel_pivot[0], m.barrel_pivot[1])
	collar.texture = load(ART + "cannon/collar_%s.png" % id)
	var glow_col := {"classic": Color(1, 0.84, 0.6), "ember": Color(1, 0.55, 0.25), "brass": Color(1, 0.93, 0.7), "crystal": Color(0.5, 1, 0.95),
		"bronze": Color(1, 0.72, 0.4), "crystal_engine": Color(0.45, 1, 0.92), "obsidian": Color(0.35, 1, 0.9)}
	muzzle_glow.modulate = glow_col[id]
	barrel_mat.set_shader_parameter("heat_color", glow_col[id])

func _ls(size: int) -> LabelSettings:
	if label_settings.has(size):
		return label_settings[size]
	var l := LabelSettings.new()
	l.font = load("res://assets/fonts/Fredoka-Bold.ttf")
	l.font_size = size
	l.font_color = Color("fff0c8")
	l.outline_size = maxi(4, size / 12)
	l.outline_color = Color(0.36, 0.15, 0.05, 0.85)
	l.shadow_size = maxi(4, size / 9)
	l.shadow_color = Color(0.16, 0.05, 0.0, 0.6)
	l.shadow_offset = Vector2(2, 4)
	label_settings[size] = l
	return l

# ---------------------------------------------------------------- stones

func block_target(b: Dictionary) -> Vector2:
	return sim.block_rect(b).get_center()

func sync_blocks(snap := false) -> void:
	var alive := {}
	for id in sim.blocks:
		var b: Dictionary = sim.blocks[id]
		alive[id] = true
		var n: Node2D = block_nodes.get(id)
		if n == null:
			n = _make_block(b)
			block_nodes[id] = n
			n.position = block_target(b)
		_update_block(n, b)
		var dn = n.get_node_or_null("deco")
		if dn:
			dn.queue_redraw()
		n.set_meta("target", block_target(b))
		n.set_meta("future_target", 1.0 if sim.is_future(b) else 0.0)
		n.set_meta("warn", sim.will_cross_next(b))
		if snap:
			n.position = block_target(b)
			n.set_meta("future", n.get_meta("future_target"))
	for id in block_nodes.keys():
		if not alive.has(id):
			block_nodes[id].queue_free()
			block_nodes.erase(id)

func clear_blocks() -> void:
	for id in block_nodes:
		block_nodes[id].queue_free()
	block_nodes.clear()

func _make_block(b: Dictionary) -> Node2D:
	var n := Node2D.new()
	var key := "%dx%d" % [b.w, b.h]
	var sx := 0.5
	if not tex.has("stone_%s_v0" % key):
		# bosses (3 x 2): the 2 x 2 rock stretched to three cells
		sx = 0.5 * float(b.w) / 2.0
		key = "2x2"
	var spr := Sprite2D.new()
	spr.texture = tex["stone_%s_v%d" % [key, b.v]]
	spr.scale = Vector2(sx, 0.5)
	n.add_child(spr)
	n.set_meta("tex_key", key)
	var cr := Sprite2D.new()
	cr.scale = Vector2(sx, 0.5)
	cr.name = "crack"
	n.add_child(cr)
	if b.vein and tex.has("vein_%s" % key):
		var vn := Sprite2D.new()
		vn.texture = tex["vein_%s" % key]
		vn.scale = Vector2(0.5, 0.5)
		n.add_child(vn)
	var lab := Label.new()
	lab.name = "num"
	var fs := 62
	if b.w == 2 and b.h == 2:
		fs = 112
	elif b.w == 2 or b.h == 2:
		fs = 78
	lab.label_settings = _ls(fs)
	n.set_meta("fs", fs)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lab.size = Vector2(b.w * Sim.CELL, fs * 1.4)
	lab.position = -lab.size * 0.5 + Vector2(0, -2)
	lab.pivot_offset = lab.size * 0.5
	var ty := int(b.get("t", 0))
	if ty == Sim.T_GOLD:
		spr.modulate = Color(1.25, 1.05, 0.55)
	elif ty == Sim.T_MYSTERY:
		spr.modulate = Color(0.85, 0.7, 1.15)
	elif ty == Sim.T_BOMB:
		spr.modulate = Color(0.62, 0.6, 0.62)
	elif ty == Sim.T_SHARD:
		spr.modulate = Color(0.75, 1.1, 1.25)
	elif ty == Sim.T_BOSS:
		spr.modulate = Color(0.9, 0.9, 0.95)
	var deco := BlockDeco.new()
	deco.name = "deco"
	deco.setup(self, b, sim.block_rect(b).size)
	deco.set_process(deco.alive or ty != Sim.T_NORMAL)
	n.add_child(deco)
	n.add_child(lab)
	blocks_root.add_child(n)
	n.set_meta("hp", -1)
	n.set_meta("pulse", 0.0)
	n.set_meta("future", 1.0 if sim.is_future(b) else 0.0)
	n.set_meta("future_target", n.get_meta("future"))
	n.set_meta("warn", false)
	n.set_meta("size", sim.block_rect(b).size)
	n.set_meta("cells", Vector2i(b.w, b.h))
	n.set_meta("fs_now", fs)
	return n

func _update_block(n: Node2D, b: Dictionary) -> void:
	if int(n.get_meta("hp")) == int(b.hp):
		return
	var first := int(n.get_meta("hp")) <= 0      # also: rock that has just entered the field (no hit flash)
	n.set_meta("hp", b.hp)
	var lab: Label = n.get_node("num")
	lab.text = str(b.hp) if b.hp > 0 else ""
	var stage := Sim.damage_stage(b.hp, b.mhp)
	var cr: Sprite2D = n.get_node("crack")
	cr.texture = null if stage == 0 else tex.get("crack_%s_s%d" % [String(n.get_meta("tex_key", "%dx%d" % [b.w, b.h])), stage])
	if not first:
		n.set_meta("pulse", 1.0)

func hit_block(id: int) -> void:
	var n: Node2D = block_nodes.get(id)
	if n:
		n.set_meta("pulse", 1.0)
		var d = n.get_node_or_null("deco")
		if d:
			d.on_hit()
			d.queue_redraw()

func is_alive(id: int) -> bool:
	## A stone with a face (living stones release a creature when they break).
	var n: Node2D = block_nodes.get(id)
	if n == null:
		return false
	var d = n.get_node_or_null("deco")
	return d != null and d.alive

func notify_break(p: Vector2) -> void:
	for id in block_nodes:
		var n: Node2D = block_nodes[id]
		if n.position.distance_to(p) < 150.0:
			var d = n.get_node_or_null("deco")
			if d and d.alive:
				d.on_neighbour_break()

func nearest_ball(p: Vector2) -> Vector2:
	var best := Vector2.INF
	var bd := INF
	for q in ball_pts:
		var dd := p.distance_squared_to(q)
		if dd < bd:
			bd = dd
			best = q
	return best

func _process_blocks(dt: float) -> void:
	var k := 1.0 - exp(-dt * 11.0)
	for id in block_nodes:
		var n: Node2D = block_nodes[id]
		var tg: Vector2 = n.get_meta("target")
		n.position += (tg - n.position) * k
		var p: float = n.get_meta("pulse")
		if p > 0.0:
			p = maxf(0.0, p - dt * 6.0)
			n.set_meta("pulse", p)
		# future rock (still under the floor) is dimmed as a whole stone; it lights up when it becomes active
		var f: float = n.get_meta("future")
		f = move_toward(f, float(n.get_meta("future_target")), dt * 4.0)
		n.set_meta("future", f)
		var dim := 1.0 - 0.58 * f
		var sc := 1.0 - 0.035 * sin(p * PI)
		n.scale = Vector2(sc, sc)
		n.modulate = Color((1.0 + 0.35 * p) * dim, (1.0 + 0.3 * p) * dim, (1.0 + 0.25 * p) * (dim + 0.04 * f))
		_place_label(n, p, f)

func _place_label(n: Node2D, p: float, f: float) -> void:
	## The number stays whole and readable: on an active stone that reaches below the floor it sits in the
	## part above the floor and shrinks to fit there; long numbers shrink to the stone's width.
	var lab: Label = n.get_node("num")
	var sz: Vector2 = n.get_meta("size")
	var top := n.position.y - sz.y * 0.5
	var bottom := top + sz.y
	var vis_bottom := bottom
	if f < 0.5:
		vis_bottom = minf(bottom, Sim.FLOOR_Y)
	var vis_h := maxf(30.0, vis_bottom - top)
	var cy := (top + vis_bottom) * 0.5 - n.position.y
	var digits := maxi(1, lab.text.length())
	var base_fs: int = n.get_meta("fs")
	var fs := mini(base_fs, int((sz.x - 18.0) / (0.62 * digits)))
	fs = mini(fs, int(vis_h * 0.82))
	fs = maxi(20, fs - fs % 4)
	if int(n.get_meta("fs_now")) != fs:
		n.set_meta("fs_now", fs)
		lab.label_settings = _ls(fs)
	lab.position = Vector2(-lab.size.x * 0.5, cy - lab.size.y * 0.5 - 2.0)
	var ls := 1.0 + 0.16 * sin(p * PI)
	lab.scale = Vector2(ls, ls)
	lab.modulate.a = clampf(1.0 - 2.0 * f, 0.0, 1.0)     # rock below the floor shows no number

# ---------------------------------------------------------------- per frame

func _process(dt: float) -> void:
	t += dt
	if sim == null:
		return
	ball_pts.clear()
	if sim.phase == Sim.PH_VOLLEY:
		for b in sim.v_balls:
			if b.st == 1 and ball_pts.size() < 64:
				ball_pts.append(ball_pos(b))
	_process_blocks(dt)
	scroll += (scroll_target - scroll) * (1.0 - exp(-dt * 11.0))      # same easing as the stones
	bg.region_rect.position.y = scroll * 0.35 * 1.5
	ground.region_rect.position.y = fposmod(scroll * 2.0, 1024.0)
	under_node.queue_redraw()
	for w in walls:
		w.region_rect = Rect2(0, scroll * 2.0 + float(w.get_meta("phase")), 220, 3600)
	for d in decor_root.get_children():
		# the wall texture scrolls at the stones' speed; decor follows it and wraps around
		d.position.y = fposmod(float(d.get_meta("y0")) - scroll, 2660.0) - 300.0
	# cannon
	recoil = maxf(0.0, recoil - dt * 9.0)
	heat = maxf(0.0, heat - dt * 3.5)
	var dir := Vector2(cos(aim_angle), sin(aim_angle))
	barrel.rotation = aim_angle
	barrel.position = Sim.PIVOT - dir * (7.0 * recoil)
	barrel_mat.set_shader_parameter("rot", aim_angle)
	barrel_mat.set_shader_parameter("heat", heat)
	muzzle_glow.position = Sim.muzzle(aim_angle) - dir * (7.0 * recoil)
	muzzle_glow.modulate.a = 0.25 + 0.75 * heat
	muzzle_glow.scale = Vector2.ONE * (0.6 + 0.6 * heat)
	# shake
	shake = maxf(0.0, shake - dt * 3.2)
	var amp := shake * shake * 10.0 * G.shake_scale()
	shake_off = Vector2(sin(t * 71.0), cos(t * 57.0)) * amp
	position = get_meta("base_pos", Vector2.ZERO) + shake_off * scale.x
	aim_alpha = move_toward(aim_alpha, 1.0 if aim_visible else 0.0, dt * 8.0)
	danger_t += dt
	balls_node.queue_redraw()
	glow_node.queue_redraw()
	aim_node.queue_redraw()
	over_node.queue_redraw()

func add_shake(a: float) -> void:
	shake = minf(1.0, shake + a)

func fire_flash() -> void:
	recoil = 1.0
	heat = 1.0

func set_count(n: int) -> void:
	count_label.text = "×%d" % n if n > 0 else ""
	var m := Sim.muzzle(aim_angle)
	count_label.position = Vector2(clampf(m.x + 18, 60, 600), clampf(m.y - 6, 120, 210))

# ---------------------------------------------------------------- drawing

func ball_pos(b: Sim.Ball) -> Vector2:
	var cur := Vector2(b.x, b.y)
	var pv: Vector2 = prev_pos.get(b.idx, cur)
	return pv.lerp(cur, interp)

func remember_positions() -> void:
	prev_pos.clear()
	if sim.phase != Sim.PH_VOLLEY:
		return
	for b in sim.v_balls:
		if b.st == 1:
			prev_pos[b.idx] = Vector2(b.x, b.y)

func _draw_balls() -> void:
	if sim == null or sim.phase != Sim.PH_VOLLEY:
		trails.clear()
		return
	var half := BALL_SIZE * 0.5
	# adaptive quality: with many balls in the air the trails get shorter and split balls have none
	var many := ball_pts.size() > 40
	var max_seg := 6 if many else 12
	for b in sim.v_balls:
		if b.st != 1:
			trails.erase(b.idx)
			continue
		var p := ball_pos(b)
		if many and (b.f & Sim.F_CHILD):
			continue
		var tr: Array = trails.get(b.idx, [])
		if tr.is_empty() or tr[0].distance_to(p) > 1.0:
			tr.push_front(p)
			while tr.size() > max_seg:
				tr.pop_back()
		trails[b.idx] = tr
		var col: Color = trail_cols.get(b.k, Color(1.0, 0.94, 0.8))
		# trail: a ribbon that narrows and fades evenly behind the ball (no steps at any frame rate)
		var left := trail_len
		var d0 := 0.0
		for i in range(tr.size() - 1):
			var p0: Vector2 = tr[i]
			var p1: Vector2 = tr[i + 1]
			var L := p0.distance_to(p1)
			if L <= 0.5:
				continue
			if L > left:
				p1 = p0.lerp(p1, left / L)
				L = left
			var f0 := 1.0 - d0 / trail_len
			var f1 := maxf(0.0, 1.0 - (d0 + L) / trail_len)
			var n := (p1 - p0).orthogonal() / L
			var w0 := 1.0 + 6.0 * f0
			var w1 := 1.0 + 6.0 * f1
			var c0 := Color(col.r, col.g, col.b, 0.5 * f0 * f0)
			var c1 := Color(col.r, col.g, col.b, 0.5 * f1 * f1)
			balls_node.draw_primitive(PackedVector2Array([p0 + n * w0, p1 + n * w1, p1 - n * w1, p0 - n * w0]),
				PackedColorArray([c0, c1, c1, c0]), PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]))
			d0 += L
			left -= L
			if left <= 0.5:
				break
	for b in sim.v_balls:
		if b.st != 1:
			continue
		var p := ball_pos(b)
		var mod := Color.WHITE
		if b.k == Sim.K_FIRE:
			mod = Color(1.0, 0.62, 0.36)
		elif b.k == Sim.K_PIERCE:
			mod = Color(0.68, 0.88, 1.0)
		var hs := half * (0.82 if (b.f & Sim.F_CHILD) else 1.0)
		balls_node.draw_texture_rect(ball_tex(b.k), Rect2(p - Vector2(hs, hs), Vector2(hs, hs) * 2.0), false, mod)

func _draw_glow() -> void:
	if sim == null or sim.phase != Sim.PH_VOLLEY:
		return
	for b in sim.v_balls:
		if b.st != 1:
			continue
		var p := ball_pos(b)
		var key := "fx/glow_teal" if b.k == Sim.K_ELECTRIC else "fx/glow_warm"
		var s := 70.0
		var gc := Color(1, 1, 1, 0.8) if b.k != Sim.K_NORMAL else Color(glow_tint, 0.8)
		glow_node.draw_texture_rect(tex[key], Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false, gc)

func _draw_aim() -> void:
	if aim_alpha <= 0.01 or aim_pts.size() < 2:
		return
	var a := aim_alpha
	var col := Color(1.0, 0.95, 0.8, 0.9 * a)
	# dotted line to the first contact, shorter fainter dots after the rebound
	for seg in range(aim_pts.size() - 1):
		var p0 := aim_pts[seg]
		var p1 := aim_pts[seg + 1]
		var L := p0.distance_to(p1)
		var step := 22.0
		var n := int(L / step)
		var phase := fmod(t * 60.0, step)
		for i in n + 1:
			var d := minf(L, i * step + (phase if seg == 0 else 0.0))
			var q := p0.lerp(p1, d / maxf(L, 0.001))
			var r := 4.6 if seg == 0 else 3.6
			var aa := col.a * (1.0 if seg == 0 else 0.75 * (1.0 - d / maxf(L, 1.0)))
			aim_node.draw_circle(q, r + 1.6, Color(0.1, 0.04, 0.0, aa * 0.45))
			aim_node.draw_circle(q, r, Color(col.r, col.g, col.b, aa))
	# ghost ball at the first contact
	var hp := aim_pts[1]
	aim_node.draw_arc(hp, Sim.BALL_R, 0, TAU, 28, Color(1, 0.95, 0.8, 0.95 * a), 3.0, true)
	aim_node.draw_arc(hp, Sim.BALL_R + 3, 0, TAU, 28, Color(0.1, 0.04, 0.0, 0.4 * a), 2.0, true)

func _draw_under() -> void:
	# The ground below the floor is one solid mass (the bedrock sprite); rock that will rise next shows in it
	# as dim embedded stones. Further down everything fades into darkness.
	for i in 6:
		under_node.draw_rect(Rect2(Sim.FIELD_X0, Sim.FLOOR_Y + 90.0 + i * 70.0, Sim.FIELD_X1 - Sim.FIELD_X0, 900.0), Color(0.008, 0.04, 0.045, 0.14))
	# the surface of the ground: this is what the balls bounce on
	under_node.draw_texture_rect(tex["bg/crust"], Rect2(Sim.FIELD_X0, Sim.FLOOR_Y - 5.0, Sim.FIELD_X1 - Sim.FIELD_X0, 22.0), false)

func _draw_over() -> void:
	# the red line under the cannon: a stone whose collider crosses it after a shift ends the run
	var reduced: bool = G.settings.get("reduced_fx", false)
	var y := Sim.DANGER_Y
	var pulse := 0.5 + 0.5 * sin(danger_t * 7.0)
	if reduced:
		pulse = 0.6
	var col := Color(0.95, 0.36, 0.24, 0.55)
	if danger == 1:
		col = Color(1.0, 0.33, 0.22, 0.7)
	elif danger == 2:
		col = Color(1.0, 0.22, 0.16, 0.7 + 0.3 * pulse)
	var x := Sim.FIELD_X0 + 4
	over_node.draw_rect(Rect2(Sim.FIELD_X0, y - 5, Sim.FIELD_X1 - Sim.FIELD_X0, 10), Color(col.r, col.g, col.b, col.a * 0.2))
	while x < Sim.FIELD_X1 - 4:
		var x2 := minf(x + 18.0, Sim.FIELD_X1 - 4)
		over_node.draw_line(Vector2(x, y), Vector2(x2, y), col, 3.0, true)
		x += 30.0
	for sx in [Sim.FIELD_X0 + 10, Sim.FIELD_X1 - 10]:
		var dirx := 1.0 if sx < 360 else -1.0
		over_node.draw_colored_polygon(PackedVector2Array([Vector2(sx, y - 9), Vector2(sx + dirx * 14, y), Vector2(sx, y + 9)]), col)
	# stones that the next shift pushes over the line
	for id in block_nodes:
		var n: Node2D = block_nodes[id]
		if not n.get_meta("warn"):
			continue
		var sz: Vector2 = n.get_meta("size")
		var r := Rect2(n.position - sz * 0.5, sz).grow(3.0)
		var a := 0.95 if reduced else 0.55 + 0.45 * pulse
		var w := 5.0 if reduced else 4.0 + 3.0 * pulse
		over_node.draw_rect(r.grow(w * 0.5 + 2.0), Color(0.25, 0.02, 0.0, 0.45 * a), false, 3.0)
		over_node.draw_rect(r, Color(1.0, 0.25, 0.16, a), false, w)
		# warning sign at the top right corner of the stone
		var c := Vector2(r.end.x - 4.0, r.position.y + 4.0)
		var tri := PackedVector2Array([c + Vector2(0, -19), c + Vector2(18, 13), c + Vector2(-18, 13)])
		over_node.draw_colored_polygon(tri, Color(0.2, 0.03, 0.0, 0.9))
		var tri2 := PackedVector2Array([c + Vector2(0, -14), c + Vector2(13, 10), c + Vector2(-13, 10)])
		over_node.draw_colored_polygon(tri2, Color(1.0, 0.82, 0.25) if reduced else Color(1.0, 0.82, 0.25).lerp(Color(1, 0.35, 0.2), pulse * 0.5))
		over_node.draw_string(warn_font, c + Vector2(-4.5, 8.0), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.25, 0.05, 0.0))
