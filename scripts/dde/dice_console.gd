class_name DiceConsole
extends Control
## Console dei dadi per la gara in pista (Dynamic Dice Engine): la plancia di chi gioca, nel
## pannello accanto alla pista. Mostra i tre dadi di guida, i gadget montati con i loro slot,
## il lancio, l'accumulatore e i dadi in ricarica. Durante la programmazione si tocca un dado e
## poi la destinazione, oppure lo si trascina; un tocco su un dado assegnato lo riporta nel lancio.
## Le regole stanno in DiceEngine: la console prepara un «piano» e lo consegna con `confirmed`.
## Tutto è disegnato su riquadri calcolati in _layout: nessun testo va a capo da solo.

signal confirmed(plan: Dictionary, snt: int)
## Il piano è cambiato: {slot: valore di guida} dei dadi messi sulla guida (per l'anteprima in pista).
signal changed(drive: Dictionary)

const CAT_COL := [Color("e2523d"), Color("3aa4ea"), Color("e9b526")]
const C_ACC := Color("48cf8e")
const C_CD := Color("8492a3")
const C_DRV := Color("ffb347")
const C_OK := Color("5ff2ff")
const TOKEN_SIZE := Vector2(471, 118)
const SLOT_LABEL := {"L": "MOTORE SX", "B": "FRENO", "R": "MOTORE DX"}

var eng: DiceEngine
var live := false              # true = si sta programmando
var plan := DiceEngine.empty_plan()
var undo: Array = []
var sel := -1
var targets: Array = []        # bersagli del cecchino: [{id, name, color}]
var snt := -1
var msg := ""
var msg_err := false
var shown_levels := {}         # a turno confermato: i gadget attivati (restano accesi)

var _R := {}
var _cards := {}
var _anch := {}
var _hot: Array = []
var _views := {}
var _tex := {}
var _dice: Control
var _b_undo: Button
var _b_clear: Button
var _b_go: Button
var _press := {}
var _drag := false
var _drag_id := -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(300, 380)
	clip_contents = true
	_dice = Control.new()
	_dice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dice)
	_b_undo = _mk("Annulla", act_undo)
	_b_clear = _mk("Azzera", act_clear)
	_b_go = UIKit.cta("CONFERMA")
	_b_go.custom_minimum_size = Vector2.ZERO
	_b_go.size_flags_horizontal = 0
	_b_go.add_theme_font_size_override("font_size", 20)
	_b_go.pressed.connect(act_confirm)
	add_child(_b_go)
	resized.connect(_relayout)
	_relayout()

func _mk(text: String, cb: Callable) -> Button:
	var b := UIKit.button(text)
	b.custom_minimum_size = Vector2.ZERO
	b.size_flags_horizontal = 0
	b.add_theme_font_size_override("font_size", 16)
	b.clip_text = true
	b.pressed.connect(cb)
	add_child(b)
	return b

## Collega la console ai dadi di una navetta. is_live: si programma adesso (dopo il lancio);
## rolled: dadi appena tirati (si animano); tg: bersagli possibili del cecchino.
func bind(e: DiceEngine, is_live: bool, rolled: Array = [], tg: Array = [], hint := "") -> void:
	if e != eng:
		for id in _views.keys():
			(_views[id] as DieView).queue_free()
		_views = {}
	eng = e
	live = is_live and e.st["phase"] == "program"
	plan = DiceEngine.empty_plan()
	undo = []
	sel = -1
	targets = tg
	var ok := false
	for t in targets:
		if int(t["id"]) == snt:
			ok = true
	if not ok:
		snt = int(targets[0]["id"]) if not targets.is_empty() else -1
	if hint != "":
		say(hint)
	elif live:
		say("Nessun dado in questo turno: conferma e prosegui con la guida che hai." if e.zone("pool").is_empty() else "Tocca un dado e poi dove metterlo, oppure trascinalo. La guida resta com'è se non la cambi.")
	if is_inside_tree():
		_layout()
		_sync(rolled)

func say(t: String, err := false) -> void:
	msg = t
	msg_err = err
	queue_redraw()

func _token(k: String) -> Texture2D:
	if not _tex.has(k):
		var p := "res://assets/gadgets/%s.webp" % k
		_tex[k] = load(p) if ResourceLoader.exists(p) else null
	return _tex[k]

func _drive_vals() -> Dictionary:
	var out := {}
	for s in plan["drv"]:
		out[s] = DiceEngine.drive_value(int(eng.die(int(plan["drv"][s]))["v"]))
	return out

func _touched() -> void:
	_sync()
	changed.emit(_drive_vals())

# ---------- azioni ----------
## Perché il dado non può andare lì ("" = può): le regole dei dadi più quelle della gara
## (il cecchino vuole un bersaglio ancora in corsa).
func why_not(id: int, dest: Dictionary) -> String:
	if String(dest.get("t", "")) == "gad" and String(dest.get("k", "")) == "sn" and targets.is_empty():
		return "Il cecchino non ha bersagli: nessun'altra navetta è in corsa"
	return eng.why_not(plan, id, dest)

func act_assign(id: int, dest: Dictionary) -> bool:
	if not live:
		return false
	var err := why_not(id, dest)
	if err != "":
		say(err, true)
		_sync()
		return false
	var r := eng.plan_add(plan, id, dest)
	undo.append(plan)
	plan = r["plan"]
	sel = -1
	var d := eng.die(id)
	match String(dest["t"]):
		"drv":
			say("Dado %d sul %s%s." % [int(d["v"]), DiceEngine.SLOT_NAMES[dest["s"]], " (sulla guida vale 5)" if int(d["v"]) == 6 else ""])
		"gad":
			var lv: int = (plan["gad"][dest["k"]] as Array).size()
			say("%s livello %d: %s." % [DiceCatalog.gname(dest["k"]), lv, DiceCatalog.GADGETS[dest["k"]]["lv"][lv - 1]])
		"sto":
			say("Dado %d nell'accumulatore: lo ritrovi al prossimo turno." % int(d["v"]))
	_touched()
	return true

func act_unassign(id: int) -> void:
	if not live or DiceEngine.plan_where(plan, id).is_empty():
		return
	undo.append(plan)
	plan = DiceEngine.plan_remove(plan, id)
	say("Dado tornato nel lancio.")
	_touched()

func act_undo() -> void:
	if not live or undo.is_empty():
		return
	plan = undo.pop_back()
	sel = -1
	say("Ultima mossa annullata.")
	_touched()

func act_clear() -> void:
	if not live or DiceEngine.plan_ids(plan).is_empty():
		return
	undo.append(plan)
	plan = DiceEngine.empty_plan()
	sel = -1
	say("Programmazione azzerata.")
	_touched()

func act_confirm() -> void:
	if not live:
		return
	if (plan["gad"] as Dictionary).has("sn") and snt < 0:
		say("Il cecchino non ha bersagli in gara: togli il dado dal cecchino.", true)
		return
	var chk := eng.validate(plan)
	if not chk["ok"]:
		say("Non confermato: %s" % "; ".join(PackedStringArray(chk["errors"])), true)
		return
	confirmed.emit(plan.duplicate(true), snt)

# ---------- disposizione ----------
func _cols_for(n: int, w: float) -> int:
	if n <= 0:
		return 1
	return 3 if (w >= 640.0 and n > 6) else (2 if w >= 290.0 else 1)

func _relayout() -> void:
	_layout()
	_sync()

func _layout() -> void:
	var W := size.x
	var H := size.y
	if W < 80 or H < 80 or eng == null:
		return
	_R = {}
	_cards = {}
	_anch = {}
	_hot = []
	var pad := 4.0
	var gap := 5.0
	var x := pad
	var w := W - 2 * pad
	var y := pad
	_R["msg"] = Rect2(x, y, w, 32)
	y += 32 + gap
	# guida: tre slot a sinistra, numeri a destra
	var dh: float = clamp(H * 0.14, 62.0, 80.0)
	_R["drive"] = Rect2(x, y, w, dh)
	var ds := dh - 24.0
	var step: float = min(ds + 34.0, (w * 0.62) / 3.0)
	var sx := x + 8 + (step - ds) * 0.5
	var order := ["L", "B", "R"]
	for i in 3:
		var r := Rect2(sx + i * step, y + 5, ds, ds)
		_anch["drv:" + order[i]] = r
		_hot.append({"r": r.grow(7), "t": "drv", "s": order[i]})
	_R["stats"] = Rect2(sx + 3 * step, y + 3, x + w - (sx + 3 * step) - 6, dh - 6)
	y += dh + gap
	# dal basso: pulsanti, striscia riserva/ricarica, lancio e accumulo, bersagli del cecchino
	var by := H - pad - 44
	var uw: float = min(104.0, w * 0.24)
	_b_undo.position = Vector2(x, by); _b_undo.size = Vector2(uw, 44)
	_b_clear.position = Vector2(x + uw + gap, by); _b_clear.size = Vector2(uw, 44)
	_b_go.position = Vector2(x + 2 * (uw + gap), by); _b_go.size = Vector2(w - 2 * (uw + gap), 44)
	# riserva e ricarica stanno nell'intestazione del lancio: nessuna riga in più
	var ph: float = clamp(H * 0.14, 64.0, 84.0)
	var py := by - gap - ph
	var nacc := eng.store_limit()
	var asz: float = min(ph - 22.0, 54.0)
	var aw := nacc * asz + (nacc - 1) * 5 + 16
	_R["acc"] = Rect2(x + w - aw, py, aw, ph)
	_R["pool"] = Rect2(x, py, w - aw - gap, ph)
	for i in nacc:
		_anch["acc:%d" % i] = Rect2(_R["acc"].position.x + 8 + i * (asz + 5), py + 18 + (ph - 20 - asz) * 0.5, asz, asz)
	_hot.append({"r": _R["acc"], "t": "sto"})
	_hot.append({"r": _R["pool"], "t": "pool"})
	var np := maxi(1, eng.capacity() - 3)
	var pb := Rect2(_R["pool"].position.x + 6, py + 18, _R["pool"].size.x - 12, ph - 22)
	var psz: float = min(min(pb.size.y, 56.0), (pb.size.x - 4 * (np - 1)) / np)
	for i in np:
		_anch["pool:%d" % i] = Rect2(pb.position.x + i * (psz + 4), pb.position.y + (pb.size.y - psz) * 0.5, psz, psz)
	var bottom := py - gap
	if (eng.cfg()["g"] as Array).has("sn"):
		_R["tgt"] = Rect2(x, bottom - 28, w, 28)
		bottom -= 28 + gap
		var lab := 86.0
		var n := maxi(1, targets.size())
		var tw: float = min(120.0, (w - lab - 4 * (n - 1)) / n)
		for i in targets.size():
			var tr := Rect2(x + lab + i * (tw + 4), _R["tgt"].position.y, tw, 28)
			_R["tgt%d" % i] = tr
			_hot.append({"r": tr, "t": "tgt", "id": int(targets[i]["id"])})
	# gadget: griglia nello spazio che resta
	var keys: Array = eng.cfg()["g"]
	var grid := Rect2(x, y, w, max(0.0, bottom - y))
	_R["grid"] = grid
	var cols := _cols_for(keys.size(), w)
	var rows := int(ceil(float(keys.size()) / cols))
	if rows > 0:
		var cw := (w - gap * (cols - 1)) / cols
		var ch: float = min((grid.size.y - gap * (rows - 1)) / rows, min(92.0, cw * 0.36 + 8.0))
		for i in keys.size():
			var k: String = keys[i]
			var c := Rect2(x + (i % cols) * (cw + gap), y + (i / cols) * (ch + gap), cw, ch)
			_cards[k] = c
			_hot.append({"r": c, "t": "gad", "k": k})
			# scheda stretta: il nome prende tutta la prima riga, gli slot stanno sotto
			var stacked: bool = cw < 215.0
			var ss: float = clamp(ch - 21.0, 14.0, 28.0) if stacked else clamp(ch - 10.0, 18.0, 34.0 if mx_of(k) < 3 else 28.0)
			var mx := int(DiceCatalog.GADGETS[k]["max"])
			for j in mx:
				_anch["gad:%s:%d" % [k, j]] = Rect2(c.end.x - 5 - (mx - j) * (ss + 3) + 3, c.end.y - ss - (3 if stacked else 5), ss, ss)

func mx_of(k: String) -> int:
	return int(DiceCatalog.GADGETS[k]["max"])

# ---------- dadi ----------
func _place_of(d: Dictionary, pool_order: Array) -> Dictionary:
	var id := int(d["id"])
	match String(d["z"]):
		"drv":
			if live and (plan["drv"] as Dictionary).has(d["s"]):
				return {"a": "", "ring": C_CD}
			return {"a": "drv:" + String(d["s"]), "ring": C_DRV}
		"pool":
			var w := DiceEngine.plan_where(plan, id) if live else {}
			match String(w.get("t", "")):
				"drv":
					return {"a": "drv:" + String(w["s"]), "ring": C_OK}
				"gad":
					return {"a": "gad:%s:%d" % [w["k"], (plan["gad"][w["k"]] as Array).find(id)], "ring": CAT_COL[int(DiceCatalog.GADGETS[w["k"]]["cat"])]}
				"sto":
					return {"a": "acc:%d" % (plan["sto"] as Array).find(id), "ring": C_ACC}
			return {"a": "pool:%d" % pool_order.find(id), "ring": Color(0, 0, 0, 0)}
		"acc", "sto":
			var same := []
			for q in eng.zone(String(d["z"])):
				same.append(int(q["id"]))
			return {"a": "acc:%d" % same.find(id), "ring": C_ACC}
		"gad":
			var on := []
			for q in eng.zone("gad"):
				if q["s"] == d["s"]:
					on.append(int(q["id"]))
			return {"a": "gad:%s:%d" % [d["s"], on.find(id)], "ring": CAT_COL[int(DiceCatalog.GADGETS[String(d["s"])]["cat"])]}
	return {"a": "", "ring": Color(0, 0, 0, 0)}

func _sync(rolled: Array = []) -> void:
	if eng == null or _R.is_empty():
		return
	var pool_order := []
	for d in eng.zone("pool"):
		pool_order.append(int(d["id"]))
	for d in eng.st["dice"]:
		var id := int(d["id"])
		var fresh := not _views.has(id)
		if fresh:
			var nv := DieView.new()
			nv.die_id = id
			_dice.add_child(nv)
			_views[id] = nv
		var v: DieView = _views[id]
		var pl := _place_of(d, pool_order)
		# riserva, ricarica e dadi in uscita dalla guida non si disegnano: li conta la striscia in basso
		var shown: bool = String(pl["a"]) != "" and _anch.has(pl["a"])
		var was := v.visible
		v.visible = shown
		if not shown:
			continue
		v.mode = "live"
		v.ring = pl["ring"]
		v.note = "vale 5" if String(pl["a"]).begins_with("drv:") and int(d["v"]) == 6 else ""
		v.selected = id == sel
		v.z_index = 2 if id == sel else 0
		var dv := int(d["v"])
		if String(pl["a"]).begins_with("drv:"):
			dv = DiceEngine.drive_value(dv)
		if v.value != dv or rolled.has(id):
			v.set_face(dv, rolled.has(id))
		if not (_drag and id == _drag_id):
			v.go(_anch[pl["a"]], 0.0 if (fresh or not was) else 0.22)
		v.queue_redraw()
	_b_undo.disabled = not live or undo.is_empty()
	_b_clear.disabled = not live or DiceEngine.plan_ids(plan).is_empty()
	_b_go.disabled = not live
	_b_go.text = "CONFERMA" if live else "IN GARA"
	queue_redraw()

func _die_at(p: Vector2) -> int:
	for id in _views:
		var v: DieView = _views[id]
		if v.visible and Rect2(v.position, v.size).grow(3).has_point(p):
			return id
	return -1

func _hot_at(p: Vector2, kinds: Array = []) -> Dictionary:
	var best := {}
	for h in _hot:
		if (h["r"] as Rect2).has_point(p) and (kinds.is_empty() or kinds.has(h["t"])):
			if best.is_empty() or (h["r"] as Rect2).get_area() < (best["r"] as Rect2).get_area():
				best = h
	return best

func _movable(id: int) -> bool:
	return live and eng.die(id).get("z", "") == "pool"

# ---------- tocchi ----------
func _gui_input(e: InputEvent) -> void:
	if eng == null:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press = {"pos": e.position, "die": _die_at(e.position)}
			_drag = false
		elif not _press.is_empty():
			var id := int(_press["die"])
			if _drag:
				_drop(_drag_id, e.position)
			elif id > 0 and _movable(id):
				tap_die(id)
			else:
				_tap(e.position)
			_press = {}
			_drag = false
			_drag_id = -1
			_sync()
		accept_event()
	elif e is InputEventMouseMotion and not _press.is_empty():
		var id2 := int(_press["die"])
		if not _drag and id2 > 0 and _movable(id2) and e.position.distance_to(_press["pos"]) > 10.0:
			_drag = true
			_drag_id = id2
			sel = id2
			_sync()
		if _drag:
			var v: DieView = _views[_drag_id]
			var s: float = max(v.size.x, 44.0)
			v.size = Vector2(s, s)
			v.position = e.position - v.size * 0.5
			v.z_index = 5

func tap_die(id: int) -> void:
	if not _movable(id):
		return
	var w := DiceEngine.plan_where(plan, id)
	if not w.is_empty():
		if sel > 0 and sel != id and w["t"] == "drv":
			act_assign(sel, {"t": "drv", "s": w["s"]})
			return
		act_unassign(id)
		return
	sel = -1 if sel == id else id
	if sel > 0:
		say("Dado %d scelto: le destinazioni possibili sono accese." % int(eng.die(id)["v"]))
	_sync()

func _tap(p: Vector2) -> void:
	var h := _hot_at(p)
	if h.is_empty():
		sel = -1
		return
	match String(h["t"]):
		"drv", "sto":
			if sel > 0:
				act_assign(sel, {"t": h["t"], "s": h.get("s", "")})
			elif live:
				say("Scegli prima un dado dal lancio.")
		"gad":
			if sel > 0:
				act_assign(sel, {"t": "gad", "k": h["k"]})
			else:
				say(gadget_info(h["k"]))
		"pool":
			sel = -1
		"tgt":
			snt = int(h["id"])
			say("Bersaglio del cecchino cambiato.")

func _drop(id: int, p: Vector2) -> void:
	var h := _hot_at(p, ["drv", "gad", "sto", "pool"])
	sel = -1
	if h.is_empty():
		return
	if h["t"] == "pool":
		act_unassign(id)
	elif h["t"] == "gad":
		act_assign(id, {"t": "gad", "k": h["k"]})
	else:
		act_assign(id, {"t": h["t"], "s": h.get("s", "")})

func gadget_info(k: String) -> String:
	var g: Dictionary = DiceCatalog.GADGETS[k]
	var lv := PackedStringArray()
	for i in (g["lv"] as Array).size():
		lv.append("L%d %s" % [i + 1, g["lv"][i]])
	return "%s (dadi %s, fermo %d): %s." % [g["n"], DiceCatalog.faces_text(k), int(g["cd"]), "; ".join(lv)]

# ---------- disegno ----------
func _fit(f: Font, text: String, r: Rect2, fs: int, col: Color, align := 0) -> void:
	var s := fs
	while s > 9 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > r.size.x:
		s -= 1
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	var x := r.position.x
	if w <= r.size.x:
		x += (r.size.x - w) * (0.5 if align == 1 else (1.0 if align == 2 else 0.0))
	draw_string(f, Vector2(x, r.position.y + r.size.y * 0.5 + s * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, s, col)

func _box(r: Rect2, bg: Color, border := Color(0, 0, 0, 0), bw := 0, rad := 8) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(rad)
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	draw_style_box(sb, r)

func _draw() -> void:
	if eng == null or _R.is_empty():
		return
	var fb := UIKit.font(UIKit.F_BOLD)
	var fk := UIKit.font(UIKit.F_BLACK)
	var ft := UIKit.font(UIKit.F_TITLE)
	var pv := eng.preview(plan if live else DiceEngine.empty_plan())
	# messaggio: una riga, o due se è lungo
	var mr: Rect2 = _R["msg"]
	_box(mr, Color("0c1929"), Color(UIKit.LINE, 0.7), 1, 8)
	var mcol := Color("ff9d8a") if msg_err else UIKit.INK
	var inner := Rect2(mr.position.x + 8, mr.position.y, mr.size.x - 16, mr.size.y)
	if fb.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= inner.size.x:
		_fit(fb, msg, inner, 15, mcol)
	else:
		draw_multiline_string(fb, Vector2(inner.position.x, inner.position.y + 14), msg, HORIZONTAL_ALIGNMENT_LEFT, inner.size.x, 12, 2, mcol)
	# guida
	var dr: Rect2 = _R["drive"]
	_box(dr, Color("0b1522"), Color(C_DRV, 0.55), 1, 10)
	for s in ["L", "B", "R"]:
		var r: Rect2 = _anch["drv:" + s]
		var can: bool = live and sel > 0 and why_not(sel, {"t": "drv", "s": s}) == ""
		var chg: bool = live and (plan["drv"] as Dictionary).has(s)
		_box(r.grow(4), Color(0.05, 0.09, 0.14, 0.9), C_OK if can else Color(C_DRV, 0.9), 4 if can else 2, int(r.size.x * 0.24))
		_fit(fk, SLOT_LABEL[s], Rect2(r.position.x - 14, r.end.y + 5, r.size.x + 28, 14), 11, C_OK if chg else C_DRV, 1)
	var st: Rect2 = _R["stats"]
	var now := eng.mat()
	var was: int = maxi(0, int(now["L"]) + int(now["R"]) - int(now["B"]))
	var dft := int(pv["drift"])
	var lines := [
		["GUIDA", "%d" % int(pv["base"]) + ((" (+%d)" % int(pv["boost"])) if int(pv["boost"]) > 0 else ((" era %d" % was) if live and int(pv["base"]) != was else ""))],
		["DERIVA", "0" if dft == 0 else "%d %s" % [absi(dft), "dx" if dft > 0 else "sx"]],
		["DADI USATI", "%d/%d" % [int(pv["used"]), int(pv["dist"])]],
	]
	var lh := st.size.y / lines.size()
	for i in lines.size():
		var lr := Rect2(st.position.x, st.position.y + i * lh, st.size.x, lh)
		_fit(fk, lines[i][0], Rect2(lr.position, Vector2(lr.size.x * 0.52, lh)), 12, UIKit.MUTED)
		_fit(ft if i == 0 else fk, lines[i][1], Rect2(lr.position.x + lr.size.x * 0.52, lr.position.y, lr.size.x * 0.48, lh), 17 if i == 0 else 14, UIKit.TITLE_FILL if i < 2 else UIKit.INK, 2)
	# gadget
	for k in _cards:
		_paint_card(k, fk, int(((pv["levels"] if live else shown_levels) as Dictionary).get(k, 0)))
	# bersagli del cecchino
	if _R.has("tgt"):
		var tr: Rect2 = _R["tgt"]
		_fit(fk, "CECCHINO SU", Rect2(tr.position.x + 2, tr.position.y, 82, tr.size.y), 11, CAT_COL[0].lightened(0.25))
		if targets.is_empty():
			_fit(fb, "nessun bersaglio in gara", Rect2(tr.position.x + 88, tr.position.y, tr.size.x - 90, tr.size.y), 12, UIKit.MUTED)
		for i in targets.size():
			var r2: Rect2 = _R["tgt%d" % i]
			var on: bool = int(targets[i]["id"]) == snt
			var tc: Color = targets[i]["color"]
			_box(r2, Color(tc, 0.75) if on else Color(UIKit.SOFT, 0.95), tc if on else Color(tc, 0.5), 2, 7)
			_fit(fk, String(targets[i]["name"]), r2.grow_individual(-5, 0, -5, 0), 13, Color.WHITE if on else tc.lightened(0.35), 1)
	# lancio e accumulatore
	var pr: Rect2 = _R["pool"]
	_box(pr, Color(UIKit.ACCENT, 0.10), Color(UIKit.ACCENT, 0.55), 1, 9)
	var cd := [0, 0, 0]
	for d in eng.zone("cd"):
		cd[clampi(eng.blocked_turns(d), 1, 3) - 1] += 1
	var res: int = eng.zone("res").size() + (plan["drv"] as Dictionary).size() if live else eng.zone("res").size() + eng.zone("out").size()
	_fit(fk, "LANCIO", Rect2(pr.position.x + 6, pr.position.y + 1, 52, 16), 11, UIKit.ACCENT.lightened(0.35))
	var info := "riserva %d  ·  fermi: %d per 1 turno, %d per 2, %d per 3  ·  gen. %d" % [res, cd[0], cd[1], cd[2], eng.generation_now()]
	var info_r := Rect2(pr.position.x + 62, pr.position.y + 1, pr.size.x - 68, 16)
	if fb.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x > info_r.size.x:
		info = "riserva %d  ·  fermi %d/%d/%d  ·  gen. %d" % [res, cd[0], cd[1], cd[2], eng.generation_now()]
	_fit(fb, info, info_r, 11, UIKit.MUTED, 2)
	var ar: Rect2 = _R["acc"]
	var acan: bool = live and sel > 0 and why_not(sel, {"t": "sto"}) == ""
	_box(ar, Color(C_ACC, 0.10), C_OK if acan else Color(C_ACC, 0.55), 3 if acan else 1, 9)
	_fit(fk, "ACCUMULO", Rect2(ar.position.x + 4, ar.position.y + 1, ar.size.x - 8, 16), 11, C_ACC.lightened(0.3), 1)
	for i in eng.store_limit():
		_box(_anch["acc:%d" % i], Color(C_ACC, 0.08), Color(C_ACC, 0.6), 1, 8)

func _paint_card(k: String, fk: Font, lv: int) -> void:
	var c: Rect2 = _cards[k]
	var g: Dictionary = DiceCatalog.GADGETS[k]
	var col: Color = CAT_COL[int(g["cat"])]
	var status := eng.gadget_status(k)
	var tex := _token(k)
	draw_rect(c, Color("0a121d"))
	var mx := int(g["max"])
	var s0: Rect2 = _anch["gad:%s:0" % k]
	var bh: float = c.size.x * TOKEN_SIZE.y / TOKEN_SIZE.x
	if tex and bh <= c.size.y:
		# scheda alta: il token intero, col suo nome
		draw_texture_rect(tex, Rect2(c.position, Vector2(c.size.x, bh)), false)
	else:
		# scheda bassa: di sfondo solo l'illustrazione (la metà destra del token), il nome lo scriviamo
		# noi, intero e leggibile, senza mai tagliarlo
		if tex:
			var srcw := TOKEN_SIZE.x * 0.56
			var srch: float = min(TOKEN_SIZE.y, srcw * c.size.y / c.size.x)
			draw_texture_rect_region(tex, c, Rect2(TOKEN_SIZE.x - srcw, (TOKEN_SIZE.y - srch) * 0.5, srcw, srch), Color(1, 1, 1, 0.8))
		var stacked: bool = c.size.x < 215.0
		var nr := Rect2(c.position.x + 3, c.position.y + 3, (c.size.x - 6) if stacked else (s0.position.x - c.position.x - 7), min(17.0, c.size.y * 0.45) if not stacked else min(15.0, s0.position.y - c.position.y - 5))
		var nw: float = min(nr.size.x, fk.get_string_size(String(g["n"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 8)
		draw_rect(Rect2(nr.position.x - 1, nr.position.y - 1, nw + 2, nr.size.y + 2), Color(0.02, 0.05, 0.09, 0.8))
		_fit(fk, String(g["n"]).to_upper(), Rect2(nr.position.x + 2, nr.position.y, nr.size.x - 4, nr.size.y), 12, Color.WHITE)
	# fondo scuro dietro gli slot e dietro le facce
	draw_rect(Rect2(s0.position.x - 4, s0.position.y - 3, c.end.x - s0.position.x + 4, c.end.y - s0.position.y + 3), Color(0.02, 0.05, 0.09, 0.82))
	if status != "ready":
		draw_rect(c, Color(0.02, 0.04, 0.07, 0.62))
	for i in mx:
		var r: Rect2 = _anch["gad:%s:%d" % [k, i]]
		_box(r, Color(col, 0.10 if i >= lv else 0.3), Color(col, 0.9 if status == "ready" else 0.35), 1, 5)
		if i >= lv:
			_fit(fk, "L%d" % (i + 1), r, int(r.size.y * 0.42), Color(col.lightened(0.3), 0.75 if status == "ready" else 0.35), 1)
	# facce ammesse, in basso a sinistra
	var fs: float = clamp(c.size.y * 0.26, 11.0, 15.0)
	var fx := c.position.x + 5
	var fy := c.end.y - fs - 4
	var faces: Array = g["f"]
	var fw: float = (fs * 2.4 + 4) if faces.size() == 6 else faces.size() * (fs + 2) + 2
	draw_rect(Rect2(fx - 3, fy - 2, fw + 4, fs + 4), Color(0.02, 0.05, 0.09, 0.82))
	if faces.size() == 6:
		_box(Rect2(fx, fy, fs * 2.4, fs), Color(0.9, 0.93, 0.96), Color(0, 0, 0, 0), 0, 3)
		_fit(fk, "1-6", Rect2(fx, fy, fs * 2.4, fs), int(fs * 0.82), Color("141d29"), 1)
	else:
		for v in faces:
			_box(Rect2(fx, fy, fs, fs), Color(0.9, 0.93, 0.96), Color(0, 0, 0, 0), 0, 3)
			_fit(fk, str(v), Rect2(fx, fy, fs, fs), int(fs * 0.82), Color("141d29"), 1)
			fx += fs + 2
	if status != "ready":
		var why := "SPENTO DA EMP" if status == "off" else "RICARICA %d" % eng.device_wait(k)
		_fit(fk, why, Rect2(c.position.x + 6, c.position.y, c.size.x - 12, c.size.y * 0.6), 12, Color("ffcf6e"), 1)
	var can: bool = live and sel > 0 and why_not(sel, {"t": "gad", "k": k}) == ""
	var sbx := StyleBoxFlat.new()
	sbx.draw_center = false
	sbx.set_corner_radius_all(6)
	sbx.border_color = C_OK if can else (col if status == "ready" else Color(col, 0.4))
	sbx.set_border_width_all(4 if can else (3 if lv > 0 else 2))
	if lv > 0 or can:
		sbx.shadow_color = Color(C_OK if can else col, 0.5)
		sbx.shadow_size = 6
	draw_style_box(sbx, c)
