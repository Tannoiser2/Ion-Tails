class_name DiceBench
extends RefCounted
## Banco prova del Dice Lab: due droni bersaglio e gli effetti dei gadget in forma ridotta.
## NON è la pista: serve a vedere livelli, bersagli validi e non validi, scudi e danni con le
## stesse cifre di SledGame (mira del cecchino, gittate, parate dello scudo, riparazioni).
## La sorte degli effetti usa un generatore proprio, separato da quello dei dadi.

const MISSILE_RANGES := [5, 7, 10]
const SHIELD_PARRY := [0.2, 0.4, 0.6]
const HOOK_RANGE := 6
const BURST_RANGE := 6
const NANO_HALVES := [1, 2, 3]

var targets := []
var rng := RandomNumberGenerator.new()
var mines := 0
var sand := 0

func _init(seed_value := 1) -> void:
	reset(seed_value)

func reset(seed_value := 1) -> void:
	rng.seed = hash("banco:%d" % seed_value)
	mines = 0
	sand = 0
	targets = [
		{"n": "Drone A", "dist": 3, "lane": 0, "shield": 0, "half": 0, "off": false, "note": "in attesa"},
		{"n": "Drone B", "dist": 6, "lane": 1, "shield": 1, "half": 0, "off": false, "note": "in attesa"},
	]

## Mira del cecchino come in SledGame.sniper_chance (bersaglio a velocità 4, accanto alla parete).
static func sniper_chance(lv: int, shield: int) -> float:
	return clamp(0.3 + 0.25 * lv - 0.4 * shield, 0.0, 0.95)

func _hit(t: Dictionary, halves: int) -> String:
	t["half"] = int(t["half"]) + halves
	var s := "mezzo danno" if halves == 1 else "un danno"
	if int(t["half"]) >= 10:
		t["half"] = 0
		return s + ", drone distrutto e sostituito"
	return s

func _shield(t: Dictionary) -> int:
	return 0 if t["off"] else int(t["shield"])

## Bersagli davanti entro r caselle, dal più vicino.
func _ahead(r: int) -> Array:
	var out := []
	for t in targets:
		if int(t["dist"]) >= 1 and int(t["dist"]) <= r:
			out.append(t)
	out.sort_custom(func(a, b): return int(a["dist"]) < int(b["dist"]))
	return out

## Risolve i gadget attivati in questo turno. levels: {chiave: livello}; sn_target: indice del drone.
## Ordine del banco: arpione, EMP, cecchino, missile, raffica, mine e scia, nanobot, onda d'urto.
## Restituisce le righe per il diario. I danni della navetta si leggono e si scrivono sul motore.
func resolve(levels: Dictionary, sn_target: int, eng: DiceEngine) -> Array:
	var out := []
	for t in targets:
		t["off"] = false
		t["note"] = ""
	if levels.has("ho"):
		var a := _ahead(HOOK_RANGE)
		if a.is_empty():
			out.append("Arpione: nessun drone davanti entro %d caselle, colpo a vuoto" % HOOK_RANGE)
		else:
			var t: Dictionary = a[0]
			var n: int = mini(2, int(t["dist"]) - 1)
			t["dist"] = int(t["dist"]) - n
			t["note"] = "agganciato"
			out.append(("Arpione: %s tirato indietro di %d, ora a %d" % [t["n"], n, int(t["dist"])]) if n > 0 else "Arpione: %s è già a contatto, non si sposta" % t["n"])
	if levels.has("em"):
		var lv := int(levels["em"])
		var hit := []
		for t in targets:
			if int(t["dist"]) <= lv and int(t["shield"]) > 0:
				t["off"] = true
				t["note"] = "scudo spento"
				hit.append(t["n"])
		out.append("EMP livello %d: %s" % [lv, ("spento lo scudo di " + ", ".join(hit)) if not hit.is_empty() else "nessuna difesa entro %d caselle" % lv])
	if levels.has("sn"):
		var lv := int(levels["sn"])
		var t: Dictionary = targets[clampi(sn_target, 0, targets.size() - 1)]
		var ch := sniper_chance(lv, _shield(t))
		if rng.randf() < ch:
			t["note"] = "colpito"
			out.append("Cecchino livello %d su %s (mira %d%%): a segno, %s" % [lv, t["n"], int(round(ch * 100)), _hit(t, 2 if lv >= 3 else 1)])
		else:
			t["note"] = "mancato"
			out.append("Cecchino livello %d su %s (mira %d%%): mancato" % [lv, t["n"], int(round(ch * 100))])
	if levels.has("ms"):
		var lv := int(levels["ms"])
		var rg := int(MISSILE_RANGES[lv - 1])
		var hit_t := {}
		for t in _ahead(rg):
			if int(t["lane"]) == 0:
				hit_t = t
				break
		if hit_t.is_empty():
			out.append("Missile livello %d (gittata %d): nessun drone nella tua corsia a tiro" % [lv, rg])
		elif _shield(hit_t) > 0 and rng.randf() < float(SHIELD_PARRY[_shield(hit_t) - 1]):
			hit_t["note"] = "parato"
			out.append("Missile livello %d: lo scudo di %s lo ferma" % [lv, hit_t["n"]])
		else:
			hit_t["note"] = "colpito"
			out.append("Missile livello %d su %s: a segno, %s" % [lv, hit_t["n"], _hit(hit_t, 1)])
	if levels.has("rf"):
		var lv := int(levels["rf"])
		var a := _ahead(BURST_RANGE)
		if a.is_empty():
			out.append("Raffica ionica livello %d: nessun drone davanti entro %d" % [lv, BURST_RANGE])
		for i in mini(lv, a.size()):
			var t: Dictionary = a[i]
			if _shield(t) > 0:
				t["note"] = "scudo"
				out.append("Raffica ionica: lo scudo di %s la annulla" % t["n"])
			else:
				t["note"] = "colpito"
				out.append("Raffica ionica su %s: %s" % [t["n"], _hit(t, 1)])
	if levels.has("mi"):
		mines += int(levels["mi"])
		out.append("Mine: %d sganciate dietro (in tutto %d)" % [int(levels["mi"]), mines])
	if levels.has("sc"):
		sand += 1
		out.append("Scia di sabbia livello %d: %s" % [int(levels["sc"]), DiceCatalog.GADGETS["sc"]["lv"][int(levels["sc"]) - 1]])
	if levels.has("nb"):
		var lv := int(levels["nb"])
		var before := int(eng.st["dmg"])
		var fix: int = mini(before, int(NANO_HALVES[lv - 1]))
		eng.set_damage_half(before - fix)
		out.append("Nanobot livello %d: %s" % [lv, ("riparati %s danni" % half_text(fix)) if fix > 0 else "nessun danno da riparare"])
	if levels.has("bl"):
		var hit := []
		for t in targets:
			if int(t["dist"]) <= 1:
				t["lane"] = int(t["lane"]) + 1
				t["note"] = "spinto"
				hit.append(t["n"])
		out.append("Onda d'urto: %s" % (("spinto di una corsia " + ", ".join(hit)) if not hit.is_empty() else "nessun drone entro 1 casella"))
	for k in ["bo", "st", "sa", "df", "sh", "ra", "cm", "ec", "an"]:
		if levels.has(k):
			var lv := int(levels[k])
			out.append("%s livello %d: %s" % [DiceCatalog.gname(k), lv, DiceCatalog.GADGETS[k]["lv"][lv - 1]])
	return out

## Mezzi danni in parole: 0, ½, 1, 1½...
static func half_text(h: int) -> String:
	if h == 1:
		return "½"
	return "%d%s" % [h / 2, "½" if h % 2 == 1 else ""]
