extends SceneTree
## Navette modulari: tre configurazioni a confronto, viste dall'alto e di tre quarti.
## xvfb-run godot --path . --resolution 1400x800 -s res://tests/pod_shot.gd -- <prefisso>
func _init() -> void:
	var pre := "pod"
	var a := OS.get_cmdline_user_args()
	if not a.is_empty():
		pre = a[0]
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.5, 0.55, 0.6)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.9, 0.95)
	e.ambient_light_energy = 0.7
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.light_energy = 0.9
	root.add_child(sun)
	var cfgs := [
		{"hull": 0, "eng": 0, "mt": 2, "bat": 0, "g": ["sn", "ms", "bo", "sh"]},
		{"hull": 1, "eng": 1, "mt": 0, "bat": 1, "g": ["em", "bo", "an"]},
		{"hull": 2, "eng": 2, "mt": 3, "bat": 2, "g": ["ho", "bl", "bo", "sa", "sc", "st", "mi", "sn", "ms", "rf"]},
	]
	for i in 3:
		var tm := TeamModel.new()
		root.add_child(tm)
		tm.build(SledGame.COLORS[[0, 1, 4][i]], -1, cfgs[i])
		tm.position = Vector3((i - 1) * 0.7, 0, 0)
		tm.run = 1.0
		tm.set_thrust([1, 3, 5][i], [2, 4, 5][i])
		tm.afterburn(i + 1, 99.0)
	var cam := Camera3D.new()
	root.add_child(cam)
	var top := pre.ends_with("top")
	if top:
		cam.transform = Transform3D(Basis.looking_at(Vector3(0, -1, -0.001), Vector3(0, 0, -1)), Vector3(0, 2.2, 0))
	else:
		var from := Vector3(1.0, 1.0, 1.7)
		cam.transform = Transform3D(Basis.looking_at(Vector3(0, 0.05, 0) - from), from)
	cam.fov = 40
	await create_timer(1.2).timeout
	await process_frame
	root.get_texture().get_image().save_png("/tmp/shots/%s.png" % pre)
	quit()
