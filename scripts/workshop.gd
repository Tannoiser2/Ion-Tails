class_name Workshop
extends Control
## Officina: si costruisce la propria navetta (nome, modello, scafo, motori, batteria, gadget)
## con ShipBuild.CREDITS crediti. Si salva sul dispositivo e si può pubblicare nella galleria
## online, da cui si prendono le navette degli altri.

signal closed

var main                       # la scena principale (campi di testo, token, rete)
const TOKEN_ASPECT := 4.0

var land := true
var cfg: Dictionary = {}       # navetta in costruzione
var view := "build"            # "build" oppure "gallery"
var msg := ""
var _gal: Array = []
var _gal_state := ""           # "", "loading", "ok", "error"
var _preview: SledThumb
var _preview_sig := ""
var _name_le: LineEdit
var _box: VBoxContainer          # tutto il contenuto: rimpicciolito quanto serve per stare nella finestra
var _fit_gen := 0
var _pg_saved := 0
var _pg_gal := 0

func _init(m, is_land: bool, start: Dictionary = {}) -> void:
	main = m
	land = is_land
	cfg = ShipBuild.sanitize(start) if not start.is_empty() else ShipBuild.standard()
	if int(cfg.get("model", -1)) < 0:
		cfg["model"] = 0
	if str(cfg.get("name", "")) == "Di serie":
		cfg["name"] = "La mia navetta"
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	add_child(_box)
	resized.connect(_fit)
	_build()
	_fit()

func _rebuild() -> void:
	# l'anteprima 3D resta la stessa (non si ricarica il modello a ogni tocco)
	if _preview and _preview.get_parent():
		_preview.get_parent().remove_child(_preview)
	UIKit.clear(_box)
	_build()
	_fit()

func _build() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := ShipBuild.left(cfg)
	# intestazione: Indietro, titolo e crediti rimasti
	var head: HBoxContainer = main._page_header("Officina", func(): closed.emit())
	var cl := UIKit.label("crediti rimasti", 16, UIKit.MUTED)
	cl.autowrap_mode = TextServer.AUTOWRAP_OFF
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(cl)
	var cn: Label = main._big("%d" % left, 46, UIKit.ENERGY if left > 0 else UIKit.MUTED)
	cn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(cn)
	var cd := UIKit.label("di %d" % ShipBuild.CREDITS, 16, UIKit.MUTED)
	cd.autowrap_mode = TextServer.AUTOWRAP_OFF
	cd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(cd)
	_box.add_child(head)
	var m := int(cfg.get("model", 0))
	var sig := "%d|%s" % [m, JSON.stringify([cfg.get("hull"), cfg.get("eng"), cfg.get("mt"), cfg.get("bat"), cfg.get("g")])]
	if _preview == null:
		_preview = SledThumb.new(SledGame.COLORS[m], 240, 200, m, cfg)
		_preview.spin = 0.6
		_preview.fit_mul = 1.0
		_preview.look_from(Vector3(0, 1.0, 1.15), Vector3(0, 0.06, 0), 0.44)
		_preview_sig = sig
	elif _preview_sig != sig:
		_preview.rebuild(SledGame.COLORS[m], m, cfg)
		_preview_sig = sig
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size = Vector2(220, 200)
	var pv := PanelContainer.new()
	pv.add_theme_stylebox_override("panel", UIKit.box(Color(0, 0, 0, 0.3), 16, UIKit.LINE, 1, 4))
	pv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.add_child(_preview)
	if land:
		# quattro colonne, tutto in pagina: navette · anteprima · pezzi · gadget
		var cols := HBoxContainer.new()
		cols.add_theme_constant_override("separation", 12)
		cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_box.add_child(cols)
		var c1: PanelContainer = main._card(205)
		c1.size_flags_stretch_ratio = 0.5
		c1.add_child(_ships_column())
		cols.add_child(c1)
		var c2: PanelContainer = main._card(215)
		c2.size_flags_stretch_ratio = 0.6
		var mid := VBoxContainer.new()
		mid.add_theme_constant_override("separation", 8)
		mid.add_child(pv)
		_identity(mid)
		c2.add_child(mid)
		cols.add_child(c2)
		var c3: PanelContainer = main._card(300)
		c3.size_flags_stretch_ratio = 1.7
		var pcol := _parts_column()
		pcol.add_child(_stats_box())
		c3.add_child(pcol)
		cols.add_child(c3)
		var c4: PanelContainer = main._card(290)
		c4.size_flags_stretch_ratio = 1.2
		c4.add_child(_gadgets_column(left, 2))
		cols.add_child(c4)
	else:
		# in verticale: anteprima e nome in alto, pezzi e gadget affiancati, navette in basso
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 12)
		pv.custom_minimum_size = Vector2(300, 230)
		top.add_child(pv)
		var idc: PanelContainer = main._card(300)
		idc.size_flags_vertical = 0
		var idv := VBoxContainer.new()
		idv.add_theme_constant_override("separation", 8)
		_identity(idv)
		idv.add_child(_stats_box())
		idc.add_child(idv)
		top.add_child(idc)
		_box.add_child(top)
		var mid2 := HBoxContainer.new()
		mid2.add_theme_constant_override("separation", 12)
		var cp: PanelContainer = main._card(340)
		cp.size_flags_vertical = 0
		cp.add_child(_parts_column())
		mid2.add_child(cp)
		var cg: PanelContainer = main._card(340)
		cg.size_flags_vertical = 0
		cg.add_child(_gadgets_column(left, 2))
		mid2.add_child(cg)
		_box.add_child(mid2)
		var cs: PanelContainer = main._card(0)
		cs.size_flags_vertical = 0
		var sh := HBoxContainer.new()
		sh.add_theme_constant_override("separation", 16)
		for bx in [_saved_box(), _presets_row(), _gallery_box()]:
			bx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bx.custom_minimum_size = Vector2(220, 0)
			sh.add_child(bx)
		cs.add_child(sh)
		_box.add_child(cs)
	if _gal_state == "":
		_load_gallery()

## Niente barre di scorrimento: se il contenuto non entra, tutta la pagina si rimpicciolisce.
func _fit() -> void:
	_fit_gen += 1
	var gen := _fit_gen
	for it in 4:
		if not is_inside_tree() or gen != _fit_gen:
			return
		var avail := size
		if avail.x < 50.0 or avail.y < 50.0:
			await get_tree().process_frame
			continue
		var need := _box.get_combined_minimum_size()
		var sc: float = min(1.0, min(avail.x / max(need.x, 1.0), avail.y / max(need.y, 1.0)))
		_box.scale = Vector2(sc, sc)
		_box.position = Vector2.ZERO
		_box.size = avail / sc
		# le altezze di carte e token seguono la larghezza: si ricontrolla al fotogramma dopo
		await get_tree().process_frame

## Nome, colore, caratteristiche e (in orizzontale) i tasti Salva e Pubblica.
func _identity(parent: Control, with_actions := true) -> void:
	var m := int(cfg.get("model", 0))
	_name_le = main._line_edit("nome della navetta", 24)
	_name_le.text = str(cfg.get("name", ""))
	_name_le.text_changed.connect(func(t: String): cfg["name"] = t.strip_edges())
	_name_le.custom_minimum_size = Vector2(0, 48)
	parent.add_child(_name_le)
	var mg := HBoxContainer.new()
	mg.add_theme_constant_override("separation", 6)
	for i in ShipBuild.MODELS.size():
		# il colore si sceglie con un tassello colorato (il nome compare tenendo il puntatore sopra)
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = ShipBuild.MODELS[i]
		var col: Color = SledGame.COLORS[i]
		UIKit.style_button(b, Color(col, 1.0 if i == m else 0.45), UIKit.INK, Color.WHITE if i == m else Color(col, 0.8), 3 if i == m else 1, 10)
		b.pressed.connect(func():
			cfg["model"] = i
			_rebuild())
		mg.add_child(b)
	parent.add_child(mg)
	if msg != "":
		var ml := UIKit.label(msg, 15, UIKit.HEAD)
		ml.custom_minimum_size = Vector2(200, 46)
		ml.max_lines_visible = 2
		parent.add_child(ml)
	if with_actions:
		_actions(parent)

func _actions(parent: Control) -> void:
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 10)
	var bs := UIKit.cta("Salva")
	bs.pressed.connect(_save)
	var bp := UIKit.button("Pubblica")
	bp.tooltip_text = "Salva la navetta e la mette nella galleria online"
	bp.pressed.connect(_publish)
	for b in [bs, bp]:
		b.custom_minimum_size = Vector2(0, 54)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acts.add_child(b)
	parent.add_child(acts)

## I pezzi: scafo, mazzo, tipo di motori, batteria e gadget.
func _parts_column() -> VBoxContainer:
	var rc := VBoxContainer.new()
	rc.add_theme_constant_override("separation", 8)
	rc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_part_row(rc, "Scafo", "hull", ShipBuild.HULLS, 1, 5)
	_part_row(rc, "Mazzo dei motori (le tue 20 carte)", "eng", ShipBuild.ENGINES, 1, 3)
	_part_row(rc, "Tipo di motori (come guidi)", "mt", ShipBuild.MOTOR_TYPES, 1, 2, 0)
	_part_row(rc, "Batteria", "bat", ShipBuild.BATTERIES, 1, 3)
	return rc

## I gadget, divisi per tipo: attacchi, difese, movimento.
func _gadgets_column(left: int, gcols: int) -> Control:
	var rc := VBoxContainer.new()
	rc.add_theme_constant_override("separation", 8)
	rc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rc.add_child(UIKit.heading("Gadget montati (1 credito l'uno)"))
	var g: Array = cfg.get("g", [])
	for ci in SledGame.CATEGORIES.size():
		var cat: String = SledGame.CATEGORIES[ci]
		var gcol: Color = [Color("ff6a5a"), Color("4fb8ff"), Color("6fe3c8")][ci]
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", UIKit.box(Color(gcol, 0.06), 10, Color(gcol, 0.45), 1, 6))
		var hb := VBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		pc.add_child(hb)
		hb.add_child(GadgetBar.make(cat, 26.0))
		var grid := GridContainer.new()
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.columns = gcols
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 2)
		var tbs: Array = []
		for k in SledGame.GADGET_ORDER:
			if String(SledGame.GADGETS[k][1]) != cat:
				continue
			var tb := _gadget_toggle(k, g.has(k), left)
			tbs.append(tb)
			grid.add_child(tb)
		# i token occupano tutta la larghezza: l'altezza segue la larghezza vera
		grid.resized.connect(func():
			var w: float = grid.size.x
			if w < 50.0:
				return
			var th: float = ((w - 4.0 * (gcols - 1)) / gcols) / TOKEN_ASPECT
			for tb2 in tbs:
				if absf((tb2 as Button).custom_minimum_size.y - th) > 0.5:
					(tb2 as Button).custom_minimum_size = Vector2(0, th))
		hb.add_child(grid)
		rc.add_child(pc)
	return rc

## Tutte le navette in una colonna: le mie, i modelli pronti e la galleria online.
func _ships_column() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.add_child(_saved_box())
	v.add_child(_presets_row())
	v.add_child(_gallery_box())
	return v

## Riga di tre schede (scafo, motori o batteria): nome, costo e descrizione.
func _part_row(parent: Control, _title: String, key: String, opts: Array, _cost_i: int, _desc_i: int, def := 1) -> void:
	# titolo e carte sono le immagini disegnate: assets/workshop/<chiave>_<n>.webp
	var ht: Texture2D = load("res://assets/workshop/head_%s.webp" % key)
	var hd := TextureRect.new()
	hd.texture = ht
	hd.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hd.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	var hh := 24.0
	hd.custom_minimum_size = Vector2(0, hh)
	hd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(hd)
	var row := GridContainer.new()
	var ncol: int = opts.size()
	row.columns = ncol
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 4)
	var cur := int(cfg.get(key, def))
	var btns: Array = []
	var asp := 2.0
	for i in opts.size():
		var on := i == cur
		var trial := cfg.duplicate(true)
		trial[key] = i
		var ok := ShipBuild.cost(trial) <= ShipBuild.CREDITS
		var tex: Texture2D = load("res://assets/workshop/%s_%d.webp" % [key, i])
		if i == 0:
			asp = float(tex.get_width()) / float(tex.get_height())
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 60)
		b.disabled = not on and not ok
		b.tooltip_text = str(opts[i][0])
		var empty := StyleBoxEmpty.new()
		for sn in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(sn, empty)
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.modulate = Color(1.1, 1.1, 1.1, 1) if on else (Color(0.5, 0.52, 0.58, 0.7) if b.disabled else Color(0.78, 0.8, 0.86, 1))
		b.add_child(t)
		if on:
			# la carta scelta ha il bordo azzurro
			var fr := Panel.new()
			fr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0, 0, 0, 0)
			sb.set_border_width_all(4)
			sb.border_color = Color("22e6ff")
			sb.set_corner_radius_all(14)
			sb.shadow_color = Color(0.1, 0.85, 1.0, 0.45)
			sb.shadow_size = 6
			fr.add_theme_stylebox_override("panel", sb)
			b.add_child(fr)
		b.pressed.connect(func():
			cfg[key] = i
			_rebuild())
		btns.append(b)
		row.add_child(b)
	# l'altezza segue la larghezza vera: le carte riempiono tutto lo spazio
	row.resized.connect(func():
		var w: float = row.size.x
		if w < 50.0:
			return
		var th: float = ((w - 4.0 * (ncol - 1)) / ncol) / asp
		for bb in btns:
			if absf((bb as Button).custom_minimum_size.y - th) > 0.5:
				(bb as Button).custom_minimum_size = Vector2(0, th))
	parent.add_child(row)

func _style_choice(b: Button, on: bool) -> void:
	if on:
		UIKit.style_button(b, Color(UIKit.ACCENT, 0.22), UIKit.INK, UIKit.ACCENT, 3, 12)
	else:
		UIKit.style_button(b, Color(UIKit.SOFT, 0.92), UIKit.INK, UIKit.LINE, 1, 12)

func _small_btn(text: String, on: bool, col := Color(0, 0, 0, 0)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(160, 40)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_font_override("font", UIKit.font(UIKit.F_BOLD))
	if on:
		UIKit.style_button(b, Color(col if col.a > 0 else UIKit.ACCENT, 0.35), UIKit.INK, col if col.a > 0 else UIKit.ACCENT, 3, 10)
	else:
		UIKit.style_button(b, Color(UIKit.SOFT, 0.92), UIKit.INK, Color(col, 0.5) if col.a > 0 else UIKit.LINE, 1, 10)
	return b

## Il token del gadget: acceso se montato.
func _gadget_toggle(k: String, on: bool, left: int) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 60)
	b.tooltip_text = "%s: %s" % [SledGame.gadget_name(k), SledGame.GADGETS[k][2]]
	b.disabled = not on and left < ShipBuild.GADGET_COST
	var empty := StyleBoxEmpty.new()
	for sn in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(sn, empty)
	var t := TextureRect.new()
	t.texture = main._gadget_tex(k)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.modulate = Color(1.12, 1.12, 1.12, 1) if on else Color(0.45, 0.48, 0.55, 0.7)
	b.add_child(t)
	b.pressed.connect(func():
		var g: Array = (cfg.get("g", []) as Array).duplicate()
		if g.has(k):
			g.erase(k)
		else:
			g.append(k)
		cfg["g"] = g
		_rebuild())
	return b

## Le caratteristiche in gara, in parole semplici.
func _stats_box() -> Control:
	var hull: Array = ShipBuild.HULLS[int(cfg["hull"])]
	var eng: Array = ShipBuild.ENGINES[int(cfg["eng"])]
	var bat := ShipBuild.battery(cfg)
	var cm := ShipBuild.curve_mod(cfg)
	var cnt: Array = eng[2]
	var lines := [
		"Distrutta al [b]%d°[/b] danno, [b]%d[/b] carte in mano" % [int(hull[2]) + 1, ShipBuild.hand_max(cfg)],
		"Curve: [b]%s[/b]" % ("+%d al limite" % cm if cm > 0 else ("%d al limite" % cm if cm < 0 else "limite normale")),
		"Carte da 1 a 5: [b]%d, %d, %d, %d, %d[/b]" % cnt,
		"Motori: [b]%s[/b]" % String(ShipBuild.MOTOR_TYPES[ShipBuild.motor(cfg)][0]).to_lower(),
		"Punti gadget: [b]%s[/b]" % ("normali" if bat == 0 else ("%+d" % bat)),
	]
	var r := UIKit.rich(15)
	r.text = "\n".join(lines)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.box(Color(UIKit.SOFT, 0.7), 10, UIKit.LINE, 1, 10))
	p.add_child(r)
	return p

func _presets_row() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.add_child(UIKit.heading("Modelli pronti"))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	for p in ShipBuild.PRESETS:
		var b := _small_btn(String(p["name"]), false)
		b.custom_minimum_size = Vector2(100, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pc: Dictionary = p
		b.pressed.connect(func():
			var c := ShipBuild.sanitize(pc)
			if int(c["model"]) < 0:
				c["model"] = int(cfg.get("model", 0))
			c["name"] = str(pc["name"]) if str(pc["name"]) != "Di serie" else "La mia navetta"
			cfg = c
			msg = "Modello «%s» caricato: cambialo come vuoi." % pc["name"]
			_rebuild())
		row.add_child(b)
	v.add_child(row)
	return v

func _saved_box() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var list := ShipBuild.load_local()
	v.add_child(UIKit.heading("Le mie navette (%d)" % list.size()))
	if list.is_empty():
		v.add_child(UIKit.label("Nessuna navetta salvata: costruiscila e premi «Salva».", 15, UIKit.MUTED))
		return v
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 4)
	_pg_saved = clampi(_pg_saved, 0, (list.size() - 1) / PER_PAGE)
	for c in list.slice(_pg_saved * PER_PAGE, _pg_saved * PER_PAGE + PER_PAGE):
		var r: BoxContainer = VBoxContainer.new() if land else HBoxContainer.new()
		r.add_theme_constant_override("separation", 2 if land else 6)
		var br2 := HBoxContainer.new()
		br2.add_theme_constant_override("separation", 6)
		var nl := UIKit.label("%s" % c["name"], 16, UIKit.INK if str(c.get("id", "")) != str(cfg.get("id", "-")) else UIKit.HEAD)
		nl.add_theme_font_override("font", UIKit.font(UIKit.F_BOLD))
		nl.autowrap_mode = TextServer.AUTOWRAP_OFF
		nl.clip_text = true
		nl.custom_minimum_size = Vector2(70, 0)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.tooltip_text = ShipBuild.summary(c)
		nl.mouse_filter = Control.MOUSE_FILTER_STOP
		r.add_child(nl)
		var b1 := _small_btn("Carica", false)
		b1.custom_minimum_size = Vector2(70, 34)
		b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL if land else 0
		var cc: Dictionary = c
		b1.pressed.connect(func():
			cfg = cc.duplicate(true)
			msg = "«%s» caricata." % cc["name"]
			_rebuild())
		br2.add_child(b1)
		var b2 := _small_btn("Cancella", false)
		b2.custom_minimum_size = Vector2(84, 34)
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL if land else 0
		b2.pressed.connect(func():
			ShipBuild.remove_local(str(cc.get("id", "")))
			if str(cfg.get("id", "")) == str(cc.get("id", "")):
				cfg.erase("id")
			msg = "«%s» cancellata dal dispositivo." % cc["name"]
			_rebuild())
		br2.add_child(b2)
		r.add_child(br2)
		lv.add_child(r)
	v.add_child(lv)
	_pager(v, list.size(), _pg_saved, func(d: int):
		_pg_saved += d
		_rebuild())
	return v

const PER_PAGE := 3
## Tasti per sfogliare un elenco lungo (al posto dello scorrimento).
func _pager(parent: Control, n: int, page: int, step: Callable) -> void:
	if n <= PER_PAGE:
		return
	var pages := (n - 1) / PER_PAGE + 1
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	var bp := _small_btn("Prima", false)
	bp.custom_minimum_size = Vector2(70, 32)
	bp.size_flags_horizontal = 0
	bp.disabled = page <= 0
	bp.pressed.connect(func(): step.call(-1))
	r.add_child(bp)
	var l := UIKit.label("%d di %d" % [page + 1, pages], 14, UIKit.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	var bn := _small_btn("Dopo", false)
	bn.custom_minimum_size = Vector2(70, 32)
	bn.size_flags_horizontal = 0
	bn.disabled = page >= pages - 1
	bn.pressed.connect(func(): step.call(1))
	r.add_child(bn)
	parent.add_child(r)

func _current() -> Dictionary:
	if str(cfg.get("name", "")) == "":
		cfg["name"] = "Navetta senza nome"
	return cfg

func _save() -> void:
	var s := ShipBuild.store(_current())
	cfg = s
	msg = "«%s» salvata sul dispositivo: la trovi nella scelta delle navette del menu." % s["name"]
	_rebuild()

func _publish() -> void:
	var c := ShipBuild.store(_current())
	cfg = c
	msg = "Pubblico «%s» nella galleria…" % c["name"]
	_rebuild()
	var author: String = main._player_name() if main.has_method("_player_name") else ""
	var r: Dictionary = await ShipBuild.publish(main._net(), c, author)
	if r.get("ok", false):
		cfg["gid"] = r["id"]
		ShipBuild.store(cfg)
		msg = "«%s» è nella galleria online: tutti possono prenderla." % c["name"]
		_load_gallery()
		return
	else:
		msg = "Non riesco a pubblicare: %s" % r.get("error", "")
	if is_inside_tree():
		_rebuild()

func _load_gallery() -> void:
	_gal_state = "loading"
	_gal_msg = ""
	if is_inside_tree():
		_rebuild()
	var r: Dictionary = await ShipBuild.gallery(main._net())
	_gal = r.get("list", [])
	_gal_state = "ok" if r.get("ok", false) else "error"
	if not r.get("ok", false):
		_gal_msg = "Galleria non raggiungibile: %s" % r.get("error", "")
	if is_inside_tree():
		_rebuild()

var _gal_msg := ""
## La galleria online, nella stessa pagina: le navette pubblicate dai giocatori.
func _gallery_box() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var hr := HBoxContainer.new()
	var hl := UIKit.heading("Galleria (%d)" % _gal.size())
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hr.add_child(hl)
	var br := _small_btn("Aggiorna", false)
	br.custom_minimum_size = Vector2(96, 34)
	br.size_flags_horizontal = 0
	br.pressed.connect(_load_gallery)
	hr.add_child(br)
	v.add_child(hr)
	var note := ""
	if _gal_state == "loading" or _gal_state == "":
		note = "Carico la galleria…"
	elif _gal_state == "error":
		note = _gal_msg
	elif _gal.is_empty():
		note = "La galleria è ancora vuota: pubblica la prima navetta!"
	if note != "":
		var nlb := UIKit.label(note, 15, UIKit.MUTED)
		nlb.custom_minimum_size = Vector2(160, 0)
		v.add_child(nlb)
	_pg_gal = clampi(_pg_gal, 0, maxi(0, (_gal.size() - 1) / PER_PAGE))
	for e in _gal.slice(_pg_gal * PER_PAGE, _pg_gal * PER_PAGE + PER_PAGE):
		var c: Dictionary = e["cfg"]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit.box(Color(UIKit.SOFT, 0.85), 10, SledGame.COLORS[max(0, int(c.get("model", 0)))], 2, 6))
		var r: BoxContainer = VBoxContainer.new() if land else HBoxContainer.new()
		r.add_theme_constant_override("separation", 4 if land else 6)
		p.add_child(r)
		var gb := HBoxContainer.new()
		gb.add_theme_constant_override("separation", 6)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 0)
		var nl := UIKit.label(str(e["name"]), 16, UIKit.INK)
		nl.add_theme_font_override("font", UIKit.font(UIKit.F_BOLD))
		nl.autowrap_mode = TextServer.AUTOWRAP_OFF
		nl.clip_text = true
		nl.custom_minimum_size = Vector2(60, 0)
		info.add_child(nl)
		var by := str(e.get("author", ""))
		var sl := UIKit.label(("di %s · " % by if by != "" else "") + "%d gadget" % (c.get("g", []) as Array).size(), 13, UIKit.MUTED)
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sl.clip_text = true
		sl.custom_minimum_size = Vector2(60, 0)
		info.add_child(sl)
		r.add_child(info)
		r.add_child(gb)
		var ee: Dictionary = e
		var bv := _small_btn("Prova", false)
		bv.tooltip_text = "La mostra nell'anteprima senza salvarla"
		bv.custom_minimum_size = Vector2(66, 34)
		bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL if land else 0
		bv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bv.pressed.connect(func():
			var cc: Dictionary = (ee["cfg"] as Dictionary).duplicate(true)
			cc["name"] = str(ee["name"])
			cc.erase("id")
			cfg = ShipBuild.sanitize(cc)
			if int(cfg.get("model", -1)) < 0:
				cfg["model"] = 0
			msg = "«%s» dalla galleria: premi «Salva» per tenerla." % cc["name"]
			_rebuild())
		gb.add_child(bv)
		if e.get("mine", false):
			var bd := _small_btn("Cancella", false)
			bd.tooltip_text = "La toglie dalla galleria online (resta tra le tue navette)"
			bd.custom_minimum_size = Vector2(84, 34)
			bd.size_flags_horizontal = Control.SIZE_EXPAND_FILL if land else 0
			bd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bd.pressed.connect(func():
				if await ShipBuild.unpublish(main._net(), str(ee["id"])):
					msg = "«%s» cancellata dalla galleria." % str(ee["name"])
					_load_gallery()
				else:
					msg = "Non riesco a cancellarla dalla galleria."
					_rebuild())
			gb.add_child(bd)
		v.add_child(p)
	_pager(v, _gal.size(), _pg_gal, func(d: int):
		_pg_gal += d
		_rebuild())
	return v
