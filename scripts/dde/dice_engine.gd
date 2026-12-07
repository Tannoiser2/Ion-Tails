class_name DiceEngine
extends RefCounted
## Dynamic Dice Engine: regole pure del circuito energetico a dadi, senza grafica e senza pista.
## La stessa classe serve all'interfaccia (Dice Lab), ai test, al simulatore e, più avanti, alla gara.
##
## Lo stato autorevole è `st`, un dizionario di soli numeri, stringhe, elenchi e dizionari:
## si salva in JSON e si ricarica identico (to_json / from_json, state_hash).
## Ogni dado ha un'identità (id 1..capacità) e sta in una sola zona:
##   res  riserva            drv  guida (slot L, R, B)       pool  lancio del turno
##   acc  accumulatore       cd   ricarica (rel = turno in cui si libera, a inizio turno)
## e, solo fra conferma e fine turno:
##   gad  sul gadget attivato (s = chiave)   out  sostituito sulla guida   sto  da accumulare
##
## Un turno: begin_turn() -> programmazione con un «piano» -> commit(piano) -> end_turn().
## Il piano è un valore a parte ({drv, gad, sto, tgt}): finché non si conferma lo stato non cambia,
## quindi anteprima, annulla e riassegnazioni non hanno effetti. commit è atomico: o tutto o niente.
##
## Ricarica: un dado usato al turno T su un gadget con ricarica C torna in riserva a fine turno
## se C = 0, altrimenti si libera all'inizio del turno T + C + 1 (salta C turni interi).
## La ricarica del dispositivo (solo variante V3) è un conto separato: gadget di nuovo
## utilizzabile dal turno T + D + 1; i motori ionici non la accorciano.

const SLOTS := ["L", "R", "B"]
const SLOT_NAMES := {"L": "motore sinistro", "R": "motore destro", "B": "freno"}
const VERSION := 1

var st := {}
## Solo per i test di parità col simulatore storico: se valido, i dadi si tirano con questa
## funzione (deve restituire 1..6) invece che col generatore del motore.
var roller := Callable()

func _init(cfg := {}, seed_value := 1, rules := "V2") -> void:
	reset(cfg if not cfg.is_empty() else DiceCatalog.PRESETS[0], seed_value, rules)

## Stato iniziale: tre dadi sulla guida a 3/3/3, tutti gli altri in riserva.
func reset(cfg: Dictionary, seed_value := 1, rules := "V2") -> void:
	var c := DiceCatalog.clean(cfg)
	var dice := []
	for i in DiceCatalog.capacity(c):
		if i < 3:
			dice.append({"id": i + 1, "v": 3, "z": "drv", "s": SLOTS[i], "rel": 0, "q": 0})
		else:
			dice.append({"id": i + 1, "v": 0, "z": "res", "s": "", "rel": 0, "q": 0})
	st = {"ver": VERSION, "rules": rules if DiceCatalog.RULES.has(rules) else "V2", "seed": seed_value,
		"turn": 0, "phase": "idle", "cfg": c, "dice": dice, "dmg": 0, "pen": 0, "dev": {}, "off": [],
		"seq": 0, "last": {}}

# ---------- parametri della navetta ----------
func cfg() -> Dictionary:
	return st["cfg"]

func capacity() -> int:
	return DiceCatalog.capacity(st["cfg"])

func distribution() -> int:
	return DiceCatalog.distribution(st["cfg"])

func store_limit() -> int:
	return DiceCatalog.store_limit(st["cfg"])

func motor() -> int:
	return int(st["cfg"]["mt"])

## Danni interi (lo stato li conta in mezzi danni).
func whole_damage() -> int:
	return int(st["dmg"]) / 2

func destroyed() -> bool:
	return whole_damage() >= DiceCatalog.hull_max(st["cfg"])

## Dadi generati al prossimo lancio, prima del limite di capacità.
func generation_now() -> int:
	return maxi(0, DiceCatalog.generation(st["cfg"]) - whole_damage() - int(st["pen"]))

func dev_cd_on() -> bool:
	return bool(DiceCatalog.RULES[st["rules"]]["dev_cd"])

# ---------- lettura dei dadi ----------
func die(id: int) -> Dictionary:
	for d in st["dice"]:
		if int(d["id"]) == id:
			return d
	return {}

## Dadi di una zona, nell'ordine in cui ci sono entrati (a parità, per id).
func zone(z: String) -> Array:
	var out := []
	for d in st["dice"]:
		if d["z"] == z:
			out.append(d)
	out.sort_custom(func(a, b): return int(a["q"]) < int(b["q"]) if int(a["q"]) != int(b["q"]) else int(a["id"]) < int(b["id"]))
	return out

func drive_die(slot: String) -> Dictionary:
	for d in st["dice"]:
		if d["z"] == "drv" and d["s"] == slot:
			return d
	return {}

func mat() -> Dictionary:
	return {"L": int(drive_die("L")["v"]), "R": int(drive_die("R")["v"]), "B": int(drive_die("B")["v"])}

## Turni interi che il dado in ricarica deve ancora saltare (1..3), visto dal turno che si sta
## giocando o, a turno chiuso, dal prossimo.
func blocked_turns(d: Dictionary) -> int:
	var now := int(st["turn"]) + (0 if st["phase"] == "program" else 1)
	return maxi(0, int(d["rel"]) - now)

## Turni in cui il dispositivo del gadget resta in ricarica (solo V3; 0 = pronto).
func device_wait(k: String) -> int:
	if not dev_cd_on() or not st["dev"].has(k):
		return 0
	var now := int(st["turn"]) + (0 if st["phase"] == "program" else 1)
	return maxi(0, int(st["dev"][k]) - now)

func _move(d: Dictionary, z: String, s := "", rel := 0) -> void:
	st["seq"] = int(st["seq"]) + 1
	d["z"] = z
	d["s"] = s
	d["rel"] = rel
	d["q"] = int(st["seq"])
	if z == "res":
		d["v"] = 0

func _roll_values(n: int) -> Array:
	var out := []
	if roller.is_valid():
		for i in n:
			out.append(clampi(int(roller.call()), 1, 6))
		return out
	# generatore dei dadi: dipende solo da seme e turno, separato da quello degli effetti di gara
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("dde:%d:%d" % [int(st["seed"]), int(st["turn"])])
	for i in n:
		out.append(rng.randi_range(1, 6))
	return out

# ---------- inizio turno ----------
## Recupero e lancio. Restituisce cosa è successo, per il diario e le animazioni:
## {ok, released: [id], ion: id o -1, recovered: [id], rolled: [id], agile: id o -1, n}
func begin_turn(turn := -1) -> Dictionary:
	if st["phase"] != "idle":
		return {"ok": false, "error": "Il turno è già in corso"}
	st["turn"] = turn if turn > 0 else int(st["turn"]) + 1
	var t := int(st["turn"])
	var ev := {"ok": true, "released": [], "ion": -1, "recovered": [], "rolled": [], "agile": -1, "n": 0}
	for d in zone("cd"):
		if int(d["rel"]) <= t:
			_move(d, "res")
			ev["released"].append(int(d["id"]))
	if motor() == DiceCatalog.MT_IONICO:
		var still := zone("cd")
		if not still.is_empty():
			_move(still[0], "res")
			ev["ion"] = int(still[0]["id"])
	for d in zone("acc"):
		_move(d, "pool")
		ev["recovered"].append(int(d["id"]))
	var n: int = maxi(0, mini(generation_now(), capacity() - 3 - zone("cd").size() - (ev["recovered"] as Array).size()))
	var res := zone("res")
	res.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
	n = mini(n, res.size())
	var vals := _roll_values(n)
	for i in n:
		_move(res[i], "pool")
		res[i]["v"] = vals[i]
		ev["rolled"].append(int(res[i]["id"]))
	ev["n"] = n
	if motor() == DiceCatalog.MT_AGILE:
		# spareggio: il primo dado più basso nell'ordine del lancio (prima gli accumulati)
		var low := {}
		for d in zone("pool"):
			if low.is_empty() or int(d["v"]) < int(low["v"]):
				low = d
		if not low.is_empty() and int(low["v"]) < 6:
			low["v"] = int(low["v"]) + 1
			ev["agile"] = int(low["id"])
	st["pen"] = 0
	st["phase"] = "program"
	st["last"] = {}
	return ev

# ---------- piano (transazione provvisoria) ----------
static func empty_plan() -> Dictionary:
	return {"drv": {}, "gad": {}, "sto": [], "tgt": {}}

static func plan_ids(plan: Dictionary) -> Array:
	var out := []
	for s in plan.get("drv", {}):
		out.append(int(plan["drv"][s]))
	for k in plan.get("gad", {}):
		for id in plan["gad"][k]:
			out.append(int(id))
	for id in plan.get("sto", []):
		out.append(int(id))
	return out

## Dadi che spendono distribuzione: guida e gadget (l'accumulo è gratuito).
static func plan_used(plan: Dictionary) -> int:
	var n: int = (plan.get("drv", {}) as Dictionary).size()
	for k in plan.get("gad", {}):
		n += (plan["gad"][k] as Array).size()
	return n

## Dove sta il dado nel piano: {} se è libero nel lancio, altrimenti {t: drv|gad|sto, s, k}.
static func plan_where(plan: Dictionary, id: int) -> Dictionary:
	for s in plan.get("drv", {}):
		if int(plan["drv"][s]) == id:
			return {"t": "drv", "s": s}
	for k in plan.get("gad", {}):
		if (plan["gad"][k] as Array).has(id):
			return {"t": "gad", "k": k}
	if (plan.get("sto", []) as Array).has(id):
		return {"t": "sto"}
	return {}

static func plan_remove(plan: Dictionary, id: int) -> Dictionary:
	var p := plan.duplicate(true)
	for s in p["drv"].keys():
		if int(p["drv"][s]) == id:
			p["drv"].erase(s)
	for k in p["gad"].keys():
		(p["gad"][k] as Array).erase(id)
		if (p["gad"][k] as Array).is_empty():
			p["gad"].erase(k)
			p["tgt"].erase(k)
	(p["sto"] as Array).erase(id)
	return p

## Valore che un dado ha sulla guida: il 6 vale 5.
static func drive_value(v: int) -> int:
	return mini(v, 5)

## Le sostituzioni sulla guida sono ammesse? vals: slot -> valore di guida dei dadi nuovi.
## Più slot nello stesso turno: valori uguali. Motori stabili: se si cambiano solo i due
## motori, i valori possono anche essere consecutivi (mai col freno, mai con tre slot).
static func drive_ok(vals: Dictionary, motor_type: int) -> bool:
	if vals.size() < 2:
		return true
	var vs := vals.values()
	var same := true
	for v in vs:
		if int(v) != int(vs[0]):
			same = false
	if same:
		return true
	return motor_type == DiceCatalog.MT_STABILE and vals.size() == 2 and vals.has("L") and vals.has("R") and absi(int(vals["L"]) - int(vals["R"])) == 1

func _drive_vals(plan: Dictionary) -> Dictionary:
	var out := {}
	for s in plan["drv"]:
		out[s] = drive_value(int(die(int(plan["drv"][s])).get("v", 0)))
	return out

## Stato del gadget per l'interfaccia: "none" (non montato), "off" (spento da un EMP),
## "wait" (dispositivo in ricarica, V3), "ready".
func gadget_status(k: String) -> String:
	if not (st["cfg"]["g"] as Array).has(k):
		return "none"
	if (st["off"] as Array).has(k):
		return "off"
	if device_wait(k) > 0:
		return "wait"
	return "ready"

## Perché il dado non può andare lì? "" = può. dest: {t: "drv", s} | {t: "gad", k} | {t: "sto"}.
## Se il dado è già nel piano si considera spostato; uno slot di guida già occupato nel piano
## viene liberato dal dado nuovo.
func why_not(plan: Dictionary, id: int, dest: Dictionary) -> String:
	if st["phase"] != "program":
		return "Si programma solo dopo il lancio"
	var d := die(id)
	if d.is_empty() or d["z"] != "pool":
		return "Questo dado non è nel lancio del turno"
	var p := plan_remove(plan, id)
	var v := int(d["v"])
	match String(dest.get("t", "")):
		"drv":
			var s := String(dest.get("s", ""))
			if not SLOTS.has(s):
				return "Slot di guida sconosciuto"
			p["drv"].erase(s)
			if plan_used(p) + 1 > distribution():
				return "Distribuzione esaurita: %d dadi su %d" % [plan_used(p), distribution()]
			var vals := _drive_vals(p)
			vals[s] = drive_value(v)
			if not drive_ok(vals, motor()):
				if motor() == DiceCatalog.MT_STABILE:
					return "Più slot nello stesso turno: valori uguali, o consecutivi solo sui due motori"
				return "Per cambiare più slot nello stesso turno servono dadi di valore uguale"
			return ""
		"gad":
			var k := String(dest.get("k", ""))
			if not DiceCatalog.GADGETS.has(k):
				return "Gadget sconosciuto"
			var g: Dictionary = DiceCatalog.GADGETS[k]
			match gadget_status(k):
				"none":
					return "%s non è montato su questa navetta" % g["n"]
				"off":
					return "%s è spento dall'EMP per questo turno" % g["n"]
				"wait":
					return "%s: dispositivo in ricarica ancora per %d turni" % [g["n"], device_wait(k)]
			if not (g["f"] as Array).has(v):
				return "%s accetta solo: %s" % [g["n"], DiceCatalog.faces_text(k)]
			var have: int = (p["gad"].get(k, []) as Array).size()
			if have >= int(g["max"]):
				return "%s è già al livello massimo (%d)" % [g["n"], int(g["max"])]
			if plan_used(p) + 1 > distribution():
				return "Distribuzione esaurita: %d dadi su %d" % [plan_used(p), distribution()]
			return ""
		"sto":
			if (p["sto"] as Array).size() >= store_limit():
				return "Accumulatore pieno: tiene %d dado" % store_limit() if store_limit() == 1 else "Accumulatore pieno: tiene %d dadi" % store_limit()
			return ""
	return "Destinazione sconosciuta"

## Aggiunge (o sposta) un dado nel piano: {ok, plan, error}. Il piano passato non viene toccato.
func plan_add(plan: Dictionary, id: int, dest: Dictionary) -> Dictionary:
	var err := why_not(plan, id, dest)
	if err != "":
		return {"ok": false, "plan": plan, "error": err}
	var p := plan_remove(plan, id)
	match String(dest["t"]):
		"drv":
			p["drv"][String(dest["s"])] = id
		"gad":
			var k := String(dest["k"])
			if not p["gad"].has(k):
				p["gad"][k] = []
			(p["gad"][k] as Array).append(id)
		"sto":
			(p["sto"] as Array).append(id)
	return {"ok": true, "plan": p, "error": ""}

## Controllo completo di un piano qualsiasi (anche scritto a mano o arrivato dalla rete).
func validate(plan: Dictionary) -> Dictionary:
	var errors := []
	if st["phase"] != "program":
		return {"ok": false, "errors": ["Si programma solo dopo il lancio"]}
	if not (plan.get("drv") is Dictionary and plan.get("gad") is Dictionary and plan.get("sto") is Array):
		return {"ok": false, "errors": ["Piano malformato"]}
	var seen := {}
	for id in plan_ids(plan):
		if seen.has(id):
			errors.append("Il dado %d è usato due volte" % id)
		seen[id] = true
		var d := die(id)
		if d.is_empty() or d["z"] != "pool":
			errors.append("Il dado %d non è nel lancio del turno" % id)
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	for s in plan["drv"]:
		if not SLOTS.has(s):
			errors.append("Slot di guida sconosciuto: %s" % str(s))
	if plan_used(plan) > distribution():
		errors.append("Troppi dadi assegnati: %d, la distribuzione è %d" % [plan_used(plan), distribution()])
	if errors.is_empty() and not drive_ok(_drive_vals(plan), motor()):
		errors.append("Sostituzioni sulla guida non ammesse: valori diversi")
	for k in plan["gad"]:
		if not DiceCatalog.GADGETS.has(k):
			errors.append("Gadget sconosciuto: %s" % str(k))
			continue
		var g: Dictionary = DiceCatalog.GADGETS[k]
		var ids: Array = plan["gad"][k]
		if ids.is_empty():
			continue
		match gadget_status(k):
			"none":
				errors.append("%s non è montato" % g["n"])
			"off":
				errors.append("%s è spento dall'EMP" % g["n"])
			"wait":
				errors.append("%s: dispositivo in ricarica" % g["n"])
		if ids.size() > int(g["max"]):
			errors.append("%s: livello massimo %d" % [g["n"], int(g["max"])])
		for id in ids:
			if not (g["f"] as Array).has(int(die(int(id))["v"])):
				errors.append("%s non accetta il dado %d" % [g["n"], int(die(int(id))["v"])])
	if (plan["sto"] as Array).size() > store_limit():
		errors.append("Accumulatore: al massimo %d" % store_limit())
	return {"ok": errors.is_empty(), "errors": errors}

## Anteprima del piano, senza toccare lo stato e senza dadi né sorte:
## {L, R, B, base, boost, speed, drift, used, dist, levels: {k: livello}, free: [id liberi nel lancio]}
func preview(plan: Dictionary) -> Dictionary:
	var m := mat()
	if st["phase"] == "program":
		for s in plan.get("drv", {}):
			var d := die(int(plan["drv"][s]))
			if not d.is_empty():
				m[s] = drive_value(int(d["v"]))
	var levels := {}
	if st["phase"] == "program":
		for k in plan.get("gad", {}):
			if not (plan["gad"][k] as Array).is_empty():
				levels[k] = (plan["gad"][k] as Array).size()
	else:
		levels = (st["last"].get("levels", {}) as Dictionary).duplicate()
	var base: int = maxi(0, int(m["L"]) + int(m["R"]) - int(m["B"]))
	var boost := 0
	if base > 0 and levels.has("bo"):
		boost = int(DiceCatalog.BOOST[clampi(int(levels["bo"]), 1, 3) - 1])
	var free := []
	var taken := plan_ids(plan)
	for d in zone("pool"):
		if not taken.has(int(d["id"])):
			free.append(int(d["id"]))
	return {"L": m["L"], "R": m["R"], "B": m["B"], "base": base, "boost": boost, "speed": base + boost,
		"drift": int(m["R"]) - int(m["L"]), "used": plan_used(plan) if st["phase"] == "program" else 0,
		"dist": distribution(), "levels": levels, "free": free}

# ---------- conferma e fine turno ----------
## Conferma atomica: se il piano non è valido lo stato resta identico.
## {ok, errors, mat: {L, R, B}, levels: {k: livello}, tgt: {k: bersaglio}, replaced: [id], speed, drift}
func commit(plan: Dictionary) -> Dictionary:
	var chk := validate(plan)
	if not chk["ok"]:
		return {"ok": false, "errors": chk["errors"]}
	var pv := preview(plan)
	var replaced := []
	for s in plan["drv"]:
		var old := drive_die(String(s))
		var nw := die(int(plan["drv"][s]))
		_move(old, "out", String(s))
		replaced.append(int(old["id"]))
		_move(nw, "drv", String(s))
		nw["v"] = drive_value(int(nw["v"]))
	var t := int(st["turn"])
	for k in plan["gad"]:
		var ids: Array = plan["gad"][k]
		if ids.is_empty():
			continue
		for id in ids:
			_move(die(int(id)), "gad", String(k))
		var dv := int(DiceCatalog.GADGETS[k]["dev"])
		if dev_cd_on() and dv > 0:
			st["dev"][k] = t + dv + 1
	for id in plan["sto"]:
		_move(die(int(id)), "sto")
	var tgt := {}
	for k in plan.get("tgt", {}):
		if (pv["levels"] as Dictionary).has(k):
			tgt[k] = plan["tgt"][k]
	st["last"] = {"levels": pv["levels"], "tgt": tgt}
	st["phase"] = "exec"
	return {"ok": true, "errors": [], "mat": mat(), "levels": pv["levels"], "tgt": tgt, "replaced": replaced,
		"speed": pv["speed"], "drift": pv["drift"]}

## Dissipazione: dadi sostituiti e inutilizzati in riserva, quelli dei gadget in ricarica (o in
## riserva se la ricarica è 0), quelli conservati nell'accumulatore.
## {ok, to_res: [id], to_cd: [{id, rel, c}], to_acc: [id]}
func end_turn() -> Dictionary:
	if st["phase"] != "exec":
		return {"ok": false, "error": "Prima va confermata la programmazione"}
	var t := int(st["turn"])
	var ev := {"ok": true, "to_res": [], "to_cd": [], "to_acc": []}
	for d in zone("gad"):
		var c := int(DiceCatalog.GADGETS[String(d["s"])]["cd"])
		if c > 0:
			_move(d, "cd", String(d["s"]), t + c + 1)
			ev["to_cd"].append({"id": int(d["id"]), "rel": t + c + 1, "c": c})
		else:
			_move(d, "res")
			ev["to_res"].append(int(d["id"]))
	for z in ["out", "pool"]:
		for d in zone(z):
			_move(d, "res")
			ev["to_res"].append(int(d["id"]))
	for d in zone("sto"):
		_move(d, "acc")
		ev["to_acc"].append(int(d["id"]))
	st["off"] = []
	for k in st["dev"].keys():
		if int(st["dev"][k]) <= t + 1:
			st["dev"].erase(k)
	st["phase"] = "idle"
	return ev

# ---------- eventi esterni (gara o laboratorio) ----------
## Danni in mezzi danni (2 = un danno intero). Solo i danni interi tolgono generazione.
func set_damage_half(n: int) -> void:
	st["dmg"] = maxi(0, n)

## Penalità al prossimo lancio (tamponamento, spaccatura, officina nel turno precedente).
func set_penalty(on: bool) -> void:
	st["pen"] = 1 if on else 0

## Gadget spenti per il turno in corso (EMP subìto). Si riaccendono a fine turno.
func set_disabled(keys: Array) -> void:
	var out := []
	for k in keys:
		if DiceCatalog.GADGETS.has(k) and not out.has(k):
			out.append(k)
	st["off"] = out

# ---------- controlli, salvataggio, impronta ----------
## Contabilità: "" se tutto torna, altrimenti il primo errore trovato.
func check() -> String:
	var dice: Array = st["dice"]
	if dice.size() != capacity():
		return "numero di dadi %d diverso dalla capacità %d" % [dice.size(), capacity()]
	var ids := {}
	var slots := {}
	var n := {"res": 0, "drv": 0, "pool": 0, "acc": 0, "cd": 0, "gad": 0, "out": 0, "sto": 0}
	for d in dice:
		var id := int(d["id"])
		if id < 1 or id > capacity() or ids.has(id):
			return "id duplicato o fuori intervallo: %d" % id
		ids[id] = true
		var z := String(d["z"])
		if not n.has(z):
			return "zona sconosciuta: %s" % z
		n[z] += 1
		var v := int(d["v"])
		if z == "res":
			if v != 0:
				return "dado %d in riserva con un valore" % id
		elif v < 1 or v > 6:
			return "dado %d con valore %d" % [id, v]
		if z == "drv":
			if slots.has(d["s"]) or not SLOTS.has(d["s"]) or v > 5:
				return "guida incoerente sul dado %d" % id
			slots[d["s"]] = true
		if z == "cd" and int(d["rel"]) <= int(st["turn"]):
			return "dado %d in ricarica oltre la scadenza" % id
	if n["drv"] != 3:
		return "sulla guida ci sono %d dadi" % n["drv"]
	match String(st["phase"]):
		"idle":
			if n["pool"] + n["gad"] + n["out"] + n["sto"] != 0:
				return "dadi fuori posto a turno chiuso"
			if n["acc"] > store_limit():
				return "accumulatore oltre il limite"
		"program":
			if n["gad"] + n["out"] + n["sto"] + n["acc"] != 0:
				return "dadi fuori posto in programmazione"
		"exec":
			if n["acc"] != 0 or n["sto"] > store_limit():
				return "dadi fuori posto in esecuzione"
		_:
			return "fase sconosciuta"
	return ""

## Quanti dadi per zona (per la contabilità a schermo).
func counts() -> Dictionary:
	var n := {"res": 0, "drv": 0, "pool": 0, "acc": 0, "cd": 0, "gad": 0, "out": 0, "sto": 0}
	for d in st["dice"]:
		n[String(d["z"])] += 1
	return n

func to_json() -> String:
	return JSON.stringify(st, "", true)

func state_hash() -> String:
	return to_json().sha256_text().substr(0, 16)

static func _norm(x):
	if x is float and x == floor(x):
		return int(x)
	if x is Array:
		var a := []
		for e in x:
			a.append(_norm(e))
		return a
	if x is Dictionary:
		var d := {}
		for k in x:
			d[k] = _norm(x[k])
		return d
	return x

## Ricarica uno stato salvato; false se non è uno stato valido (quello attuale resta).
func from_json(s: String) -> bool:
	var d = JSON.parse_string(s)
	if not d is Dictionary or int(d.get("ver", 0)) != VERSION or not d.get("dice") is Array or not d.get("cfg") is Dictionary:
		return false
	var keep := st
	st = _norm(d)
	if check() != "":
		st = keep
		return false
	return true
