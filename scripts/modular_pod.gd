class_name ModularPod
extends Node3D
## Navetta modulare: ogni scelta dell'officina è un pezzo 3D che si monta sulla navetta
## (scafo, due motori, telaio a tubi a S, batteria, gadget). I pezzi vengono da Blender
## (assets/pod/*.glb, già ruotati e centrati) e le posizioni da assets/pod/layout.json.
## Il colore arancione dei modelli viene sostituito con quello del giocatore da uno shader.
## Convenzione di Blender: x destra, y avanti, z su. In Godot: (x, z, -y), muso verso -Z.

const DIR := "res://assets/pod/"
const HULLS := ["freccia", "raptor", "titan"]
const FRAMES := ["A", "B", "C"]
const MOTORS := ["normale", "stabile", "agile", "potente", "ionico"]
const BATS := ["b1", "b2", "b3"]
## chiave del gadget in SledGame.GADGETS -> modello
const GADGET_MODEL := {"sn": "cecchino", "mi": "mine", "ms": "missile", "em": "emp", "sc": "scia", "rf": "raffica",
	"sh": "scudo", "ra": "radar", "cm": "cme", "ec": "esca", "nb": "nanobot", "an": "campo",
	"bo": "postbruciatore", "ho": "arpione", "bl": "onda", "st": "stabilizzatori", "sa": "salto", "df": "deflettore"}
## ordine dei punti di aggancio: 6 sullo scafo (sopra, fianchi, sotto), poi 4 sulla batteria
const SLOTS := ["TL", "TR", "LL", "LR", "BL", "BR", "KTL", "KTR", "KBL", "KBR"]
const AB_MUL := 0.62         # il postbruciatore in coda è un po' più piccolo dei gadget sullo scafo
const MAX_W := 0.47          # larghezza massima (motori compresi): la corsia è larga 0,54
const MAX_L := 0.82          # lunghezza massima
const FRAME_PARAMS := {"A": [1, 0.018, 0.07, 0.0], "B": [2, 0.014, 0.13, 0.024], "C": [3, 0.012, 0.21, 0.03]}

static var _layout := {}
static var _scenes := {}
static var _shader: Shader = null

var afterburner := {}        # {pos, r}: ugello del postbruciatore, se montato
var nozzles: Array = []      # [{pos: Vector3, r: float}] ugelli dei motori (già in scala, sistema del nodo)
## Dove sono montati i pezzi (sistema del nodo, già in scala): "hull", "bat", "engL", "engR" e una
## voce per ogni gadget montato (chiave del gadget). Serve alla plancia del Dice Lab.
var mounts := {}
var k := 1.0                 # scala applicata ai pezzi (pezzi in unità di Blender)
var _root: Node3D

static func _bz(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, -v.y)

static func available() -> bool:
	return ResourceLoader.exists(DIR + "layout.json") or FileAccess.file_exists(DIR + "layout.json")

static func _load_layout() -> void:
	if _layout.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "layout.json"))
		_layout = d if d is Dictionary else {}

static func _scene(name: String) -> PackedScene:
	if not _scenes.has(name):
		_scenes[name] = load(DIR + name + ".glb")
	return _scenes[name]

static func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

## Ricolora i materiali del pezzo: l'arancione diventa il colore della squadra.
static func recolor(n: Node, team: Color) -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 team = vec3(0.8, 0.2, 0.2);
uniform float h_src = 0.085;
vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}
void fragment() {
	vec3 c = texture(tex, UV).rgb;
	vec3 hsv = rgb2hsv(c);
	float dh = abs(hsv.x - h_src);
	dh = min(dh, 1.0 - dh);
	float m = smoothstep(0.075, 0.035, dh) * smoothstep(0.30, 0.50, hsv.y) * smoothstep(0.20, 0.40, hsv.z);
	vec3 th = rgb2hsv(team);
	vec3 nc = hsv2rgb(vec3(th.x, clamp(hsv.y * th.y / 0.85, 0.0, 1.0), clamp(hsv.z * th.z / 0.85, 0.0, 1.0)));
	ALBEDO = mix(c, nc, m);
	ROUGHNESS = 0.55;
	METALLIC = 0.2;
}
"""
	_recolor_rec(n, team)

static func _recolor_rec(n: Node, team: Color) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh:
			for s in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(s)
				if m is StandardMaterial3D and (m as StandardMaterial3D).albedo_texture != null:
					var sm := ShaderMaterial.new()
					sm.shader = _shader
					sm.set_shader_parameter("tex", (m as StandardMaterial3D).albedo_texture)
					sm.set_shader_parameter("team", Vector3(team.r, team.g, team.b))
					mi.set_surface_override_material(s, sm)
	for c in n.get_children():
		_recolor_rec(c, team)

func _add_part(name: String, pos: Vector3, team: Color, flip := false, scale_mul := 1.0) -> Node3D:
	var n: Node3D = _scene(name).instantiate()
	n.position = _bz(pos)
	if flip:
		n.rotation.z = PI          # capovolto: la base resta appoggiata sotto lo scafo
	n.scale = Vector3.ONE * scale_mul
	_root.add_child(n)
	recolor(n, team)
	return n

## Costruisce la navetta dalla configurazione dell'officina (ShipBuild).
func build_pod(cfg: Dictionary, team: Color) -> void:
	_load_layout()
	_root = Node3D.new()
	add_child(_root)
	var hull: String = HULLS[clampi(int(cfg.get("hull", 1)), 0, 2)]
	var frame: String = FRAMES[clampi(int(cfg.get("eng", 1)), 0, 2)]
	var mot: String = MOTORS[clampi(int(cfg.get("mt", 0)), 0, MOTORS.size() - 1)]
	var bat: String = BATS[clampi(int(cfg.get("bat", 1)), 0, 2)]
	var H: Dictionary = _layout["hulls"][hull]
	var hd: Array = H["dims"]
	var W: float = hd[0]
	var L: float = hd[1]
	var Hh: float = hd[2]
	var ed := _vec(_layout["engines"][mot]["dims"])
	var bd := _vec(_layout["bats"][bat]["dims"])
	# scala: scafo, motori, batteria e telaio dentro la casella
	var half_w: float = W / 2.0 + 0.03 + ed.x
	var y_front: float = 0.42 * L + ed.y
	var y_back: float = -L / 2.0 - bd.y + 0.02
	# il postbruciatore sta sempre dietro, in coda alla batteria
	var gs0: Array = cfg.get("g", [])
	var ab_dims := _vec(_layout["gadgets"]["postbruciatore"]["dims"]) * AB_MUL
	var has_ab: bool = gs0.has("bo")
	var y_bat_back := y_back
	if has_ab:
		y_back -= ab_dims.y - 0.04
	k = min(MAX_L / (y_front - y_back), MAX_W / (2.0 * half_w))
	_root.scale = Vector3.ONE * k
	# centro la navetta lungo y: il baricentro resta a metà della lunghezza
	_root.position = Vector3(0, 0, ((y_front + y_back) * 0.5) * k)
	_add_part("scafo_" + hull, Vector3.ZERO, team)
	_add_part("batteria_" + bat, Vector3(0, -L / 2.0 - bd.y / 2.0 + 0.02, 0), team)
	mounts = {"hull": _root.position, "bat": _root.position + _bz(Vector3(0, -L / 2.0 - bd.y / 2.0 + 0.02, 0)) * k}
	nozzles.clear()
	for sx in [-1, 1]:
		var ex: float = sx * (W / 2.0 + ed.x / 2.0 + 0.03)
		var ey: float = 0.42 * L + ed.y / 2.0
		_add_part("motore_" + mot, Vector3(ex, ey, 0), team)
		mounts["engL" if sx < 0 else "engR"] = _root.position + _bz(Vector3(ex, ey, 0)) * k
		var rear := _root.position + _bz(Vector3(ex, ey - ed.y / 2.0, 0)) * k
		nozzles.append({"pos": rear, "r": min(ed.x, ed.z) * 0.5 * k})
		var p0k: String = "L" if sx < 0 else "R"
		var p0 := _vec(H["p0"][p0k]) if H["p0"].get(p0k) != null else Vector3(sx * W / 2.0, 0.0, 0.0)
		var p1 := Vector3(ex - sx * ed.x / 2.0 * 0.92, ey - ed.y * 0.3, -ed.z * 0.1)
		_add_frame(p0, p1, frame, sx, team)
	# gadget: sullo scafo, poi sulla batteria
	var slots: Dictionary = H["slots"]
	var gs: Array = cfg.get("g", [])
	var used := 0
	afterburner = {}
	if has_ab:
		var aby: float = y_bat_back - ab_dims.y / 2.0 + 0.04
		_add_part("gadget_postbruciatore", Vector3(0, aby, 0), team, false, AB_MUL)
		mounts["bo"] = _root.position + _bz(Vector3(0, aby, 0)) * k
		afterburner = {"pos": _root.position + _bz(Vector3(0, aby - ab_dims.y / 2.0, 0)) * k, "r": min(ab_dims.x, ab_dims.z) * 0.36 * k}
	for key in gs:
		if not GADGET_MODEL.has(str(key)) or used >= SLOTS.size() or str(key) == "bo":
			continue
		var gname: String = GADGET_MODEL[str(key)]
		var gd := _vec(_layout["gadgets"][gname]["dims"])
		var sl: String = SLOTS[used]
		used += 1
		var sxg := -1 if sl.ends_with("L") else 1
		var pos := Vector3.ZERO
		var flip := false
		var mul := 1.0
		if sl.begins_with("K"):
			mul = 0.6
			gd *= mul
			var by: float = -L / 2.0 - bd.y / 2.0 + 0.02
			if sl.begins_with("KT"):
				pos = Vector3(sxg * bd.x * 0.28, by, bd.z / 2.0 + gd.z / 2.0 - 0.02)
			else:
				pos = Vector3(sxg * bd.x * 0.28, by, -bd.z / 2.0 - gd.z / 2.0 + 0.02)
				flip = true
		elif slots.get(sl) != null:
			var pt := _vec(slots[sl])
			match str(slots[sl][3]):
				"T":
					pos = Vector3(pt.x, pt.y, pt.z + gd.z / 2.0 - 0.03)
				"B":
					pos = Vector3(pt.x, pt.y, pt.z - gd.z / 2.0 + 0.03)
					flip = true
				_:
					pos = Vector3(pt.x + sxg * (gd.x / 2.0 - 0.03), pt.y, pt.z)
		_add_part("gadget_" + gname, pos, team, flip, mul)
		mounts[str(key)] = _root.position + _bz(pos) * k

# ---------- telaio: tubi a S dallo scafo ai motori ----------
func _add_frame(p0: Vector3, p1: Vector3, variant: String, sgn: int, team: Color) -> void:
	var fp: Array = FRAME_PARAMS[variant]
	var nt: int = fp[0]
	var r: float = fp[1]
	var amp: float = fp[2]
	var spread: float = fp[3]
	var d := p1 - p0
	var h: float = abs(d.x) * 1.1 + 0.07 + amp * 0.25
	var c1 := p0 + Vector3(sgn * h, 0, 0)
	var c2 := p1 - Vector3(sgn * h, 0, 0)
	var n := 70
	var pts: Array = []
	for i in n + 1:
		var t := float(i) / n
		var u := 1.0 - t
		pts.append(p0 * (u * u * u) + c1 * (3.0 * u * u * t) + c2 * (3.0 * u * t * t) + p1 * (t * t * t))
	var offs: Array = []
	for j in nt:
		if nt == 1:
			offs.append(Vector2.ZERO)
		else:
			var a := TAU * j / nt + PI / 2.0
			offs.append(Vector2(cos(a) * spread, sin(a) * spread))
	var tan: Array = []
	var xx: Array = []
	var zz: Array = []
	for i in pts.size():
		var t: Vector3 = (pts[min(i + 1, pts.size() - 1)] - pts[max(i - 1, 0)]).normalized()
		var x := t.cross(Vector3(0, 0, 1)).normalized()
		var z := x.cross(t).normalized()
		tan.append(t)
		xx.append(x)
		zz.append(z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 10
	var vi := 0
	for o in offs:
		var base := vi
		for i in pts.size():
			var cc: Vector3 = pts[i] + xx[i] * o.x + zz[i] * o.y
			var rr: float = r * (1.15 if i % 3 == 0 else 1.0)
			for a in N:
				var ang := TAU * a / N
				var dir: Vector3 = xx[i] * cos(ang) + zz[i] * sin(ang)
				st.set_normal(_bz(dir))
				st.add_vertex(_bz(cc + dir * rr))
				vi += 1
		for i in pts.size() - 1:
			for a in N:
				var a2 := (a + 1) % N
				var i0 := base + i * N + a
				var i1 := base + i * N + a2
				var i2 := base + (i + 1) * N + a
				var i3 := base + (i + 1) * N + a2
				st.add_index(i0)
				st.add_index(i2)
				st.add_index(i1)
				st.add_index(i1)
				st.add_index(i2)
				st.add_index(i3)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = TeamModel.metal(Color("3a414c"), 0.5)
	_root.add_child(mi)
	# fascette nel colore della squadra
	var R: float = spread + r + 0.004
	var ncl: int = max(2, int(d.length() / 0.16))
	var cmat := TeamModel.metal(team, 0.4)
	for q in ncl:
		var idx := int(pts.size() * (q + 1.0) / (ncl + 1.0))
		_collar(pts[idx], tan[idx], R, 0.03, cmat)
	_collar(pts[1], tan[1], R + 0.008, 0.035, cmat)
	_collar(pts[pts.size() - 2], tan[pts.size() - 2], R + 0.008, 0.035, cmat)

func _collar(p: Vector3, t: Vector3, R: float, len: float, m: Material) -> void:
	var c := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = R
	cy.bottom_radius = R
	cy.height = len
	cy.radial_segments = 14
	cy.cap_top = true
	cy.cap_bottom = true
	c.mesh = cy
	c.material_override = m
	var up := _bz(t).normalized()
	var x := up.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(up).normalized()
	c.basis = Basis(x, up, z)
	c.position = _bz(p)
	_root.add_child(c)
