extends SceneTree
## Prova dei gesti con le dita sulle mappe 2D e 3D:
## la rotazione segue le dita, due dita inclinano la vista 3D, la mappa non salta quando si staccano le dita,
## un dito sposta, il pizzico ingrandisce.
## godot --headless --path . -s tests/prova_tocco.gd

var errori := 0
var ok_n := 0
var n: Node          # la vista che si sta provando
var dim := Vector2(1200, 800)
var con_rotazione := true    # la vista 2D ha la rotazione con due dita

func controlla(ok: bool, cosa: String) -> void:
	print(("OK    " if ok else "ERRORE ") + cosa)
	if ok:
		ok_n += 1
	else:
		errori += 1

# ---------------------------------------------------------------- adattamento a Ion Tails (BoardView3D)
func prepara() -> void:
	pass

func crea2d() -> bool:
	return false

func da_schermo(p: Vector2) -> Vector2:
	return p

func a_schermo(w: Vector2) -> Vector2:
	return w

func stato() -> Array:
	return []

func zoom_val() -> float:
	return 1.0

func crea3d() -> bool:
	var cont := SubViewportContainer.new()
	cont.size = dim
	cont.stretch = true
	root.add_child(cont)
	var vp := SubViewport.new()
	vp.size = Vector2i(dim)
	cont.add_child(vp)
	n = BoardView3D.new()
	vp.add_child(n)
	n._build_env()      # nel gioco lo fa setup() con la pista
	await process_frame
	return true

func cam() -> Camera3D:
	return n.cam

func scala() -> Vector2:
	return Vector2.ONE

func punto_mappa() -> Vector3:
	return n.target + Vector3(0.6, 0, 0.3)

func distanza() -> float:
	return n.dist

func invia(e: InputEvent) -> void:
	if n is Control:
		n._gui_input(e)
	else:
		n._unhandled_input(e)

func camera_ora() -> Transform3D:
	return cam().global_transform

func proietta(p: Vector3) -> Vector2:
	return cam().unproject_position(p) * scala()

## angolo della camera sopra il piano del tavolo (più piccolo = vista più radente)
func inclinazione() -> float:
	return asin(clampf(cam().global_transform.basis.z.y, -1.0, 1.0))

func tocca(i: int, p: Vector2, giu: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = giu
	invia(e)

func trascina(i: int, da: Vector2, a: Vector2) -> void:
	var passi := 10
	for k in passi:
		var e := InputEventScreenDrag.new()
		e.index = i
		var p0 := da.lerp(a, float(k) / passi)
		var p1 := da.lerp(a, float(k + 1) / passi)
		e.position = p1
		e.relative = p1 - p0
		invia(e)

## due dita che girano insieme attorno al loro centro (il punto medio resta fermo)
func gira_due(c: Vector2, a: Vector2, b: Vector2, gradi: float) -> void:
	var passi := 10
	for k in passi:
		for coppia in [[0, a], [1, b]]:
			var e := InputEventScreenDrag.new()
			e.index = coppia[0]
			var p0 := ruota_intorno(c, coppia[1], gradi * k / passi)
			var p1 := ruota_intorno(c, coppia[1], gradi * (k + 1) / passi)
			e.position = p1
			e.relative = p1 - p0
			invia(e)

func ruota_intorno(c: Vector2, p: Vector2, gradi: float) -> Vector2:
	return c + (p - c).rotated(deg_to_rad(gradi))

func _initialize() -> void:
	await prepara()
	if await crea2d():
		await prova_2d()
	if await crea3d():
		await prova_3d()
	print("PROVA TOCCO: %d verifiche passate, " % ok_n, "tutto a posto" if errori == 0 else "%d errori" % errori)
	quit(1 if errori > 0 else 0)

func prova_2d() -> void:
	for k in 3:
		await process_frame
	var c := dim / 2.0
	var a := c + Vector2(-150, 0)
	var b := c + Vector2(150, 0)
	if con_rotazione:
		# (a) un dito gira attorno all'altro di 20 gradi in senso orario: il punto sotto il dito lo segue
		var punto := da_schermo(a)
		tocca(0, a, true)
		tocca(1, b, true)
		var a2 := ruota_intorno(c, a, 20)
		trascina(0, a, a2)
		var dove := a_schermo(punto)
		var giro := (a - c).angle_to(dove - c)
		controlla(giro > 0.1, "2D: la mappa gira nello stesso verso delle dita (%.1f gradi, scarto dal dito %.1f px)" % [rad_to_deg(giro), dove.distance_to(a2)])
		tocca(0, a2, false)
	else:
		# pizzico con due dita, poi si stacca un dito
		tocca(0, a, true)
		tocca(1, b, true)
		trascina(0, a, a + Vector2(-40, 0))
		tocca(0, a + Vector2(-40, 0), false)
	# (b) stacco un dito e trascino l'altro: non deve muoversi nulla
	var prima := stato()
	trascina(1, b, b + Vector2(100, 60))
	controlla(str(stato()) == str(prima), "2D: staccando un dito la mappa non salta")
	tocca(1, b + Vector2(100, 60), false)
	# (c) un dito solo sposta, e il punto sotto il dito resta sotto il dito
	var p0 := c + Vector2(40, 30)
	var w0 := da_schermo(p0)
	tocca(0, p0, true)
	trascina(0, p0, p0 + Vector2(120, -80))
	tocca(0, p0 + Vector2(120, -80), false)
	controlla(a_schermo(w0).distance_to(p0 + Vector2(120, -80)) < 3.0, "2D: un dito trascina la mappa (scarto %.1f px)" % a_schermo(w0).distance_to(p0 + Vector2(120, -80)))
	# (d) pizzico: le dita si allontanano, lo zoom cresce
	var z0 := zoom_val()
	tocca(0, c + Vector2(-100, 0), true)
	tocca(1, c + Vector2(100, 0), true)
	trascina(0, c + Vector2(-100, 0), c + Vector2(-160, 0))
	tocca(0, c + Vector2(-160, 0), false)
	tocca(1, c + Vector2(100, 0), false)
	controlla(zoom_val() > z0 * 1.2, "2D: il pizzico ingrandisce (%.3f -> %.3f)" % [z0, zoom_val()])

func prova_3d() -> void:
	for k in 3:
		await process_frame
	var c := dim / 2.0
	# (a) rotazione: due dita girano di 20 gradi in senso orario
	var terra := punto_mappa()
	var s0 := proietta(terra)
	var a := c + Vector2(-150, 0)
	var b := c + Vector2(150, 0)
	tocca(0, a, true)
	tocca(1, b, true)
	gira_due(c, a, b, 20)
	await process_frame
	var s1 := proietta(terra)
	var giro := (s0 - c).angle_to(s1 - c)
	controlla(giro > 0.05, "3D: la mappa gira nello stesso verso delle dita (%.1f gradi)" % rad_to_deg(giro))
	# (b) stacco un dito e trascino l'altro: non deve muoversi nulla
	tocca(0, ruota_intorno(c, a, 20), false)
	var prima := camera_ora()
	var b2 := ruota_intorno(c, b, 20)
	trascina(1, b2, b2 + Vector2(-90, 120))
	await process_frame
	controlla(camera_ora().origin.distance_to(prima.origin) < 0.001 and camera_ora().basis.is_equal_approx(prima.basis), "3D: staccando un dito la mappa non salta")
	tocca(1, b2 + Vector2(-90, 120), false)
	# (c) un dito solo sposta
	prima = camera_ora()
	tocca(0, c, true)
	trascina(0, c, c + Vector2(120, -80))
	tocca(0, c + Vector2(120, -80), false)
	await process_frame
	controlla(camera_ora().origin.distance_to(prima.origin) > 0.01, "3D: un dito sposta la mappa")
	# (d) pizzico: le dita si allontanano, la camera si avvicina
	var d0 := distanza()
	tocca(0, c + Vector2(-100, 0), true)
	tocca(1, c + Vector2(100, 0), true)
	trascina(0, c + Vector2(-100, 0), c + Vector2(-160, 0))
	tocca(0, c + Vector2(-160, 0), false)
	tocca(1, c + Vector2(100, 0), false)
	await process_frame
	controlla(distanza() < d0 * 0.9, "3D: il pizzico ingrandisce (distanza %.2f -> %.2f)" % [d0, distanza()])
	# (e) due dita che salgono insieme: cambia l'inclinazione (vista più radente)
	var p_prima := inclinazione()
	tocca(0, c + Vector2(-120, 100), true)
	tocca(1, c + Vector2(120, 100), true)
	trascina(0, c + Vector2(-120, 100), c + Vector2(-120, 0))
	trascina(1, c + Vector2(120, 100), c + Vector2(120, 0))
	tocca(0, c + Vector2(-120, 0), false)
	tocca(1, c + Vector2(120, 0), false)
	await process_frame
	controlla(inclinazione() < p_prima - 0.05, "3D: due dita che salgono insieme rendono la vista più radente (angolo sul piano %.2f -> %.2f rad)" % [p_prima, inclinazione()])
