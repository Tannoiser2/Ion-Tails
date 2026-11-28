extends SceneTree
## Gara di sole CPU con tutti i gadget, poi replay a schermo intero e vista dal cockpit.
var main
var pre := "cp"
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if not a.is_empty():
		pre = a[0]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run()

func wait(t: float) -> void:
	await create_timer(t).timeout

func shot(n: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("/tmp/shots/%s_%s.png" % [pre, n])

func _run() -> void:
	await wait(0.5)
	var idx: int = main.course_files.find("res://data/courses/nutcracker.json")
	if idx >= 0: main.course_idx = idx
	main.choice_secs = 0
	main.setup_on = [true, true, true, true, true]
	main.setup_ai = [true, true, true, true, true]
	for i in 5:
		main.setup_ship[i] = {"name": "Tutto", "hull": 2, "eng": 1, "mt": 0, "bat": 2, "g": ["sn", "mi", "ms", "em", "sc", "si", "sh", "ra", "cm", "iv", "ec", "nb", "an", "bo", "ho", "bl", "st", "sa"]}
	main.start_game()
	await wait(30.0)
	main._cockpit_set(1)
	await wait(1.0)
	await shot("live1")
	await wait(1.0)
	await shot("live2")
	main._cockpit_set(-1)
	quit()
