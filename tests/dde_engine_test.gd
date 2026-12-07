extends SceneTree
## Dynamic Dice Engine: test unitari e a proprietà del motore puro (senza grafica).
##   godot --headless --path . -s res://tests/dde_engine_test.gd -- [sequenze casuali, predefinito 10000]
var fails := 0
var checks := 0

func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("  FALLITO: ", what)

func eq(a, b, what: String) -> void:
	ok(a == b, "%s (atteso %s, trovato %s)" % [what, str(b), str(a)])

## Motore con dadi pilotati: i lanci escono dall'elenco, in ordine.
func rig(cfg: Dictionary, vals: Array, rules := "V2") -> DiceEngine:
	var e := DiceEngine.new(cfg, 7, rules)
	e.roller = func(): return vals.pop_front() if not vals.is_empty() else 1
	return e

func cfg(hull := 1, eng := 1, mt := 0, bat := 1, g := DiceCatalog.ORDER) -> Dictionary:
	return {"hull": hull, "eng": eng, "mt": mt, "bat": bat, "g": g}

## Primo dado libero del lancio con quel valore.
func pick(e: DiceEngine, plan: Dictionary, v: int) -> int:
	for id in e.preview(plan)["free"]:
		if int(e.die(id)["v"]) == v:
			return id
	return -1

func add(e: DiceEngine, plan: Dictionary, v: int, dest: Dictionary) -> Dictionary:
	var r := e.plan_add(plan, pick(e, plan, v), dest)
	return r

func must(e: DiceEngine, plan: Dictionary, v: int, dest: Dictionary) -> Dictionary:
	var r := add(e, plan, v, dest)
	ok(r["ok"], "assegnazione %d -> %s: %s" % [v, str(dest), r["error"]])
	return r["plan"]

func turn(e: DiceEngine, plan: Dictionary) -> Dictionary:
	var r := e.commit(plan)
	ok(r["ok"], "conferma: %s" % str(r.get("errors", [])))
	eq(e.check(), "", "contabilità dopo la conferma")
	e.end_turn()
	eq(e.check(), "", "contabilità a fine turno")
	return r

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var nseq := int(a[0]) if a.size() > 0 else 10000
	t_start()
	t_drive()
	t_motors()
	t_gates()
	t_cooldown()
	t_store_damage()
	t_ionic_v3()
	t_atomic_serial()
	t_random(nseq)
	print("DDE motore: %d controlli, %d falliti" % [checks, fails])
	print("STTEST dde_engine %s" % ("OK" if fails == 0 else "FALLITO"))
	quit(1 if fails > 0 else 0)

func t_start() -> void:
	print("- stato iniziale e lancio")
	for bat in 3:
		var e := DiceEngine.new(cfg(1, 1, 0, bat), 1)
		eq(e.mat(), {"L": 3, "R": 3, "B": 3}, "guida iniziale 3/3/3")
		eq(e.st["dice"].size(), [8, 9, 11][bat], "dadi = capacità")
		eq(e.check(), "", "contabilità iniziale")
		var ev := e.begin_turn()
		eq(ev["n"], mini(5, [8, 9, 11][bat] - 3), "primo lancio: min(generazione, capacità - 3)")
		eq(e.check(), "", "contabilità dopo il lancio")
	var e2 := DiceEngine.new(cfg(1, 0), 1)
	eq(e2.begin_turn()["n"], 4, "telaio economico: 4 dadi")
	var e3 := DiceEngine.new(cfg(1, 2, 3, 2), 1)
	eq(e3.begin_turn()["n"], 7, "turbo + potente, batteria grande: 7 dadi")
	var e4 := DiceEngine.new(cfg(1, 2, 3, 0), 1)
	eq(e4.begin_turn()["n"], 5, "turbo + potente, batteria piccola: limite di capacità 5")
	ok(not e4.begin_turn()["ok"], "non si lancia due volte nello stesso turno")

func t_drive() -> void:
	print("- guida")
	var e := rig(cfg(), [4, 4, 5, 2, 1])
	e.begin_turn()
	var p := DiceEngine.empty_plan()
	p = must(e, p, 4, {"t": "drv", "s": "L"})
	var r := add(e, p, 5, {"t": "drv", "s": "R"})
	ok(not r["ok"], "valori diversi su due slot rifiutati (motori normali)")
	p = must(e, p, 4, {"t": "drv", "s": "R"})
	eq(e.preview(p)["base"], 5, "anteprima 4/4/3: base 5")
	eq(e.mat(), {"L": 3, "R": 3, "B": 3}, "l'anteprima non tocca lo stato")
	turn(e, p)
	eq(e.mat(), {"L": 4, "R": 4, "B": 3}, "guida 4/4/3 dopo la conferma")
	# 4/5/2 in due turni: base 7, deriva +1 (a destra)
	e = rig(cfg(), [4, 1, 1, 1, 1, 5, 1, 1, 1, 1, 2, 1, 1, 1, 1])
	e.begin_turn(); turn(e, must(e, DiceEngine.empty_plan(), 4, {"t": "drv", "s": "L"}))
	e.begin_turn(); turn(e, must(e, DiceEngine.empty_plan(), 5, {"t": "drv", "s": "R"}))
	e.begin_turn()
	var p3 := must(e, DiceEngine.empty_plan(), 2, {"t": "drv", "s": "B"})
	var pv := e.preview(p3)
	eq([pv["L"], pv["R"], pv["B"], pv["base"], pv["drift"]], [4, 5, 2, 7, 1], "4/5/2: base 7, deriva +1")
	turn(e, p3)
	eq(e.mat(), {"L": 4, "R": 5, "B": 2}, "guida persistente 4/5/2")
	e.begin_turn(); turn(e, DiceEngine.empty_plan())
	eq(e.mat(), {"L": 4, "R": 5, "B": 2}, "passare il turno lascia la guida")
	# il 6 vale 5 sulla guida e si abbina a un 5
	e = rig(cfg(), [6, 5, 6, 1, 1])
	e.begin_turn()
	p = must(e, DiceEngine.empty_plan(), 6, {"t": "drv", "s": "L"})
	p = must(e, p, 5, {"t": "drv", "s": "R"})
	p = must(e, p, 6, {"t": "drv", "s": "B"})
	eq(e.preview(p)["base"], 5, "6/5/6 vale 5/5/5: base 5")
	turn(e, p)
	eq(e.mat(), {"L": 5, "R": 5, "B": 5}, "sulla guida il 6 diventa 5")
	# velocità mai negativa
	e = rig(cfg(), [5, 1, 1, 1, 1, 1, 1, 1, 1])
	e.begin_turn(); turn(e, must(e, DiceEngine.empty_plan(), 5, {"t": "drv", "s": "B"}))
	e.begin_turn()
	p = must(e, DiceEngine.empty_plan(), 1, {"t": "drv", "s": "L"})
	eq(e.preview(p)["base"], 0, "1+3-5: velocità 0, non negativa")
	# distribuzione: telaio economico = 3 dadi fra guida e gadget
	e = rig(cfg(1, 0), [2, 2, 2, 2])
	e.begin_turn()
	p = must(e, DiceEngine.empty_plan(), 2, {"t": "drv", "s": "L"})
	p = must(e, p, 2, {"t": "drv", "s": "R"})
	p = must(e, p, 2, {"t": "gad", "k": "mi"})
	ok(not add(e, p, 2, {"t": "gad", "k": "mi"})["ok"], "quarto dado oltre la distribuzione 3")
	ok(add(e, p, 2, {"t": "sto"})["ok"], "l'accumulo non spende distribuzione")
	# riassegnare: lo slot occupato nel piano si libera, il dado spostato non si duplica
	e = rig(cfg(), [3, 3, 4, 4, 1])
	e.begin_turn()
	p = must(e, DiceEngine.empty_plan(), 3, {"t": "drv", "s": "L"})
	var first := int(p["drv"]["L"])
	var r2 := e.plan_add(p, first, {"t": "drv", "s": "R"})
	ok(r2["ok"] and not r2["plan"]["drv"].has("L") and int(r2["plan"]["drv"]["R"]) == first, "spostare un dado da L a R")
	var other := pick(e, p, 4)
	r2 = e.plan_add(p, other, {"t": "drv", "s": "L"})
	ok(r2["ok"] and int(r2["plan"]["drv"]["L"]) == other and DiceEngine.plan_ids(r2["plan"]).size() == 1, "un dado nuovo sullo stesso slot sostituisce quello programmato")
	# lancio vuoto: si conferma lo stesso
	e = DiceEngine.new(cfg(0, 0), 1)
	e.set_damage_half(8)
	eq(e.begin_turn()["n"], 0, "generazione azzerata dai danni: nessun dado")
	ok(e.commit(DiceEngine.empty_plan())["ok"], "con il lancio vuoto si conferma con la guida che c'è")

func t_motors() -> void:
	print("- motori")
	# stabile
	var e := rig(cfg(1, 1, 1), [3, 4, 4, 5, 1])
	e.begin_turn()
	var p := must(e, DiceEngine.empty_plan(), 3, {"t": "drv", "s": "L"})
	p = must(e, p, 4, {"t": "drv", "s": "R"})
	ok(not add(e, p, 4, {"t": "drv", "s": "B"})["ok"], "stabile: terzo slot con consecutivi rifiutato")
	turn(e, p)
	eq(e.mat(), {"L": 3, "R": 4, "B": 3}, "stabile: consecutivi sui due motori")
	e = rig(cfg(1, 1, 1), [3, 4, 5, 5, 1])
	e.begin_turn()
	p = must(e, DiceEngine.empty_plan(), 3, {"t": "drv", "s": "L"})
	ok(not add(e, p, 4, {"t": "drv", "s": "B"})["ok"], "stabile: consecutivi col freno rifiutati")
	ok(not add(e, p, 5, {"t": "drv", "s": "R"})["ok"], "stabile: differenza 2 rifiutata")
	e = rig(cfg(1, 1, 1), [5, 6, 1, 1, 1])
	e.begin_turn()
	p = must(e, DiceEngine.empty_plan(), 5, {"t": "drv", "s": "L"})
	ok(add(e, p, 6, {"t": "drv", "s": "R"})["ok"], "stabile: 5 e 6 valgono 5 e 5")
	ok(DiceEngine.drive_ok({"L": 4, "R": 4, "B": 4}, 1), "tre slot uguali ammessi")
	ok(not DiceEngine.drive_ok({"L": 4, "R": 5, "B": 4}, 1), "tre slot: mai consecutivi")
	# agile
	e = rig(cfg(1, 1, 2), [4, 2, 5, 2, 6])
	var ev := e.begin_turn()
	var vals := []
	for d in e.zone("pool"):
		vals.append(int(d["v"]))
	eq(vals, [4, 3, 5, 2, 6], "agile: +1 al primo dei dadi più bassi")
	eq(ev["agile"], int(e.zone("pool")[1]["id"]), "agile: dado segnalato")
	e = rig(cfg(1, 1, 2), [6, 6, 6, 6, 6])
	eq(e.begin_turn()["agile"], -1, "agile: il 6 resta 6")
	# potente
	eq(DiceCatalog.generation(cfg(1, 1, 3)), 6, "potente: +1 generazione")

func t_gates() -> void:
	print("- facce, livelli e stati dei gadget")
	for k in DiceCatalog.ORDER:
		var g: Dictionary = DiceCatalog.GADGETS[k]
		for v in range(1, 7):
			var e := rig(cfg(1, 2, 0, 2), [v, v, v, v, v, v])
			e.begin_turn()
			var p := DiceEngine.empty_plan()
			var n := 0
			for i in 4:
				var r := add(e, p, v, {"t": "gad", "k": k})
				if r["ok"]:
					p = r["plan"]
					n += 1
			var want: int = int(g["max"]) if (g["f"] as Array).has(v) else 0
			eq(n, want, "%s con dadi %d: livello massimo raggiunto" % [k, v])
			if n > 0:
				eq(e.preview(p)["levels"][k], n, "%s livello = numero di dadi" % k)
				var c := e.commit(p)
				eq(c["levels"].get(k, 0), n, "%s: livello confermato" % k)
	eq(int(DiceCatalog.GADGETS["ho"]["max"]), 1, "arpione solo livello 1")
	eq(int(DiceCatalog.GADGETS["bl"]["max"]), 1, "onda d'urto solo livello 1")
	# dadi diversi ammessi sullo stesso gadget
	var e2 := rig(cfg(), [4, 5, 6, 1, 1])
	e2.begin_turn()
	var p2 := must(e2, DiceEngine.empty_plan(), 4, {"t": "gad", "k": "sn"})
	p2 = must(e2, p2, 5, {"t": "gad", "k": "sn"})
	p2 = must(e2, p2, 6, {"t": "gad", "k": "sn"})
	eq(e2.preview(p2)["levels"]["sn"], 3, "cecchino livello 3 con 4, 5, 6")
	# non montato
	var e3 := rig(cfg(1, 1, 0, 1, ["sh"]), [5, 5, 5, 5, 5])
	e3.begin_turn()
	ok(not add(e3, DiceEngine.empty_plan(), 5, {"t": "gad", "k": "bo"})["ok"], "gadget non montato rifiutato")
	# EMP: difese spente per il turno
	e3.set_disabled(DiceCatalog.EMP_TARGETS)
	eq(e3.gadget_status("sh"), "off", "scudo spento dall'EMP")
	ok(not add(e3, DiceEngine.empty_plan(), 5, {"t": "gad", "k": "sh"})["ok"], "scudo spento: dado rifiutato")
	turn(e3, DiceEngine.empty_plan())
	eq(e3.gadget_status("sh"), "ready", "a fine turno lo scudo si riaccende")
	# postbruciatore: anteprima della velocità, solo se ci si muove
	var e4 := rig(cfg(), [5, 6, 1, 1, 1])
	e4.begin_turn()
	var p4 := must(e4, DiceEngine.empty_plan(), 5, {"t": "gad", "k": "bo"})
	p4 = must(e4, p4, 6, {"t": "gad", "k": "bo"})
	eq(e4.preview(p4)["speed"], 3 + 3, "postbruciatore livello 2: +3")

func t_cooldown() -> void:
	print("- ricarica dei dadi C0-C3")
	# st C0, mi C1, sn C2, ho C3: usati al turno 1
	var e := rig(cfg(1, 2, 0, 2), [1, 2, 4, 5, 3, 3] + [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])
	e.begin_turn()
	var p := must(e, DiceEngine.empty_plan(), 1, {"t": "gad", "k": "st"})
	p = must(e, p, 2, {"t": "gad", "k": "mi"})
	p = must(e, p, 4, {"t": "gad", "k": "sn"})
	p = must(e, p, 5, {"t": "gad", "k": "ho"})
	var ids := {"st": int(p["gad"]["st"][0]), "mi": int(p["gad"]["mi"][0]), "sn": int(p["gad"]["sn"][0]), "ho": int(p["gad"]["ho"][0])}
	turn(e, p)
	eq(e.die(ids["st"])["z"], "res", "C0: in riserva a fine turno")
	eq([e.blocked_turns(e.die(ids["mi"])), e.blocked_turns(e.die(ids["sn"])), e.blocked_turns(e.die(ids["ho"]))], [1, 2, 3], "turni da saltare: 1, 2, 3")
	var free_at := {}
	for t in range(2, 7):
		e.begin_turn()
		for k in ["mi", "sn", "ho"]:
			if e.die(ids[k])["z"] != "cd" and not free_at.has(k):
				free_at[k] = t
		eq(e.check(), "", "contabilità al turno %d" % t)
		turn(e, DiceEngine.empty_plan())
	eq(free_at, {"mi": 3, "sn": 4, "ho": 5}, "liberi all'inizio del turno T + C + 1")
	# i dadi in ricarica tolgono spazio al lancio
	e = rig(cfg(1, 1, 0, 0, ["sn", "ms"]), [4, 4, 5, 5, 6, 1, 1, 1, 1, 1])
	e.begin_turn()
	p = must(e, DiceEngine.empty_plan(), 4, {"t": "gad", "k": "sn"})
	p = must(e, p, 4, {"t": "gad", "k": "sn"})
	p = must(e, p, 5, {"t": "gad", "k": "ms"})
	p = must(e, p, 5, {"t": "gad", "k": "ms"})
	turn(e, p)
	eq(e.begin_turn()["n"], 1, "capacità 8, 4 in ricarica: si tira 1 dado solo")

func t_store_damage() -> void:
	print("- accumulo, danni, penalità")
	var e := rig(cfg(1, 1, 0, 1), [6, 2, 2, 2, 2, 1, 1, 1, 1, 1])
	e.begin_turn()
	var p := must(e, DiceEngine.empty_plan(), 6, {"t": "sto"})
	var sid := int(p["sto"][0])
	ok(not add(e, p, 2, {"t": "sto"})["ok"], "batteria media: un solo dado accumulato")
	eq(e.preview(p)["used"], 0, "l'accumulo è gratuito")
	turn(e, p)
	eq([e.die(sid)["z"], int(e.die(sid)["v"])], ["acc", 6], "dado accumulato col suo valore")
	var ev := e.begin_turn()
	eq(ev["recovered"], [sid], "recuperato a inizio turno")
	eq(ev["n"], 5, "capacità 9: 5 nuovi + 1 recuperato")
	eq(int(e.die(sid)["v"]), 6, "valore invariato (resta 6 per i gadget)")
	e = rig(cfg(1, 2, 3, 0), [5, 1, 1, 1, 1, 1, 1, 1, 1, 1])
	e.begin_turn()
	turn(e, must(e, DiceEngine.empty_plan(), 5, {"t": "sto"}))
	eq(e.begin_turn()["n"], 4, "il dado recuperato occupa capacità: 8 - 3 - 1 = 4")
	var big := rig(cfg(1, 1, 0, 2), [1, 2, 3, 4, 5])
	big.begin_turn()
	var pb := must(big, DiceEngine.empty_plan(), 1, {"t": "sto"})
	pb = must(big, pb, 2, {"t": "sto"})
	ok(not add(big, pb, 3, {"t": "sto"})["ok"], "batteria grande: due dadi accumulati al massimo")
	# danni
	e = DiceEngine.new(cfg(), 3)
	e.set_damage_half(1)
	eq(e.generation_now(), 5, "mezzo danno non toglie generazione")
	e.set_damage_half(2)
	eq(e.generation_now(), 4, "un danno intero: -1")
	e.set_damage_half(5)
	eq(e.generation_now(), 3, "due danni e mezzo: -2")
	eq(e.begin_turn()["n"], 3, "lancio ridotto dai danni")
	turn(e, DiceEngine.empty_plan())
	e.set_damage_half(10)
	ok(e.destroyed(), "scafo medio distrutto a 5 danni")
	# penalità: vale per un solo lancio
	e = DiceEngine.new(cfg(), 3)
	e.set_penalty(true)
	eq(e.begin_turn()["n"], 4, "penalità: un dado in meno")
	turn(e, DiceEngine.empty_plan())
	eq(e.begin_turn()["n"], 5, "penalità finita al turno dopo")

func t_ionic_v3() -> void:
	print("- motori ionici e ricarica del dispositivo (V3)")
	var e := rig(cfg(1, 1, 4, 1), [4, 5, 1, 1, 1] + [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1])
	e.begin_turn()
	var p := must(e, DiceEngine.empty_plan(), 4, {"t": "gad", "k": "sn"})
	p = must(e, p, 5, {"t": "gad", "k": "ho"})
	var a := int(p["gad"]["sn"][0])
	var b := int(p["gad"]["ho"][0])
	turn(e, p)
	var ev := e.begin_turn()
	ok(ev["ion"] == a or ev["ion"] == b, "ionico: libera un dado ancora in ricarica")
	eq(e.zone("cd").size(), 1, "ionico: ne resta uno")
	turn(e, DiceEngine.empty_plan())
	eq(e.begin_turn()["ion"], e.zone("cd").size() * 0 + (b if ev["ion"] == a else a), "ionico: al turno dopo libera l'altro")
	# V3: missile dispositivo 1 -> non al turno dopo, sì a quello successivo
	for mt in [0, 4]:
		e = rig(cfg(1, 2, mt, 2), [4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4], "V3")
		e.begin_turn()
		turn(e, must(e, DiceEngine.empty_plan(), 4, {"t": "gad", "k": "ms"}))
		eq(e.device_wait("ms"), 1, "V3: missile fermo un turno (motore %d)" % mt)
		e.begin_turn()
		eq(e.gadget_status("ms"), "wait", "V3: dispositivo in ricarica al turno 2, anche con motori ionici")
		ok(not add(e, DiceEngine.empty_plan(), 4, {"t": "gad", "k": "ms"})["ok"], "V3: dado rifiutato")
		ok(add(e, DiceEngine.empty_plan(), 4, {"t": "gad", "k": "sn"})["ok"], "V3: gli altri gadget restano pronti")
		turn(e, DiceEngine.empty_plan())
		e.begin_turn()
		eq(e.gadget_status("ms"), "ready", "V3: pronto al turno T + D + 1")
	e = rig(cfg(1, 2, 0, 2), [4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4], "V2")
	e.begin_turn()
	turn(e, must(e, DiceEngine.empty_plan(), 4, {"t": "gad", "k": "ms"}))
	e.begin_turn()
	eq(e.gadget_status("ms"), "ready", "V2: nessuna ricarica del dispositivo")

func t_atomic_serial() -> void:
	print("- conferma atomica, salvataggio, replay")
	var e := DiceEngine.new(cfg(), 42)
	e.begin_turn()
	var h := e.state_hash()
	var pool := e.zone("pool")
	var bad := [
		{"drv": {"L": int(pool[0]["id"]), "R": int(pool[0]["id"])}, "gad": {}, "sto": [], "tgt": {}},
		{"drv": {"L": 1}, "gad": {}, "sto": [], "tgt": {}},
		{"drv": {}, "gad": {"sh": [int(pool[0]["id"]), int(pool[1]["id"]), int(pool[2]["id"]), int(pool[3]["id"]), int(pool[4]["id"])]}, "sto": [], "tgt": {}},
		{"drv": {"X": int(pool[0]["id"])}, "gad": {}, "sto": [], "tgt": {}},
		{"drv": {}, "gad": {"zz": [int(pool[0]["id"])]}, "sto": [], "tgt": {}},
		{"drv": {}, "gad": {}, "sto": [int(pool[0]["id"]), int(pool[1]["id"])], "tgt": {}},
		{"drv": {}, "gad": {}, "sto": [99], "tgt": {}},
		{"gad": {}},
	]
	for b in bad:
		ok(not e.commit(b)["ok"], "piano non valido rifiutato: %s" % str(b))
		eq(e.state_hash(), h, "stato intatto dopo un rifiuto")
	# salvataggio e ricarica a metà turno
	var js := e.to_json()
	var f := DiceEngine.new(cfg(0, 0), 1)
	ok(f.from_json(js), "ricarica da JSON")
	eq(f.state_hash(), h, "stessa impronta dopo la ricarica")
	ok(not f.from_json("{\"ver\":1}"), "JSON incompleto rifiutato")
	eq(f.state_hash(), h, "stato intatto dopo una ricarica fallita")
	# replay: stesso seme e stesse scelte, stessa storia; seme diverso, storia diversa
	var hs := []
	for run in 3:
		var g := DiceEngine.new(cfg(1, 1, 4, 1), 5 if run < 2 else 6)
		var trace := ""
		for t in 12:
			g.begin_turn()
			var p := DiceEngine.empty_plan()
			for d in g.zone("pool"):
				for dest in [{"t": "gad", "k": "sn"}, {"t": "gad", "k": "sh"}, {"t": "drv", "s": "L"}, {"t": "sto"}]:
					var r := g.plan_add(p, int(d["id"]), dest)
					if r["ok"]:
						p = r["plan"]
						break
			g.commit(p)
			g.end_turn()
			trace += g.state_hash()
		hs.append(trace)
	eq(hs[0], hs[1], "replay deterministico")
	ok(hs[0] != hs[2], "semi diversi, lanci diversi")

## Sequenze casuali di mosse valide e non valide: i dadi non si creano, non si perdono e non
## si duplicano mai; un rifiuto non cambia lo stato; lo stato salvato a metà e ricaricato
## prosegue identico.
func t_random(nseq: int) -> void:
	print("- %d sequenze casuali" % nseq)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261207
	var turns := 0
	var commits_ok := 0
	var rejects := 0
	var dests := []
	for s in DiceEngine.SLOTS:
		dests.append({"t": "drv", "s": s})
	for k in DiceCatalog.ORDER:
		dests.append({"t": "gad", "k": k})
	dests.append({"t": "sto"})
	dests.append({"t": "sto"})
	for i in nseq:
		var g := []
		for k in DiceCatalog.ORDER:
			if rng.randf() < 0.6:
				g.append(k)
		var c := {"hull": rng.randi_range(0, 2), "eng": rng.randi_range(0, 2), "mt": rng.randi_range(0, 4), "bat": rng.randi_range(0, 2), "g": g}
		var e := DiceEngine.new(c, rng.randi(), "V3" if rng.randf() < 0.5 else "V2")
		var twin: DiceEngine = null
		var bad := ""
		for t in rng.randi_range(4, 12):
			if rng.randf() < 0.25:
				e.set_damage_half(rng.randi_range(0, 9))
				if twin: twin.set_damage_half(int(e.st["dmg"]))
			if rng.randf() < 0.15:
				e.set_penalty(true)
				if twin: twin.set_penalty(true)
			var ev := e.begin_turn()
			if twin: twin.begin_turn()
			if rng.randf() < 0.1:
				e.set_disabled(DiceCatalog.EMP_TARGETS)
				if twin: twin.set_disabled(DiceCatalog.EMP_TARGETS)
			bad = e.check()
			if bad != "": break
			if int(ev["n"]) != (ev["rolled"] as Array).size() or e.zone("pool").size() != int(ev["n"]) + (ev["recovered"] as Array).size():
				bad = "lancio incoerente"; break
			var p := DiceEngine.empty_plan()
			var pool := e.zone("pool")
			for step in rng.randi_range(0, 10):
				if pool.is_empty(): break
				var id := int(pool[rng.randi() % pool.size()]["id"])
				if rng.randf() < 0.15:
					p = DiceEngine.plan_remove(p, id)
					continue
				var r := e.plan_add(p, id, dests[rng.randi() % dests.size()])
				if r["ok"]:
					p = r["plan"]
			if DiceEngine.plan_used(p) > e.distribution():
				bad = "piano oltre la distribuzione"; break
			# ogni tanto un piano guastato apposta: deve essere rifiutato senza effetti
			if rng.randf() < 0.2:
				var q := p.duplicate(true)
				match rng.randi() % 4:
					0: q["sto"].append(int(e.drive_die("L")["id"]))
					1: q["drv"]["L"] = 99
					2:
						var dup := int(pool[0]["id"]) if not pool.is_empty() else 99
						q["sto"].append(dup); q["sto"].append(dup)
					3: q["gad"]["bo"] = [1, 2, 3, 4]
				var before := e.state_hash()
				var rr := e.commit(q)
				if rr["ok"]:
					bad = "piano guasto accettato"; break
				rejects += 1
				if e.state_hash() != before:
					bad = "un rifiuto ha cambiato lo stato"; break
			if not e.validate(p)["ok"]:
				bad = "piano costruito con plan_add non valido: %s" % str(e.validate(p)["errors"]); break
			var res := e.commit(p)
			if not res["ok"]:
				bad = "conferma rifiutata"; break
			commits_ok += 1
			if twin: twin.commit(p)
			bad = e.check()
			if bad != "": break
			var cnt := e.counts()
			if cnt["drv"] != 3:
				bad = "guida"; break
			e.end_turn()
			if twin: twin.end_turn()
			bad = e.check()
			if bad != "": break
			turns += 1
			if twin and twin.state_hash() != e.state_hash():
				bad = "il gemello ricaricato da JSON diverge"; break
			if twin == null and rng.randf() < 0.3:
				twin = DiceEngine.new()
				if not twin.from_json(e.to_json()):
					bad = "ricarica fallita"; break
		ok(bad == "", "sequenza %d: %s" % [i, bad])
		if bad != "" and fails > 20:
			break
	print("  turni giocati %d, conferme %d, piani guasti rifiutati %d" % [turns, commits_ok, rejects])
