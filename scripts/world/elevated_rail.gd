class_name ElevatedRail
extends Node3D
## Gotham's elevated railway: steel legs over one avenue, tracks at second-floor
## height and a train that rattles from one end of the city to the other.

const HEIGHT := 7.4
const COLUMN := 9            # which avenue it runs over, counted from the west
const SPEED := 17.0

var track := PackedVector2Array()
var _cum := PackedFloat32Array()
var _along := 32.0
var _dir := 1.0
var _wait := 0.0
var _cars: Array[Node3D] = []


static func build(city: City, streets: Streets) -> void:
	var steel: Material = city._shared("#2f3a3a")
	var ties: Material = city._shared("#3c342c")
	var line := ElevatedRail.new()
	line.name = "ElevatedRail"
	for j in streets.n:
		var pts: PackedVector2Array = streets.edges[streets.v_edge(COLUMN, j)]["pts"]
		line.track.append_array(pts if j == 0 else pts.slice(1))
	line._measure()
	var length := line._cum[-1]
	for k in int(length / 16.0) + 1:
		var spot := line.at(k * 16.0)
		var p: Vector2 = spot[0]
		var clear := true
		for j in streets.n + 1:
			clear = clear and p.distance_to(streets.nodes[streets.node_id(COLUMN, j)]) > 11.0
		if not clear:
			continue      # leave the junctions open
		var turn := Basis(Vector3.UP, spot[1])
		var at := Vector3(p.x, 0, p.y)
		for s in [-1.0, 1.0]:
			city.add_box(at + turn * Vector3(s * 8.5, HEIGHT * 0.5, 0), Vector3(0.45, HEIGHT, 0.45), steel, true, spot[1])
			city.add_box_xf(Transform3D(turn * Basis(Vector3.BACK, s * PI * 0.25), at + turn * Vector3(s * 7.6, HEIGHT - 1.1, 0)), Vector3(0.2, 2.4, 0.2), steel, false)
		city.add_box(at + Vector3.UP * (HEIGHT - 0.15), Vector3(17.6, 0.6, 0.4), steel, false, spot[1])
	for k in line.track.size() - 1:
		var d := line.track[k + 1] - line.track[k]
		var yaw := atan2(d.x, d.y)
		var turn := Basis(Vector3.UP, yaw)
		var mid := (line.track[k] + line.track[k + 1]) * 0.5
		var at := Vector3(mid.x, 0, mid.y)
		var long := d.length() + 0.35
		for s in [-1.0, 1.0]:
			city.add_box(at + turn * Vector3(s * 3.4, HEIGHT + 0.1, 0), Vector3(0.35, 0.9, long), steel, false, yaw)
			city.add_box(at + turn * Vector3(s * 0.75, HEIGHT + 0.42, 0), Vector3(0.1, 0.14, long), city._rail_mat, false, yaw)
		city.add_box(at + Vector3.UP * (HEIGHT + 0.22), Vector3(6.6, 0.24, long), ties, true, yaw)
	city.add_child(line)


func _measure() -> void:
	_cum.append(0.0)
	for k in track.size() - 1:
		_cum.append(_cum[k] + track[k].distance_to(track[k + 1]))


## A point `metres` along the line, and the yaw of the track there.
func at(metres: float) -> Array:
	var k := clampi(_cum.bsearch(metres) - 1, 0, track.size() - 2)
	var d := track[k + 1] - track[k]
	return [track[k].lerp(track[k + 1], clampf((metres - _cum[k]) / (_cum[k + 1] - _cum[k]), 0.0, 1.0)), atan2(d.x, d.y)]


func _ready() -> void:
	var body := CharacterModel.mat(Color("#7d858a"), 0.3)
	var dark := CharacterModel.mat(Color("#23282c"), 0.2)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("#d8c48a")
	glow.emission_enabled = true
	glow.emission = Color("#ffdf9a")
	glow.emission_energy_multiplier = 0.9
	for k in 4:
		var car := Node3D.new()
		add_child(car)
		_cars.append(car)
		_part(car, Vector3(2.9, 2.7, 14.2), Vector3(0, 1.85, 0), body)
		_part(car, Vector3(2.5, 0.25, 13.6), Vector3(0, 3.3, 0), dark)
		_part(car, Vector3(2.96, 0.85, 12.4), Vector3(0, 2.3, 0), glow)
		for d in 6:
			_part(car, Vector3(3.0, 0.95, 0.3), Vector3(0, 2.3, -5.0 + d * 2.0), body)
		_part(car, Vector3(2.0, 0.5, 11.0), Vector3(0, 0.4, 0), dark)


func _part(car: Node3D, size: Vector3, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	mi.visibility_range_end = 900.0
	car.add_child(mi)


func _process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
	else:
		_along += _dir * SPEED * delta
		var last := _cum[-1] - 32.0
		if _along <= 32.0 or _along >= last:
			_along = clampf(_along, 32.0, last)
			_dir = -_dir
			_wait = 8.0
	for k in _cars.size():
		# Each car rides on its two ends, so the train bends round corners.
		var mid := _along + (k - 1.5) * 15.0
		var a: Vector2 = at(mid - 5.0)[0]
		var b: Vector2 = at(mid + 5.0)[0]
		_cars[k].position = Vector3((a.x + b.x) * 0.5, HEIGHT + 0.5, (a.y + b.y) * 0.5)
		_cars[k].rotation.y = atan2(b.x - a.x, b.y - a.y)
