extends SceneTree
## Dice Lab: prova dell'interfaccia senza persona davanti. Guida il laboratorio con tocchi e
## trascinamenti veri (eventi del mouse sui punti dello schermo) e controlla:
##  - più di 20 turni di fila senza azzerare, con la contabilità dei dadi sempre in pari;
##  - tocco-dado + tocco-destinazione, trascinamento, annulla, azzera, conferma, cambio turno;
##  - destinazioni rifiutate con il loro messaggio, lancio vuoto, EMP, danni, penalità;
##  - tutti i 18 gadget attivati almeno una volta; cambio di navetta e di regole;
##  - nessuna sovrapposizione fra schede, zone e pulsanti a più formati di schermo.
##   godot --headless --path . -s res://tests/dde_lab_play.gd
var lab: DiceLab
var fails := 0
var checks := 0

func ok(c: bool, what: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("  FALLITO: ", what)

func wait(t := 0.05) -> void:
	await create_timer(t).timeout

func mouse(p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = p
	lab._gui_input(e)

func click(p: Vector2) -> void:
	mouse(p, true)
	mouse(p, false)

func drag(a: Vector2, b: Vector2) -> void:
	mouse(a, true)
	for i in 6:
		var m := InputEventMouseMotion.new()
		m.position = a.lerp(b, (i + 1) / 6.0)
		lab._gui_input(m)
	mouse(b, false)

func die_c(id: int) -> Vector2:
	var v: DieView = lab._views[id]
	return v.position + v.size * 0.5

func anchor_c(a: String) -> Vector2:
	return (lab._anch[a] as Rect2).get_center()

func free_ids() -> Array:
	return lab.eng.preview(lab.plan)["free"]

## Ogni dado ha la sua vista, ogni vista sta su un'ancora diversa e dentro lo schermo.
func accounting(tag: String) -> void:
	ok(lab.eng.check() == "", "%s: contabilità del motore: %s" % [tag, lab.eng.check()])
	ok(lab._views.size() == lab.eng.capacity(), "%s: una vista per dado" % tag)
	var cnt := lab.eng.counts()
	var sum := 0
	for z in cnt:
		sum += int(cnt[z])
	ok(sum == lab.eng.capacity(), "%s: totale dei dadi = capacità" % tag)

func settle() -> void:
	await wait(0.32)

func overlaps(tag: String) -> void:
	var cards: Array = lab._cards.values()
	for i in cards.size():
		ok(Rect2(Vector2.ZERO, lab.size).encloses(cards[i]), "%s: scheda dentro lo schermo" % tag)
		for j in range(i + 1, cards.size()):
			ok(not (cards[i] as Rect2).intersects(cards[j]), "%s: schede %d e %d sovrapposte" % [tag, i, j])
		for nm in ["ship", "bench", "tray", "stat"]:
			ok(not (cards[i] as Rect2).intersects(lab._R[nm]), "%s: scheda sopra %s" % [tag, nm])
	for k in lab._cards:
		for i in int(DiceCatalog.GADGETS[k]["max"]):
			ok((lab._cards[k] as Rect2).grow(1).encloses(lab._anch["gad:%s:%d" % [k, i]]), "%s: slot di %s fuori dalla scheda" % [tag, k])
	var zones := ["z_res", "z_pool", "z_acc", "z_cd1", "z_cd2", "z_cd3"]
	for i in zones.size():
		ok((lab._R["tray"] as Rect2).encloses(lab._R[zones[i]]), "%s: zona nel circuito" % tag)
		for j in range(i + 1, zones.size()):
			ok(not (lab._R[zones[i]] as Rect2).intersects(lab._R[zones[j]]), "%s: zone sovrapposte" % tag)
	for sl in ["L", "R", "B"]:
		ok((lab._R["ship"] as Rect2).encloses(lab._anch["drv:" + sl]), "%s: slot di guida %s dentro il ponte" % [tag, sl])
	ok(not (lab._anch["drv:L"] as Rect2).intersects(lab._anch["drv:B"]) and not (lab._anch["drv:B"] as Rect2).intersects(lab._anch["drv:R"]), "%s: slot di guida separati" % tag)
	var keys := lab._anch.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var a := String(keys[i]); var b := String(keys[j])
			if a.begins_with("old") or b.begins_with("old"):
				continue
			ok(not (lab._anch[a] as Rect2).grow(-1).intersects((lab._anch[b] as Rect2).grow(-1)), "%s: ancore %s e %s sovrapposte" % [tag, a, b])
	var btns := []
	for k in lab._btn:
		var bt: Button = lab._btn[k]
		btns.append(Rect2(bt.position, bt.size))
		ok(bt.size.x >= 70 and bt.size.y >= 36, "%s: pulsante %s abbastanza grande" % [tag, k])
	btns.append(Rect2(lab._preset.position, lab._preset.size))
	for i in btns.size():
		ok(Rect2(Vector2.ZERO, lab.size).encloses(btns[i]), "%s: pulsante dentro lo schermo" % tag)
		for j in range(i + 1, btns.size()):
			ok(not (btns[i] as Rect2).intersects(btns[j]), "%s: pulsanti sovrapposti" % tag)

func _init() -> void:
	_run()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	lab = DiceLab.new(DiceCatalog.preset("Standard"), "V2", 5)
	lab.auto_delay = 0.0
	root.add_child(lab)
	await wait(0.3)
	lab.size = Vector2(1280, 720)
	lab._relayout()
	print("- tocchi, trascinamenti, annulla, errori")
	accounting("inizio")
	click(anchor_c("drv:L"))
	ok(lab.eng.st["phase"] == "idle" and DiceEngine.plan_ids(lab.plan).is_empty(), "prima del lancio i tocchi non programmano nulla")
	lab._go()
	await settle()
	ok(lab.eng.st["phase"] == "program", "TIRA I DADI apre la programmazione")
	ok(free_ids().size() == 5, "cinque dadi nel lancio")
	# tocco su dado e poi su destinazione
	var id: int = free_ids()[0]
	click(die_c(id))
	ok(lab.sel == id, "il tocco sceglie il dado")
	click(die_c(id))
	ok(lab.sel == -1, "un secondo tocco lo lascia")
	click(die_c(id))
	click(anchor_c("drv:L"))
	await settle()
	ok(int(lab.plan["drv"].get("L", -1)) == id, "tocco sullo slot: dado sul motore sinistro")
	ok(die_c(id).distance_to(anchor_c("drv:L")) < 3.0, "il dado si è spostato sullo slot")
	ok(lab.eng.mat()["L"] == 3, "lo stato vero non cambia prima della conferma")
	# trascinamento sull'accumulatore
	var id2: int = free_ids()[0]
	drag(die_c(id2), anchor_c("acc:0"))
	await settle()
	ok((lab.plan["sto"] as Array).has(id2), "trascinamento nell'accumulatore")
	# annulla e azzera
	lab.act_undo()
	ok(not (lab.plan["sto"] as Array).has(id2), "annulla toglie l'ultima mossa")
	lab.act_undo()
	ok(DiceEngine.plan_ids(lab.plan).is_empty(), "annulla due volte: piano vuoto")
	drag(die_c(id), anchor_c("drv:R"))
	drag(die_c(id2), anchor_c("acc:0"))
	lab.act_clear()
	await settle()
	ok(DiceEngine.plan_ids(lab.plan).is_empty() and free_ids().size() == 5, "azzera: tutti i dadi di nuovo nel lancio")
	# tocco su un dado assegnato: torna nel lancio
	drag(die_c(id), anchor_c("drv:B"))
	await settle()
	click(die_c(id))
	ok(DiceEngine.plan_ids(lab.plan).is_empty(), "tocco su un dado assegnato: torna nel lancio")
	# errori spiegati: faccia sbagliata, valori diversi sulla guida
	var wrong := -1
	for f in free_ids():
		if not (DiceCatalog.GADGETS["bo"]["f"] as Array).has(int(lab.eng.die(f)["v"])):
			wrong = f
	if wrong > 0:
		drag(die_c(wrong), (lab._cards["bo"] as Rect2).get_center())
		ok(lab.msg_err and lab.msg.contains("accetta solo"), "faccia sbagliata: messaggio che spiega (%s)" % lab.msg)
		ok(DiceEngine.plan_ids(lab.plan).is_empty(), "il dado rifiutato resta nel lancio")
	var a := -1; var b := -1
	for f in free_ids():
		for g in free_ids():
			if DiceEngine.drive_value(int(lab.eng.die(f)["v"])) != DiceEngine.drive_value(int(lab.eng.die(g)["v"])):
				a = f; b = g
	if a > 0:
		drag(die_c(a), anchor_c("drv:L"))
		await settle()
		drag(die_c(b), anchor_c("drv:R"))
		ok(lab.msg_err and lab.msg.contains("valore uguale"), "valori diversi sulla guida: messaggio (%s)" % lab.msg)
		lab.act_clear()
	accounting("dopo le prove")
	lab._go()
	await settle()
	ok(lab.eng.st["phase"] == "idle" and int(lab.eng.st["turn"]) == 1, "CONFERMA chiude il turno")
	accounting("turno 1")

	print("- venticinque turni di fila con tutti i 18 gadget")
	var all := lab.cfg.duplicate(true)
	all["g"] = DiceCatalog.ORDER.duplicate()
	all["eng"] = 2
	all["bat"] = 2
	lab.free_bench = true
	lab.new_run(all, "V2", 11)
	await wait(0.2)
	lab.size = Vector2(1280, 720)
	lab._relayout()
	overlaps("18 gadget 1280x720")
	var used := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for t in 25:
		if t == 6:
			lab.set_damage(4)
		if t == 9:
			click((lab._R["chip_pen"] as Rect2).get_center())
			ok(int(lab.eng.st["pen"]) == 1, "chip della penalità")
		if t == 12:
			lab.set_damage(0)
		lab._go()
		await wait(0.02)
		if t == 14:
			click((lab._R["chip_emp"] as Rect2).get_center())
			ok(lab.eng.gadget_status("sh") == "off", "chip dell'EMP: scudo spento")
		# prova i gadget meno usati per primi, alternando tocco e trascinamento
		var order := DiceCatalog.ORDER.duplicate()
		order.sort_custom(func(x, y): return int(used.get(x, 0)) < int(used.get(y, 0)))
		for k in order:
			for f in free_ids():
				if lab.eng.why_not(lab.plan, f, {"t": "gad", "k": k}) == "":
					if rng.randf() < 0.5:
						click(die_c(f)); click((lab._cards[k] as Rect2).get_center())
					else:
						drag(die_c(f), anchor_c("gad:%s:0" % k))
					await wait(0.01)
					break
		for f in free_ids():
			if lab.eng.why_not(lab.plan, f, {"t": "sto"}) == "":
				drag(die_c(f), anchor_c("acc:0"))
		var levels: Dictionary = lab.eng.preview(lab.plan)["levels"]
		for k in levels:
			used[k] = int(used.get(k, 0)) + 1
		accounting("turno %d in programmazione" % (t + 1))
		lab._go()
		await wait(0.02)
		accounting("turno %d chiuso" % (t + 1))
	ok(int(lab.eng.st["turn"]) == 25, "25 turni consecutivi senza azzerare")
	var missing := []
	for k in DiceCatalog.ORDER:
		if not used.has(k):
			missing.append(k)
	ok(missing.is_empty(), "tutti i 18 gadget attivati almeno una volta (mancano: %s)" % str(missing))
	ok(lab.diary.size() > 60, "il diario ha registrato i turni")
	await settle()

	print("- lancio vuoto, regole V3, cambio di navetta")
	lab.new_run(DiceCatalog.preset("Endurance"), "V3", 3)
	lab.set_damage(8)
	lab._go()
	ok(free_ids().is_empty() and lab.eng.st["phase"] == "program", "generazione a zero: lancio vuoto")
	lab._go()
	ok(lab.eng.st["phase"] == "idle", "col lancio vuoto si conferma lo stesso")
	lab._toggle_rules()
	ok(lab.rules == "V2" and int(lab.eng.st["turn"]) == 0, "cambio di regole: prova nuova")
	lab._preset_picked(3)
	ok(lab.cfg["g"] == DiceCatalog.preset("Predatore")["g"], "cambio di modello dal menu")
	accounting("dopo i cambi")

	print("- nessuna sovrapposizione ai vari formati")
	for sz in [Vector2i(1280, 720), Vector2i(960, 720), Vector2i(1560, 720), Vector2i(800, 720), Vector2i(720, 960), Vector2i(720, 1280), Vector2i(720, 1560)]:
		root.size = sz
		for name in ["Standard", "Sprinter", "Tecnico", "Predatore", "Endurance", "Agile", "tutti"]:
			if name == "tutti":
				lab.free_bench = true
				lab.new_run(all, "V2", 1)
			else:
				lab.free_bench = false
				lab.new_run(DiceCatalog.preset(name), "V2", 1)
			lab.size = Vector2(sz)
			lab._relayout()
			await wait(0.02)
			overlaps("%s %dx%d" % [name, sz.x, sz.y])
	print("DDE laboratorio: %d controlli, %d falliti" % [checks, fails])
	print("STTEST dde_lab_play %s" % ("OK" if fails == 0 else "FALLITO"))
	quit(1 if fails > 0 else 0)
