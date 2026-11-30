class_name GadgetBar
extends RefCounted
## Barra del titolo di una categoria di gadget (ATTACCHI, DIFESE, MOVIMENTO) a tutta larghezza:
## la parte con il nome mantiene le proporzioni, il resto della barra si allunga.

const SPLIT := 0.38

static func make(cat: String, h: float) -> Control:
	var tex: Texture2D = load("res://assets/gadgets/cat_%s.webp" % cat.to_lower())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 0)
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.custom_minimum_size = Vector2(0, h)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex == null:
		return hb
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var cut := floorf(tw * SPLIT)
	var left := AtlasTexture.new()
	left.atlas = tex
	left.region = Rect2(0, 0, cut, th)
	var right := AtlasTexture.new()
	right.atlas = tex
	right.region = Rect2(cut, 0, tw - cut, th)
	var l := TextureRect.new()
	l.texture = left
	l.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	l.stretch_mode = TextureRect.STRETCH_SCALE
	l.custom_minimum_size = Vector2(h * cut / th, h)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(l)
	var r := TextureRect.new()
	r.texture = right
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.custom_minimum_size = Vector2(10, h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(r)
	return hb
