extends SceneTree
## Confronto fra la tattica nuova dei gadget (gsmart) e la vecchia: stesse navette, posti
## alterni. godot --headless --path . -s res://tests/gadget_duel.gd   (RACES=n)
func _init() -> void:
	var races := int(OS.get_environment("RACES")) if OS.get_environment("RACES") != "" else 40
	var tv := OS.get_environment("TUNE")
	if tv != "":
		for kv in tv.split(","):
			SledGame.ai_tune[kv.split("=")[0]] = float(kv.split("=")[1])
	var files := ["nutcracker", "riddler", "treemendous"]
	var pos := {true: 0.0, false: 0.0}
	var cnt := {true: 0, false: 0}
	var wins := {true: 0, false: 0}
	var wr := {true: 0, false: 0}
	var used := {true: {}, false: {}}
	var run := 0
	for i in races:
		var c := Course.new()
		if not c.load_file("res://data/courses/%s.json" % files[i % files.size()]):
			continue
		var g := SledGame.new()
		var ships := {}
		for k in 4:
			ships[k] = ShipBuild.PRESETS[(i / 2 + k / 2) % ShipBuild.PRESETS.size()]
		g.setup(c, [true, true, true, true], 5000 + i, ships)
		for k in g.players.size():
			g.players[k].gsmart = ((k + i) % 2 == 0)
		for p in g.players:
			var fs := g.free_slots()
			g.take_slot(p, fs[g.rng.randi() % fs.size()])
		g.deal_all()
		var guard := 0
		while not g.over and guard < 300:
			guard += 1
			g.energy_round_start()
			for p in g.race_order():
				var a := g.ai_alloc(p)
				g.apply_alloc(p, a)
				for k in p.al:
					if SledGame.GADGETS.has(k):
						used[p.gsmart][k] = used[p.gsmart].get(k, 0) + 1
			g.apply_hooks()
			for p in g.race_order():
				if not g.racing(p):
					continue
				if p.hand.is_empty():
					g.add_dent(p, 1)
					if p.wrecked: continue
					g.draw_up(p)
				var ch := g.ai_choose(p)
				if ch.is_empty():
					continue
				g.commit_play(p, ch["pend"])
				for t in ch["o"]["path"]:
					p.cell = t
				g.after_move(p, ch["o"])
			g.apply_round_blasts()
			g.check_round_end()
		if not g.over:
			continue
		run += 1
		for r in g.results.size():
			var p = g.results[r]["p"]
			pos[p.gsmart] += r + 1
			cnt[p.gsmart] += 1
			if g.results[r]["st"] == "distrutta": wr[p.gsmart] += 1
		wins[g.results[0]["p"].gsmart] += 1
	print("DUELLO GADGET su %d gare: nuova posizione media %.2f, vittorie %d, distrutte %d | vecchia %.2f, vittorie %d, distrutte %d" % [run,
		pos[true] / max(cnt[true], 1), wins[true], wr[true], pos[false] / max(cnt[false], 1), wins[false], wr[false]])
	if OS.get_environment("Q") == "1":
		quit()
		return
	print("nuova: ", used[true])
	print("vecchia: ", used[false])
	quit()
