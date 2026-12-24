class_name LampLights
extends Node3D
## The streetlamps nearest the player really light the street at night. A
## handful of lights move from lamp to lamp; further off the lamps only glow.

const COUNT := 12
const REACH := 75.0

var _lights: Array[SpotLight3D] = []
var _spots: Array[Vector3] = []       # the lamp each light is at (INF: none)
var _t := 0.0


func _ready() -> void:
	for k in COUNT:
		var l := SpotLight3D.new()
		l.rotation.x = -PI * 0.5
		l.spot_range = 17.0
		l.spot_angle = 66.0
		l.spot_angle_attenuation = 0.7
		l.spot_attenuation = 0.6
		l.light_color = Color("#ffd9a0")
		l.light_volumetric_fog_energy = 0.4
		l.visible = false
		add_child(l)
		_lights.append(l)
		_spots.append(Vector3.INF)


## `night` is 0 by day and 1 in the dead of night.
func update(delta: float, city: City, p: Vector3, night: float) -> void:
	var on := city != null and is_instance_valid(city) and night > 0.05
	_t -= delta
	if on and _t <= 0.0:
		_t = 0.25
		_assign(city.lamps_near(p), p)
	for k in COUNT:
		var l := _lights[k]
		l.visible = on and _spots[k] != Vector3.INF
		if l.visible:
			# Fades in and out with distance, so none pops on in front of you.
			l.light_energy = 25.0 * night * float(city.spec.get("lit", 1.0)) * clampf((REACH - _spots[k].distance_to(p)) / 20.0, 0.0, 1.0)


## Lights stay with their lamp for as long as it is one of the nearest.
func _assign(lamps: PackedVector3Array, p: Vector3) -> void:
	var near: Array = []
	for q in lamps:
		var d := q.distance_squared_to(p)
		if d < REACH * REACH:
			near.append([d, q])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var want: Array[Vector3] = []
	for n in near.slice(0, COUNT):
		want.append(n[1])
	for k in COUNT:
		if want.has(_spots[k]):
			want.erase(_spots[k])
		else:
			_spots[k] = Vector3.INF
	for k in COUNT:
		if _spots[k] == Vector3.INF and not want.is_empty():
			_spots[k] = want.pop_front()
			_lights[k].global_position = _spots[k] - Vector3(0, 0.15, 0)
