extends RefCounted
## Texts of the v0.2 cards for the choice screen and the HUD: name, level line and a description with the real
## numbers of the next level (from config/balance.json).

static func info(id: String, s: Sim) -> Dictionary:
	var bal := Sim.balance()
	if id.begins_with("evo:"):
		var e := id.substr(4)
		return {"name": G.t("evo_" + e), "level": G.t("evolution"), "desc": G.t("evo_%s_d" % e), "rarity": "legendary"}
	var c: Dictionary = bal.cards.get(id, {})
	var lv := s.level_of(id)
	var nx := lv + 1
	var i := clampi(nx - 1, 0, 9)
	var val = func(key: String):
		var arr: Array = c.get(key, [0])
		return arr[clampi(i, 0, arr.size() - 1)]
	var d := ""
	match id:
		"multiball":
			var n := int(val.call("balls"))
			d = G.t("card_multiball_d", {"n": n, "a": s.balls, "b": mini(int(bal.caps.max_balls), s.balls + n)})
		"fire":
			d = G.t("card_fire_d", {"n": val.call("every"), "d": val.call("dmg"), "t": val.call("turns")})
		"magnet":
			d = G.t("card_magnet_d", {"n": val.call("every_breaks")})
		"ricochet":
			d = G.t("card_ricochet_d", {"n": val.call("cap")})
		"split":
			d = G.t("card_split_d", {"n": val.call("on_hit"), "c": val.call("children")})
		"piercing":
			d = G.t("card_piercing_d", {"n": val.call("every"), "d": val.call("depth")})
		"critical":
			d = G.t("card_critical_d", {"n": val.call("every"), "m": val.call("mult")})
		"frost":
			d = G.t("card_frost_d", {"n": val.call("every_volleys")})
		"bomb":
			d = G.t("card_bomb_d", {"n": val.call("on_hit"), "d": val.call("dmg")})
		"lightning":
			d = G.t("card_lightning_d", {"t": val.call("targets"), "d": val.call("dmg")})
	var level := G.t("card_new") if lv == 0 else G.t("card_level", {"a": lv, "b": nx})
	return {"name": G.t("card_" + id), "level": level, "desc": d, "rarity": Sim.card_rarity(id)}

static func owned(s: Sim) -> Array:
	## [[id, level], ...] of the cards and evolutions of this run, in catalogue order.
	var out: Array = []
	for id in Sim.CARD_IDS:
		if s.level_of(id) > 0:
			out.append([id, s.level_of(id)])
	for e in s.evo:
		out.append(["evo:" + String(e), 0])
	return out
