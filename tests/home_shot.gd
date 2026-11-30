extends SceneTree
func _init():
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await create_timer(1.5).timeout
	m.show_menu()
	await create_timer(1.0).timeout
	root.get_texture().get_image().save_png("/tmp/shots/home.png")
	quit()
