extends SceneTree
## Dice Lab: screenshot veri a più formati, guidando l'interfaccia come farebbe una persona
## (tocchi su dadi e destinazioni). Serve una finestra: su Linux senza schermo usare xvfb-run.
##   godot --path . --resolution 1280x720 -s res://tests/dde_lab_shots.gd -- <prefisso> [modello|tutti]
var lab: DiceLab
var pre := "land"
var which := "Standard"

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: pre = a[0]
	if a.size() > 1: which = a[1]
	var cfg: Dictionary = DiceCatalog.preset(which)
	lab = DiceLab.new(cfg, "V2", 77)
	if which == "tutti":
		cfg["g"] = DiceCatalog.ORDER.duplicate()
		cfg["bat"] = 2
		cfg["eng"] = 2
		lab = DiceLab.new(cfg, "V2", 77)
		lab.free_bench = true
	lab.auto_delay = 0.0
	root.add_child(lab)
	_run()

func wait(t: float) -> void:
	await create_timer(t).timeout

func shot(n: String) -> void:
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	root.get_texture().get_image().save_png("/tmp/shots/%s_%s.png" % [pre, n])

func click(p: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = p
		e.global_position = p
		lab._gui_input(e)

func die_pos(id: int) -> Vector2:
	var v: DieView = lab._views[id]
	return v.position + v.size * 0.5

## Tocca il primo dado libero che può andare su quella destinazione, poi la destinazione.
func place(dest: Dictionary, anchor: String) -> bool:
	for id in lab.eng.preview(lab.plan)["free"]:
		if lab.eng.why_not(lab.plan, id, dest) == "":
			click(die_pos(id))
			await wait(0.05)
			click((lab._anch[anchor] as Rect2).get_center())
			await wait(0.3)
			return true
	return false

func _run() -> void:
	await wait(1.2)
	await shot("1_pronto")
	lab.act_roll()
	await wait(0.9)
	await shot("2_lancio")
	# un dado scelto: destinazioni accese
	var free: Array = lab.eng.preview(lab.plan)["free"]
	if not free.is_empty():
		click(die_pos(free[0]))
		await wait(0.3)
		await shot("3_dado_scelto")
		click(die_pos(free[0]))
	await place({"t": "drv", "s": "L"}, "drv:L")
	for k in lab.cfg["g"]:
		if DiceEngine.plan_used(lab.plan) >= lab.eng.distribution():
			break
		await place({"t": "gad", "k": k}, "gad:%s:0" % k)
	await place({"t": "sto"}, "acc:0")
	await wait(0.3)
	await shot("4_programmato")
	lab.act_confirm()
	await wait(0.5)
	await shot("5_fine_turno")
	# qualche turno in automatico, poi lo stato con dadi in ricarica
	for t in 3:
		lab.act_roll()
		await wait(0.1)
		for k in lab.cfg["g"]:
			if DiceEngine.plan_used(lab.plan) >= lab.eng.distribution():
				break
			await place({"t": "gad", "k": k}, "gad:%s:0" % k)
		lab.act_confirm()
		await wait(0.1)
	lab.set_damage(3)
	lab.act_roll()
	await wait(0.9)
	await shot("6_turno5")
	lab._open("log")
	await wait(0.2)
	await shot("7_diario")
	lab._close_ov()
	lab._open("cfg")
	await wait(0.2)
	await shot("8_configura")
	print("STTEST dde_lab_shots OK ", lab.eng.check())
	quit()
