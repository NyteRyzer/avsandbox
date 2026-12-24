class_name Feathers
extends RefCounted
## Bird wings made of single feathers: long primaries fanned from the hand,
## secondaries along the forearm, and three rows of coverts over them. The
## wing folds at the wrist. One mesh for each half, shared by everyone.

static var _shader: Shader
static var _cache := {}


## A wing in the parent's space (back is +Z). Its child "Outer" is the hand.
static func wing(parent: Node3D, side: float, tone: Color, tip: Color, metal := 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Wing"
	parent.add_child(root)
	var outer := Node3D.new()
	outer.name = "Outer"
	outer.position = Vector3(0.5 * side, 0.2, 0.0)
	root.add_child(outer)
	for half in ["inner", "outer"]:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh(half, side)
		if _shader == null:
			_shader = load("res://shaders/feather.gdshader")
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("tone", tone)
		m.set_shader_parameter("tip", tip)
		m.set_shader_parameter("metal", metal)
		mi.material_override = m
		(root if half == "inner" else outer).add_child(mi)
	return root


static func _mesh(half: String, side: float) -> ArrayMesh:
	var key := "%s%d" % [half, int(side)]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rows from the longest feathers to the scale-like ones on the leading edge.
	var rows := [[0.0, 1.0, 1.0], [0.022, 0.52, 0.85], [0.036, 0.32, 0.8], [0.048, 0.18, 0.75]]
	for r in rows.size():
		var row: Array = rows[r]
		var n: int = (11 if half == "outer" else 12) + r * 3
		for i in n:
			var t := i / float(n - 1)
			var at: Vector3
			var angle: float
			var long: float
			if half == "outer":
				# t: 0 = wrist, 1 = wing tip
				at = Vector3(0.27 * t, 0.05 * sin(t * PI * 0.5), 0)
				angle = lerpf(-86.0, 12.0, pow(t, 1.25))
				long = lerpf(0.62, 0.92, sin(t * PI * 0.62))
			else:
				# t: 0 = shoulder, 1 = wrist
				at = Vector3(0.5 * t, 0.2 * t + 0.05 * sin(t * PI), 0)
				angle = lerpf(-104.0, -86.0, t)
				long = lerpf(0.42, 0.62, t)
			var a := deg_to_rad(angle)
			for face in ([1.0, -1.0] if r > 0 else [1.0]):
				_feather(st, at + Vector3(0, 0, face * (row[0] as float) * 0.55 + 0.0025 * (i % 3)), Vector2(cos(a), sin(a)), long * row[1], (0.052 if r == 0 else 0.046) * row[2], side, 1.0 - row[1], fmod(i * 0.37 + r * 0.21, 1.0))
	st.generate_tangents()
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


## One vane: rounded at the tip, cupped, with a slight backward sweep.
static func _feather(st: SurfaceTool, at: Vector3, d: Vector2, long: float, wide: float, side: float, row: float, seed: float) -> void:
	var across := Vector2(-d.y, d.x)
	var grid := []
	for j in 8:
		var v := j / 7.0
		var w := wide * minf(1.0, 0.35 + v * 3.0) * sqrt(maxf(0.0, 1.0 - pow(v, 5.0)))
		var line := []
		for i in 5:
			var u := i / 2.0 - 1.0
			var lead := 0.72 if u > 0.0 else 1.0      # the leading vane is narrower
			var q := d * long * v + across * (u * w * lead - 0.05 * long * v * v)
			line.append([Vector3((at.x + q.x) * side, at.y + q.y, at.z + 0.05 * long * v * v - 0.012 * u * u + u * 0.006), Vector2(u, v)])
		grid.append(line)
	for j in 7:
		for i in 4:
			for k in [[j, i], [j + 1, i], [j, i + 1], [j, i + 1], [j + 1, i], [j + 1, i + 1]]:
				var c: Array = grid[k[0]][k[1]]
				st.set_uv(c[1])
				st.set_color(Color(row, seed, 0))
				st.set_normal(Vector3((c[1] as Vector2).x * 0.35 * side, 0, 1).normalized())
				st.add_vertex(c[0])
