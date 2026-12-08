class_name DiceRace
extends RefCounted
## Dynamic Dice Engine in gara: adattatore fra DiceEngine e SledGame.
## SledGame resta il motore della pista (traiettorie, urti, gadget, CPU); qui stanno i dadi di
## ogni navetta e la traduzione dei dadi nelle due cose che SledGame capisce già:
##   - «pend»: le sostituzioni sulla plancia [{slot: "L"|"R"|"B", v}], come le carte;
##   - «alloc»: i livelli dei gadget {chiave: livello, snt: bersaglio del cecchino}.
## Un giro: per ogni navetta roll() poi cpu_program() o human_commit(); arpioni; poi in ordine
## di gara cpu_move() o la scelta della persona, apply_drive() prima del movimento e moved() dopo.
## La logica della CPU è quella del simulatore storico (dde_sim.gd, variante V2): il test
## tests/dde_engine_parity.gd passa da qui e ne riproduce il log carattere per carattere.

var engines := {}    # id della navetta -> DiceEngine
var pend := {}       # id -> sostituzioni programmate in questo giro
var skip := {}       # id -> penalità al prossimo lancio (tamponamento, spaccatura, officina)
var last_roll := {}  # id -> evento dell'ultimo lancio (begin_turn)

## Iscrive una navetta. roller: solo per i test di parità (dadi dal generatore della gara).
func add_player(p, cfg: Dictionary, seed_value: int, rules := "V2", roller := Callable()) -> void:
	var c := DiceCatalog.clean(cfg)
	p.mounted = c["g"]
	p.motor = 0          # gli effetti dei motori sono quelli nuovi, dentro DiceEngine
	p.smart = false
	var e := DiceEngine.new(c, seed_value, rules)
	if roller.is_valid():
		e.roller = roller
	engines[p.id] = e
	skip[p.id] = false
	pend[p.id] = []

func engine(p) -> DiceEngine:
	return engines[p.id]

## Recupero e lancio della navetta per il giro in corso.
func roll(g: SledGame, p) -> Dictionary:
	var e: DiceEngine = engines[p.id]
	e.set_damage_half(p.dents * 2 + (1 if p.half else 0))
	e.set_penalty(skip[p.id])
	skip[p.id] = false
	pend[p.id] = []
	var ev := e.begin_turn(g.round_n)
	last_roll[p.id] = ev
	return ev

## Scelta della guida della CPU: ogni sostituzione ammessa, valutata con ai_score sugli esiti veri.
func drive_plan(g: SledGame, p, dice: Array, motor: int, limit: int) -> Dictionary:
	var best := {}
	var score := -INF
	var seen := {}
	var candidates := [[]]
	for i in dice.size():
		for s in ["L", "R", "B"]:
			candidates.append([{"slot": s, "v": dice[i]}])
		if limit < 2:
			continue
		for j in range(i + 1, dice.size()):
			if dice[i] == dice[j] or (motor == 1 and abs(dice[i] - dice[j]) == 1):
				for pair in [["L", "R"], ["L", "B"], ["R", "B"]]:
					if dice[i] != dice[j] and pair != ["L", "R"]:
						continue
					candidates.append([{"slot": pair[0], "v": dice[i]}, {"slot": pair[1], "v": dice[j]}])
					if dice[i] != dice[j]:
						candidates.append([{"slot": pair[1], "v": dice[i]}, {"slot": pair[0], "v": dice[j]}])
			if limit >= 3 and dice[i] == dice[j] and dice.count(dice[i]) >= 3:
				candidates.append([{"slot": "L", "v": dice[i]}, {"slot": "R", "v": dice[i]}, {"slot": "B", "v": dice[i]}])
	for pd in candidates:
		var key := str(pd)
		if seen.has(key):
			continue
		seen[key] = true
		var m := g.mat_after(p, pd)
		for o in g.compute_outs(p, m):
			var sc := g.ai_score(p, m, o, pd.size())
			if sc > score:
				score = sc
				best = {"pend": pd, "m": m, "o": o}
	return best

func _free_die(e: DiceEngine, pl: Dictionary, v: int) -> int:
	for id in e.preview(pl)["free"]:
		if int(e.die(id)["v"]) == v:
			return id
	return -1

## La CPU programma dopo roll(): guida, gadget chiesti da ai_alloc (se ci sono i dadi giusti),
## il dado più alto rimasto nell'accumulatore. Applica i gadget a SledGame e chiude il turno dei dadi.
## {empty, pend, alloc, gadgets: [chiavi attivate]}
func cpu_program(g: SledGame, p) -> Dictionary:
	var e: DiceEngine = engines[p.id]
	var drive := []
	for d in e.zone("pool"):
		drive.append(mini(int(d["v"]), 5))
	var ch := drive_plan(g, p, drive, e.motor(), e.distribution())
	var pl := DiceEngine.empty_plan()
	if ch.is_empty():
		e.commit(pl)
		e.end_turn()
		return {"empty": true, "pend": [], "alloc": {}, "gadgets": []}
	pend[p.id] = ch["pend"]
	for x in ch["pend"]:
		var id := _free_die(e, pl, int(x["v"]))
		if id < 0 and int(x["v"]) == 5:
			id = _free_die(e, pl, 6)
		pl = e.plan_add(pl, id, {"t": "drv", "s": x["slot"]})["plan"]
	var slots: int = e.distribution() - (ch["pend"] as Array).size()
	p.energy = 3
	var request: Dictionary = g.ai_alloc(p)
	var a := {}
	var used := []
	for k in request:
		if not DiceCatalog.GADGETS.has(k):
			continue
		var gate: Array = DiceCatalog.GADGETS[k]["f"]
		var lv: int = min(int(request[k]), slots)
		lv = min(lv, int(DiceCatalog.GADGETS[k]["max"]))
		var selected := []
		for id in e.preview(pl)["free"]:
			if gate.has(int(e.die(id)["v"])):
				selected.append(id)
		lv = min(lv, selected.size())
		if lv <= 0:
			continue
		a[k] = lv
		if k == "sn":
			a["snt"] = request.get("snt", -1)
		for j in lv:
			pl = e.plan_add(pl, selected[j], {"t": "gad", "k": k})["plan"]
		slots -= lv
		used.append(k)
	p.energy = 99
	g.apply_alloc(p, a)
	for n in e.store_limit():
		var top := -1
		for id in e.preview(pl)["free"]:
			if top < 0 or int(e.die(id)["v"]) > int(e.die(top)["v"]):
				top = id
		if top < 0:
			break
		pl = e.plan_add(pl, top, {"t": "sto"})["plan"]
	var cm := e.commit(pl)
	assert(cm["ok"], str(cm.get("errors", [])))
	e.end_turn()
	return {"empty": false, "pend": ch["pend"], "alloc": a, "gadgets": used}

## La persona conferma il suo piano (costruito nella console): {ok, errors, pend, alloc}.
## snt = id della navetta bersaglio del cecchino.
func human_commit(g: SledGame, p, plan: Dictionary, snt: int) -> Dictionary:
	var e: DiceEngine = engines[p.id]
	var vals := {}
	for s in plan.get("drv", {}):
		vals[s] = DiceEngine.drive_value(int(e.die(int(plan["drv"][s])).get("v", 0)))
	var cm := e.commit(plan)
	if not cm["ok"]:
		return {"ok": false, "errors": cm["errors"], "pend": [], "alloc": {}}
	var pd := []
	for s in ["L", "R", "B"]:
		if vals.has(s):
			pd.append({"slot": s, "v": vals[s]})
	pend[p.id] = pd
	var a: Dictionary = (cm["levels"] as Dictionary).duplicate()
	if a.has("sn"):
		a["snt"] = snt
	p.energy = 99
	g.apply_alloc(p, a)
	e.end_turn()
	return {"ok": true, "errors": [], "pend": pd, "alloc": a}

## Mossa della CPU con la guida programmata: l'esito migliore secondo ai_score. {} se non ce n'è.
func cpu_move(g: SledGame, p) -> Dictionary:
	var pd: Array = pend.get(p.id, [])
	var m := g.mat_after(p, pd)
	var best := {}
	var score := -INF
	for o in g.compute_outs(p, m):
		var sc := g.ai_score(p, m, o, pd.size())
		if sc > score:
			score = sc
			best = o
	if best.is_empty():
		return {}
	return {"pend": pd, "o": best, "m": m}

## Prima del movimento: la guida programmata diventa la plancia della navetta (niente carte).
func apply_drive(g: SledGame, p) -> Dictionary:
	var m := g.mat_after(p, pend.get(p.id, []))
	p.L = m["L"]
	p.R = m["R"]
	p.B = m["B"]
	p.hand = []
	p.deck = []
	p.discard = []
	p.used = []
	return m

## Dopo il movimento (after_move già fatto): penalità al prossimo lancio.
func moved(g: SledGame, p, o: Dictionary) -> void:
	skip[p.id] = String(o["crash"]) == "sled" or g.course.crevasse.has(o["end"]) or g.course.huts.has(o["end"])
