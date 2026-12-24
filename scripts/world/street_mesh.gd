class_name StreetMesh
extends RefCounted
## Draws a city's streets: asphalt under everything, a painted ribbon along
## each open street, a kerbed pavement for each block, and grass out to the
## countryside.

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _c := PackedColorArray()


static func build(city: City, st: Streets, land: Rect2, index: int) -> void:
	var base := StreetMesh.new()
	base._fill(st.outline, 0.03)
	base._put(city, city._asphalt_mat)
	var paint := StreetMesh.new()
	for e in st.edges:
		if e["open"]:
			paint._ribbon(e, st, City.STYLES[index].get("rural", false))
	paint._put(city, city._street_mat)
	var paths := StreetMesh.new()
	var greens := StreetMesh.new()
	for j in st.n:
		for i in st.n:
			var f := st.fit(i, j, true)
			(greens if st.corners.has(Vector2i(i, j)) or City.is_field(index, i, j) else paths)._pavement(st.pavement(i, j), f["at"], f["yaw"])
	paths._put(city, city._pavement_mat)
	greens._put(city, city._grass_mat)
	# The countryside's own ground, from the edge of town to the edge of the
	# city's land, so there is no seam between the two.
	var grass := StreetMesh.new()
	const TILE := 30.5
	for x in int(land.size.x / TILE):
		for z in int(land.size.y / TILE):
			var r := Rect2(land.position + Vector2(x, z) * TILE, Vector2(TILE, TILE))
			var tile := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
			var from_edge := minf(minf(x, z), minf(int(land.size.x / TILE) - 1 - x, int(land.size.y / TILE) - 1 - z))
			if from_edge > 11.0:
				continue
			for piece in Geometry2D.clip_polygons(tile, st.outline):
				grass._fill(piece, 0.0)
	for v in grass._v:
		var c := Terrain.color_at(v.x, v.z)
		grass._c.append(Color(c.r, c.g, c.b, 0.0))
	grass._put(city, city.terrain.ground_mat)


func _tri(a: Vector3, b: Vector3, c: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, wa := Vector2.ZERO, wb := Vector2.ZERO, wc := Vector2.ZERO) -> void:
	# Front faces are clockwise seen from above.
	var up := (b - a).cross(c - a)
	if up.y > 0.0:
		_tri(a, c, b, ua, uc, ub, wa, wc, wb)
		return
	_v.append_array([a, b, c])
	_uv.append_array([ua, ub, uc])
	_uv2.append_array([wa, wb, wc])
	for k in 3:
		_n.append(Vector3.UP)


func _fill(poly: PackedVector2Array, y: float) -> void:
	var ids := Geometry2D.triangulate_polygon(poly)
	if ids.is_empty():
		push_warning("A street outline could not be filled")
	for k in range(0, ids.size(), 3):
		var a := poly[ids[k]]
		var b := poly[ids[k + 1]]
		var c := poly[ids[k + 2]]
		_tri(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y))


func _ribbon(e: Dictionary, st: Streets, lane_only: bool) -> void:
	var pts: PackedVector2Array = e["pts"]
	# Country lanes have no crossings painted on them.
	var info := Vector2(e["length"], 0.0 if lane_only else (1.0 if st.is_junction(e["a"]) else 0.0) + (2.0 if st.is_junction(e["b"]) else 0.0))
	var sides := []
	for k in pts.size():
		var d := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var out := Streets.right_of(d) * Streets.KERB
		sides.append([Vector3(pts[k].x - out.x, 0.05, pts[k].y - out.y), Vector3(pts[k].x + out.x, 0.05, pts[k].y + out.y)])
	for k in pts.size() - 1:
		var u0 := Vector2(-Streets.KERB, e["cum"][k])
		var u1 := Vector2(Streets.KERB, e["cum"][k])
		var u2 := Vector2(-Streets.KERB, e["cum"][k + 1])
		var u3 := Vector2(Streets.KERB, e["cum"][k + 1])
		_tri(sides[k][0], sides[k][1], sides[k + 1][0], u0, u1, u2, info, info, info)
		_tri(sides[k][1], sides[k + 1][1], sides[k + 1][0], u1, u3, u2, info, info, info)


## A raised pavement. UV.x is metres in from the kerb, UV2 the block's own
## directions, so the slabs line up with the street.
func _pavement(poly: PackedVector2Array, at: Vector2, yaw: float) -> void:
	const TOP := 0.16
	var inset: Array = Geometry2D.offset_polygon(poly, -0.32)
	var own := func(p: Vector2) -> Vector2: return (p - at).rotated(yaw)
	if inset.size() == 1:
		var ids := Geometry2D.triangulate_polygon(inset[0])
		for k in range(0, ids.size(), 3):
			var a: Vector2 = inset[0][ids[k]]
			var b: Vector2 = inset[0][ids[k + 1]]
			var c: Vector2 = inset[0][ids[k + 2]]
			_tri(Vector3(a.x, TOP, a.y), Vector3(b.x, TOP, b.y), Vector3(c.x, TOP, c.y), Vector2.ONE, Vector2.ONE, Vector2.ONE, own.call(a), own.call(b), own.call(c))
	# The kerb: a pale stone rim just above the slabs, and its face.
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		var d := (b - a).normalized()
		var into := Streets.right_of(d) * 0.4
		var y := TOP - 0.004
		_tri(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(b.x + into.x, y, b.y + into.y), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, own.call(a), own.call(b), own.call(b))
		_tri(Vector3(a.x, y, a.y), Vector3(b.x + into.x, y, b.y + into.y), Vector3(a.x + into.x, y, a.y + into.y), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, own.call(a), own.call(b), own.call(a))
		var face := Vector3(-into.x, 0, -into.y).normalized()
		for v in [Vector3(a.x, 0, a.y), Vector3(b.x, y, b.y), Vector3(b.x, 0, b.y), Vector3(a.x, 0, a.y), Vector3(a.x, y, a.y), Vector3(b.x, y, b.y)]:
			_v.append(v)
			_n.append(face)
			_uv.append(Vector2.ZERO)
			_uv2.append(own.call(Vector2(v.x, v.z)))


func _put(city: City, m: Material) -> void:
	if _v.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	if not _c.is_empty():
		arrays[Mesh.ARRAY_COLOR] = _c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	city._mesh_instance(mesh, Transform3D(), m)
