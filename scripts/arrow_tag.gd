class_name ArrowTag
extends Control
## Freccia disegnata: serve per i bersagli del cecchino («sul Blu») e per il livello dei gadget (1-3 frecce piene).

signal pressed

var text := ""
var col := Color("4ef0c8")
var selected := false
var filled := true
var clickable := false
var font_px := 16

func setup(t: String, c: Color, sel: bool, w: float, h: float, click := true) -> ArrowTag:
	text = t
	col = c
	selected = sel
	clickable = click
	custom_minimum_size = Vector2(w, h)
	mouse_filter = Control.MOUSE_FILTER_STOP if click else Control.MOUSE_FILTER_IGNORE
	return self

func _gui_input(e: InputEvent) -> void:
	if not clickable:
		return
	if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
		pressed.emit()
		accept_event()

func _draw() -> void:
	var w := size.x
	var h := size.y
	var tip := minf(h * 0.55, w * 0.35)
	var notch := minf(h * 0.35, w * 0.2)
	var pts := PackedVector2Array([Vector2(0, 0), Vector2(w - tip, 0), Vector2(w, h * 0.5), Vector2(w - tip, h), Vector2(0, h), Vector2(notch, h * 0.5)])
	var fill := Color(col, 0.95) if filled else Color(col, 0.14)
	if selected or filled:
		draw_colored_polygon(pts, fill if (selected or text == "") else Color(col, 0.16))
	else:
		draw_colored_polygon(pts, Color(col, 0.12))
	var line := pts.duplicate()
	line.append(pts[0])
	draw_polyline(line, col.lightened(0.25) if selected or text == "" else col, 2.0, true)
	if text != "":
		var f: Font = UIKit.font(UIKit.F_BOLD)
		var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px)
		var tx := notch + (w - tip - notch - ts.x) * 0.5 + notch * 0.5
		draw_string(f, Vector2(maxf(tx, notch + 2), (h + ts.y) * 0.5 - font_px * 0.2), text, HORIZONTAL_ALIGNMENT_LEFT, w - tip, font_px, Color.WHITE if selected else UIKit.INK)
