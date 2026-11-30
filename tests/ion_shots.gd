extends SceneTree
## Ion Tails: screenshot del menu, della fase dell'energia, della rivelazione e di una mossa.
## xvfb-run godot --path . --resolution 1280x800 -s res://tests/ion_shots.gd -- <prefisso>
var main
var pre := "land"
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if not a.is_empty():
		pre = a[0]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run()

func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png("/tmp/shots/%s_%s.png" % [pre, name])

func wait(t: float) -> void:
	await create_timer(t).timeout

func until(ph: Array, n := 120) -> void:
	for i in n:
		if main.phase in ph: return
		await wait(0.2)

func _run() -> void:
	await wait(1.0)
	await shot("01_menu")
	var idx := -1
	for i in main.course_files.size():
		if String(main.course_files[i]).ends_with("nutcracker.json"): idx = i
	if idx >= 0: main.course_idx = idx
	main.setup_on = [true, true, true, true, true]
	main.setup_ai = [false, true, true, true, true]
	if OS.get_environment("ST_SHIP0") != "":
		var c := ShipBuild.sanitize(ShipBuild.PRESETS[int(OS.get_environment("ST_SHIP0"))])
		if OS.get_environment("ST_ALLG") == "1":
			c = {"name": "Tutto montato", "hull": 0, "eng": 0, "mt": 0, "bat": 0, "g": ["sn", "mi", "ms", "em", "sc", "rf", "sh", "ra", "cm", "ec", "nb", "an", "bo", "ho", "bl", "st", "sa", "df"]}
		c["name"] = "Falco del deserto"
		main.setup_ship[0] = c
	main.start_game()
	await until(["slots"])
	await wait(0.6)
	await shot("02_slots")
	main._take_slot(main.game.free_slots()[0])
	await until(["energy"])
	await wait(1.0)
	if OS.get_environment("ST_ALLG") == "1":
		main.cur.mounted = SledGame.GADGET_ORDER.duplicate()
		main._refresh()
		await wait(0.5)
	await shot("03_energy")
	main.en_draft = {"sh": 1, "ra": 1, "bo": 1, "sn": 1, "snt": main.game.players[1].id}
	main._refresh()
	await wait(1.2)
	await shot("04_energy_sel")
	print("DBG vp ", main.get_viewport().get_visible_rect().size, " gh ", main._gadget_h(false,false))
	_dump(main.bottom_box, 0)
	main._energy_confirm()
	await until(["cards"])
	await wait(1.2)
	await shot("06_cards")
	main._tap_card(main.cur.hand.size() - 1)
	main._tap_slot("L")
	main._confirm()
	await wait(0.6)
	await shot("07_dest")
	main.board.laser_fx(main.game.players[2].id, "hit")
	main.board.laser_fx(main.game.players[1].id, "shield")
	main.board.laser_fx(main.game.players[3].id, "miss")
	await wait(0.35)
	await shot("07b_laser")
	if main.phase == "dest":
		main._apply_choice(main.pending.duplicate(), main.outs[main.outs.size() - 1])
	await until(["energy", "cards", "discard"], 300)
	await wait(0.8)
	await shot("08_next")
	main.board.set_follow(false)
	main.board.dist_goal = 9.0
	main.board.pitch = deg_to_rad(35)
	await wait(1.5)
	await shot("09_wide")
	# mine viste col radar (prova del modello)
	var mc := []
	for p in main.game.players:
		var fw: Array = main.course.cells[p.cell]["fwd"]
		if not fw.is_empty(): mc.append(fw[0])
	main.board.mine_cells = mc
	var vv := [1, 5, 2, 4, 3]
	for i in main.game.players.size():
		main.game.players[i].L = vv[i]
		main.game.players[i].R = vv[(i + 2) % 5]
	main.board.redraw()
	main.board.dist_goal = 3.0
	main.board.target_goal = BoardView3D.to3(main.course.cells[mc[0]]["pos"])
	main.board.explosion_fx(mc[0])
	main.board.emp_fx(main.game.players[1].cell)
	await wait(1.4)
	await shot("10_mines")
	main.board.dist_goal = 2.2
	main.board.pitch = deg_to_rad(18)
	main.board.yaw_goal = main.board.yaw + 1.5
	await wait(1.5)
	await shot("11_side")
	main.board.dist_goal = 22.0
	main.board.pitch = deg_to_rad(80)
	var ctr := Vector2.ZERO
	for cc in main.course.cells: ctr += cc["pos"]
	ctr /= main.course.cells.size()
	main.board.target_goal = BoardView3D.to3(ctr)
	await wait(2.0)
	await shot("12_top")
	var lm: Dictionary = main.course.limits[0]
	main.board.target_goal = BoardView3D.to3((lm["a"] + lm["b"]) * 0.5)
	main.board.dist_goal = 4.0
	main.board.pitch = deg_to_rad(25)
	await wait(2.0)
	await shot("13_gate")
	quit()

func _dump(n: Node, d: int) -> void:
	if d > 6: return
	for c in n.get_children():
		if c is PanelContainer or c is GridContainer:
			print("DBG ", "  ".repeat(d), c.get_class(), " pos ", c.get_global_rect().position, " size ", c.size, " min ", c.get_combined_minimum_size())
		if c is Button and c.custom_minimum_size.y > 20:
			print("DBG ", "  ".repeat(d), "btn ", c.get_global_rect(), " min ", c.custom_minimum_size)
		_dump(c, d + 1)
