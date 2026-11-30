class_name SledGame
extends RefCounted
## Regole di gioco: mazzi, navette, movimento, danni, ordine, CPU.

const NAMES := ["Rosso", "Blu", "Giallo", "Verde", "Viola"]
const COLORS := [Color("cf3a30"), Color("2a9ac0"), Color("e0b020"), Color("5a9e2f"), Color("9a5fe0")]
const SLOTN := {"L": "motore sx", "R": "motore dx", "B": "freno"}

class Player:
	var id := 0
	var seat := 0          # colore/posto scelto nel menu (indice in NAMES e COLORS)
	var name := ""
	var color := Color.WHITE
	var ai := false
	var deck: Array = []
	var hand: Array = []
	var discard: Array = []
	var used: Array = []
	var L := 3
	var R := 3
	var B := 3
	var lc := false
	var rc := false
	var dents := 0
	var half := false          # mezzo danno (variante simultanea): due mezze fanno una intera
	var cell := -1
	var wrecked := false
	var moves := 0
	var slot := -1
	var stalls := 0
	var finish_round := 0      # giro in cui ha tagliato il traguardo (0 = non ancora)
	var gsmart := true         # CPU che sceglie i gadget con la tattica nuova (false = la vecchia, per i confronti)
	var smart := true          # CPU che guarda avanti le caratteristiche fanmade (false = la vecchia, per i confronti)
	# --- Ion Tails: energia e gadget ---
	var energy := 0            # punti gadget rimasti
	var al := {}               # punti investiti nel turno: chiave di GADGETS -> livello; "snt" = bersaglio del cecchino
	var spent := 0             # punti spesi in tutta la gara (statistica)
	var invis_until := 0       # invisibile fino a questo turno compreso (0 = mai)
	# --- Ion Tails: navetta costruita in officina ---
	var ship := {}             # configurazione (ShipBuild)
	var model := -1            # modello 3D (0-4; -1 = quello del colore)
	var max_dents := 4         # danni che regge: uno in più la distrugge
	var hand_max := 5          # carte in mano (danni compresi)
	var curve_mod := 0         # modifica al limite delle curve
	var mounted: Array = []    # gadget montati
	var motor := 0             # tipo di motori (ShipBuild.MOTOR_TYPES)

var course: Course
var players: Array = []
var round_n := 1
var order: Array = []
var oi := 0
var log_text := ""
var over := false
var results: Array = []
var saplings := {}          # massi ancora in pista
# registrazione per il replay: history[giro-1] = [{pid, path: [partenza, ...], dents, wrecked, sap}]
var history: Array = []
var start_record := {}
var initial_saplings := {}
## Sabbia ancora intatta: la prima navetta che ci passa la spazza via (come gli massi)
var fresh := {}
var initial_fresh := {}
var last_fx := {}
var last_snow := []         # sabbia spazzata dall'ultima mossa, per il replay           # effetti dell'ultima mossa, per il replay
## Generatore casuale della partita: tutti i mescolamenti passano da qui. Online ogni dispositivo
## parte dallo stesso seme, quindi i mazzi restano identici ovunque senza doverli trasmettere.
var rng := RandomNumberGenerator.new()
## Variante: tutti programmano la mossa, poi le navette si muovono insieme.
## Le rotte si calcolano senza tener conto delle altre navette; i conflitti si risolvono dopo.
var simultaneous := false

# ---------- Ion Tails: punti gadget ----------
## Regole aggiuntive: a inizio gara ogni navetta riceve una scorta di punti in base alla
## lunghezza della pista (BUDGET_DIV passi per punto). A ogni turno ognuno decide in segreto
## quanti punti investire (da 0 a MAX_LEVEL) in attacchi, difese e movimento.
var energy_on := true
const BUDGET_DIV := 4.0
const BUDGET_MAX := 12     # sulle piste lunghe non di più: troppi colpi distruggono le navette
const MAX_LEVEL := 3
## chiave -> [nome, categoria, descrizione per livello]
const GADGETS := {
	"sn": ["Cecchino", "Attacchi", "spara alla navetta scelta quando finisce la mossa (mira 55% con 1 punto, 80% con 2, 95% con 3); sbaglia più spesso se il bersaglio va veloce o sta lontano dalle pareti. Mezzo danno; con 3 punti il colpo fa un danno intero"],
	"mi": ["Mine", "Attacchi", "una mina (1 punto), due (2) o tre (3) sulle caselle che ti lasci dietro: chi ci passa prende mezzo danno"],
	"ms": ["Missile", "Attacchi", "a fine mossa spara dritto davanti nella tua corsia: gittata 5 caselle (1 punto), 7 (2) o 10 (3). Mezzo danno"],
	"em": ["Impulso EMP", "Attacchi", "a fine mossa spegne per il resto del turno scudo, CME, radar, esca e campo di distorsione delle navette entro 1 casella (1 punto), 2 (2) o 3 (3)"],
	"sc": ["Scia di sabbia", "Attacchi", "dietro di te restano cumuli di sabbia a cono (costa 2 punti di velocità entrarci): 1 punto = la casella dietro di te; 2 = anche le 3 della fila dietro; 3 = anche le 5 della terza fila"],
	"rf": ["Raffica ionica", "Attacchi", "a fine mossa colpisce 1 (1 punto), 2 (2) o 3 (3) navette davanti a te entro 6 caselle, mezzo danno ciascuna; contro lo scudo è del tutto inutile"],
	"sh": ["Scudo", "Difese", "toglie il 40% (1 punto), l'80% (2) o tutta (3) la mira dei cecchini; i missili da dietro li ferma il 20%, 40% o 60% delle volte; annulla la raffica ionica"],
	"ra": ["Radar", "Difese", "rivela le mine fino a 6 caselle davanti a te (1 punto), 12 (2) o 24 (3), e quelle appena dietro; vede anche le navette invisibili in quel raggio"],
	"cm": ["CME", "Difese", "contromisure contro i missili: con 1 punto il missile cambia di una corsia (verso un'altra navetta se ce n'è una a tiro, altrimenti a caso); con 2 di al massimo due corsie; con 3 esplode e fa mezzo danno a chi l'ha sparato"],
	"ec": ["Esca olografica", "Difese", "un tuo doppione ghost compare in una casella libera accanto a te: il primo missile che ti arriva colpisce l'esca (1 punto); con 2 punti anche i cecchini mirano all'esca; con 3 l'esca regge due missili"],
	"nb": ["Nanobot", "Difese", "a fine mossa riparano mezzo danno (1 punto), un danno intero (2) o un danno e mezzo (3)"],
	"an": ["Campo di distorsione", "Difese", "per questo turno arpione e onda d'urto non ti spostano (1 punto); con 2 punti nemmeno il deflettore inerziale; con 3 l'EMP non spegne le tue difese"],
	"bo": ["Postbruciatore", "Movimento", "+2 alla velocità di questa mossa (1 punto), +3 (2) o +4 (3); conta anche per i limiti delle curve"],
	"ho": ["Arpione", "Movimento", "appena tutti hanno scelto aggancia la navetta più vicina davanti a te (fino a 6 passi): con 1 punto la tira indietro di 2 caselle; con 2 punti anche la tua navetta avanza di 2; con 3 vi scambiate di posto"],
	"bl": ["Onda d'urto", "Movimento", "a fine turno, dopo che tutti hanno mosso, un'onda dalla tua casella spinge di una corsia, lontano da te, tutte le navette entro 1 casella (1 punto), 2 (2) o 3 (3); chi sbatte contro il bordo prende mezzo danno"],
	"st": ["Stabilizzatori", "Movimento", "+1, +2 o +3 al limite delle curve in questa mossa"],
	"sa": ["Salto gravitazionale", "Movimento", "in questa mossa scavalchi le altre navette (1 punto); con 2 punti salti anche sopra le mine; con 3 la sabbia non ti rallenta"],
	"df": ["Deflettore inerziale", "Movimento", "1 punto: se urti un'altra navetta rimbalzi morbido, senza danni; 2: anche contro i bordi; 3: come 2, e l'altra navetta viene spostata di una corsia e prende un danno"],
}
const GADGET_ORDER := ["sn", "mi", "ms", "em", "sc", "rf", "sh", "ra", "cm", "ec", "nb", "an", "bo", "ho", "bl", "st", "sa", "df"]
## Livello massimo diverso da MAX_LEVEL
const LEVEL_CAP := {}
const CATEGORIES := ["Attacchi", "Difese", "Movimento"]
var mines := {}            # casella -> id della navetta che l'ha sganciata
var smoke := {}            # (non più usato: resta per compatibilità con l'interfaccia)
var budget := 0            # punti gadget di ogni navetta a inizio gara

## Mescola un elenco con il generatore della partita (al posto di Array.shuffle, che usa quello globale).
func shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t

## seed_value 0 = partita qualunque; online tutti usano il seme scelto da chi ha creato la stanza.
func setup(c: Course, ai_flags: Array, seed_value := 0, ships := {}) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	course = c
	players.clear()
	# ai_flags: un valore per colore; -1 (o null) = colore non in gara
	for i in ai_flags.size():
		var f = ai_flags[i]
		if f == null or (typeof(f) != TYPE_BOOL and int(f) < 0):
			continue
		var p := Player.new()
		p.id = players.size()
		p.seat = i
		p.name = NAMES[i]
		p.color = COLORS[i]
		p.ai = bool(f)
		apply_ship(p, ships.get(str(i), ships.get(i, {})))
		p.deck = make_deck(ShipBuild.deck_counts(p.ship))
		players.append(p)
	round_n = 1
	over = false
	results = []
	order = []
	saplings = {}
	for id in c.saplings:
		saplings[id] = true
	initial_saplings = saplings.duplicate()
	fresh = c.fresh.duplicate()
	initial_fresh = fresh.duplicate()
	history = []
	start_record = {}
	oi = 0
	mines = {}
	smoke = {}
	budget = budget_for(c)
	for p in players:
		p.energy = clampi(budget + ShipBuild.battery(p.ship), 0, BUDGET_MAX + 3)

## La navetta dell'officina (configurazione già controllata o da controllare).
func apply_ship(p: Player, cfg) -> void:
	var c: Dictionary = ShipBuild.sanitize(cfg) if cfg is Dictionary else ShipBuild.standard()
	p.ship = c
	p.model = int(c.get("model", -1))
	p.max_dents = ShipBuild.max_dents(c)
	p.hand_max = ShipBuild.hand_max(c)
	p.curve_mod = ShipBuild.curve_mod(c)
	p.mounted = (c.get("g", []) as Array).duplicate()
	p.motor = ShipBuild.motor(c)

func make_deck(counts: Array = [4, 4, 4, 4, 4]) -> Array:
	var d := []
	for v in range(1, 6):
		for k in int(counts[v - 1]):
			d.append(v)
	shuffle(d)
	return d

func cell(id: int) -> Dictionary:
	return course.cells[id]

func hand_size(p: Player) -> int:
	return p.hand.size() + dent_cards(p)

## Carte di danno che occupano posto in mano: lo scafo pesante ne regge una senza perdere carte.
func dent_cards(p: Player) -> int:
	return max(0, p.dents - max(0, p.max_dents - 4))

## Troppe carte in mano (danni compresi): bisogna scartare.
func over_hand(p: Player) -> int:
	return max(0, hand_size(p) - p.hand_max)

# ---------- partenza ----------
func free_slots() -> Array:
	var out := []
	for k in 5:
		var taken := false
		for p in players:
			if p.slot == k:
				taken = true
		if not taken:
			out.append(k)
	return out

func take_slot(p: Player, k: int) -> void:
	p.slot = k
	p.cell = course.start_cells[k]

func deal_all() -> void:
	for p in players:
		start_record[p.id] = p.cell
	for p in players:
		var n: int = p.hand_max
		if p.slot == 3: n += 1
		if p.slot == 4: n += 2
		for k in n:
			p.hand.append(p.deck.pop_back())
		p.hand.sort()

# ---------- ordine di gara ----------
func prog_key(p: Player) -> float:
	var c := cell(p.cell)
	var nc := course.next_corner(c["piece"])
	var side: float = clamp(float(c["lat"]) / course.lane_w, -2.5, 2.5)
	var tb := 2.5 - side          # verso sinistra = interno
	if not nc.is_empty() and nc["turn"] == "R":
		tb = 2.5 + side
	return floor(float(c["s"]) / (course.cell_len * 0.3)) * 10.0 + tb

func race_order() -> Array:
	var arr := []
	for p in players:
		if not p.wrecked and p.cell >= 0:
			arr.append(p)
	arr.sort_custom(func(a, b): return prog_key(a) > prog_key(b))
	return arr

func rank_of(p: Player) -> int:
	return race_order().find(p) + 1

func is_finished(p: Player) -> bool:
	return not p.wrecked and p.cell >= 0 and int(cell(p.cell)["piece"]) >= course.finish_piece

# ---------- carte ----------
func add_dent(p: Player, n: int) -> void:
	for i in n:
		if p.dents >= p.max_dents:
			if is_finished(p):
				continue
			p.wrecked = true
			p.cell = -1
			return
		p.dents += 1

## Mezzo danno: la seconda mezza diventa un danno intera.
func add_half_dent(p: Player) -> void:
	if p.half:
		p.half = false
		add_dent(p, 1)
	else:
		p.half = true

func draw_up(p: Player) -> void:
	while hand_size(p) < p.hand_max:
		if p.deck.is_empty():
			p.deck = p.discard + p.used
			p.discard = []
			p.used = []
			shuffle(p.deck)
			if p.deck.is_empty():
				break
		p.hand.append(p.deck.pop_back())
	p.hand.sort()

func mat_after(p: Player, pend: Array) -> Dictionary:
	var m := {"L": p.L, "R": p.R, "B": p.B}
	for x in pend:
		m[x["slot"]] = x["v"]
	var xs := speed_extra(p)
	match p.motor:
		3:  # potenti: spinta in più con i motori pari
			if int(m["L"]) == int(m["R"]):
				xs += 1
	if xs != 0:
		m["X"] = xs
	if p.motor == 3 and int(m["L"]) != int(m["R"]):
		m["DR"] = -1  # potenti: con i motori diversi la deriva cresce
	return m

func commit_play(p: Player, pend: Array) -> void:
	for x in pend:
		var v: int = x["v"]
		p.hand.erase(v)
		match String(x["slot"]):
			"L":
				if p.lc: p.used.append(p.L)
				p.L = v
				p.lc = true
			"R":
				if p.rc: p.used.append(p.R)
				p.R = v
				p.rc = true
			_:
				p.discard.append(v)
				p.B = v

# ---------- movimento ----------
## Tutti gli esiti possibili del movimento: ogni passo è "avanti" (oltre una linea blu)
## o "deriva" (avanti in diagonale oltre una linea nera); dove la rete offre più
## caselle si esplorano tutte. Gli esiti sono raggruppati per casella d'arrivo.
## Segmenti fanmade: chi parte in salita perde UP_LOSS punti di velocità (come un freno in più);
## chi parte in discesa guadagna 1 punto ogni DOWN_PER (3 → 4, 6 → 8, 9 → 12); la sabbia
## costa 2 punti per casella; sul vetro chi
## entra derivando continua a derivare e a fine movimento scivola avanti di una casella;
## il vento sposta di una corsia ogni 2 caselle percorse; l'officina ripara un danno.
const UP_LOSS := 3
const DOWN_PER := 3

## Motori − retrorazzi, più gadget (postbruciatore, arpione), scia ionica e rallentamento da
## arpione (chiave "X" della plancia). Chi frena fino a fermarsi resta fermo.
func base_speed(m: Dictionary) -> int:
	var sp: int = m["L"] + m["R"] - m["B"]
	if sp > 0:
		sp = max(sp + int(m.get("X", 0)), 0)
	return sp

## Velocità con la plancia m partendo dalla casella cell: motori − retrorazzi, poi la pendenza.
func effective_speed(cell_id: int, m: Dictionary) -> int:
	var speed: int = base_speed(m)
	match course.slope_of(cell_id) if cell_id >= 0 else "":
		"up":
			speed -= UP_LOSS
		"down":
			if speed > 0:
				speed += speed / DOWN_PER
	if cell_id >= 0:
		speed += course.wind_speed_of(cell_id)
	return max(speed, 0)

## Deriva con la plancia m partendo dalla casella cell: motore destro − motore sinistro, più il vento
## della tessera (WIND_PUSH corsie nel suo verso). Positiva = a destra.
const WIND_PUSH := 1
func effective_drift(cell_id: int, m: Dictionary) -> int:
	var d: int = m["R"] - m["L"]
	if m.has("DR") and d != 0:
		d = signi(d) * max(0, abs(d) - int(m["DR"]))
	if cell_id >= 0:
		d += course.wind_of(cell_id) * WIND_PUSH
	return d

func compute_outs(p: Player, m: Dictionary, all_paths := false) -> Array:
	var base: int = max(base_speed(m), 0)
	var speed: int = effective_speed(p.cell, m)
	var drift: int = effective_drift(p.cell, m)
	var wind_d: int = drift - effective_drift(-1, m)
	var slope_delta: int = speed - base
	if speed <= 0:
		return [{"path": [], "end": p.cell, "dents": 0, "corner_dents": 0, "crash": "", "bonus": false, "bonus_n": 0, "speed": 0, "sap": []}]
	var dir := signi(drift)
	var k: int = min(abs(drift), speed)
	var occ := {}
	for q in ([] if simultaneous else players):
		# le navette già arrivate restano parcheggiate oltre la linea ma non ostacolano chi arriva dopo
		if q != p and not q.wrecked and q.cell >= 0 and q.finish_round == 0:
			occ[q.cell] = true
	var res := []
	# salto gravitazionale: le altre navette non fermano (ma non si arriva su una casella occupata)
	var occ_end := {}
	if level(p.al, "sa") > 0:
		occ_end = occ
		occ = {}
	var up0: bool = course.slope_of(p.cell) == "up"
	_curve_mod = p.curve_mod + level(p.al, "st")
	_sand_free = level(p.al, "sa") >= 3
	_dfs(p.cell, speed, k, dir, speed, occ, [], 0, res, 0, [], up0, "")
	# motori stabili: si può anche derivare di una corsia in meno
	if p.motor == 1 and k > 0:
		_dfs(p.cell, speed, k - 1, dir, speed, occ, [], 0, res, 0, [], up0, "")
	if drift == 0 and m["L"] == m["R"] and p.moves > 0:
		var b := rank_of(p)
		_dfs(p.cell, speed + b, 0, 0, speed + b, occ, [], 0, res, b, [], up0, "")
	if not occ_end.is_empty():
		var keep := res.filter(func(r): return not occ_end.has(int(r["end"])))
		if keep.is_empty():
			# nessun arrivo libero scavalcando: si muove come al solito
			res = []
			_dfs(p.cell, speed, k, dir, speed, occ_end, [], 0, res, 0, [], up0, "")
			occ = occ_end
		else:
			res = keep
	for r in res:
		r["from"] = p.cell
		_post_move(r, occ)
		if slope_delta != 0:
			r["slope"] = slope_delta
		if wind_d != 0:
			r["wind"] = wind_d
		if course.wind_speed_of(p.cell) != 0:
			r["wind_speed"] = course.wind_speed_of(p.cell)
	# mine viste col radar: la rotta le evita quando può (e la CPU ne tiene conto)
	if int(p.al.get("ra", 0)) > 0:
		for r in res:
			var km := 0
			for t in r["path"]:
				if sees_mine(p, int(t)) and int(mines[t]) != p.id:
					km += 1
			r["km"] = km
	if all_paths:
		return res
	var best := {}
	for r in res:
		var sc: float = (r["dents"] + int(r.get("km", 0))) * 10.0 + (3.0 if r["crash"] == "sled" else 0.0) + (0.5 if r["bonus"] else 0.0)
		r["_sc"] = sc
		if not best.has(r["end"]) or sc < best[r["end"]]["_sc"]:
			best[r["end"]] = r
	return best.values()

var _sand_free := false
var _curve_mod := 0        # limite delle curve della navetta che si sta calcolando

func _out(path: Array, end: int, crash: String, cd: int, total: int, bonus_n: int, sap: Array) -> Dictionary:
	return {"path": path, "end": end, "crash": crash, "corner_dents": cd, "sap": sap,
		"dents": cd + sap.size() + (1 if crash == "edge" else 0), "bonus": bonus_n > 0, "bonus_n": bonus_n, "speed": total}

func _dfs(cur: int, steps: int, drifts: int, dir: int, total: int, occ: Dictionary, path: Array, cd: int, res: Array, bonus_n: int, sap: Array, up := false, last := "") -> void:
	if res.size() > 20000:
		return
	if steps == 0:
		res.append(_out(path, cur, "", cd, total, bonus_n, sap))
		return
	var c := cell(cur)
	var kinds := []
	if course.has_mod(cur, "ice") and last == "d" and drifts > 0:
		# sul vetro la deriva non si ferma: chi ci entra derivando continua a derivare
		kinds = ["d"]
	else:
		if drifts < steps:
			kinds.append("f")
		if drifts > 0:
			kinds.append("d")
	for kind in kinds:
		var targets: Array = c["fwd"] if kind == "f" else (c["dr"] if dir > 0 else c["dl"])
		var nd: int = drifts - (1 if kind == "d" else 0)
		if targets.is_empty():
			var crash := "end" if (kind == "f" and course.is_last_piece(c["piece"])) else "edge"
			var r := _out(path, cur, crash, cd, total, bonus_n, sap)
			var hv := course.heading(cur)
			if kind == "d":
				hv = (hv + Vector2(-hv.y, hv.x) * float(dir)).normalized()
			r["hit_dir"] = hv
			res.append(r)
			continue
		for t in targets:
			if occ.has(t):
				var r2 := _out(path, cur, "sled", cd, total, bonus_n, sap)
				r2["hit_dir"] = (cell(t)["pos"] - c["pos"]).normalized()
				r2["hit_cell"] = t
				res.append(r2)
				continue
			var cost := 2 if (fresh.has(t) and not _sand_free) else 1
			var up2: bool = up or course.slope_of(t) == "up"
			if cost > steps:
				# non ci entra: sabbia troppo profonda per i punti rimasti
				var r3 := _out(path, cur, "", cd, total, bonus_n, sap)
				r3["stopped"] = "fresh"
				res.append(r3)
				continue
			var cd2: int = cd + course.limit_dents(c["piece"], cell(t)["piece"], total - _curve_mod) + course.leap_dents(cur, t, total)
			var p2 := path.duplicate()
			p2.append(t)
			var s2 := sap
			if saplings.has(t):
				s2 = sap.duplicate()
				s2.append(t)
			_dfs(t, steps - cost, nd if cost == 1 else min(nd, steps - cost), dir, total, occ, p2, cd2, res, bonus_n, s2, up2, kind)

## Variante simultanea: dalle mosse programmate (pid -> {pend, o}) ricava gli esiti reali.
## Le navette si muovono insieme per tutta la durata del giro: chi ha n caselle da fare entra
## nella casella k al tempo k/n. Due navette non possono stare nella stessa casella nello stesso
## momento. Si decide in quest'ordine: prima chi resta ferma (non può spostarsi), poi chi va più
## veloce, a parità chi era più avanti a inizio giro. Ognuna, se può, sceglie fra le rotte
## equivalenti (stessa casella d'arrivo, stessa velocità, non più danni) una che non tocca
## nessuno; se non c'è, si ferma prima del contatto e prende mezzo danno.
## Gli massi li travolge chi ci passa per primo.
func resolve_simultaneous(progs: Dictionary) -> Array:
	var list := []
	for p in race_order():
		if racing(p) and progs.has(p.id):
			list.append(p)
	var rank := {}
	for i in list.size():
		rank[list[i].id] = i
	var cands := {}
	for p in list:
		var o0: Dictionary = progs[p.id]["o"]
		var lst := [o0]
		if not (o0["path"] as Array).is_empty():
			var m := mat_after(p, progs[p.id]["pend"])
			for o in compute_outs(p, m, true):
				if lst.size() >= 60:
					break
				if int(o["end"]) == int(o0["end"]) and int(o["speed"]) == int(o0["speed"]) and o["bonus"] == o0["bonus"] \
						and int(o["dents"]) <= int(o0["dents"]) and str(o["path"]) != str(o0["path"]) and String(o["crash"]) == String(o0["crash"]):
					lst.append(o)
		cands[p.id] = lst
	var prio := list.duplicate()
	prio.sort_custom(func(a, b):
		var sa: int = 1000 if (progs[a.id]["o"]["path"] as Array).is_empty() else int(progs[a.id]["o"]["speed"])
		var sb: int = 1000 if (progs[b.id]["o"]["path"] as Array).is_empty() else int(progs[b.id]["o"]["speed"])
		if sa != sb:
			return sa > sb
		return rank[a.id] < rank[b.id])
	var fixed := []          # [{cell, a, b, pid}]
	var done := {}
	for p in prio:
		var lst: Array = cands[p.id]
		var o0: Dictionary = lst[0]
		var n: int = max((o0["path"] as Array).size(), 1)
		var best = null
		var best_sc := INF
		for i in lst.size():
			var o: Dictionary = lst[i]
			var tl := _timeline(p.id, [p.cell] + o["path"], n, (o["path"] as Array).size())
			if _clash(tl, fixed) >= 0:
				continue
			# a parità, meglio non intralciare le rotte di chi deve ancora decidere
			var sc := 0.0 if i == 0 else 0.25
			for q in prio:
				if q != p and not done.has(q.id):
					var qo: Dictionary = progs[q.id]["o"]
					var qn: int = max((qo["path"] as Array).size(), 1)
					if _clash(_timeline(q.id, [q.cell] + qo["path"], qn, (qo["path"] as Array).size()), tl) >= 0:
						sc += 1.0
			if sc < best_sc:
				best_sc = sc
				best = o
		var o_use: Dictionary
		var half := false
		var yield_pid := -1
		var hit := -1
		if best != null:
			o_use = (best as Dictionary).duplicate(true)
		else:
			o_use = o0.duplicate(true)
			var full: Array = [p.cell] + o_use["path"]
			var k: int = full.size() - 1
			while k > 0:
				var c := _clash(_timeline(p.id, full, n, k), fixed)
				if c < 0:
					break
				if k == full.size() - 1 or yield_pid < 0:
					yield_pid = int(fixed[c]["pid"])
				k -= 1
			hit = full[k + 1] if k + 1 < full.size() else -1
			o_use["path"] = full.slice(1, k + 1)
			half = true
		var path: Array = o_use["path"]
		var total := int(o_use["speed"])
		var cd := 0
		var prev: int = p.cell
		for t in path:
			cd += course.limit_dents(cell(prev)["piece"], cell(t)["piece"], total - p.curve_mod - level(p.al, "st")) + course.leap_dents(prev, t, total)
			prev = t
		o_use["end"] = p.cell if path.is_empty() else path[path.size() - 1]
		o_use["from"] = p.cell
		o_use["corner_dents"] = cd
		o_use["half"] = half
		o_use["n"] = n
		if half:
			o_use["crash"] = "bump"
			if hit >= 0:
				o_use["hit_cell"] = hit
				o_use["hit_dir"] = (cell(hit)["pos"] - cell(o_use["end"])["pos"]).normalized()
			if yield_pid >= 0:
				o_use["yield_to"] = players[yield_pid].name
		fixed.append_array(_timeline(p.id, [p.cell] + path, n, path.size()))
		done[p.id] = {"p": p, "pend": progs[p.id]["pend"], "o": o_use, "start": p.cell, "n": n}
	# massi: li prende chi ci arriva per primo
	var first := {}
	for pid in done:
		var x: Dictionary = done[pid]
		var pth: Array = x["o"]["path"]
		for k in pth.size():
			var t: int = pth[k]
			if saplings.has(t):
				var tm: float = float(k + 1) / float(x["n"])
				if not first.has(t) or tm < first[t][0] or (tm == first[t][0] and rank[pid] < rank[first[t][1]]):
					first[t] = [tm, pid]
	var plan := []
	for p in list:
		var x: Dictionary = done[p.id]
		var o: Dictionary = x["o"]
		var sap := []
		for t in o["path"]:
			if first.has(t) and int(first[t][1]) == p.id:
				sap.append(t)
		o["sap"] = sap
		o["dents"] = int(o["corner_dents"]) + sap.size() + (1 if String(o["crash"]) == "edge" else 0)
		plan.append(x)
	return plan

## Occupazione nel tempo (giro da 0 a 1): la navetta entra nella casella k di full al tempo k/n
## e la lascia quando entra nella successiva; nell'ultima casella raggiunta (stop) resta per sempre.
## La casella di partenza si libera subito, tranne per chi non si muove.
func _timeline(pid: int, full: Array, n: int, stop: int) -> Array:
	var tl := []
	if stop <= 0:
		tl.append({"cell": full[0], "a": 0.0, "b": INF, "pid": pid})
		return tl
	for k in range(1, stop + 1):
		var a := float(k) / float(n)
		var b: float = INF if k == stop else float(k + 1) / float(n)
		tl.append({"cell": full[k], "a": a, "b": b, "pid": pid})
	return tl

## Indice in other del primo intervallo che si sovrappone a tl (stessa casella, stesso momento), o -1.
func _clash(tl: Array, other: Array) -> int:
	for x in tl:
		for i in other.size():
			var y: Dictionary = other[i]
			if int(y["cell"]) == int(x["cell"]) and max(float(x["a"]), float(y["a"])) < min(float(x["b"]), float(y["b"])) - 0.000001:
				return i
	return -1

## Dopo il movimento scelto: scivolata sul vetro e spinta del vento.
func _post_move(r: Dictionary, occ: Dictionary) -> void:
	if String(r["crash"]) != "":
		return
	var path: Array = (r["path"] as Array).duplicate()
	if path.is_empty():
		return
	var end: int = r["end"]
	var sap: Array = (r["sap"] as Array).duplicate()
	# vetro: a fine movimento si scivola avanti di una casella
	if course.has_mod(end, "ice"):
		var fw: Array = cell(end)["fwd"]
		if not fw.is_empty():
			var h := course.heading(end)
			var t: int = fw[0]
			for f in fw:
				if (cell(f)["pos"] - cell(end)["pos"]).normalized().dot(h) > (cell(t)["pos"] - cell(end)["pos"]).normalized().dot(h):
					t = f
			if occ.has(t):
				r["crash"] = "sled"
				r["hit_cell"] = t
				r["hit_dir"] = (cell(t)["pos"] - cell(end)["pos"]).normalized()
			else:
				path.append(t)
				end = t
				r["ice"] = true
				if saplings.has(t) and not sap.has(t):
					sap.append(t)
	r["path"] = path
	r["end"] = end
	r["sap"] = sap
	r["dents"] = int(r["corner_dents"]) + sap.size() + (1 if String(r["crash"]) == "edge" else 0)

func describe(pend: Array, o: Dictionary, m: Dictionary) -> String:
	var v: int = pend[0]["v"]
	var where := []
	for x in pend:
		where.append(SLOTN[x["slot"]])
	var s := ""
	if pend.size() > 1:
		s = "%d carte da %d su %s" % [pend.size(), v, " e ".join(where)]
	else:
		s = "una carta da %d su %s" % [v, where[0]]
	s += ", velocità %d" % o["speed"]
	if o["bonus"]:
		s += " (bonus +%d)" % o["bonus_n"]
	var d: int = m["R"] - m["L"]
	if d != 0:
		s += ", deriva %d a %s" % [abs(d), "destra" if d > 0 else "sinistra"]
	return s

## Dopo il movimento. Restituisce true se un umano deve scartare carte.
func after_move(p: Player, o: Dictionary) -> bool:
	p.moves += 1
	p.stalls = p.stalls + 1 if (o["path"] as Array).is_empty() else 0
	var msgs := []
	var corner_only: int = int(o["corner_dents"]) - _leap_part(o)
	var agile_half := false
	if corner_only > 0:
		if p.motor == 2:
			# motori agili: il primo danno della curva è solo mezzo
			agile_half = true
			o["dents"] = int(o["dents"]) - 1
			msgs.append("curva presa troppo forte (+%s, motori agili)" % ("½" if corner_only == 1 else "%d½" % (corner_only - 1)))
		else:
			msgs.append("curva presa troppo forte (+%d)" % corner_only)
	if _leap_part(o) > 0:
		msgs.append("salto troppo lento (+%d)" % _leap_part(o))
	var in_crev: bool = course.crevasse.has(int(o["end"]))
	var sd := int(o.get("slope", 0))
	if sd < 0:
		msgs.append("la salita la rallenta (%d)" % sd)
	elif sd > 0:
		msgs.append("in discesa prende velocità (+%d)" % sd)
	match String(o.get("stopped", "")):
		"fresh":
			msgs.append("si pianta nella sabbia")
	if o.get("ice", false):
		msgs.append("scivola sul vetro")
	if int(o.get("wind", 0)) != 0:
		msgs.append("la tempesta di sabbia la spinge %s (%d)" % ["a destra" if int(o["wind"]) > 0 else "a sinistra", abs(int(o["wind"]))])
	if int(o.get("wind_speed", 0)) != 0:
		msgs.append("tempesta %s (%+d)" % ["a favore" if int(o["wind_speed"]) > 0 else "contraria", int(o["wind_speed"])])
	if in_crev:
		msgs.append("si ferma nella spaccatura e non pesca")
	var swept := []
	for t in o["path"]:
		if fresh.has(t):
			swept.append(t)
			fresh.erase(t)
	if swept.size() > 0:
		msgs.append("spazza via la sabbia")
	o["snow"] = swept
	last_snow = swept.duplicate()
	var sap: Array = o.get("sap", [])
	if sap.size() > 0:
		msgs.append("travolge %s (+%d)" % ["un masso" if sap.size() == 1 else "%d massi" % sap.size(), sap.size()])
		for t in sap:
			saplings.erase(t)
	if energy_on:
		_gadgets_after_move(p, o, msgs)
	if o["crash"] == "edge":
		msgs.append("urta il bordo (+1)")
	if o["crash"] == "sled":
		msgs.append("tampona e non pesca")
	if o.get("half", false):
		msgs.append("frena per non urtare %s (+½)" % String(o.get("yield_to", "un'altra navetta")))
	if o["dents"] > 0:
		add_dent(p, o["dents"])
	if o.get("half", false) and not p.wrecked:
		add_half_dent(p)
	if agile_half and not p.wrecked:
		add_half_dent(p)
	for i in int(o.get("ghalf", 0)):
		if not p.wrecked:
			add_half_dent(p)
	var nb := level(p.al, "nb") if energy_on else 0
	if nb > 0 and not p.wrecked and (p.dents > 0 or p.half):
		var units: int = p.dents * 2 + (1 if p.half else 0) - nb
		units = max(units, 0)
		p.dents = units / 2
		p.half = units % 2 == 1
		msgs.append("i nanobot riparano %s" % ("mezzo danno" if nb == 1 else ("un danno" if nb == 2 else "un danno e mezzo")))
		if o.has("gfx"):
			(o["gfx"] as Array).append({"k": "pop", "pid": p.id, "t": "NANOBOT: RIPARATA", "c": "good"})
	if p.wrecked:
		msgs.append("la navetta va in pezzi!")
	elif is_finished(p) and p.finish_round == 0:
		p.finish_round = round_n
		var n := 0
		for q in players:
			if q.finish_round > 0: n += 1
		msgs.append("taglia il traguardo! (%d° ad arrivare)" % n)
	if not msgs.is_empty():
		log_text += " — " + "; ".join(msgs)
	if p.wrecked:
		return false
	# officina: chi ci si ferma ripara metà dei danni (arrotondando a suo favore), ma non pesca
	var repaired := false
	if course.huts.has(int(o["end"])) and String(o["crash"]) == "" and (p.dents > 0 or p.half):
		var units := p.dents * 2 + (1 if p.half else 0)      # in mezzi danni
		var left := units / 2
		p.dents = left / 2
		p.half = left % 2 == 1
		repaired = true
		log_text += " — si ripara all'officina (metà dei danni, non pesca)"
	if o["crash"] != "sled" and not in_crev and not repaired:
		draw_up(p)
	if over_hand(p) > 0 and not p.hand.is_empty():
		if p.ai:
			ai_discard(p)
		else:
			return true
	return false

## Parte deli danni dovuta al salto (calcolata lungo il percorso dell'esito).
func _leap_part(o: Dictionary) -> int:
	var d := 0
	var prev: int = o.get("from", -1)
	for t in o["path"]:
		if prev >= 0:
			d += course.leap_dents(prev, t, int(o["speed"]))
		prev = t
	return d

## Registra la mossa appena fatta (chiamata dopo after_move).
func record(p: Player, start_cell: int, path: Array, sap: Array, gfx: Array = []) -> void:
	while history.size() < round_n:
		history.append([])
	var full := [start_cell]
	full.append_array(path)
	history[round_n - 1].append({"pid": p.id, "path": full, "dents": p.dents, "wrecked": p.wrecked,
		"end": p.cell, "sap": sap.duplicate(), "snow": last_snow.duplicate(), "fx": last_fx.duplicate(),
		"gfx": gfx.duplicate(true), "half": p.half, "L": p.L, "R": p.R})
	last_snow = []
	last_fx = {}

## Una navetta ancora in corsa: non distrutta e non ancora oltre il traguardo.
func racing(p: Player) -> bool:
	return not p.wrecked and p.finish_round == 0

## La gara finisce quando tutte le navette rimaste hanno tagliato il traguardo.
func check_round_end() -> bool:
	var left := 0
	for p in players:
		if racing(p):
			left += 1
	if left == 0 or round_n >= 100:
		_game_over()
		return true
	round_n += 1
	return false

func _game_over() -> void:
	over = true
	var fin := []
	var notf := []
	var wr := []
	for p in players:
		if p.wrecked: wr.append(p)
		elif is_finished(p): fin.append(p)
		else: notf.append(p)
	var by_key := func(a, b): return prog_key(a) > prog_key(b)
	# prima chi ha tagliato il traguardo in un giro precedente, poi chi è più lontano oltre la linea
	fin.sort_custom(func(a, b):
		if a.finish_round != b.finish_round:
			return a.finish_round < b.finish_round
		return prog_key(a) > prog_key(b))
	notf.sort_custom(by_key)
	results = []
	for p in fin:
		var past := int(floor((float(cell(p.cell)["s"]) - course.finish_s) / course.cell_len)) + 1
		results.append({"p": p, "st": "arrivata al turno %d, %d oltre il traguardo" % [p.finish_round, max(past, 0)]})
	for p in notf:
		results.append({"p": p, "st": "ancora in gara"})
	for p in wr:
		results.append({"p": p, "st": "distrutta"})

# ---------- CPU ----------
func ai_choose(p: Player) -> Dictionary:
	var cands := _ai_candidates(p)
	if cands.is_empty():
		return {}
	cands.sort_custom(func(a, b): return a["sc"] > b["sc"])
	if not p.smart or not ai_parts.get("ply2", true):
		return cands[0]
	# sguardo al turno dopo: per le mosse migliori si simula anche la mossa seguente con le
	# carte che restano in mano. Così salite, discese, vento e vetro si valutano davvero.
	var best: Dictionary = cands[0]
	var best_sc := -INF
	for i in min(AI_TOP, cands.size()):
		var c: Dictionary = cands[i]
		var sc: float = c["sc"] + AI_PLY2 * _ai_next_turn(p, c)
		if sc > best_sc:
			best_sc = sc
			best = c
	return best

const AI_TOP := 6
const AI_PLY2 := 0.6

func _ai_candidates(p: Player) -> Array:
	var counts := {}
	for v in p.hand:
		counts[v] = counts.get(v, 0) + 1
	var subs := [["L"], ["R"], ["B"], ["L", "R"], ["L", "B"], ["R", "B"], ["L", "R", "B"]]
	var out := []
	for v in counts.keys():
		for sub in subs:
			if sub.size() > counts[v]:
				continue
			var pend := []
			for s in sub:
				pend.append({"v": v, "slot": s})
			var m := mat_after(p, pend)
			for o in compute_outs(p, m):
				out.append({"sc": ai_score(p, m, o, pend.size()), "pend": pend, "o": o, "m": m})
	return out

## Miglior avanzamento del turno dopo, partendo dall'esito c, con le carte rimaste in mano.
func _ai_next_turn(p: Player, c: Dictionary) -> float:
	var o: Dictionary = c["o"]
	if int(cell(o["end"])["piece"]) >= course.finish_piece:
		return 30.0
	var save := {"cell": p.cell, "L": p.L, "R": p.R, "B": p.B, "hand": p.hand.duplicate(), "moves": p.moves, "dents": p.dents}
	p.cell = o["end"]
	p.L = c["m"]["L"]
	p.R = c["m"]["R"]
	p.B = c["m"]["B"]
	for x in c["pend"]:
		p.hand.erase(x["v"])
	p.moves += 1
	p.dents += int(o["dents"])
	var best := -60.0
	var counts := {}
	for v in p.hand:
		counts[v] = counts.get(v, 0) + 1
	var subs := [["L"], ["R"], ["B"], ["L", "R"]]
	var from_togo := int(cell(p.cell)["togo"])
	for v in counts.keys():
		for sub in subs:
			if sub.size() > counts[v]:
				continue
			var pend := []
			for s2 in sub:
				pend.append({"v": v, "slot": s2})
			for o2 in compute_outs(p, mat_after(p, pend)):
				var sc := float(from_togo - int(cell(o2["end"])["togo"])) * 10.0
				sc -= float(o2["dents"]) * (22.0 + p.dents * 14.0)
				if p.dents + int(o2["dents"]) > p.max_dents:
					sc -= 300.0
				if sc > best:
					best = sc
	p.cell = save["cell"]
	p.L = save["L"]
	p.R = save["R"]
	p.B = save["B"]
	p.hand = save["hand"]
	p.moves = save["moves"]
	p.dents = save["dents"]
	return best if best > -60.0 else 0.0

func ai_score(p: Player, m: Dictionary, o: Dictionary, n_cards: int) -> float:
	var st := cell(p.cell)
	var en := cell(o["end"])
	var cl := course.cell_len
	# avanzamento misurato in passi che mancano al traguardo: tiene conto
	# dei vicoli ciechi (crepacci, cumuli, strisce esterne delle curve)
	var s: float = float(int(st["togo"]) - int(en["togo"])) * 10.0
	var fin: bool = int(en["piece"]) >= course.finish_piece
	if fin:
		# oltre il traguardo conta andare il più lontano possibile (spareggio nello stesso giro)
		s += 300.0 + (float(en["s"]) - course.finish_s) / cl * 25.0
	if p.dents + int(o["dents"]) > p.max_dents and not fin:
		return -500.0 + s
	s -= float(o["dents"] + int(o.get("km", 0))) * (22.0 + p.dents * 14.0)
	if o["crash"] == "sled" or course.crevasse.has(int(o["end"])):
		s -= 14.0
	var S2: int = m["L"] + m["R"] - m["B"]
	var d2: int = m["R"] - m["L"]
	if p.smart and not fin:
		s += _ai_lookahead(p, o, S2, d2)
		# dalla pendenza si riparte più veloci o più lenti: lo sa per le curve e i salti che vengono dopo
		if ai_parts["down"]:
			S2 = effective_speed(int(o["end"]), m)
	if S2 <= 1:
		s -= 10.0
	var nl := course.next_limit(float(en["s"]))
	if not nl.is_empty():
		var dist: float = (float(nl["s"]) - float(en["s"])) / cl
		var lim2: int = int(nl["lim"]) + p.curve_mod
		if S2 > lim2 and dist <= S2 + 2:
			s -= (S2 - lim2) * (14.0 if dist <= S2 else 6.0)
	var lp := course.next_leap(float(en["s"]))
	if not lp.is_empty():
		var dl: float = (float(lp["s"]) - float(en["s"])) / cl
		if dl <= S2 + 1 and S2 < int(lp["min"]):
			s -= (int(lp["min"]) - S2) * 10.0
	if not fin:
		var steps: int = max(S2, 0)
		var k: int = min(abs(d2), steps)
		var cc: int = o["end"]
		for i in k:
			var opts: Array = cell(cc)["dr"] if d2 > 0 else cell(cc)["dl"]
			if opts.is_empty():
				s -= 18.0
				break
			cc = opts[0]
		var nc := course.next_corner(en["piece"])
		if not nc.is_empty():
			var side: float = clamp(float(en["lat"]) / course.lane_w, -2.5, 2.5)
			s += side * (1.5 if nc["turn"] == "R" else -1.5)
	if course.huts.has(int(o["end"])) and (p.dents > 0 or p.half) and String(o["crash"]) == "":
		# l'officina ripara metà dei danni: vale di più con tanti danni
		var units := p.dents * 2 + (1 if p.half else 0)
		s += 6.0 + float(units - units / 2) * 6.0 + (10.0 if p.dents >= 3 else 0.0)
	if (o["path"] as Array).is_empty():
		s -= 12.0 + 60.0 * p.stalls
	if not fin:
		# vicolo cieco vicino: al prossimo turno servirà derivare
		var run: int = int(en.get("run", 99))
		if run < max(S2, 1):
			s -= 6.0 * (max(S2, 1) - run)
	s -= abs(d2) * 1.5 + n_cards * 0.5
	if energy_on and p.gsmart and not p.al.is_empty():
		s += _ai_gadget_bonus(p, o)
	return s + randf() * 3.0

## Uno sguardo al turno dopo, sulle caratteristiche fanmade: velocità sprecata in salita,
## vento che spingerà contro il bordo, sabbia già spazzata da seguire.
static var ai_parts := {"up": false, "wind": true, "fresh": true, "down": true, "ply2": true}
func _ai_lookahead(p: Player, o: Dictionary, S2: int, d2: int) -> float:
	var s := 0.0
	var end: int = o["end"]
	var reach: int = max(S2, 1) + 1
	# salita davanti: con la plancia veloce si sprecheranno punti (e in salita si arriva lenti)
	var id := end
	for k in (reach + 1 if ai_parts["up"] else 0):
		if course.slope_of(id) == "up":
			s -= float(min(S2, UP_LOSS)) * 1.5
			break
		var fw: Array = cell(id)["fwd"]
		if fw.is_empty():
			break
		id = fw[0]
	# vento: al prossimo turno sposterà di S2/2 corsie; conviene avere spazio da quel lato
	var w := course.wind_of(end)
	if w != 0 and S2 > 1 and ai_parts["wind"]:
		var pushes: int = WIND_PUSH
		var room := 0
		var cc := end
		for i in pushes:
			var t: int = cell(cc).get("side_r" if w > 0 else "side_l", -1)
			if t < 0:
				break
			room += 1
			cc = t
		if room < pushes:
			s -= float(pushes - room) * 9.0
		# derivare contro vento lo compensa
		if d2 != 0 and signi(d2) == -w:
			s += 3.0
	# sabbia intatta proprio davanti: meglio una corsia già spazzata
	var fw2: Array = cell(end)["fwd"]
	if ai_parts["fresh"] and not fw2.is_empty() and fresh.has(fw2[0]):
		s -= 3.0
	return s

func ai_discard(p: Player) -> void:
	for v in ai_discard_values(p):
		p.hand.erase(v)
		p.discard.append(v)

## Le carte che la CPU scarterebbe (senza toccare la mano): servono anche quando, online,
## il computer prende il posto di un giocatore che si è scollegato.
func ai_discard_values(p: Player) -> Array:
	var hand: Array = p.hand.duplicate()
	var out := []
	while hand.size() + dent_cards(p) > p.hand_max and not hand.is_empty():
		var counts := {}
		for v in hand:
			counts[v] = counts.get(v, 0) + 1
		var bestv: int = hand[0]
		for v in counts.keys():
			if counts[v] > counts[bestv] or (counts[v] == counts[bestv] and v > bestv):
				bestv = v
		hand.erase(bestv)
		out.append(bestv)
	return out

# ---------- Ion Tails: punti gadget ----------
## Scorta di punti di ogni navetta: un punto ogni BUDGET_DIV passi dalla partenza al traguardo.
static func budget_for(c: Course) -> int:
	if c.start_cells.is_empty():
		return 10
	var togo := int(c.cells[c.start_cells[min(2, c.start_cells.size() - 1)]].get("togo", 40))
	return clampi(int(round(float(togo) / BUDGET_DIV)), 6, BUDGET_MAX)

## Inizio turno: via le scelte del turno prima.
func energy_round_start() -> void:
	smoke = {}
	for p in players:
		p.al = {}
		# motori ionici: un punto gadget in più ogni 3 turni
		if p.motor == 4 and round_n > 1 and round_n % 2 == 1 and racing(p):
			p.energy += 1

static func gadget_name(k: String) -> String:
	return String(GADGETS[k][0])

static func level(a: Dictionary, k: String) -> int:
	return clampi(int(a.get(k, 0)), 0, max_level(k))

static func max_level(k: String) -> int:
	return int(LEVEL_CAP.get(k, MAX_LEVEL))

## Navetta invisibile agli altri in questo turno.
func invisible(p: Player) -> bool:
	return p.invis_until >= round_n and not p.wrecked

## p vede q? Gli invisibili si vedono solo col radar, entro il suo raggio.
func can_see(p: Player, q: Player) -> bool:
	if not invisible(q):
		return true
	var lv := level(p.al, "ra")
	if lv <= 0 or p.cell < 0 or q.cell < 0:
		return false
	return abs(int(cell(p.cell)["togo"]) - int(cell(q.cell)["togo"])) <= int(RADAR_RANGES[clampi(lv, 1, 3) - 1])

## Punti richiesti da una scelta.
static func alloc_cost(a: Dictionary) -> int:
	var c := 0
	for k in GADGET_ORDER:
		c += level(a, k)
	return c

func player_by_id(id: int) -> Player:
	for q in players:
		if q.id == id:
			return q
	return null

## La scelta è valida? (punti sufficienti, bersaglio del cecchino in gara e non la navetta stessa)
func alloc_ok(p: Player, a: Dictionary) -> bool:
	if alloc_cost(a) > p.energy:
		return false
	for k in GADGET_ORDER:
		if level(a, k) > 0 and not p.mounted.has(k):
			return false
	if level(a, "sn") > 0:
		var q := player_by_id(int(a.get("snt", -1)))
		if q == null or q == p or not racing(q):
			return false
	return true

## Applica la scelta (se non valida, nessun gadget): punti spesi, settori del radar.
func apply_alloc(p: Player, a: Dictionary) -> void:
	var clean := {}
	for k in GADGET_ORDER:
		var lv := level(a, k)
		if lv > 0 and p.mounted.has(k):
			clean[k] = lv
	if clean.has("sn"):
		clean["snt"] = int(a.get("snt", -1))
	if not alloc_ok(p, clean):
		clean = {}
	var c := alloc_cost(clean)
	p.energy -= c
	p.spent += c
	if clean.has("ra") and p.cell >= 0:
		clean["ra0"] = int(cell(p.cell)["togo"])
	p.al = clean

## Dopo le scelte di tutti: l'arpione agisce subito. 1 punto: tira indietro di 2 caselle la navetta
## davanti; 2: in più la tua navetta avanza di 2; 3: le due navette si scambiano di posto.
func apply_hooks() -> Array:
	var out := []
	for p in players:
		var lv := level(p.al, "ho")
		if lv <= 0 or not racing(p):
			continue
		var t := hook_target(p)
		if t == null:
			continue
		if level(t.al, "an") > 0:
			p.al["hot"] = t.id
			p.al["hon"] = 0
			out.append({"by": p, "to": t, "lv": lv, "n": 0, "fwd": 0, "swap": false, "anchor": true})
			continue
		var occ := {}
		for q in players:
			if not q.wrecked and q.cell >= 0:
				occ[q.cell] = true
		var n := 0
		var fwd := 0
		var swap := false
		if lv >= 3:
			var tc := t.cell
			t.cell = p.cell
			p.cell = tc
			swap = true
			n = 1
		else:
			var c := t.cell
			for k in 2:
				var b := _straight_back(c)
				if b < 0 or occ.has(b):
					break
				c = b
				n += 1
			occ.erase(t.cell)
			occ[c] = true
			t.cell = c
			if lv >= 2:
				var pc: int = p.cell
				for k in 2:
					var f := _straight(pc)
					if f < 0 or occ.has(f):
						break
					pc = f
					fwd += 1
				p.cell = pc
		p.al["hot"] = t.id
		p.al["hon"] = n if not swap else 3
		out.append({"by": p, "to": t, "lv": lv, "n": n, "fwd": fwd, "swap": swap})
	return out

## Altre navette in pista (non distrutte).
func _on_track(p: Player) -> Array:
	var out := []
	for q in players:
		if q != p and not q.wrecked and q.cell >= 0:
			out.append(q)
	return out

## La navetta più vicina davanti (in passi dal traguardo), entro range passi.
func _ahead(p: Player, from_cell: int, rng_max: int, min_d := 0) -> Player:
	if from_cell < 0:
		return null
	var my_togo := int(cell(from_cell)["togo"])
	var best: Player = null
	var bd := 999
	for q in _on_track(p):
		if q.finish_round != 0 or not can_see(p, q):
			continue
		var d: int = my_togo - int(cell(q.cell)["togo"])
		if d >= min_d and d <= rng_max and d < bd and q.cell != from_cell:
			bd = d
			best = q
	return best

const HOOK_RANGE := 6
const RADAR_RANGES := [6, 12, 24]
const BOOST_VALUES := [2, 3, 4]
const MISSILE_RANGES := [5, 7, 10]
func hook_target(p: Player) -> Player:
	return _ahead(p, p.cell, HOOK_RANGE, 1)

## Velocità in più (o in meno) per la mossa di p: postbruciatore e arpione subito.
func speed_extra(p: Player) -> int:
	if not energy_on:
		return 0
	var bl := level(p.al, "bo")
	return int(BOOST_VALUES[clampi(bl, 1, 3) - 1]) if bl > 0 else 0

## Mine viste da p: le proprie sempre, le altre col radar nei settori coperti.
func sees_mine(p: Player, cell_id: int) -> bool:
	if not mines.has(cell_id):
		return false
	if int(mines[cell_id]) == p.id:
		return true
	var lv := level(p.al, "ra")
	if lv <= 0:
		return false
	# raggio misurato in passi verso il traguardo dalla posizione a inizio turno
	var t0 := int(p.al.get("ra0", 0))
	var tm := int(cell(cell_id)["togo"])
	return tm <= t0 + 3 and tm >= t0 - int(RADAR_RANGES[clampi(lv, 1, 3) - 1])

## Corsie fra la casella e il bordo più vicino (0 = sul bordo), e il lato del bordo (-1 sx, 1 dx).
func edge_info(cell_id: int) -> Array:
	var nl := 0
	var c := cell_id
	while nl < 6 and int(cell(c).get("side_l", -1)) >= 0:
		c = int(cell(c)["side_l"])
		nl += 1
	var nr := 0
	c = cell_id
	while nr < 6 and int(cell(c).get("side_r", -1)) >= 0:
		c = int(cell(c)["side_r"])
		nr += 1
	return [min(nl, nr), -1 if nl <= nr else 1]

## Probabilità che il cecchino colpisca: precisione dai punti, meno per la velocità del
## bersaglio e per la distanza dalle pareti del canyon, meno lo scudo.
func sniper_chance(lv: int, speed: int, lanes_from_edge: int, shield: int) -> float:
	var p: float = 0.3 + 0.25 * lv - 0.04 * max(0, speed - 4) - 0.08 * lanes_from_edge - 0.4 * shield
	return clamp(p, 0.0, 0.95)

## Casella davanti nella stessa corsia (la più dritta) o -1.
func _straight(c: int) -> int:
	var fw: Array = cell(c)["fwd"]
	if fw.is_empty():
		return -1
	var h := course.heading(c)
	var best: int = fw[0]
	var bd := -INF
	for f in fw:
		var d: float = (cell(f)["pos"] - cell(c)["pos"]).normalized().dot(h)
		if d > bd:
			bd = d
			best = f
	return best

## Volo del missile da from_cell: dritto per range caselle; le CME del bersaglio possono
## farlo cambiare corsia o esplodere. Restituisce {cells, hits: [{pid, res}]}.
func _missile(p: Player, from_cell: int, range_n: int, msgs: Array) -> Dictionary:
	var cells := [from_cell]
	var c := from_cell
	var left := range_n
	var occ := {}
	for q in _on_track(p):
		if q.finish_round == 0:
			occ[q.cell] = q
	for q in occ.values():
		if not can_see(p, q):
			occ.erase(q.cell)
	var deflected := 0
	var defl := []            # [indice della casella, id] delle deviazioni (per l'animazione)
	while left > 0:
		var n := _straight(c)
		if n < 0:
			msgs.append("il missile si schianta contro il fondo della gola")
			return {"cells": cells, "res": "wall"}
		c = n
		cells.append(c)
		left -= 1
		while occ.has(c):
			var q: Player = occ[c]
			if level(q.al, "ec") > 0 and int(q.al.get("ec_used", 0)) < (2 if level(q.al, "ec") >= 3 else 1):
				q.al["ec_used"] = int(q.al.get("ec_used", 0)) + 1
				msgs.append("il missile colpisce l'esca olografica di %s" % q.name)
				return {"cells": cells, "res": "decoy", "pid": q.id, "defl": defl}
			var cm := level(q.al, "cm")
			if cm >= 3:
				msgs.append("le CME di %s fanno esplodere il missile" % q.name)
				if not p.wrecked:
					add_half_dent(p)
					msgs.append("l'esplosione investe %s (mezzo danno)" % p.name)
				return {"cells": cells, "res": "boom", "pid": q.id, "defl": defl}
			if cm >= 1 and deflected < cm:
				deflected += 1
				var s2 := _deflect_side(c, left, occ, q)
				msgs.append("le CME di %s deviano il missile" % q.name)
				defl.append([cells.size() - 1, q.id])
				occ.erase(c)
				if s2 < 0:
					return {"cells": cells, "res": "wall", "defl": defl}
				c = s2
				cells.append(c)
				continue
			var sh := level(q.al, "sh")
			if sh > 0 and rng.randf() < 0.2 * sh:
				msgs.append("lo scudo di %s regge al missile" % q.name)
				return {"cells": cells, "res": "shield", "pid": q.id, "defl": defl}
			add_half_dent(q)
			msgs.append("il missile colpisce %s (mezzo danno)%s" % [q.name, ": va in pezzi!" if q.wrecked else ""])
			return {"cells": cells, "res": "hit", "pid": q.id, "defl": defl}
	msgs.append("il missile si perde nel canyon")
	return {"cells": cells, "res": "miss", "defl": defl}

## CME: la corsia verso cui deviare il missile. Se in una delle due corsie accanto c'è
## un'altra navetta a tiro (entro la gittata rimasta) il missile va verso la più vicina,
## altrimenti la corsia è a caso. -1 se non c'è nessuna corsia accanto.
func _deflect_side(c: int, left: int, occ: Dictionary, q: Player) -> int:
	var best := -1
	var bd := 999
	var opts := []
	for side in ["side_l", "side_r"]:
		var s2 := int(cell(c).get(side, -1))
		if s2 < 0:
			continue
		opts.append(s2)
		var x := s2
		for d in left + 1:
			if occ.has(x) and occ[x] != q:
				if d < bd:
					bd = d
					best = s2
				break
			x = _straight(x)
			if x < 0:
				break
	if best >= 0:
		return best
	if opts.is_empty():
		return -1
	return opts[0] if opts.size() == 1 or rng.randf() < 0.5 else opts[1]

## Il lato (side_l / side_r) di t lontano da p; se stanno nella stessa corsia, verso il bordo più vicino.
func _away_side(from_cell: int, t: Player) -> String:
	var c: Dictionary = cell(t.cell)
	var lat
	if int(c.get("side_l", -1)) >= 0:
		lat = cell(int(c["side_l"]))["pos"] - c["pos"]
	elif int(c.get("side_r", -1)) >= 0:
		lat = c["pos"] - cell(int(c["side_r"]))["pos"]
	else:
		return "side_l"
	var off = c["pos"] - cell(from_cell)["pos"]
	var dl: float = off.dot(lat.normalized())
	if dl > 0.25 * lat.length():
		return "side_l"
	if dl < -0.25 * lat.length():
		return "side_r"
	return "side_l" if int(edge_info(t.cell)[1]) < 0 else "side_r"

## Caselle a distanza ≤ r da c (avanti, indietro, di lato).
func _near_cells(c: int, r: int) -> Dictionary:
	var dist := {c: 0}
	var front := [c]
	for d in r:
		var nx := []
		for x in front:
			var cx: Dictionary = cell(x)
			var nb: Array = []
			nb.append_array(cx.get("fwd", []))
			nb.append_array(cx.get("bwd", []))
			nb.append(int(cx.get("side_l", -1)))
			nb.append(int(cx.get("side_r", -1)))
			for y in nb:
				if int(y) >= 0 and not dist.has(int(y)):
					dist[int(y)] = d + 1
					nx.append(int(y))
		front = nx
	return dist

func _straight_back(c: int) -> int:
	var bw: Array = cell(c).get("bwd", [])
	return int(bw[0]) if not bw.is_empty() else -1

## Effetti dei gadget a fine mossa (prima che si contino i danni): mine sul percorso,
## mine sganciate, cecchini, missile, blast ionico. Aggiunge i danni a o["dents"] e gli
## effetti visivi a o["gfx"].
func _gadgets_after_move(p: Player, o: Dictionary, msgs: Array) -> void:
	var gfx := []
	var from: int = int(o.get("from", -1))
	var path: Array = o["path"]
	var end: int = int(o["end"])
	if not path.is_empty():
		p.cell = end
	var halves := 0          # i gadget fanno mezzi danni (due mezzi = un danno)
	# deflettore inerziale: rimbalzo morbido contro le navette (1), anche contro i bordi (2), spinge e danneggia l'altra (3)
	var df := level(p.al, "df")
	if df > 0:
		var cr := String(o.get("crash", ""))
		var bounced := false
		if cr == "sled" or cr == "bump" or bool(o.get("half", false)):
			bounced = true
			var hc := int(o.get("hit_cell", -1))
			o["crash"] = ""
			o["half"] = false
			o.erase("yield_to")
			msgs.append("il deflettore inerziale fa rimbalzare la navetta senza danni")
			if df >= 3 and hc >= 0:
				var vic: Player = null
				for q in players:
					if q != p and not q.wrecked and q.cell == hc:
						vic = q
				if vic != null:
					var side := _away_side(end, vic)
					var nn := int(cell(vic.cell).get(side, -1))
					var occ2 := {}
					for q in players:
						if not q.wrecked and q.cell >= 0:
							occ2[q.cell] = true
					if nn >= 0 and not occ2.has(nn) and level(vic.al, "an") < 2:
						vic.cell = nn
					add_dent(vic, 1)
					_fix_record_end(vic)
					msgs.append("l'urto sposta %s e le fa un danno" % vic.name)
		elif cr == "edge" and df >= 2:
			bounced = true
			o["crash"] = ""
			o["dents"] = maxi(0, int(o.get("dents", 0)) - 1)
			msgs.append("il deflettore inerziale fa rimbalzare la navetta sul bordo senza danni")
		if bounced:
			gfx.append({"k": "bounce", "pid": p.id, "cell": end})
	var bo := level(p.al, "bo")
	if bo > 0 and not path.is_empty():
		msgs.append("postbruciatore (+%d)" % int(BOOST_VALUES[clampi(bo, 1, 3) - 1]))
		gfx.append({"k": "boost", "pid": p.id, "lv": bo})
	if p.al.has("hot"):
		gfx.append({"k": "hook", "pid": p.id, "to": int(p.al["hot"]), "lv": int(p.al.get("hon", level(p.al, "ho")))})
	# mine sul percorso (tranne le proprie)
	var boom := []
	for t in path:
		if level(p.al, "sa") >= 2 and t != end:
			continue    # salto gravitazionale da 2: passa sopra le mine
		if mines.has(t) and int(mines[t]) != p.id:
			boom.append(t)
			mines.erase(t)
	if not boom.is_empty():
		halves += boom.size()
		msgs.append("%s (%s)" % ["salta su una mina" if boom.size() == 1 else "salta su %d mine" % boom.size(), "mezzo danno" if boom.size() == 1 else "mezzo danno ciascuna"])
		for t in boom:
			gfx.append({"k": "mine", "cell": t})
	# mine sganciate sulle caselle lasciate dietro (dall'ultima prima dell'arrivo indietro)
	var mi := level(p.al, "mi")
	if mi > 0 and not path.is_empty():
		var behind := []
		for i in range(path.size() - 2, -1, -1):
			behind.append(int(path[i]))
		if from >= 0:
			behind.append(from)
		var dropped := 0
		for t in behind:
			if dropped >= mi:
				break
			if t == end or mines.has(t):
				continue
			mines[t] = p.id
			dropped += 1
			gfx.append({"k": "drop", "cell": t, "pid": p.id})
		if dropped > 0:
			msgs.append("sgancia %s" % ("una mina" if dropped == 1 else "%d mine" % dropped))
	# cecchini puntati su questa navetta
	var spd := int(o.get("speed", 0))
	var ei := edge_info(end)
	for q in players:
		if q == p or level(q.al, "sn") <= 0 or int(q.al.get("snt", -1)) != p.id:
			continue
		if not can_see(q, p):
			msgs.append("il cecchino di %s non la trova: è invisibile" % q.name)
			gfx.append({"k": "laser", "by": q.id, "pid": p.id, "res": "invisible"})
			continue
		if level(p.al, "ec") >= 2:
			msgs.append("il cecchino di %s spara all'esca olografica" % q.name)
			gfx.append({"k": "laser", "by": q.id, "pid": p.id, "res": "decoy"})
			continue
		var ch := sniper_chance(level(q.al, "sn"), spd, int(ei[0]), level(p.al, "sh"))
		var hit := rng.randf() < ch
		var pct := int(round(ch * 100.0))
		if hit:
			var full_hit: bool = level(q.al, "sn") >= 3
			halves += 2 if full_hit else 1
			msgs.append("colpita dal cecchino di %s (%s, mira %d%%)" % [q.name, "un danno" if full_hit else "mezzo danno", pct])
		elif level(p.al, "sh") > 0:
			msgs.append("lo scudo devia il colpo del cecchino di %s (mira %d%%)" % [q.name, pct])
		else:
			msgs.append("il cecchino di %s la manca (mira %d%%)" % [q.name, pct])
		gfx.append({"k": "laser", "by": q.id, "pid": p.id, "res": "hit" if hit else ("shield" if level(p.al, "sh") > 0 else "miss")})
	# missile dritto davanti
	var ms := level(p.al, "ms")
	if ms > 0:
		var r := _missile(p, end, int(MISSILE_RANGES[clampi(ms, 1, 3) - 1]), msgs)
		r["k"] = "missile"
		r["by"] = p.id
		gfx.append(r)
	# esca olografica: un doppione ghost in una casella libera accanto
	if level(p.al, "ec") > 0 and not p.wrecked:
		var occ3 := {}
		for q in players:
			if not q.wrecked and q.cell >= 0:
				occ3[q.cell] = true
		var cand := []
		for side in ["side_l", "side_r"]:
			var sc2 := int(cell(end).get(side, -1))
			if sc2 >= 0 and not occ3.has(sc2):
				cand.append(sc2)
		for fw in cell(end).get("fwd", []):
			if not occ3.has(int(fw)):
				cand.append(int(fw))
		if not cand.is_empty():
			var gc: int = cand[rng.randi_range(0, cand.size() - 1)]
			p.al["ecc"] = gc
			gfx.append({"k": "ghost", "pid": p.id, "cell": gc})
	# raffica ionica: colpisce le navette davanti entro 6 caselle (inutile contro lo scudo)
	var rf := level(p.al, "rf")
	if rf > 0:
		var tg := []
		var my_t := int(cell(end)["togo"])
		for q in _on_track(p):
			if q.finish_round != 0 or not can_see(p, q):
				continue
			var dd: int = my_t - int(cell(q.cell)["togo"])
			if dd >= 1 and dd <= 6:
				tg.append([q, dd])
		tg.sort_custom(func(x, y): return int(x[1]) < int(y[1]))
		var shots := []
		for i in mini(rf, tg.size()):
			var q: Player = tg[i][0]
			if level(q.al, "sh") > 0:
				msgs.append("lo scudo di %s annulla la raffica ionica" % q.name)
				shots.append({"to": q.id, "res": "shield"})
			else:
				add_half_dent(q)
				msgs.append("la raffica ionica colpisce %s (mezzo danno)%s" % [q.name, ": va in pezzi!" if q.wrecked else ""])
				shots.append({"to": q.id, "res": "hit"})
		if tg.is_empty():
			msgs.append("la raffica ionica non trova nessuno a tiro")
		gfx.append({"k": "burst", "pid": p.id, "shots": shots})
	# impulso EMP: spegne le difese delle navette vicine
	var em := level(p.al, "em")
	if em > 0:
		var near2 := _near_cells(end, em)
		var off := []
		for q in _on_track(p):
			if q.finish_round == 0 and near2.has(q.cell) and level(q.al, "an") < 3:
				var had := false
				for k in ["sh", "cm", "ra", "ec", "an"]:
					if q.al.has(k):
						q.al.erase(k)
						had = true
				if had:
					off.append(q.name)
		gfx.append({"k": "emp", "cell": end, "pid": p.id})
		msgs.append("l'impulso EMP %s" % ("spegne le difese di " + ", ".join(off) if not off.is_empty() else "non trova difese da spegnere"))
	# scia di sabbia: le ultime caselle lasciate dietro
	var sc := level(p.al, "sc")
	if sc > 0 and not path.is_empty():
		var trail := []
		for i in range(path.size() - 2, -1, -1):
			trail.append(int(path[i]))
		if from >= 0:
			trail.append(from)
		var nsand := 0
		# cono: la casella a distanza d dietro di te e d-1 corsie per lato
		for di in mini(sc, trail.size()):
			var t: int = int(trail[di])
			var cone := [t]
			for side in ["side_l", "side_r"]:
				var x := t
				for _w in di:
					x = int(cell(x).get(side, -1))
					if x < 0:
						break
					cone.append(x)
			for cx in cone:
				if not fresh.has(cx):
					fresh[cx] = true
					nsand += 1
		if nsand > 0:
			msgs.append("lascia una scia di sabbia (%d caselle)" % nsand)
			gfx.append({"k": "sand", "pid": p.id})
	if level(p.al, "st") > 0 and int(o.get("corner_dents", 0)) == 0:
		gfx.append({"k": "pop", "pid": p.id, "t": "STABILIZZATORI +%d" % level(p.al, "st"), "c": "good"})
	if level(p.al, "sa") > 0 and not path.is_empty():
		gfx.append({"k": "pop", "pid": p.id, "t": "SALTO GRAVITAZIONALE", "c": "good"})
		gfx.append({"k": "jump", "pid": p.id})
	if halves > 0:
		o["ghalf"] = halves
	o["gfx"] = gfx

## Blast ionico: a fine turno, dopo che tutte le navette hanno mosso, l'onda parte dalla casella
## dove ciascuna si è fermata e spinge di una corsia, lontano da lei, chi è vicino. Restituisce
## le navette che l'hanno usato con gli effetti visivi (registrati anche per il replay).
func apply_round_blasts() -> Array:
	var out := []
	if not energy_on:
		return out
	for p in race_order():
		var bl := level(p.al, "bl")
		if bl <= 0 or p.cell < 0 or p.wrecked:
			continue
		var gfx := []
		var msgs := []
		var end: int = p.cell
		var near := _near_cells(end, bl)
		var hit := []
		for q in _on_track(p):
			if q.finish_round == 0 and can_see(p, q) and near.has(q.cell):
				hit.append(q)
		if hit.is_empty():
			msgs.append("l'onda d'urto non trova nessuno")
			gfx.append({"k": "blast", "pid": p.id, "to": -1, "cell": end, "n": 0})
		var occ := {}
		for q in players:
			if not q.wrecked and q.cell >= 0:
				occ[q.cell] = true
		for t: Player in hit.duplicate():
			if level(t.al, "an") > 0:
				msgs.append("l'ancora magnetica tiene ferma %s" % t.name)
				gfx.append({"k": "pop", "pid": t.id, "t": "ANCORATA", "c": "block"})
				hit.erase(t)
		for t: Player in hit:
			var side := _away_side(end, t)
			var n := int(cell(t.cell).get(side, -1))
			var from_c: int = t.cell
			var crashed := false
			var moved := 0
			if n < 0:
				crashed = true
				add_half_dent(t)
			elif not occ.has(n):
				occ.erase(t.cell)
				occ[n] = true
				t.cell = n
				moved = 1
				_fix_record_end(t)
			if crashed:
				_fix_record_end(t)
				msgs.append("l'onda d'urto scaraventa %s contro il bordo (mezzo danno)" % t.name)
			elif moved:
				msgs.append("l'onda d'urto sposta %s di una corsia" % t.name)
			else:
				msgs.append("l'onda d'urto non riesce a spostare %s" % t.name)
			gfx.append({"k": "blast", "pid": p.id, "to": t.id, "from": from_c, "cell": t.cell, "crash": crashed, "n": moved})
		if not msgs.is_empty():
			log_text += " — " + "; ".join(msgs)
		if history.size() >= round_n:
			for r in history[round_n - 1]:
				if int(r["pid"]) == p.id:
					r["gfx"] = (r["gfx"] as Array) + gfx.duplicate(true)
		out.append({"p": p, "gfx": gfx})
	return out

## Se t ha già corso in questo turno, aggiorna dove è finita (per il replay).
func _fix_record_end(t: Player) -> void:
	if history.size() < round_n:
		return
	for r in history[round_n - 1]:
		if int(r["pid"]) == t.id:
			r["end"] = t.cell
			r["dents"] = t.dents
			r["half"] = t.half
			r["wrecked"] = t.wrecked

## Turni che mancano, stimati dai passi al traguardo.
func _rounds_left(p: Player) -> float:
	if p.cell < 0:
		return 1.0
	return max(1.0, float(int(cell(p.cell)["togo"])) / 5.0)

# ---------- CPU: punti gadget ----------
## Scelta dei gadget per la CPU (usa randf, non il generatore della partita: online la fa
## solo chi ha creato la stanza e la pubblica). Spende in modo da arrivare in fondo.
func ai_alloc(p: Player) -> Dictionary:
	if p.gsmart:
		return _ai_alloc_tactic(p)
	var a := {}
	if p.energy <= 0 or p.cell < 0:
		return a
	# ritmo di spesa: i punti devono bastare fino al traguardo, con qualche fiammata
	var rate: float = float(p.energy) / _rounds_left(p)
	var budget_now := int(floor(rate * 1.4 + randf() * 0.9))
	budget_now = clampi(budget_now, 0, min(p.energy, 3))
	if budget_now <= 0:
		return a
	var order := race_order()
	var rank := order.find(p)
	var c0 := cell(p.cell)
	var my_togo := int(c0["togo"])
	var my_lat := float(c0.get("lat", 0.0))
	var lane: float = course.lane_w
	var ahead := []     # [navetta, passi di distanza]
	var behind := []
	for q in _on_track(p):
		if q.finish_round != 0:
			continue
		var d: int = my_togo - int(cell(q.cell)["togo"])
		if d > 0:
			ahead.append([q, d])
		elif d < 0:
			behind.append([q, -d])
	# valori (utilità) di ogni gadget in questa situazione, con il livello consigliato
	var opts := []     # [chiave, valore, livello, bersaglio]
	var vis_ahead := ahead.filter(func(x): return not invisible(x[0]))
	# CECCHINO: sul più vicino davanti; se sono in testa, su chi mi tallona; meglio se vicino alle pareti
	var sn_t: Player = null
	var best_sn := -1.0
	for x in vis_ahead + behind:
		var q: Player = x[0]
		if invisible(q):
			continue
		var edge := int(edge_info(q.cell)[0])
		var v: float = 1.5 - 0.1 * float(x[1]) - 0.3 * edge + (0.4 if ahead.has(x) else 0.0)
		if q == order[0] and q != p:
			v += 0.5
		if v > best_sn:
			best_sn = v
			sn_t = q
	if sn_t != null and best_sn > 0.6:
		opts.append(["sn", best_sn, 2 if best_sn > 1.9 else 1, sn_t.id])
	# MISSILE: solo se qualcuno è davanti, a tiro, nella mia corsia (circa)
	var ms_v := 0.0
	for x in vis_ahead:
		var q: Player = x[0]
		var dl: float = absf(float(cell(q.cell).get("lat", 0.0)) - my_lat)
		if int(x[1]) >= 2 and int(x[1]) <= 10 and dl < lane * 0.6:
			ms_v = max(ms_v, 2.4 - 0.1 * float(x[1]))
	if ms_v > 0.0:
		opts.append(["ms", ms_v, 2 if ms_v < 1.6 else 1, -1])
	# MINE: utili solo con qualcuno dietro, vicino
	var mi_v := 0.0
	for x in behind:
		if int(x[1]) <= 7:
			mi_v += 0.9 - 0.08 * float(x[1])
	if mi_v > 0.3:
		opts.append(["mi", mi_v + 0.4, 2 if mi_v > 1.2 else 1, -1])
	# BLAST: qualcuno subito davanti, meglio se vicino al bordo (rischia di sbatterci)
	var near_n := 0
	var near_edge := false
	for x in vis_ahead:
		if int(x[1]) <= 2:
			near_n += 1
			if int(edge_info((x[0] as Player).cell)[0]) == 0:
				near_edge = true
	if near_n > 0:
		opts.append(["bl", 0.7 + 0.3 * near_n + (0.6 if near_edge else 0.0), 2 if near_n > 1 else 1, -1])
	# ARPIONE: qualcuno davanti a portata, soprattutto se mi sta battendo di poco
	for x in vis_ahead:
		if int(x[1]) <= HOOK_RANGE:
			opts.append(["ho", 1.7 - 0.1 * float(x[1]), 1, -1])
			break
	# SCUDO: chi è davanti è il bersaglio preferito dei cecchini
	var threat := 0
	for q in players:
		if q != p and racing(q) and q.energy >= 1:
			threat += 1
	var sh_v: float = (1.9 if rank == 0 else (1.3 if rank == 1 else 0.7)) + 0.3 * p.dents + 0.1 * threat
	opts.append(["sh", sh_v, 2 if sh_v > 2.2 else 1, -1])
	# CME: qualcuno dietro nella mia corsia, con punti, può spararmi un missile
	var cm_v := 0.0
	for x in behind:
		var q: Player = x[0]
		var dl: float = absf(float(cell(q.cell).get("lat", 0.0)) - my_lat)
		if int(x[1]) <= 10 and dl < lane * 0.6 and q.energy >= 1:
			cm_v = max(cm_v, 1.3)
	if cm_v > 0.0:
		opts.append(["cm", cm_v, 1, -1])
	# RADAR: ci sono mine in pista e non sono mie
	var foreign := 0
	for mc in mines:
		if int(mines[mc]) != p.id:
			foreign += 1
	if foreign > 0:
		opts.append(["ra", 0.55 + 0.15 * min(foreign, 4), 2 if foreign >= 4 else 1, -1])
	# POSTBRUCIATORE: lontano dalle curve, se serve recuperare
	var nl := course.next_limit(float(c0["s"]))
	if nl.is_empty() or (float(nl["s"]) - float(c0["s"])) / course.cell_len > 10.0:
		opts.append(["bo", 1.2 + 0.15 * rank, 2 if rank >= 2 else 1, -1])
	# STABILIZZATORI: curva vicina (al posto del postbruciatore)
	if not nl.is_empty():
		var dcur: float = (float(nl["s"]) - float(c0["s"])) / course.cell_len
		if dcur <= 7.0:
			opts.append(["st", 1.3 + 0.2 * rank, 2 if dcur <= 4.0 else 1, -1])
	# ESCA: come le CME, contro missili e (con 2) cecchini; meglio se in testa
	if cm_v > 0.0 or rank == 0:
		opts.append(["ec", 1.0 + (0.4 if rank == 0 else 0.0), 2 if rank == 0 and threat >= 3 else 1, -1])
	# NANOBOT: già danneggiata
	if p.dents > 0 or p.half:
		opts.append(["nb", 0.9 + 0.35 * p.dents, 2 if p.dents >= 2 else 1, -1])
	# ANCORA: qualcuno dietro vicino che può agganciarmi o spingermi
	for x in behind:
		if int(x[1]) <= 4 and (x[0] as Player).energy >= 1:
			opts.append(["an", 1.0, 1, -1])
			break
	# EMP: navette vicine con punti (le loro difese probabili)
	var near_any := 0
	for x in vis_ahead + behind:
		if int(x[1]) <= 2:
			near_any += 1
	if near_any > 0:
		opts.append(["em", 0.6 + 0.3 * near_any, 2 if near_any > 1 else 1, -1])
	# SCIA DI SABBIA: qualcuno subito dietro
	var close_behind := 0
	for x in behind:
		if int(x[1]) <= 5:
			close_behind += 1
	if close_behind > 0:
		opts.append(["sc", 0.8 + 0.3 * close_behind, 2 if close_behind > 1 else 1, -1])
	# RAFFICA: navette davanti a tiro
	var rf_n := 0
	for x in vis_ahead:
		if int(x[1]) <= 6:
			rf_n += 1
	if rf_n > 0:
		opts.append(["rf", 0.8 + 0.4 * rf_n, mini(rf_n, 3), -1])
	# DEFLETTORE: traffico vicino davanti (rischio urto)
	var tight := 0
	for x in vis_ahead:
		if int(x[1]) <= 2:
			tight += 1
	if tight > 0:
		opts.append(["df", 0.7 + 0.3 * tight, 2 if tight > 1 else 1, -1])
	# SALTO: traffico davanti a breve distanza
	var blockers := 0
	for x in ahead:
		if int(x[1]) <= 4:
			blockers += 1
	if blockers >= 2:
		opts.append(["sa", 0.9 + 0.2 * blockers, 1, -1])
	# scelta: i più utili prima, con un po' di imprevedibilità
	for o in opts:
		o[1] = float(o[1]) * randf_range(0.75, 1.25)
	opts = opts.filter(func(x): return p.mounted.has(String(x[0])))
	opts.sort_custom(func(x, y): return float(x[1]) > float(y[1]))
	var left := budget_now
	for o in opts:
		if left <= 0 or float(o[1]) < 0.8:
			break
		var lv: int = min(int(o[2]), left, max_level(o[0]))
		if lv <= 0:
			continue
		a[o[0]] = lv
		if o[0] == "sn":
			a["snt"] = o[3]
		left -= lv
	if not alloc_ok(p, a):
		return {}
	return a

# ---------- CPU: tattica dei gadget ----------
## Pesi dei gadget nella tattica (tarati con tests/gadget_duel.gd).
static var ai_tune := {"bo": 0.6, "sh": 1.4}
## Quanto conta colpire o rallentare q per p: molto chi sta davanti (di più il primo), abbastanza
## chi tallona, quasi niente chi è lontano dietro. d = passi di distacco (positivo = q davanti).
func _ai_importance(p: Player, q: Player, d: int, leader: Player, endgame: bool) -> float:
	var v := 0.3
	if d > 0:
		v = 1.3 + (0.3 if q == leader else 0.0)
		if endgame:
			v *= 1.3
	elif -d <= 5:
		v = 0.8
	# un altro mezzo danno la distrugge
	if q.dents >= q.max_dents and q.half:
		v += 1.5
	elif q.dents >= q.max_dents:
		v += 0.5
	return v

func _ai_can(q: Player, k: String) -> bool:
	return q.mounted.has(k) and q.energy >= 1 and racing(q)

## Scelta tattica: ogni gadget montato riceve un valore per livello secondo la situazione
## (posizione in gara, distacchi, danni, gadget montati dagli avversari, curve, mine), poi
## si prendono quelli che valgono più dei punti che costano. I punti devono durare fino al
## traguardo; nel finale si spende tutto.
func _ai_alloc_tactic(p: Player) -> Dictionary:
	var a := {}
	if p.energy <= 0 or p.cell < 0:
		return a
	var R := _rounds_left(p)
	var wealth: float = float(p.energy) / R
	var endgame := R <= 3.0
	var thr: float = clamp(1.55 - 0.75 * min(wealth, 1.4), 0.5, 1.5)
	var cap: int = mini(p.energy, 3)
	if R <= 1.6:
		thr = 0.3
		cap = mini(p.energy, 6)
	elif endgame:
		thr = min(thr, 0.65)
		cap = mini(p.energy, 4)
	var order := race_order()
	var rank := order.find(p)
	var c0 := cell(p.cell)
	var my_togo := int(c0["togo"])
	var my_lat := float(c0.get("lat", 0.0))
	var lane: float = course.lane_w
	var ahead := []     # [navetta, passi], dalla più vicina
	var behind := []
	for q in _on_track(p):
		if q.finish_round != 0:
			continue
		var d: int = my_togo - int(cell(q.cell)["togo"])
		if d > 0:
			ahead.append([q, d])
		elif d < 0:
			behind.append([q, -d])
	ahead.sort_custom(func(x, y): return int(x[1]) < int(y[1]))
	behind.sort_custom(func(x, y): return int(x[1]) < int(y[1]))
	var vis_ahead := ahead.filter(func(x): return can_see(p, x[0]))
	var leader: Player = null
	for q in order:
		if racing(q):
			leader = q
			break
	var hp_left: int = p.max_dents - p.dents       # danni interi che regge ancora
	var dv: float = 1.0 + 0.4 * p.dents            # quanto mi costa mezzo danno
	if hp_left <= 0:
		dv *= 2.2
	elif hp_left == 1:
		dv *= 1.5
	var opts := []      # [chiave, livello, valore, bersaglio]
	var has := func(k: String) -> bool: return p.mounted.has(k)
	# ---- ATTACCHI ----
	if has.call("sn"):
		for x in vis_ahead + behind:
			var q: Player = x[0]
			if not can_see(p, q):
				continue
			var d: int = int(x[1]) if ahead.has(x) else -int(x[1])
			var imp := _ai_importance(p, q, d, leader, endgame)
			var edge := int(edge_info(q.cell)[0])
			var guard := 1.0
			if _ai_can(q, "sh"):
				guard *= 0.75
			if _ai_can(q, "ec"):
				guard *= 0.9
			for lv in [1, 2, 3]:
				var ch := sniper_chance(lv, 5, edge, 0) * guard
				opts.append(["sn", lv, ch * imp * (2.0 if lv == 3 else 1.0), q.id])
	if has.call("ms") and not vis_ahead.is_empty():
		# il missile parte dritto dopo la mia mossa: serve qualcuno davanti a tiro
		for lv in [1, 2, 3]:
			var best := 0.0
			for x in vis_ahead:
				var q: Player = x[0]
				var d := int(x[1])
				if d + 1 > int(MISSILE_RANGES[lv - 1]) + 2:
					continue
				var dl: float = absf(float(cell(q.cell).get("lat", 0.0)) - my_lat) / lane
				var ph: float = clamp(0.7 - 0.12 * dl, 0.3, 0.7)
				if d + 2 > int(MISSILE_RANGES[lv - 1]):
					ph *= 0.6
				if _ai_can(q, "cm") or _ai_can(q, "ec"):
					ph *= 0.65
				best = max(best, ph * _ai_importance(p, q, d, leader, endgame))
			if best > 0.0:
				opts.append(["ms", lv, best, -1])
	if has.call("rf") and not vis_ahead.is_empty():
		var vals := []
		for x in vis_ahead:
			if int(x[1]) <= 6:
				var q: Player = x[0]
				vals.append(0.7 * _ai_importance(p, q, int(x[1]), leader, endgame) * (0.55 if _ai_can(q, "sh") else 1.0))
		var tot := 0.0
		for i in mini(vals.size(), 3):
			tot += float(vals[i])
			opts.append(["rf", i + 1, tot, -1])
	if has.call("mi") and not behind.is_empty():
		# mine: servono inseguitori; chi è ultimo non le usa
		var foll := 0.0
		for x in behind:
			if int(x[1]) <= 8:
				foll += (0.55 - 0.04 * float(x[1])) * (0.7 if _ai_can(x[0], "ra") or _ai_can(x[0], "sa") else 1.0)
		foll = min(foll, 1.1)
		if foll > 0.0:
			for lv in [1, 2, 3]:
				opts.append(["mi", lv, foll * [1.0, 1.8, 2.4][lv - 1], -1])
	if has.call("sc") and not behind.is_empty():
		var close := 0
		for x in behind:
			if int(x[1]) <= 4:
				close += 1
		if close > 0:
			var base: float = 0.55 + 0.25 * min(close, 3) + (0.3 if rank == 0 else 0.0)
			opts.append(["sc", 1, base * 0.7, -1])
			opts.append(["sc", 2, base * 1.6, -1])
			opts.append(["sc", 3, base * 2.1, -1])
	# ---- DIFESE: contano i gadget che gli avversari hanno montato e possono pagare ----
	var exp_sn := 0.0       # mezzi danni attesi dai cecchini
	var exp_rf := 0.0
	var exp_ms := 0.0
	var first: bool = ahead.is_empty()
	for q in players:
		if q == p or not racing(q) or q.cell < 0:
			continue
		var d: int = my_togo - int(cell(q.cell)["togo"])     # > 0: q è davanti a me
		if _ai_can(q, "sn"):
			exp_sn += (0.4 if first else (0.22 if rank == 1 else 0.1)) * (1.2 if d < 0 else 0.7)
		if d < 0 and -d <= 7 and _ai_can(q, "rf"):
			exp_rf += 0.4
		if d < 0 and -d <= 11 and _ai_can(q, "ms"):
			var dl: float = absf(float(cell(q.cell).get("lat", 0.0)) - my_lat) / lane
			exp_ms += 0.4 if dl < 0.6 else 0.22
	if has.call("sh") and exp_sn + exp_rf + exp_ms > 0.0:
		for lv in [1, 2, 3]:
			opts.append(["sh", lv, dv * (exp_sn * [0.6, 0.9, 1.0][lv - 1] + exp_rf + exp_ms * 0.2 * lv), -1])
	if has.call("cm") and exp_ms > 0.0:
		opts.append(["cm", 1, dv * exp_ms * 0.7, -1])
		opts.append(["cm", 2, dv * exp_ms * 0.85, -1])
		opts.append(["cm", 3, dv * exp_ms + exp_ms * 0.6, -1])
	if has.call("ec") and exp_ms + exp_sn > 0.0:
		opts.append(["ec", 1, dv * exp_ms * 0.9, -1])
		opts.append(["ec", 2, dv * (exp_ms * 0.9 + exp_sn * 0.6), -1])
		opts.append(["ec", 3, dv * (exp_ms + exp_sn * 0.6), -1])
	if has.call("nb"):
		var units: int = p.dents * 2 + (1 if p.half else 0)
		if units > 0:
			var hv: float = 0.75 + 0.3 * p.dents
			if hp_left <= 1:
				hv *= 1.7
			for lv in [1, 2, 3]:
				opts.append(["nb", lv, hv * min(lv, units), -1])
	if has.call("an"):
		var risk := 0.0
		for x in behind:
			var q: Player = x[0]
			# l'arpione prende la navetta più vicina davanti: sono io?
			if int(x[1]) <= HOOK_RANGE and _ai_can(q, "ho") and hook_target(q) == p:
				risk += 0.45
			if int(x[1]) <= 2 and _ai_can(q, "bl"):
				risk += 0.2
		for x in ahead:
			if int(x[1]) <= 2 and _ai_can(x[0], "bl"):
				risk += 0.2
		if risk > 0.0:
			opts.append(["an", 1, risk * (2.6 if endgame else 2.0), -1])
	if has.call("ra"):
		var near_m := 0
		var mid_m := 0
		for mc in mines:
			if int(mines[mc]) == p.id:
				continue
			var dm: int = my_togo - int(cell(int(mc))["togo"])
			if dm >= 0 and dm <= 6:
				near_m += 1
			elif dm > 6 and dm <= 12:
				mid_m += 1
		if near_m > 0:
			opts.append(["ra", 1, dv * 0.45 * min(near_m, 3), -1])
		if near_m + mid_m > near_m:
			opts.append(["ra", 2, dv * 0.4 * min(near_m + mid_m, 4), -1])
	# ---- MOVIMENTO ----
	var nl := course.next_limit(float(c0["s"]))
	var dcur := 99.0
	var lim := 99
	if not nl.is_empty():
		dcur = (float(nl["s"]) - float(c0["s"])) / course.cell_len
		lim = int(nl["lim"]) + p.curve_mod
	var S0: int = p.L + p.R - p.B
	var traffic := 0         # navette subito davanti (possono bloccarmi)
	for x in ahead:
		if int(x[1]) <= 3:
			traffic += 1
	if has.call("bo"):
		# vale se c'è strada libera: chi insegue recupera, chi è in testa allunga solo se tallonato
		var cellv := 0.42
		if not ahead.is_empty():
			cellv += 0.06 * min(rank, 3)
			if int(ahead[0][1]) <= 5:
				cellv += 0.1
		elif not behind.is_empty() and int(behind[0][1]) <= 4:
			cellv += 0.06
		else:
			cellv -= 0.1
		if endgame:
			cellv += 0.15
		if traffic > 0 and level(a, "sa") == 0:
			cellv -= 0.08 * traffic
		for lv in [1, 2, 3]:
			var add := int(BOOST_VALUES[lv - 1])
			# la curva: con la spinta la velocità non deve superare il limite quando ci arrivo
			if dcur <= float(S0 + add) + 1.0 and S0 + add > lim:
				continue
			opts.append(["bo", lv, cellv * add, -1])
	if has.call("st") and dcur <= 7.0:
		var need: int = S0 - lim
		for lv in [1, 2, 3]:
			var v: float = 0.95 * min(lv, need) if need > 0 else 0.3 * lv
			if need > 0 and dcur > float(S0):
				v *= 0.6
			opts.append(["st", lv, v + 0.08 * min(rank, 3), -1])
	if has.call("ho"):
		# l'arpione serve a chi insegue: più indietro sono e più vale, soprattutto sul primo
		var t := hook_target(p)
		if t != null:
			var d: int = my_togo - int(cell(t.cell)["togo"])
			var w: float = 0.85 + 0.12 * min(rank, 3) + (0.35 if t == leader else 0.0) + (0.4 if endgame else 0.0)
			if _ai_can(t, "an"):
				w *= 0.7
			opts.append(["ho", 1, w * 1.0, -1])
			opts.append(["ho", 2, w * 1.9, -1])
			opts.append(["ho", 3, w * (0.75 * d + 0.3), -1])
	if has.call("bl"):
		var nn := 0
		var ne := 0
		for x in vis_ahead + behind:
			if int(x[1]) <= 2:
				nn += 1
				if int(edge_info((x[0] as Player).cell)[0]) == 0:
					ne += 1
		if nn > 0:
			opts.append(["bl", 1, 0.3 * nn + 0.7 * ne, -1])
			opts.append(["bl", 2, 0.4 * nn + 0.8 * ne + 0.3, -1])
	if has.call("sa"):
		var mines_near := 0
		for mc in mines:
			if int(mines[mc]) != p.id:
				var dm: int = my_togo - int(cell(int(mc))["togo"])
				if dm > 0 and dm <= 8:
					mines_near += 1
		if traffic > 0:
			opts.append(["sa", 1, 0.45 + 0.3 * traffic, -1])
		if mines_near > 0:
			opts.append(["sa", 2, 0.45 + 0.3 * traffic + dv * 0.4 * min(mines_near, 3), -1])
	if has.call("df") and traffic > 0:
		opts.append(["df", 1, 0.35 + 0.25 * traffic, -1])
	# ---- scelta: prima ciò che rende di più rispetto ai punti che costa ----
	for o in opts:
		o[2] = float(o[2]) * randf_range(0.88, 1.12) * float(ai_tune.get(String(o[0]), 1.0))
	var left := cap
	var def_taken := 0
	var atk_taken := false
	while left > 0:
		var best = null
		var best_net := 0.0
		for o in opts:
			var k := String(o[0])
			if a.has(k) or int(o[1]) > left or int(o[1]) > max_level(k):
				continue
			var v := float(o[2])
			if k in ["sh", "cm", "ec"] and def_taken > 0:
				v *= 0.45          # una difesa c'è già: le altre servono meno
			if k == "st" and a.has("bo"):
				continue           # spinta e curva non vanno insieme
			if k == "bo" and a.has("st"):
				continue
			if k in ["mi", "sc"] and (a.has("mi") or a.has("sc")):
				v *= 0.5
			var net: float = v - thr * int(o[1])
			if net > best_net:
				best_net = net
				best = o
		if best == null:
			break
		var bk := String(best[0])
		a[bk] = int(best[1])
		if bk == "sn":
			a["snt"] = int(best[3])
		if bk in ["sh", "cm", "ec"]:
			def_taken += 1
		if bk in ["sn", "ms", "rf"]:
			atk_taken = true
		left -= int(best[1])
	# EMP: solo insieme a un attacco, contro vicini che possono difendersi
	if atk_taken and left > 0 and p.mounted.has("em"):
		for x in vis_ahead + behind:
			var q: Player = x[0]
			if int(x[1]) <= 2 and (_ai_can(q, "sh") or _ai_can(q, "ec") or _ai_can(q, "cm")) and wealth > 0.7:
				a["em"] = 1 if int(x[1]) <= 1 else mini(2, left)
				break
	if not alloc_ok(p, a):
		return {}
	return a

## Mossa che sfrutta i gadget accesi nel turno: finire dietro a qualcuno nella sua corsia con
## il missile, a tiro con la raffica, accanto a chi sta sul bordo con l'onda d'urto.
func _ai_gadget_bonus(p: Player, o: Dictionary) -> float:
	var end := int(o["end"])
	var s := 0.0
	var occ := {}
	for q in _on_track(p):
		if q.finish_round == 0 and can_see(p, q):
			occ[q.cell] = q
	var ms := level(p.al, "ms")
	if ms > 0:
		var c := end
		for i in int(MISSILE_RANGES[ms - 1]):
			c = _straight(c)
			if c < 0:
				break
			if occ.has(c):
				s += 16.0
				break
	var rf := level(p.al, "rf")
	if rf > 0:
		var et := int(cell(end)["togo"])
		var n := 0
		for qc in occ:
			var d: int = et - int(cell(int(qc))["togo"])
			if d > 0 and d <= 6:
				n += 1
		s += 7.0 * min(n, rf)
	var bl := level(p.al, "bl")
	if bl > 0:
		var near := _near_cells(end, bl)
		for qc in occ:
			if near.has(int(qc)):
				s += 2.0 + (7.0 if int(edge_info(int(qc))[0]) == 0 else 0.0)
	return s
