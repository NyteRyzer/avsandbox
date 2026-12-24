class_name Interiors
extends RefCounted
## Walk-in interiors: S.T.A.R. Labs, the Arrow Bunker, Jitters, CatCo, the
## D.E.O., the Batcave, the Kent Barn and the Waverider's bridge.
##
## On the present-day map each room is built inside its real building: the
## ground floor is hollow with an open doorway onto the street, so you just
## walk in. The Waverider is bigger on the inside, so its bridge (and any
## room whose building doesn't exist on this Earth) is built far below the
## map instead and reached through a door. Interactables (suits on display,
## Gideon, the Breach Room) are registered on the city for the World to run.

const DEPTH := -320.0
const SPACING := 140.0
const ORDER := ["star_labs", "bunker", "jitters", "catco", "deo", "waverider", "batcave", "kent_barn", "jsa_hq",
	"queen_consolidated", "ccpd", "l_corp", "iron_heights", "arkham", "garfield"]
## Rooms with cells: inmates sit in them, and arrested villains go in them.
const PRISONS := ["iron_heights", "arkham"]
const BUNKER_SUITS := ["green_arrow", "speedy", "black_canary", "spartan", "wild_dog", "arsenal"]
const NAMES := {"star_labs": "S.T.A.R. Labs", "bunker": "The Arrow Bunker", "jitters": "Jitters",
	"catco": "CatCo Worldwide", "deo": "The D.E.O.", "waverider": "The Waverider",
	"batcave": "The Batcave", "kent_barn": "The Kent Barn", "jsa_hq": "JSA Headquarters",
	"queen_consolidated": "Queen Consolidated", "ccpd": "CCPD", "l_corp": "L-Corp", "iron_heights": "Iron Heights",
	"arkham": "Arkham Asylum", "garfield": "Garfield High"}
## Room footprints (width, height, depth). The doorway is in the middle of
## the +Z wall, which faces the street when a room sits in its building.
const SIZES := {"star_labs": Vector3(34, 6, 28), "bunker": Vector3(30, 5, 22), "jitters": Vector3(20, 4.2, 16),
	"catco": Vector3(36, 4.6, 26), "deo": Vector3(34, 7, 30), "waverider": Vector3(40, 7, 72),
	"batcave": Vector3(30, 9, 26), "kent_barn": Vector3(20, 8, 28), "jsa_hq": Vector3(30, 6, 24),
	"queen_consolidated": Vector3(30, 7, 26), "ccpd": Vector3(32, 6, 26), "l_corp": Vector3(30, 7, 26),
	"iron_heights": Vector3(40, 6, 30), "arkham": Vector3(34, 6, 28), "garfield": Vector3(32, 5, 24)}
const DOOR_W := 3.4
const DOOR_H := 3.4

## Where each room is on the current map: id -> {origin, yaw, remote}.
static var placed: Dictionary = {}

var city: City
var id := ""
var base := Vector3.ZERO
var yaw := 0.0
var remote := true
var _mats: Dictionary = {}


static func remote_origin(room: String) -> Vector3:
	return Vector3(ORDER.find(room) * SPACING, DEPTH, 3000.0)


static func origin(room: String) -> Vector3:
	if placed.has(room):
		return placed[room]["origin"]
	return remote_origin(room)


static func is_remote(room: String) -> bool:
	return not placed.has(room) or placed[room]["remote"]


## Which room a point is in ("" outside).
static func room_at(p: Vector3) -> String:
	for room in placed:
		var d: Dictionary = placed[room]
		var local: Vector3 = (p - d["origin"]).rotated(Vector3.UP, -float(d["yaw"]))
		var size: Vector3 = SIZES[room]
		if absf(local.x) < size.x * 0.5 and absf(local.z) < size.z * 0.5 and local.y > -1.5 and local.y < size.y + 0.5:
			return room
	return ""


static func is_inside(p: Vector3) -> bool:
	return room_at(p) != ""


## Room-local point to world, for any placed room.
static func to_world(room: String, local: Vector3) -> Vector3:
	var d: Dictionary = placed.get(room, {"origin": remote_origin(room), "yaw": 0.0})
	return d["origin"] + local.rotated(Vector3.UP, float(d["yaw"]))


## The cells of a prison room (room-local centres), five down each side.
static func cell_points(room: String) -> Array:
	var size: Vector3 = SIZES[room]
	var out := []
	for side in [-1.0, 1.0]:
		for k in 5:
			out.append(Vector3(side * (size.x * 0.5 - 2.2), 0.4, -size.z * 0.5 + 4.0 + k * 4.2))
	return out


## A point just outside a room's doorway (on the street).
static func outside_point(room: String) -> Vector3:
	var d: Dictionary = placed.get(room, {"origin": remote_origin(room), "yaw": 0.0})
	var size: Vector3 = SIZES[room]
	return d["origin"] + Vector3(0, 0.4, size.z * 0.5 + (15.0 if room == "star_labs" else 3.0)).rotated(Vector3.UP, float(d["yaw"]))


static func build_all(c: City) -> void:
	placed.clear()
	for room in ORDER:
		var b := Interiors.new()
		b.city = c
		b.id = room
		if c.interior_slots.has(room):
			b.base = c.interior_slots[room]["origin"]
			b.yaw = c.interior_slots[room]["yaw"]
			b.remote = false
		else:
			b.base = remote_origin(room)
		placed[room] = {"origin": b.base, "yaw": b.yaw, "remote": b.remote}
		b.call("_" + room)


## Room-local point to world.
func _w(p: Vector3) -> Vector3:
	return base + p.rotated(Vector3.UP, yaw)


func _m(color: String, emission := 0.0) -> StandardMaterial3D:
	var key := "%s|%.1f" % [color, emission]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(color)
		m.roughness = 0.7
		if emission > 0.0:
			m.emission_enabled = true
			m.emission = Color(color)
			m.emission_energy_multiplier = emission
		_mats[key] = m
	return _mats[key]


func box(p: Vector3, s: Vector3, color: String, collide := true, emission := 0.0, rot := 0.0) -> void:
	city.add_box(_w(p), s, _m(color, emission), collide, rot + yaw)


func light(p: Vector3, color := Color(1, 0.95, 0.85), energy := 1.6, radius := 20.0) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.omni_attenuation = 0.45     # these are ceiling panels, not bare bulbs
	l.shadow_enabled = false
	# Only so many lights can be drawn at once: rooms across town must not use
	# them up, or the room you are standing in goes dark.
	l.distance_fade_enabled = true
	l.distance_fade_begin = 60.0
	l.distance_fade_length = 10.0
	l.position = _w(p)
	city.add_child(l)


## A room: floor, ceiling and four walls with an opening for the exit door.
func room(size: Vector3, floor_color: String, wall_color: String, ceiling_color := "#2a2c30") -> void:
	var h := size.y
	box(Vector3(0, -0.25, 0), Vector3(size.x, 0.5, size.z), floor_color)
	box(Vector3(0, h + 0.25, 0), Vector3(size.x, 0.5, size.z), ceiling_color)
	box(Vector3(-size.x * 0.5, h * 0.5, 0), Vector3(0.5, h, size.z), wall_color)
	box(Vector3(size.x * 0.5, h * 0.5, 0), Vector3(0.5, h, size.z), wall_color)
	box(Vector3(0, h * 0.5, -size.z * 0.5), Vector3(size.x, h, 0.5), wall_color)
	# The +Z wall has a doorway in the middle.
	var side := (size.x - DOOR_W) * 0.5
	box(Vector3(-(DOOR_W + side) * 0.5, h * 0.5, size.z * 0.5), Vector3(side, h, 0.5), wall_color)
	box(Vector3((DOOR_W + side) * 0.5, h * 0.5, size.z * 0.5), Vector3(side, h, 0.5), wall_color)
	box(Vector3(0, (h + DOOR_H) * 0.5, size.z * 0.5), Vector3(DOOR_W, h - DOOR_H, 0.5), wall_color)


## The way out, in the +Z wall's doorway. A room inside its building just
## opens onto the street; a remote room (the Waverider) has a door back.
func exit_door(p: Vector3, outside: String) -> void:
	var inward := Vector3(0, 0, -1)
	box(p + Vector3(-DOOR_W * 0.5 - 0.15, DOOR_H * 0.5, 0), Vector3(0.3, DOOR_H, 0.4), "#5a5a5a")
	box(p + Vector3(DOOR_W * 0.5 + 0.15, DOOR_H * 0.5, 0), Vector3(0.3, DOOR_H, 0.4), "#5a5a5a")
	box(p + Vector3(0, DOOR_H + 0.15, 0), Vector3(DOOR_W + 0.6, 0.3, 0.4), "#5a5a5a", false)
	if not remote:
		# A gentle ramp from the street up to the room's floor.
		var length := 3.2
		var rise := base.y + 0.02
		var pitch := atan2(rise, length)
		# Local +Z points out of the room: the ramp falls away from the door.
		var mid := Vector3(0, rise * 0.5 - 0.05 - base.y, SIZES[id].z * 0.5 + length * 0.5 - 0.1)
		var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), _w(mid))
		city.add_box_xf(xf, Vector3(DOOR_W + 0.6, 0.1, length / cos(pitch)), _m("#6a6a6e"))
	if remote:
		box(p + Vector3(0, DOOR_H * 0.5, 0.15), Vector3(DOOR_W, DOOR_H, 0.2), "#3a2a1a")
		city.doors.append({"name": "Exit to " + outside, "pos": _w(p + Vector3(0, 0.5, 0) + inward * 1.5), "interior": "exit", "outside": id})


func spawn(p: Vector3) -> void:
	city.landmarks.append({"name": "Inside " + NAMES[id], "pos": _w(p), "district": NAMES[id], "interior": true})


func interactable(name: String, p: Vector3, action: String, data := "") -> void:
	city.doors.append({"name": name, "pos": _w(p), "interior": action, "data": data})


func screen(p: Vector3, s: Vector2, color := "#3a8aff", rot := 0.0) -> void:
	box(p, Vector3(s.x, s.y, 0.08), "#101418", false, 0.0, rot)
	box(p + Vector3(0, 0, 0.05).rotated(Vector3.UP, rot), Vector3(s.x * 0.92, s.y * 0.85, 0.02), color, false, 1.6, rot)


## A kit prop standing on the floor at `p`, solid unless told otherwise.
func kit(n: String, p: Vector3, rot := 0.0, stretch := Vector3.ONE, solid := true) -> void:
	var mi := Kit.prop(n)
	var turn := Basis(Vector3.UP, rot + yaw)
	var bounds := mi.mesh.get_aabb()
	mi.transform = Transform3D(turn * Basis.from_scale(stretch), _w(p) - Vector3.UP * bounds.position.y * stretch.y)
	mi.visibility_range_end = 70.0
	city.add_child(mi)
	if solid:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = bounds.size * stretch
		cs.shape = shape
		cs.transform = Transform3D(turn, mi.transform * bounds.get_center())
		city._body.add_child(cs)


func desk(p: Vector3, w := 2.4, rot := 0.0, screen_color := "#3a8aff") -> void:
	kit("Prop_Desk_Medium", p, rot, Vector3(w / 2.84, 0.85, 1.0))
	screen(p + Vector3(0, 1.25, -0.2).rotated(Vector3.UP, rot), Vector2(0.9, 0.55), screen_color, rot)


## A costume on a stand behind glass, facing -Z (face_z = -1) or +Z. The
## player can step up to it and suit up as that character.
func mannequin(id: String, p: Vector3, face_z := -1.0) -> void:
	var c := Game.get_character(id)
	if c.is_empty():
		return
	var m := CharacterModel.new()
	m.position = _w(p)
	m.rotation.y = (0.0 if face_z < 0.0 else PI) + yaw
	city.add_child(m)
	m.build(c.get("look", {}))
	box(p + Vector3(0, 0.1, 0), Vector3(1.2, 0.2, 1.2), "#2a2a2a")
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.7, 0.85, 1.0, 0.18)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.4
	glass.roughness = 0.05
	city.add_box(_w(p + Vector3(0, 1.2, 0.65 * face_z)), Vector3(1.3, 2.2, 0.05), glass, false, yaw)
	interactable("Suit up as " + str(c["alias"]), p + Vector3(0, 0.5, 1.4 * face_z), "suit", id)


## An armory rack (opens the loadout screen) and a med bay, against the side walls.
func stations(armory := true, medbay := true) -> void:
	var size: Vector3 = SIZES[id]
	var x := size.x * 0.5 - 1.6
	var z := size.z * 0.5 - 5.0
	if armory:
		kit("Prop_Locker", Vector3(-x + 0.1, 0, z + 2.6), PI * 0.5)
		box(Vector3(-x, 1.4, z), Vector3(0.6, 2.8, 3.6), "#2a2c30")
		for k in 4:
			box(Vector3(-x + 0.35, 0.8 + k * 0.55, z), Vector3(0.12, 0.08, 3.0), "#8a929c", false, 0.0)
		box(Vector3(-x + 0.4, 2.9, z), Vector3(0.1, 0.25, 3.0), "#3affd0", false, 2.0)
		interactable("Armory: change your loadout", Vector3(-x + 1.6, 0.5, z), "armory")
		box(Vector3(-x + 0.4, 1.6, z - 3.2), Vector3(0.1, 1.2, 1.6), "#3affd0", false, 1.4)
		interactable("Target drill: smash drones for 45 seconds", Vector3(-x + 1.6, 0.5, z - 3.2), "drill")
	if medbay:
		box(Vector3(x - 0.6, 0.45, z), Vector3(1.2, 0.9, 2.6), "#e8e8ec")
		box(Vector3(x - 0.6, 0.95, z - 0.9), Vector3(1.0, 0.15, 0.6), "#ffffff")
		box(Vector3(x - 0.05, 2.2, z), Vector3(0.1, 0.9, 0.3), "#60ff90", false, 2.0)
		box(Vector3(x - 0.05, 2.2, z), Vector3(0.1, 0.3, 0.9), "#60ff90", false, 2.0)
		interactable("Med bay: patch up", Vector3(x - 2.0, 0.5, z), "medbay")


# --- Rooms --------------------------------------------------------------------

func _star_labs() -> void:
	room(SIZES[id], "#7d848a", "#b9c0c6", "#9aa2a9")
	for x in [-12.0, 0.0, 12.0]:
		light(Vector3(x, 5.0, 6.0 if x == 0.0 else 0.0), Color(0.85, 0.92, 1.0), 1.0, 17.0)
	# The Cortex: a round white room inside the building, open to the front and
	# to a passage on either side, under a great ring of light.
	var mid := Vector3(0, 0, -4.6)
	light(mid + Vector3.UP * 4.8, Color(0.88, 0.94, 1.0), 1.9, 15.0)
	for k in 32:
		var a := (k + 0.5) * TAU / 32.0        # 0 is the front (+Z)
		var turn := absf(wrapf(a, -PI, PI))
		var at := Vector3(sin(a), 0, cos(a))
		_ring_piece(mid + at * 3.9 + Vector3.UP * 5.6, a, Vector3(0.82, 0.12, 0.55), "#eaf4ff", 2.2)
		_ring_piece(mid + at * 6.6 + Vector3.UP * 5.75, a, Vector3(1.36, 0.3, 0.5), "#8f979e", 0.0)
		_ring_piece(mid + at * 5.6 + Vector3.UP * 0.02, a, Vector3(1.15, 0.03, 0.12), "#8fd0ff", 1.2)
		if turn < 0.62 or absf(turn - PI * 0.5) < 0.24:
			_ring_piece(mid + at * 8.2 + Vector3.UP * 5.1, a, Vector3(1.7, 1.8, 0.4), "#d5dade", 0.0, true)
			continue
		_ring_piece(mid + at * 8.2 + Vector3.UP * 3.0, a, Vector3(1.7, 6.0, 0.4), "#d5dade", 0.0, true)
		_ring_piece(mid + at * 7.95 + Vector3.UP * 0.45, a, Vector3(1.62, 0.9, 0.2), "#6d757c", 0.0)
		_ring_piece(mid + at * 7.95 + Vector3.UP * 3.95, a, Vector3(1.62, 0.07, 0.12), "#cfe8ff", 1.8)
		if k % 2 == 0:
			_ring_piece(mid + at * 7.94 + Vector3.UP * 2.4, a, Vector3(1.3, 2.4, 0.12), "#e8ecef", 0.0)
	# The main desk curves round the middle, with a bank of screens.
	for k in 13:
		var a := PI + (k - 6) * 0.29
		var at := Vector3(sin(a), 0, cos(a))
		_ring_piece(mid + at * 3.3 + Vector3.UP * 0.5, a, Vector3(1.05, 0.95, 0.5), "#eef1f3", 0.0, true)
		_ring_piece(mid + at * 3.1 + Vector3.UP * 1.0, a, Vector3(1.1, 0.07, 1.0), "#3a4046", 0.0)
		if k % 2 == 0:
			_ring_piece(mid + at * 3.45 + Vector3.UP * 1.45, a, Vector3(0.9, 0.55, 0.05), "#20262c", 0.0)
			_ring_piece(mid + at * 3.41 + Vector3.UP * 1.45, a, Vector3(0.82, 0.47, 0.03), "#3a8ad8" if k % 4 == 0 else "#2a6a9a", 1.0)
	for k in 3:
		var a := PI + (k - 1) * 0.42
		var at := Vector3(sin(a), 0, cos(a))
		_ring_piece(mid + at * 7.6 + Vector3.UP * 3.0, a, Vector3(2.9, 1.7, 0.12), "#14181c", 0.0)
		_ring_piece(mid + at * 7.52 + Vector3.UP * 3.0, a, Vector3(2.7, 1.5, 0.05), "#1e5fa8", 1.1)
	# The suit alcove: a lit round niche with a stand, left of the screens.
	for k in 14:
		var b := k * TAU / 14.0
		var centre := mid + Vector3(-5.9, 0, -5.0)
		var tilt := Basis(Vector3.UP, 0.87) * Basis(Vector3.BACK, b)
		city.add_box_xf(Transform3D(Basis(Vector3.UP, yaw) * tilt, _w(centre + Basis(Vector3.UP, 0.87) * Vector3(cos(b) * 1.35, 1.75 + sin(b) * 1.6, 0))), Vector3(0.1, 0.78, 0.35), _m("#cfe8ff", 2.0), false)
	box(mid + Vector3(-5.7, 0.12, -4.8), Vector3(1.6, 0.24, 1.6), "#6d757c")
	for k in 3:
		kit(["Prop_Locker", "Prop_Shelves_WideTall"][k % 2], Vector3(9.6 + k * 2.4, 0, -13.2))
	# Speed Lab treadmill along the east wall
	box(Vector3(13, 0.25, 4), Vector3(3.0, 0.5, 9.0), "#3a3d42")
	box(Vector3(13, 0.52, 4), Vector3(2.4, 0.04, 8.4), "#1a1a1a", false)
	box(Vector3(13, 1.4, -0.6), Vector3(3.0, 2.0, 0.2), "#cfd4da")
	interactable("Run into the Speed Force (treadmill)", Vector3(13, 0.5, 4), "speedforce")
	# The Pipeline: a row of metahuman cells with blue force fields
	for k in 4:
		var z := -6.0 + k * 5.0
		box(Vector3(-15.5, 1.6, z), Vector3(2.4, 3.2, 3.6), "#7a8088")
		box(Vector3(-14.2, 1.6, z), Vector3(0.05, 2.6, 2.6), "#5ab8ff", false, 1.2)
		for s in 12:
			var b := s * TAU / 12.0
			city.add_box_xf(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, b), _w(Vector3(-14.15, 1.6 + cos(b) * 1.55, z + sin(b) * 1.55))), Vector3(0.3, 0.3, 0.86), _m("#aab2b9"), false)
	# Rings over the Speed Lab's track.
	for k in 4:
		for s in 9:
			var b := (s - 4) * PI / 8.0
			city.add_box_xf(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -b), _w(Vector3(13.0 + sin(b) * 2.3, 1.4 + cos(b) * 2.3, 1.0 + k * 2.4))), Vector3(1.0, 0.14, 0.3), _m("#d5dade" if k % 2 else "#e8b23a", 0.0 if k % 2 else 0.8), false)
	# Cisco's Breach Room
	box(Vector3(8, 0.1, 10), Vector3(5, 0.2, 5), "#1a2a44")
	box(Vector3(8, 2.2, 12.2), Vector3(3.2, 4.0, 0.2), "#5ab8ff", false, 1.6)
	interactable("Open a breach to another Earth", Vector3(8, 0.5, 9), "breach_room")
	interactable("Start the Survival Simulator", Vector3(0, 0.5, -3.5), "training")
	stations()
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 13.7), "S.T.A.R. Labs")


## One piece of a ring round a point: `a` is its bearing (0 faces +Z).
func _ring_piece(p: Vector3, a: float, size: Vector3, color: String, glow := 0.0, solid := false) -> void:
	box(p, size, color, solid, glow, a)


func _bunker() -> void:
	room(SIZES[id], "#3a3c40", "#4a4c50", "#2a2c30")
	for x in [-8.0, 0.0, 8.0]:
		light(Vector3(x, 4.4, 0), Color(0.7, 1.0, 0.75), 1.5, 18.0)
	box(Vector3(0, 0.02, 2), Vector3(10, 0.05, 7), "#2a4a8a", false)
	# Salmon ladder
	for side in [-1.0, 1.0]:
		box(Vector3(-10 + side * 1.0, 2.4, -8), Vector3(0.2, 4.8, 0.2), "#7a7a7a")
	for k in 5:
		box(Vector3(-10, 1.6 + k * 0.6, -8), Vector3(2.2, 0.06, 0.06), "#b0b0b0", false)
	box(Vector3(-10, 3.2, -8), Vector3(2.6, 0.08, 0.08), "#e0e0e0", false)
	# Computer bank
	box(Vector3(6, 0.75, -6), Vector3(7, 0.1, 1.6), "#202224")
	for k in 3:
		screen(Vector3(3.8 + k * 2.2, 1.6, -6.6), Vector2(1.9, 1.1), "#3aff6a")
	# Suits on display
	var slots := [-11.5, -8.5, -5.5, 5.5, 8.5, 11.5]
	for k in BUNKER_SUITS.size():
		mannequin(BUNKER_SUITS[k], Vector3(slots[k], 0.2, 9.4))
	# Arrow rack
	box(Vector3(12, 1.4, 4), Vector3(0.4, 2.8, 4), "#3a2a1a")
	for k in 8:
		box(Vector3(11.8, 1.6, 2.5 + k * 0.4), Vector3(0.04, 1.6, 0.04), "#c8b090", false)
	stations()
	spawn(Vector3(0, 0.5, 0))
	exit_door(Vector3(0, 0, 10.75), "Verdant")


func _jitters() -> void:
	room(SIZES[id], "#6a4a32", "#c8a882", "#4a3424")
	light(Vector3(-4, 3.8, 0), Color(1, 0.82, 0.55), 1.6, 14.0)
	light(Vector3(4, 3.8, 0), Color(1, 0.82, 0.55), 1.6, 14.0)
	box(Vector3(0, 0.55, -5.5), Vector3(12, 1.1, 1.2), "#5a3a22")
	box(Vector3(0, 1.12, -5.5), Vector3(12.2, 0.06, 1.3), "#2a1a10")
	box(Vector3(-3, 1.5, -5.6), Vector3(1.0, 0.8, 0.7), "#b0b0b0")
	box(Vector3(0, 2.8, -7.7), Vector3(8, 1.6, 0.1), "#2a1a10", false)
	for k in 6:
		var p := Vector3(-6 + (k % 3) * 6.0, 0, 0 + (k / 3) * 4.5)
		box(p + Vector3(0, 0.72, 0), Vector3(1.4, 0.06, 1.4), "#4a3020")
		box(p + Vector3(0, 0.36, 0), Vector3(0.15, 0.72, 0.15), "#2a1a10")
		for side in [-1.0, 1.0]:
			box(p + Vector3(side * 1.1, 0.45, 0), Vector3(0.5, 0.06, 0.5), "#3a2a1a")
	spawn(Vector3(0, 0.5, 5))
	exit_door(Vector3(0, 0, 7.7), "Jitters")


func _catco() -> void:
	room(SIZES[id], "#d8d8dc", "#f0f0f2", "#e8e8ea")
	for x in [-12.0, 0.0, 12.0]:
		light(Vector3(x, 4.2, 0), Color(1, 1, 0.98), 1.6, 20.0)
	for row in 3:
		for k in 4:
			desk(Vector3(-12 + k * 5.0, 0, -4 + row * 4.0), 2.2, 0.0, "#e0e8ff")
	# Cat Grant's glass office
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.7, 0.85, 1.0, 0.2)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	city.add_box(_w(Vector3(11, 2.3, -9)), Vector3(10, 4.6, 0.08), glass, true, yaw)
	desk(Vector3(11, 0, -11.5), 3.0, 0.0, "#ffffff")
	# Balcony with a view (Kara's favourite spot)
	box(Vector3(-17.6, 2.3, 0), Vector3(0.3, 4.6, 8), "#b8d8f0", false, 0.6)
	interactable("Step out onto the balcony", Vector3(-16, 0.5, 0), "balcony")
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 12.7), "CatCo Worldwide")


func _deo() -> void:
	room(SIZES[id], "#2a2e36", "#3a404a", "#1e2228")
	for x in [-10.0, 10.0]:
		light(Vector3(x, 6.2, 0), Color(0.7, 0.82, 1.0), 1.6, 22.0)
	light(Vector3(0, 2.0, 0), Color(0.4, 0.7, 1.0), 2.0, 10.0)
	box(Vector3(0, 0.5, 0), Vector3(6, 1.0, 6), "#1a1e24")
	box(Vector3(0, 1.05, 0), Vector3(5.4, 0.04, 5.4), "#4fa8ff", false, 1.8)
	for k in 5:
		screen(Vector3(-12 + k * 6.0, 3.0, -14.6), Vector2(4.5, 2.6), "#2a6aff")
	for k in 6:
		desk(Vector3(-12.5 + k * 5.0, 0, 8), 2.4, PI, "#2a6aff")
	stations()
	spawn(Vector3(0, 0.5, 10))
	exit_door(Vector3(0, 0, 14.7), "The D.E.O.")


## The Waverider, laid out like the show's ship: the bridge at the bow (the
## captain's chair, the crew's harness seats, the helm and Gideon's holo
## table under a great window onto the Temporal Zone), a corridor aft past
## Rip's study, the med bay, the Fabricator and galley and the training room,
## and the cargo bay at the stern with the Jump Ship and the brig.
func _waverider() -> void:
	var size: Vector3 = SIZES[id]
	var h := size.y
	room(size, "#6c6a66", "#7b8087", "#565b62")
	var wall := "#363c44"
	var amber := "#ff9a30"
	var blue := "#4fb8ff"
	# Bulkheads: bridge | corridor and side rooms | cargo bay.
	box(Vector3(-11.5, h * 0.5, -12), Vector3(17, h, 0.5), wall)
	box(Vector3(11.5, h * 0.5, -12), Vector3(17, h, 0.5), wall)
	box(Vector3(0, h - 0.6, -12), Vector3(6, 1.2, 0.5), wall)
	box(Vector3(-12, h * 0.5, 12), Vector3(16, h, 0.5), wall)
	box(Vector3(12, h * 0.5, 12), Vector3(16, h, 0.5), wall)
	box(Vector3(0, h - 0.6, 12), Vector3(8, 1.2, 0.5), wall)
	for side in [-1.0, 1.0]:
		# Corridor walls with a doorway into each side room.
		for seg in [[-9.75, 4.5], [0.0, 9.0], [9.75, 4.5]]:
			box(Vector3(side * 3.0, h * 0.5, seg[0]), Vector3(0.4, h, seg[1]), wall)
		for dz in [-6.0, 6.0]:
			box(Vector3(side * 3.0, h - 1.4, dz), Vector3(0.4, 2.8, 3.0), wall)
			box(Vector3(side * 3.25, 4.4, dz), Vector3(0.1, 0.12, 3.0), amber, false, 2.0)
		box(Vector3(side * 11.5, h * 0.5, 0), Vector3(17, h, 0.4), wall)
		# Light strips along the corridor floor and ceiling.
		box(Vector3(side * 2.6, 0.03, 0), Vector3(0.12, 0.04, 24.0), amber, false, 2.0)
		box(Vector3(side * 2.0, h - 0.05, 0), Vector3(0.2, 0.05, 24.0), blue, false, 1.6)
	# Hull ribs overhead all the way along.
	for k in 13:
		var z := -33.0 + k * 5.5
		box(Vector3(0, h - 0.25, z), Vector3(size.x - 1.0, 0.5, 0.45), "#565c64", false)
		for side in [-1.0, 1.0]:
			# Ribs lean in from the hull to the roof, so the ship reads as round.
			box(Vector3(side * 19.5, h * 0.5, z), Vector3(0.6, h, 0.5), "#565c64", false)
			_brace(Vector3(side * 18.4, h - 1.4, z), side * -0.72, Vector3(3.6, 0.4, 0.5), "#626972")
	# Hull panels sloping between the ribs, with a warm light line below them.
	for side in [-1.0, 1.0]:
		for seg in [[-24.0, 21.0], [22.0, 19.0]]:
			_brace(Vector3(side * 18.6, h - 1.2, seg[0]), side * -0.72, Vector3(3.6, 0.12, seg[1]), "#747b84")
			box(Vector3(side * 19.3, 4.5, seg[0]), Vector3(0.12, 0.08, seg[1]), amber, false, 1.6)
	# The corridor is a six-sided tunnel of bulkhead frames.
	for k in 9:
		var z := -11.0 + k * 2.75
		for side in [-1.0, 1.0]:
			_brace(Vector3(side * 2.1, h - 1.0, z), side * -0.8, Vector3(2.6, 0.24, 0.5), "#838b94")
			if absf(absf(z) - 6.0) > 1.7:
				box(Vector3(side * 2.7, 2.6, z), Vector3(0.24, 5.2, 0.5), "#838b94", false)
				box(Vector3(side * 2.56, 2.6, z), Vector3(0.04, 2.2, 0.12), blue, false, 1.4)
	# A ring of light hangs over the holo table.
	for k in 24:
		var a := k * TAU / 24.0
		_ring_piece(Vector3(sin(a) * 3.2, h - 0.75, -17.0 + cos(a) * 3.2), a, Vector3(0.88, 0.14, 0.22), amber, 1.8)
		_ring_piece(Vector3(sin(a) * 3.6, h - 0.6, -17.0 + cos(a) * 3.6), a, Vector3(1.0, 0.4, 0.4), "#565c64")
	# Rails either side of the step up to the helm.
	for side in [-1.0, 1.0]:
		box(Vector3(side * 5.6, 1.05, -23.9), Vector3(6.6, 0.08, 0.1), "#8a929c", false)
		for k in 4:
			box(Vector3(side * (2.6 + k * 2.0), 0.55, -23.9), Vector3(0.08, 1.0, 0.08), "#8a929c", false)

	# --- The bridge ---
	light(Vector3(0, 5.5, -24), Color(1.0, 0.92, 0.8), 2.6, 24.0)
	light(Vector3(0, 5.2, -14), Color(1.0, 0.85, 0.65), 2.0, 16.0)
	light(Vector3(0, 4.4, 2), Color(0.8, 0.9, 1.0), 1.6, 15.0)
	light(Vector3(-12, 4.0, -28), Color(1.0, 0.75, 0.45), 1.2, 14.0)
	light(Vector3(12, 4.0, -28), Color(1.0, 0.75, 0.45), 1.2, 14.0)
	light(Vector3(0, 4.0, -32), Color(0.6, 0.5, 1.0), 0.9, 10.0)
	# Angled bow walls and the great window onto the Temporal Zone.
	for side in [-1.0, 1.0]:
		box(Vector3(side * 16.5, h * 0.5, -31.5), Vector3(0.5, h, 10.0), wall, true, 0.0, side * 0.62)
	box(Vector3(0, 3.6, -35.6), Vector3(22, 4.6, 0.2), "#5a3cff", false, 1.5)
	box(Vector3(0, 3.6, -35.45), Vector3(10, 2.2, 0.1), "#c8a8ff", false, 2.2)
	for k in 7:
		box(Vector3(-10.5 + k * 3.5, 3.6, -35.3), Vector3(0.3, 4.8, 0.3), "#1a1d22", false)
	box(Vector3(0, 1.2, -35.3), Vector3(22.4, 0.3, 0.3), "#1a1d22", false)
	box(Vector3(0, 6.0, -35.3), Vector3(22.4, 0.3, 0.3), "#1a1d22", false)
	# A raised deck for the helm.
	box(Vector3(0, 0.15, -29), Vector3(18, 0.3, 10), "#565c64")
	box(Vector3(0, 0.31, -24.1), Vector3(18, 0.02, 0.15), amber, false, 2.0)
	# The helm: a curved console of screens with the time drive in the middle.
	for k in 5:
		var a := (k - 2) * 0.32
		var cp := Vector3(sin(a) * 6.0, 0.9, -27.0 - cos(a) * 6.0)
		box(cp, Vector3(2.6, 1.2, 0.9), "#565c64", true, 0.0, -a)
		box(cp + Vector3(0, 0.62, 0), Vector3(2.3, 0.04, 0.7), blue, false, 1.8, -a)
	box(Vector3(0, 1.3, -32.6), Vector3(0.5, 1.6, 0.5), "#c9a24e", false, 0.6)
	interactable("Take the helm (fly the Waverider)", Vector3(0, 0.5, -29.5), "helm")
	# The captain's chair, and the crew's harness seats around it.
	_ship_chair(Vector3(0, 0.3, -27.5), "#2a1e18", 1.25)
	for k in 6:
		var a := (k - 2.5) * 0.48
		_ship_chair(Vector3(sin(a) * 7.5, 0.3, -27.5 + cos(a) * 4.0 - 4.0), "#3a3f46", 1.0)
	# Gideon's holo table: rings of the timeline turning over it.
	box(Vector3(0, 0.5, -17), Vector3(3.6, 1.0, 3.6), "#565c64")
	box(Vector3(0, 1.02, -17), Vector3(3.2, 0.04, 3.2), "#26303a", false)
	for side in [-1.0, 1.0]:
		box(Vector3(side * 1.5, 1.05, -17), Vector3(0.08, 0.04, 3.1), amber, false, 1.4)
		box(Vector3(0, 1.05, -17 + side * 1.5), Vector3(3.1, 0.04, 0.08), amber, false, 1.4)
	for k in 3:
		box(Vector3(0, 1.6 + k * 0.45, -17), Vector3(2.6 - k * 0.7, 0.04, 0.04), amber, false, 2.4, k * 1.05)
		box(Vector3(0, 1.6 + k * 0.45, -17), Vector3(0.04, 0.04, 2.6 - k * 0.7), amber, false, 2.4, k * 1.05)
	interactable("Ask Gideon to plot a course through time", Vector3(0, 0.5, -14.8), "time_console")
	# Navigation: Gideon flies the ship to any of the cities.
	box(Vector3(7.5, 0.6, -17.0), Vector3(1.6, 1.2, 1.0), "#565c64")
	box(Vector3(7.5, 1.22, -17.0), Vector3(1.4, 0.04, 0.8), blue, false, 2.0)
	interactable("Navigation: ask Gideon to fly the ship to another city", Vector3(7.5, 0.5, -15.8), "nav_console")
	# Gideon herself: an amber interface on the port bulkhead.
	box(Vector3(-19.6, 3.4, -22), Vector3(0.15, 3.0, 3.0), "#2a1a08")
	var gideon := SphereMesh.new()
	gideon.radius = 0.9
	gideon.height = 1.8
	var gmi := MeshInstance3D.new()
	gmi.mesh = gideon
	gmi.material_override = _m("#ffb84a", 2.5)
	gmi.position = _w(Vector3(-19.2, 3.4, -22))
	gmi.scale = Vector3(0.3, 1, 1)
	city.add_child(gmi)
	for side in [-1.0, 1.0]:
		screen(Vector3(side * 19.6, 2.6, -16), Vector2(3.0, 1.8), "#2a6aff", -side * PI * 0.5)
		screen(Vector3(side * 19.6, 2.6, -28), Vector2(3.0, 1.8), "#3a8aff", -side * PI * 0.5)

	# --- Rip's study (port, forward) ---
	light(Vector3(-11.5, 4.5, -6), Color(1.0, 0.8, 0.55), 1.4, 12.0)
	for k in 6:
		box(Vector3(-19.4, 1.5 + (k % 3) * 1.2, -10.5 + (k / 3) * 4.5), Vector3(0.6, 0.12, 4.0), "#4a3020")
		for b in 10:
			box(Vector3(-19.2, 1.85 + (k % 3) * 1.2, -12.2 + (k / 3) * 4.5 + b * 0.38), Vector3(0.3, 0.55, 0.22),
				["#6a2a1a", "#2a3a5a", "#5a4a1a", "#1a4a2a"][(b + k) % 4], false)
	box(Vector3(-11.5, 0.02, -6), Vector3(6.0, 0.04, 4.0), "#6a1e1e", false)
	box(Vector3(-12, 0.75, -7.5), Vector3(3.0, 0.1, 1.4), "#5a3a20")
	box(Vector3(-12, 0.37, -7.5), Vector3(2.8, 0.74, 1.2), "#3a2614")
	_ship_chair(Vector3(-12, 0.0, -9.0), "#5a2a1a", 1.0, PI)
	var globe := SphereMesh.new()
	globe.radius = 0.35
	globe.height = 0.7
	var gl := MeshInstance3D.new()
	gl.mesh = globe
	gl.material_override = _m("#3a6a8a", 0.2)
	gl.position = _w(Vector3(-13.0, 1.2, -7.5))
	city.add_child(gl)

	# --- Med bay (port, aft) ---
	light(Vector3(-11.5, 4.5, 6), Color(0.75, 1.0, 0.85), 1.6, 12.0)
	for k in 2:
		var mz := 3.5 + k * 5.0
		box(Vector3(-15.5, 0.6, mz), Vector3(1.2, 0.3, 2.6), "#e8e8ec", true, 0.0, 0.0)
		box(Vector3(-15.5, 1.3, mz - 1.2), Vector3(1.2, 1.2, 0.3), "#e8e8ec", false)
		box(Vector3(-15.5, 3.1, mz), Vector3(1.6, 0.15, 2.2), "#4fd0ff", false, 2.0)
		box(Vector3(-16.6, 2.0, mz), Vector3(0.12, 2.2, 0.12), "#8a929c", false)
	box(Vector3(-19.6, 2.4, 6), Vector3(0.1, 0.9, 0.3), "#60ff90", false, 2.0)
	box(Vector3(-19.6, 2.4, 6), Vector3(0.1, 0.3, 0.9), "#60ff90", false, 2.0)
	interactable("Med bay: patch up", Vector3(-12.0, 0.5, 6.0), "medbay")

	# --- Fabricator and galley (starboard, forward) ---
	light(Vector3(11.5, 4.5, -6), Color(0.8, 0.9, 1.0), 1.5, 12.0)
	box(Vector3(18.6, 2.2, -8), Vector3(1.6, 4.4, 3.0), "#565c64")
	box(Vector3(17.75, 2.0, -8), Vector3(0.1, 1.6, 1.8), "#3affd0", false, 2.0)
	interactable("Fabricator: make a new loadout", Vector3(16.0, 0.5, -8), "armory")
	box(Vector3(14, 0.5, -2.0), Vector3(8.0, 1.0, 1.0), "#5a626c")
	box(Vector3(14, 1.02, -2.0), Vector3(8.0, 0.04, 1.0), "#c8ccd2")
	for k in 4:
		box(Vector3(11.0 + k * 1.9, 1.15, -2.0), Vector3(0.14, 0.22, 0.14), ["#f0f0f0", "#c83a2a", "#2a5aa8", "#e8c84a"][k], false)

	# --- Training room (starboard, aft) ---
	light(Vector3(11.5, 4.5, 6), Color(0.7, 0.95, 1.0), 1.4, 12.0)
	for k in 4:
		box(Vector3(18.8, 1.2 + k * 0.6, 6), Vector3(0.3, 0.08, 4.0), "#8a929c", false)
	box(Vector3(19.4, 1.8, 6), Vector3(0.4, 3.6, 4.4), "#2a2c30")
	box(Vector3(18.9, 4.0, 6), Vector3(0.1, 0.25, 4.0), "#3affd0", false, 2.0)
	interactable("Armory: change your loadout", Vector3(17.0, 0.5, 4.5), "armory")
	box(Vector3(11.5, 0.02, 6), Vector3(7.0, 0.04, 7.0), "#2a3a4a", false)
	box(Vector3(11.5, 0.05, 6), Vector3(6.6, 0.02, 0.1), "#3affd0", false, 1.6)
	box(Vector3(11.5, 0.05, 6), Vector3(0.1, 0.02, 6.6), "#3affd0", false, 1.6)
	interactable("Target drill: smash drones for 45 seconds", Vector3(11.5, 0.5, 6.0), "drill")

	# --- Cargo bay, the Jump Ship and the brig ---
	light(Vector3(0, 5.5, 22), Color(0.85, 0.9, 1.0), 1.8, 22.0)
	light(Vector3(-10, 4.0, 26), Color(0.6, 0.8, 1.0), 1.2, 14.0)
	light(Vector3(13, 3.0, 24), Color(0.4, 0.7, 1.0), 1.4, 12.0)
	# The Jump Ship on its pad.
	box(Vector3(-10, 0.05, 25), Vector3(10, 0.1, 12), "#565c64")
	box(Vector3(-10, 0.07, 25), Vector3(9.4, 0.04, 0.12), amber, false, 1.6)
	box(Vector3(-10, 1.6, 25), Vector3(3.2, 2.2, 7.0), "#a7aeb6")
	box(Vector3(-10, 2.1, 21.2), Vector3(2.4, 1.2, 1.4), "#a7aeb6")
	box(Vector3(-10, 2.3, 20.6), Vector3(2.0, 0.7, 0.3), "#1c3550", false, 0.6)
	for side in [-1.0, 1.0]:
		box(Vector3(-10 + side * 3.0, 1.2, 26), Vector3(3.0, 0.3, 3.4), "#a7aeb6", true, 0.0, side * 0.25)
		box(Vector3(-10 + side * 1.0, 1.4, 28.7), Vector3(0.9, 0.9, 0.3), "#6ad0ff", false, 2.0)
	interactable("Take the Jump Ship back down to the city", Vector3(-6.0, 0.5, 25.0), "jump_ship_out")
	# The brig: two cells with glowing force fields.
	for k in 2:
		var cz := 18.0 + k * 6.0
		box(Vector3(18.0, h * 0.5, cz - 2.6), Vector3(4.0, h, 0.3), wall)
		box(Vector3(16.0, 1.6, cz), Vector3(0.1, 3.2, 4.8), "#4fb8ff", false, 1.4)
	box(Vector3(18.0, h * 0.5, 29.4), Vector3(4.0, h, 0.3), wall)
	# Cargo.
	for k in 6:
		kit(["Prop_Crate", "Prop_Crate_Tarp"][k % 2], Vector3(6.0 + (k % 3) * 1.8, (k / 3) * 1.5, 32.5), 0.0, Vector3.ONE * 0.95)
	spawn(Vector3(0, 0.5, 31))
	exit_door(Vector3(0, 0, size.z * 0.5 - 0.25), "The Waverider")


## A beam or panel leaning in the X-Y plane by `lean` radians.
func _brace(p: Vector3, lean: float, size: Vector3, color: String) -> void:
	city.add_box_xf(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, lean), _w(p)), size, _m(color), false)


## A seat for the bridge: a padded seat and back with the crew's harness.
func _ship_chair(p: Vector3, color: String, k := 1.0, rot := 0.0) -> void:
	var back := Vector3(0, 0.95, 0.5).rotated(Vector3.UP, rot) * k
	box(p + Vector3(0, 0.25, 0), Vector3(0.9, 0.5, 0.9) * k, "#2a2f36", true, 0.0, rot)
	box(p + Vector3(0, 0.6, 0), Vector3(1.0, 0.2, 1.0) * k, color, false, 0.0, rot)
	box(p + back, Vector3(1.0, 1.5, 0.22) * k, color, false, 0.0, rot)
	box(p + back + Vector3(0, 0.0, -0.13).rotated(Vector3.UP, rot), Vector3(0.12, 1.2, 0.04) * k, "#ffb04a", false, 1.2, rot)


func _batcave() -> void:
	# Under Wayne Tower: rough stone, a wall of screens, the suits.
	room(SIZES[id], "#2a2a2e", "#34343a", "#1a1a1e")
	light(Vector3(-10, 8, 0), Color(0.55, 0.65, 0.9), 1.4, 22.0)
	light(Vector3(10, 8, 0), Color(0.55, 0.65, 0.9), 1.4, 22.0)
	light(Vector3(0, 3.0, -9), Color(0.4, 0.6, 1.0), 2.0, 12.0)
	for k in 12:
		var x := -13.75 + k * 2.5
		box(Vector3(x, 4.5 + sin(k * 1.7) * 1.5, -13.4), Vector3(2.4, 9.0, 1.2), "#2e2e33", true, 0.0, k * 0.3)
	box(Vector3(0, 0.75, -9), Vector3(10, 0.12, 2.4), "#1a1a1e")
	for k in 5:
		screen(Vector3(-6 + k * 3.0, 2.6, -10.4), Vector2(2.8, 1.7), "#2a5aff")
	screen(Vector3(0, 5.2, -10.6), Vector2(8.0, 2.2), "#1e3a9a")
	box(Vector3(0, 7.2, -12.6), Vector3(3.6, 1.4, 0.2), "#c8102e", false, 1.5)
	mannequin("batwoman", Vector3(-11, 0.2, 2), 1.0)
	# A car on its turntable
	box(Vector3(9, 0.1, 4), Vector3(9, 0.2, 9), "#3a3a40")
	box(Vector3(9, 0.9, 4), Vector3(2.6, 1.0, 6.0), "#101014")
	box(Vector3(9, 1.6, 4.6), Vector3(2.0, 0.6, 2.6), "#101014")
	box(Vector3(9, 1.0, 1.0), Vector3(2.0, 0.2, 0.1), "#ff3a3a", false, 2.0)
	stations()
	spawn(Vector3(0, 0.5, 8))
	exit_door(Vector3(0, 0, 12.75), "Wayne Tower")


func _kent_barn() -> void:
	room(SIZES[id], "#6a5034", "#8a3a26", "#4a3424")
	light(Vector3(0, 7, 0), Color(1, 0.85, 0.6), 1.6, 22.0)
	light(Vector3(0, 3, 8), Color(1, 0.8, 0.5), 1.0, 10.0)
	# Hay bales and the loft
	for k in 8:
		box(Vector3(-9.0 + (k % 2) * 1.6, 0.6 + (k / 4) * 1.2, -12 + (k % 4) * 2.6), Vector3(1.5, 1.2, 2.4), "#c8a858")
	box(Vector3(5.5, 4.0, -9), Vector3(8, 0.3, 11), "#5a4024")
	for k in 4:
		box(Vector3(2.0 + (k % 2) * 7.0, 2.0, -4.0 - (k / 2) * 10.0), Vector3(0.4, 4.0, 0.4), "#4a3420")
	# Tractor
	box(Vector3(-7, 1.0, 6), Vector3(2.4, 1.4, 3.4), "#2a7a2a")
	box(Vector3(-7, 2.2, 5), Vector3(1.6, 1.2, 1.4), "#2a7a2a")
	for sx in [-1.0, 1.0]:
		box(Vector3(-7 + sx * 1.4, 0.8, 7), Vector3(0.5, 1.6, 1.6), "#1a1a1a")
	# The ship that brought Kal-El, and the suits
	box(Vector3(6, 0.6, 6), Vector3(2.4, 1.2, 3.6), "#c8ccd4")
	box(Vector3(6, 1.25, 6), Vector3(1.8, 0.1, 2.8), "#7ad0ff", false, 1.5)
	mannequin("superman", Vector3(-3, 0.2, -12.5), 1.0)
	mannequin("supergirl", Vector3(0.5, 0.2, -12.5), 1.0)
	spawn(Vector3(0, 0.5, 10))
	exit_door(Vector3(0, 0, 13.75), "Kent Farm")


func _jsa_hq() -> void:
	# The Justice Society's old brownstone: wood panels, the round table, and
	# the costumes of the Golden Age on display.
	room(SIZES[id], "#4a3424", "#5a3a2a", "#2a1e16")
	light(Vector3(-8, 5, 0), Color(1, 0.85, 0.6), 1.5, 20.0)
	light(Vector3(8, 5, 0), Color(1, 0.85, 0.6), 1.5, 20.0)
	light(Vector3(0, 4, -2), Color(1, 0.9, 0.7), 1.2, 12.0)
	# The round table, with a chair for every member.
	var table := CylinderMesh.new()
	table.top_radius = 3.0
	table.bottom_radius = 3.0
	table.height = 0.15
	var mi := MeshInstance3D.new()
	mi.mesh = table
	mi.material_override = _m("#6a4a2a")
	mi.position = _w(Vector3(0, 0.9, -2))
	city.add_child(mi)
	box(Vector3(0, 0.45, -2), Vector3(0.8, 0.9, 0.8), "#3a2a1a")
	for k in 8:
		var ang := k * TAU / 8.0
		box(Vector3(cos(ang) * 3.8, 0.5, -2 + sin(ang) * 3.8), Vector3(0.7, 1.0, 0.7), "#2a1e16", true, 0.0, -ang)
	box(Vector3(0, 0.99, -2), Vector3(1.6, 0.02, 1.6), "#e6b422", false, 0.8)
	box(Vector3(0, 4.6, -11.85), Vector3(12, 1.2, 0.2), "#1d3fa8", false, 0.3)
	# The trophy wall: suits of the JSA.
	var suits := ["stargirl", "starman", "wildcat", "hourman", "dr_midnite", "dr_fate", "green_lantern", "hawkman"]
	for k in suits.size():
		mannequin(suits[k], Vector3(-12.25 + k * 3.5, 0.2, -10.2), 1.0)
	# The Thunderbolt's pen, Fate's helmet case and the Cosmic Converter Belt.
	box(Vector3(-11, 1.0, 4), Vector3(1.4, 2.0, 1.4), "#2a1e16")
	box(Vector3(-11, 2.2, 4), Vector3(0.7, 0.7, 0.7), "#d8a21e", false, 0.6)
	box(Vector3(11, 1.0, 4), Vector3(1.4, 2.0, 1.4), "#2a1e16")
	box(Vector3(11, 2.1, 4), Vector3(0.9, 0.18, 0.4), "#c8102e", false, 0.4)
	interactable("Call the Justice Society (recruit three members)", Vector3(0, 0.5, 2.5), "jsa_rollcall")
	interactable("Start the Survival Simulator", Vector3(6, 0.5, 6), "training")
	stations()
	spawn(Vector3(0, 0.5, 8))
	exit_door(Vector3(0, 0, 11.75), "JSA Headquarters")


## A row of barred cells down both side walls.
func _cells() -> void:
	var size: Vector3 = SIZES[id]
	for p in cell_points(id):
		var side := signf(p.x)
		var front_x: float = p.x - side * 2.0
		for b in 7:
			box(Vector3(front_x, 1.6, p.z - 1.8 + b * 0.6), Vector3(0.1, 3.2, 0.1), "#5a5f68")
		box(Vector3(p.x, 1.6, p.z + 2.05), Vector3(4.2, 3.2, 0.2), "#4a4c50")
		box(Vector3(p.x + side * 1.4, 0.35, p.z - 0.8), Vector3(1.0, 0.5, 2.0), "#7a7a74")
		interactable("Cell", Vector3(front_x - side * 1.0, 0.5, p.z), "cell", str(cell_points(id).find(p)))


func _queen_consolidated() -> void:
	# The lobby of Queen Consolidated: marble, glass and the elevator up.
	room(SIZES[id], "#d8d8d4", "#2a3a2e", "#e8e8e4")
	light(Vector3(-8, 6, 0), Color(1, 0.98, 0.92), 1.6, 20.0)
	light(Vector3(8, 6, 0), Color(1, 0.98, 0.92), 1.6, 20.0)
	box(Vector3(0, 0.6, -2), Vector3(8, 1.2, 1.4), "#1a1a1e")
	box(Vector3(0, 1.25, -2), Vector3(8.2, 0.1, 1.6), "#c8c8c0")
	box(Vector3(0, 5.0, -12.85), Vector3(14, 1.4, 0.2), "#1a2a1e", false, 0.4)
	for x in [-12.0, 12.0]:
		box(Vector3(x, 3.5, -6), Vector3(1.0, 7.0, 1.0), "#c8c8c0")
		box(Vector3(x, 3.5, 4), Vector3(1.0, 7.0, 1.0), "#c8c8c0")
	# Oliver's office corner: a glass desk and the hood on the wall.
	desk(Vector3(-9, 0, -8), 2.6, 0.0, "#3aff6a")
	mannequin("green_arrow", Vector3(-12, 0.2, -10.5), 1.0)
	# Elevator
	box(Vector3(10, 2.0, -12.7), Vector3(3.6, 4.0, 0.3), "#8a929c")
	box(Vector3(10, 4.3, -12.6), Vector3(1.6, 0.3, 0.1), "#ffd23a", false, 2.0)
	interactable("Take the elevator to the roof", Vector3(10, 0.5, -10.5), "elevator", id)
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 12.75), "Queen Consolidated")


func _ccpd() -> void:
	# The Central City Police Department: the bullpen, Joe's desk, the holding
	# cell and Barry's crime lab.
	room(SIZES[id], "#5a5448", "#8a7a64", "#3a3a36")
	light(Vector3(-8, 5, 0), Color(1, 0.95, 0.85), 1.5, 20.0)
	light(Vector3(8, 5, 0), Color(1, 0.95, 0.85), 1.5, 20.0)
	for k in 6:
		desk(Vector3(-9.0 + (k % 3) * 5.0, 0, -2.0 + (k / 3) * 5.0), 2.2, 0.0, "#3a8aff")
	# Crime lab, up the stairs at the back.
	box(Vector3(8, 1.6, -9), Vector3(14, 0.3, 8), "#4a4a46")
	for k in 6:
		box(Vector3(-0.5 + k * 0.6, 0.15 + k * 0.27, -5.8), Vector3(1.0, 0.3, 1.6), "#4a4a46")
	box(Vector3(8, 2.3, -10), Vector3(6, 1.2, 1.2), "#e8e8ec")
	screen(Vector3(8, 3.4, -12.6), Vector2(5, 2), "#ffd23a")
	# Holding cell for anyone you bring in.
	for b in 7:
		box(Vector3(-13.5 + b * 0.5, 1.6, -9.5), Vector3(0.1, 3.2, 0.1), "#5a5f68")
	stations(false, true)
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 12.75), "CCPD")


func _l_corp() -> void:
	room(SIZES[id], "#e8e8ec", "#b8c4d0", "#f0f0f4")
	light(Vector3(0, 6, 0), Color(0.95, 0.98, 1.0), 1.8, 24.0)
	box(Vector3(0, 0.6, -3), Vector3(7, 1.2, 1.4), "#2a2a2e")
	# Lena's lab: a lead-lined case and a kryptonite sample under glass.
	box(Vector3(-9, 0.8, -8), Vector3(5, 1.6, 2.4), "#c8ccd4")
	box(Vector3(-9, 1.9, -8), Vector3(1.0, 0.6, 1.0), "#6bff6b", false, 2.5)
	screen(Vector3(-9, 3.4, -12.6), Vector2(5, 2), "#6bff6b")
	box(Vector3(10, 2.0, -12.7), Vector3(3.6, 4.0, 0.3), "#8a929c")
	interactable("Take the elevator to the roof", Vector3(10, 0.5, -10.5), "elevator", id)
	stations(true, true)
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 12.75), "L-Corp")


func _iron_heights() -> void:
	# Iron Heights: the meta wing, with power-dampening cells down both walls.
	room(SIZES[id], "#4a4c50", "#6a6c70", "#2a2c30")
	light(Vector3(0, 5, -6), Color(0.85, 0.9, 1.0), 1.5, 22.0)
	light(Vector3(0, 5, 6), Color(0.85, 0.9, 1.0), 1.5, 22.0)
	_cells()
	box(Vector3(0, 0.6, -10), Vector3(6, 1.2, 1.4), "#2a2a2e")
	screen(Vector3(0, 2.4, -10.8), Vector2(4, 1.4), "#3a8aff")
	spawn(Vector3(0, 0.5, 11))
	exit_door(Vector3(0, 0, 14.75), "Iron Heights")


func _arkham() -> void:
	room(SIZES[id], "#5a6458", "#7a8474", "#3a4038")
	light(Vector3(0, 5, -4), Color(0.8, 1.0, 0.85), 1.2, 20.0)
	light(Vector3(0, 5, 6), Color(0.8, 1.0, 0.85), 1.0, 20.0)
	_cells()
	box(Vector3(0, 0.6, -9), Vector3(5, 1.2, 1.4), "#2a2a2e")
	spawn(Vector3(0, 0.5, 10))
	exit_door(Vector3(0, 0, 13.75), "Arkham Asylum")


func _garfield() -> void:
	# Garfield High: the hallway, lockers and Principal Pierce's office.
	room(SIZES[id], "#a8946c", "#c8b890", "#e8e0d0")
	light(Vector3(0, 4.5, 0), Color(1, 0.96, 0.86), 1.6, 22.0)
	for k in 12:
		box(Vector3(-15.4, 1.0, -10.0 + k * 1.2), Vector3(0.6, 2.0, 1.1), "#2a6a9a" if k % 2 else "#2a5a8a")
	desk(Vector3(9, 0, -8), 2.6, 0.0, "#ffd27a")
	mannequin("black_lightning", Vector3(13, 0.2, -10.5), 1.0)
	stations(true, true)
	spawn(Vector3(0, 0.5, 8))
	exit_door(Vector3(0, 0, 11.75), "Garfield High")
