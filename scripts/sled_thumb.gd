class_name SledThumb
extends SubViewportContainer
## Miniatura 3D della muta (motori che corrono, navetta che sobbalza) per il menu.

var model: TeamModel
var _vp: SubViewport
var _cam: Camera3D
var _dist := 1.49
var _orbit := 0.0

func _init(team: Color, w := 220, h := 62, seat := -1, cfg := {}) -> void:
	stretch = true
	custom_minimum_size = Vector2(w, h)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.size = Vector2i(w * 2, h * 2)
	add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.82, 0.88, 0.95)
	e.ambient_light_energy = 0.75
	env.environment = e
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 0.9
	_vp.add_child(sun)
	model = TeamModel.new()
	_vp.add_child(model)
	model.build(team, seat, cfg)
	model.run = 1.0
	model.rotation.y = deg_to_rad(-90)   # di profilo, verso destra
	_cam = Camera3D.new()
	var at := Vector3(0.1, 0.11, 0.0)
	var from := Vector3(0.1, 0.45, 1.45)
	_cam.transform = Transform3D(Basis.looking_at(at - from), from)   # fuori dall'albero: niente look_at
	_vp.add_child(_cam)
	resized.connect(_fit)
	_fit()

## Inquadra tutta la muta qualunque sia la forma del riquadro (stretto su iPad in verticale).
const FIT_W := 0.85    # larghezza della muta (navetta + motori) con un po' di margine
const FIT_H := 0.40    # altezza, conducente compreso
var fit_mul := 1.0      # > 1: più margine attorno (anteprima che ruota)
func _fit() -> void:
	var asp: float = max(size.x, 1.0) / max(size.y, 1.0) if size.y > 0 else custom_minimum_size.x / custom_minimum_size.y
	var h: float = max(FIT_H, FIT_W / asp) * fit_mul
	if _orbit > 0.0:
		# navetta che ruota: deve starci intera da qualunque lato (sfera di raggio _orbit)
		h = max(2.0 * _orbit, 2.0 * _orbit / asp) * fit_mul
	var d := _dist
	_cam.fov = rad_to_deg(2.0 * atan(h * 0.5 / d))

## Cambia l'inquadratura (officina: più dall'alto, per vedere i gadget).
func look_from(from: Vector3, at: Vector3, orbit := 0.0) -> void:
	_orbit = orbit
	_cam.transform = Transform3D(Basis.looking_at(at - from), from)
	_dist = (at - from).length()
	_fit()

## Rimonta la navetta (officina: cambia una scelta) mantenendo la rotazione attuale.
func rebuild(team: Color, seat: int, cfg: Dictionary) -> void:
	var rot := model.rotation.y
	model.queue_free()
	model = TeamModel.new()
	_vp.add_child(model)
	model.build(team, seat, cfg)
	model.run = 1.0
	model.rotation.y = rot

## Rotazione lenta (officina): radianti al secondo, 0 = ferma di profilo.
var spin := 0.0
func _process(delta: float) -> void:
	if spin != 0.0 and model and not _grabbed:
		model.rotation.y += spin * delta
	if fit_mul != _fit_done:
		_fit_done = fit_mul
		_fit()
var _fit_done := 1.0

## Fuori gara: ferma e sbiadita.
func set_active(on: bool) -> void:
	model.run = 1.0 if on else 0.0
	modulate = Color(1, 1, 1, 1.0 if on else 0.35)

# ---------- anteprima che si gira e si ingrandisce (mouse e tocco) ----------
var _inter := false
var _grabbed := false
var _at := Vector3.ZERO
var _pitch := 0.7           # altezza della camera sulla navetta (radianti)
var _zoom := 1.0            # > 1 = più vicino
var _touch := {}            # dita sullo schermo: indice -> posizione
var _pinch := 0.0

## Trascina per ruotare, rotella o due dita per ingrandire, doppio clic per tornare com'era.
func make_interactive(at: Vector3, dist: float, orbit: float) -> void:
	_inter = true
	_at = at
	_dist = dist
	_orbit = orbit
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	_place()

func _place() -> void:
	var from := _at + Vector3(0, sin(_pitch), cos(_pitch)) * _dist
	_cam.transform = Transform3D(Basis.looking_at(_at - from), from)
	fit_mul = 1.0 / _zoom
	_fit()

func _turn(rel: Vector2) -> void:
	model.rotation.y += rel.x * 0.012
	_pitch = clamp(_pitch + rel.y * 0.008, 0.08, 1.5)
	_place()

func _zoom_by(f: float) -> void:
	_zoom = clamp(_zoom * f, 0.6, 3.5)
	_place()

func _gui_input(ev: InputEvent) -> void:
	if not _inter:
		return
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_touch[ev.index] = ev.position
		else:
			_touch.erase(ev.index)
		_pinch = 0.0
		_grabbed = not _touch.is_empty()
		accept_event()
	elif ev is InputEventScreenDrag:
		_touch[ev.index] = ev.position
		if _touch.size() >= 2:
			var k := _touch.keys()
			var d: float = (_touch[k[0]] as Vector2).distance_to(_touch[k[1]])
			if _pinch > 0.0 and d > 1.0:
				_zoom_by(d / _pinch)
			_pinch = d
		else:
			_turn(ev.relative)
		accept_event()
	elif ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
			_zoom_by(1.12)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
			_zoom_by(1.0 / 1.12)
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.double_click:
				_zoom = 1.0
				_pitch = 0.7
				_place()
			_grabbed = ev.pressed
		accept_event()
	elif ev is InputEventMouseMotion and _grabbed and _touch.is_empty():
		_turn(ev.relative)
		accept_event()
	elif ev is InputEventMagnifyGesture:
		_zoom_by(ev.factor)
		accept_event()
