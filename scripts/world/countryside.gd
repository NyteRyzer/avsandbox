class_name Countryside
extends RefCounted
## What people have built outside the cities: farmsteads, a lookout and radio
## mast on the mountain, a desert motel, stilt cabins in the wetland, a
## lighthouse at the end of the keys. All of it sits on the lie of the land.


static func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, Terrain.height_at(x, z), z)


static func build(city: City) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 99
	_farms(city, r)
	_lookout(city)
	_motel(city)
	_cabins(city, r)
	_lighthouse(city)


## A place beside a named road: `t` along it, `off` metres to the right.
static func _beside(road: String, t: float, off: float) -> Dictionary:
	for path in Terrain.roads:
		if path["name"] == road:
			var pts: PackedVector3Array = path["pts"]
			var i := clampi(int(t * (pts.size() - 1)), 1, pts.size() - 2)
			var dir := (pts[i + 1] - pts[i - 1]).normalized()
			var side := Vector3(-dir.z, 0, dir.x)
			var p := pts[i] + side * off
			return {"pos": _ground(p.x, p.z), "yaw": atan2(-side.x * signf(off), -side.z * signf(off)), "road": pts[i]}
	return {}


static func _land(city: City, name: String, p: Vector3, district: String) -> void:
	city.landmarks.append({"name": name, "pos": p + Vector3.UP * 0.6, "district": district})


## A box placed relative to a spot on the ground, turned to face the road.
static func _box(city: City, at: Vector3, yaw: float, off: Vector3, size: Vector3, m: Material, solid := true) -> void:
	city.add_box(at + off.rotated(Vector3.UP, yaw), size, m, solid, yaw)


static func _roof(city: City, at: Vector3, yaw: float, w: float, d: float, y: float, rise: float, m: Material) -> void:
	var pitch := atan2(rise, d * 0.5)
	for s in [-1.0, 1.0]:
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, s * pitch)
		city.add_box_xf(Transform3D(b, at + Vector3(0, y + rise * 0.5, s * d * 0.25).rotated(Vector3.UP, yaw)), Vector3(w + 1.0, 0.2, Vector2(rise, d * 0.5).length() + 0.6), m, true)


static func _farms(city: City, r: RandomNumberGenerator) -> void:
	var built: Array[Vector3] = []
	var tries := 0
	while built.size() < 22 and tries < 900:
		tries += 1
		var x := r.randf_range(-2700.0, 3300.0)
		var z := r.randf_range(850.0, 2900.0)
		if Terrain.region_letter(x, z) != "a" or Terrain.road_distance(x, z) < 45.0 or Terrain.plate_distance(x, z) < 50.0:
			continue
		var p := _ground(x, z)
		if p.y < 0.6 or built.any(func(q): return q.distance_to(p) < 190.0):
			continue
		built.append(p)
		_farm(city, p, r.randf() * TAU, r)


static func _farm(city: City, p: Vector3, yaw: float, r: RandomNumberGenerator) -> void:
	var red: Material = city._shared(["#7a2c22", "#6e4a34", "#8a8478"][r.randi() % 3])
	var white: Material = city._shared("#d8d2c4")
	var tin: Material = city._shared("#6f7478")
	# Barn: tall doors, a pitched tin roof.
	_box(city, p, yaw, Vector3(0, 3.0, 0), Vector3(16, 7.0, 11), red)
	_roof(city, p, yaw, 16.0, 11.0, 6.4, 3.6, tin)
	for s in [-1.0, 1.0]:
		city.add_mesh(_gable(), red, Transform3D(Basis(Vector3.UP, yaw + PI * 0.5) * Basis.from_scale(Vector3(11, 3.6, 0.4)), p + Vector3(s * 7.7, 8.2, 0).rotated(Vector3.UP, yaw)))
	_box(city, p, yaw, Vector3(0, 2.2, 5.55), Vector3(4.4, 4.6, 0.15), white, false)
	_box(city, p, yaw, Vector3(0, 2.2, 5.6), Vector3(3.9, 4.2, 0.15), red, false)
	# Farmhouse across the yard.
	var h := _ground((p + Vector3(26, 0, 8).rotated(Vector3.UP, yaw)).x, (p + Vector3(26, 0, 8).rotated(Vector3.UP, yaw)).z)
	_box(city, h, yaw, Vector3(0, 2.8, 0), Vector3(10, 6.4, 8), white)
	_roof(city, h, yaw, 10.0, 8.0, 5.9, 2.8, city._shared("#4a4440"))
	for s in [-1.0, 1.0]:
		city.add_mesh(_gable(), white, Transform3D(Basis(Vector3.UP, yaw + PI * 0.5) * Basis.from_scale(Vector3(8, 2.8, 0.3)), h + Vector3(s * 4.8, 7.3, 0).rotated(Vector3.UP, yaw)))
		for y in [1.8, 4.6]:
			_box(city, h, yaw, Vector3(s * 3.0, y, 4.03), Vector3(1.2, 1.4, 0.1), city._window_mat(), false)
	_box(city, h, yaw, Vector3(0, 0.3, 5.2), Vector3(9, 0.4, 2.4), city._trunk_mat, false)
	_box(city, h, yaw, Vector3(0, 3.1, 5.2), Vector3(9.4, 0.2, 2.8), city._shared("#4a4440"), false)
	_box(city, h, yaw, Vector3(0, 1.5, 4.05), Vector3(1.1, 2.2, 0.1), city._shared("#6a2a22"), false)
	# Grain silos.
	for k in r.randi_range(1, 2):
		var q := p + Vector3(-12.5 - k * 5.0, 0, -2.0).rotated(Vector3.UP, yaw)
		var tube := CylinderMesh.new()
		tube.top_radius = 2.2
		tube.bottom_radius = 2.2
		tube.height = 11.0
		tube.radial_segments = 16
		city._mesh_instance(tube, Transform3D(Basis(), q + Vector3.UP * 5.0), tin)
		var dome := SphereMesh.new()
		dome.radius = 2.2
		dome.height = 2.6
		dome.radial_segments = 16
		dome.rings = 6
		city._mesh_instance(dome, Transform3D(Basis(), q + Vector3.UP * 10.5), tin)
		city.add_cylinder_collision(q + Vector3.UP * 5.0, 2.2, 11.0)
	for k in 3:
		var t := p + Vector3(16.0 + k * 9.0, 0, -9.0).rotated(Vector3.UP, yaw)
		city.plant("oak", _ground(t.x, t.z), r.randf_range(1.0, 1.3))


static var _prism: PrismMesh


static func _gable() -> PrismMesh:
	if _prism == null:
		_prism = PrismMesh.new()
		_prism.size = Vector3.ONE
	return _prism


## The top of the mountain: a lookout deck by the pass and a radio mast above.
static func _lookout(city: City) -> void:
	var best := Vector3.ZERO
	for path in Terrain.roads:
		if path["name"] == "Corvane Pass":
			for p in path["pts"]:
				if p.y > best.y:
					best = p
	if best == Vector3.ZERO:
		return
	var top := Vector3.ZERO
	for dx in range(-24, 25):
		for dz in range(-24, 25):
			var q := _ground(best.x + dx * 20.0, best.z + dz * 20.0)
			if q.y > top.y:
				top = q
	for k in 9:
		var w := 3.4 - k * 0.32
		for s in 4:
			var a := s * PI * 0.5 + PI * 0.25
			city.add_box(top + Vector3(cos(a) * w * 0.5, 3.0 + k * 6.0, sin(a) * w * 0.5), Vector3(0.22, 6.1, 0.22), city._steel_mat, false)
		city.add_box(top + Vector3.UP * (6.0 + k * 6.0), Vector3(w, 0.14, w), city._steel_mat, false, PI * 0.25)
	city.add_box(top + Vector3.UP * 60.0, Vector3(0.18, 14.0, 0.18), city._steel_mat, false)
	city.add_box(top + Vector3(6, 1.4, 0), Vector3(5, 3.4, 4), city._concrete_mat)
	_land(city, "Mount Corvane Summit", top + Vector3(0, 0.3, 6), "Mount Corvane")
	var deck := best + Vector3(0, -0.1, 13.0)
	city.add_box(deck, Vector3(14, 0.3, 9), city._trunk_mat)
	for k in 8:
		city.add_box(deck + Vector3(-6.8 + k * 1.94, 0.7, 4.4), Vector3(0.14, 1.2, 0.14), city._trunk_mat, false)
	city.add_box(deck + Vector3(0, 1.3, 4.4), Vector3(14, 0.14, 0.18), city._trunk_mat, false)
	_land(city, "Corvane Pass Lookout", deck + Vector3.UP * 0.3, "Mount Corvane")


## A low motel and filling station out in the desert.
static func _motel(city: City) -> void:
	var s := _beside("Scald Loop", 0.62, 38.0)
	if s.is_empty():
		return
	var p: Vector3 = s["pos"]
	var yaw: float = s["yaw"]
	var stucco: Material = city._shared("#c9a583")
	var teal: Material = city._shared("#3f7a78")
	_box(city, p, yaw, Vector3(0, -0.6, 4), Vector3(46, 1.6, 26), city._sidewalk_mat)
	_box(city, p, yaw, Vector3(0, 2.0, -2), Vector3(38, 3.8, 8), stucco)
	_box(city, p, yaw, Vector3(0, 4.0, -0.8), Vector3(40, 0.3, 11.5), teal)
	for k in 7:
		var x := -16.2 + k * 5.4
		_box(city, p, yaw, Vector3(x, 1.3, 2.03), Vector3(1.1, 2.2, 0.1), teal, false)
		_box(city, p, yaw, Vector3(x + 2.0, 1.7, 2.03), Vector3(1.7, 1.2, 0.1), city._window_mat(), false)
		_box(city, p, yaw, Vector3(x + 2.7, 2.1, 4.6), Vector3(0.16, 3.8, 0.16), city._rail_mat, false)
	for k in 4:
		var at := p + Vector3(-13.0 + k * 7.5, 0.6, 11.0).rotated(Vector3.UP, yaw)
		city.parked.append({"kind": "car", "xform": Transform3D(Basis(Vector3.UP, yaw), at)})
	_land(city, "Scald Motel", p + Vector3(0, 0.4, 8).rotated(Vector3.UP, yaw), "The Scald")


## Cabins on stilts with a boardwalk, off the causeway through the reeds.
static func _cabins(city: City, r: RandomNumberGenerator) -> void:
	for k in 5:
		var side := -1.0 if k % 2 == 0 else 1.0
		var s := _beside("Reedwater Causeway", 0.3 + k * 0.1, side * 34.0)
		if s.is_empty():
			return
		var p := Vector3(s["pos"].x, maxf(s["pos"].y, -0.4) + 1.5, s["pos"].z)
		var yaw: float = s["yaw"]
		var wood: Material = city._shared(["#5c4a38", "#6a5a48", "#4c4640"][r.randi() % 3])
		_box(city, p, yaw, Vector3(0, 0, 0), Vector3(12, 0.3, 11), city._trunk_mat)
		_box(city, p, yaw, Vector3(0, 1.7, -1.4), Vector3(8, 3.2, 6), wood)
		_roof(city, p + Vector3(0, 0, -1.4).rotated(Vector3.UP, yaw), yaw, 8.0, 6.0, 3.2, 1.8, city._shared("#5f5a54"))
		_box(city, p, yaw, Vector3(0, 1.3, 1.65), Vector3(1.0, 2.1, 0.1), city._shared("#3c5a52"), false)
		_box(city, p, yaw, Vector3(2.4, 1.8, 1.65), Vector3(1.3, 1.1, 0.1), city._window_mat(), false)
		for sx in [-1.0, 0.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_box(city, p, yaw, Vector3(sx * 5.4, -1.5, sz * 4.8), Vector3(0.3, 3.0, 0.3), city._trunk_mat, false)
		# Boardwalk back to the road
		var road: Vector3 = s["road"]
		var a := p + Vector3(0, 0, 5.4).rotated(Vector3.UP, yaw)
		var b := road + (a - road).normalized() * 7.0
		b.y = road.y
		a.y = p.y
		city.add_box_xf(Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), (a + b) * 0.5), Vector3(2.0, 0.2, a.distance_to(b) + 0.6), city._trunk_mat)
		if k == 2:
			_land(city, "Reedwater Landing", p + Vector3(3.5, 0.3, 4).rotated(Vector3.UP, yaw), "Reedwater")


static func _lighthouse(city: City) -> void:
	var s := _beside("Keys Highway", 0.985, 32.0)
	if s.is_empty():
		return
	var p: Vector3 = s["pos"]
	p.y = maxf(p.y, 0.2)
	for k in 6:
		var tube := CylinderMesh.new()
		tube.bottom_radius = 3.2 - k * 0.26
		tube.top_radius = 3.2 - (k + 1) * 0.26
		tube.height = 5.0
		tube.radial_segments = 20
		city._mesh_instance(tube, Transform3D(Basis(), p + Vector3.UP * (2.0 + k * 5.0)), city._shared("#d9d5cb" if k % 2 == 0 else "#8a2f28"))
	city.add_cylinder_collision(p + Vector3.UP * 14.5, 2.6, 30.0)
	city.add_cylinder_collision(p + Vector3.UP * 29.7, 2.6, 0.5)
	var gallery := CylinderMesh.new()
	gallery.top_radius = 2.6
	gallery.bottom_radius = 2.6
	gallery.height = 0.4
	city._mesh_instance(gallery, Transform3D(Basis(), p + Vector3.UP * 29.7), city._dark_mat)
	var lamp := CylinderMesh.new()
	lamp.top_radius = 1.1
	lamp.bottom_radius = 1.1
	lamp.height = 2.2
	city._mesh_instance(lamp, Transform3D(Basis(), p + Vector3.UP * 31.0), city._lamp_mat)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.1
	cap.bottom_radius = 1.7
	cap.height = 1.4
	city._mesh_instance(cap, Transform3D(Basis(), p + Vector3.UP * 32.8), city._shared("#8a2f28"))
	_land(city, "Lantern Point Light", p + Vector3(5, 0.2, 0), "Lantern Keys")
