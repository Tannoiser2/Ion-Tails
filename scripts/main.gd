extends Node
## Scena principale: menu, flusso dei turni, interfaccia.

const COURSE_DIR := "res://data/courses/"

var course: Course
var game: SledGame
var board: BoardView3D
var hud: CanvasLayer
var top_round: Label
var paths_btn: Button
var status_box: VBoxContainer
var chips: HBoxContainer
var log_lbl: RichTextLabel
var bottom_box: VBoxContainer
var modal_layer: CanvasLayer
var modal_root: Control
var top_panel: Control
var bottom_panel: Control
var layout_mode := ""
## Telefono in verticale: due schede, «nave» (navetta, carte, gadget) e «pista».
var tab_row: HBoxContainer
var tab_btns := {}
var port_tab := "pista"
var _tab_phase := ""
var portrait_box: VBoxContainer
var portrait_spacer: Control
var land_box: HBoxContainer
var side_panel: PanelContainer
var side_inner: VBoxContainer
var land_left: VBoxContainer
var land_top_holder: MarginContainer

var phase := "menu"
## Dynamic Dice Engine: non nullo = gara di prova col motore a dadi (solo su questo dispositivo).
var dde: DiceRace = null
var dde_console: DiceConsole = null
var _dde_cfgs := {}     # posto -> navetta DDE della gara che sta per partire
var _dde_last := {}     # navetta della persona nell'ultima gara DDE (per «Altra gara coi dadi»)
var cur = null          # SledGame.Player
var pending: Array = []
var sel := -1
var outs: Array = []
var slot_order: Array = []
var si := 0
var busy := false

var setup_on := [true, true, true, true, false]   # colori in gara (il "no" del menu)
var _preview_sig := ""
var show_paths := false        # anteprima dei percorsi mentre si scelgono le carte
var setup_ai := [false, true, true, true, true]
var setup_ship := [{}, {}, {}, {}, {}]   # navetta di ogni colore ({} = di serie)
## Variante personale: programmazione e movimento simultanei (solo partite su questo dispositivo).
var sim_variant := false
signal sim_step
var sim_progs := {}
var sim_racers: Array = []     # online simultaneo: navette che programmano in questo giro (in ordine)
var sim_base := 0              # online simultaneo: numero della prima mossa del giro
var _posting_prog := false
var _phone_ship := {}           # navetta scelta dal telefono che entra nella stanza
var _join_want := -1           # colore scelto dal telefono che entra nella stanza
var course_files: Array = []
var course_idx := 0

## Partita online in corso: {role: "host"/"guest", code, seat, n (prossima mossa), names, away, backlog}.
## Vuoto se si gioca sul dispositivo.
var online := {}
var net: Net
## Cambia a ogni nuova partita: i cicli d'attesa di una partita vecchia si fermano da soli.
var race_id := 0
var disc_buf: Array = []
var _on_name: LineEdit
var _on_code: LineEdit
var _on_lbl: Label

static var _window_set := false

func _ready() -> void:
	randomize()
	# sul computer, alla prima apertura la finestra occupa lo schermo
	if not _window_set and not OS.has_feature("mobile") and not OS.has_feature("editor_hint"):
		_window_set = true
		if DisplayServer.get_name() != "headless" and get_window().mode == Window.MODE_WINDOWED:
			get_window().mode = Window.MODE_MAXIMIZED
	_apply_ui_scale()
	UIKit.setup_fonts()
	get_tree().root.theme = UIKit.make_theme()
	board = BoardView3D.new()
	add_child(board)
	board.tapped.connect(_on_board_tap)
	_build_hud()
	_scan_courses()
	show_menu()
	_library_autosync()
	# telefono aperto dal QR dello schermo condiviso: indirizzo con ?r=CODICE
	var rc := OS.get_environment("ST_JOIN")
	if OS.has_feature("web"):
		var v = JavaScriptBridge.eval("new URLSearchParams(location.search).get('r') || ''")
		if v != null:
			rc = str(v)
	rc = rc.strip_edges().to_upper()
	if rc.length() == 4:
		_phone_join(rc)

# ======================= HUD =======================
func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 1
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)
	_build_cockpit_overlay(root)
	_build_replay_bar(root)
	# due disposizioni: verticale (pannelli sopra e sotto) e orizzontale (pannello a destra)
	portrait_box = VBoxContainer.new()
	portrait_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_box.add_theme_constant_override("separation", 0)
	root.add_child(portrait_box)
	land_box = HBoxContainer.new()
	land_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	land_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	land_box.add_theme_constant_override("separation", 0)
	root.add_child(land_box)
	# zona della pista: in alto a sinistra galleggia la barra con classifica e messaggi
	land_left = VBoxContainer.new()
	land_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	land_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	land_box.add_child(land_left)
	land_top_holder = MarginContainer.new()
	land_top_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right"]:
		land_top_holder.add_theme_constant_override("margin_" + side, 10)
	land_left.add_child(land_top_holder)
	var lsp := Control.new()
	lsp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lsp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	land_left.add_child(lsp)
	side_panel = UIKit.panel(Color(UIKit.PANEL, 0.96), 0)
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	land_box.add_child(side_panel)
	side_inner = VBoxContainer.new()
	side_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_inner.add_theme_constant_override("separation", 4)
	side_panel.add_child(side_inner)
	var vb := portrait_box
	# barra in alto
	var top := UIKit.panel(Color(1, 1, 1, 0.94), 0)
	top_panel = top
	vb.add_child(top)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	top.add_child(tv)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	tv.add_child(row)
	top_round = UIKit.label("", 15, UIKit.INK)
	top_round.autowrap_mode = TextServer.AUTOWRAP_OFF
	top_round.clip_text = true
	top_round.custom_minimum_size = Vector2(80, 0)
	top_round.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_round.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# schede del telefono in verticale: la navetta con le carte, oppure la pista
	tab_row = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	tv.add_child(tab_row)
	for tb in [["nave", "Navetta e carte"], ["pista", "Pista"]]:
		var b := UIKit.button(tb[1])
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		var key: String = tb[0]
		b.pressed.connect(func():
			port_tab = key
			_apply_tab())
		tab_row.add_child(b)
		tab_btns[key] = b
	var bv := UIKit.button("Segui")
	bv.custom_minimum_size = Vector2(0, 32)
	bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bv.add_theme_font_size_override("font_size", 15)
	bv.toggle_mode = true
	bv.button_pressed = true
	bv.toggled.connect(func(on):
		board.set_follow(on)
		if on and phase == "replay":
			var pts := []
			for p in game.players:
				if not p.wrecked and p.cell >= 0:
					pts.append(course.cells[p.cell]["pos"])
			board.frame(pts)
		elif on and cur != null and cur.cell >= 0:
			board.focus_cell(cur.cell))
	board.follow_changed.connect(func(on): bv.set_pressed_no_signal(on))
	row.add_child(bv)
	var bk := UIKit.button("Cockpit")
	bk.custom_minimum_size = Vector2(0, 32)
	bk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bk.add_theme_font_size_override("font_size", 15)
	bk.toggle_mode = true
	bk.pressed.connect(_cockpit_cycle)
	_cockpit_btns.append(bk)
	row.add_child(bk)
	var bh := UIKit.button("Regole")
	bh.custom_minimum_size = Vector2(0, 32)
	bh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_theme_font_size_override("font_size", 15)
	bh.pressed.connect(show_help.bind(false))
	row.add_child(bh)
	paths_btn = Button.new()
	paths_btn.text = "Percorsi"
	paths_btn.toggle_mode = true
	paths_btn.custom_minimum_size = Vector2(0, 32)
	paths_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paths_btn.add_theme_font_size_override("font_size", 15)
	paths_btn.add_theme_font_override("font", UIKit.font(UIKit.F_BOLD))
	paths_btn.tooltip_text = "Mostra sulla pista tutti i percorsi possibili con le carte messe sulla plancia"
	paths_btn.toggled.connect(func(on):
		show_paths = on
		_refresh())
	row.add_child(paths_btn)
	var bm := UIKit.button("Menu")
	bm.custom_minimum_size = Vector2(0, 32)
	bm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bm.add_theme_font_size_override("font_size", 15)
	bm.pressed.connect(show_menu)
	row.add_child(bm)
	status_box = VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 4)
	tv.add_child(status_box)
	chips = HBoxContainer.new()
	log_lbl = UIKit.rich(16)
	# spazio libero per la pista
	portrait_spacer = Control.new()
	portrait_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(portrait_spacer)
	# pannello in basso
	var bottom := UIKit.panel(UIKit.PANEL, 26)
	bottom_panel = bottom
	vb.add_child(bottom)
	bottom_box = VBoxContainer.new()
	bottom_box.add_theme_constant_override("separation", 10)
	bottom.add_child(bottom_box)
	# finestre modali
	modal_layer = CanvasLayer.new()
	modal_layer.layer = 5
	add_child(modal_layer)
	get_viewport().size_changed.connect(_apply_layout)
	get_viewport().size_changed.connect(func(): if _modal_panel: _fit_modal.call_deferred())
	_apply_layout()

## Telefono: interfaccia grande; tablet e computer: più compatta, così resta spazio per la pista.
func _apply_ui_scale() -> void:
	var win := get_window()
	var short_px: float = min(win.size.x, win.size.y)
	# sul computer l'interfaccia tiene la stessa grandezza fisica: su uno schermo grande
	# resta più spazio per la pista (sui Retina i pixel vanno divisi per il fattore di scala)
	var dens: float = max(1.0, DisplayServer.screen_get_scale(win.current_screen))
	var sdpi: float = DisplayServer.screen_get_dpi(win.current_screen)
	if sdpi > 150.0:
		dens = max(dens, sdpi / 110.0)
	var base := int(clamp(short_px / dens, 720.0, 900.0))
	if OS.has_feature("mobile"):
		var scr := DisplayServer.screen_get_size()
		var dpi: float = max(DisplayServer.screen_get_dpi(), 1)
		var short_in: float = min(scr.x, scr.y) / dpi
		base = 860 if short_in > 4.5 else 720
	if win.content_scale_size != Vector2i(base, base):
		win.content_scale_size = Vector2i(base, base)

func _toggle_fullscreen() -> void:
	var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if full:
		# sul Mac l'uscita dallo schermo intero è un'animazione: prima finestra, poi ingrandita
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		await get_tree().create_timer(0.8).timeout
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	# ridisegna il menu con l'etichetta giusta dopo il cambio
	if modal_root:
		await get_tree().create_timer(0.3).timeout
		show_menu()

func _is_landscape() -> bool:
	var sz := get_viewport().get_visible_rect().size
	return sz.x > sz.y * 1.1

## Sposta i pannelli fra la disposizione verticale e quella orizzontale.
func _apply_layout() -> void:
	_apply_ui_scale()
	var land := _is_landscape()
	var want := "land" if land else "port"
	var sz := get_viewport().get_visible_rect().size
	_side_width()
	if want == layout_mode:
		return
	layout_mode = want
	for p in [top_panel, bottom_panel]:
		if p.get_parent():
			p.get_parent().remove_child(p)
	if land:
		side_inner.add_child(top_panel)
		side_inner.add_child(bottom_panel)
		bottom_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		bottom_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		(top_panel as PanelContainer).add_theme_stylebox_override("panel", UIKit.box(Color(1, 1, 1, 0), 0, Color(0, 0, 0, 0), 0, 6))
		top_panel.size_flags_horizontal = Control.SIZE_FILL
		top_panel.custom_minimum_size = Vector2.ZERO
		(bottom_panel as PanelContainer).add_theme_stylebox_override("panel", UIKit.box(Color(1, 1, 1, 0), 0, Color(0, 0, 0, 0), 0, 6))
		portrait_box.visible = false
		land_box.visible = true
		tab_row.visible = false
	else:
		top_panel.size_flags_horizontal = Control.SIZE_FILL
		top_panel.custom_minimum_size = Vector2.ZERO
		portrait_box.add_child(top_panel)
		portrait_box.move_child(top_panel, 0)
		portrait_box.add_child(bottom_panel)
		bottom_panel.size_flags_vertical = Control.SIZE_FILL
		bottom_box.size_flags_vertical = Control.SIZE_FILL
		(top_panel as PanelContainer).add_theme_stylebox_override("panel", UIKit.box(Color(UIKit.PANEL, 0.95), 0, Color(0, 0, 0, 0), 0, 18))
		(bottom_panel as PanelContainer).add_theme_stylebox_override("panel", UIKit.box(Color(UIKit.PANEL, 0.98), 26, Color(0, 0, 0, 0), 0, 18))
		land_box.visible = false
		portrait_box.visible = true
		tab_row.visible = true
	_apply_tab()
	if phase == "replay":
		land_box.visible = false
		portrait_box.visible = false
	if modal_root and (phase == "menu" or game == null) and menu_page != "dicelab":   # il Dice Lab si ridispone da solo
		var pg := menu_page
		_close_modal()
		_reshow.call_deferred(pg)

const COVER := "res://assets/ui/cover.webp"

func _modal(content: Control, max_w := 700.0, cover := false) -> void:
	_close_modal()
	modal_root = Control.new()
	modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(modal_root)
	if cover and ResourceLoader.exists(COVER):
		var tr := TextureRect.new()
		tr.texture = load(COVER)
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		modal_root.add_child(tr)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.07, 0.35 if cover else 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_root.add_child(dim)
	# nevicata dietro la finestra
	var vsz := get_viewport().get_visible_rect().size
	modal_root.add_child(SnowFx.snowfall(vsz, 160 if cover else 90))
	var p := UIKit.frost_panel(26)
	(p.get_theme_stylebox("panel") as StyleBoxFlat).content_margin_top = 30
	modal_root.add_child(p)
	_modal_cap = SnowFx.SnowCap.new()
	modal_root.add_child(_modal_cap)
	p.add_child(content)
	p.modulate.a = 0.0      # compare solo quando è già della misura giusta
	_modal_panel = p
	_modal_w = max_w
	_fit_modal()

var _modal_panel: Control = null
var _modal_cap: Control = null
var _modal_w := 700.0
var _fit_gen := 0

## La finestra deve stare tutta nello schermo: se il contenuto è più alto, prima la si allarga
## (il testo va a capo meno), poi la si rimpicciolisce in proporzione. Niente scorrimento.
func _fit_modal() -> void:
	if _modal_panel == null:
		return
	_fit_gen += 1
	var gen := _fit_gen
	var p := _modal_panel
	var sc := 1.0
	for it in 4:
		if not is_instance_valid(p) or p != _modal_panel or gen != _fit_gen:
			return
		var vs := get_viewport().get_visible_rect().size
		var avail := vs - Vector2(28, 28)
		var w: float = min(_modal_w, avail.x)
		if sc < 1.0:
			w = min(_modal_w * 1.35, avail.x / sc)
		p.size = Vector2(w, 0)
		await get_tree().process_frame
		if not is_instance_valid(p) or p != _modal_panel or gen != _fit_gen:
			return
		var h: float = p.get_combined_minimum_size().y
		p.size = Vector2(w, h)
		var s2: float = clamp(min(avail.y / h, avail.x / w), 0.4, 1.0)
		p.scale = Vector2(s2, s2)
		p.position = ((vs - Vector2(w, h) * s2) * 0.5).floor()
		p.modulate.a = 1.0
		if is_instance_valid(_modal_cap):
			# il cumulo di neve segue il bordo superiore della finestra
			_modal_cap.w = w
			_modal_cap.scale = Vector2(s2, s2)
			_modal_cap.position = p.position + Vector2(0, 3) * s2
			_modal_cap.queue_redraw()
		if abs(s2 - sc) < 0.01:
			break
		sc = s2

func _close_modal() -> void:
	menu_page = ""
	_modal_panel = null
	if modal_root:
		modal_root.queue_free()
		modal_root = null

# ======================= MENU =======================
## Piste di prova: restano nei file (per i test) ma non nella lista del menu.
const HIDDEN_COURSES := ["salto.json", "prova.json", "fanmade.json"]

func _scan_courses() -> void:
	course_files.clear()
	var da := DirAccess.open(COURSE_DIR)
	if da:
		for f in da.get_files():
			if f.ends_with(".json") and not f in HIDDEN_COURSES:
				course_files.append(COURSE_DIR + f)
	course_files.sort()
	var ud := DirAccess.open(CourseEditor.USER_DIR)
	if ud:
		var mine := []
		for f in ud.get_files():
			if f.ends_with(".json"):
				mine.append(CourseEditor.USER_DIR + f)
		mine.sort()
		course_files.append_array(mine)
	var nut := course_files.find(COURSE_DIR + "nutcracker.json")
	course_idx = 0
	var c := Course.new()
	if nut >= 0 and c.load_file(course_files[nut]):
		course_idx = nut

var rnd_diff := 1
var rnd_len := 1
var rnd_fan := false
var _last_listed := 0
var rnd_def := {}
var _menu_random_box: VBoxContainer
var _menu_preview: CoursePreview
var _menu_count: HBoxContainer
var _menu_rows: VBoxContainer
var _menu_info: Label
var _menu_start: Button

var menu_tab := ""             # "list", "editor" o "random"
var _menu_tab_box: VBoxContainer
var _menu_tabs: HBoxContainer
var _menu_sim_row: VBoxContainer
var _menu_sim_lbl: Label
var _menu_thumbs: Array = []
var tour_mode := false         # «Gran Tour» scelto nella lista
var tour_sel: Array = []       # piste del Gran Tour (percorsi dei file)
var _tour_sel_init := false
var tour := {}                 # Gran Tour in corso: files, i, flags, tot, races, names
var _menu_tour_box: ScrollContainer
var _del_armed := ""
var MENU_TAB_H := 270.0        # altezza fissa delle schede: la finestra non cambia misura

## Numero di navette in gara (i colori non su «no»).
var setup_n: int:
	get:
		return setup_on.count(true)
	set(v):
		for i in setup_on.size():
			setup_on[i] = i < v

## Un valore per colore: -1 non in gara, 0 persona, 1 CPU.
func _seat_flags() -> Array:
	var out := []
	for i in setup_on.size():
		out.append(-1 if not setup_on[i] else (1 if setup_ai[i] else 0))
	return out

## ======================= PAGINE DEL MENU =======================
## Pagina aperta: "home", "race", "editor", "rules", "workshop", "join", "lobby" (vuota fuori dal menu).
var menu_page := ""
var _help_from_menu := false
var setup_net := ["", "", "", "", ""]   # chi guida un colore «Persona» da lontano: "online", "phone" o "" (questo schermo)
var _step := "route"           # scheda aperta nella disposizione stretta: route, ships, game
var _race_cards: Dictionary = {}
var _race_step_btns: Dictionary = {}
var _race_start_btn: Button
var _menu_start_top: Button

## Tipo di pilota del colore i: no, cpu (Bot), human (Umano su questo schermo), online, phone.
func _seat_kind(i: int) -> String:
	if not setup_on[i]:
		return "no"
	if setup_ai[i]:
		return "cpu"
	return String(setup_net[i]) if String(setup_net[i]) != "" else "human"

func _remote_seats() -> Array:
	var out := []
	for i in setup_on.size():
		if _seat_kind(i) in ["online", "phone"]:
			out.append(i)
	return out

## Pagina a piena pagina: sfondo con l'immagine, velo scuro e contenuto con i margini.
func _page(content: Control, page: String, dim := 0.82) -> void:
	_close_modal()
	menu_page = page
	modal_root = Control.new()
	modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(modal_root)
	if ResourceLoader.exists(COVER):
		var tr := TextureRect.new()
		tr.texture = load(COVER)
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		modal_root.add_child(tr)
	var d := ColorRect.new()
	d.color = Color(0.02, 0.03, 0.07, dim)
	d.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_root.add_child(d)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	var narrow := get_viewport().get_visible_rect().size.x < 900
	for s in ["left", "right"]:
		m.add_theme_constant_override("margin_" + s, 14 if narrow else 26)
	m.add_theme_constant_override("margin_top", 14 if narrow else 18)
	m.add_theme_constant_override("margin_bottom", 14 if narrow else 18)
	m.add_child(content)
	modal_root.add_child(m)

## Schermo largo abbastanza per le colonne affiancate.
func _wide() -> bool:
	var vs := get_viewport().get_visible_rect().size
	return vs.x >= 1100 and vs.x > vs.y * 1.2

func _card(min_w := 0.0) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UIKit.box(Color(UIKit.PANEL, 0.90), 18, Color(UIKit.LINE, 0.9), 2, 14))
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.custom_minimum_size = Vector2(min_w, 0)
	return pc

## Barra in alto di ogni pagina: «Indietro», titolo e, a destra, eventuali altri tasti.
func _page_header(title: String, back: Callable, back_text := "Indietro") -> HBoxContainer:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	var bb := UIKit.button(back_text)
	bb.custom_minimum_size = Vector2(150, 52)
	bb.size_flags_horizontal = 0
	bb.pressed.connect(back)
	head.add_child(bb)
	var tt := UIKit.title(title, 44)
	tt.autowrap_mode = TextServer.AUTOWRAP_OFF
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tt)
	return head

## Pagina iniziale: Gara, Editor, Officina, Regole.
func show_menu() -> void:
	var hm := HomeMenu.new()
	hm.can_resume = game != null and not game.over and phase != "menu"
	hm.can_fullscreen = not OS.has_feature("mobile")
	hm.fullscreen_text = "Finestra" if get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN] else "Schermo intero"
	if OS.has_feature("web"):
		hm.tv_text = "Schermo: %d%%" % _tv_fit()
	hm.chosen.connect(_home_chosen)
	_close_modal()
	menu_page = "home"
	modal_root = Control.new()
	modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(modal_root)
	modal_root.add_child(hm)

## Quanta parte dello schermo usa il gioco nel browser (100 = tutto).
func _tv_fit() -> int:
	if not OS.has_feature("web"):
		return 100
	var v = JavaScriptBridge.eval("window.ionFitGet ? window.ionFitGet() : 100")
	var n := int(v) if v != null else 100
	var best := 100
	for x in [100, 90, 80, 70, 60]:
		if absi(x - n) < absi(best - n):
			best = x
	return best

func _home_chosen(id: String) -> void:
	match id:
		"race": show_race_setup()
		"editor": show_editor_hub()
		"workshop": show_workshop()
		"rules": show_help(false)
		"dicelab": show_dicelab()
		"resume": _close_modal()
		"fullscreen": _toggle_fullscreen()
		"tvfit":
			# televisori che tagliano i bordi: a ogni tocco l'immagine si rimpicciolisce di un passo
			var steps := [100, 90, 80, 70, 60]
			var i := steps.find(_tv_fit())
			JavaScriptBridge.eval("window.ionFit && window.ionFit(%d)" % steps[(i + 1) % steps.size()])
			show_menu()

## Dice Lab: banco di prova del motore a dadi (Dynamic Dice Engine), a tutto schermo.
func show_dicelab() -> void:
	_close_modal()
	menu_page = "dicelab"
	modal_root = Control.new()
	modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(modal_root)
	var lab := DiceLab.new()
	lab.closed.connect(show_menu)
	lab.race_requested.connect(start_dde_race)
	modal_root.add_child(lab)

## Rimette la pagina del menu che era aperta (dopo un cambio di disposizione o di schermo intero).
func _reshow(page: String) -> void:
	match page:
		"race": show_race_setup()
		"editor": show_editor_hub()
		"rules": show_help(false)
		"workshop": show_workshop()
		_: show_menu()

## Pagina «Gara»: percorso, navette e piloti, opzioni della partita. Sugli schermi larghi tre colonne,
## sugli altri tre schede (Percorso, Navette, Partita) con i tasti sempre in basso.
func show_race_setup() -> void:
	var vs := get_viewport().get_visible_rect().size
	var wide := _wide()
	var low := vs.y < 780
	if menu_tab == "" or menu_tab == "editor":
		menu_tab = "random" if _is_random() else "list"
	_del_armed = ""
	_menu_thumbs = []
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	var rhead := _page_header("Gara", show_menu)
	# il tasto per partire sta anche in alto: si vede pure sugli schermi che tagliano i bordi
	var top_start := UIKit.cta("Inizia la gara")
	top_start.custom_minimum_size = Vector2(230, 52)
	top_start.size_flags_horizontal = 0
	top_start.pressed.connect(func():
		if _menu_start != null and not _menu_start.disabled:
			_menu_start_pressed())
	(rhead.get_child(1) as Control).size_flags_horizontal = 0
	rhead.add_child(top_start)
	_menu_start_top = top_start
	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhead.add_child(hsp)
	root.add_child(rhead)
	# ---- colonna A: percorso
	var ca := _card()
	var va := VBoxContainer.new()
	va.add_theme_constant_override("separation", 8)
	ca.add_child(va)
	va.add_child(UIKit.heading("Percorso"))
	_menu_tabs = HBoxContainer.new()
	_menu_tabs.add_theme_constant_override("separation", 8)
	va.add_child(_menu_tabs)
	_menu_tab_box = VBoxContainer.new()
	_menu_tab_box.add_theme_constant_override("separation", 8)
	_menu_tab_box.custom_minimum_size = Vector2(0, 120)
	_menu_tab_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_tab_box.size_flags_stretch_ratio = 1.4
	va.add_child(_menu_tab_box)
	_menu_random_box = VBoxContainer.new()
	_menu_random_box.add_theme_constant_override("separation", 8)
	_menu_info = UIKit.label("", 17, UIKit.MUTED)
	_menu_info.custom_minimum_size = Vector2(0, 50)
	_menu_info.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	va.add_child(_menu_info)
	_menu_preview = CoursePreview.new()
	_menu_preview.custom_minimum_size = Vector2(0, 110 if low else 140)
	_menu_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	va.add_child(_menu_preview)
	_menu_tour_box = ScrollContainer.new()
	_menu_tour_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu_tour_box.custom_minimum_size = _menu_preview.custom_minimum_size
	_menu_tour_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_tour_box.visible = false
	va.add_child(_menu_tour_box)
	# ---- colonna B: navette e piloti
	var cb := _card()
	var sb := ScrollContainer.new()
	sb.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cb.add_child(sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb.add_child(vb)
	_menu_count = HBoxContainer.new()
	_menu_count.add_theme_constant_override("separation", 8)
	vb.add_child(_menu_count)
	_menu_rows = VBoxContainer.new()
	_menu_rows.add_theme_constant_override("separation", 6)
	vb.add_child(_menu_rows)
	vb.add_child(UIKit.label("Umano: gioca su questo schermo. Bot: lo guida il computer. Online: un amico entra con il codice della stanza. Telefono: si gioca dal telefono, inquadrando il QR.", 15, UIKit.MUTED))
	# ---- colonna C: partita
	var cc := _card()
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cc.add_child(sc)
	var vc := VBoxContainer.new()
	vc.add_theme_constant_override("separation", 10)
	vc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(vc)
	vc.add_child(UIKit.heading("Il tuo nome"))
	var ses := _net().load_session()
	_on_name = _line_edit("il tuo nome", 20)
	_on_name.text = str(ses.get("name", ""))
	vc.add_child(_on_name)
	vc.add_child(UIKit.label("Serve quando crei una stanza online e giochi anche tu.", 15, UIKit.MUTED))
	_menu_sim_row = VBoxContainer.new()
	_menu_sim_row.add_theme_constant_override("separation", 6)
	vc.add_child(_menu_sim_row)
	_menu_sim_lbl = UIKit.label("", 15, UIKit.MUTED)
	_menu_sim_lbl.custom_minimum_size = Vector2(0, 90)
	_menu_sim_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	vc.add_child(_menu_sim_lbl)
	_menu_timer_row = VBoxContainer.new()
	_menu_timer_row.add_theme_constant_override("separation", 6)
	vc.add_child(_menu_timer_row)
	_menu_build_timer()
	vc.add_child(UIKit.heading("Stanza online"))
	vc.add_child(UIKit.label("Se metti qualche navetta su «Online» o «Telefono», il tasto in basso crea una stanza: compaiono un codice di 4 lettere e un QR. Chi entra sceglie la propria navetta; i posti che restano liberi li guida il computer.", 15, UIKit.MUTED))
	# ---- barra in basso
	_on_lbl = UIKit.label("", 17, UIKit.HEAD)
	_on_lbl.custom_minimum_size = Vector2(0, 26)
	_on_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 10)
	var bj := UIKit.button("Entra in una stanza")
	bj.custom_minimum_size = Vector2(0, 54)
	bj.size_flags_horizontal = 0
	bj.pressed.connect(show_join_room)
	acts.add_child(bj)
	if game != null and not game.over and phase != "menu":
		var back := UIKit.button("Torna alla gara")
		back.custom_minimum_size = Vector2(0, 54)
		back.size_flags_horizontal = 0
		back.pressed.connect(_close_modal)
		acts.add_child(back)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acts.add_child(sp)
	_menu_start = UIKit.cta("Inizia la gara")
	_menu_start.custom_minimum_size = Vector2(260, 60)
	_menu_start.size_flags_horizontal = 0
	_menu_start.pressed.connect(_menu_start_pressed)
	acts.add_child(_menu_start)
	# ---- disposizione
	_race_cards = {"route": ca, "ships": cb, "game": cc}
	var body: Control
	if wide:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		h.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ca.size_flags_stretch_ratio = 1.0
		cb.size_flags_stretch_ratio = 1.35
		cc.size_flags_stretch_ratio = 0.8
		h.add_child(ca)
		h.add_child(cb)
		h.add_child(cc)
		body = h
	else:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		v.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 8)
		_race_step_btns = {}
		for s in [["route", "1  Percorso"], ["ships", "2  Navette"], ["game", "3  Partita"]]:
			var tb := UIKit.button(s[1])
			tb.custom_minimum_size = Vector2(0, 50)
			tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var key: String = s[0]
			tb.pressed.connect(func(): _race_step(key))
			tabs.add_child(tb)
			_race_step_btns[key] = tb
		v.add_child(tabs)
		for k in _race_cards:
			v.add_child(_race_cards[k])
		body = v
	root.add_child(body)
	root.add_child(_on_lbl)
	root.add_child(acts)
	_menu_build_tabs()
	_menu_build_tab()
	_menu_build_sim()
	_menu_rebuild_players()
	_menu_refresh_info()
	if not wide:
		_race_step(_step)
	_page(root, "race")

func _race_step(s: String) -> void:
	_step = s
	for k in _race_cards:
		(_race_cards[k] as Control).visible = k == s
	for k in _race_step_btns:
		var b: Button = _race_step_btns[k]
		if k == s:
			UIKit.style_button(b, Color(UIKit.ACCENT, 0.35), UIKit.INK, UIKit.ACCENT, 3, 12)
		else:
			UIKit.style_button(b, UIKit.SOFT, UIKit.MUTED, UIKit.LINE, 1, 12)

## Pagina «Editor»: crea e modifica i percorsi, mappa le tessere, libreria online.
func show_editor_hub() -> void:
	var wide := _wide()
	_del_armed = ""
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	root.add_child(_page_header("Editor", show_menu))
	var body: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var ca := _card()
	var va := VBoxContainer.new()
	va.add_theme_constant_override("separation", 10)
	ca.add_child(va)
	ca.size_flags_vertical = Control.SIZE_EXPAND_FILL if wide else Control.SIZE_SHRINK_BEGIN
	va.add_child(UIKit.heading("Crea"))
	va.add_child(UIKit.label("Disegna un percorso incastrando le tessere del canyon, partendo da una pista vuota o da una già fatta. Si salva sul dispositivo e, con la libreria online, su tutti i tuoi dispositivi.", 17, UIKit.MUTED))
	var bed := UIKit.cta("Crea percorso")
	bed.custom_minimum_size = Vector2(0, 64)
	bed.pressed.connect(func():
		CourseEditor.start_from = ""
		get_tree().change_scene_to_file("res://scenes/course_editor.tscn"))
	va.add_child(bed)
	var bmap := UIKit.button("Mappa le tessere")
	bmap.custom_minimum_size = Vector2(0, 54)
	bmap.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/mapper.tscn"))
	va.add_child(bmap)
	var lw := CourseLibrary.word(_net())
	var blib := UIKit.button("Libreria online: " + ("collegata, sincronizza" if lw != "" else "non collegata"))
	blib.custom_minimum_size = Vector2(0, 54)
	blib.pressed.connect(_library_dialog)
	va.add_child(blib)
	body.add_child(ca)
	var cb := _card()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	cb.add_child(vb)
	vb.add_child(UIKit.heading("Le tue piste"))
	var l := _list_scroll(260.0)
	var lv: VBoxContainer = l[1]
	var n := 0
	for i in course_files.size():
		var path := String(course_files[i])
		if not path.begins_with("user://"):
			continue
		n += 1
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 6)
		var nl := UIKit.label(_course_name(path), 20)
		nl.autowrap_mode = TextServer.AUTOWRAP_OFF
		nl.clip_text = true
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(nl)
		var be := UIKit.button("Modifica")
		be.custom_minimum_size = Vector2(120, 50)
		be.size_flags_horizontal = 0
		be.pressed.connect(func():
			CourseEditor.start_from = path
			get_tree().change_scene_to_file("res://scenes/course_editor.tscn"))
		r.add_child(be)
		var bd := UIKit.button("Sicuro?" if _del_armed == path else "Elimina")
		bd.custom_minimum_size = Vector2(120, 50)
		bd.size_flags_horizontal = 0
		if _del_armed == path:
			bd.add_theme_color_override("font_color", Color(0.75, 0.12, 0.1))
		bd.pressed.connect(_editor_delete.bind(path))
		r.add_child(bd)
		lv.add_child(r)
	if n == 0:
		lv.add_child(UIKit.label("Non hai ancora creato piste. Premi «Crea percorso».", 18, UIKit.MUTED))
	vb.add_child(l[0])
	body.add_child(cb)
	_page(root, "editor")

## Elimina una pista creata dal giocatore (secondo tocco per confermare).
func _editor_delete(path: String) -> void:
	if _del_armed != path:
		_del_armed = path
		show_editor_hub()
		return
	_del_armed = ""
	var cur_path := String(course_files[course_idx]) if course_idx < course_files.size() else ""
	DirAccess.remove_absolute(path)
	if CourseLibrary.linked(_net()):
		CourseLibrary.remove(net, path.get_file().get_basename())
	_scan_courses()
	var k := course_files.find(cur_path)
	if k >= 0:
		course_idx = k
	show_editor_hub()

## Entrare in una stanza creata da un amico (o dallo schermo condiviso) con il suo codice.
func show_join_room() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	var back := func():
		online = {}
		show_race_setup()
	root.add_child(_page_header("Entra in una stanza", back))
	var cc := CenterContainer.new()
	cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cc)
	var card := _card(560)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cc.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var ses := _net().load_session()
	v.add_child(UIKit.heading("Il tuo nome"))
	_on_name = _line_edit("il tuo nome", 20)
	_on_name.text = str(ses.get("name", ""))
	v.add_child(_on_name)
	v.add_child(UIKit.heading("Codice della stanza"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_on_code = _line_edit("codice", 4)
	_on_code.custom_minimum_size.x = 150
	_on_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_on_code.text_changed.connect(func(t):
		_on_code.text = t.to_upper()
		_on_code.caret_column = t.length())
	row.add_child(_on_code)
	var bj := UIKit.cta("Entra")
	bj.custom_minimum_size = Vector2(160, 56)
	bj.size_flags_horizontal = 0
	bj.pressed.connect(_online_join)
	row.add_child(bj)
	v.add_child(row)
	_on_lbl = UIKit.label("Chi ha creato la stanza ti dà un codice di 4 lettere, oppure ti fa inquadrare il QR col telefono. I posti liberi li guida il computer.", 17, UIKit.MUTED)
	_on_lbl.custom_minimum_size = Vector2(0, 80)
	v.add_child(_on_lbl)
	if str(ses.get("room", "")) != "":
		_on_code.text = str(ses["room"])
		_on_lbl.text = "Eri nella stanza %s: premi «Entra» per rientrare." % ses["room"]
	_page(root, "join")

func _is_random() -> bool:
	return course_idx >= course_files.size()

func _menu_build_tabs() -> void:
	UIKit.clear(_menu_tabs)
	for opt in [["list", "Dalla lista"], ["random", "Pista casuale"]]:
		var mb := UIKit.button(opt[1], menu_tab == opt[0])
		mb.custom_minimum_size = Vector2(0, 50)
		mb.pressed.connect(_menu_set_tab.bind(opt[0]))
		_menu_tabs.add_child(mb)

## Cambio scheda: si rifà solo il contenuto, la finestra resta ferma.
func _menu_set_tab(t: String) -> void:
	if t == "random" and not _is_random():
		_last_listed = course_idx
		course_idx = course_files.size()
	elif t != "random" and _is_random():
		course_idx = clamp(_last_listed, 0, max(course_files.size() - 1, 0))
	menu_tab = t
	_del_armed = ""
	_menu_build_tabs()
	_menu_build_tab()
	_menu_refresh_info()

func _menu_build_sim() -> void:
	UIKit.clear(_menu_sim_row)
	_menu_sim_row.add_child(UIKit.heading("Movimento"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	for opt in [[false, "A turni"], [true, "Simultaneo"]]:
		var vb2 := UIKit.button(opt[1], sim_variant == opt[0])
		vb2.custom_minimum_size = Vector2(100, 48)
		vb2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb2.pressed.connect(func():
			sim_variant = opt[0]
			_menu_build_sim())
		hb.add_child(vb2)
	_menu_sim_row.add_child(hb)
	_menu_sim_lbl.text = ("Variante: tutti programmano la mossa, poi le navette partono insieme. Se due navette non possono evitarsi, passa la più veloce e l'altra si ferma con mezzo danno."
		if sim_variant else "Regolamento: le navette muovono una alla volta, dalla prima all'ultima in classifica.")

## Secondi per la scelta segreta dei gadget a ogni turno (0 = senza limite).
var choice_secs := 30
var _menu_timer_row: VBoxContainer
func _menu_build_timer() -> void:
	UIKit.clear(_menu_timer_row)
	_menu_timer_row.add_child(UIKit.heading("Tempo per i gadget"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	for opt in [[20, "20 s"], [30, "30 s"], [60, "60 s"], [0, "Senza"]]:
		var b := UIKit.button(opt[1], choice_secs == opt[0])
		b.custom_minimum_size = Vector2(62, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			choice_secs = opt[0]
			_menu_build_timer())
		hb.add_child(b)
	_menu_timer_row.add_child(hb)

func _menu_pick_course(i: int) -> void:
	course_idx = i
	tour_mode = false
	_menu_build_tab()
	_menu_refresh_info()

func _course_name(path: String) -> String:
	var c := Course.new()
	var ok := c.load_file(path)
	var nm := c.title if c.title != "" else path.get_file().get_basename()
	return nm + ("" if ok else "  (da completare)")

func _list_scroll(h: float) -> Array:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, h)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(vb)
	return [sc, vb]

## Contenuto della scheda scelta (altezza fissa).
func _menu_build_tab() -> void:
	if _menu_tab_box == null:
		return
	for ch in _menu_tab_box.get_children():
		_menu_tab_box.remove_child(ch)
		if ch != _menu_random_box:
			ch.queue_free()
	if menu_tab == "random":
		_menu_tab_box.add_child(_menu_random_box)
		_menu_build_random()
	elif menu_tab == "list":
		var l := _list_scroll(100.0)
		var sc: ScrollContainer = l[0]
		var vb: VBoxContainer = l[1]
		var mine := false
		var bt := UIKit.button("Gran Tour: più piste, classifica a punti", tour_mode)
		bt.custom_minimum_size = Vector2(0, 46)
		bt.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bt.pressed.connect(func():
			tour_mode = true
			_menu_build_tab()
			_menu_refresh_info())
		vb.add_child(bt)
		vb.add_child(UIKit.label("Ufficiali", 18, UIKit.MUTED))
		for i in course_files.size():
			if String(course_files[i]).begins_with("user://") and not mine:
				mine = true
				vb.add_child(UIKit.label("Create da te", 18, UIKit.MUTED))
			var b := UIKit.button(_course_name(course_files[i]), i == course_idx and not tour_mode)
			b.custom_minimum_size = Vector2(0, 46)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.pressed.connect(_menu_pick_course.bind(i))
			vb.add_child(b)
			if i == course_idx and not tour_mode:
				_scroll_to(sc, b)
		if not mine:
			vb.add_child(UIKit.label("Create da te", 18, UIKit.MUTED))
			vb.add_child(UIKit.label("Nessuna: creane una dalla pagina Editor.", 17, UIKit.MUTED))
		_menu_tab_box.add_child(sc)

## Libreria online delle piste: parola segreta, sincronizzazione.
func _library_dialog() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.add_child(UIKit.title("Libreria online", 44))
	vb.add_child(UIKit.label("Le piste che crei con l'editor si salvano anche online. Scegli una parola segreta: su ogni dispositivo (computer, iPad, telefono) dove la scrivi ritrovi le stesse piste. Chi non la conosce non le vede.", 18, UIKit.MUTED))
	var le := _line_edit("parola segreta", 40)
	le.text = CourseLibrary.word(_net())
	vb.add_child(le)
	var info := UIKit.label("", 18, UIKit.INK)
	vb.add_child(info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var bx := UIKit.button("Chiudi")
	bx.pressed.connect(show_editor_hub)
	row.add_child(bx)
	if CourseLibrary.linked(net):
		var bu := UIKit.button("Scollega")
		bu.pressed.connect(func():
			CourseLibrary.set_word(net, "")
			show_editor_hub())
		row.add_child(bu)
	var bs := UIKit.cta("Collega e sincronizza")
	bs.pressed.connect(func():
		var w := le.text.strip_edges()
		if w.length() < 6:
			info.text = "Usa almeno 6 caratteri (meglio una frase che sai solo tu)."
			return
		CourseLibrary.set_word(net, w)
		info.text = "Sincronizzo…"
		var r := await CourseLibrary.sync(net)
		if not is_instance_valid(info):
			return
		info.text = _library_text(r))
	row.add_child(bs)
	vb.add_child(row)
	_modal(vb, 640, true)

func _library_text(r: Dictionary) -> String:
	if not r.get("ok", false):
		return "Non riesco a raggiungere la libreria: %s" % r.get("error", "")
	return "Libreria sincronizzata: %d scaricate, %d caricate, %d tolte." % [r["down"], r["up"], r["gone"]]

## All'apertura del menu le piste online si allineano in sottofondo.
var _lib_synced := false
func _library_autosync() -> void:
	if _lib_synced or not CourseLibrary.linked(_net()):
		return
	_lib_synced = true
	var r := await CourseLibrary.sync(net)
	if r.get("ok", false) and (int(r["down"]) > 0 or int(r["gone"]) > 0):
		var cur_path := String(course_files[course_idx]) if course_idx < course_files.size() else ""
		_scan_courses()
		var k := course_files.find(cur_path)
		if k >= 0:
			course_idx = k
		if phase == "menu" and _menu_tab_box != null and is_instance_valid(_menu_tab_box) and _menu_tab_box.is_inside_tree():
			_menu_build_tab()
			_menu_refresh_info()

## Porta in vista la pista scelta quando la lista è già impaginata.
func _scroll_to(sc: ScrollContainer, c: Control) -> void:
	for _i in 3:
		await get_tree().process_frame
	if is_instance_valid(sc) and is_instance_valid(c):
		# coordinate locali: la finestra può essere rimpicciolita per stare nello schermo
		var y := c.position.y + c.size.y * 0.5 - sc.size.y * 0.5
		sc.scroll_vertical = int(max(0.0, y))

## Elimina una pista creata dal giocatore (secondo tocco per confermare).
func _menu_delete(path: String) -> void:
	if _del_armed != path:
		_del_armed = path
		_menu_build_tab()
		return
	_del_armed = ""
	var cur_path := String(course_files[course_idx]) if course_idx < course_files.size() else ""
	DirAccess.remove_absolute(path)
	if CourseLibrary.linked(_net()):
		CourseLibrary.remove(net, path.get_file().get_basename())
	_scan_courses()
	var k := course_files.find(cur_path)
	if k >= 0:
		course_idx = k
	_menu_build_tab()
	_menu_refresh_info()

func _menu_build_random() -> void:
	UIKit.clear(_menu_random_box)
	_menu_random_box.visible = _is_random()
	if not _is_random():
		return
	for row in [["Difficoltà", ["bassa", "media", "alta"], rnd_diff, "_menu_set_diff"], ["Lunghezza", ["corta", "media", "lunga"], rnd_len, "_menu_set_len"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var l := UIKit.label(row[0], 20)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.custom_minimum_size = Vector2(120, 0)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)
		for k in 3:
			var b := UIKit.button(row[1][k], k == row[2])
			b.custom_minimum_size = Vector2(0, 52)
			b.pressed.connect(Callable(self, row[3]).bind(k))
			h.add_child(b)
		_menu_random_box.add_child(h)
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 8)
	var fl := UIKit.label("Fanmade", 20)
	fl.autowrap_mode = TextServer.AUTOWRAP_OFF
	fl.custom_minimum_size = Vector2(120, 0)
	fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fr.add_child(fl)
	for opt in [[false, "no"], [true, "sì: pendii, tempeste, vetro…"]]:
		var bf := UIKit.button(opt[1], rnd_fan == opt[0])
		bf.custom_minimum_size = Vector2(0, 52)
		bf.pressed.connect(func():
			rnd_fan = opt[0]
			rnd_def = {}
			_menu_build_random()
			_menu_refresh_info()
			_menu_refit())
		fr.add_child(bf)
	_menu_random_box.add_child(fr)
	var again := UIKit.button("Genera un'altra pista")
	again.pressed.connect(func():
		rnd_def = {}
		_menu_refresh_info())
	_menu_random_box.add_child(again)

## Dopo un cambiamento nel menu la finestra si riadatta allo schermo.
func _menu_refit() -> void:
	if _modal_panel:
		_fit_modal.call_deferred()

func _menu_set_diff(k: int) -> void:
	rnd_diff = k
	rnd_def = {}
	_menu_build_random()
	_menu_refresh_info()

func _menu_set_len(k: int) -> void:
	rnd_len = k
	rnd_def = {}
	_menu_build_random()
	_menu_refresh_info()

func _is_tour() -> bool:
	return menu_tab == "list" and tour_mode

func _menu_refresh_info() -> void:
	var tr := _is_tour()
	_menu_preview.visible = not tr
	_menu_tour_box.visible = tr
	if tr:
		_menu_build_tour()
		var pts := []
		for k in setup_n:
			pts.append("%d° %d" % [k + 1, setup_n - 1 - k])
		_menu_info.text = "Gran Tour: %d %s nell'ordine della lista. Punti a ogni gara: %s." % [tour_sel.size(), "pista" if tour_sel.size() == 1 else "piste", ", ".join(pts)]
		_menu_start.disabled = tour_sel.is_empty()
		return
	if _is_random():
		if rnd_def.is_empty() or int(rnd_def.get("difficulty", -1)) != rnd_diff or int(rnd_def.get("length", -1)) != rnd_len or bool(rnd_def.get("fan", false)) != rnd_fan:
			var gen := CourseGen.new()
			rnd_def = gen.generate(rnd_diff, rnd_len, 0, rnd_fan)
			if rnd_def.is_empty():
				_menu_info.text = gen.last_error
				_menu_start.disabled = true
				_menu_preview.show_message(gen.last_error)
				return
		_menu_start.disabled = false
		var rc := Course.new()
		if rc.build(rnd_def):
			_menu_info.text = rc.composition()
			_menu_preview.show_course(rc)
		return
	var c := Course.new()
	var ok := c.load_file(course_files[course_idx]) if course_files.size() > 0 else false
	_menu_info.text = c.composition() if ok else c.error + (". Usa «Mappa le tessere»." if not c.missing.is_empty() else "")
	_menu_start.disabled = not ok
	if ok:
		_menu_preview.show_course(c)
	else:
		_menu_preview.show_message("Anteprima non disponibile: " + c.error)

## Scelta delle piste del Gran Tour (al posto dell'anteprima).
func _menu_build_tour() -> void:
	var keep := _menu_tour_box.scroll_vertical
	UIKit.clear(_menu_tour_box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_tour_box.add_child(vb)
	var valid := []
	for f in course_files:
		var c := Course.new()
		if c.load_file(f):
			valid.append([f, c.title if c.title != "" else String(f).get_file().get_basename()])
	if not _tour_sel_init:
		_tour_sel_init = true
		for v in valid:
			if not String(v[0]).begins_with("user://"):
				tour_sel.append(v[0])
	var ok_paths := valid.map(func(v): return v[0])
	tour_sel = tour_sel.filter(func(f): return ok_paths.has(f))
	vb.add_child(UIKit.label("Piste del Gran Tour (tocca per includere o togliere)", 17, UIKit.MUTED))
	for v in valid:
		var on: bool = tour_sel.has(v[0])
		var b := UIKit.button(String(v[1]) + ("  (tua)" if String(v[0]).begins_with("user://") else ""), on)
		b.custom_minimum_size = Vector2(0, 44)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func():
			if tour_sel.has(v[0]):
				tour_sel.erase(v[0])
			else:
				tour_sel.append(v[0])
			_menu_refresh_info())
		vb.add_child(b)
	(func(): _menu_tour_box.scroll_vertical = keep).call_deferred()

## Ogni colore: «No» (non corre), «Bot», «Umano» (questo schermo), «Online» o «Telefono». Servono almeno due navette.
func _menu_set_seat(i: int, kind: String) -> void:
	if kind == "no":
		if setup_on[i] and setup_n <= 2:
			_on_text("Servono almeno due navette in gara.")
			return
		setup_on[i] = false
		setup_net[i] = ""
	else:
		setup_on[i] = true
		setup_ai[i] = kind == "cpu"
		setup_net[i] = kind if kind in ["online", "phone"] else ""
	_on_text("")
	_menu_rebuild_players()
	if _is_tour():
		_menu_refresh_info()

func _menu_update_start() -> void:
	if _menu_start != null and is_instance_valid(_menu_start):
		_menu_start.text = "Crea la stanza" if not _remote_seats().is_empty() else "Inizia la gara"
		if _menu_start_top != null and is_instance_valid(_menu_start_top):
			_menu_start_top.text = _menu_start.text

func _menu_rebuild_players() -> void:
	UIKit.clear(_menu_count)
	var hd := UIKit.heading("Navette e piloti")
	hd.autowrap_mode = TextServer.AUTOWRAP_OFF
	hd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_menu_count.add_child(hd)
	var humans := 0
	var bots := 0
	var far := 0
	for i in setup_on.size():
		match _seat_kind(i):
			"human": humans += 1
			"cpu": bots += 1
			"online", "phone": far += 1
	var parts := []
	if humans > 0:
		parts.append("%d su questo schermo" % humans)
	if far > 0:
		parts.append("%d a distanza" % far)
	if bots > 0:
		parts.append("%d bot" % bots)
	var summary := UIKit.label("%d in gara: %s" % [setup_n, ", ".join(parts)], 17, UIKit.MUTED)
	summary.autowrap_mode = TextServer.AUTOWRAP_OFF
	summary.clip_text = true
	summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_menu_count.add_child(summary)
	# le miniature 3D restano le stesse: si staccano prima di rifare le righe
	for t in _menu_thumbs:
		if is_instance_valid(t) and t.get_parent():
			t.get_parent().remove_child(t)
	UIKit.clear(_menu_rows)
	var compact: bool = _wide() and get_viewport().get_visible_rect().size.y < 780
	for i in setup_on.size():
		_menu_rows.add_child(_seat_card(i, compact))
	_menu_update_start()

## Scheda di un colore: la navetta (anteprima 3D e tendina per sceglierla) e chi la guida.
func _seat_card(i: int, compact: bool) -> PanelContainer:
	var kind := _seat_kind(i)
	var on := kind != "no"
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UIKit.box(Color(UIKit.SOFT, 0.95 if on else 0.5), 14, Color(SledGame.COLORS[i], 0.9) if on else Color(UIKit.LINE, 0.6), 2, 8))
	if i >= _menu_thumbs.size() or not is_instance_valid(_menu_thumbs[i]):
		if i >= _menu_thumbs.size():
			_menu_thumbs.resize(i + 1)
		_menu_thumbs[i] = SledThumb.new(SledGame.COLORS[i], 220, 62, _seat_model(i), _seat_cfg(i))
		# un po' dall'alto: si vedono scafo, motori e gadget montati
		(_menu_thumbs[i] as SledThumb).look_from(Vector3(0.05, 0.95, 0.75), Vector3(0.05, 0.08, 0.0))
		(_menu_thumbs[i] as SledThumb).fit_mul = 0.88
	var th: SledThumb = _menu_thumbs[i]
	th.set_active(on)
	th.tooltip_text = SledGame.NAMES[i]
	th.custom_minimum_size = Vector2(130 if compact else 150, 46 if on else 40)
	th.size_flags_horizontal = 0
	var pick: Control
	if kind in ["human", "cpu"]:
		pick = _ship_picker(i)
	else:
		var tx := "non corre" if kind == "no" else "la navetta la sceglie chi entra"
		pick = UIKit.label(tx, 15, UIKit.MUTED)
		pick.autowrap_mode = TextServer.AUTOWRAP_OFF
		(pick as Label).clip_text = true
		pick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ctrl := _seat_ctrl(i, kind)
	if compact:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		h.add_child(th)
		pick.custom_minimum_size.x = 150
		h.add_child(pick)
		ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(ctrl)
		pc.add_child(h)
	else:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		top.add_child(th)
		top.add_child(pick)
		v.add_child(top)
		v.add_child(ctrl)
		pc.add_child(v)
	return pc

## Chi guida il colore i: No, Bot, Umano (questo schermo), Online (amico con il codice), Telefono (QR).
func _seat_ctrl(i: int, kind: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 4)
	var tips := {"no": "Questo colore non corre", "cpu": "Lo guida il computer", "human": "Si gioca su questo schermo",
		"online": "Un amico entra da un altro dispositivo con il codice della stanza", "phone": "Si gioca dal telefono: inquadra il QR della stanza"}
	for opt in [["no", "No", 50], ["cpu", "Bot", 60], ["human", "Umano", 82], ["online", "Online", 82], ["phone", "Telefono", 100]]:
		var b := UIKit.button(opt[1], kind == opt[0])
		b.custom_minimum_size = Vector2(opt[2], 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		b.tooltip_text = tips[opt[0]]
		b.pressed.connect(_menu_set_seat.bind(i, opt[0]))
		r.add_child(b)
	return r

## Configurazione della navetta del colore i (quella di serie se non è stata scelta).
func _seat_cfg(i: int) -> Dictionary:
	var c: Dictionary = setup_ship[i]
	return ShipBuild.sanitize(c) if not c.is_empty() else ShipBuild.standard()

## Modello 3D della navetta scelta per il colore i.
func _seat_model(i: int) -> int:
	var c: Dictionary = setup_ship[i]
	var m := int(c.get("model", -1)) if not c.is_empty() else -1
	return m if m >= 0 else i

## Le navette che si possono scegliere: di serie, modelli pronti, quelle salvate in officina.
func _ship_choices() -> Array:
	var out := []
	for p in ShipBuild.PRESETS:
		out.append(ShipBuild.sanitize(p))
	out.append_array(ShipBuild.load_local())
	return out

## Tendina con la navetta del colore i.
func _ship_picker(i: int) -> Control:
	var row := HBoxContainer.new()
	var ob := OptionButton.new()
	UIKit.style_option(ob)
	ob.add_theme_font_size_override("font_size", 16)
	ob.custom_minimum_size = Vector2(0, 36)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.clip_text = true
	ob.get_popup().add_theme_font_size_override("font_size", 22)
	var ch := _ship_choices()
	var cur_c: Dictionary = setup_ship[i]
	var sel := 0
	for k in ch.size():
		var c: Dictionary = ch[k]
		var label := str(c["name"])
		if k >= ShipBuild.PRESETS.size():
			label += "  (tua)"
		ob.add_item(label, k)
		if not cur_c.is_empty() and ((cur_c.has("id") and str(cur_c["id"]) == str(c.get("id", ""))) or (not cur_c.has("id") and not c.has("id") and str(cur_c.get("name", "")) == str(c["name"]))):
			sel = k
	ob.select(sel)
	ob.item_selected.connect(func(k: int):
		setup_ship[i] = {} if k == 0 else (ch[k] as Dictionary).duplicate(true)
		if i < _menu_thumbs.size() and is_instance_valid(_menu_thumbs[i]):
			_menu_thumbs[i].queue_free()
			_menu_thumbs[i] = null
		_menu_rebuild_players())
	row.add_child(ob)
	return row

## Navette di tutti i colori per la gara (chiave: indice del colore, valore: configurazione).
func _seat_ships() -> Dictionary:
	var out := {}
	for i in setup_ship.size():
		if not (setup_ship[i] as Dictionary).is_empty():
			out[str(i)] = setup_ship[i]
	return out

## La mia navetta per le partite online (quella del primo colore «Persona» del menu).
func _my_ship(seat := -1) -> Dictionary:
	if not _phone_ship.is_empty():
		return _phone_ship
	if seat >= 0 and seat < setup_ship.size() and not (setup_ship[seat] as Dictionary).is_empty():
		return setup_ship[seat]
	for i in setup_on.size():
		if setup_on[i] and not setup_ai[i] and not (setup_ship[i] as Dictionary).is_empty():
			return setup_ship[i]
	return {}

## Officina: costruzione e galleria delle navette.
var _ws_cfg := {}          # navetta in costruzione (resta se la finestra cambia forma)
func show_workshop() -> void:
	var wvs := get_viewport().get_visible_rect().size
	var ws := Workshop.new(self, wvs.x > wvs.y * 1.15, _ws_cfg)
	ws.tree_exiting.connect(func(): _ws_cfg = ws.cfg.duplicate(true))
	ws.closed.connect(func():
		_ws_cfg = {}
		# le navette salvate o cambiate si ritrovano nella scelta del menu
		for i in setup_ship.size():
			var c: Dictionary = setup_ship[i]
			if c.has("id"):
				for x in ShipBuild.load_local():
					if str(x["id"]) == str(c["id"]):
						setup_ship[i] = x
		_menu_thumbs = []
		show_menu())
	_page(ws, "workshop", 0.86)

## Il percorso scelto (o in corso) usa segmenti fanmade?
func _uses_fan() -> bool:
	if phase != "menu" and course != null:
		return _course_has_fan(course)
	if _is_tour():
		for f in tour_sel:
			var c := Course.new()
			if c.load_file(f) and _course_has_fan(c):
				return true
		return false
	if _is_random():
		return rnd_fan
	var c := Course.new()
	return course_files.size() > 0 and c.load_file(course_files[course_idx]) and _course_has_fan(c)

func _course_has_fan(c: Course) -> bool:
	for pc in c.pieces:
		if not (pc["mods"] as Dictionary).is_empty() or String(pc["face"].get("type", "")) == "fork":
			return true
	return false

## Una voce delle regole: immagine (o disegno) a sinistra, titolo e spiegazione.
func _rule_item(icon: Control, title: String, text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var box := CenterContainer.new()
	box.custom_minimum_size = Vector2(92, 72)
	box.add_child(icon)
	h.add_child(box)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	var t := UIKit.label(title, 20, UIKit.INK)
	t.add_theme_font_override("font", UIKit.font(UIKit.F_BOLD))
	col.add_child(t)
	col.add_child(UIKit.label(text, 17, UIKit.MUTED))
	h.add_child(col)
	return h

func _rule_img(path: String, w := 84.0, h := 64.0) -> Control:
	var tr := TextureRect.new()
	if ResourceLoader.exists(path):
		tr.texture = load(path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(w, h)
	return tr

func _rule_text(t: String) -> RichTextLabel:
	var r := UIKit.rich(19)
	r.add_theme_color_override("default_color", UIKit.INK)
	r.text = t
	return r

var _help_fan := false
var _help_section := "play"

## Regole a piena pagina (dal menu o dal tasto «Regole» in gara).
func show_help(force_fan := false) -> void:
	var from_menu := menu_page != "" and (menu_page != "rules" or _help_from_menu)
	_help_from_menu = from_menu
	var fan := force_fan or _uses_fan()
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	var back := func():
		if from_menu:
			show_menu()
		else:
			_close_modal()
	root.add_child(_page_header("Regole", back, "Indietro" if from_menu else "Chiudi"))
	var rv := RulesView.new(self, fan, _wide(), _help_section)
	rv.section_changed.connect(func(id: String): _help_section = id)
	rv.fan_requested.connect(func(): show_help(true))
	root.add_child(rv)
	_page(root, "rules", 0.88)

# ======================= PARTITA =======================
func start_game() -> void:
	online = {}
	tour = {}
	if _is_tour():
		var files := []
		for f in course_files:
			if tour_sel.has(f):
				files.append(f)
		if files.is_empty():
			return
		tour = {"files": files, "i": 0, "flags": _seat_flags(), "tot": {}, "races": [], "names": {}, "ships": _seat_ships()}
		_tour_race()
		return
	var def := _menu_course_def()
	if def.is_empty():
		return
	_begin_race(Course.randomize_def(def), _seat_flags(), 0, {}, _seat_ships())

## Gran Tour: corre la pista numero tour.i con le stesse navette.
func _tour_race() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(tour["files"][tour["i"]]))
	if not d is Dictionary:
		_toast("Percorso non valido")
		return
	_begin_race(Course.randomize_def(d), tour["flags"], 0, {}, tour.get("ships", {}))
	game.log_text = "Gran Tour, gara %d di %d: [b]%s[/b]." % [int(tour["i"]) + 1, tour["files"].size(), course.title]
	_refresh()

## Punti della gara appena finita: in N navette il primo prende N−1, poi a scalare; distrutta 0.
func _tour_score() -> void:
	if (tour["races"] as Array).size() > int(tour["i"]):
		return
	var n := game.players.size()
	var race := []
	var k := 0
	for r in game.results:
		var p = r["p"]
		var pts: int = 0 if String(r["st"]) == "distrutta" else max(0, n - 1 - k)
		race.append({"seat": p.seat, "pts": pts, "st": String(r["st"])})
		tour["tot"][p.seat] = int(tour["tot"].get(p.seat, 0)) + pts
		tour["names"][p.seat] = p.name
		k += 1
	tour["races"].append(race)

func _tour_row(pos: String, seat: int, name: String, value: String, sub := "", hi := false) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.box(Color("3a2a12") if hi else UIKit.SOFT, 14, SledGame.COLORS[seat] if hi else Color(0, 0, 0, 0), 2 if hi else 0, 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var pl := UIKit.label(pos, 26)
	pl.autowrap_mode = TextServer.AUTOWRAP_OFF
	pl.custom_minimum_size = Vector2(34, 0)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pl)
	var dot := ColorRect.new()
	dot.color = SledGame.COLORS[seat]
	dot.custom_minimum_size = Vector2(10, 0)
	row.add_child(dot)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	var nm := UIKit.label(name, 21)
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.clip_text = true
	col.add_child(nm)
	if sub != "":
		col.add_child(UIKit.label(sub, 15, UIKit.MUTED))
	row.add_child(col)
	var vl := UIKit.label(value, 26, UIKit.HEAD)
	vl.autowrap_mode = TextServer.AUTOWRAP_OFF
	vl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(vl)
	return card

## Classifica di fine gara nel Gran Tour: la gara appena corsa e il totale.
func _tour_results() -> void:
	_tour_score()
	var i := int(tour["i"])
	var m: int = tour["files"].size()
	var last := i >= m - 1
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.add_child(UIKit.title("Gran Tour concluso" if last else "Gran Tour", 46))
	vb.add_child(UIKit.label("Gara %d di %d: %s, dopo %d turni" % [i + 1, m, course.title, game.round_n], 19, UIKit.MUTED))
	var cols: BoxContainer = HBoxContainer.new() if _is_landscape() else VBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	var a := VBoxContainer.new()
	a.add_theme_constant_override("separation", 6)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a.add_child(UIKit.heading("Questa gara"))
	var race: Array = tour["races"][i]
	var k := 0
	for r in race:
		k += 1
		var dist: bool = r["st"] == "distrutta"
		a.add_child(_tour_row("KO" if dist else str(k), r["seat"], tour["names"][r["seat"]], "+%d" % r["pts"], r["st"], k == 1 and not dist))
	cols.add_child(a)
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 6)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_child(UIKit.heading("Classifica generale"))
	# a parità di punti conta il piazzamento nell'ultima gara
	var order := []
	for r in race:
		order.append(int(r["seat"]))
	var seats := order.duplicate()
	seats.sort_custom(func(x, y):
		var tx := int(tour["tot"].get(x, 0))
		var ty := int(tour["tot"].get(y, 0))
		return tx > ty or (tx == ty and order.find(x) < order.find(y)))
	var pos := 0
	var prev := -1
	for j in seats.size():
		var t := int(tour["tot"].get(seats[j], 0))
		if t != prev:
			pos = j + 1
			prev = t
		b.add_child(_tour_row(str(pos), seats[j], tour["names"][seats[j]], "%d pt" % t, "", j == 0 and last))
	cols.add_child(b)
	vb.add_child(cols)
	if last:
		vb.add_child(UIKit.label("Vince il Gran Tour: %s" % tour["names"][seats[0]], 24, UIKit.INK))
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 10)
	var b0 := UIKit.button("Rivedi la gara")
	b0.pressed.connect(start_replay)
	b0.disabled = game.history.is_empty()
	acts.add_child(b0)
	var b1 := UIKit.button("Guarda la pista")
	b1.pressed.connect(_close_modal)
	acts.add_child(b1)
	if last:
		var b2 := UIKit.cta("Nuova gara")
		b2.pressed.connect(func():
			tour = {}
			show_menu())
		acts.add_child(b2)
	else:
		var nc := Course.new()
		nc.load_file(tour["files"][i + 1])
		var b3 := UIKit.cta("Prossima: " + nc.title)
		b3.pressed.connect(func():
			tour["i"] = i + 1
			_tour_race())
		acts.add_child(b3)
	vb.add_child(acts)
	_modal(vb, 1000 if _is_landscape() else 700)

## Definizione del percorso scelto nel menu (la stessa che, online, viaggia agli altri dispositivi).
func _menu_course_def() -> Dictionary:
	if _is_random():
		return rnd_def
	if course_files.is_empty():
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(course_files[course_idx]))
	return d if d is Dictionary else {}

## Avvia la gara: in locale con seme qualunque, online con il seme e le navette decisi da chi ha creato la stanza.
func _begin_race(def: Dictionary, ai_flags: Array, seed_value: int, names := {}, ships := {}) -> void:
	course = Course.new()
	if not course.build(def):
		_toast("Percorso non valido: " + course.error)
		return
	race_id += 1
	_close_modal()
	game = SledGame.new()
	game.setup(course, ai_flags, seed_value, ships)
	game.simultaneous = sim_variant if online.is_empty() else bool(online.get("sim", false))
	dde = null
	if dde_console:
		dde_console.queue_free()
		dde_console = null
	if not _dde_cfgs.is_empty():
		dde = DiceRace.new()
		game.simultaneous = false
		for p in game.players:
			dde.add_player(p, _dde_cfgs.get(p.seat, DiceCatalog.PRESETS[p.seat % DiceCatalog.PRESETS.size()]), randi() % 900000 + 1000 * (p.id + 1))
		_dde_cfgs = {}
	for k in names:
		for p in game.players:
			if p.seat == int(k):
				p.name = "%s (%s)" % [SledGame.NAMES[p.seat], names[k]]
	board.setup(course, game)
	slot_order = game.players.duplicate()
	game.shuffle(slot_order)
	si = 0
	board.set_follow(true)
	board.focus_cell(course.start_cells[2], true)
	board.frame([course.cells[course.start_cells[0]]["pos"], course.cells[course.start_cells[4]]["pos"]], 5.5, true)
	_next_slot()

func _next_slot() -> void:
	if si >= slot_order.size():
		board.slot_markers = []
		game.deal_all()
		if dde != null:
			for p in game.players:
				p.hand = []
				p.deck = []
		game.log_text = "Si parte! Al primo turno niente bonus di equilibrio."
		board.dist_goal = 3.6
		_begin_round()
		return
	cur = slot_order[si]
	var free := game.free_slots()
	board.slot_markers = []
	for k in free:
		var txt := str(k + 1) + ("+" + str(k - 2) if k >= 3 else "")
		board.slot_markers.append({"cell": course.start_cells[k], "text": txt, "color": cur.color})
	var ctl := await _ctl(cur)
	if await _take_backlog():
		return
	if ctl == "cpu":
		phase = "slotsAI"
		game.log_text = "[b]%s[/b] sceglie la partenza…" % cur.name
		_refresh()
		await _pause(0.45)
		var pick: int = free[0] if randf() < 0.5 else free[randi() % free.size()]
		_do_act({"k": "slot", "v": pick})
	elif ctl == "me":
		phase = "slots"
		game.log_text = "[b]%s[/b], tocca la casella di partenza sulla pista" % cur.name
		_refresh()
	else:
		phase = "wait"
		game.log_text = "[b]%s[/b] sceglie la partenza…" % cur.name
		_refresh()
		_wait_act("slot")

func _take_slot(k: int) -> void:
	game.take_slot(cur, k)
	si += 1
	_next_slot()

func _begin_round() -> void:
	if dde != null:
		game.energy_round_start()
		_in_energy = true
		board.shield_ids = {}
		energy_list = []
		for p in game.race_order():
			if game.racing(p):
				energy_list.append(p)
		ei = 0
		_dde_next()
		return
	if game.energy_on:
		game.energy_round_start()
		_in_energy = true
		board.shield_ids = {}
		energy_list = []
		for p in game.race_order():
			if game.racing(p) and p.energy > 0:
				energy_list.append(p)
		ei = 0
		if energy_list.is_empty():
			_energy_finish()
		elif not online.is_empty() and not online.get("over", false):
			_energy_round_online(race_id)
		else:
			_energy_next()
		return
	_begin_moves()

func _begin_moves() -> void:
	if game.simultaneous:
		_sim_round()
		return
	game.order = game.race_order()
	game.oi = 0
	_next_turn()

# ---------- Dynamic Dice Engine: gara di prova in pista ----------
## Parte una gara col motore a dadi sulla pista scelta nel menu «Gara»: la persona sul rosso con
## la navetta data, quattro CPU con i modelli V2. La gara classica con le carte non cambia.
func start_dde_race(cfg: Dictionary) -> void:
	online = {}
	tour = {}
	var def := _menu_course_def()
	if def.is_empty():
		_toast("Nessuna pista disponibile.")
		return
	var mine := DiceCatalog.clean(cfg)
	_dde_last = mine.duplicate(true)
	_dde_cfgs = {0: mine}
	var ships := {"0": {"name": mine["name"], "hull": mine["hull"], "eng": mine["eng"], "mt": mine["mt"], "bat": mine["bat"], "g": mine["g"]}}
	var k := 0
	for seat in range(1, 5):
		var pr := DiceCatalog.clean(DiceCatalog.PRESETS[k % DiceCatalog.PRESETS.size()])
		if pr["g"] == mine["g"] and pr["mt"] == mine["mt"]:
			k += 1
			pr = DiceCatalog.clean(DiceCatalog.PRESETS[k % DiceCatalog.PRESETS.size()])
		k += 1
		_dde_cfgs[seat] = pr
		ships[str(seat)] = {"name": pr["name"], "hull": pr["hull"], "eng": pr["eng"], "mt": pr["mt"], "bat": pr["bat"], "g": pr["g"]}
	_begin_race(Course.randomize_def(def), [false, true, true, true, true], 0, {}, ships)

## La mossa in parole, coi dadi al posto delle carte (anche quando la guida non cambia).
func _dde_describe(pend: Array, o: Dictionary, m: Dictionary) -> String:
	var s := "guida invariata"
	if not pend.is_empty():
		var parts := []
		for x in pend:
			parts.append("%d su %s" % [int(x["v"]), SledGame.SLOTN[x["slot"]]])
		s = ("dado " if pend.size() == 1 else "dadi ") + ", ".join(parts)
	s += ", velocità %d" % o["speed"]
	if o["bonus"]:
		s += " (bonus +%d)" % o["bonus_n"]
	var d: int = m["R"] - m["L"]
	if d != 0:
		s += ", deriva %d a %s" % [abs(d), "destra" if d > 0 else "sinistra"]
	return s

## La persona che gioca la gara DDE (una sola, su questo dispositivo).
func _dde_me():
	for p in game.players:
		if not p.ai:
			return p
	return null

## Aggancia la console ai dadi della persona. live = sta programmando adesso.
func _dde_bind(live: bool, rolled: Array = [], hint := "") -> void:
	var me = _dde_me()
	if me == null or dde == null:
		return
	if dde_console == null:
		dde_console = DiceConsole.new()
		dde_console.confirmed.connect(_dde_confirm)
		dde_console.changed.connect(_dde_changed)
	var tg := []
	for q in game.race_order():
		if q != me and game.racing(q):
			tg.append({"id": q.id, "name": q.name, "color": q.color})
	if live:
		dde_console.shown_levels = {}
	dde_console.bind(dde.engine(me), live, rolled, tg, hint)

## Tocca alla prossima navetta programmare i dadi (le CPU subito, la persona dalla console).
func _dde_next() -> void:
	var my := race_id
	if ei >= energy_list.size():
		_energy_finish()
		return
	cur = energy_list[ei]
	pending = []
	sel = -1
	outs = []
	board.destinations = []
	var ev := dde.roll(game, cur)
	if cur.ai:
		phase = "energyAI"
		_refresh()
		await _pause(0.12)
		if my != race_id:
			return
		dde.cpu_program(game, cur)
		ei += 1
		_dde_next()
		return
	phase = "dde"
	board.focus_cell(cur.cell)
	_dde_bind(true, ev["rolled"])
	_refresh()

## La console ha cambiato il piano: velocità, deriva e percorsi in pista seguono i dadi messi sulla guida.
func _dde_changed(drive: Dictionary) -> void:
	if phase != "dde":
		return
	pending = []
	for s in ["L", "R", "B"]:
		if drive.has(s):
			pending.append({"slot": s, "v": int(drive[s])})
	_refresh()

func _dde_confirm(plan: Dictionary, snt: int) -> void:
	if phase != "dde" or dde == null or cur == null:
		return
	var r := dde.human_commit(game, cur, plan, snt)
	if not r["ok"]:
		dde_console.say("Non confermato: %s" % "; ".join(PackedStringArray(r["errors"])), true)
		return
	dde_console.shown_levels = (r["alloc"] as Dictionary).duplicate()
	pending = []
	ei += 1
	_dde_bind(false, [], "Programmazione confermata: ora si corre.")
	_dde_next()

# ---------- Ion Tails: fase dei gadget ----------
## A ogni turno ogni navetta che ha ancora punti decide in segreto quanti investirne nei gadget
## (le CPU subito, le persone dalla propria plancia, entro choice_secs secondi). Online tutti
## scelgono nello stesso momento; sullo stesso dispositivo uno alla volta, dietro la copertina.
var energy_list: Array = []
var ei := 0
var en_draft := {}              # scelta in corso della persona di turno
var en_info := ""               # descrizione dell'ultimo gadget toccato
var en_deadline := 0            # ticks in ms della fine del tempo (0 = senza limite)
var en_base := 0                # online: numero della prima scelta del turno
var en_done := {}               # online: id -> scelta già arrivata

func _local_humans() -> int:
	var n := 0
	for p in game.players:
		if game.racing(p) and not p.ai:
			n += 1
	return n

func _energy_next() -> void:
	var my := race_id
	if ei >= energy_list.size():
		_energy_finish()
		return
	cur = energy_list[ei]
	pending = []
	sel = -1
	outs = []
	board.destinations = []
	if cur.ai:
		phase = "energyAI"
		_refresh()
		await _pause(0.15)
		if my != race_id:
			return
		_apply_act({"k": "en", "a": game.ai_alloc(cur)})
		return
	if _local_humans() > 1:
		await _sim_curtain(cur, "Decidi in segreto quanti punti investire nei gadget. Gli altri non guardino.")
		if my != race_id:
			return
	_energy_open()

## Apre il pannello dei gadget per cur (con il conto alla rovescia).
func _energy_open() -> void:
	en_draft = {}
	en_info = ""
	en_deadline = Time.get_ticks_msec() + choice_secs * 1000 if choice_secs > 0 else 0
	board.focus_cell(cur.cell)
	phase = "energy"
	_refresh()
	_energy_clock(race_id, cur)

## Conto alla rovescia: aggiorna l'etichetta e, allo scadere, conferma la scelta com'è.
var _en_clock_lbl: Label = null
func _energy_clock(my: int, who) -> void:
	while en_deadline > 0 and my == race_id and phase == "energy" and cur == who:
		var left := int(ceil((en_deadline - Time.get_ticks_msec()) / 1000.0))
		if is_instance_valid(_en_clock_lbl):
			_en_clock_lbl.text = "%d s" % max(left, 0)
			_en_clock_lbl.add_theme_color_override("font_color", UIKit.DANGER if left <= 5 else UIKit.HEAD)
		if left <= 0:
			if not game.alloc_ok(cur, en_draft):
				en_draft = {}
			_energy_confirm()
			return
		await get_tree().create_timer(0.25).timeout

## Conferma della scelta della persona di turno.
func _energy_confirm() -> void:
	if phase != "energy":
		return
	var a := en_draft.duplicate(true)
	if not game.alloc_ok(cur, a):
		en_info = "Non hai abbastanza punti, oppure manca il bersaglio del cecchino."
		_refresh()
		return
	if not online.is_empty() and not online.get("over", false):
		_energy_post_mine(a)
		return
	_apply_act({"k": "en", "a": a})

const STEP_PULL := 0.35
## Tutti hanno scelto: l'arpione agisce subito, poi si corre.
func _energy_finish() -> void:
	cur = null
	_in_energy = false
	var parts := []
	var hooks := game.apply_hooks()
	for h in hooks:
		if h.get("anchor", false):
			parts.append("l'arpione di [b]%s[/b] non smuove [b]%s[/b]: campo di distorsione" % [h["by"].name, h["to"].name])
		elif h.get("swap", false):
			parts.append("[b]%s[/b] aggancia [b]%s[/b] con l'arpione e scambia il posto con lei" % [h["by"].name, h["to"].name])
		elif int(h.get("fwd", 0)) > 0:
			parts.append("[b]%s[/b] aggancia [b]%s[/b] con l'arpione: la tira indietro di %d e avanza di %d" % [h["by"].name, h["to"].name, h["n"], h["fwd"]])
		else:
			parts.append("[b]%s[/b] aggancia [b]%s[/b] con l'arpione e la tira indietro di %d" % [h["by"].name, h["to"].name, h["n"]])
		if not online.get("catchup", false):
			board.hook_fx(h["by"].id, h["to"].id, int(h["n"]), true)
			if h.get("anchor", false):
				board.popup(board.ship_pos(h["to"].id), "DISTORSIONE", board.C_BLOCK)
	var me = _viewer()
	if me != null and not online.get("catchup", false):
		var tags := []
		if game.level(me.al, "ra") > 0:
			var n := 0
			for mc in game.mines:
				if game.sees_mine(me, int(mc)) and int(game.mines[mc]) != me.id:
					n += 1
			tags.append("RADAR: %s" % ("NESSUNA MINA" if n == 0 else ("1 MINA" if n == 1 else "%d MINE" % n)))
			board.radar_fx(me.id)
		for t in tags:
			board.popup(board.ship_pos(me.id), t, Color("9fd8ff"))
	_sync_gadget_view()
	board.redraw()
	game.log_text = "Gadget scelti in segreto: si parte!" + (" " + ";  ".join(parts) if not parts.is_empty() else "")
	board.redraw()
	if not hooks.is_empty() and not online.get("catchup", false):
		# si guarda l'arpione partire, agganciare e tirare indietro prima che si corra
		var mx := 1
		for h in hooks:
			mx = max(mx, int(h["n"]))
		_refresh()
		# inquadra il primo arpione
		var h0: Dictionary = hooks[0]
		var pa = board.ship_pos(h0["by"].id)
		var pb = board.ship_pos(h0["to"].id)
		board.frame([Vector2(pa.x, pa.z) / board.S, Vector2(pb.x, pb.z) / board.S, game.cell(h0["to"].cell)["pos"]], 5.5, true)
		board.yaw_goal = board.yaw_of(board._heading_of(h0["by"].cell))
		var my := race_id
		await _pause(0.9 + 0.45 * mx + STEP_PULL * mx)
		if my != race_id:
			return
	_begin_moves()

# ---------- online: scelte in parallelo ----------
## Ogni navetta che sceglie ha il suo numero nel registro (en_base + posizione): ognuno scrive
## la propria, chi ha creato la stanza quelle delle CPU e di chi non risponde.
func _energy_round_online(my: int) -> void:
	en_base = int(online["n"])
	en_done = {}
	var code: String = online["code"]
	var mine = null
	for p in energy_list:
		if _is_mine(p):
			mine = p
	cur = null
	phase = "simwait"
	_refresh()
	if online["role"] == "host":
		for k in energy_list.size():
			var p = energy_list[k]
			if p.ai and _backlog_at(en_base + k).is_empty():
				await _post_energy(en_base + k, p, game.ai_alloc(p))
				if my != race_id:
					return
	if mine != null and not en_done.has(mine.id) and _backlog_at(en_base + energy_list.find(mine)).is_empty():
		cur = mine
		_energy_open()
	var t0 := Time.get_ticks_msec()
	var seen := {}
	var polls := 0
	while true:
		if my != race_id or online.is_empty():
			return
		var missing := 0
		for k in energy_list.size():
			var p = energy_list[k]
			if en_done.has(p.id):
				continue
			var a := _backlog_at(en_base + k)
			if a.is_empty():
				a = await net.get_act(code, en_base + k)
				if my != race_id or online.is_empty():
					return
			if en_done.has(p.id):
				continue
			if not a.is_empty() and not a.has("_err"):
				en_done[p.id] = a.get("a", {}) if a.get("a") is Dictionary else {}
				if p == mine and phase == "energy":
					cur = null
					phase = "simwait"
					game.log_text = "Eri via: il computer ha scelto al tuo posto."
				_refresh()
				continue
			missing += 1
			# chi ha creato la stanza: oltre il tempo (più un margine) sceglie il computer
			if online["role"] == "host" and not p.ai and p != mine and polls % 4 == 0:
				var late := choice_secs > 0 and Time.get_ticks_msec() - t0 > (choice_secs + 15) * 1000
				if late or await _sim_away(p, t0, seen):
					if my != race_id:
						return
					await _post_energy(en_base + k, p, {})
					if my != race_id:
						return
					_refresh()
		if missing == 0:
			break
		if online.get("catchup", false) and en_base + energy_list.size() > (online.get("backlog", []) as Array).size():
			online["catchup"] = false
			_refresh()
		polls += 1
		await _pause(1.0)
	online["n"] = en_base + energy_list.size()
	if online.get("catchup", false) and int(online["n"]) >= (online.get("backlog", []) as Array).size():
		online["catchup"] = false
	for p in energy_list:
		game.apply_alloc(p, en_done.get(p.id, {}))
	_energy_finish()

## La propria scelta online: si pubblica e si aspettano gli altri.
func _energy_post_mine(a: Dictionary) -> void:
	var p = cur
	cur = null
	phase = "simwait"
	_refresh()
	await _post_energy(en_base + energy_list.find(p), p, a)
	_refresh()

## Pubblica la scelta di p al numero idx; se c'è già (scritta da altri), vale quella.
func _post_energy(idx: int, p, a: Dictionary) -> void:
	var my := race_id
	var act := {"k": "en", "a": a, "s": p.seat}
	while true:
		var ok := await net.post_act(online["code"], idx, act)
		if my != race_id or online.is_empty():
			return
		if ok:
			en_done[p.id] = a
			return
		var ex := await net.get_act(online["code"], idx)
		if my != race_id or online.is_empty():
			return
		if not ex.is_empty() and not ex.has("_err"):
			en_done[p.id] = ex.get("a", {}) if ex.get("a") is Dictionary else {}
			return
		game.log_text = "Rete non raggiungibile, riprovo… (%s)" % net.last_error
		_refresh()
		await get_tree().create_timer(2.0).timeout
		if my != race_id or online.is_empty():
			return

func _all_cpu() -> bool:
	for p in game.players:
		if _is_mine(p):
			return false
	return true

## Blast ionico: a fine turno, dopo che tutti hanno mosso.
func _run_blasts() -> void:
	game.log_text = ""
	var res: Array = game.apply_round_blasts()
	if res.is_empty():
		return
	_refresh()
	for r in res:
		await _play_gadget_fx(r["gfx"])
	board.redraw()
	_refresh()
	await _pause(0.5)

func _next_turn() -> void:
	if game.over:
		return
	while game.oi < game.order.size() and not game.racing(game.order[game.oi]):
		game.oi += 1
	if game.oi >= game.order.size():
		await _run_blasts()
		if game.check_round_end():
			_show_results()
		else:
			_begin_round()
		return
	cur = game.order[game.oi]
	pending = []
	sel = -1
	outs = []
	board.destinations = []
	if dde != null:
		var my := race_id
		board.focus_cell(cur.cell)
		if cur.ai:
			phase = "ai"
			_refresh()
			await _pause(0.75)
			if my != race_id:
				return
			var mv := dde.cpu_move(game, cur)
			if mv.is_empty():
				game.oi += 1
				_next_turn()
				return
			_apply_choice(mv["pend"], mv["o"])
		else:
			pending = (dde.pend.get(cur.id, []) as Array).duplicate(true)
			_confirm()
			if my == race_id and phase == "dest" and dde_console:
				dde_console.say("Tocca sulla pista la casella d'arrivo.")
		return
	if cur.hand.is_empty():
		var c0: int = cur.cell
		game.add_dent(cur, 1)
		game.record(cur, c0, [], [])
		game.log_text = "[b]%s[/b] non ha carte motore: prende un danno" % cur.name
		if cur.wrecked:
			game.oi += 1
			_refresh()
			await _pause(0.9)
			_next_turn()
			return
		game.draw_up(cur)
	board.focus_cell(cur.cell)
	var ctl := await _ctl(cur)
	if await _take_backlog():
		return
	if ctl == "cpu":
		phase = "ai"
		_refresh()
		await _pause(0.75)
		var ch := game.ai_choose(cur)
		_do_act(_move_act(ch["pend"], ch["o"]), ch["o"])
	elif ctl == "me":
		phase = "cards"
		_refresh()
	else:
		phase = "wait"
		_refresh()
		_wait_act("move")

func _apply_choice(pend: Array, o: Dictionary) -> void:
	var p = cur
	var start_cell: int = p.cell
	var m := game.mat_after(p, pend)
	game.log_text = "[b]%s[/b]: %s" % [p.name, _dde_describe(pend, o, m) if dde != null else game.describe(pend, o, m)]
	if dde != null:
		dde.apply_drive(game, p)
	else:
		game.commit_play(p, pend)
	phase = "anim"
	pending = []
	sel = -1
	outs = []
	board.destinations = []
	_refresh()
	_reveal_on_start(p)
	await _pause(0.15)
	var full := [start_cell]
	full.append_array(o["path"])
	await _drive([{"p": p, "full": full, "n": max(full.size() - 1, 1), "sap": o.get("sap", [])}], (full.size() - 1) * BoardView3D.STEP_T, true)
	game.last_fx = _fx_of(p, o)
	if _play_fx(game.last_fx):
		await _pause(0.45)
	var need_discard := game.after_move(p, o)
	if dde != null:
		dde.moved(game, p, o)
		need_discard = false
		game.log_text = game.log_text.replace("non pesca", "un dado in meno al prossimo lancio")
	game.record(p, start_cell, o["path"], o.get("sap", []), o.get("gfx", []))
	if game.invisible(p) and _viewer() != p:
		game.log_text = "[b]%s[/b] è invisibile: si muove senza farsi vedere." % p.name
	await _play_gadget_fx(o.get("gfx", []))
	if need_discard:
		var ctl := await _ctl(p)
		if await _take_backlog():
			return
		if ctl == "me":
			phase = "discard"
			disc_buf = []
			_refresh()
		elif ctl == "cpu":
			_do_act({"k": "disc", "v": game.ai_discard_values(p)})
		else:
			phase = "wait"
			_refresh()
			_wait_act("disc")
		return
	_end_turn()

func _end_turn() -> void:
	game.oi += 1
	_refresh()
	await _pause(0.35)
	_next_turn()

func _show_results() -> void:
	phase = "over"
	if not online.is_empty() and not online.get("over", false):
		online["over"] = true
		if online["role"] == "host":
			net.set_status(online["code"], "over")
		net.remember_room("")
	var r0 = game.results[0] if game.results.size() > 0 else null
	game.log_text = ("[b]%s[/b] vince la corsa!" % r0["p"].name) if r0 and String(r0["st"]).begins_with("arrivata") else "Corsa finita."
	_refresh()
	if not tour.is_empty() and online.is_empty():
		_tour_results()
		return
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.add_child(UIKit.title("Classifica", 48))
	vb.add_child(UIKit.label("Dopo %d turni" % game.round_n, 20, UIKit.MUTED))
	var i := 0
	for r in game.results:
		i += 1
		var card := PanelContainer.new()
		var first: bool = i == 1 and String(r["st"]).begins_with("arrivata")
		card.add_theme_stylebox_override("panel", UIKit.box(Color("3a2a12") if first else UIKit.SOFT, 16, r["p"].color if first else Color(0, 0, 0, 0), 2 if first else 0, 14))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)
		var pos := UIKit.label("KO" if r["st"] == "distrutta" else str(i), 34, UIKit.INK)
		pos.autowrap_mode = TextServer.AUTOWRAP_OFF
		pos.custom_minimum_size = Vector2(40, 0)
		pos.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pos.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pos)
		var dot := ColorRect.new()
		dot.color = r["p"].color
		dot.custom_minimum_size = Vector2(12, 0)
		row.add_child(dot)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 0)
		row.add_child(col)
		var nm := UIKit.label(r["p"].name + ("  (tu)" if _is_mine(r["p"]) else ""), 26)
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		col.add_child(nm)
		var dd: int = r["p"].dents
		var st := UIKit.label(String(r["st"]).capitalize() if false else String(r["st"]) + ("" if dd == 0 or r["st"] == "distrutta" else "  ·  %d dann%s" % [dd, "o" if dd == 1 else "e"]), 19, UIKit.MUTED)
		col.add_child(st)
		var shn := str(r["p"].ship.get("name", ""))
		if shn != "" and shn != "Di serie":
			var sl := UIKit.label("navetta «%s»" % shn, 16, UIKit.HEAD)
			sl.autowrap_mode = TextServer.AUTOWRAP_OFF
			col.add_child(sl)
		vb.add_child(card)
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 10)
	var b0 := UIKit.button("Rivedi la gara")
	b0.pressed.connect(start_replay)
	b0.disabled = game.history.is_empty()
	acts.add_child(b0)
	var b1 := UIKit.button("Guarda la pista")
	b1.pressed.connect(_close_modal)
	acts.add_child(b1)
	var b2 := UIKit.cta("Altra gara coi dadi" if dde != null else "Nuova gara")
	if dde != null:
		b2.pressed.connect(func(): start_dde_race(_dde_last))
	else:
		b2.pressed.connect(show_menu)
	acts.add_child(b2)
	vb.add_child(acts)
	_modal(vb, 760)

## Effetti di fine mossa (urti e sbandate), registrati anche per il replay.
func _fx_of(p, o: Dictionary) -> Dictionary:
	var fx := {"pid": p.id, "cell": o["end"], "crash": String(o["crash"])}
	if o.has("hit_dir"):
		fx["dir"] = [o["hit_dir"].x, o["hit_dir"].y]
	if o.has("hit_cell"):
		var other := -1
		for q in game.players:
			if q != p and q.cell == int(o["hit_cell"]):
				other = q.id
		fx["other"] = other
	fx["skid"] = int(o.get("corner_dents", 0)) > 0
	return fx

func _play_fx(fx: Dictionary) -> bool:
	if fx.is_empty():
		return false
	var crash := String(fx.get("crash", ""))
	if (crash == "edge" or crash == "sled" or crash == "bump") and fx.has("dir"):
		board.crash_fx(int(fx["cell"]), Vector2(fx["dir"][0], fx["dir"][1]), int(fx["pid"]), int(fx.get("other", -1)))
		return true
	if fx.get("skid", false):
		board.skid_fx(int(fx["cell"]), int(fx["pid"]))
		return true
	return false

# ======================= REPLAY =======================
var replay_speed := 1.0
var replay_paused := false
var replay_stop := false
var replay_round := 0
var replay_carry := 0.0

# ---------- vista dal cockpit ----------
var _cockpit_overlay: CockpitOverlay
var _cockpit_btns: Array = []

func _build_cockpit_overlay(root: Control) -> void:
	_cockpit_overlay = CockpitOverlay.new()
	_cockpit_overlay.visible = false
	root.add_child(_cockpit_overlay)
	root.move_child(_cockpit_overlay, 0)

## Accende o spegne la vista in prima persona. In gara: sulla navetta di chi guarda (o di chi è
## di turno); nel replay: passa da una navetta alla successiva e poi torna alla vista normale.
func _cockpit_cycle() -> void:
	if game == null:
		return
	var ids := []
	if phase == "replay":
		for p in game.players:
			ids.append(p.id)
	else:
		var v = _viewer()
		var t = v if v != null else cur
		if t != null:
			ids.append(t.id)
	var i: int = ids.find(board.cockpit_id)
	if i + 1 < ids.size():
		_cockpit_set(int(ids[i + 1]))
	else:
		_cockpit_set(-1)

func _cockpit_set(id: int) -> void:
	board.cockpit_id = id
	var on := id >= 0 and game != null and id < game.players.size()
	if _cockpit_overlay:
		_cockpit_overlay.visible = on
		if on:
			var q = game.players[id]
			_cockpit_overlay.set_ship(q.color.lightened(0.2), "%s" % q.name)
	for b in _cockpit_btns:
		if is_instance_valid(b):
			(b as Button).set_pressed_no_signal(on)
	if _rb_cockpit:
		_rb_cockpit.text = ("Cockpit: %s" % game.players[id].name) if on else "Cockpit"


# ---------- replay a schermo intero ----------
var replay_bar: PanelContainer
var _rb_label: Label
var _rb_prog: ProgressBar
var _rb_pause: Button
var _rb_speed: Button
var _rb_cockpit: Button

## Barra di stato del replay: in alto, a tutta larghezza; a sinistra il turno e l'avanzamento,
## a destra i tasti.
func _build_replay_bar(root: Control) -> void:
	replay_bar = PanelContainer.new()
	replay_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	replay_bar.add_theme_stylebox_override("panel", UIKit.box(Color(UIKit.PANEL, 0.92), 0, Color(0, 0, 0, 0), 0, 8))
	replay_bar.visible = false
	root.add_child(replay_bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	replay_bar.add_child(h)
	_rb_label = UIKit.label("Replay", 20, UIKit.INK)
	_rb_label.add_theme_font_override("font", UIKit.font(UIKit.F_TITLE))
	_rb_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_rb_label.custom_minimum_size = Vector2(150, 0)
	_rb_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_rb_label)
	_rb_prog = ProgressBar.new()
	_rb_prog.show_percentage = false
	_rb_prog.custom_minimum_size = Vector2(60, 12)
	_rb_prog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rb_prog.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_rb_prog)
	var bv := UIKit.button("Segui")
	bv.custom_minimum_size = Vector2(0, 40)
	bv.toggle_mode = true
	bv.button_pressed = true
	bv.toggled.connect(func(on): board.set_follow(on))
	board.follow_changed.connect(func(on): bv.set_pressed_no_signal(on))
	h.add_child(bv)
	_rb_cockpit = UIKit.button("Cockpit")
	_rb_cockpit.custom_minimum_size = Vector2(150, 40)
	_rb_cockpit.pressed.connect(_cockpit_cycle)
	h.add_child(_rb_cockpit)
	_rb_pause = UIKit.button("Pausa")
	_rb_pause.custom_minimum_size = Vector2(110, 40)
	_rb_pause.pressed.connect(func():
		replay_paused = not replay_paused
		_replay_bar_update())
	h.add_child(_rb_pause)
	_rb_speed = UIKit.button("Velocità ×1")
	_rb_speed.custom_minimum_size = Vector2(130, 40)
	_rb_speed.pressed.connect(func():
		replay_speed = 1.0 if replay_speed >= 4.0 else replay_speed * 2.0
		_replay_bar_update())
	h.add_child(_rb_speed)
	var bx := UIKit.button("Esci dal replay", true)
	bx.custom_minimum_size = Vector2(0, 40)
	bx.pressed.connect(func(): replay_stop = true)
	h.add_child(bx)

func _replay_bar_update() -> void:
	if replay_bar == null or game == null:
		return
	var total: int = max(game.history.size(), 1)
	_rb_label.text = "Replay %d/%d" % [replay_round, total]
	_rb_prog.max_value = total
	_rb_prog.value = replay_round
	_rb_pause.text = "Riprendi" if replay_paused else "Pausa"
	_rb_speed.text = "Velocità ×%d" % int(replay_speed)

## Replay: pista a tutto schermo, solo la barra in alto. Fuori dal replay tornano i pannelli.
func _replay_ui(on: bool) -> void:
	if replay_bar == null:
		return
	replay_bar.visible = on
	if on:
		land_box.visible = false
		portrait_box.visible = false
		_replay_bar_update()
	else:
		land_box.visible = layout_mode == "land"
		portrait_box.visible = layout_mode != "land"


## Rivede la gara giro per giro: in ogni giro tutte le navette partono insieme dalla casella
## di partenza e arrivano insieme alla casella d'arrivo; chi fa più strada va più veloce.
func start_replay() -> void:
	if game == null or game.history.is_empty():
		return
	_close_modal()
	# stato finale da ripristinare alla fine
	var final := {}
	for p in game.players:
		final[p.id] = {"cell": p.cell, "dents": p.dents, "wrecked": p.wrecked, "half": p.half, "L": p.L, "R": p.R}
	var replay_mines := {}
	var final_saps: Dictionary = game.saplings.duplicate()
	# stato iniziale
	for p in game.players:
		p.cell = game.start_record.get(p.id, p.cell)
		p.dents = 0
		p.wrecked = false
		p.half = false
		p.L = 3
		p.R = 3
	board.mine_cells = []
	game.saplings = game.initial_saplings.duplicate()
	var final_snow: Dictionary = game.fresh.duplicate()
	game.fresh = game.initial_fresh.duplicate()
	board.reset_snow()
	board.set_follow(true)
	replay_stop = false
	replay_paused = false
	phase = "replay"
	_replay_ui(true)
	board.current_id = -1
	board.destinations = []
	board.redraw()
	for p in game.players:
		board.replay[p.id] = {"pos": BoardView3D.to3(course.cells[p.cell]["pos"], 0.004), "dir": course.heading(p.cell), "run": 0.0}
	var total := game.history.size()
	for r in total:
		if replay_stop:
			break
		replay_round = r + 1
		game.log_text = "[b]Replay[/b] — turno %d di %d" % [replay_round, total]
		_refresh()
		var moves: Array = game.history[r]
		# percorsi in coordinate 3D e lunghezze
		var paths := []
		var pts_all := []
		for mv in moves:
			var pts := []
			for id in mv["path"]:
				pts.append(BoardView3D.to3(course.cells[id]["pos"], 0.004))
				pts_all.append(course.cells[id]["pos"])
			var lens := [0.0]
			for k in range(1, pts.size()):
				lens.append(lens[k - 1] + (pts[k] as Vector3).distance_to(pts[k - 1]))
			paths.append({"mv": mv, "pts": pts, "lens": lens})
		# effetti dei gadget nel momento giusto del movimento, senza fermare il replay
		var evs := []
		for mv in moves:
			var pth: Array = mv["path"]
			var n: int = max(pth.size() - 1, 1)
			var pr = game.players[mv["pid"]]
			pr.L = int(mv.get("L", pr.L))
			pr.R = int(mv.get("R", pr.R))
			for g in mv.get("gfx", []):
				var at := 0.9 + randf() * 0.08
				match String(g.get("k", "")):
					"boost", "hook":
						at = 0.02
					"mine", "drop":
						var k: int = pth.find(int(g["cell"]))
						at = clamp(float(k) / float(n), 0.0, 1.0) if k >= 0 else 0.5
					"missile":
						at = 0.8 + randf() * 0.1
					"blast":
						at = 0.995
				evs.append({"at": at, "g": g})
		evs.sort_custom(func(x, y): return float(x["at"]) < float(y["at"]))
		var ev_i := 0
		# la telecamera segue da sola il gruppo in movimento (board._track_moving), senza scatti fra i giri
		var dur := 2.8
		var t: float = max(replay_carry, 0.0)
		replay_carry = 0.0
		while t < dur:
			if replay_stop:
				break
			await get_tree().process_frame
			if replay_paused:
				continue
			t += get_process_delta_time() * replay_speed
			var f: float = clamp(t / dur, 0.0, 1.0)   # velocità costante: il giro dopo riparte subito
			while ev_i < evs.size() and float(evs[ev_i]["at"]) <= f:
				replay_mines = _replay_gfx(evs[ev_i]["g"], replay_mines)
				ev_i += 1
			for pa in paths:
				var mv: Dictionary = pa["mv"]
				var pts: Array = pa["pts"]
				var lens: Array = pa["lens"]
				var L: float = lens[lens.size() - 1]
				if pts.size() < 2 or L <= 0.0:
					board.replay[mv["pid"]]["run"] = 0.0
					continue
				var d: float = f * L
				var k := 1
				while k < lens.size() - 1 and lens[k] < d:
					k += 1
				var seg: float = max(lens[k] - lens[k - 1], 0.0001)
				var u: float = clamp((d - lens[k - 1]) / seg, 0.0, 1.0)
				var pos: Vector3 = (pts[k - 1] as Vector3).lerp(pts[k], u)
				var dv: Vector3 = (pts[k] as Vector3) - (pts[k - 1] as Vector3)
				board.replay[mv["pid"]]["pos"] = pos
				board.replay[mv["pid"]]["dir"] = _facing(int(mv["path"][k - 1]), int(mv["path"][k]), u, dv)
				board.replay[mv["pid"]]["run"] = 1.0
				board.replay[mv["pid"]]["lift"] = BoardView3D.JUMP_H * _jump_curve(f) if _mv_jumps(mv) else 0.0
		# fine del giro: urti, massi travolti, posizioni, danni, distruzioni
		for mv in moves:
			_play_fx(mv.get("fx", {}))
			var pth: Array = mv["path"]
			for sn in mv.get("snow", []):
				var ks := pth.find(sn)
				var dvs := Vector2(0, -1)
				if ks > 0:
					dvs = (course.cells[sn]["pos"] - course.cells[pth[ks - 1]]["pos"]).normalized()
				board.sweep_snow(int(sn), dvs)
				game.fresh.erase(sn)
			for sp in mv["sap"]:
				var k := pth.find(sp)
				var dv := Vector2(0, -1)
				if k > 0:
					dv = (course.cells[sp]["pos"] - course.cells[pth[k - 1]]["pos"]).normalized()
				board.knock_sapling(int(sp), dv)
		while ev_i < evs.size():
			replay_mines = _replay_gfx(evs[ev_i]["g"], replay_mines)
			ev_i += 1
		for mv in moves:
			var p = game.players[mv["pid"]]
			p.cell = mv["end"] if not mv["wrecked"] else -1
			p.dents = mv["dents"]
			p.wrecked = mv["wrecked"]
			p.half = bool(mv.get("half", false))
			for sp in mv["sap"]:
				game.saplings.erase(sp)
		# il tempo avanzato oltre la fine del giro passa al giro successivo: nessuno scatto
		replay_carry = t - dur
		board.redraw()
		_refresh()
	# ripristina lo stato finale
	for p in game.players:
		board.replay[p.id]["run"] = 0.0
	for p in game.players:
		p.cell = final[p.id]["cell"]
		p.dents = final[p.id]["dents"]
		p.wrecked = final[p.id]["wrecked"]
		p.half = final[p.id]["half"]
		p.L = final[p.id]["L"]
		p.R = final[p.id]["R"]
	game.saplings = final_saps
	game.fresh = final_snow
	board.reset_snow()
	board.replay.clear()
	_cockpit_set(-1)
	_replay_ui(false)
	_sync_gadget_view()
	board.redraw()
	_show_results()

# ======================= INTERAZIONE =======================
## Tastiera (computer): 1-5 carta, A/S/D o frecce = motore sx/freno/motore dx,
## Invio = muovi, Backspace = riprendi le carte, Esc = indietro o menu.
func _unhandled_key_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	var k: int = ev.keycode
	if k == KEY_ESCAPE:
		if modal_root:
			if game != null and phase != "menu":
				_close_modal()
		elif phase == "replay":
			replay_stop = true
		elif phase == "dest":
			_back_to_cards()
		else:
			show_menu()
		return
	if modal_root or game == null or cur == null or phase not in ["cards", "dest", "discard", "slots"]:
		return
	if k >= KEY_1 and k <= KEY_5:
		var v := k - KEY_0
		for i in cur.hand.size():
			if cur.hand[i] == v and not _reserved(i):
				_tap_card(i)
				return
	elif phase == "cards":
		match k:
			KEY_A, KEY_LEFT: _tap_slot("L")
			KEY_S, KEY_DOWN: _tap_slot("B")
			KEY_D, KEY_RIGHT: _tap_slot("R")
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: _confirm()
			KEY_BACKSPACE:
				pending = []
				sel = -1
				_refresh()
func _on_board_tap(w: Vector2) -> void:
	if modal_root != null or course == null or phase == "replay":
		return
	var best := -1
	var bd := course.lane_w * 0.95
	if phase == "slots":
		for k in game.free_slots():
			var d: float = w.distance_to(course.cells[course.start_cells[k]]["pos"])
			if d < bd:
				bd = d
				best = k
		if best >= 0:
			_do_act({"k": "slot", "v": best})
	elif phase == "cards" and show_paths and not pending.is_empty() and not board.preview.is_empty():
		# percorsi visibili: toccando un arrivo la navetta parte subito
		var end := -1
		for pv in board.preview:
			var d0: float = w.distance_to(course.cells[pv["end"]]["pos"])
			if d0 < bd:
				bd = d0
				end = int(pv["end"])
		if end >= 0:
			for o in game.compute_outs(cur, game.mat_after(cur, pending)):
				if int(o["end"]) == end:
					_submit_move(pending, o)
					return
	elif phase == "dest":
		for i in outs.size():
			var d: float = w.distance_to(course.cells[outs[i]["end"]]["pos"])
			if d < bd:
				bd = d
				best = i
		if best >= 0:
			_submit_move(pending, outs[best])

func _tap_card(i: int) -> void:
	if phase == "discard":
		disc_buf.append(cur.hand[i])
		cur.discard.append(cur.hand[i])
		cur.hand.remove_at(i)
		if game.over_hand(cur) <= 0 or cur.hand.is_empty():
			_do_act({"k": "disc", "v": disc_buf.duplicate()}, null, true)
		else:
			_refresh()
		return
	if phase != "cards":
		return
	for j in pending.size():
		if pending[j]["hi"] == i:
			pending.remove_at(j)
			_refresh()
			return
	if pending.size() > 0 and cur.hand[i] != pending[0]["v"]:
		return
	sel = -1 if sel == i else i
	_refresh()

func _tap_slot(k: String) -> void:
	if phase != "cards":
		return
	for j in pending.size():
		if pending[j]["slot"] == k:
			pending.remove_at(j)
			sel = -1
			_refresh()
			return
	if sel < 0:
		if pending.size() > 0:
			var v: int = pending[0]["v"]
			for i in cur.hand.size():
				if cur.hand[i] == v and not _reserved(i):
					pending.append({"slot": k, "hi": i, "v": v})
					_refresh()
					return
		return
	pending.append({"slot": k, "hi": sel, "v": cur.hand[sel]})
	sel = -1
	_refresh()

func _reserved(i: int) -> bool:
	for x in pending:
		if x["hi"] == i:
			return true
	return false

func _confirm() -> void:
	if pending.is_empty() and dde == null:
		return
	var m := game.mat_after(cur, pending)
	outs = game.compute_outs(cur, m)
	if dde != null and outs.is_empty():
		# nessun esito possibile: la navetta resta dov'è
		game.oi += 1
		_next_turn()
		return
	# una sola casella d'arrivo possibile (tipico nei rettilinei): si parte subito, senza chiedere
	if outs.size() == 1:
		_submit_move(pending, outs[0])
		return
	phase = "dest"
	board.destinations = []
	var far := 0.0
	var far_pos: Vector2 = course.cells[cur.cell]["pos"]
	for o in outs:
		var lbl := ""
		var col := Color("147f7a")
		if o["dents"] > 0:
			lbl = ("bordo −%d" if o["crash"] == "edge" else "−%d") % o["dents"]
			col = Color("d23a3a")
		elif o["crash"] == "sled":
			lbl = "urto"
			col = Color("c9900f")
		if o["bonus"]:
			lbl += (" " if lbl != "" else "") + "+B"
		board.destinations.append({"cell": o["end"], "label": lbl, "color": col, "path": o["path"], "from": cur.cell})
		var s: float = course.cells[o["end"]]["s"]
		if s > far:
			far = s
			far_pos = course.cells[o["end"]]["pos"]
	var pts := [course.cells[cur.cell]["pos"]]
	for o in outs:
		pts.append(course.cells[o["end"]]["pos"])
	board.frame(pts)
	_refresh()

func _back_to_cards() -> void:
	phase = "cards"
	outs = []
	board.destinations = []
	_refresh()

## La mossa scelta da una persona: nel gioco normale parte subito, nella variante simultanea
## resta in attesa finché tutti hanno programmato.
func _submit_move(pend: Array, o: Dictionary) -> void:
	if game.simultaneous and not online.is_empty() and not online.get("over", false):
		var p = cur
		var k := sim_racers.find(p)
		pending = []
		sel = -1
		outs = []
		board.destinations = []
		phase = "simwait"
		cur = null
		_posting_prog = true
		_refresh()
		await _post_prog(sim_base + k, p, pend.duplicate(true), o)
		_posting_prog = false
		_refresh()
		return
	if game.simultaneous:
		sim_progs[cur.id] = {"pend": pend.duplicate(true), "o": o}
		pending = []
		sel = -1
		outs = []
		board.destinations = []
		phase = "simwait"
		_refresh()
		sim_step.emit()
		return
	_do_act(_move_act(pend, o), o)

## Il salto gravitazionale solleva la navetta: sale, resta in alto e riatterra a fine mossa.
func _jump_curve(f: float) -> float:
	return smoothstep(0.0, 0.2, f) * (1.0 - smoothstep(0.8, 1.0, f))

func _mv_jumps(mv: Dictionary) -> bool:
	for g in mv.get("gfx", []):
		if String(g.get("k", "")) == "jump":
			return true
	return false

## Movimento fluido lungo i percorsi, senza soste fra una casella e l'altra.
## items: [{p, full: [partenza, ...caselle], n, sap}]: la navetta raggiunge full[k] al tempo k/n
## della durata (con n maggiore delle caselle fatte si ferma prima e aspetta).
## follow: la telecamera segue la navetta (movimento singolo).
func _drive(items: Array, dur: float, follow: bool) -> void:
	var my := race_id
	for it in items:
		var pts := []
		for c in it["full"]:
			pts.append(BoardView3D.to3(course.cells[c]["pos"], 0.004))
		it["pts"] = pts
		it["last"] = 0
		var p = it["p"]
		var h: Vector2 = course.heading(int(it["full"][0]))
		board.replay[p.id] = {"pos": pts[0], "dir": h, "run": 0.0}
	if dur > 0.0 and not online.get("catchup", false):
		var t := 0.0
		while t < dur:
			await get_tree().process_frame
			if my != race_id:
				return
			t += get_process_delta_time()
			var f: float = min(t / dur, 1.0)
			for it in items:
				var pts: Array = it["pts"]
				var kmax: int = pts.size() - 1
				var p = it["p"]
				if kmax <= 0:
					continue
				var x: float = min(f * float(it["n"]), float(kmax))
				var k: int = min(int(floor(x)), kmax - 1)
				var u: float = x - k
				var a: Vector3 = pts[k]
				var b: Vector3 = pts[k + 1]
				var dv := b - a
				var fd := _facing(int(it["full"][k]), int(it["full"][k + 1]), u, dv)
				board.replay[p.id] = {"pos": a.lerp(b, u), "dir": fd, "run": 1.0 if x < float(kmax) else 0.0,
					"lift": BoardView3D.JUMP_H * _jump_curve(f) if game.level(p.al, "sa") > 0 else 0.0}
				var reach := int(floor(x + 0.0001))
				while int(it["last"]) < reach:
					it["last"] = int(it["last"]) + 1
					_drive_cell(it, follow)
	for it in items:
		while int(it["last"]) < (it["full"] as Array).size() - 1:
			it["last"] = int(it["last"]) + 1
			_drive_cell(it, follow)
		board.replay.erase(it["p"].id)
	board.redraw()

## Dove guarda la navetta mentre va da una casella all'altra: sempre lungo la pista, con appena
## un accenno verso lo spostamento. Così nelle derive e nelle spinte del vento scivola di lato
## invece di girarsi di traverso.
func _facing(from_id: int, to_id: int, u: float, dv: Vector3) -> Vector2:
	var h: Vector2 = course.heading(from_id).lerp(course.heading(to_id), u)
	if h.length() < 0.01:
		h = course.heading(to_id)
	h = h.normalized()
	var mv := Vector2(dv.x, dv.z)
	if mv.length() > 0.0001 and mv.normalized().dot(h) > -0.2:
		h = (h + mv.normalized() * 0.18).normalized()
	return h

## La navetta è arrivata in una casella del percorso: posizione di gioco, massi, telecamera.
func _drive_cell(it: Dictionary, follow: bool) -> void:
	var k: int = it["last"]
	var t: int = it["full"][k]
	var p = it["p"]
	p.cell = t
	if k > 0 and game.fresh.has(t):
		board.sweep_snow(t, (course.cells[t]["pos"] - course.cells[it["full"][k - 1]]["pos"]).normalized())
	if (it["sap"] as Array).has(t) and game.saplings.has(t):
		board.knock_sapling(t, (course.cells[t]["pos"] - course.cells[it["full"][k - 1]]["pos"]).normalized())
		game.saplings.erase(t)
	if follow:
		board.focus_cell(t)
	board.redraw()

# ======================= VARIANTE SIMULTANEA =======================
## Un giro: tutti programmano (le CPU subito, le persone una alla volta), poi si muove insieme.
func _sim_round() -> void:
	var my := race_id
	if not online.is_empty() and not online.get("over", false):
		await _sim_round_online(my)
		return
	game.order = game.race_order()
	sim_progs = {}
	var humans := 0
	for p in game.order:
		if game.racing(p) and not p.ai:
			humans += 1
	for p in game.order.duplicate():
		if my != race_id or game.over:
			return
		if not game.racing(p):
			continue
		cur = p
		pending = []
		sel = -1
		outs = []
		board.destinations = []
		if p.hand.is_empty():
			var c0: int = p.cell
			game.add_dent(p, 1)
			game.record(p, c0, [], [])
			game.log_text = "[b]%s[/b] non ha carte motore: prende un danno" % p.name
			if p.wrecked:
				_refresh()
				await _pause(0.9)
				continue
			game.draw_up(p)
		if p.ai:
			var ch := game.ai_choose(p)
			sim_progs[p.id] = {"pend": ch["pend"], "o": ch["o"]}
			continue
		if humans > 1:
			await _sim_curtain(p)
			if my != race_id:
				return
		board.focus_cell(p.cell)
		phase = "cards"
		_refresh()
		await sim_step
		if my != race_id:
			return
	await _sim_resolve(my)

## Più persone sullo stesso dispositivo: una copertina fra un giocatore e l'altro, così nessuno sbircia.
func _sim_curtain(p, text := "Programma la tua mossa. Gli altri non guardino: le mosse si scoprono quando le navette partono.") -> void:
	cur = p
	phase = "simwait"
	_refresh()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.add_child(UIKit.title("Tocca a %s" % p.name, 48, p.color.lightened(0.15)))
	vb.add_child(UIKit.label(text, 21, UIKit.MUTED))
	var b := UIKit.cta("Sono pronto")
	b.pressed.connect(func():
		_close_modal()
		sim_step.emit())
	vb.add_child(b)
	_modal(vb, 620, true)
	await sim_step

## Tutte le navette si muovono insieme, una casella per volta; poi urti, danni e carte.
func _sim_resolve(my: int) -> void:
	cur = null
	phase = "anim"
	var plan := game.resolve_simultaneous(sim_progs)
	sim_progs = {}
	var lines := []
	for x in plan:
		var p = x["p"]
		if (x["pend"] as Array).is_empty():
			lines.append("[b]%s[/b] resta ferma" % p.name)
		else:
			lines.append("[b]%s[/b]: %s" % [p.name, game.describe(x["pend"], x["o"], game.mat_after(p, x["pend"]))])
		game.commit_play(p, x["pend"])
	game.log_text = "Si parte tutti insieme!"
	board.current_id = -1
	board.destinations = []
	var pts := []
	for x in plan:
		var pth: Array = x["o"]["path"]
		pts.append(course.cells[x["start"]]["pos"])
		for t in pth:
			pts.append(course.cells[t]["pos"])
	board.frame(pts)
	_refresh()
	for x in plan:
		_reveal_on_start(x["p"])
	await _pause(0.3)
	# tutti partono e arrivano insieme: chi ha più caselle da fare va più veloce
	var items := []
	var maxn := 0
	for x in plan:
		var full := [x["start"]]
		full.append_array(x["o"]["path"])
		items.append({"p": x["p"], "full": full, "n": int(x["o"]["n"]), "sap": x["o"]["sap"]})
		maxn = max(maxn, int(x["o"]["n"]) if not (x["o"]["path"] as Array).is_empty() or x["o"]["half"] else 0)
	await _drive(items, maxn * BoardView3D.STEP_T, false)
	if my != race_id:
		return
	var any_fx := false
	for x in plan:
		x["fx"] = _fx_of(x["p"], x["o"])
		if _play_fx(x["fx"]):
			any_fx = true
	if any_fx:
		await _pause(0.6)
	# esiti nell'ordine di gara di inizio giro
	var need := []
	for i in plan.size():
		var x: Dictionary = plan[i]
		game.log_text = ""
		game.last_fx = x["fx"]
		if not x["o"].has("from"):
			x["o"]["from"] = x["start"]
		if game.after_move(x["p"], x["o"]):
			need.append(x["p"])
		game.record(x["p"], x["start"], x["o"]["path"], x["o"].get("sap", []), x["o"].get("gfx", []))
		lines[i] += game.log_text
		await _play_gadget_fx(x["o"].get("gfx", []))
	game.log_text = "  ·  ".join(lines)
	board.redraw()
	_refresh()
	for p in need:
		cur = p
		disc_buf = []
		if online.is_empty() or online.get("over", false):
			phase = "discard"
			_refresh()
		else:
			var ctl := await _ctl(p)
			if my != race_id:
				return
			if ctl == "me":
				phase = "discard"
				_refresh()
			elif ctl == "cpu":
				_do_act({"k": "disc", "v": game.ai_discard_values(p)})
			else:
				phase = "wait"
				_refresh()
				_wait_act("disc")
		await sim_step
		if my != race_id:
			return
	await _pause(0.6)
	if my != race_id:
		return
	await _run_blasts()
	if my != race_id:
		return
	if game.check_round_end():
		_show_results()
	else:
		_begin_round()

# ---------- variante simultanea online (telefoni + schermo condiviso) ----------
## Ogni navetta in gara ha il suo numero di mossa nel giro (sim_base + posizione): ognuno scrive la
## propria programmazione, chi ha creato la stanza quella delle CPU e di chi non risponde.
## Quando ci sono tutte, ogni dispositivo risolve il giro allo stesso modo.
func _sim_round_online(my: int) -> void:
	game.order = game.race_order()
	sim_progs = {}
	sim_racers = []
	for p in game.order.duplicate():
		if not game.racing(p):
			continue
		if p.hand.is_empty():
			var c0: int = p.cell
			game.add_dent(p, 1)
			game.record(p, c0, [], [])
			game.log_text = "[b]%s[/b] non ha carte motore: prende un danno" % p.name
			if p.wrecked:
				continue
			game.draw_up(p)
		sim_racers.append(p)
	sim_base = int(online["n"])
	var code: String = online["code"]
	var mine = null
	for p in sim_racers:
		if _is_mine(p):
			mine = p
	cur = null
	phase = "simwait"
	_refresh()
	if online["role"] == "host":
		for k in sim_racers.size():
			var p = sim_racers[k]
			if p.ai:
				var ch := game.ai_choose(p)
				await _post_prog(sim_base + k, p, ch["pend"], ch["o"])
				if my != race_id:
					return
		_refresh()
	if mine != null and not sim_progs.has(mine.id) and _backlog_at(sim_base + sim_racers.find(mine)).is_empty():
		cur = mine
		pending = []
		sel = -1
		outs = []
		board.destinations = []
		board.focus_cell(mine.cell)
		phase = "cards"
		_refresh()
	var t0 := Time.get_ticks_msec()
	var seen := {}
	var polls := 0
	while true:
		if my != race_id or online.is_empty():
			return
		var missing := 0
		for k in sim_racers.size():
			var p = sim_racers[k]
			if sim_progs.has(p.id):
				continue
			if p == mine and _posting_prog:
				missing += 1
				continue
			var a := _backlog_at(sim_base + k)
			if a.is_empty():
				a = await net.get_act(code, sim_base + k)
				if my != race_id or online.is_empty():
					return
			if sim_progs.has(p.id):
				continue
			if not a.is_empty() and not a.has("_err"):
				sim_progs[p.id] = _prog_from_act(p, a)
				if p == mine and phase in ["cards", "dest"]:
					pending = []
					sel = -1
					outs = []
					board.destinations = []
					cur = null
					phase = "simwait"
					game.log_text = "Eri via: il computer ha programmato al tuo posto."
				_refresh()
				continue
			missing += 1
			# chi ha creato la stanza: se un giocatore tace troppo, programma il computer al suo posto
			if online["role"] == "host" and not p.ai and p != mine and polls % 4 == 0:
				if await _sim_away(p, t0, seen):
					if my != race_id:
						return
					var ch := game.ai_choose(p)
					await _post_prog(sim_base + k, p, ch["pend"], ch["o"])
					if my != race_id:
						return
					_refresh()
		if missing == 0:
			break
		if online.get("catchup", false) and sim_base + sim_racers.size() > (online.get("backlog", []) as Array).size():
			online["catchup"] = false
			_refresh()
		polls += 1
		await _pause(1.2)
	online["n"] = sim_base + sim_racers.size()
	if online.get("catchup", false) and int(online["n"]) >= (online.get("backlog", []) as Array).size():
		online["catchup"] = false
	cur = null
	await _sim_resolve(my)

## Una mossa già registrata (per chi rientra in una gara), oppure {}.
func _backlog_at(n: int) -> Dictionary:
	var bl: Array = online.get("backlog", [])
	return bl[n] if n < bl.size() and bl[n] is Dictionary else {}

## Pubblica la programmazione di p al numero idx; se c'è già (scritta da altri), vale quella.
func _post_prog(idx: int, p, pend: Array, o: Dictionary) -> void:
	var my := race_id
	var a := _move_act(pend, o)
	a["k"] = "prog"
	a["s"] = p.seat
	while true:
		var ok := await net.post_act(online["code"], idx, a)
		if my != race_id or online.is_empty():
			return
		if ok:
			sim_progs[p.id] = {"pend": pend, "o": o}
			return
		var ex := await net.get_act(online["code"], idx)
		if my != race_id or online.is_empty():
			return
		if not ex.is_empty() and not ex.has("_err"):
			sim_progs[p.id] = _prog_from_act(p, ex)
			return
		game.log_text = "Rete non raggiungibile, riprovo… (%s)" % net.last_error
		_refresh()
		await get_tree().create_timer(2.0).timeout
		if my != race_id or online.is_empty():
			return

## Dalla mossa registrata alla programmazione: carte e casella d'arrivo (ricalcolate sulle posizioni di inizio giro).
func _prog_from_act(p, a: Dictionary) -> Dictionary:
	var pend := []
	var cs: Array = a.get("c", [])
	var sl: Array = a.get("sl", [])
	for i in cs.size():
		pend.append({"v": int(cs[i]), "slot": String(sl[i])})
	var cands := game.compute_outs(p, game.mat_after(p, pend))
	if cands.is_empty():
		return {"pend": [], "o": {"end": p.cell, "path": [], "n": 0, "sap": [], "half": false, "crash": "", "dents": 0, "bonus": false}}
	var o: Dictionary = cands[0]
	for c in cands:
		if int(c["end"]) == int(a.get("e", -1)):
			o = c
			break
	return {"pend": pend, "o": o}

## Chi ha creato la stanza controlla se p è ancora collegato (un minuto di silenzio = assente).
func _sim_away(p, t0: int, seen: Dictionary) -> bool:
	if (online["away"] as Dictionary).has(p.seat):
		var st0 := await net.seat(online["code"], p.seat)
		if not st0.is_empty() and not st0.get("away", false):
			online["away"].erase(p.seat)
			return false
		return true
	var st := await net.seat(online["code"], p.seat)
	if st.is_empty():
		return false
	var now := Time.get_ticks_msec()
	var sv = st.get("seen", null)
	if not seen.has(p.seat) or seen[p.seat][0] != sv:
		seen[p.seat] = [sv, now]
	if st.get("away", false) or (now - int(seen[p.seat][1]) > 45000 and now - t0 > 60000):
		await net.set_away(online["code"], p.seat, true)
		online["away"][p.seat] = true
		game.log_text = "[b]%s[/b] non risponde: per ora guida il computer." % p.name
		return true
	return false

# ======================= RENDER =======================
func _refresh() -> void:
	board.current_id = cur.id if cur != null and phase != "over" else -1
	# in verticale la scheda giusta si apre da sola quando cambia la fase
	if phase != _tab_phase:
		_tab_phase = phase
		_side_width()
		var want := "nave" if phase in ["energy", "cards", "discard", "dde"] else "pista"
		if want != port_tab:
			port_tab = want
			_apply_tab()
	if board.cockpit_id >= 0 and phase in ["slots", "dest", "cards", "energy", "over", "menu"]:
		_cockpit_set(-1)
	_sync_gadget_view()
	board.preview = []
	var sig := ""
	if show_paths and cur != null and ((phase == "cards" and pending.size() > 0) or phase == "dde"):
		var m := game.mat_after(cur, pending)
		# tutti i percorsi distinti (non solo uno per casella d'arrivo)
		var seen := {}
		var pts := [course.cells[cur.cell]["pos"]]
		for o in game.compute_outs(cur, m, true):
			var key := str(o["path"])
			if seen.has(key) or seen.size() >= 60:
				continue
			seen[key] = true
			board.preview.append({"path": o["path"], "from": cur.cell, "end": o["end"], "dents": o["dents"], "color": cur.color, "crash": String(o["crash"])})
			pts.append(course.cells[o["end"]]["pos"])
		sig = "%d|%s" % [cur.cell, str(m)]
		if sig != _preview_sig:
			board.frame(pts)
	_preview_sig = sig
	board.redraw()
	_render_top()
	_render_bottom()
	if phase == "replay":
		_replay_bar_update()

func _process(_d: float) -> void:
	if board and _cockpit_overlay and _cockpit_overlay.visible:
		# la cornice dell'abitacolo copre solo la parte di schermo libera dai pannelli
		_cockpit_overlay.offset_right = -board.hud_right
		_cockpit_overlay.offset_top = board.hud_top
		_cockpit_overlay.offset_bottom = -board.hud_bottom
	if board and replay_bar and replay_bar.visible:
		board.hud_top = replay_bar.size.y
		board.hud_bottom = 0.0
		board.hud_right = 0.0
	elif board and top_panel and bottom_panel:
		if layout_mode == "land":
			board.hud_top = 0.0
			board.hud_bottom = 0.0
			board.hud_right = side_panel.size.x
		else:
			board.hud_top = top_panel.size.y
			board.hud_bottom = bottom_panel.size.y
			board.hud_right = 0.0

func _render_top() -> void:
	if game == null or status_box == null:
		return
	UIKit.clear(status_box)
	var live: bool = cur != null and phase not in ["over", "replay"]
	# tasto «Percorsi»: acceso con il colore di chi gioca
	var mine: bool = live and _is_mine(cur)
	paths_btn.disabled = not mine
	paths_btn.set_pressed_no_signal(show_paths)
	var pcol: Color = cur.color if live else UIKit.ACCENT
	UIKit.style_button(paths_btn, pcol if (show_paths and mine) else UIKit.SOFT, Color.WHITE if (show_paths and mine) else UIKit.INK, pcol if mine else UIKit.LINE, 2, 12)
	# 1. ordine di movimento: chi tocca è evidenziato
	var flow := HBoxContainer.new()
	flow.add_theme_constant_override("separation", 4)
	var order := game.race_order()
	var all := order.duplicate()
	for p in game.players:
		if p.wrecked:
			all.append(p)
	for p in all:
		var on: bool = live and p == cur
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", UIKit.box(Color(p.color, 0.85) if on else UIKit.SOFT, 10, p.color if on else Color(p.color, 0.45), 2, 5))
		var t: String = ("KO " if p.wrecked else str(order.find(p) + 1) + " ") + p.name
		var hidden: bool = game.invisible(p) and _viewer() != p and phase != "replay" and phase != "over"
		if hidden:
			t = "? " + p.name
		elif p.dents > 0:
			t += " D%d" % p.dents
		if p.half and not hidden:
			t += "½" if p.dents > 0 else " D½"
		if game.is_finished(p):
			t += " fine"
		var l := UIKit.label(t, 16, Color.WHITE if on else p.color.lightened(0.35))
		l.add_theme_font_override("font", UIKit.font(UIKit.F_BOLD))
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(30, 26)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pc.tooltip_text = t + (" (tu)" if _is_mine(p) else "")
		pc.add_child(l)
		flow.add_child(pc)
	status_box.add_child(flow)
	# 2. che cosa sta succedendo, in un riquadro di altezza fissa
	var at := _action_text()
	var msg := at
	if game.log_text != "":
		msg = (at + "\n" if at != "" else "") + "[color=#94a9c0]" + game.log_text + "[/color]"
	status_box.add_child(_fixed_box(msg, Color("123447"), UIKit.INK, 13, 3.9))
	# 3. i numeri della navetta di turno: sempre lì, anche mentre si scelgono i gadget
	status_box.add_child(_stat_grid())

## Riquadro di testo ad altezza fissa (due righe): il contenuto cambia, l'ingombro no.
func _fixed_box(text: String, bg: Color, col: Color, fsize: int, lines := 2.6) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UIKit.box(bg if text != "" else Color(bg, 0.45), 8, Color(0, 0, 0, 0), 0, 5))
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.scroll_active = false
	r.clip_contents = true
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.custom_minimum_size = Vector2(0, int(fsize * lines))
	r.add_theme_font_size_override("normal_font_size", fsize)
	r.add_theme_font_size_override("bold_font_size", fsize)
	r.add_theme_color_override("default_color", col)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text = text
	pc.add_child(r)
	return pc

func _tile(title: String, value: String, warn := false) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UIKit.box(Color("4a1a1d") if warn else UIKit.SOFT, 8, UIKit.DANGER if warn else Color(0, 0, 0, 0), 2 if warn else 0, 4))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	pc.add_child(v)
	pc.custom_minimum_size = Vector2(40, 0)
	var t := UIKit.label(title, 12, UIKit.MUTED)
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.clip_text = true
	v.add_child(t)
	var val := _big(value, 22, UIKit.DANGER if warn else UIKit.INK)
	v.add_child(val)
	return pc

## Numero o valore grande, con il carattere dei titoli del menu.
func _big(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UIKit.font(UIKit.F_TITLE))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l

## Riga lunga: che cosa c'è davanti (curva, traguardo, salto, tratto fanmade) e quanto manca.
func _info_row(title: String, value: String, warn := false) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UIKit.box(Color("4a1a1d") if warn else UIKit.SOFT, 8, UIKit.DANGER if warn else Color(0, 0, 0, 0), 2 if warn else 0, 4))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	pc.add_child(h)
	var t := UIKit.label(title, 15, UIKit.MUTED)
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(t)
	h.add_child(_big(value, 22, UIKit.DANGER if warn else UIKit.INK))
	return pc

func _stat_grid() -> Control:
	if cur == null or cur.wrecked or cur.cell < 0 or phase in ["over", "replay", "slots", "slotsAI"]:
		# niente navetta di turno: le caselle restano, vuote, così il pannello non cambia forma
		var ph := HBoxContainer.new()
		ph.add_theme_constant_override("separation", 4)
		for tt in ["Velocità", "Deriva", "Bonus", "Curva", "Punti"]:
			ph.add_child(_tile(tt, "—"))
		return ph
	var m := game.mat_after(cur, pending if (phase == "cards" or phase == "dest" or phase == "dde") else [])
	var speed: int = game.effective_speed(cur.cell, m)
	var d: int = game.effective_drift(cur.cell, m)
	var c: Dictionary = course.cells[cur.cell]
	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", 4)
	# tutto in una riga: velocità, deriva, bonus, che cosa c'è davanti, percorsi
	var top := outer
	var sl := course.slope_of(cur.cell)
	var why := []
	if sl != "":
		why.append("salita" if sl == "up" else "discesa")
	if course.wind_speed_of(cur.cell) != 0:
		why.append("tempesta")
	top.add_child(_tile("Velocità" + (" (%s)" % ", ".join(why) if not why.is_empty() else ""), str(speed)))
	top.add_child(_tile("Deriva" + (" (tempesta)" if course.wind_of(cur.cell) != 0 else ""), "0" if d == 0 else "%d %s" % [min(abs(d), speed), "dx" if d > 0 else "sx"]))
	var bonus := "—"
	if d == 0 and m["L"] == m["R"] and cur.moves > 0 and speed > 0:
		bonus = "+%d" % game.rank_of(cur)
	top.add_child(_tile("Bonus", bonus))
	# 2. che cosa c'è davanti: al massimo due righe
	var rows := []
	var nl := course.next_limit(float(c["s"]))
	if not nl.is_empty():
		var dist := int(round((float(nl["s"]) - float(c["s"])) / course.cell_len))
		var lim: int = int(nl["lim"]) + cur.curve_mod
		rows.append(["Curva, limite %d" % lim, "fra %d" % max(dist, 0), speed > lim and dist <= speed])
	else:
		var df := int(round((course.finish_s - float(c["s"])) / course.cell_len))
		rows.append(["Traguardo", ("fra %d" % df) if df > 0 else "passato", false])
	var lp := course.next_leap(float(c["s"]))
	if not lp.is_empty() and (float(lp["s"]) - float(c["s"])) / course.cell_len <= 14:
		var dl := int(round((float(lp["s"]) - float(c["s"])) / course.cell_len))
		rows.append(["Salto, minimo %d" % lp["min"], "fra %d" % max(dl, 0), speed < int(lp["min"]) and dl <= speed])
	var sg := _seg_ahead(cur.cell, max(speed, 1) + 3)
	if not sg.is_empty():
		var when := "qui" if int(sg["dist"]) == 0 else "fra %d" % int(sg["dist"])
		for ft in sg["feats"]:
			var wf := absi(course.wind_of(int(sg["cell"]))) + absi(course.wind_speed_of(int(sg["cell"])))
			var it: Array = {"up": ["Salita: −%d velocità" % SledGame.UP_LOSS], "down": ["Discesa: +1 ogni %d" % SledGame.DOWN_PER],
				"windR": ["Tempesta: deriva +%d a destra" % wf], "windL": ["Tempesta: deriva +%d a sinistra" % wf],
				"windF": ["Tempesta a favore: +%d velocità" % wf], "windC": ["Tempesta contraria: −%d velocità" % wf], "ice": ["Vetro: si scivola"],
				"fresh": ["Sabbia: costa 2"], "hut": ["Officina: ripara metà"], "fork": ["Bivio: scegli il ramo"]}.get(ft, [ft])
			rows.append([it[0], when, false])
	if not rows.is_empty():
		var r0: Array = rows[0]
		var tl := _tile(String(r0[0]).replace("Curva, limite", "Curva"), String(r0[1]).replace("fra ", ""), r0[2])
		tl.tooltip_text = "%s, %s" % [r0[0], r0[1]]
		top.add_child(tl)
	else:
		top.add_child(_tile("Curva", "—"))
	var pts: int = cur.energy - (SledGame.alloc_cost(en_draft) if phase == "energy" else 0)
	var pt := _tile("Punti", str(pts) if game.energy_on and dde == null else "—")
	pt.tooltip_text = "Punti gadget rimasti"
	(pt.get_child(0).get_child(1) as Label).add_theme_color_override("font_color", UIKit.ENERGY if pts > 0 else UIKit.MUTED)
	top.add_child(pt)
	return outer

## Prima tessera con caratteristiche fanmade sulla strada (casella attuale compresa) entro n
## caselle in avanti: distanza ed elenco delle caratteristiche.
func _seg_ahead(start: int, n: int) -> Dictionary:
	var id := start
	for k in n + 1:
		var feats := []
		var sl := course.slope_of(id)
		if sl != "":
			feats.append(sl)
		var w := course.wind_of(id)
		if w != 0:
			feats.append("windR" if w > 0 else "windL")
		var wsp := course.wind_speed_of(id)
		if wsp != 0:
			feats.append("windF" if wsp > 0 else "windC")
		for key in ["ice", "fresh", "hut"]:
			if course.has_mod(id, key):
				feats.append(key)
		if String(course.pieces[int(course.cells[id]["piece"])]["face"].get("type", "")) == "fork":
			feats.append("fork")
		if not feats.is_empty():
			return {"feats": feats, "dist": k, "cell": id}
		var fw: Array = course.cells[id]["fwd"]
		if fw.is_empty():
			break
		id = fw[0]
	return {}

func _action_text() -> String:
	match phase:
		"slots":
			return "Tocca un cerchio sulla pista per scegliere la partenza (4ª e 5ª: carte in più)."
		"slotsAI":
			return "Le navette si schierano…"
		"cards":
			if game.simultaneous and cur != null:
				return "[b]%s[/b], programma la mossa: quando tutti hanno scelto, le navette partono insieme." % cur.name
		"dest":
			return "Tocca sulla pista la casella d'arrivo ([b]−n[/b] danni, [b]+B[/b] bonus)."
		"discard":
			if cur != null:
				return "Scarta [b]%d[/b] carta/e dalla mano." % game.over_hand(cur)
		"ai":
			if cur != null:
				return "[b]%s[/b] (CPU) sta guidando…" % cur.name
		"wait":
			if cur != null:
				var t := "Aspetta: tocca a [b]%s[/b]." % cur.name
				if online.get("catchup", false):
					t = "Riprendo la gara dal punto in cui era…"
				elif online.get("slow", false):
					t += " Sta pensando da più di un minuto."
				return t
		"posting":
			return "Invio la mossa…"
		"simwait":
			if not online.is_empty():
				if _posting_prog:
					return "Invio la tua mossa…"
				return _energy_wait_text() if _in_energy else "Si aspettano le mosse di tutti: quando ognuno ha programmato, le navette partono insieme."
		"replay":
			return "Replay: le navette si muovono insieme."
		"dde":
			if cur != null:
				return "[b]%s[/b], programma i dadi del turno: guida, gadget, accumulo. Poi conferma." % cur.name
		"energy":
			if cur != null:
				return "[b]%s[/b], investi in segreto i punti del turno: te ne restano [b]%d[/b]." % [cur.name, cur.energy]
		"energyAI":
			if cur != null:
				return ("[b]%s[/b] (CPU) programma i dadi…" if dde != null else "[b]%s[/b] (CPU) sceglie i gadget…") % cur.name
	return ""

func _render_bottom() -> void:
	# la console dei dadi vive per tutta la gara: si stacca prima di svuotare il pannello
	if dde_console and dde_console.get_parent():
		dde_console.get_parent().remove_child(dde_console)
	UIKit.clear(bottom_box)
	if game == null:
		return
	match phase:
		"slots", "slotsAI":
			return
		"replay":
			return
		"over":
			bottom_box.add_child(_hint(game.log_text))
			var b := UIKit.button("Classifica", true)
			b.pressed.connect(_show_results)
			bottom_box.add_child(b)
			return
	if tab_btns.has("nave"):
		(tab_btns["nave"] as Button).text = "Navetta e dadi" if dde != null else "Navetta e carte"
	if dde != null:
		if layout_mode != "land" and port_tab == "pista":
			return
		if dde_console == null:
			_dde_bind(false)
		if dde_console:
			bottom_box.add_child(dde_console)
		return
	# telefono in verticale, scheda «pista»: sotto restano solo i comandi che servono sulla pista
	if layout_mode != "land" and port_tab == "pista":
		if phase == "dest":
			var bc := UIKit.button("Cambia carte")
			bc.custom_minimum_size = Vector2(0, 48)
			bc.add_theme_font_size_override("font_size", 18)
			bc.pressed.connect(_back_to_cards)
			bottom_box.add_child(bc)
		return
	if phase == "energy" and cur != null:
		bottom_box.add_child(_energy_panel())
		return
	if phase == "simwait" and not online.is_empty():
		bottom_box.add_child(_sim_ready_row())
		for q in game.players:
			if _is_mine(q) and not q.wrecked:
				bottom_box.add_child(UIKit.label("La tua mano", 15, UIKit.MUTED))
				bottom_box.add_child(_hand(q, false, true))
				break
		return
	if cur == null:
		return
	if cur.wrecked:
		bottom_box.add_child(_hint("[b]%s[/b]: la navetta è distrutta." % cur.name))
		return
	var use_pending := phase == "cards" or phase == "dest"
	var m := game.mat_after(cur, pending if use_pending else [])
	bottom_box.add_child(_mat_row(_mat(m, phase == "cards")))
	if phase in ["ai", "wait", "posting"]:
		var me = null
		for q in game.players:
			if _is_mine(q) and not q.wrecked:
				me = q
				break
		if me != null:
			var tl := UIKit.label("La tua mano", 15, UIKit.MUTED)
			bottom_box.add_child(tl)
			bottom_box.add_child(_hand(me, false, true))
		var hold := Control.new()
		hold.custom_minimum_size = Vector2(0, 44)
		bottom_box.add_child(hold)
		return
	bottom_box.add_child(_hand(cur, phase == "cards" or phase == "discard"))
	if phase == "cards":
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var b1 := UIKit.button("Riprendi le carte")
		b1.custom_minimum_size = Vector2(0, 44)
		b1.add_theme_font_size_override("font_size", 17)
		b1.disabled = pending.is_empty() and sel < 0
		b1.pressed.connect(func():
			pending = []
			sel = -1
			_refresh())
		row.add_child(b1)
		var b2 := UIKit.cta("Programma" if game.simultaneous else "Muovi la navetta")
		b2.custom_minimum_size = Vector2(0, 44)
		b2.add_theme_font_size_override("font_size", 17)
		b2.disabled = pending.is_empty()
		b2.pressed.connect(_confirm)
		row.add_child(b2)
		bottom_box.add_child(row)
	elif phase == "dest":
		var b3 := UIKit.button("Cambia carte")
		b3.custom_minimum_size = Vector2(0, 44)
		b3.add_theme_font_size_override("font_size", 17)
		b3.pressed.connect(_back_to_cards)
		bottom_box.add_child(b3)

## Chi ha già programmato la mossa (✓) e chi no, senza svelare niente.
func _sim_ready_row() -> HFlowContainer:
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 8)
	fl.add_theme_constant_override("v_separation", 6)
	for p in sim_racers:
		var ok: bool = sim_progs.has(p.id)
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UIKit.box(Color(p.color, 0.18) if ok else UIKit.SOFT, 10, p.color, 2, 8))
		var l := UIKit.label(("pronto: " if ok else "attesa: ") + p.name, 20, UIKit.INK if ok else UIKit.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		pc.add_child(l)
		fl.add_child(pc)
	return fl

func _hint(t: String) -> RichTextLabel:
	var r := UIKit.rich(21)
	r.text = t
	return r

func _mat(_m: Dictionary, interactive: bool) -> MatView:
	var mv := MatView.new()
	var pend := []
	if phase == "cards" or phase == "dest":
		for x in pending:
			pend.append({"slot": x["slot"], "v": x["v"]})
	var nave: bool = layout_mode != "land" and port_tab == "nave"
	mv.custom_minimum_size = Vector2(0, 70 if layout_mode == "land" else (get_viewport().get_visible_rect().size.y * 0.34 if nave else 210))
	mv.size_flags_vertical = Control.SIZE_EXPAND_FILL if (layout_mode == "land" or nave) else Control.SIZE_FILL
	mv.slot_tapped.connect(_tap_slot)
	mv.setup.call_deferred(cur, pend, interactive, interactive and sel >= 0)
	return mv

## Plancia a tutta larghezza: mazzo e scarti sono disegnati ai fianchi della navetta.
func _mat_row(mv: MatView) -> Control:
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mv.piles = [cur.deck.size(), cur.discard.size() + cur.used.size()]
	return mv

func _stats(m: Dictionary) -> RichTextLabel:
	var speed: int = m["L"] + m["R"] - m["B"]
	var d: int = m["R"] - m["L"]
	var t := "Velocità [b]%s[/b]" % (str(speed) if speed > 0 else "0, ferma")
	if d != 0:
		t += "   Deriva [b]%d %s[/b]" % [min(abs(d), max(speed, 0)), "a destra" if d > 0 else "a sinistra"]
	elif cur.moves == 0:
		t += "   In equilibrio, bonus dal secondo turno"
	else:
		t += "   In equilibrio, bonus [b]+%d[/b]" % game.rank_of(cur)
	var c: Dictionary = course.cells[cur.cell]
	var nl := course.next_limit(float(c["s"]))
	if not nl.is_empty():
		var dist := int(round((float(nl["s"]) - float(c["s"])) / course.cell_len))
		var lim: int = int(nl["lim"]) + cur.curve_mod
		var warn: bool = speed > lim and dist <= speed
		t += "   %sCurva a [b]%d[/b], limite [b]%d[/b]%s" % ["[color=#c93636]" if warn else "", max(dist, 0), lim, "[/color]" if warn else ""]
	else:
		var dist2 := int(round((course.finish_s - float(c["s"])) / course.cell_len))
		if dist2 > 0:
			t += "   Traguardo a [b]%d[/b]" % dist2
	var lp := course.next_leap(float(c["s"]))
	if not lp.is_empty():
		var dl := int(round((float(lp["s"]) - float(c["s"])) / course.cell_len))
		if dl <= 12:
			var slow: bool = speed < int(lp["min"]) and dl <= speed
			t += "   %sSalto a [b]%d[/b], velocità minima [b]%d[/b]%s" % ["[color=#c93636]" if slow else "", max(dl, 0), lp["min"], "[/color]" if slow else ""]
	t += "   Danni [b]%d/%d[/b]" % [cur.dents, cur.max_dents]
	return _hint(t)

func _hand(p, interactive: bool, small := false) -> Control:
	var land := layout_mode == "land"
	var n: int = p.hand.size() + game.dent_cards(p)
	# le carte occupano tutta la larghezza; il posto è sempre quello di cinque carte, così non si sposta niente
	var w: float = (side_panel.custom_minimum_size.x - 34.0) if land else (get_viewport().get_visible_rect().size.x - 44.0)
	var gap := 4.0
	var cw5: float = (w - gap * 4.0) / 5.0
	var max_h: float = get_viewport().get_visible_rect().size.y * (0.2 if land else 0.24)
	cw5 = min(cw5, max_h / 1.6)
	var cw: float = min(cw5, (w - gap * (max(n, 1) - 1)) / max(n, 1))
	if small:
		cw5 *= 0.62
		cw = min(cw5, cw)
	var csz := Vector2(floor(cw), floor(cw * 1.6))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(gap))
	row.custom_minimum_size = Vector2(0, floor(cw5 * 1.6) + 4)
	for i in p.hand.size():
		var v: int = p.hand[i]
		var cv := CardView.new()
		cv.custom_minimum_size = csz
		cv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var res := interactive and _reserved(i)
		var dis := not interactive
		if interactive and phase == "cards" and not res and pending.size() > 0 and v != pending[0]["v"]:
			dis = true
		cv.setup.call_deferred(v, interactive and sel == i, res, dis, p.seat)
		cv.pressed.connect(_tap_card.bind(i))
		row.add_child(cv)
	for i in game.dent_cards(p):
		var dv := CardView.new()
		dv.custom_minimum_size = csz
		dv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dv.setup.call_deferred(0, false, false, true)
		row.add_child(dv)
	return row


# ======================= GIOCO ONLINE =======================
# Lockstep: la partita è un registro di mosse numerate nel database. Chi deve muovere (o, per la CPU
# e per chi si è scollegato, il dispositivo di chi ha creato la stanza) scrive la mossa; tutti la
# applicano nello stesso ordine. Con lo stesso seme i mazzi sono identici, quindi viaggiano solo
# le scelte: partenza, carte giocate con la casella d'arrivo, carte scartate.

func _net() -> Net:
	if net == null:
		net = Net.new()
		add_child(net)
	return net

## La navetta è guidata da questo dispositivo con una persona davanti?
func _is_mine(p) -> bool:
	if online.is_empty():
		return not p.ai
	return p.seat == int(online["seat"])

## Chi decide la prossima mossa di p: "me" (la persona davanti a questo dispositivo),
## "cpu" (il computer, su questo dispositivo) oppure "wait" (un altro dispositivo).
func _ctl(p) -> String:
	if online.is_empty() or online.get("over", false):
		return "cpu" if p.ai else "me"
	if p.seat == int(online["seat"]):
		return "me"
	if online["role"] != "host":
		return "wait"
	if p.ai:
		return "cpu"
	if (online["away"] as Dictionary).has(p.seat):
		# è rientrato?
		var st := await net.seat(online["code"], p.seat)
		if not st.is_empty() and not st.get("away", false):
			online["away"].erase(p.seat)
			return "wait"
		return "cpu"
	return "wait"

## Pausa delle animazioni; mentre si recuperano le mosse di una partita in corso non si aspetta.
func _pause(t: float) -> void:
	if online.get("catchup", false):
		await get_tree().process_frame
		return
	await get_tree().create_timer(t).timeout

func _move_act(pend: Array, o: Dictionary) -> Dictionary:
	var cs := []
	var sl := []
	for x in pend:
		cs.append(int(x["v"]))
		sl.append(String(x["slot"]))
	return {"k": "move", "c": cs, "sl": sl, "e": int(o["end"])}

## Chi rientra in una partita: le mosse già giocate si applicano subito, una dopo l'altra.
func _take_backlog() -> bool:
	if online.is_empty():
		return false
	var bl: Array = online.get("backlog", [])
	var n := int(online["n"])
	if n < bl.size():
		_apply_act(bl[n])
		return true
	if online.get("catchup", false):
		online["catchup"] = false
		_refresh()
	if _is_mine(cur) and not online.get("over", false):
		_watch_mine()
	return false

## Una mossa decisa su questo dispositivo: online prima si pubblica, poi si applica.
## o: l'esito già calcolato (per non ricalcolarlo); local_done: le carte scartate sono già state tolte.
func _do_act(a: Dictionary, o = null, local_done := false) -> void:
	if online.is_empty() or online.get("over", false):
		_apply_act(a, o, local_done)
		return
	var my := race_id
	a["s"] = cur.seat
	var n := int(online["n"])
	phase = "posting"
	_refresh()
	while true:
		var ok := await net.post_act(online["code"], n, a)
		if my != race_id or online.is_empty():
			return
		if ok:
			break
		# la mossa c'è già (per esempio l'ha giocata il computer mentre eri via) oppure la rete è giù
		var ex := await net.get_act(online["code"], n)
		if my != race_id or online.is_empty():
			return
		if not ex.is_empty() and not ex.has("_err"):
			if local_done:
				_undo_discard()
			pending = []
			sel = -1
			outs = []
			board.destinations = []
			_apply_act(ex)
			return
		game.log_text = "Rete non raggiungibile, riprovo… (%s)" % net.last_error
		_refresh()
		await get_tree().create_timer(2.0).timeout
		if my != race_id or online.is_empty():
			return
	_apply_act(a, o, local_done)

## Applica una mossa (decisa qui o arrivata dal database) alla navetta di turno.
func _apply_act(a: Dictionary, o = null, local_done := false) -> void:
	if not online.is_empty() and not online.get("over", false):
		online["n"] = int(online["n"]) + 1
		if a.has("s") and int(a["s"]) != cur.seat:
			push_warning("Mossa fuori turno: %s (di turno %d)" % [str(a), cur.id])
	match String(a.get("k", "")):
		"slot":
			_take_slot(int(a["v"]))
		"move":
			var pend := []
			var cs: Array = a.get("c", [])
			var sl: Array = a.get("sl", [])
			for i in cs.size():
				pend.append({"v": int(cs[i]), "slot": String(sl[i])})
			if o == null:
				var cands := game.compute_outs(cur, game.mat_after(cur, pend))
				o = cands[0]
				for c in cands:
					if int(c["end"]) == int(a.get("e", -1)):
						o = c
						break
			_apply_choice(pend, o)
		"en":
			var al = a.get("a", {})
			game.apply_alloc(cur, al if al is Dictionary else {})
			ei += 1
			_energy_next()
		"disc":
			if not local_done:
				for v in a.get("v", []):
					var vi := int(v)
					if cur.hand.has(vi):
						cur.hand.erase(vi)
						cur.discard.append(vi)
			disc_buf = []
			if game.simultaneous:
				sim_step.emit()
			else:
				_end_turn()

## Rimette in mano le carte scartate a metà (se nel frattempo la mossa l'ha fatta il computer).
func _undo_discard() -> void:
	for i in disc_buf.size():
		cur.hand.append(cur.discard.pop_back())
	cur.hand.sort()
	disc_buf = []

## Aspetta la mossa di un altro dispositivo. Chi ha creato la stanza controlla anche che il
## giocatore sia ancora collegato: se tace da un minuto, al suo posto guida il computer.
func _wait_act(kind: String) -> void:
	var my := race_id
	var n := int(online["n"])
	var who: int = cur.seat
	var t0 := Time.get_ticks_msec()
	var last_seen = null
	var seen_t := t0
	var polls := 0
	online["slow"] = false
	while my == race_id and not online.is_empty() and int(online["n"]) == n:
		var a := await net.get_act(online["code"], n)
		if my != race_id or online.is_empty() or int(online["n"]) != n:
			return
		if not a.is_empty() and not a.has("_err"):
			online["slow"] = false
			_apply_act(a)
			return
		var now := Time.get_ticks_msec()
		if online["role"] == "host" and not cur.ai and polls % 4 == 0:
			var st := await net.seat(online["code"], who)
			if my != race_id or online.is_empty() or int(online["n"]) != n:
				return
			if not st.is_empty():
				var seen = st.get("seen", null)
				if seen != last_seen:
					last_seen = seen
					seen_t = now
				if st.get("away", false) or (now - seen_t > 45000 and now - t0 > 60000):
					await net.set_away(online["code"], who, true)
					if my != race_id or online.is_empty() or int(online["n"]) != n:
						return
					online["away"][who] = true
					game.log_text = "[b]%s[/b] non risponde: per ora guida il computer." % cur.name
					_substitute(kind)
					return
		var slow := now - t0 > 60000
		if slow != bool(online.get("slow", false)):
			online["slow"] = slow
			_refresh()
		polls += 1
		await get_tree().create_timer(1.2).timeout

## Il computer gioca al posto di un giocatore scollegato (solo sul dispositivo di chi ha creato la stanza).
func _substitute(kind: String) -> void:
	match kind:
		"slot":
			var free := game.free_slots()
			_do_act({"k": "slot", "v": free[0]})
		"move":
			var ch := game.ai_choose(cur)
			_do_act(_move_act(ch["pend"], ch["o"]), ch["o"])
		"disc":
			_do_act({"k": "disc", "v": game.ai_discard_values(cur)})

## Mentre tocca a te: se sei stato via e il computer ha già mosso al tuo posto, la mossa arriva qui.
func _watch_mine() -> void:
	var my := race_id
	var n := int(online["n"])
	while my == race_id and not online.is_empty() and int(online["n"]) == n:
		await get_tree().create_timer(3.0).timeout
		if my != race_id or online.is_empty() or int(online["n"]) != n or phase == "posting":
			return
		var a := await net.get_act(online["code"], n)
		if my != race_id or online.is_empty() or int(online["n"]) != n or phase == "posting":
			return
		if not a.is_empty() and not a.has("_err"):
			if phase == "discard":
				_undo_discard()
			pending = []
			sel = -1
			outs = []
			board.destinations = []
			game.log_text = "Eri via: il computer ha mosso al tuo posto."
			_apply_act(a)
			return

## Segnale di presenza per chi ha creato la stanza, ogni 5 secondi.
func _heartbeat(my: int) -> void:
	while my == race_id and not online.is_empty() and not online.get("over", false):
		net.heartbeat(online["code"], int(online["seat"]))
		await get_tree().create_timer(5.0).timeout

# ---------- menu online ----------
func _line_edit(ph: String, maxlen: int) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = ph
	le.max_length = maxlen
	le.custom_minimum_size = Vector2(0, 56)
	le.add_theme_font_size_override("font_size", 22)
	le.add_theme_stylebox_override("normal", UIKit.box(UIKit.SOFT, 12, UIKit.LINE, 2, 12))
	le.add_theme_stylebox_override("focus", UIKit.box(UIKit.SOFT.lightened(0.06), 12, UIKit.ACCENT, 2, 12))
	le.add_theme_color_override("font_color", UIKit.INK)
	le.add_theme_color_override("font_placeholder_color", UIKit.MUTED)
	UIKit.touch_text(le, ph.capitalize())
	return le

func _on_text(t: String) -> void:
	if is_instance_valid(_on_lbl):
		_on_lbl.text = t

func _toast(t: String) -> void:
	_on_text(t)
	push_warning(t)

func _player_name() -> String:
	return _on_name.text.strip_edges() if is_instance_valid(_on_name) else ""

func _menu_start_pressed() -> void:
	if _remote_seats().is_empty():
		start_game()
	else:
		_online_create_from_menu()

func _seats_text(room: Dictionary) -> String:
	var seats := Net._as_dict(room.get("seats", {}))
	var parts := []
	for idx in room.get("open", []):
		var k := str(int(idx))
		var who := str(seats[k].get("name", "?")) if seats.has(k) and seats[k] is Dictionary else "libero"
		parts.append("%s: %s" % [SledGame.NAMES[int(idx)], who])
	return ", ".join(parts)

## Crea la stanza con i posti «Online» e «Telefono». Se c'è un solo «Umano» questo schermo gioca con quella
## navetta; senza «Umano» mostra solo la pista (schermo condiviso) e tutti giocano da lontano.
func _online_create_from_menu() -> void:
	if _is_tour():
		_on_text("Il Gran Tour è solo per le partite su questo dispositivo: scegli una pista singola.")
		return
	var humans := []
	for i in setup_on.size():
		if _seat_kind(i) == "human":
			humans.append(i)
	if humans.size() > 1:
		_on_text("In una stanza online questo schermo guida una sola navetta: lascia «Umano» a una e metti le altre su «Online» o «Telefono».")
		return
	var table := humans.is_empty()
	var nm := _player_name()
	if nm == "" and not table:
		_on_text("Scrivi il tuo nome (scheda «Partita»).")
		if not _wide():
			_race_step("game")
		return
	var seats: Array = humans + _remote_seats()
	_on_text("Creo la stanza…")
	var code := await _net().create_room(nm if nm != "" else "Schermo", seats, table, "" if table else ShipBuild.to_json(_my_ship(seats[0])))
	if code == "":
		_on_text("Non riesco a creare la stanza.\n%s" % net.last_error)
		return
	var seat: int = -1 if table else seats[0]
	online = {"role": "host", "code": code, "seat": seat, "table": table, "n": 0, "away": {}, "lobby": true}
	net.remember_room(code, seat)
	if nm != "":
		net._save({"name": nm})
	_table_lobby(code)

## Indirizzo del gioco con il codice della stanza: il telefono che lo apre entra direttamente.
func _join_url(code: String) -> String:
	var base := "https://tannoiser2.github.io/Ion-Tails/"
	if OS.has_feature("web"):
		var b = JavaScriptBridge.eval("location.origin + location.pathname")
		if b != null and str(b).begins_with("http"):
			base = str(b)
	return base + "?r=" + code

## Sala d'attesa di chi ha creato la stanza: codice grande, QR e posti.
func _table_lobby(code: String) -> void:
	var wide := _wide()
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	var cancel := func():
		online = {}
		net.remember_room("")
		show_race_setup()
	root.add_child(_page_header("Sala d'attesa", cancel, "Annulla"))
	var scr := ScrollContainer.new()
	scr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scr)
	var body: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scr.add_child(body)
	var cl := _card()
	cl.size_flags_vertical = Control.SIZE_EXPAND_FILL if wide else Control.SIZE_SHRINK_BEGIN
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	cl.add_child(left)
	left.add_child(UIKit.label("Inquadra il QR col telefono, oppure apri", 19, UIKit.MUTED))
	var url := _join_url(code)
	var ul := UIKit.label(url.replace("https://", ""), 19, UIKit.HEAD)
	left.add_child(ul)
	left.add_child(UIKit.label("e scrivi il codice della stanza:", 19, UIKit.MUTED))
	var cdl := UIKit.title(code, 92)
	left.add_child(cdl)
	var seats_box := VBoxContainer.new()
	seats_box.add_theme_constant_override("separation", 6)
	left.add_child(UIKit.heading("Giocatori"))
	left.add_child(seats_box)
	var info := UIKit.label("Le navette senza giocatore le guida il computer. Movimento: %s." % ("simultaneo" if sim_variant else "a turni"), 17, UIKit.MUTED)
	left.add_child(info)
	var bs := UIKit.cta("Inizia la gara")
	bs.custom_minimum_size = Vector2(0, 60)
	bs.pressed.connect(_online_start)
	left.add_child(bs)
	body.add_child(cl)
	var q := QR.make(url)
	if q != null:
		var cr := _card()
		cr.size_flags_vertical = Control.SIZE_EXPAND_FILL if wide else Control.SIZE_SHRINK_BEGIN
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(q.image(10))
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(380, 380)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var cc := CenterContainer.new()
		cc.add_child(tr)
		cr.add_child(cc)
		body.add_child(cr)
	_page(root, "lobby")
	_on_lbl = info
	while online.get("code", "") == code and online.get("lobby", false):
		var room := await net.room(code)
		if online.get("code", "") != code or not online.get("lobby", false) or not is_instance_valid(seats_box):
			return
		UIKit.clear(seats_box)
		var st := Net._as_dict(room.get("seats", {}))
		for idx in room.get("open", []):
			var i := int(idx)
			var r := HBoxContainer.new()
			r.add_theme_constant_override("separation", 10)
			var dot := ColorRect.new()
			dot.color = SledGame.COLORS[i]
			dot.custom_minimum_size = Vector2(22, 22)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r.add_child(dot)
			var k := str(i)
			var how := " (telefono)" if _seat_kind(i) == "phone" else ""
			var who := str(st[k].get("name", "?")) if st.has(k) and st[k] is Dictionary else "libero (guida il computer)" + how
			var wl := UIKit.label("%s: %s" % [SledGame.NAMES[i], who], 22, UIKit.INK if st.has(k) else UIKit.MUTED)
			wl.autowrap_mode = TextServer.AUTOWRAP_OFF
			r.add_child(wl)
			seats_box.add_child(r)
		await get_tree().create_timer(2.0).timeout

## Telefono aperto dal QR (?r=CODICE): nome, colore e via, senza il menu completo.
func _phone_join(code: String) -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.add_child(UIKit.title("Ion Tails", 50))
	vb.add_child(UIKit.label("Stanza %s" % code, 26, UIKit.INK))
	var ses := _net().load_session()
	_on_name = _line_edit("il tuo nome", 20)
	_on_name.text = str(ses.get("name", ""))
	vb.add_child(_on_name)
	_on_code = LineEdit.new()
	_on_code.text = code
	_on_code.visible = false
	vb.add_child(_on_code)
	# la navetta dell'officina (di serie, modelli pronti o salvate su questo telefono)
	vb.add_child(UIKit.label("La tua navetta:", 19, UIKit.MUTED))
	var ob := OptionButton.new()
	UIKit.style_option(ob)
	ob.add_theme_font_size_override("font_size", 20)
	ob.custom_minimum_size = Vector2(0, 54)
	ob.get_popup().add_theme_font_size_override("font_size", 24)
	var ch := _ship_choices()
	for k in ch.size():
		ob.add_item(str(ch[k]["name"]), k)
		if not _phone_ship.is_empty() and str(_phone_ship.get("name", "")) == str(ch[k]["name"]):
			ob.select(k)
	ob.item_selected.connect(func(k: int):
		_phone_ship = {} if k == 0 else (ch[k] as Dictionary).duplicate(true))
	vb.add_child(ob)
	vb.add_child(UIKit.label("Scegli il colore:", 19, UIKit.MUTED))
	var colors := VBoxContainer.new()
	colors.add_theme_constant_override("separation", 8)
	vb.add_child(colors)
	_on_lbl = UIKit.label("Cerco la stanza…", 18, UIKit.MUTED)
	vb.add_child(_on_lbl)
	var bm := UIKit.button("Vai al menu")
	bm.pressed.connect(func():
		online = {}
		show_menu())
	vb.add_child(bm)
	_modal(vb, 560, true)
	if not await net.sign_in():
		_on_text("Rete non raggiungibile: %s" % net.last_error)
		return
	var room := await net.room(code)
	if room.is_empty():
		_on_text("La stanza %s non esiste (o è chiusa)." % code)
		return
	var st := Net._as_dict(room.get("seats", {}))
	for k in st:
		if st[k] is Dictionary and st[k].get("uid", "") == net.uid:
			_on_text("Rientro nella stanza…")
			_online_join()
			return
	var any := false
	for idx in room.get("open", []):
		var i := int(idx)
		if st.has(str(i)):
			continue
		any = true
		var b := UIKit.button(SledGame.NAMES[i])
		b.custom_minimum_size = Vector2(0, 60)
		UIKit.style_button(b, SledGame.COLORS[i], Color.WHITE, SledGame.COLORS[i].darkened(0.3), 2, 14, 4)
		b.pressed.connect(func():
			_join_want = i
			_online_join())
		colors.add_child(b)
	_on_text("" if any else ("La gara è già partita." if room.get("status", "") != "lobby" else "Non ci sono navette libere."))

func _online_join() -> void:
	var code := _on_code.text.strip_edges().to_upper() if is_instance_valid(_on_code) else ""
	var nm := _player_name()
	if nm == "" or code.length() != 4:
		_on_text("Scrivi il tuo nome e il codice di 4 lettere.")
		return
	if not online.is_empty() and online.get("code", "") == code:
		return
	_on_text("Entro nella stanza %s…" % code)
	var seat := await _net().join_room(code, nm, _join_want, ShipBuild.to_json(_my_ship(_join_want)))
	if seat == -3:
		# lo schermo condiviso che aveva creato la stanza la riapre
		var rm: Dictionary = net.last_room
		online = {"role": "host", "code": code, "seat": -1, "table": true, "n": 0, "away": {}, "lobby": true}
		net.remember_room(code, -1)
		if rm.get("status", "") == "playing" and rm.has("game"):
			_online_begin(rm["game"], true)
		else:
			_table_lobby(code)
		return
	if seat == -2:
		_on_text("Stanza %s non trovata, oppure la gara è già partita.%s" % [code, ("\n" + net.last_error) if net.last_error != "" else ""])
		return
	if seat == -1:
		_on_text("Nella stanza %s non ci sono posti liberi." % code)
		return
	var room: Dictionary = net.last_room
	online = {"role": "host" if room.get("host", "") == net.uid else "guest", "code": code, "seat": seat, "n": 0, "away": {}, "lobby": true}
	net.remember_room(code, seat)
	net._save({"name": nm})
	if room.get("status", "") == "playing" and room.has("game"):
		_on_text("Rientro nella gara della stanza %s…" % code)
		_online_begin(room["game"], true)
		return
	if online["role"] == "host":
		_table_lobby(code)
		return
	_online_lobby_poll(code)

func _online_lobby_poll(code: String) -> void:
	while online.get("code", "") == code and online.get("lobby", false):
		var room := await net.room(code)
		if online.get("code", "") != code or not online.get("lobby", false):
			return
		if room.is_empty():
			_on_text("La stanza %s non esiste più." % code)
			online = {}
			return
		# la navetta scelta nel menu arriva agli altri (anche se la si cambia nella sala d'attesa)
		var myseat := int(online.get("seat", -1))
		if myseat >= 0:
			var js := ShipBuild.to_json(_my_ship(myseat))
			var seats_now := Net._as_dict(room.get("seats", {}))
			var st = seats_now.get(str(myseat), {})
			if st is Dictionary and str(st.get("ship", "")) != js and online.get("ship_try", "") != js:
				online["ship_try"] = js
				net.set_seat_ship(code, myseat, js)
		if online["role"] == "host":
			_on_text("Stanza [ %s ]: dai il codice ai tuoi amici.\nPosti: %s.\nQuando ci siete tutti premi «Inizia la gara»: i posti liberi li guida la CPU." % [code, _seats_text(room)])
		else:
			if room.get("status", "") == "playing" and room.has("game"):
				_online_begin(room["game"], false)
				return
			_on_text("Sei nella stanza [ %s ] con la navetta %s.\nPosti: %s.\nAspetta che chi l'ha creata avvii la gara." % [code, SledGame.NAMES[int(online["seat"])], _seats_text(room)])
		await get_tree().create_timer(2.0).timeout

## Chi ha creato la stanza avvia la gara: percorso, seme e navette valgono per tutti.
func _online_start() -> void:
	var code: String = online["code"]
	var def := Course.randomize_def(_menu_course_def())
	if (def.get("pieces", []) as Array).is_empty():
		_on_text("Scegli un percorso valido.")
		return
	var room := await net.room(code)
	if room.is_empty():
		_on_text("La stanza %s non esiste più." % code)
		online = {}
		return
	var seats := Net._as_dict(room.get("seats", {}))
	if not online.get("table", false) and (not setup_on[int(online["seat"])] or not seats.has(str(int(online["seat"])))):
		_on_text("Hai cambiato le navette dopo aver creato la stanza: creane una nuova.")
		return
	var ai := []
	var names := {}
	var ships := {}
	for i in setup_on.size():
		var k := str(i)
		if not setup_on[i]:
			ai.append(-1)
		elif seats.has(k) and seats[k] is Dictionary:
			ai.append(0)
			names[k] = str(seats[k].get("name", ""))
			if str(seats[k].get("ship", "")) != "":
				ships[k] = str(seats[k]["ship"])
		else:
			ai.append(1)
			if not (setup_ship[i] as Dictionary).is_empty():
				ships[k] = ShipBuild.to_json(setup_ship[i])
	var g := {"seed": 1 + randi() % 2000000000, "def": JSON.stringify(def), "ai": ai, "names": names, "sim": sim_variant, "ships": ships}
	if not await net.start_room(code, g):
		_on_text("Non riesco ad avviare la gara (%s)." % net.last_error)
		return
	_online_begin(g, false)

## Avvio della gara online (per tutti), oppure rientro in una gara già iniziata.
func _online_begin(g: Dictionary, rejoin: bool) -> void:
	online["lobby"] = false
	online["n"] = 0
	online["away"] = {}
	online["over"] = false
	online["sim"] = bool(g.get("sim", false))
	var backlog: Array = []
	if rejoin:
		backlog = await net.get_acts(online["code"])
		if int(online["seat"]) >= 0:
			net.set_away(online["code"], int(online["seat"]), false)
	online["backlog"] = backlog
	online["catchup"] = not backlog.is_empty()
	var def = JSON.parse_string(str(g.get("def", ""))) if g.get("def") is String else g.get("def", {})
	var ai := []
	for x in g.get("ai", []):
		ai.append(x if x is bool else int(x))
	var names: Dictionary = g.get("names", {}) if g.get("names") is Dictionary else Net._as_dict(g.get("names", {}))
	var ships := {}
	var gs: Dictionary = g.get("ships", {}) if g.get("ships") is Dictionary else Net._as_dict(g.get("ships", {}))
	for k in gs:
		ships[str(k)] = ShipBuild.from_json(str(gs[k]))
	_begin_race(def if def is Dictionary else {}, ai, int(g.get("seed", 1)), names, ships)
	if online["role"] != "host" and int(online["seat"]) >= 0:
		_heartbeat(race_id)


# ---------- Ion Tails: pannelli dell'energia ----------
func _energy_panel() -> VBoxContainer:
	var big: bool = layout_mode != "land"          # telefono in verticale: tasti grandi
	var low: bool = _is_landscape() and get_viewport().get_visible_rect().size.y < 860
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	var cost := SledGame.alloc_cost(en_draft)
	var left: int = cur.energy - cost
	# intestazione: punti rimasti in grande e conto alla rovescia
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(_gadget_img("punti", 40 if big else 34))
	var nb := _big(str(left), 44 if big else 38, UIKit.ENERGY if left > 0 else UIKit.MUTED)
	nb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(nb)
	var shn := str(cur.ship.get("name", ""))
	var ll := UIKit.label("punti\ndi %d" % cur.energy + ("   «%s»" % shn if shn != "" and shn != "Di serie" else ""), 13, UIKit.MUTED)
	ll.autowrap_mode = TextServer.AUTOWRAP_OFF
	ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ll.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ll)
	_en_clock_lbl = UIKit.label("", 24, UIKit.HEAD)
	_en_clock_lbl.add_theme_font_override("font", UIKit.font(UIKit.F_TITLE))
	_en_clock_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_en_clock_lbl.custom_minimum_size = Vector2(70, 0)
	_en_clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_en_clock_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if en_deadline > 0:
		_en_clock_lbl.text = "%d s" % max(0, int(ceil((en_deadline - Time.get_ticks_msec()) / 1000.0)))
	head.add_child(_en_clock_lbl)
	v.add_child(head)
	# tre gruppi ben separati: attacchi, difese, movimento
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 4)
	gv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(gv)
	for ci in SledGame.CATEGORIES.size():
		var cat: String = SledGame.CATEGORIES[ci]
		var grp := VBoxContainer.new()
		grp.add_theme_constant_override("separation", 4)
		grp.add_child(GadgetBar.make(cat, 30.0 if big else 24.0))
		if cat == "Attacchi" and SledGame.level(en_draft, "sn") > 0:
			var hd := HFlowContainer.new()
			hd.add_theme_constant_override("h_separation", 8)
			hd.add_theme_constant_override("v_separation", 4)
			_sniper_targets(hd, big)
			grp.add_child(hd)
		var nk := 0
		# due gadget per riga: un solo token per gadget, ogni tocco alza il livello (1, 2, 3, poi 0)
		var gr := GridContainer.new()
		gr.columns = _gadget_cols(big)
		gr.add_theme_constant_override("h_separation", 2)
		gr.add_theme_constant_override("v_separation", 0)
		gr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grp.add_child(gr)
		for k in SledGame.GADGET_ORDER:
			if String(SledGame.GADGETS[k][1]) != cat or not cur.mounted.has(k):
				continue
			nk += 1
			gr.add_child(_gadget_row(k, left, big, false))
		if nk == 0:
			var nl := UIKit.label("Nessun gadget montato", 14, UIKit.MUTED)
			nl.autowrap_mode = TextServer.AUTOWRAP_OFF
			grp.add_child(nl)
		var gp := PanelContainer.new()
		var gcol: Color = [Color("ff6a5a"), Color("4fb8ff"), Color("6fe3c8")][ci]
		gp.add_theme_stylebox_override("panel", UIKit.box(Color(gcol, 0.06), 10, Color(gcol, 0.35), 1, 3))
		gp.add_child(grp)
		gv.add_child(gp)
		if ci < SledGame.CATEGORIES.size() - 1:
			var sp := Control.new()
			sp.custom_minimum_size = Vector2(0, 4 if low else 8)
			gv.add_child(sp)
	if en_info != "" and not low:
		v.add_child(_fixed_box(en_info, UIKit.SOFT, UIKit.MUTED, 13))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	v.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var b1 := UIKit.button("Azzera")
	b1.custom_minimum_size = Vector2(0, 52 if big else 42)
	b1.add_theme_font_size_override("font_size", 18)
	b1.disabled = en_draft.is_empty()
	b1.pressed.connect(func():
		en_draft = {}
		en_info = ""
		_refresh())
	row.add_child(b1)
	var b2 := UIKit.cta("Conferma" if cost > 0 else "Nessun gadget")
	b2.custom_minimum_size = Vector2(0, 52 if big else 42)
	b2.add_theme_font_size_override("font_size", 19)
	b2.pressed.connect(_energy_confirm)
	row.add_child(b2)
	v.add_child(row)
	# la larghezza vera del pannello si conosce solo dopo il layout: controlla poco dopo e, se serve, ridisegna con quella
	if not _gl_retry:
		_gl_retry = true
		get_tree().create_timer(0.08).timeout.connect(func():
			_gl_retry = false
			if phase == "energy" and bottom_box != null and is_instance_valid(bottom_box) and absf(bottom_box.size.x - 26.0 - _gl_w) > 6.0:
				_refresh())
	return v

## Altezza del token nel pannello: il più grande che lo spazio sotto lo schermo permette
## (due gadget per riga).
## Per 3, 4 o 5 colonne calcola il token più grande che sta in larghezza e in altezza (senza scorrimento) e sceglie il migliore.
const GTOK := 4.0
var _gl_w := 0.0
var _gl_retry := false

func _gadget_layout(big: bool) -> Array:
	var vh: float = get_viewport().get_visible_rect().size.y
	var w: float = bottom_box.size.x - 26.0 if bottom_box != null and bottom_box.size.x > 200.0 else (vh * 0.7 if big else 500.0)
	var counts: Array = []
	for cat in SledGame.CATEGORIES:
		var n := 0
		for k in cur.mounted:
			if String(SledGame.GADGETS[k][1]) == cat:
				n += 1
		counts.append(n)
	_gl_w = w
	var best_th := 0.0
	var best_c := 3
	for cols in [3]:
		var rows := 0
		for n in counts:
			rows += int(ceil(float(n) / float(cols)))
		var th_w: float = (w - 2.0 * float(cols - 1)) / float(cols) / GTOK
		var th_h: float = (vh - (720.0 if big else 560.0)) / maxf(1.0, float(rows)) - _gadget_ah(big) - 10.0
		var th: float = minf(th_w, th_h)
		if th > best_th + 0.5:
			best_th = th
			best_c = cols
	return [best_c, clampf(best_th, 30.0, 150.0)]

func _gadget_h(big: bool, _compact: bool) -> float:
	return float(_gadget_layout(big)[1])

func _gadget_cols(big: bool) -> int:
	return int(_gadget_layout(big)[0])

func _gadget_ah(big: bool) -> float:
	return 22.0 if big else 17.0

## Un solo token per gadget: ogni tocco alza di uno il livello (1, 2, 3) e dopo il 3 torna a 0.
## Sotto il token tre posti per le frecce (sinistra, centro, destra): una in più a ogni livello.
func _gadget_row(k: String, left: int, big := false, compact := false) -> Control:
	var cur_lv := SledGame.level(en_draft, k)
	var th: float = _gadget_h(big, compact)
	var ah: float = _gadget_ah(big)
	var tile := VBoxContainer.new()
	tile.add_theme_constant_override("separation", 2)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := Button.new()
	b.custom_minimum_size = Vector2(th * GTOK, th)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.disabled = cur_lv == 0 and left < 1
	b.tooltip_text = "%s: %s" % [SledGame.gadget_name(k), SledGame.GADGETS[k][2]]
	var empty := StyleBoxEmpty.new()
	for sn in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(sn, empty)
	var t := TextureRect.new()
	t.texture = _gadget_tex(k)
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var on := cur_lv > 0
	t.modulate = Color(1.12, 1.12, 1.12, 1) if on else (Color(0.4, 0.42, 0.48, 0.55) if b.disabled else Color(0.62, 0.65, 0.72, 1))
	b.add_child(t)
	tile.add_child(b)
	var ar := HBoxContainer.new()
	ar.add_theme_constant_override("separation", 2)
	ar.custom_minimum_size = Vector2(th * GTOK, ah)
	ar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		var slot := Control.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.custom_minimum_size = Vector2(0, ah)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if i < cur_lv:
			var a1 := ArrowTag.new()
			a1.setup("", UIKit.ENERGY, true, 10.0, ah, false)
			a1.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			a1.offset_left = 3
			a1.offset_right = -3
			slot.add_child(a1)
		ar.add_child(slot)
	tile.add_child(ar)
	# spazio sotto le frecce: così è chiaro a quale gadget appartengono
	var tg := Control.new()
	tg.custom_minimum_size = Vector2(0, 10)
	tg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(tg)
	b.pressed.connect(func():
		var nxt := cur_lv + 1
		if nxt > SledGame.max_level(k) or nxt - cur_lv > left:
			nxt = 0
		if nxt == 0:
			en_draft.erase(k)
			if k == "sn":
				en_draft.erase("snt")
			en_info = ""
		else:
			en_draft[k] = nxt
			if k == "sn" and not en_draft.has("snt"):
				for q in game.race_order():
					if q != cur and not game.invisible(q):
						en_draft["snt"] = q.id
						break
			en_info = "[b]%s %d[/b]: %s." % [SledGame.gadget_name(k), nxt, SledGame.GADGETS[k][2]]
		_refresh())
	return tile

## Bersaglio del cecchino: una freccia per navetta in gara, accanto al titolo «Attacchi».
func _sniper_targets(parent: Control, big := false) -> void:
	var t := int(en_draft.get("snt", -1))
	for q in game.race_order():
		if q == cur or game.invisible(q):
			continue
		var on: bool = q.id == t
		var txt := "sul %s" % String(SledGame.NAMES[q.seat])
		var f: Font = UIKit.font(UIKit.F_BOLD)
		var fs := 17 if big else 12
		var w: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + (44.0 if big else 30.0)
		var tag := ArrowTag.new()
		tag.setup(txt, q.color, on, w, 36.0 if big else 22.0)
		tag.font_px = fs
		tag.filled = on
		var qid: int = q.id
		tag.pressed.connect(func():
			en_draft["snt"] = qid
			_refresh())
		parent.add_child(tag)

# ---------- Ion Tails: gadget visibili ----------
var _in_energy := false

## Chi guarda lo schermo: la navetta di questo dispositivo online, la persona di turno, oppure
## l'unica persona in gara contro le CPU. null = nessuno (tutte CPU o schermo condiviso).
func _viewer():
	if game == null:
		return null
	if not online.is_empty():
		for p in game.players:
			if p.seat == int(online.get("seat", -1)):
				return p
		return null
	if cur != null and not cur.ai:
		return cur
	var hs := []
	for p in game.players:
		if not p.ai:
			hs.append(p)
	return hs[0] if hs.size() == 1 else null

func _sync_gadget_view() -> void:
	if game == null or board == null:
		return
	board.show_al = false     # i gadget sono segreti: si vedono solo quando agiscono
	var v = _viewer()
	var cells := []
	if v != null:
		for c in game.mines:
			if game.sees_mine(v, int(c)):
				cells.append(int(c))
	board.mine_cells = cells
	board.viewer_id = v.id if v != null else -1

## Effetti dei gadget dopo una mossa: colpi dei cecchini, mine, fumo, EMP, arpione.
func _play_gadget_fx(gfx: Array) -> void:
	if gfx.is_empty() or online.get("catchup", false):
		board.redraw()
		return
	for g in gfx:
		match String(g.get("k", "")):
			"laser":
				board.laser_fx(int(g["pid"]), String(g["res"]))
				await _pause(0.55)
			"mine":
				board.explosion_fx(int(g["cell"]))
				await _pause(0.5)
			"emp":
				board.emp_fx(int(g["cell"]))
				if g.has("pid"):
					board.popup(board.ship_pos(int(g["pid"])), "IMPULSO EMP", board.C_BLOCK)
				await _pause(0.45)
			"pop":
				board.popup(board.ship_pos(int(g["pid"])), String(g["t"]), _pop_col(String(g.get("c", ""))))
			"sand":
				board.redraw()
				board.popup(board.ship_pos(int(g["pid"])), "SCIA DI SABBIA", board.C_GOOD)
			"hook":
				pass    # l'arpione si vede già a inizio turno (nel replay sì, all'inizio della corsa)
			"boost":
				board.boost_fx(int(g["pid"]), int(g.get("lv", 1)))
			"ghost":
				board.ghost_fx(int(g["pid"]), int(g["cell"]))
			"burst":
				board.burst_fx(int(g["pid"]), g.get("shots", []))
			"bounce":
				board.bounce_fx(int(g["pid"]), int(g.get("cell", -1)), g.get("dir", Vector2.ZERO))
			"missile":
				await board.missile_fx(g.get("cells", []), String(g.get("res", "")), int(g.get("pid", -1)), g.get("defl", []))
			"blast":
				board.blast_fx(int(g["pid"]), int(g["to"]), bool(g.get("crash", false)), int(g.get("n", 1)))
				await _pause(0.4)
	_sync_gadget_view()
	board.redraw()

## Online: chi ha già scelto i gadget e chi manca.
func _energy_wait_text() -> String:
	var done := []
	var miss := []
	for p in energy_list:
		(done if en_done.has(p.id) else miss).append(p.name)
	if miss.is_empty():
		return "Tutti hanno scelto: si parte!"
	return "Scelta dei gadget in segreto. Mancano: [b]%s[/b]%s" % [", ".join(miss), ("; pronti: " + ", ".join(done)) if not done.is_empty() else ""]

## Un effetto di gadget nel replay (senza attese): restituisce le mine aggiornate.
func _replay_gfx(g: Dictionary, mines_now: Dictionary) -> Dictionary:
	match String(g.get("k", "")):
		"laser":
			board.laser_fx(int(g["pid"]), String(g["res"]))
		"mine":
			mines_now.erase(int(g["cell"]))
			board.explosion_fx(int(g["cell"]))
		"drop":
			mines_now[int(g["cell"])] = true
		"missile":
			board.missile_fx(g.get("cells", []), String(g.get("res", "")), int(g.get("pid", -1)), g.get("defl", []))
		"blast":
			board.blast_fx(int(g["pid"]), int(g["to"]), bool(g.get("crash", false)), int(g.get("n", 1)))
		"hook":
			board.hook_fx(int(g["pid"]), int(g["to"]), int(g.get("lv", 1)), true)
		"boost":
			board.boost_fx(int(g["pid"]), int(g.get("lv", 1)))
		"ghost":
			board.ghost_fx(int(g["pid"]), int(g["cell"]))
		"burst":
			board.burst_fx(int(g["pid"]), g.get("shots", []))
		"bounce":
			board.bounce_fx(int(g["pid"]), int(g.get("cell", -1)), g.get("dir", Vector2.ZERO))
		"emp":
			board.emp_fx(int(g["cell"]))
		"pop":
			board.popup(board.ship_pos(int(g["pid"])), String(g["t"]), _pop_col(String(g.get("c", ""))))
		"sand":
			board.popup(board.ship_pos(int(g["pid"])), "SCIA DI SABBIA", board.C_GOOD)
	if String(g.get("k", "")) in ["mine", "drop"]:
		board.mine_cells = mines_now.keys()
		board.redraw()
	return mines_now

func _pop_col(c: String) -> Color:
	match c:
		"good": return board.C_GOOD
		"block": return board.C_BLOCK
		"hit": return board.C_HIT
	return board.C_MISS

# ---------- token grafici dei gadget ----------
static var _gtex := {}
func _gadget_tex(k: String) -> Texture2D:
	if not _gtex.has(k):
		var p := "res://assets/gadgets/%s.webp" % k
		_gtex[k] = load(p) if ResourceLoader.exists(p) else null
	return _gtex[k]

## Riquadro grafico (intestazioni e categorie) alto h, allineato a sinistra.
func _gadget_img(k: String, h: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = _gadget_tex(k)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	var tex := t.texture
	var w: float = float(h) * (float(tex.get_width()) / float(tex.get_height())) if tex else 120.0
	t.custom_minimum_size = Vector2(w, h)
	t.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t

## Alla partenza della mossa lo scudo si accende e si vede da tutti.
func _reveal_on_start(p) -> void:
	if game.level(p.al, "sh") > 0 and not board.shield_ids.has(p.id):
		board.shield_ids[p.id] = true
		if not online.get("catchup", false) and not (game.invisible(p) and _viewer() != p):
			board.popup(board.ship_pos(p.id), "SCUDO ATTIVO", Color("6fe3ff"))
		board.redraw()

## Mostra la scheda scelta (solo in verticale): «nave» riempie lo schermo con navetta, carte e
## gadget; «pista» lascia vedere la pista, con sotto solo i comandi che servono lì.
func _apply_tab() -> void:
	if tab_row == null or bottom_panel == null:
		return
	for k in tab_btns:
		var b: Button = tab_btns[k]
		if k == port_tab:
			UIKit.style_button(b, Color(UIKit.ACCENT, 0.3), UIKit.INK, UIKit.ACCENT, 2, 10)
		else:
			UIKit.style_button(b, UIKit.SOFT, UIKit.MUTED, UIKit.LINE, 1, 10)
	if layout_mode == "land":
		bottom_panel.visible = true
		return
	var nave := port_tab == "nave"
	portrait_spacer.visible = not nave
	bottom_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL if nave else Control.SIZE_FILL
	bottom_box.size_flags_vertical = Control.SIZE_EXPAND_FILL if nave else Control.SIZE_FILL
	bottom_panel.visible = nave or phase in ["dest", "replay", "over"]
	if game != null:
		_render_bottom()

## Larghezza del pannello laterale (in orizzontale): più largo quando si scelgono i gadget,
## così i token si leggono bene.
func _side_width() -> void:
	if side_panel == null:
		return
	var sz := get_viewport().get_visible_rect().size
	# sempre la stessa: il pannello non si allarga e non si stringe da una fase all'altra
	var w: float = clamp(sz.x * 0.38, 400.0, 600.0)
	side_panel.custom_minimum_size = Vector2(w, 0)
