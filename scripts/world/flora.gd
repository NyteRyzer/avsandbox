class_name Flora
extends RefCounted
## Plants and rocks, modelled in code: trunks that taper and fork, leaves in
## uneven clumps, drooping palm fronds. Each kind has a full model for close up
## and a light one for the distance, drawn in batches.

const NEAR := 170.0
const REACH := {"oak": 1100.0, "pine": 1300.0, "palm": 1000.0, "mangrove": 700.0, "rock": 700.0, "cactus": 500.0,
	"bush": 320.0, "scrub": 280.0, "reeds": 240.0, "street": 700.0}
const BARK := Color("#4b3a2b")

static var _meshes := {}
static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/foliage.gdshader")
	return _mat


## Batches of one kind: the full model near the camera, the light one beyond.
static func scatter(parent: Node3D, kind: String, list: Array, tint := Color.WHITE) -> void:
	if list.is_empty():
		return
	var center := Vector3.ZERO
	for xf in list:
		center += xf.origin
	center /= list.size()
	var reach := 0.0
	for xf in list:
		reach = maxf(reach, center.distance_to(xf.origin))
	for far in [false, true]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh(kind, far)
		mm.instance_count = list.size()
		for k in list.size():
			mm.set_instance_transform(k, Transform3D(list[k].basis, list[k].origin - center))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = center
		if tint != Color.WHITE:
			var m := material().duplicate() as ShaderMaterial
			m.set_shader_parameter("tint", tint)
			mmi.material_override = m
		else:
			mmi.material_override = material()
		var split := NEAR + reach
		if far:
			mmi.visibility_range_begin = split
			mmi.visibility_range_end = REACH[kind] + reach
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mmi.visibility_range_end = split
		parent.add_child(mmi)


static func mesh(kind: String, far := false) -> ArrayMesh:
	var key := kind + ("-far" if far else "")
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r := RandomNumberGenerator.new()
		r.seed = hash(kind)
		match kind:
			"oak": _oak(st, r, far, 1.0)
			"street": _oak(st, r, far, 0.72)
			"pine": _pine(st, r, far)
			"palm": _palm(st, r, far)
			"mangrove": _mangrove(st, r, far)
			"bush": _clump(st, r, Vector3(0, 0.55, 0), 1.0, Color("#3f5a2c"), 1 if not far else 0, 3 if not far else 1)
			"scrub": _clump(st, r, Vector3(0, 0.35, 0), 0.7, Color("#7a7348"), 1 if not far else 0, 2 if not far else 1)
			"cactus": _cactus(st, far)
			"rock": _blob(st, r, Vector3(0, 0.6, 0), Vector3(1.5, 1.05, 1.25), Color("#6b655c"), 2 if not far else 1, 0.34, 0.0)
			"reeds": _reeds(st, r, far)
		_meshes[key] = st.commit()
	return _meshes[key]


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	st.set_color(ca); st.set_normal(na); st.add_vertex(a)
	st.set_color(cb); st.set_normal(nb); st.add_vertex(b)
	st.set_color(cc); st.set_normal(nc); st.add_vertex(c)


## A tapered limb. Vertex alpha is how much the wind moves that point.
static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides := 7, sway := 0.0) -> void:
	var up := (b - a).normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(up)
	var ca := Color(col, 0.0)
	var cb := Color(col.lightened(0.05), sway)
	for k in sides:
		var a0 := k * TAU / sides
		var a1 := (k + 1) * TAU / sides
		var n0 := x * cos(a0) + z * sin(a0)
		var n1 := x * cos(a1) + z * sin(a1)
		_tri(st, a + n0 * ra, b + n0 * rb, a + n1 * ra, n0, n0, n1, ca, cb, ca)
		_tri(st, a + n1 * ra, b + n0 * rb, b + n1 * rb, n1, n0, n1, ca, cb, cb)


## A lumpy ball: an icosphere pushed in and out, darker underneath.
static func _blob(st: SurfaceTool, r: RandomNumberGenerator, at: Vector3, size: Vector3, col: Color, detail: int, rough: float, sway: float) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var tris := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var faces := []
	for f in tris:
		faces.append([v[f[0]].normalized(), v[f[1]].normalized(), v[f[2]].normalized()])
	for d in detail:
		var next := []
		for f in faces:
			var ab: Vector3 = ((f[0] + f[1]) * 0.5).normalized()
			var bc: Vector3 = ((f[1] + f[2]) * 0.5).normalized()
			var ca: Vector3 = ((f[2] + f[0]) * 0.5).normalized()
			next.append_array([[f[0], ab, ca], [ab, f[1], bc], [ca, bc, f[2]], [ab, bc, ca]])
		faces = next
	var bump := FastNoiseLite.new()
	bump.seed = r.randi() % 10000
	bump.frequency = 0.9
	for f in faces:
		var p := []
		var c := []
		for q in f:
			var push := 1.0 + bump.get_noise_3dv(q * 1.6) * rough * 2.0
			p.append(at + q * push * size)
			var light := clampf(0.62 + q.y * 0.3 + bump.get_noise_3dv(q * 4.0) * 0.35, 0.35, 1.15)
			c.append(Color(col.r * light, col.g * light, col.b * light, sway))
		var flat: Vector3 = (p[2] - p[0]).cross(p[1] - p[0]).normalized()
		if flat.dot(f[0]) < 0.0:
			flat = -flat
		_tri(st, p[0], p[2], p[1], (f[0] + flat).normalized(), (f[2] + flat).normalized(), (f[1] + flat).normalized(), c[0], c[2], c[1])


static func _clump(st: SurfaceTool, r: RandomNumberGenerator, at: Vector3, size: float, col: Color, detail: int, count: int) -> void:
	for k in count:
		var off := Vector3(r.randf_range(-0.6, 0.6), r.randf_range(-0.1, 0.15), r.randf_range(-0.6, 0.6)) * size * (0.0 if count == 1 else 1.0)
		_blob(st, r, at * size + off, Vector3(0.85, 0.7, 0.85) * size, col.lightened(r.randf() * 0.08), detail, 0.3, 0.15)


static func _oak(st: SurfaceTool, r: RandomNumberGenerator, far: bool, s: float) -> void:
	var fork := Vector3(0.1, 3.0, 0.05) * s
	_limb(st, Vector3(0, -0.3, 0), fork, 0.34 * s, 0.2 * s, BARK, 4 if far else 8)
	var green := Color("#44602b")
	if far:
		_blob(st, r, Vector3(0, 5.0, 0) * s, Vector3(2.7, 2.1, 2.7) * s, green, 1, 0.3, 0.2)
		return
	for k in 5:
		var ang := k * TAU / 5.0 + r.randf() * 0.7
		var tip := fork + Vector3(cos(ang) * r.randf_range(1.2, 1.7), r.randf_range(1.1, 2.0), sin(ang) * r.randf_range(1.2, 1.7)) * s
		_limb(st, fork, tip, 0.15 * s, 0.06 * s, BARK, 5, 0.1)
		_blob(st, r, tip + Vector3.UP * 0.3 * s, Vector3(1.35, 1.05, 1.35) * s * r.randf_range(0.85, 1.15), green.lightened(r.randf() * 0.08), 2, 0.3, 0.25)
	_blob(st, r, fork + Vector3(0, 2.9, 0) * s, Vector3(1.6, 1.2, 1.6) * s, green.lightened(0.06), 2, 0.3, 0.3)


static func _pine(st: SurfaceTool, r: RandomNumberGenerator, far: bool) -> void:
	_limb(st, Vector3(0, -0.3, 0), Vector3(0, 8.6, 0), 0.28, 0.05, BARK, 4 if far else 7, 0.2)
	var green := Color("#2b4429")
	var tiers := 3 if far else 7
	var arms := 6 if far else 11
	for k in tiers:
		var f := float(k) / tiers
		var y := 1.7 + f * 7.0
		var rad := lerpf(2.4, 0.5, f)
		var drop := lerpf(1.1, 0.7, f) * (1.8 if far else 1.0)
		var turn := r.randf() * TAU
		var top := Vector3(0, y + (3.0 if far else 1.35), 0)
		for a in arms:
			var a0 := turn + a * TAU / arms
			var a1 := a0 + TAU / arms
			var am := (a0 + a1) * 0.5
			var tip := rad * r.randf_range(0.82, 1.12)
			var p := Vector3(cos(am) * tip, y - drop * 0.45, sin(am) * tip)
			var q0 := Vector3(cos(a0) * rad * 0.62, y + drop * 0.12, sin(a0) * rad * 0.62)
			var q1 := Vector3(cos(a1) * rad * 0.62, y + drop * 0.12, sin(a1) * rad * 0.62)
			var n := Vector3(cos(am), 0.75, sin(am)).normalized()
			var dark := Color(green.darkened(0.35), 0.05)
			var lit := Color(green.lightened(0.1 + r.randf() * 0.06), 0.25)
			_tri(st, top, q0, p, n, n, n, dark, dark, lit)
			_tri(st, top, p, q1, n, n, n, dark, lit, dark)


static func _palm(st: SurfaceTool, r: RandomNumberGenerator, far: bool) -> void:
	var p := Vector3(0, -0.2, 0)
	var rings := 3 if far else 7
	for k in rings:
		var f := float(k + 1) / rings
		var q := Vector3(1.5 * f * f, 8.4 * f, 0.3 * f)
		_limb(st, p, q, lerpf(0.3, 0.17, f - 1.0 / rings), lerpf(0.3, 0.17, f), Color("#7a6850").darkened(0.08 * (k % 2)), 4 if far else 7, 0.15 * f)
		p = q
	var fronds := 7 if far else 13
	var segs := 2 if far else 5
	for k in fronds:
		var ang := k * TAU / fronds + r.randf() * 0.2
		var dir := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-dir.z, 0, dir.x)
		var lift := r.randf_range(0.3, 1.5)
		var last := p
		var last_w := 0.12
		for s in segs:
			var f := float(s + 1) / segs
			var q := p + dir * 3.4 * f + Vector3.UP * (lift * f * 1.6 - 3.0 * f * f)
			var w := 0.55 * sin(PI * minf(f * 0.85 + 0.12, 1.0)) + 0.02
			var col := Color("#4c6b2c").lightened(0.1 * f)
			for edge in [-1.0, 1.0]:
				var n: Vector3 = (Vector3.UP + side * edge * 0.6).normalized()
				var droop := Vector3.DOWN * 0.22
				var a0: Vector3 = last + side * edge * last_w + droop
				var b0: Vector3 = q + side * edge * w + droop
				var c0 := Color(col.darkened(0.25), 0.3 * f)
				var c1 := Color(col, 0.4 * f)
				_tri(st, last, a0, q, n, n, n, c1, c0, c1)
				_tri(st, q, a0, b0, n, n, n, c1, c0, c0)
			last = q
			last_w = w


static func _mangrove(st: SurfaceTool, r: RandomNumberGenerator, far: bool) -> void:
	var fork := Vector3(0, 1.5, 0)
	for k in (3 if far else 7):
		var ang := k * TAU / (3.0 if far else 7.0)
		_limb(st, Vector3(cos(ang) * 1.1, -0.6, sin(ang) * 1.1), fork, 0.07, 0.11, Color("#5a4c3c"), 4)
	_limb(st, fork, Vector3(0.2, 3.0, 0), 0.18, 0.1, Color("#5a4c3c"), 4 if far else 6)
	for k in (1 if far else 4):
		_blob(st, r, Vector3(0, 3.5, 0) + Vector3(r.randf_range(-1.1, 1.1), r.randf_range(-0.3, 0.5), r.randf_range(-1.1, 1.1)) * (0.0 if far else 1.0),
			Vector3(1.9, 1.1, 1.9) * (1.3 if far else 0.9), Color("#3d5a30"), 1 if far else 2, 0.3, 0.15)


static func _cactus(st: SurfaceTool, far: bool) -> void:
	var g := Color("#4f6a3c")
	var n := 5 if far else 9
	_limb(st, Vector3(0, -0.2, 0), Vector3(0, 3.6, 0), 0.3, 0.26, g, n)
	_limb(st, Vector3(0, 3.6, 0), Vector3(0, 3.85, 0), 0.26, 0.06, g, n)
	for s in [-1.0, 1.0]:
		var y := 1.5 if s < 0.0 else 2.0
		_limb(st, Vector3(0, y, 0), Vector3(s * 0.9, y + 0.15, 0), 0.17, 0.17, g, n)
		_limb(st, Vector3(s * 0.9, y + 0.05, 0), Vector3(s * 0.95, y + 1.3, 0), 0.18, 0.15, g, n)
		_limb(st, Vector3(s * 0.95, y + 1.3, 0), Vector3(s * 0.95, y + 1.48, 0), 0.15, 0.03, g, n)


static func _reeds(st: SurfaceTool, r: RandomNumberGenerator, far: bool) -> void:
	for k in (8 if far else 34):
		var at := Vector3(r.randf_range(-1.8, 1.8), -0.4, r.randf_range(-1.8, 1.8))
		var h := r.randf_range(1.3, 2.3)
		var w := 0.12 if far else 0.05
		var ang := r.randf() * TAU
		var side := Vector3(cos(ang), 0, sin(ang)) * w
		var tip := at + Vector3(r.randf_range(-0.4, 0.4), h, r.randf_range(-0.4, 0.4))
		var a := Color(Color("#4a5a2c"), 0.0)
		var b := Color(Color("#8c8a50"), 0.5)
		_tri(st, at - side, tip, at + side, Vector3.UP, Vector3.UP, Vector3.UP, a, b, a)
