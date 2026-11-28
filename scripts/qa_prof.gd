extends RefCounted
## Diagnostics (--qa=prof): draw calls of a dense deep v0.2 field with parts of the view switched off.
func run(qa) -> void:
	var main = qa.main
	G.meta.tutorial = 6
	main.start_new_run(4040)
	var s: Sim = main.sim
	s.depth = 120
	s.top = 120
	s._ensure_rows()
	for id in s.blocks.keys():
		if int(s.blocks[id].r) < s.top + 1:
			s._remove_block(s.blocks[id])
	# a dense deep field: every free cell of rows 3..9 gets a strong stone (some special), so balls bounce long
	var types := [0, 0, 0, Sim.T_BOMB, Sim.T_ICE, Sim.T_CHAIN, Sim.T_REGEN, 0, 0, Sim.T_MYSTERY]
	var k := 0
	for vr in range(3, 10):
		for c in Sim.COLS:
			if not s.grid.has((s.top + vr) * Sim.COLS + c):
				s._add_block({"c": c, "r": s.top + vr, "w": 1, "h": 1, "hp": 60, "g": 1, "v": k % 4, "vein": false, "t": types[k % types.size()]})
				k += 1
	s.balls = 48
	s.ups = {"split": 3, "bomb": 3, "lightning": 3, "fire": 3, "piercing": 3, "critical": 3, "ricochet": 3, "magnet": 3, "frost": 3, "multiball": 5}
	s.evo = Sim.EVO_IDS.duplicate()
	main.world.clear_blocks()
	main.world.sync_blocks(true)
	await qa.frames(5)
	main._fire(0.5)
	main.speed_override = 1
	for phase in ["all", "no_deco", "no_fx", "no_labels", "no_balls"]:
		for id in main.world.block_nodes:
			var bn: Node2D = main.world.block_nodes[id]
			var dn = bn.get_node_or_null("deco")
			if dn: dn.visible = phase != "no_deco"
			var ln = bn.get_node_or_null("num")
			if ln: ln.visible = phase != "no_labels"
		main.world.fx.visible = phase != "no_fx"
		main.world.balls_node.visible = phase != "no_balls"
		var mx := 0
		var sum := 0
		for k in 40:
			await qa.get_tree().process_frame
			var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			mx = maxi(mx, dc)
			sum += dc
		qa.log_line("DRAWCALLS %s: avg %d max %d (blocks %d, live balls %d)" % [phase, sum / 40, mx, s.blocks.size(), s.flying_count()])
	main.speed_override = 0
	G.reset_defaults()
