class_name ElevatedRail
extends Node3D
## Gotham's elevated railway: steel legs over one avenue, tracks at second-floor
## height and a train that rattles from one end of the city to the other.

const HEIGHT := 7.4
const AVENUE := 160.0       # metres east of the centre: a street, not a block
const SPEED := 17.0

var from := Vector3.ZERO
var to := Vector3.ZERO
var _along := 0.0
var _dir := 1.0
var _wait := 0.0
var _train: Node3D


static func build(city: City, c: Vector2) -> void:
	var x := c.x + AVENUE
	var steel: Material = city._shared("#2f3a3a")
	var length := City.HALF * 2.0
	for k in int(length / 16.0) + 1:
		var z := c.y - City.HALF + k * 16.0
		if absf(fposmod(z + 40.0, City.CELL) - 40.0) < 9.0:
			continue      # leave the junctions open
		for s in [-1.0, 1.0]:
			city.add_box(Vector3(x + s * 8.5, HEIGHT * 0.5, z), Vector3(0.45, HEIGHT, 0.45), steel)
			var brace := Transform3D(Basis(Vector3.BACK, s * PI * 0.25), Vector3(x + s * 7.6, HEIGHT - 1.1, z))
			city.add_box_xf(brace, Vector3(0.2, 2.4, 0.2), steel, false)
		city.add_box(Vector3(x, HEIGHT - 0.15, z), Vector3(17.6, 0.6, 0.4), steel, false)
	for s in [-1.0, 1.0]:
		city.add_box(Vector3(x + s * 3.4, HEIGHT + 0.1, c.y), Vector3(0.35, 0.9, length), steel, false)
		city.add_box(Vector3(x + s * 0.75, HEIGHT + 0.42, c.y), Vector3(0.1, 0.14, length), city._rail_mat, false)
	city.add_box(Vector3(x, HEIGHT + 0.22, c.y), Vector3(6.6, 0.24, length), city._shared("#3c342c"), true)
	var line := ElevatedRail.new()
	line.name = "ElevatedRail"
	line.from = Vector3(x, HEIGHT + 0.5, c.y - City.HALF + 32.0)
	line.to = Vector3(x, HEIGHT + 0.5, c.y + City.HALF - 32.0)
	city.add_child(line)


func _ready() -> void:
	_train = Node3D.new()
	add_child(_train)
	var body := CharacterModel.mat(Color("#7d858a"), 0.3)
	var dark := CharacterModel.mat(Color("#23282c"), 0.2)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("#d8c48a")
	glow.emission_enabled = true
	glow.emission = Color("#ffdf9a")
	glow.emission_energy_multiplier = 0.9
	for k in 4:
		var z := (k - 1.5) * 15.0
		_part(Vector3(2.9, 2.7, 14.2), Vector3(0, 1.85, z), body)
		_part(Vector3(2.5, 0.25, 13.6), Vector3(0, 3.3, z), dark)
		_part(Vector3(2.96, 0.85, 12.4), Vector3(0, 2.3, z), glow)
		for d in 6:
			_part(Vector3(3.0, 0.95, 0.3), Vector3(0, 2.3, z - 5.0 + d * 2.0), body)
		_part(Vector3(2.0, 0.5, 11.0), Vector3(0, 0.4, z), dark)


func _part(size: Vector3, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	mi.visibility_range_end = 900.0
	_train.add_child(mi)


func _process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
	else:
		_along += _dir * SPEED * delta
		var length := from.distance_to(to)
		if _along <= 0.0 or _along >= length:
			_along = clampf(_along, 0.0, length)
			_dir = -_dir
			_wait = 8.0
	_train.position = from + (to - from).normalized() * _along
