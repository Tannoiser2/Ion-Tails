extends SceneTree
## Gara in pista col motore a dadi, senza grafica: gare complete con le stesse chiamate di main.gd
## (DiceRace.roll, cpu_program / human_commit, cpu_move, apply_drive, moved). Il posto 0 fa la
## «persona»: costruisce il piano un dado alla volta con plan_add, come la console, scegliendo a
## caso fra le mosse ammesse (e provando anche quelle non ammesse). Controlla che la contabilità
## dei dadi resti in pari per tutti, che guida della gara e guida dei dadi coincidano e che ogni
## gara arrivi in fondo.
##   godot --headless --path . -s res://tests/dde_race_logic.gd -- [gare, predefinito 30]
const TRACKS = ["nutcracker", "bruce", "riddler", "hobbit", "fanmade"]
var fails := 0
var checks := 0

func ok(c: bool, what: String) -> void:
	checks += 1
	if not c:
		fails += 1
		if fails < 20:
			print("  FALLITO: ", what)

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var ng := int(a[0]) if a.size() > 0 else 30
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var finished := 0
	var human_fin := 0
	var human_wreck := 0
	var rounds := 0
	var human_gadgets := {}
	var rejected := 0
	for gi in ng:
		var c := Course.new()
		ok(c.load_file("res://data/courses/%s.json" % TRACKS[gi % TRACKS.size()]), "pista caricata")
		var g := SledGame.new()
		var cfgs := []
		var ships := {}
		for seat in 5:
			var pr := DiceCatalog.clean(DiceCatalog.PRESETS[(seat + gi) % DiceCatalog.PRESETS.size()])
			cfgs.append(pr)
			ships[str(seat)] = {"name": pr["name"], "hull": pr["hull"], "eng": pr["eng"], "mt": pr["mt"], "bat": pr["bat"], "g": pr["g"]}
		g.setup(c, [false, true, true, true, true], 1000 + gi, ships)
		var race := DiceRace.new()
		for p in g.players:
			g.take_slot(p, (p.id + gi) % 5)
			race.add_player(p, cfgs[p.seat], 77 * gi + p.id + 1)
		g.deal_all()
		for p in g.players:
			p.hand = []
			p.deck = []
		while not g.over:
			g.energy_round_start()
			for p in g.race_order():
				if not g.racing(p):
					continue
				var ev := race.roll(g, p)
				ok(ev["ok"], "lancio")
				var e := race.engine(p)
				if p.ai:
					race.cpu_program(g, p)
				else:
					# la «persona»: tentativi a caso, come tocchi sulla console
					var pl := DiceEngine.empty_plan()
					var dests := [{"t": "drv", "s": "L"}, {"t": "drv", "s": "R"}, {"t": "drv", "s": "B"}, {"t": "sto"}]
					for k in e.cfg()["g"]:
						dests.append({"t": "gad", "k": k})
						dests.append({"t": "gad", "k": k})
					for step in 14:
						var free: Array = e.preview(pl)["free"]
						if free.is_empty():
							break
						var r := e.plan_add(pl, free[rng.randi() % free.size()], dests[rng.randi() % dests.size()])
						if r["ok"]:
							pl = r["plan"]
						else:
							rejected += 1
					var snt := -1
					for q in g.race_order():
						if q != p and g.racing(q):
							snt = q.id
							break
					if (pl["gad"] as Dictionary).has("sn") and snt < 0:
						pl = DiceEngine.empty_plan()
					var h := e.state_hash()
					ok(not race.human_commit(g, p, {"drv": {"L": 99}, "gad": {}, "sto": [], "tgt": {}}, snt)["ok"] and e.state_hash() == h, "piano guasto rifiutato senza effetti")
					var res := race.human_commit(g, p, pl, snt)
					ok(res["ok"], "conferma della persona: %s" % str(res["errors"]))
					for k in res["alloc"]:
						if k != "snt":
							human_gadgets[k] = int(human_gadgets.get(k, 0)) + 1
							ok(g.level(p.al, k) == int(res["alloc"][k]), "livello di %s arrivato alla gara" % k)
				ok(e.check() == "", "contabilità di %s: %s" % [p.name, e.check()])
				ok(e.st["phase"] == "idle", "turno dei dadi chiuso")
			g.apply_hooks()
			for p in g.race_order():
				if not g.racing(p):
					continue
				var mv := race.cpu_move(g, p)
				if mv.is_empty():
					continue
				race.apply_drive(g, p)
				ok(race.engine(p).mat() == {"L": p.L, "R": p.R, "B": p.B}, "guida della gara = guida dei dadi")
				for t in mv["o"]["path"]:
					p.cell = t
				g.after_move(p, mv["o"])
				race.moved(g, p, mv["o"])
			g.apply_round_blasts()
			g.check_round_end()
			if g.round_n > 120:
				break
		ok(g.over, "gara %d finita (giro %d)" % [gi, g.round_n])
		rounds += g.round_n
		for r in g.results:
			if r.p.finish_round > 0:
				finished += 1
				if not r.p.ai:
					human_fin += 1
			elif not r.p.ai and r.p.wrecked:
				human_wreck += 1
	print("  %d gare, %.1f giri in media, arrivi %d su %d; la «persona» a caso: %d arrivi, %d distrutta; mosse rifiutate %d" % [ng, float(rounds) / ng, finished, ng * 5, human_fin, human_wreck, rejected])
	print("  gadget attivati dalla «persona»: ", human_gadgets)
	print("DDE gara: %d controlli, %d falliti" % [checks, fails])
	print("STTEST dde_race_logic %s" % ("OK" if fails == 0 else "FALLITO"))
	quit(1 if fails > 0 else 0)
