class_name DieView
extends Control
## Un dado del Dice Lab: faccia a pallini più numero, bordo nel colore del ruolo.
## Non riceve tocchi: li gestisce il laboratorio, che conosce le destinazioni.

const BODY := Color("e9eef3")
const BODY_LOW := Color("c9d3dd")
const PIP := Color("141d29")
const PIPS := {
	1: [Vector2(0.5, 0.5)],
	2: [Vector2(0.27, 0.27), Vector2(0.73, 0.73)],
	3: [Vector2(0.25, 0.25), Vector2(0.5, 0.5), Vector2(0.75, 0.75)],
	4: [Vector2(0.27, 0.27), Vector2(0.73, 0.27), Vector2(0.27, 0.73), Vector2(0.73, 0.73)],
	5: [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.5, 0.5), Vector2(0.25, 0.75), Vector2(0.75, 0.75)],
	6: [Vector2(0.27, 0.22), Vector2(0.73, 0.22), Vector2(0.27, 0.5), Vector2(0.73, 0.5), Vector2(0.27, 0.78), Vector2(0.73, 0.78)],
}

var die_id := 0
var value := 0            # 0 = in riserva, senza valore
var shown := 0            # faccia disegnata (durante il lancio cambia)
var ring := Color(0, 0, 0, 0)
var mode := "live"        # live | cool (in ricarica) | idle (riserva) | ghost (in uscita)
var selected := false
var note := ""            # scritta piccola sotto (es. «6 vale 5»)
var _tw: Tween
var _roll_t := 0.0
var _roll_n := 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_face(v: int, animate := false) -> void:
	value = v
	if animate and v > 0:
		_roll_t = 0.42
		_roll_n = 0
		set_process(true)
	else:
		shown = v
	queue_redraw()

func _ready() -> void:
	set_process(false)

func _process(delta: float) -> void:
	_roll_t -= delta
	_roll_n += 1
	if _roll_t <= 0.0:
		shown = value
		set_process(false)
	elif _roll_n % 3 == 0:
		shown = 1 + (shown + 1 + die_id + _roll_n) % 6
	queue_redraw()

## Va al riquadro r (posizione e lato) in dur secondi; 0 = subito.
func go(r: Rect2, dur := 0.22) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	if dur <= 0.0 or not is_inside_tree() or size.x < 2.0:
		position = r.position
		size = r.size
		queue_redraw()
		return
	_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "position", r.position, dur)
	_tw.tween_property(self, "size", r.size, dur)

func _draw() -> void:
	var s: float = min(size.x, size.y)
	if s < 4.0:
		return
	var rad: int = int(s * 0.2)
	var body := BODY
	var pip := PIP
	var a := 1.0
	match mode:
		"cool":
			body = Color("8c97a6")
			pip = Color("1c2533")
		"idle":
			body = Color("1b2a3d")
		"ghost":
			a = 0.55
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(body, a)
	sb.set_corner_radius_all(rad)
	var bw: int = max(2, int(s * 0.07))
	if selected:
		sb.border_color = Color("5ff2ff")
		sb.set_border_width_all(bw + 1)
		sb.shadow_color = Color(0.37, 0.95, 1.0, 0.55)
		sb.shadow_size = int(s * 0.16)
	elif ring.a > 0.0:
		sb.border_color = Color(ring, a)
		sb.set_border_width_all(bw)
	elif mode == "idle":
		sb.border_color = Color("34506e")
		sb.set_border_width_all(1)
	else:
		sb.border_color = Color(BODY_LOW.darkened(0.25), a)
		sb.border_width_bottom = bw
	draw_style_box(sb, Rect2(Vector2.ZERO, Vector2(s, s)))
	if mode == "idle" or shown <= 0:
		draw_arc(Vector2(s, s) * 0.5, s * 0.2, 0, TAU, 20, Color("3d5c7e"), max(1.0, s * 0.06), true)
		return
	var font := UIKit.font(UIKit.F_BLACK)
	if s < 30.0:
		# dado piccolo: solo il numero
		var fs := int(s * 0.72)
		var w := font.get_string_size(str(shown), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2((s - w) * 0.5, s * 0.5 + fs * 0.36), str(shown), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(pip, a))
	else:
		var inset := s * 0.1
		var area := s - inset * 2.0
		for p in PIPS[clampi(shown, 1, 6)]:
			draw_circle(Vector2(inset, inset) + p * area, s * 0.085, Color(pip, a))
		# numero accessibile nell'angolo
		var fs2 := int(max(10.0, s * 0.24))
		var bg := Rect2(s - fs2 * 0.95, s - fs2 * 1.05, fs2 * 0.95, fs2 * 1.05)
		var nb := StyleBoxFlat.new()
		nb.bg_color = Color(0.08, 0.12, 0.17, 0.92 * a)
		nb.corner_radius_top_left = int(fs2 * 0.4)
		nb.corner_radius_bottom_right = rad
		draw_style_box(nb, bg)
		var w2 := font.get_string_size(str(shown), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		draw_string(font, Vector2(bg.position.x + (bg.size.x - w2) * 0.5, bg.position.y + fs2 * 0.92), str(shown), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(1, 1, 1, a))
	if note != "":
		var fs3 := int(max(10.0, s * 0.22))
		var w3 := font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x
		draw_string(font, Vector2((s - w3) * 0.5, s + fs3 * 1.05), note, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3, Color("ffd27a"))
