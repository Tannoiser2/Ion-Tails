class_name DiceCatalog
extends RefCounted
## Dynamic Dice Engine: catalogo dei componenti e dei gadget (solo dati, nessuna regola).
## Le chiavi dei gadget e gli indici hull/eng/mt/bat sono gli stessi dell'officina classica
## (ShipBuild, SledGame.GADGETS): una navetta DDE è lo stesso dizionario {hull, eng, mt, bat, g}.
## Fonte: SPECIFICA.md e dde/REGOLAMENTO.md del passaggio di consegne (variante V2), verificati
## sul simulatore storico dde_sim.gd.

const CREDITS := 15
const GADGET_COST := 1

## Telaio (vecchio «eng»): [nome, costo, generazione, distribuzione]
const FRAMES := [
	["Economico", 0, 4, 3],
	["Bilanciato", 1, 5, 4],
	["Turbo", 4, 6, 5],
]
## Scafo: [nome, costo, danni interi che la distruggono]
const HULLS := [
	["Leggero", 0, 4],
	["Medio", 2, 5],
	["Pesante", 4, 6],
]
## Motori (coppia, vecchio «mt»): [nome, costo, effetto DDE]
const MOTORS := [
	["Normale", 0, "nessun effetto"],
	["Stabile", 2, "i due motori possono ricevere valori consecutivi"],
	["Agile", 2, "+1 al dado più basso del lancio (fino a 6)"],
	["Potente", 2, "+1 alla generazione"],
	["Ionico", 2, "a inizio turno libera un dado ancora in ricarica"],
]
const MT_STABILE := 1
const MT_AGILE := 2
const MT_POTENTE := 3
const MT_IONICO := 4
## Batteria: [nome, costo, capacità (dadi totali, guida compresa), accumulo]
const BATTERIES := [
	["Piccola", 0, 8, 1],
	["Media", 2, 9, 1],
	["Grande", 4, 11, 2],
]

const ORDER := ["sn", "mi", "ms", "em", "sc", "rf", "sh", "ra", "cm", "ec", "nb", "an", "bo", "ho", "bl", "st", "sa", "df"]
const CATS := ["Attacchi", "Difese", "Movimento"]
## chiave -> {n: nome, cat, f: facce ammesse, cd: ricarica del dado, dev: ricarica del dispositivo (solo V3),
##            max: livello massimo, lv: effetto per livello (testo breve)}
const GADGETS := {
	"sn": {"n": "Cecchino", "cat": 0, "f": [4, 5, 6], "cd": 2, "dev": 0, "max": 3, "lv": ["mira 55%, mezzo danno", "mira 80%, mezzo danno", "mira 95%, un danno"]},
	"mi": {"n": "Mine", "cat": 0, "f": [1, 2, 3], "cd": 1, "dev": 0, "max": 3, "lv": ["1 mina dietro di te", "2 mine", "3 mine"]},
	"ms": {"n": "Missile", "cat": 0, "f": [4, 5, 6], "cd": 2, "dev": 1, "max": 3, "lv": ["gittata 5, mezzo danno", "gittata 7", "gittata 10"]},
	"em": {"n": "Impulso EMP", "cat": 0, "f": [2, 4, 6], "cd": 2, "dev": 2, "max": 3, "lv": ["spegne le difese entro 1 casella", "entro 2 caselle", "entro 3 caselle"]},
	"sc": {"n": "Scia di sabbia", "cat": 0, "f": [1, 2, 3], "cd": 1, "dev": 0, "max": 3, "lv": ["sabbia sulla casella dietro", "cono di 2 file", "cono di 3 file"]},
	"rf": {"n": "Raffica ionica", "cat": 0, "f": [3, 4, 5, 6], "cd": 2, "dev": 1, "max": 3, "lv": ["1 bersaglio davanti entro 6", "2 bersagli", "3 bersagli"]},
	"sh": {"n": "Scudo", "cat": 1, "f": [1, 2, 3, 4, 5, 6], "cd": 1, "dev": 0, "max": 3, "lv": ["cecchini -40%, missili parati 20%", "cecchini -80%, missili 40%", "cecchini a vuoto, missili 60%"]},
	"ra": {"n": "Radar", "cat": 1, "f": [2, 4, 6], "cd": 0, "dev": 0, "max": 3, "lv": ["raggio 6", "raggio 12", "raggio 24"]},
	"cm": {"n": "CME", "cat": 1, "f": [1, 3, 5], "cd": 1, "dev": 0, "max": 3, "lv": ["devia il missile di 1 corsia", "fino a 2 corsie", "il missile esplode sul tiratore"]},
	"ec": {"n": "Esca olografica", "cat": 1, "f": [1, 6], "cd": 1, "dev": 0, "max": 3, "lv": ["assorbe un missile", "inganna anche i cecchini", "regge due missili"]},
	"nb": {"n": "Nanobot", "cat": 1, "f": [1, 2, 3], "cd": 2, "dev": 1, "max": 3, "lv": ["ripara mezzo danno", "ripara un danno", "ripara un danno e mezzo"]},
	"an": {"n": "Campo di distorsione", "cat": 1, "f": [2, 4, 6], "cd": 1, "dev": 0, "max": 3, "lv": ["immune ad arpione e onda", "anche al deflettore", "anche all'EMP"]},
	"bo": {"n": "Postbruciatore", "cat": 2, "f": [5, 6], "cd": 1, "dev": 0, "max": 3, "lv": ["+2 velocità", "+3 velocità", "+4 velocità"]},
	"ho": {"n": "Arpione", "cat": 2, "f": [5, 6], "cd": 3, "dev": 2, "max": 1, "lv": ["tira indietro di 2 caselle chi è davanti (entro 6)"]},
	"bl": {"n": "Onda d'urto", "cat": 2, "f": [2], "cd": 3, "dev": 2, "max": 1, "lv": ["spinge di una corsia chi è entro 1 casella"]},
	"st": {"n": "Stabilizzatori", "cat": 2, "f": [1, 2, 3], "cd": 0, "dev": 0, "max": 3, "lv": ["+1 al limite delle curve", "+2 al limite", "+3 al limite"]},
	"sa": {"n": "Salto gravitazionale", "cat": 2, "f": [4, 5, 6], "cd": 1, "dev": 0, "max": 3, "lv": ["scavalca le navette", "anche le mine", "anche la sabbia"]},
	"df": {"n": "Deflettore inerziale", "cat": 2, "f": [1, 2, 3], "cd": 0, "dev": 0, "max": 3, "lv": ["nessun danno dagli urti fra navette", "anche dai bordi", "sposta l'altra navetta e le fa 1 danno"]},
}
## Gadget di difesa che un EMP spegne (come in SledGame: scudo, CME, radar, esca, campo).
const EMP_TARGETS := ["sh", "cm", "ra", "ec", "an"]
const BOOST := [2, 3, 4]

## Varianti di regole. V2 = candidato di base; V3 = V2 + ricarica del dispositivo (sperimentale).
const RULES := {
	"V2": {"dev_cd": false, "label": "V2 base"},
	"V3": {"dev_cd": true, "label": "V3 sperimentale"},
}

## Modelli della variante V2 (stessi del laboratorio storico).
const PRESETS := [
	{"name": "Standard", "hull": 1, "eng": 1, "mt": 0, "bat": 1, "g": ["sn", "mi", "ms", "sh", "ho", "sa", "bo", "st", "df", "nb"]},
	{"name": "Sprinter", "hull": 0, "eng": 2, "mt": 3, "bat": 1, "g": ["bo", "st", "sa", "sh", "df", "ra", "cm"]},
	{"name": "Tecnico", "hull": 1, "eng": 1, "mt": 1, "bat": 1, "g": ["st", "df", "sa", "ho", "sh", "nb", "ra"]},
	{"name": "Predatore", "hull": 0, "eng": 1, "mt": 0, "bat": 2, "g": ["sn", "mi", "ms", "em", "sc", "rf", "ho", "bl"]},
	{"name": "Endurance", "hull": 2, "eng": 0, "mt": 4, "bat": 1, "g": ["sh", "cm", "ec", "nb", "an", "ra", "st"]},
	{"name": "Agile", "hull": 0, "eng": 1, "mt": 2, "bat": 1, "g": ["bo", "st", "sa", "df", "ec", "sc", "bl", "nb", "an"]},
]

static func idx(cfg: Dictionary, k: String, d: int, hi: int) -> int:
	return clampi(int(cfg.get(k, d)), 0, hi)

## Configurazione ripulita: indici nei limiti, gadget noti, senza doppioni, nell'ordine del catalogo.
static func clean(cfg: Dictionary) -> Dictionary:
	var g := []
	var src = cfg.get("g", [])
	if src is Array:
		for k in ORDER:
			if src.has(k):
				g.append(k)
	return {"name": str(cfg.get("name", "Navetta")), "hull": idx(cfg, "hull", 1, 2), "eng": idx(cfg, "eng", 1, 2),
		"mt": idx(cfg, "mt", 0, 4), "bat": idx(cfg, "bat", 1, 2), "g": g}

static func cost(cfg: Dictionary) -> int:
	var c := clean(cfg)
	return int(HULLS[c["hull"]][1]) + int(FRAMES[c["eng"]][1]) + int(MOTORS[c["mt"]][1]) + int(BATTERIES[c["bat"]][1]) + (c["g"] as Array).size() * GADGET_COST

static func capacity(cfg: Dictionary) -> int:
	return int(BATTERIES[idx(cfg, "bat", 1, 2)][2])

static func store_limit(cfg: Dictionary) -> int:
	return int(BATTERIES[idx(cfg, "bat", 1, 2)][3])

static func generation(cfg: Dictionary) -> int:
	return int(FRAMES[idx(cfg, "eng", 1, 2)][2]) + (1 if idx(cfg, "mt", 0, 4) == MT_POTENTE else 0)

static func distribution(cfg: Dictionary) -> int:
	return int(FRAMES[idx(cfg, "eng", 1, 2)][3])

static func hull_max(cfg: Dictionary) -> int:
	return int(HULLS[idx(cfg, "hull", 1, 2)][2])

static func gname(k: String) -> String:
	return String(GADGETS[k]["n"])

static func faces_text(k: String) -> String:
	var f: Array = GADGETS[k]["f"]
	if f.size() == 6:
		return "qualsiasi faccia"
	var s := PackedStringArray()
	for v in f:
		s.append(str(v))
	return ", ".join(s)

static func preset(name: String) -> Dictionary:
	for p in PRESETS:
		if String(p["name"]) == name:
			return clean(p)
	return clean(PRESETS[0])
