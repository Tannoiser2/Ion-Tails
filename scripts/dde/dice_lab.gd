class_name DiceLab
extends Control
## DICE LAB: banco di prova giocabile del Dynamic Dice Engine, turno dopo turno, senza pista.
## La navetta è la plancia: lo sguscio modulare vero (ModularPod) visto dall'alto, con i dadi di
## guida accanto ai due motori e al muso, i gadget ai lati collegati ai loro punti di aggancio,
## e sotto il circuito dei dadi (riserva, lancio, accumulo, ricarica).
## Tutte le regole stanno in DiceEngine: qui c'è solo interfaccia. Il disegno è fatto a mano
## (riquadri calcolati in _layout), così i testi non vanno mai a capo da soli.
##
## Si gioca col tocco o col mouse: tocca un dado e poi la destinazione, oppure trascinalo.
## Toccando un dado già assegnato torna nel lancio.

signal closed
## «Gara in pista»: chi ospita il laboratorio (main) avvia una gara di prova con questa navetta.
signal race_requested(cfg: Dictionary)

const TEAM := Color("cf3a30")
const BG := Color("060b13")
const DECK := Color("0b1522")
const CAT_COL := [Color("e2523d"), Color("3aa4ea"), Color("e9b526")]   # attacchi, difese, movimento
const C_ACC := Color("48cf8e")
const C_CD := Color("8492a3")
const C_DRV := Color("ffb347")
const C_OK := Color("5ff2ff")
const TOKEN_SIZE := Vector2(471, 118)
const MOTOR_SHORT := {"Normale": "nessun effetto", "Stabile": "motori consecutivi", "Agile": "+1 al dado più basso", "Potente": "+1 generazione", "Ionico": "libera 1 dado fermo"}

var eng: DiceEngine
var bench: DiceBench
var cfg := {}
var rules := "V2"
var run_seed := 1
var plan := {}
var undo: Array = []
var sel := -1
var sn_target := 0
var msg := ""
var msg_err := false
var diary: Array = []          # righe del diario, la più recente in fondo
var auto_delay := 0.9          # pausa fra conferma e fine turno (0 nei test)
var free_bench := false        # banco libero: tutti i 18 gadget, senza budget

var _R := {}                   # riquadri con nome
var _cards := {}               # chiave gadget -> Rect2
var _card_side := {}           # chiave -> -1 colonna a sinistra della navetta, 1 a destra, 0 non adiacente
var _anch := {}                # ancora -> Rect2 (dove vanno i dadi)
var _hot: Array = []           # [{r, t, ...}] zone toccabili
var _views := {}               # id del dado -> DieView
var _tex := {}
var _svc: SubViewportContainer
var _vp: SubViewport
var _cam: Camera3D
var _pod: ModularPod
var _over: Control
var _dice: Control
var _ov: Control               # pannello sopra tutto (diario, configurazione)
var _ov_kind := ""
var _ov_hot: Array = []
var _ov_page := 0
var _draft := {}
var _draft_free := false
var _btn := {}
var _preset: OptionButton
var _press := {}
var _drag := false
var _drag_id := -1
var _timer: SceneTreeTimer
var _exec_token := 0
var _tall := false

func _init(start_cfg := {}, start_rules := "V2", seed_value := 0) -> void:
	cfg = DiceCatalog.clean(start_cfg if not start_cfg.is_empty() else DiceCatalog.PRESETS[0])
	rules = start_rules
	run_seed = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system()) % 1000000 + 1

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UIKit.make_theme()
	UIKit.setup_fonts()
	_build_pod_view()
	_over = Control.new()
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_paint_over)
	add_child(_over)
	_dice = Control.new()
	_dice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dice)
	_btn["exit"] = _mk("Esci", func(): closed.emit())
	_btn["rules"] = _mk("", _toggle_rules)
	_btn["cfg"] = _mk("Configura", func(): _open("cfg"))
	_btn["log"] = _mk("Diario", func(): _open("log"))
	_btn["new"] = _mk("Nuova prova", func(): new_run(cfg, rules, run_seed + 1))
	_btn["race"] = _mk("Gara in pista", func(): race_requested.emit(cfg.duplicate(true)))
	UIKit.style_button(_btn["race"], UIKit.WOOD, UIKit.SIGN_YELLOW, UIKit.WOOD_DARK, 2, 12)
	_btn["undo"] = _mk("Annulla", act_undo)
	_btn["clear"] = _mk("Azzera", act_clear)
	_btn["go"] = UIKit.cta("TIRA I DADI")
	(_btn["go"] as Button).pressed.connect(_go)
	(_btn["go"] as Button).size_flags_horizontal = 0
	(_btn["go"] as Button).custom_minimum_size = Vector2.ZERO
	add_child(_btn["go"])
	_preset = OptionButton.new()
	UIKit.style_option(_preset)
	_preset.add_theme_font_size_override("font_size", 17)
	for p in DiceCatalog.PRESETS:
		_preset.add_item(String(p["name"]))
	_preset.add_item("Tutti i 18")
	_preset.add_item("Su misura")
	_preset.item_selected.connect(_preset_picked)
	add_child(_preset)
	_ov = Control.new()
	_ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ov.mouse_filter = Control.MOUSE_FILTER_STOP
	_ov.visible = false
	_ov.draw.connect(_paint_ov)
	_ov.gui_input.connect(_ov_input)
	add_child(_ov)
	bench = DiceBench.new(run_seed)
	resized.connect(_relayout)
	new_run(cfg, rules, run_seed)

func _mk(text: String, cb: Callable) -> Button:
	var b := UIKit.button(text)
	b.custom_minimum_size = Vector2.ZERO
	b.size_flags_horizontal = 0
	b.add_theme_font_size_override("font_size", 17)
	b.clip_text = true
	b.pressed.connect(cb)
	add_child(b)
	return b

func _token(k: String) -> Texture2D:
	if not _tex.has(k):
		var p := "res://assets/gadgets/%s.webp" % k
		_tex[k] = load(p) if ResourceLoader.exists(p) else null
	return _tex[k]

# ====================== partita di prova ======================
func new_run(c: Dictionary, r: String, seed_value: int) -> void:
	cfg = DiceCatalog.clean(c)
	rules = r
	run_seed = seed_value
	_exec_token += 1
	eng = DiceEngine.new(cfg, run_seed, rules)
	bench.reset(run_seed)
	plan = DiceEngine.empty_plan()
	undo = []
	sel = -1
	sn_target = 0
	diary = []
	_note("Prova nuova: %s, regole %s, seme %d" % [_cfg_name(), rules, run_seed])
	_say("Regola danni e bersagli se vuoi, poi tira i dadi.")
	for id in _views.keys():
		(_views[id] as DieView).queue_free()
	_views = {}
	_rebuild_pod()
	_sync_preset()
	_relayout()

func _cfg_name() -> String:
	if free_bench:
		return "banco libero (tutti i 18 gadget)"
	for p in DiceCatalog.PRESETS:
		var q := DiceCatalog.clean(p)
		if q["hull"] == cfg["hull"] and q["eng"] == cfg["eng"] and q["mt"] == cfg["mt"] and q["bat"] == cfg["bat"] and q["g"] == cfg["g"]:
			return "modello " + String(p["name"])
	return "navetta su misura"

func _sync_preset() -> void:
	var n := _cfg_name()
	var i := DiceCatalog.PRESETS.size() + (0 if free_bench else 1)
	for j in DiceCatalog.PRESETS.size():
		if n == "modello " + String(DiceCatalog.PRESETS[j]["name"]):
			i = j
	_preset.select(i)

func _preset_picked(i: int) -> void:
	if i < DiceCatalog.PRESETS.size():
		free_bench = false
		new_run(DiceCatalog.PRESETS[i], rules, run_seed + 1)
	elif i == DiceCatalog.PRESETS.size():
		free_bench = true
		var c := cfg.duplicate(true)
		c["g"] = DiceCatalog.ORDER.duplicate()
		new_run(c, rules, run_seed + 1)
	else:
		_open("cfg")

func _toggle_rules() -> void:
	new_run(cfg, "V3" if rules == "V2" else "V2", run_seed + 1)

func _say(t: String, err := false) -> void:
	msg = t
	msg_err = err
	queue_redraw()

func _note(t: String) -> void:
	diary.append(t)

func _vals(ids: Array) -> String:
	var s := PackedStringArray()
	for id in ids:
		s.append(str(int(eng.die(int(id))["v"])))
	return " ".join(s)

func _go() -> void:
	match String(eng.st["phase"]):
		"idle": act_roll()
		"program": act_confirm()
		"exec": act_end()

## Recupero e lancio.
func act_roll() -> void:
	if eng.st["phase"] != "idle":
		return
	if eng.destroyed():
		_say("Navetta distrutta: ripara i danni o comincia una prova nuova.", true)
		return
	var gen_txt := "%d" % eng.generation_now()
	var ev := eng.begin_turn()
	plan = DiceEngine.empty_plan()
	undo = []
	sel = -1
	var parts := PackedStringArray()
	if not (ev["released"] as Array).is_empty():
		parts.append("%d fuori dalla ricarica" % (ev["released"] as Array).size())
	if int(ev["ion"]) > 0:
		parts.append("motori ionici: +1 liberato")
	if not (ev["recovered"] as Array).is_empty():
		parts.append("dall'accumulo: %s" % _vals(ev["recovered"]))
	parts.append("lancio di %d (generazione %s): %s" % [int(ev["n"]), gen_txt, _vals(ev["rolled"]) if int(ev["n"]) > 0 else "nessun dado"])
	if int(ev["agile"]) > 0:
		parts.append("motori agili: un dado sale a %d" % int(eng.die(int(ev["agile"]))["v"]))
	_note("TURNO %d - %s" % [int(eng.st["turn"]), "; ".join(parts)])
	if eng.zone("pool").is_empty():
		_say("Nessun dado in questo turno: conferma per proseguire con la guida che hai.")
	else:
		_say("Tocca un dado e poi dove metterlo, oppure trascinalo. La guida resta com'è se non la cambi.")
	_sync(ev["rolled"])

func act_assign(id: int, dest: Dictionary) -> bool:
	var r := eng.plan_add(plan, id, dest)
	if not r["ok"]:
		_say(String(r["error"]), true)
		_sync()
		return false
	undo.append(plan)
	plan = r["plan"]
	sel = -1
	var d := eng.die(id)
	match String(dest["t"]):
		"drv":
			_say("Dado %d sul %s%s." % [int(d["v"]), DiceEngine.SLOT_NAMES[dest["s"]], " (sulla guida vale 5)" if int(d["v"]) == 6 else ""])
		"gad":
			var lv: int = (plan["gad"][dest["k"]] as Array).size()
			_say("%s livello %d: %s." % [DiceCatalog.gname(dest["k"]), lv, DiceCatalog.GADGETS[dest["k"]]["lv"][lv - 1]])
		"sto":
			_say("Dado %d nell'accumulatore: lo ritrovi al prossimo turno, senza spendere distribuzione." % int(d["v"]))
	_sync()
	return true

func act_unassign(id: int) -> void:
	if DiceEngine.plan_where(plan, id).is_empty():
		return
	undo.append(plan)
	plan = DiceEngine.plan_remove(plan, id)
	_say("Dado tornato nel lancio.")
	_sync()

func act_undo() -> void:
	if eng.st["phase"] != "program" or undo.is_empty():
		return
	plan = undo.pop_back()
	sel = -1
	_say("Ultima mossa annullata.")
	_sync()

func act_clear() -> void:
	if eng.st["phase"] != "program" or DiceEngine.plan_ids(plan).is_empty():
		return
	undo.append(plan)
	plan = DiceEngine.empty_plan()
	sel = -1
	_say("Programmazione azzerata: tutti i dadi sono di nuovo nel lancio.")
	_sync()

## Conferma atomica, poi gli effetti sul banco prova.
func act_confirm() -> void:
	if eng.st["phase"] != "program":
		return
	var p := plan.duplicate(true)
	if (p["gad"] as Dictionary).has("sn"):
		p["tgt"]["sn"] = sn_target
	var r := eng.commit(p)
	if not r["ok"]:
		_say("Non confermato: %s" % "; ".join(PackedStringArray(r["errors"])), true)
		return
	sel = -1
	var m: Dictionary = r["mat"]
	var dr := int(r["drift"])
	_note("Conferma - guida %d/%d/%d, velocità %d, deriva %s" % [int(m["L"]), int(m["R"]), int(m["B"]), int(r["speed"]),
		"0" if dr == 0 else "%d a %s" % [absi(dr), "destra" if dr > 0 else "sinistra"]])
	var lines := bench.resolve(r["levels"], sn_target, eng)
	for l in lines:
		_note("  " + String(l))
	_say(String(lines[0]) if lines.size() == 1 else ("%d gadget attivati: i dettagli sono nel diario." % lines.size() if lines.size() > 1 else "Nessun gadget attivato. Velocità %d." % int(r["speed"])))
	_sync()
	_exec_token += 1
	var tok := _exec_token
	if auto_delay > 0.0 and is_inside_tree():
		_timer = get_tree().create_timer(auto_delay)
		_timer.timeout.connect(func():
			if tok == _exec_token and eng.st["phase"] == "exec":
				act_end())
	else:
		act_end()

## Dissipazione.
func act_end() -> void:
	if eng.st["phase"] != "exec":
		return
	_exec_token += 1
	var ev := eng.end_turn()
	var parts := PackedStringArray()
	if not (ev["to_cd"] as Array).is_empty():
		parts.append("%d in ricarica" % (ev["to_cd"] as Array).size())
	if not (ev["to_acc"] as Array).is_empty():
		parts.append("%d nell'accumulo" % (ev["to_acc"] as Array).size())
	parts.append("%d in riserva" % (ev["to_res"] as Array).size())
	_note("  Dissipazione - " + ", ".join(parts))
	plan = DiceEngine.empty_plan()
	undo = []
	_sync()

func set_damage(half: int) -> void:
	eng.set_damage_half(clampi(half, 0, DiceCatalog.hull_max(cfg) * 2))
	_say("Danni %s su %d: la generazione ora è %d%s." % [DiceBench.half_text(int(eng.st["dmg"])), DiceCatalog.hull_max(cfg), eng.generation_now(),
		". NAVETTA DISTRUTTA" if eng.destroyed() else ""], eng.destroyed())
	_sync()

# ====================== navetta 3D ======================
func _build_pod_view() -> void:
	_svc = SubViewportContainer.new()
	_svc.stretch = true
	_svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_svc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_svc.add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# luce morbida: niente bianchi bruciati sui modelli
	e.ambient_light_color = Color(0.80, 0.86, 0.95)
	e.ambient_light_energy = 0.62
	env.environment = e
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, 28, 0)
	sun.light_energy = 0.72
	_vp.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 1.0
	# dall'alto, muso della navetta verso l'alto dello schermo
	_cam.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3(0, 2, 0))
	_vp.add_child(_cam)

func _rebuild_pod() -> void:
	if _pod:
		_pod.queue_free()
	_pod = ModularPod.new()
	_vp.add_child(_pod)
	_pod.build_pod(cfg, TEAM)

## Punto della navetta (coordinate del modello) sullo schermo.
func _ship_pt(v: Vector3) -> Vector2:
	var r: Rect2 = _R["view"]
	return r.get_center() + Vector2(v.x, v.z) / _cam.size * r.size.y

# ====================== disposizione ======================
func _cats() -> Array:
	var out := [[], [], []]
	for k in cfg["g"]:
		(out[int(DiceCatalog.GADGETS[k]["cat"])] as Array).append(k)
	return out

func _relayout() -> void:
	_layout()
	_sync()

func _layout() -> void:
	var W := size.x
	var H := size.y
	if W < 50 or H < 50 or eng == null:
		return
	var pad := 8.0
	# schermo alto, oppure troppo stretto per tenere le colonne ai lati della navetta
	_tall = H > W * 1.05 or W < 900.0
	_R = {}
	_cards = {}
	_card_side = {}
	_anch = {}
	_hot = []
	# --- barra in alto ---
	var top_h := 100.0 if _tall else 50.0
	_R["top"] = Rect2(0, 0, W, top_h)
	var bh := 38.0
	var x := pad
	_place("exit", Rect2(x, 6, 76, bh)); x += 82
	_R["title"] = Rect2(x, 0, 250.0 if W >= 1100 else 150.0, 50)
	var rx := W - pad
	var row2 := _tall
	var ry := 56.0 if row2 else 6.0
	if row2:
		rx = W - pad
	var bw := [136.0, 96.0, 112.0, 124.0]
	var narrow: bool = not row2 and W < 1100
	if narrow:
		bw = [84.0, 80.0, 100.0, 108.0]
	(_btn["new"] as Button).text = "Nuova" if narrow else "Nuova prova"
	var rw := 150.0 if not narrow else 128.0
	if not row2:
		rx -= rw; _place("race", Rect2(rx, 6, rw, bh)); rx -= 6
	rx -= bw[0]; _place("new", Rect2(rx, 6, bw[0], bh)); rx -= 6
	rx -= bw[1]; _place("log", Rect2(rx, 6, bw[1], bh)); rx -= 6
	if row2:
		rx = W - pad
		rx -= rw; _place("race", Rect2(rx, ry, rw, bh)); rx -= 6
	rx -= bw[2]; _place("cfg", Rect2(rx, ry, bw[2], bh)); rx -= 6
	rx -= bw[3]; _place("rules", Rect2(rx, ry, bw[3], bh)); rx -= 6
	var pw := 168.0 if (row2 or W >= 1100) else 132.0
	rx -= pw
	_preset.position = Vector2(rx, ry)
	_preset.size = Vector2(pw, bh)
	_R["turn"] = Rect2(_R["title"].end.x, 0, max(0.0, rx - 8 - _R["title"].end.x), 50) if not row2 else Rect2(_R["title"].end.x, 0, 180, 50)
	# --- circuito dei dadi in basso ---
	var tray_h := 208.0 if _tall else 132.0
	_R["tray"] = Rect2(pad, H - tray_h - pad, W - 2 * pad, tray_h)
	var stat_h := 62.0 if _tall else 34.0
	_R["stat"] = Rect2(pad, _R["tray"].position.y - stat_h - 5, W - 2 * pad, stat_h)
	var mid := Rect2(pad, top_h + 4, W - 2 * pad, _R["stat"].position.y - 5 - (top_h + 4))
	# --- colonne dei gadget e navetta ---
	var cats := _cats()
	var cols := []
	for c in 3:
		if not (cats[c] as Array).is_empty():
			cols.append(c)
	var center := mid
	var gap := 6.0
	if _tall:
		var most := 1
		for c in cols:
			most = maxi(most, (cats[c] as Array).size())
		# la navetta cede spazio se le schede ne hanno poco (almeno 44 di altezza ciascuna, se si può)
		var ship_h: float = clamp(min(mid.size.y * 0.36, mid.size.y - gap - 22.0 - most * 49.0), 120.0, 430.0)
		center = Rect2(mid.position, Vector2(mid.size.x, ship_h))
		var area := Rect2(mid.position.x, mid.position.y + ship_h + gap, mid.size.x, mid.size.y - ship_h - gap)
		var n := maxi(1, cols.size())
		var cw := (area.size.x - gap * (n - 1)) / n
		for i in cols.size():
			_layout_col(cols[i], cats[cols[i]], Rect2(area.position.x + i * (cw + gap), area.position.y, cw, area.size.y), 0)
		var bw2: float = clamp(center.size.x * 0.42, 220.0, 330.0)
		_R["ship"] = Rect2(center.position, Vector2(center.size.x - bw2 - gap, center.size.y))
		_R["bench"] = Rect2(_R["ship"].end.x + gap, center.position.y, bw2, center.size.y)
	else:
		var colw: float = clamp(W * 0.208, 196.0, 290.0)
		var left := []
		var right := []
		if cols.size() >= 1:
			left.append(cols[0])
		for i in range(1, cols.size()):
			right.append(cols[i])
		var lx := mid.position.x
		for c in left:
			_layout_col(c, cats[c], Rect2(lx, mid.position.y, colw, mid.size.y), -1)
			lx += colw + gap
		var rgt := mid.end.x
		for i in range(right.size() - 1, -1, -1):
			rgt -= colw
			_layout_col(right[i], cats[right[i]], Rect2(rgt, mid.position.y, colw, mid.size.y), 1 if i == 0 else 0)
			rgt -= gap
		center = Rect2(lx, mid.position.y, rgt - lx, mid.size.y)
		var bench_h := 92.0
		_R["ship"] = Rect2(center.position, Vector2(center.size.x, center.size.y - bench_h - gap))
		_R["bench"] = Rect2(center.position.x, center.end.y - bench_h, center.size.x, bench_h)
	_layout_ship()
	_layout_bench()
	_layout_stat()
	_layout_tray()

func _place(k: String, r: Rect2) -> void:
	var b: Button = _btn[k]
	b.position = r.position
	b.size = r.size

func _layout_col(cat: int, keys: Array, r: Rect2, side: int) -> void:
	_R["col%d" % cat] = r
	var head := 22.0
	var gap := 5.0
	var n := keys.size()
	var ch: float = min((r.size.y - head - gap * (n - 1)) / n, 96.0)   # mai un minimo: le schede non devono uscire dalla colonna
	var y := r.position.y + head
	for k in keys:
		var c := Rect2(r.position.x, y, r.size.x, ch)
		_cards[k] = c
		_card_side[k] = side
		_hot.append({"r": c, "t": "gad", "k": k})
		var sh: float = min(clamp(ch * 0.52, 30.0, 42.0), ch)
		var ss := sh - 6.0
		var mx := int(DiceCatalog.GADGETS[k]["max"])
		for i in mx:
			_anch["gad:%s:%d" % [k, i]] = Rect2(c.end.x - 5 - (mx - i) * (ss + 4) + 4, c.end.y - sh + 3, ss, ss)
		y += ch + gap

func _layout_ship() -> void:
	var s: Rect2 = _R["ship"]
	var view := Rect2(s.position.x + 4, s.position.y + 30, s.size.x - 8, s.size.y - 56)
	_R["view"] = view
	_svc.position = view.position
	_svc.size = view.size
	_cam.size = 0.80
	if _pod == null or not _pod.mounts.has("engL"):
		return
	# zoom: il più vicino che lascia dentro il ponte i due slot accanto ai motori
	var px := 1.0                                    # pixel per unità del modello
	var ds := 40.0
	var off := 0.0
	for i in 24:
		px = view.size.y / _cam.size
		ds = clamp(px * 0.125, 38.0, 60.0)
		off = px * 0.07 + ds * 0.62
		if absf((_pod.mounts["engL"] as Vector3).x) * px + off + ds * 0.5 + 8.0 <= view.size.x * 0.5:
			break
		_cam.size *= 1.06
	var el := _ship_pt(_pod.mounts["engL"])
	var er := _ship_pt(_pod.mounts["engR"])
	_anch["drv:L"] = Rect2(el.x - off - ds * 0.5, el.y - ds * 0.5, ds, ds)
	_anch["drv:R"] = Rect2(er.x + off - ds * 0.5, er.y - ds * 0.5, ds, ds)
	_anch["drv:B"] = Rect2((el.x + er.x) * 0.5 - ds * 0.5, el.y - ds * 0.5, ds, ds)
	var gs := ds * 0.55
	_anch["old:L"] = Rect2(_anch["drv:L"].position.x + (ds - gs) * 0.5, _anch["drv:L"].position.y - gs - 16, gs, gs)
	_anch["old:R"] = Rect2(_anch["drv:R"].position.x + (ds - gs) * 0.5, _anch["drv:R"].position.y - gs - 16, gs, gs)
	_anch["old:B"] = Rect2(_anch["drv:B"].position.x + (ds - gs) * 0.5, _anch["drv:B"].position.y - gs - 16, gs, gs)
	for sl in DiceEngine.SLOTS:
		_hot.append({"r": (_anch["drv:" + sl] as Rect2).grow(8), "t": "drv", "s": sl})

func _layout_bench() -> void:
	var b: Rect2 = _R["bench"]
	var n := bench.targets.size()
	var gap := 6.0
	for i in n:
		var r: Rect2
		if _tall:
			var h := (b.size.y - 24 - gap * (n - 1)) / n
			r = Rect2(b.position.x + 6, b.position.y + 24 + i * (h + gap), b.size.x - 12, min(h, 120.0))
		else:
			var w := (b.size.x - 12 - gap * (n - 1)) / n
			r = Rect2(b.position.x + 6 + i * (w + gap), b.position.y + 22, w, b.size.y - 28)
		var compact: bool = not _tall and r.size.x < 200.0
		if compact:
			var h2 := (b.size.y - 24 - gap * (n - 1)) / n
			r = Rect2(b.position.x + 6, b.position.y + 22 + i * (h2 + gap), b.size.x - 12, h2)
		_R["tgt%d" % i] = r
		_R["tgtc%d" % i] = compact
		_hot.append({"r": r, "t": "tgt", "i": i})
		var name_w: float = min(118.0, r.size.x * 0.36) if compact else 0.0
		var cw := (r.size.x - 12 - 8 - name_w) / 3.0
		var cy := (r.position.y + 3) if compact else (r.position.y + r.size.y * 0.38)
		var chh: float = (r.size.y - 6) if compact else min(26.0, r.size.y * 0.36)
		for j in 3:
			var cr := Rect2(r.position.x + 6 + name_w + j * (cw + 4), cy, cw, chh)
			_R["tgt%d:%d" % [i, j]] = cr
			_hot.append({"r": cr, "t": ["tdist", "tshield", "tlane"][j], "i": i})

func _layout_stat() -> void:
	var s: Rect2 = _R["stat"]
	var chips := ["cap", "gen", "dist", "dmg", "pen", "emp"]
	var ws := [70.0, 70.0, 84.0, 170.0, 98.0, 92.0]
	var total := 0.0
	for w in ws:
		total += w + 5
	var row_h := 34.0
	var cx := s.end.x - total + 5
	var cy := s.position.y + (s.size.y - row_h if _tall else 0.0)
	for i in chips.size():
		var r := Rect2(cx, cy + 3, ws[i], row_h - 6)
		_R["chip_" + chips[i]] = r
		if chips[i] == "dmg":
			var bwid := 30.0
			_R["dmg_minus"] = Rect2(r.position.x + 2, r.position.y + 2, bwid, r.size.y - 4)
			_R["dmg_plus"] = Rect2(r.end.x - bwid - 2, r.position.y + 2, bwid, r.size.y - 4)
			_hot.append({"r": (_R["dmg_minus"] as Rect2).grow(3), "t": "dmg", "d": -1})
			_hot.append({"r": (_R["dmg_plus"] as Rect2).grow(3), "t": "dmg", "d": 1})
		elif chips[i] in ["pen", "emp"]:
			_hot.append({"r": r.grow(2), "t": chips[i]})
		cx += ws[i] + 5
	_R["msg"] = Rect2(s.position.x + 10, s.position.y, (s.size.x - 20) if _tall else (s.size.x - total - 20), row_h)

func _layout_tray() -> void:
	var t: Rect2 = _R["tray"]
	var head := 18.0
	var foot := 18.0
	var inner := Rect2(t.position.x + 6, t.position.y + 4, t.size.x - 12, t.size.y - 8)
	var btn_w := 200.0 if not _tall else inner.size.x
	var zones := inner
	if _tall:
		var bh := 50.0
		zones = Rect2(inner.position, Vector2(inner.size.x, inner.size.y - bh - 6))
		var by := zones.end.y + 6
		_place("undo", Rect2(inner.position.x, by, 110, bh))
		_place("clear", Rect2(inner.position.x + 116, by, 110, bh))
		(_btn["go"] as Button).position = Vector2(inner.position.x + 232, by)
		(_btn["go"] as Button).size = Vector2(inner.size.x - 232, bh)
	else:
		zones = Rect2(inner.position, Vector2(inner.size.x - btn_w - 8, inner.size.y))
		var bx := zones.end.x + 8
		_place("undo", Rect2(bx, inner.position.y + 2, (btn_w - 6) * 0.5, 40))
		_place("clear", Rect2(bx + (btn_w - 6) * 0.5 + 6, inner.position.y + 2, (btn_w - 6) * 0.5, 40))
		(_btn["go"] as Button).position = Vector2(bx, inner.position.y + 48)
		(_btn["go"] as Button).size = Vector2(btn_w, inner.size.y - 50)
	_R["foot"] = Rect2(zones.position.x, zones.end.y - foot, zones.size.x, foot)
	var zr := Rect2(zones.position, Vector2(zones.size.x, zones.size.y - foot - 2))
	var g := 6.0
	var cap := eng.capacity()
	var rows: Array = [["res", "pool", "acc", "cd1", "cd2", "cd3"]] if not _tall else [["pool", "acc"], ["res", "cd1", "cd2", "cd3"]]
	var frac := {"res": 0.13, "pool": 0.40, "acc": 0.14, "cd1": 0.11, "cd2": 0.11, "cd3": 0.11}
	if _tall:
		frac = {"pool": 0.74, "acc": 0.26, "res": 0.28, "cd1": 0.24, "cd2": 0.24, "cd3": 0.24}
	var rh := (zr.size.y - g * (rows.size() - 1)) / rows.size()
	for ri in rows.size():
		var names: Array = rows[ri]
		var zx := zr.position.x
		var avail := zr.size.x - g * (names.size() - 1)
		for nm in names:
			var w: float = avail * float(frac[nm])
			var z := Rect2(zx, zr.position.y + ri * (rh + g), w, rh)
			_R["z_" + nm] = z
			zx += w + g
			var body := Rect2(z.position.x + 5, z.position.y + head, z.size.x - 10, z.size.y - head - 4)
			match nm:
				"pool":
					var n := maxi(1, cap - 3)
					var per_row := n
					var dsz: float = min(body.size.y, (body.size.x - 4 * (n - 1)) / n)
					if dsz < 40.0 and n > 4:
						per_row = int(ceil(n / 2.0))
						dsz = min((body.size.y - 4) / 2.0, (body.size.x - 4 * (per_row - 1)) / per_row)
					dsz = min(dsz, 58.0)
					var nrows := int(ceil(float(n) / per_row))
					var tw := per_row * dsz + (per_row - 1) * 4
					var th := nrows * dsz + (nrows - 1) * 4
					for i in n:
						_anch["pool:%d" % i] = Rect2(body.position.x + (body.size.x - tw) * 0.5 + (i % per_row) * (dsz + 4),
							body.position.y + (body.size.y - th) * 0.5 + (i / per_row) * (dsz + 4), dsz, dsz)
					_hot.append({"r": z, "t": "pool"})
				"acc":
					var n2 := eng.store_limit()
					var dsz2: float = min(min(body.size.y, 54.0), (body.size.x - 6 * (n2 - 1)) / n2)
					var tw2 := n2 * dsz2 + (n2 - 1) * 6
					for i in n2:
						_anch["acc:%d" % i] = Rect2(body.position.x + (body.size.x - tw2) * 0.5 + i * (dsz2 + 6), body.position.y + (body.size.y - dsz2) * 0.5, dsz2, dsz2)
					_hot.append({"r": z, "t": "sto"})
				_:
					# riserva e ricarica: dadi piccoli a griglia
					var n3 := maxi(1, cap - 3)
					var per := 4 if nm == "res" else 3
					var rws := int(ceil(float(n3) / per))
					var dsz3: float = min(40.0, min((body.size.x - 3 * (per - 1)) / per, (body.size.y - 3 * (rws - 1)) / rws))
					var tw3 := per * dsz3 + (per - 1) * 3
					for i in n3:
						_anch["%s:%d" % [nm, i]] = Rect2(body.position.x + (body.size.x - tw3) * 0.5 + (i % per) * (dsz3 + 3), body.position.y + (i / per) * (dsz3 + 3), dsz3, dsz3)

# ====================== dadi ======================
## Dove va e come si presenta un dado: {a: ancora, mode, ring, note}
func _die_place(d: Dictionary, order: Dictionary) -> Dictionary:
	var id := int(d["id"])
	var prog: bool = eng.st["phase"] == "program"
	match String(d["z"]):
		"drv":
			if prog and (plan["drv"] as Dictionary).has(d["s"]):
				return {"a": "old:" + String(d["s"]), "mode": "ghost", "ring": C_CD, "note": ""}
			return {"a": "drv:" + String(d["s"]), "mode": "live", "ring": C_DRV, "note": ""}
		"out":
			return {"a": "old:" + String(d["s"]), "mode": "ghost", "ring": C_CD, "note": ""}
		"pool":
			var w := DiceEngine.plan_where(plan, id) if prog else {}
			match String(w.get("t", "")):
				"drv":
					return {"a": "drv:" + String(w["s"]), "mode": "live", "ring": C_OK, "note": "vale 5" if int(d["v"]) == 6 else ""}
				"gad":
					return {"a": "gad:%s:%d" % [w["k"], (plan["gad"][w["k"]] as Array).find(id)], "mode": "live", "ring": CAT_COL[int(DiceCatalog.GADGETS[w["k"]]["cat"])], "note": ""}
				"sto":
					return {"a": "acc:%d" % (plan["sto"] as Array).find(id), "mode": "live", "ring": C_ACC, "note": ""}
			return {"a": "pool:%d" % int(order["pool"].find(id)), "mode": "live", "ring": Color(0, 0, 0, 0), "note": ""}
		"gad":
			var same := []
			for x in eng.zone("gad"):
				if x["s"] == d["s"]:
					same.append(int(x["id"]))
			return {"a": "gad:%s:%d" % [d["s"], same.find(id)], "mode": "live", "ring": CAT_COL[int(DiceCatalog.GADGETS[String(d["s"])]["cat"])], "note": ""}
		"sto":
			return {"a": "acc:%d" % int(order["sto"].find(id)), "mode": "live", "ring": C_ACC, "note": ""}
		"acc":
			return {"a": "acc:%d" % int(order["acc"].find(id)), "mode": "live", "ring": C_ACC, "note": ""}
		"cd":
			var b := clampi(eng.blocked_turns(d), 1, 3)
			return {"a": "cd%d:%d" % [b, int(order["cd%d" % b].find(id))], "mode": "cool", "ring": Color(0, 0, 0, 0), "note": ""}
	return {"a": "res:%d" % int(order["res"].find(id)), "mode": "idle", "ring": Color(0, 0, 0, 0), "note": ""}

func _sync(rolled: Array = []) -> void:
	if eng == null or _R.is_empty():
		return
	var order := {"pool": [], "sto": [], "acc": [], "res": [], "cd1": [], "cd2": [], "cd3": []}
	for z in ["pool", "sto", "acc", "res"]:
		for d in eng.zone(z):
			(order[z] as Array).append(int(d["id"]))
	(order["res"] as Array).sort()
	for d in eng.zone("cd"):
		(order["cd%d" % clampi(eng.blocked_turns(d), 1, 3)] as Array).append(int(d["id"]))
	for d in eng.st["dice"]:
		var id := int(d["id"])
		var fresh := not _views.has(id)
		if fresh:
			var nv := DieView.new()
			nv.die_id = id
			_dice.add_child(nv)
			_views[id] = nv
		var v: DieView = _views[id]
		var pl := _die_place(d, order)
		var r: Rect2 = _anch.get(pl["a"], Rect2(_R["tray"].position, Vector2(24, 24)))
		v.mode = pl["mode"]
		v.ring = pl["ring"]
		v.note = pl["note"]
		v.selected = id == sel
		v.z_index = 2 if id == sel else (0 if pl["mode"] != "ghost" else -1)
		var dv := int(d["v"])
		if String(pl["a"]).begins_with("drv:"):
			dv = DiceEngine.drive_value(dv)
		if v.value != dv or rolled.has(id):
			v.set_face(dv, rolled.has(id))
		if not (_drag and id == _drag_id):
			v.go(r, 0.0 if fresh else 0.24)
		v.queue_redraw()
	# pulsanti
	var ph := String(eng.st["phase"])
	var go: Button = _btn["go"]
	go.text = {"idle": "TIRA I DADI", "program": "CONFERMA", "exec": "AVANTI"}[ph]
	(_btn["undo"] as Button).disabled = ph != "program" or undo.is_empty()
	(_btn["clear"] as Button).disabled = ph != "program" or DiceEngine.plan_ids(plan).is_empty()
	(_btn["rules"] as Button).text = "Regole " + rules
	queue_redraw()
	_over.queue_redraw()

func _die_at(p: Vector2) -> int:
	var best := -1
	for id in _views:
		var v: DieView = _views[id]
		if Rect2(v.position, v.size).grow(3).has_point(p):
			if best < 0 or v.z_index >= (_views[best] as DieView).z_index:
				best = id
	return best

func _hot_at(p: Vector2, kinds: Array = []) -> Dictionary:
	# le zone piccole (slot, chip) vincono su quelle grandi che le contengono
	var best := {}
	for h in _hot:
		if (h["r"] as Rect2).has_point(p) and (kinds.is_empty() or kinds.has(h["t"])):
			if best.is_empty() or (h["r"] as Rect2).get_area() < (best["r"] as Rect2).get_area():
				best = h
	return best

# ====================== tocchi ======================
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press = {"pos": e.position, "die": _die_at(e.position)}
			_drag = false
		elif not _press.is_empty():
			var id := int(_press["die"])
			if _drag:
				_drop(_drag_id, e.position)
			elif id > 0 and _die_interactive(id):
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
		if not _drag and id2 > 0 and _die_draggable(id2) and e.position.distance_to(_press["pos"]) > 10.0:
			_drag = true
			_drag_id = id2
			sel = id2
			_sync()
		if _drag:
			var v: DieView = _views[_drag_id]
			var s: float = max(v.size.x, 46.0)
			v.size = Vector2(s, s)
			v.position = e.position - v.size * 0.5
			v.z_index = 5
			_over.queue_redraw()

func _die_draggable(id: int) -> bool:
	return eng.st["phase"] == "program" and eng.die(id).get("z", "") == "pool"

func _die_interactive(id: int) -> bool:
	return _die_draggable(id)

## Tocco su un dado del lancio: libero si seleziona, già assegnato torna nel lancio.
func tap_die(id: int) -> void:
	if not _die_draggable(id):
		return
	if not DiceEngine.plan_where(plan, id).is_empty():
		if sel > 0 and sel != id:
			# un dado selezionato su un dado di guida già programmato: lo sostituisce
			var w := DiceEngine.plan_where(plan, id)
			if w["t"] == "drv":
				act_assign(sel, {"t": "drv", "s": w["s"]})
				return
		act_unassign(id)
		return
	sel = -1 if sel == id else id
	if sel > 0:
		_say("Dado %d scelto: le destinazioni possibili sono accese." % int(eng.die(id)["v"]))
	_sync()

func _tap(p: Vector2) -> void:
	var h := _hot_at(p)
	if h.is_empty():
		if sel > 0:
			sel = -1
		return
	match String(h["t"]):
		"drv", "sto":
			if sel > 0:
				act_assign(sel, {"t": h["t"], "s": h.get("s", "")})
			elif eng.st["phase"] == "program":
				_say("Scegli prima un dado dal lancio, poi tocca %s." % ("l'accumulatore" if h["t"] == "sto" else "il " + String(DiceEngine.SLOT_NAMES[h["s"]])))
		"gad":
			if sel > 0:
				act_assign(sel, {"t": "gad", "k": h["k"]})
			else:
				_say(_gadget_info(h["k"]))
		"pool":
			sel = -1
		"dmg":
			set_damage(int(eng.st["dmg"]) + int(h["d"]))
		"pen":
			eng.set_penalty(int(eng.st["pen"]) == 0)
			_say("Penalità al prossimo lancio (tamponamento, spaccatura o officina): %s." % ("un dado in meno" if int(eng.st["pen"]) == 1 else "tolta"))
		"emp":
			var on := (eng.st["off"] as Array).is_empty()
			eng.set_disabled(DiceCatalog.EMP_TARGETS if on else [])
			if on:
				# i dadi già messi sulle difese spente tornano nel lancio
				for k in DiceCatalog.EMP_TARGETS:
					for id in (plan["gad"].get(k, []) as Array).duplicate():
						plan = DiceEngine.plan_remove(plan, int(id))
			_say("EMP subìto: scudo, radar, CME, esca e campo spenti fino a fine turno." if on else "EMP tolto: le difese sono di nuovo accese.")
		"tgt":
			sn_target = int(h["i"])
			_say("%s è il bersaglio del cecchino." % bench.targets[sn_target]["n"])
		"tdist":
			var t: Dictionary = bench.targets[int(h["i"])]
			t["dist"] = int(t["dist"]) % 10 + 1
		"tshield":
			var t2: Dictionary = bench.targets[int(h["i"])]
			t2["shield"] = (int(t2["shield"]) + 1) % 4
		"tlane":
			var t3: Dictionary = bench.targets[int(h["i"])]
			t3["lane"] = (int(t3["lane"]) + 1) % 3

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

func _gadget_info(k: String) -> String:
	var g: Dictionary = DiceCatalog.GADGETS[k]
	var lv := PackedStringArray()
	for i in (g["lv"] as Array).size():
		lv.append("L%d %s" % [i + 1, g["lv"][i]])
	var cd := "il dado torna subito" if int(g["cd"]) == 0 else ("dado fermo %d turni" % int(g["cd"]) if int(g["cd"]) > 1 else "dado fermo 1 turno")
	if eng.dev_cd_on() and int(g["dev"]) > 0:
		cd += ", dispositivo fermo %d" % int(g["dev"])
	return "%s (dadi %s; %s): %s." % [g["n"], DiceCatalog.faces_text(k), cd, "; ".join(lv)]

# ====================== disegno ======================
func _fit(ci: CanvasItem, f: Font, text: String, r: Rect2, fs: int, col: Color, align := 0) -> void:
	var s := fs
	while s > 9 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > r.size.x:
		s -= 1
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	var x := r.position.x
	if w <= r.size.x:
		x += (r.size.x - w) * (0.5 if align == 1 else (1.0 if align == 2 else 0.0))
	ci.draw_string(f, Vector2(x, r.position.y + r.size.y * 0.5 + s * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, s, col)

## Come _fit, ma se a 13 punti non sta su una riga va su due (mai di più).
func _fit2(ci: CanvasItem, f: Font, text: String, r: Rect2, fs: int, col: Color) -> void:
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= r.size.x:
		_fit(ci, f, text, r, fs, col)
		return
	ci.draw_multiline_string(f, Vector2(r.position.x, r.position.y + r.size.y * 0.5 - 2), text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, 13, 2, col)

func _box(ci: CanvasItem, r: Rect2, bg: Color, border := Color(0, 0, 0, 0), bw := 0, rad := 8) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(rad)
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	ci.draw_style_box(sb, r)

func _draw() -> void:
	if _R.is_empty():
		return
	var fb := UIKit.font(UIKit.F_BOLD)
	var fk := UIKit.font(UIKit.F_BLACK)
	var ft := UIKit.font(UIKit.F_TITLE)
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	# barra in alto
	draw_rect(_R["top"], Color("0a1626"))
	draw_rect(Rect2(0, _R["top"].end.y - 2, size.x, 2), Color(UIKit.ACCENT, 0.5))
	var tr: Rect2 = _R["title"]
	_fit(self, ft, "DICE LAB", Rect2(tr.position.x + 4, 0, tr.size.x - 8, 50), 26, UIKit.TITLE_FILL)
	var ph := String(eng.st["phase"])
	var phn: String = {"idle": "pronto al lancio", "program": "programmazione", "exec": "esecuzione"}[ph]
	var turn_r: Rect2 = (_R["turn"] as Rect2).grow_individual(-6, 0, -6, 0)
	var turn_n: int = maxi(1, int(eng.st["turn"]) + (1 if ph == "idle" else 0))
	if turn_r.size.x >= 64.0:
		_fit(self, fk, ("TURNO %d  -  %s" % [turn_n, phn]) if turn_r.size.x >= 250.0 else "TURNO %d" % turn_n, turn_r, 17, UIKit.HEAD)
	# colonne dei gadget
	var names := ["ATTACCHI", "DIFESE", "MOVIMENTO"]
	for c in 3:
		if _R.has("col%d" % c):
			var cr: Rect2 = _R["col%d" % c]
			draw_rect(Rect2(cr.position.x, cr.position.y + 2, 4, 15), CAT_COL[c])
			_fit(self, fk, names[c], Rect2(cr.position.x + 10, cr.position.y, cr.size.x - 12, 20), 14, CAT_COL[c].lightened(0.25))
	for k in _cards:
		_paint_card(k, fb, fk)
	# ponte della navetta
	var s: Rect2 = _R["ship"]
	_box(self, s, DECK, Color(UIKit.LINE, 0.9), 2, 12)
	var step := 28.0
	var gx := s.position.x + fmod(s.size.x * 0.5, step)
	while gx < s.end.x - 2:
		draw_line(Vector2(gx, s.position.y + 3), Vector2(gx, s.end.y - 3), Color(0.25, 0.45, 0.65, 0.10), 1.0)
		gx += step
	var gy := s.position.y + fmod(s.size.y * 0.5, step)
	while gy < s.end.y - 2:
		draw_line(Vector2(s.position.x + 3, gy), Vector2(s.end.x - 3, gy), Color(0.25, 0.45, 0.65, 0.10), 1.0)
		gy += step
	draw_line(Vector2(s.get_center().x, s.position.y + 30), Vector2(s.get_center().x, s.end.y - 26), Color(0.3, 0.6, 0.85, 0.16), 1.0)
	# banco prova
	var b: Rect2 = _R["bench"]
	_box(self, b, Color("0c1929"), Color(UIKit.LINE, 0.9), 2, 12)
	_fit(self, fk, "BANCO PROVA: BERSAGLI (tocca per cambiare)", Rect2(b.position.x + 10, b.position.y + 2, b.size.x - 20, 20), 13, UIKit.MUTED)
	for i in bench.targets.size():
		_paint_target(i, fb, fk)
	# riga di stato
	var st: Rect2 = _R["stat"]
	_box(self, st, Color("0c1929"), Color(UIKit.LINE, 0.7), 1, 10)
	_fit2(self, fb, msg, _R["msg"], 16, Color("ff9d8a") if msg_err else UIKit.INK)
	_paint_chips(fb, fk)
	# circuito dei dadi
	var t: Rect2 = _R["tray"]
	_box(self, t, Color("0a1626"), Color(UIKit.FROST, 0.9), 2, 14)
	var zn := {"res": "RISERVA", "pool": "LANCIO", "acc": "ACCUMULO", "cd1": "RICARICA 1", "cd2": "RICARICA 2", "cd3": "RICARICA 3"}
	var zc := {"res": UIKit.LINE, "pool": UIKit.ACCENT, "acc": C_ACC, "cd1": C_CD, "cd2": C_CD, "cd3": C_CD}
	var cnt := eng.counts()
	for nm in zn:
		var z: Rect2 = _R["z_" + nm]
		var hi: bool = sel > 0 and nm == "acc" and eng.why_not(plan, sel, {"t": "sto"}) == ""
		_box(self, z, Color(zc[nm], 0.10), C_OK if hi else Color(zc[nm], 0.55), 3 if hi else 1, 9)
		_fit(self, fk, zn[nm], Rect2(z.position.x + 6, z.position.y + 1, z.size.x - 12, 17), 12, (zc[nm] as Color).lightened(0.35))
		if nm == "acc":
			for i in eng.store_limit():
				_box(self, _anch["acc:%d" % i], Color(C_ACC, 0.08), Color(C_ACC, 0.6), 1, 8)
	var total: int = eng.capacity()
	var n_drv: int = (plan["drv"] as Dictionary).size() if ph == "program" else int(cnt["out"])
	var n_gad: int = (DiceEngine.plan_used(plan) - n_drv) if ph == "program" else int(cnt["gad"])
	var n_sto: int = (plan["sto"] as Array).size() if ph == "program" else int(cnt["sto"])
	var n_pool: int = int(cnt["pool"]) - ((n_drv + n_gad + n_sto) if ph == "program" else 0)
	var foot := "%d DADI:  guida 3  ·  riserva %d  ·  lancio %d  ·  gadget %d  ·  accumulo %d  ·  ricarica %d" % [total, int(cnt["res"]), n_pool, n_gad, int(cnt["acc"]) + n_sto, int(cnt["cd"])]
	if n_drv > 0:
		foot += "  ·  in uscita dalla guida %d" % n_drv
	_fit(self, fb, foot, _R["foot"], 13, UIKit.MUTED)

func _paint_card(k: String, fb: Font, fk: Font) -> void:
	var c: Rect2 = _cards[k]
	var g: Dictionary = DiceCatalog.GADGETS[k]
	var col: Color = CAT_COL[int(g["cat"])]
	var prog: bool = eng.st["phase"] == "program"
	var lv := int((eng.preview(plan)["levels"] as Dictionary).get(k, 0))
	var status := eng.gadget_status(k)
	var tex := _token(k)
	if tex:
		# il token intero in larghezza (il nome si legge sempre); se la scheda è più alta, sotto resta la fascia
		var bh: float = c.size.x * TOKEN_SIZE.y / TOKEN_SIZE.x
		draw_rect(c, Color("0a121d"))
		if bh <= c.size.y:
			draw_texture_rect(tex, Rect2(c.position, Vector2(c.size.x, bh)), false)
		else:
			var sh0: float = TOKEN_SIZE.y * c.size.y / bh
			draw_texture_rect_region(tex, c, Rect2(0, (TOKEN_SIZE.y - sh0) * 0.25, TOKEN_SIZE.x, sh0))
	else:
		draw_rect(c, Color(col, 0.25))
		_fit(self, fk, String(g["n"]).to_upper(), Rect2(c.position.x + 8, c.position.y + 2, c.size.x - 16, c.size.y * 0.5), 15, UIKit.INK)
	var sh: float = min(clamp(c.size.y * 0.52, 30.0, 42.0), c.size.y)
	var strip := Rect2(c.position.x, c.end.y - sh, c.size.x, sh)
	draw_rect(strip, Color(0.02, 0.05, 0.09, 0.84))
	if status != "ready":
		draw_rect(c, Color(0.02, 0.04, 0.07, 0.62))
	# slot dei dadi
	var mx := int(g["max"])
	for i in mx:
		var sr: Rect2 = _anch["gad:%s:%d" % [k, i]]
		_box(self, sr, Color(col, 0.10 if i >= lv else 0.3), Color(col, 0.9 if status == "ready" else 0.35), 2 if i == lv and prog else 1, 6)
		if i >= lv:
			_fit(self, fk, "L%d" % (i + 1), sr, int(sr.size.y * 0.42), Color(col.lightened(0.3), 0.75 if status == "ready" else 0.35), 1)
	# facce ammesse e stato
	var left := Rect2(strip.position.x + 6, strip.position.y + 1, (_anch["gad:%s:0" % k] as Rect2).position.x - strip.position.x - 12, sh - 2)
	var faces: Array = g["f"]
	var fs: float = clamp(left.size.y * 0.46, 12.0, 16.0)
	var fx := left.position.x
	var two := left.size.y >= 30.0
	var fy := left.position.y + (1.0 if two else (left.size.y - fs) * 0.5)
	if faces.size() == 6:
		_box(self, Rect2(fx, fy, fs * 2.4, fs), Color(0.9, 0.93, 0.96), Color(0, 0, 0, 0), 0, 3)
		_fit(self, fk, "1-6", Rect2(fx, fy, fs * 2.4, fs), int(fs * 0.82), Color("141d29"), 1)
		fx += fs * 2.4 + 5
	else:
		for v in faces:
			_box(self, Rect2(fx, fy, fs, fs), Color(0.9, 0.93, 0.96), Color(0, 0, 0, 0), 0, 3)
			_fit(self, fk, str(v), Rect2(fx, fy, fs, fs), int(fs * 0.82), Color("141d29"), 1)
			fx += fs + 2
		fx += 3
	var txt := ""
	var tcol := UIKit.MUTED
	match status:
		"off":
			txt = "SPENTO DA EMP"
			tcol = Color("ff9d8a")
		"wait":
			txt = "RICARICA %d" % eng.device_wait(k)
			tcol = Color("ffcf6e")
		_:
			if lv > 0:
				txt = "CARICO L%d" % lv
				tcol = Color.WHITE
			else:
				txt = "PRONTO"
	var cdt := "CD%d" % int(g["cd"])
	if eng.dev_cd_on() and int(g["dev"]) > 0:
		cdt += " DISP%d" % int(g["dev"])
	if two:
		_fit(self, fk, txt + "  " + cdt, Rect2(left.position.x, left.position.y + fs + 1, left.size.x, left.size.y - fs - 1), 12, tcol)
	else:
		_fit(self, fk, txt + " " + cdt, Rect2(fx, left.position.y, left.end.x - fx, left.size.y), 12, tcol)
	# bordo: colore della categoria; acceso se carico; ciano se il dado scelto può andarci
	var can: bool = sel > 0 and eng.why_not(plan, sel, {"t": "gad", "k": k}) == ""
	var sbx := StyleBoxFlat.new()
	sbx.bg_color = Color(0, 0, 0, 0)
	sbx.draw_center = false
	sbx.set_corner_radius_all(7)
	sbx.border_color = C_OK if can else (col if status == "ready" else Color(col, 0.4))
	sbx.set_border_width_all(4 if can else (3 if lv > 0 else 2))
	if lv > 0 or can:
		sbx.shadow_color = Color(C_OK if can else col, 0.5)
		sbx.shadow_size = 7
	draw_style_box(sbx, c)

func _paint_target(i: int, fb: Font, fk: Font) -> void:
	var r: Rect2 = _R["tgt%d" % i]
	var t: Dictionary = bench.targets[i]
	var aimed: bool = i == sn_target and (cfg["g"] as Array).has("sn")
	_box(self, r, Color("12233a"), Color("ff7a5c") if aimed else Color(UIKit.LINE, 0.8), 2 if aimed else 1, 8)
	if _R["tgtc%d" % i]:
		var nw: float = (_R["tgt%d:0" % i] as Rect2).position.x - r.position.x - 10
		_fit(self, fk, "%s%s  danni %s" % [String(t["n"]).to_upper(), " [MIRA]" if aimed else "", DiceBench.half_text(int(t["half"]))], Rect2(r.position.x + 6, r.position.y, nw, r.size.y), 12, UIKit.INK)
	else:
		var head := Rect2(r.position.x + 8, r.position.y + 1, r.size.x - 16, r.size.y * 0.36)
		_fit(self, fk, String(t["n"]).to_upper() + ("  [MIRA]" if aimed else ""), Rect2(head.position, Vector2(head.size.x * 0.56, head.size.y)), 14, UIKit.INK)
		_fit(self, fb, "danni %s  %s" % [DiceBench.half_text(int(t["half"])), String(t["note"])], Rect2(head.position.x + head.size.x * 0.56, head.position.y, head.size.x * 0.44, head.size.y), 13, Color("ffcf6e") if String(t["note"]) != "" and String(t["note"]) != "in attesa" else UIKit.MUTED, 2)
	var labels := ["DIST %d" % int(t["dist"]), "SCUDO %d%s" % [int(t["shield"]), " off" if t["off"] else ""], ["CORSIA 0", "CORSIA +1", "CORSIA +2"][clampi(int(t["lane"]), 0, 2)]]
	for j in 3:
		var cr: Rect2 = _R["tgt%d:%d" % [i, j]]
		_box(self, cr, Color(UIKit.SOFT, 0.95), Color(UIKit.LINE, 1.0), 1, 6)
		_fit(self, fk, labels[j], cr.grow_individual(-4, 0, -4, 0), 12, UIKit.HEAD, 1)

func _paint_chips(fb: Font, fk: Font) -> void:
	var pv := eng.preview(plan)
	var gen := eng.generation_now()
	var base_gen := DiceCatalog.generation(cfg)
	var data := {
		"cap": ["CAP %d" % eng.capacity(), UIKit.MUTED],
		"gen": ["GEN %d" % gen, Color("ff9d8a") if gen < base_gen else UIKit.MUTED],
		"dist": ["DIST %d/%d" % [int(pv["used"]), int(pv["dist"])], Color.WHITE if int(pv["used"]) > 0 else UIKit.MUTED],
	}
	for k in data:
		var r: Rect2 = _R["chip_" + k]
		_box(self, r, Color(UIKit.SOFT, 0.9), Color(UIKit.LINE, 0.9), 1, 7)
		_fit(self, fk, data[k][0], r.grow_individual(-5, 0, -5, 0), 13, data[k][1], 1)
	var d: Rect2 = _R["chip_dmg"]
	_box(self, d, Color(UIKit.SOFT, 0.9), Color("c93636") if eng.destroyed() else Color(UIKit.LINE, 0.9), 2 if eng.destroyed() else 1, 7)
	for nm in ["dmg_minus", "dmg_plus"]:
		_box(self, _R[nm], Color(UIKit.ACCENT, 0.22), Color(UIKit.ACCENT, 0.8), 1, 6)
		_fit(self, fk, "-" if nm == "dmg_minus" else "+", _R[nm], 18, UIKit.INK, 1)
	_fit(self, fk, "DANNI %s/%d" % [DiceBench.half_text(int(eng.st["dmg"])), DiceCatalog.hull_max(cfg)],
		Rect2((_R["dmg_minus"] as Rect2).end.x + 3, d.position.y, (_R["dmg_plus"] as Rect2).position.x - (_R["dmg_minus"] as Rect2).end.x - 6, d.size.y), 13,
		Color("ff9d8a") if int(eng.st["dmg"]) > 0 else UIKit.MUTED, 1)
	var pen_on: bool = int(eng.st["pen"]) == 1
	var p: Rect2 = _R["chip_pen"]
	_box(self, p, Color("5c1f0b") if pen_on else Color(UIKit.SOFT, 0.9), Color(UIKit.WOOD) if pen_on else Color(UIKit.LINE, 0.9), 1, 7)
	_fit(self, fk, "PENALITÀ" + (" -1" if pen_on else ""), p.grow_individual(-5, 0, -5, 0), 13, UIKit.SIGN_YELLOW if pen_on else UIKit.MUTED, 1)
	var emp_on: bool = not (eng.st["off"] as Array).is_empty()
	var em: Rect2 = _R["chip_emp"]
	_box(self, em, Color("4a1030") if emp_on else Color(UIKit.SOFT, 0.9), Color("e04a8a") if emp_on else Color(UIKit.LINE, 0.9), 1, 7)
	_fit(self, fk, "EMP SUBÌTO" if emp_on else "PROVA EMP", em.grow_individual(-5, 0, -5, 0), 13, Color("ffb0d0") if emp_on else UIKit.MUTED, 1)

## Sopra la navetta: collegamenti dei gadget, slot di guida, velocità e deriva.
func _paint_over() -> void:
	if _R.is_empty() or _pod == null or not _anch.has("drv:L"):
		return
	var ci := _over
	var fb := UIKit.font(UIKit.F_BOLD)
	var fk := UIKit.font(UIKit.F_BLACK)
	var ft := UIKit.font(UIKit.F_TITLE)
	var s: Rect2 = _R["ship"]
	var pv := eng.preview(plan)
	var prog: bool = eng.st["phase"] == "program"
	# collegamenti scheda -> punto di aggancio
	var wires := {-1: 0, 1: 0}
	for k in _cards:
		var side := int(_card_side[k])
		if side == 0 or not _pod.mounts.has(k):
			continue
		var c: Rect2 = _cards[k]
		var col: Color = CAT_COL[int(DiceCatalog.GADGETS[k]["cat"])]
		var lit: bool = int((pv["levels"] as Dictionary).get(k, 0)) > 0
		var a := Vector2(c.end.x if side < 0 else c.position.x, c.get_center().y)
		var m := _ship_pt(_pod.mounts[k])
		# piste da circuito: fuori dalla scheda, giù lungo il bordo del ponte, poi dritte al punto di aggancio
		var lane: int = wires[side]
		wires[side] = lane + 1
		var bus: float = (s.position.x + 12.0 + lane * 7.0) if side < 0 else (s.end.x - 12.0 - lane * 7.0)
		var colr := Color(col, 0.95 if lit else 0.42)
		ci.draw_polyline(PackedVector2Array([a, Vector2(bus, a.y), Vector2(bus, m.y), m]), colr, 2.5 if lit else 1.4, true)
		ci.draw_circle(m, 5.0 if lit else 3.5, colr)
		if lit:
			ci.draw_arc(m, 9.0, 0, TAU, 24, Color(col, 0.6), 2.0, true)
	# fiamme dei motori: più lunghe col valore del dado
	for i in 2:
		var nz: Dictionary = _pod.nozzles[i]
		var p := _ship_pt(nz["pos"])
		var v := int(pv["L"] if i == 0 else pv["R"])
		var px := (_R["view"] as Rect2).size.y / _cam.size
		var w: float = float(nz["r"]) * px * 0.9
		var ln: float = px * (0.03 + 0.022 * v)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-w, 0), p + Vector2(w, 0), p + Vector2(0, ln)]), Color(0.35, 0.85, 1.0, 0.55))
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-w * 0.5, 0), p + Vector2(w * 0.5, 0), p + Vector2(0, ln * 0.6)]), Color(0.9, 0.98, 1.0, 0.8))
	# slot di guida
	var lab := {"L": "MOTORE SX", "R": "MOTORE DX", "B": "FRENO"}
	var tgt := {"L": _ship_pt(_pod.mounts["engL"]), "R": _ship_pt(_pod.mounts["engR"]), "B": _ship_pt(_pod.mounts["hull"] + Vector3(0, 0, -0.12))}
	for sl in DiceEngine.SLOTS:
		var r: Rect2 = _anch["drv:" + sl]
		var can: bool = sel > 0 and eng.why_not(plan, sel, {"t": "drv", "s": sl}) == ""
		var changed: bool = prog and (plan["drv"] as Dictionary).has(sl)
		ci.draw_line(r.get_center(), tgt[sl], Color(C_DRV, 0.5), 2.0, true)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.09, 0.14, 0.9)
		sb.set_corner_radius_all(int(r.size.x * 0.24))
		sb.border_color = C_OK if can else Color(C_DRV, 0.9)
		sb.set_border_width_all(4 if can else 2)
		if can:
			sb.shadow_color = Color(C_OK, 0.5)
			sb.shadow_size = 8
		ci.draw_style_box(sb, r.grow(5))
		_fit(ci, fk, lab[sl], Rect2(r.position.x - 26, r.end.y + 6, r.size.x + 52, 16), 12, C_OK if changed else C_DRV, 1)
	# velocità e deriva
	var spd := int(pv["speed"])
	var dr := int(pv["drift"])
	var now := eng.mat()
	var was: int = maxi(0, int(now["L"]) + int(now["R"]) - int(now["B"]))
	var hw: float = min(150.0, s.size.x * 0.42)
	var left := Rect2(s.position.x + 10, s.position.y + 4, hw, 28)
	_fit(ci, fk, "VELOCITÀ", Rect2(left.position, Vector2(74, 28)), 13, UIKit.MUTED)
	_fit(ci, ft, str(spd), Rect2(left.position.x + 76, left.position.y, 40, 28), 24, UIKit.TITLE_FILL)
	if int(pv["boost"]) > 0:
		_fit(ci, fk, "(+%d)" % int(pv["boost"]), Rect2(left.position.x + 116, left.position.y, hw - 116, 28), 13, CAT_COL[2])
	elif prog and spd != was:
		_fit(ci, fk, "era %d" % was, Rect2(left.position.x + 116, left.position.y, hw - 116, 28), 12, UIKit.MUTED)
	var right := Rect2(s.end.x - 10 - hw, s.position.y + 4, hw, 28)
	var dtx := "0" if dr == 0 else str(absi(dr))
	_fit(ci, ft, dtx, Rect2(right.end.x - 62, right.position.y, 26, 28), 24, UIKit.TITLE_FILL, 2)
	_fit(ci, fk, "DERIVA", Rect2(right.end.x - 62 - 64, right.position.y, 60, 28), 13, UIKit.MUTED, 2)
	# freccia della deriva, disegnata (niente simboli del font)
	var ac := Vector2(right.end.x - 16, right.get_center().y)
	if dr == 0:
		ci.draw_circle(ac, 4.0, UIKit.MUTED)
	else:
		var sg := 1.0 if dr > 0 else -1.0
		ci.draw_colored_polygon(PackedVector2Array([ac + Vector2(-12 * sg, -4), ac + Vector2(2 * sg, -4), ac + Vector2(2 * sg, -10), ac + Vector2(14 * sg, 0), ac + Vector2(2 * sg, 10), ac + Vector2(2 * sg, 4), ac + Vector2(-12 * sg, 4)]), UIKit.TITLE_FILL)
	# navetta: nome e componenti
	var parts := "telaio %s, motori %s, batteria %s, scafo %s" % [String(DiceCatalog.FRAMES[cfg["eng"]][0]).to_lower(),
		["normali", "stabili", "agili", "potenti", "ionici"][int(cfg["mt"])],
		String(DiceCatalog.BATTERIES[cfg["bat"]][0]).to_lower(), String(DiceCatalog.HULLS[cfg["hull"]][0]).to_lower()]
	var comp := "%s  -  %s" % [_cfg_name().to_upper(), parts]
	var comp_r := Rect2(s.position.x + 10, s.end.y - 24, s.size.x - 20, 20)
	_fit(ci, fb, comp if fb.get_string_size(comp, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x <= comp_r.size.x else parts, comp_r, 13, UIKit.MUTED, 1)
	if eng.destroyed():
		_box(ci, Rect2(s.get_center().x - 130, s.get_center().y - 22, 260, 44), Color(0.3, 0.05, 0.05, 0.92), Color("ff6b5a"), 2, 10)
		_fit(ci, ft, "NAVETTA DISTRUTTA", Rect2(s.get_center().x - 120, s.get_center().y - 22, 240, 44), 18, Color("ffd0c8"), 1)

# ====================== pannelli sopra (diario, configurazione) ======================
func _open(kind: String) -> void:
	_ov_kind = kind
	_ov_page = 0
	if kind == "cfg":
		_draft = cfg.duplicate(true)
		_draft_free = free_bench
	_ov.visible = true
	_ov.queue_redraw()

func _close_ov() -> void:
	_ov.visible = false
	_ov_kind = ""
	_sync_preset()

func _ov_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		var hit := {}
		for h in _ov_hot:
			if (h["r"] as Rect2).has_point(e.position):
				hit = h
		if not hit.is_empty():
			_ov_act(hit)
		_ov.accept_event()
		_ov.queue_redraw()

func _ov_act(h: Dictionary) -> void:
	match String(h["t"]):
		"close":
			_close_ov()
		"page":
			_ov_page = maxi(0, _ov_page + int(h["d"]))
		"opt":
			_draft[h["k"]] = int(h["v"])
		"gad":
			var g: Array = _draft["g"]
			if g.has(h["k"]):
				g.erase(h["k"])
			else:
				g.append(h["k"])
			_draft = DiceCatalog.clean(_draft)
		"all":
			_draft["g"] = DiceCatalog.ORDER.duplicate()
			_draft_free = true
		"none":
			_draft["g"] = []
		"free":
			_draft_free = not _draft_free
		"apply":
			if _draft_free or DiceCatalog.cost(_draft) <= DiceCatalog.CREDITS:
				free_bench = _draft_free
				_ov.visible = false
				_ov_kind = ""
				new_run(_draft, rules, run_seed + 1)

func _ov_btn(r: Rect2, text: String, act: Dictionary, primary := false, enabled := true) -> void:
	var fk := UIKit.font(UIKit.F_BLACK)
	var bg := UIKit.WOOD if primary else Color(UIKit.SOFT, 0.98)
	_box(_ov, r, Color(bg, 1.0 if enabled else 0.4), UIKit.WOOD_DARK if primary else UIKit.LINE, 2, 10)
	_fit(_ov, fk, text, r.grow_individual(-8, 0, -8, 0), 16, Color(UIKit.SIGN_YELLOW if primary else UIKit.INK, 1.0 if enabled else 0.45), 1)
	if enabled:
		act["r"] = r
		_ov_hot.append(act)

func _paint_ov() -> void:
	_ov_hot = []
	if _ov_kind == "":
		return
	var fb := UIKit.font(UIKit.F_BOLD)
	var fk := UIKit.font(UIKit.F_BLACK)
	var ft := UIKit.font(UIKit.F_TITLE)
	_ov.draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.02, 0.05, 0.78))
	var pw: float = min(size.x - 24, 1040.0)
	var phh: float = min(size.y - 24, 680.0)
	var p := Rect2((size.x - pw) * 0.5, (size.y - phh) * 0.5, pw, phh)
	_box(_ov, p, Color("0c1727"), UIKit.FROST, 2, 16)
	var x := p.position.x + 18
	var w := p.size.x - 36
	var y := p.position.y + 10
	if _ov_kind == "log":
		_fit(_ov, ft, "DIARIO DI BORDO", Rect2(x, y, w - 320, 40), 22, UIKit.TITLE_FILL)
		var lh := 23.0
		var per := int((p.size.y - 70) / lh)
		var pages := maxi(1, int(ceil(float(diary.size()) / per)))
		_ov_page = clampi(_ov_page, 0, pages - 1)
		# pagina 0 = le righe più recenti
		var last := diary.size() - _ov_page * per
		var first := maxi(0, last - per)
		var ly := y + 50
		for i in range(first, last):
			var line := String(diary[i])
			var head := line.begins_with("TURNO") or line.begins_with("Prova")
			_fit(_ov, fk if head else fb, line, Rect2(x, ly, w, lh), 15, UIKit.HEAD if head else UIKit.INK)
			ly += lh
		var bx := p.end.x - 18
		bx -= 100; _ov_btn(Rect2(bx, y, 100, 38), "Chiudi", {"t": "close"}, true)
		bx -= 106; _ov_btn(Rect2(bx, y, 100, 38), "Più recenti", {"t": "page", "d": -1}, false, _ov_page > 0)
		bx -= 106; _ov_btn(Rect2(bx, y, 100, 38), "Precedenti", {"t": "page", "d": 1}, false, _ov_page < pages - 1)
		return
	# configurazione
	var cost := DiceCatalog.cost(_draft)
	var over := cost > DiceCatalog.CREDITS and not _draft_free
	_fit(_ov, ft, "NAVETTA DI PROVA", Rect2(x, y, w * 0.5, 40), 22, UIKit.TITLE_FILL)
	_fit(_ov, fk, ("BANCO LIBERO: budget ignorato (%d crediti)" % cost) if _draft_free else "CREDITI %d / %d" % [cost, DiceCatalog.CREDITS],
		Rect2(x + w * 0.5, y, w * 0.5, 40), 17, Color("ff9d8a") if over else UIKit.ENERGY, 2)
	y += 46
	var rows := [
		["Telaio", "eng", DiceCatalog.FRAMES, func(o): return "gen %d, distr. %d" % [int(o[2]), int(o[3])]],
		["Scafo", "hull", DiceCatalog.HULLS, func(o): return "distrutta a %d danni" % int(o[2])],
		["Motori", "mt", DiceCatalog.MOTORS, func(o): return String(MOTOR_SHORT[String(o[0])])],
		["Batteria", "bat", DiceCatalog.BATTERIES, func(o): return "capacità %d, accumulo %d" % [int(o[2]), int(o[3])]],
	]
	var avail := p.end.y - 60 - y
	var rh: float = clamp((avail * 0.5 - 12) / 4.0, 40.0, 54.0)
	var lw := 84.0
	for row in rows:
		_fit(_ov, fk, String(row[0]).to_upper(), Rect2(x, y, lw, rh), 14, UIKit.HEAD)
		var opts: Array = row[2]
		var ow := (w - lw - 6.0 * (opts.size() - 1)) / opts.size()
		for i in opts.size():
			var r := Rect2(x + lw + i * (ow + 6), y, ow, rh - 5)
			var on: bool = int(_draft[row[1]]) == i
			_box(_ov, r, Color(UIKit.ACCENT, 0.28) if on else Color(UIKit.SOFT, 0.95), UIKit.ACCENT if on else UIKit.LINE, 3 if on else 1, 9)
			_fit(_ov, fk, "%s (%d)" % [opts[i][0], int(opts[i][1])], Rect2(r.position.x + 8, r.position.y + 1, r.size.x - 16, r.size.y * 0.52), 15, Color.WHITE if on else UIKit.INK, 1)
			_fit(_ov, fb, (row[3] as Callable).call(opts[i]), Rect2(r.position.x + 6, r.position.y + r.size.y * 0.5, r.size.x - 12, r.size.y * 0.46), 12, UIKit.MUTED, 1)
			_ov_hot.append({"r": r, "t": "opt", "k": row[1], "v": i})
		y += rh
	y += 4
	_fit(_ov, fk, "GADGET MONTATI (1 credito ciascuno): %d" % (_draft["g"] as Array).size(), Rect2(x, y, w, 22), 14, UIKit.HEAD)
	y += 24
	var gh := p.end.y - 58 - y
	# 6 o 3 per riga: quella che dà i token più grandi
	var per_row := 6
	var gw := 0.0
	var ghh := 0.0
	for pr in [6, 3]:
		var rws := int(ceil(18.0 / pr))
		var cw: float = (w - 6.0 * (pr - 1)) / pr
		var chh: float = min((gh - 6.0 * (rws - 1)) / rws, cw / 3.99)
		if chh > ghh + 0.5:
			per_row = pr
			ghh = chh
			gw = min(cw, chh * 3.99)
	for i in DiceCatalog.ORDER.size():
		var k: String = DiceCatalog.ORDER[i]
		var r := Rect2(x + (i % per_row) * (gw + 6), y + (i / per_row) * (ghh + 6), gw, ghh)
		var on: bool = (_draft["g"] as Array).has(k)
		var tex := _token(k)
		if tex:
			var sc: float = max(r.size.x / TOKEN_SIZE.x, r.size.y / TOKEN_SIZE.y)
			var src := r.size / sc
			_ov.draw_texture_rect_region(tex, r, Rect2(Vector2(0, (TOKEN_SIZE.y - src.y) * 0.5), src), Color(1, 1, 1, 1.0 if on else 0.3))
		else:
			_fit(_ov, fk, DiceCatalog.gname(k), r, 14, UIKit.INK, 1)
		if on:
			var sb := StyleBoxFlat.new()
			sb.draw_center = false
			sb.set_corner_radius_all(6)
			sb.border_color = C_OK
			sb.set_border_width_all(3)
			_ov.draw_style_box(sb, r)
		_ov_hot.append({"r": r, "t": "gad", "k": k})
	var by := p.end.y - 50
	var bx := x
	_ov_btn(Rect2(bx, by, 150, 40), "Tutti i 18", {"t": "all"}); bx += 156
	_ov_btn(Rect2(bx, by, 110, 40), "Nessuno", {"t": "none"}); bx += 116
	_ov_btn(Rect2(bx, by, 170, 40), "Banco libero: " + ("sì" if _draft_free else "no"), {"t": "free"})
	var ex := p.end.x - 18
	ex -= 230; _ov_btn(Rect2(ex, by, 230, 40), "APPLICA E RICOMINCIA" if not over else "TROPPI CREDITI", {"t": "apply"}, true, not over)
	ex -= 116; _ov_btn(Rect2(ex, by, 110, 40), "Chiudi", {"t": "close"})
