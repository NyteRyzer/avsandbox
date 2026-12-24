class_name Facades
extends Node3D
## Real walls near the player: brick, stone and metal kit panels (Quaternius
## Downtown City MegaKit, CC0) laid over the lower floors of the generated
## buildings, topped by a cornice. Looks only: the boxes keep the collision.
## Buildings are dressed one per tick as you approach and undressed behind you.

const DIR := "res://models/quaternius/city/"
const PANEL := Vector2(2.0, 3.0)
const NEAR := 65.0
const FAR := 90.0
const MAX_FLOORS := 6
const OUT := 0.27          # panels are 0.25 m deep; clear the box and shop glass
const DOOR_GAP := 4.0
## ground window, ground wall, floor window, floor wall, cornice, corner column
const STYLES := [
	["Trim_FirstFloor_Window_001", "Trim_Plain_3", "Brick_Window_CurvedDouble", "Brick_Plain_3", "Cornice_Trim_Center", ""],
	["Trim_FirstFloor_Window_001", "Trim_Plain_3", "Trim_Window", "Trim_Plain_3", "Cornice_Trim_Center", "Trim_Column"],
	["Metal_FirstFloor_Window", "Metal_FirstFloor_Wall", "Metal_FullWindow", "Metal_FullWindow", "Cornice_Metal_Center", "Metal_Column"],
	["Metal_FirstFloor_Window", "Metal_FirstFloor_Wall", "Metal_Window", "Brick_Plain_3", "Cornice_Metal_Center", "Metal_Column"],
	["Metal_FirstFloor_Window", "Metal_FirstFloor_Wall", "Brick_Window_Trim", "Brick_Plain_3", "Cornice_Trim_Center", ""],
	["Trim_FirstFloor_Window_001", "Trim_Plain_3", "Brick_RedWhite_DoubleWindow", "Brick_Plain_3", "Cornice_Trim_Center", "Trim_Column"],
	["Metal_FirstFloor_Window", "Metal_FirstFloor_Wall", "Brick_Inset_Window_Curved", "Brick_Plain_3", "Cornice_Metal_Center", ""],
]
## Windows that take two bays.
const WIDE := ["Brick_Window_CurvedDouble", "Metal_Window", "Brick_RedWhite_DoubleWindow", "Brick_Inset_Window_Curved"]

static var _pieces := {}
static var _room: StandardMaterial3D

var city: City
var dressed := {}          # building dictionary's rect -> Node3D
var _t := 0.0


static func piece(n: String) -> Mesh:
	if _pieces.has(n):
		return _pieces[n]
	var scene := (load(DIR + n + ".gltf") as PackedScene).instantiate()
	var found := scene.find_children("*", "MeshInstance3D", true, false)
	var src: Mesh = (scene as MeshInstance3D).mesh if scene is MeshInstance3D else (found[0] as MeshInstance3D).mesh
	var mesh: Mesh = src.duplicate()
	scene.free()
	if _room == null:
		_room = StandardMaterial3D.new()
		_room.albedo_texture = load(DIR + "T_dark_interior.png")
		_room.emission_enabled = true
		_room.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		_room.emission_texture = load(DIR + "T_lit_interior_1.png")
		_room.emission_energy_multiplier = 0.15
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		var kind := m.resource_name if m else ""
		if m is BaseMaterial3D and m.vertex_color_use_as_albedo:
			# The kit keeps its "wear" mask in the vertex colours. Used as paint
			# it blackens the brick and turns the trims red.
			m = m.duplicate()
			m.vertex_color_use_as_albedo = false
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m.normal_scale = 0.6
			for slot in [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL, BaseMaterial3D.TEXTURE_ROUGHNESS]:
				var tex: Texture2D = m.get_texture(slot)
				if tex and tex.resource_path.get_file() != "" and not tex.get_image().has_mipmaps():
					m.set_texture(slot, City.wall_texture(tex.resource_path.get_file()))
			mesh.surface_set_material(i, m)
		if kind.begins_with("MI_FakeInterior"):
			mesh.surface_set_material(i, _room)
		elif kind == "MI_Glass":
			var g := StandardMaterial3D.new()
			g.albedo_color = Color(0.45, 0.6, 0.7, 0.28)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.roughness = 0.08
			g.metallic = 0.4
			mesh.surface_set_material(i, g)
	_pieces[n] = mesh
	return mesh


## Style for a building, matching its far wall (-1: not known). Brick comes in
## four versions.
static func style_for(rect: Rect2, h: float, walls := -1) -> int:
	if walls == 2 or (walls < 0 and h > 90.0):
		return 2
	if walls == 1 or walls == 3:
		return walls
	return [0, 4, 5, 6][absi(int(rect.position.x * 3.0 + rect.position.y * 7.0)) % 4]


## Panel transforms by piece name. Pure, so it can be tested without a world.
static func layout(rect: Rect2, h: float, doors: Array, walls := -1) -> Dictionary:
	var out := {}
	var st: Array = STYLES[style_for(rect, h, walls)]
	var floors := mini(MAX_FLOORS, int((h - 1.0) / PANEL.y))
	if floors < 1 or rect.size.x < 6.0 or rect.size.y < 6.0:
		return out
	var c := rect.get_center()
	for face in 4:
		var yaw := face * PI * 0.5
		var n := Vector3(sin(yaw), 0, cos(yaw))       # outward; panels face +Z
		var along := Vector3(cos(yaw), 0, -sin(yaw))
		var width := rect.size.x if face % 2 == 0 else rect.size.y
		var depth := rect.size.y if face % 2 == 0 else rect.size.x
		var cols := int(round((width + OUT * 2.0) / PANEL.x))
		var sx := (width + OUT * 2.0) / (cols * PANEL.x)
		var face_basis := Basis(along * sx, Vector3.UP, n)
		var base := Vector3(c.x, 0, c.y) + n * (depth * 0.5 + OUT)
		for col in cols:
			var p := base + along * ((col + 0.5) * PANEL.x * sx - (width + OUT * 2.0) * 0.5)
			for f in floors:
				if f < 2 and _by_door(p, doors):
					continue
				var y := Vector3.UP * f * PANEL.y
				var solid := col == 0 or col == cols - 1
				if f > 0 and WIDE.has(st[2]):
					# Pairs of bays: windows fill two, what is left over is wall.
					var pair := (col - 1) / 2
					if not solid and pair * 2 + 2 < cols - 1 and pair % 4 != 3 and not (f < 2 and (_by_door(p + along * PANEL.x, doors) or _by_door(p - along * PANEL.x, doors))):
						if col % 2 == 1:
							_put(out, st[2], Transform3D(face_basis, p + along * PANEL.x * sx * 0.5 + y))
						continue
					solid = true
				elif f > 0 and col % 4 == 3:
					solid = true
				_put(out, st[(0 if f == 0 else 2) + (1 if solid else 0)], Transform3D(face_basis, p + y))
				if f > 0 and not solid and st[2] == "Brick_Window_Trim" and (col * 7 + f * 5 + face) % 6 == 0:
					_put(out, "Prop_ACUnit", Transform3D(face_basis, p + y + Vector3.UP * 0.35 + n * 0.05))
			_put(out, st[4], Transform3D(face_basis, p + Vector3.UP * floors * PANEL.y))
		if st[5] != "":
			var corner := base - along * (width * 0.5 + OUT)
			for f in floors:
				if f < 2 and _by_door(corner, doors):
					continue
				var part: String = "_Bottom" if f == 0 else ("_Top" if f == floors - 1 else "_Center")
				_put(out, st[5] + part, Transform3D(Basis(along, Vector3.UP, n), corner + Vector3.UP * f * PANEL.y))
	return out


static func _put(out: Dictionary, name: String, xf: Transform3D) -> void:
	if not out.has(name):
		out[name] = []
	out[name].append(xf)


static func _by_door(p: Vector3, doors: Array) -> bool:
	for d in doors:
		if Vector2(d.x - p.x, d.z - p.z).length() < DOOR_GAP:
			return true
	return false


static func _distance(rect: Rect2, p: Vector3) -> float:
	var q := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.z, rect.position.y, rect.end.y))
	return q.distance_to(Vector2(p.x, p.z))


func dress(b: Dictionary) -> void:
	var node := Node3D.new()
	add_child(node)
	dressed[b["rect"]] = node
	# Laid out square, then turned to match the building.
	var c := (b["rect"] as Rect2).get_center()
	var mid := Vector3(c.x, 0, c.y)
	node.transform = Transform3D(Basis(), mid) * Transform3D(Basis(Vector3.UP, float(b.get("yaw", 0.0)))) * Transform3D(Basis(), -mid)
	var back := node.transform.affine_inverse()
	var doors: Array = city.doors.map(func(d): return back * (d["pos"] as Vector3))
	doors.append_array(city.landmarks.map(func(l): return back * (l["pos"] as Vector3)))
	var sets := layout(b["rect"], b["h"], doors, int(b.get("walls", -1)))
	for name in sets:
		var list: Array = sets[name]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = piece(name)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # the box casts it
		node.add_child(mmi)


func clear() -> void:
	for n in dressed.values():
		n.queue_free()
	dressed.clear()


## Lamps behind the kit windows come on with the rest of the city.
static func set_night(f: float) -> void:
	if _room == null:
		piece("Trim_Window")
	_room.emission_energy_multiplier = 0.12 + 0.75 * f
	_room.emission = Color(1.0, 0.8, 0.55)
	_room.albedo_color = Color(1.0, 0.93, 0.82)


## Dresses the nearest bare building and undresses the ones left behind.
func update_around(p: Vector3) -> void:
	for r in dressed.keys():
		if _distance(r, dressed[r].transform.affine_inverse() * p) > FAR:
			dressed[r].queue_free()
			dressed.erase(r)
	var best := {}
	var best_d := NEAR
	for b in city.buildings_near(p, NEAR):
		var c := (b["rect"] as Rect2).get_center()
		var local := (p - Vector3(c.x, 0, c.y)).rotated(Vector3.UP, -float(b.get("yaw", 0.0))) + Vector3(c.x, 0, c.y)
		var d := _distance(b["rect"], local)
		if d < best_d and float(b["h"]) >= 6.0 and not b.get("house", false) and not b.get("upper", false) and not dressed.has(b["rect"]):
			best_d = d
			best = b
	if not best.is_empty():
		dress(best)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or city == null or not is_instance_valid(city) or Game.player == null or not is_instance_valid(Game.player):
		return
	_t = 0.12
	update_around(Game.player.global_position)
