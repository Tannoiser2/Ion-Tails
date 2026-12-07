extends SceneTree
## Dice Lab aperto dal menu del gioco: screenshot della pagina iniziale e del laboratorio.
var main
func _init() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run()
func _run() -> void:
	await create_timer(1.5).timeout
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	await process_frame
	root.get_texture().get_image().save_png("/tmp/shots/menu_1_home.png")
	main._home_chosen("dicelab")
	await create_timer(1.2).timeout
	var labs: Array = main.modal_root.find_children("*", "DiceLab", true, false)
	print("laboratori aperti: ", labs.size(), " pagina: ", main.menu_page)
	await process_frame
	root.get_texture().get_image().save_png("/tmp/shots/menu_2_dicelab.png")
	# tocchi veri, passando dalla finestra: pulsante TIRA I DADI, un dado, lo slot del motore sinistro
	var lab: DiceLab = labs[0]
	var go: Button = lab._btn["go"]
	await tap(go.global_position + go.size * 0.5)
	await create_timer(0.8).timeout
	var routed: bool = lab.eng.st["phase"] == "program"
	var id: int = lab.eng.preview(lab.plan)["free"][0]
	var v: DieView = lab._views[id]
	await tap(v.global_position + v.size * 0.5)
	await tap((lab._anch["drv:L"] as Rect2).get_center())
	routed = routed and int(lab.plan["drv"].get("L", -1)) == id
	# trascinamento vero di un altro dado nell'accumulatore
	var id2: int = lab.eng.preview(lab.plan)["free"][0]
	var v2: DieView = lab._views[id2]
	var from := v2.global_position + v2.size * 0.5
	var to := (lab._anch["acc:0"] as Rect2).get_center()
	press(from, true)
	for i in 8:
		var m := InputEventMouseMotion.new()
		m.position = from.lerp(to, (i + 1) / 8.0)
		m.global_position = m.position
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(m)
		await process_frame
	press(to, false)
	await create_timer(0.5).timeout
	routed = routed and (lab.plan["sto"] as Array).has(id2)
	print("tocchi e trascinamento dalla finestra: ", routed)
	await process_frame
	root.get_texture().get_image().save_png("/tmp/shots/menu_3_tocchi.png")
	lab.closed.emit()
	await create_timer(0.6).timeout
	print("STTEST dde_menu %s" % ("OK" if main.menu_page == "home" and labs.size() == 1 and routed else "FALLITO"))
	quit()

func press(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	e.global_position = p
	root.push_input(e)

func tap(p: Vector2) -> void:
	press(p, true)
	await process_frame
	press(p, false)
	await process_frame
	await process_frame
