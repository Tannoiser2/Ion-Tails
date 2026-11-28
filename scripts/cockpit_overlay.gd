class_name CockpitOverlay
extends Control
## Cornice dell'abitacolo sopra la vista in prima persona: montanti, cruscotto e luci del colore
## della navetta. Non intercetta il tocco.

var color := Color("4fb8ff")
var title := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)

func set_ship(c: Color, t: String) -> void:
	color = c
	title = t
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	var dark := Color(0.03, 0.04, 0.08, 0.93)
	var edge := Color(color, 0.85)
	# montanti laterali e arco alto del tettuccio
	var left := PackedVector2Array([Vector2(0, 0), Vector2(w * 0.035, 0), Vector2(w * 0.09, h * 0.88), Vector2(0, h * 0.95)])
	var right := PackedVector2Array([Vector2(w, 0), Vector2(w * 0.965, 0), Vector2(w * 0.91, h * 0.88), Vector2(w, h * 0.95)])
	var top := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w * 0.965, h * 0.02), Vector2(w * 0.035, h * 0.02)])
	for poly in [left, right, top]:
		draw_colored_polygon(poly, dark)
	draw_polyline(PackedVector2Array([Vector2(w * 0.035, 0), Vector2(w * 0.09, h * 0.88)]), edge, 3.0, true)
	draw_polyline(PackedVector2Array([Vector2(w * 0.965, 0), Vector2(w * 0.91, h * 0.88)]), edge, 3.0, true)
	draw_polyline(PackedVector2Array([Vector2(w * 0.035, h * 0.02), Vector2(w * 0.965, h * 0.02)]), Color(color, 0.5), 2.0, true)
	# cruscotto
	var dash := PackedVector2Array([Vector2(0, h), Vector2(0, h * 0.95), Vector2(w * 0.09, h * 0.88), Vector2(w * 0.34, h * 0.95),
		Vector2(w * 0.66, h * 0.95), Vector2(w * 0.91, h * 0.88), Vector2(w, h * 0.95), Vector2(w, h)])
	draw_colored_polygon(dash, dark)
	draw_polyline(PackedVector2Array([Vector2(w * 0.09, h * 0.88), Vector2(w * 0.34, h * 0.95), Vector2(w * 0.66, h * 0.95), Vector2(w * 0.91, h * 0.88)]), edge, 3.0, true)
	# luci e display
	for i in 5:
		var x := w * (0.40 + 0.05 * i)
		draw_circle(Vector2(x, h * 0.93), maxf(3.0, h * 0.008), Color(color, 0.4 + 0.12 * i))
	if title != "":
		var f := ThemeDB.fallback_font
		var fs := int(clampf(h * 0.032, 14.0, 26.0))
		var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2((w - tw) * 0.5, h * 0.975), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.85))
