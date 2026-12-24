class_name Interiors
extends RoomKit
## Walk-in interiors: labs, lairs, newsrooms, police stations, schools and the
## Waverider. RoomKit holds the furniture; this file says what stands where.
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
	"queen_consolidated", "ccpd", "l_corp", "iron_heights", "arkham", "garfield",
	"scpd", "gcpd", "daily_planet", "flash_museum", "pit_stop", "whitmore_house", "clinic", "blue_valley_high"]
## Rooms with cells: inmates sit in them, and arrested villains go in them.
const PRISONS := ["iron_heights", "arkham"]
## Police stations also take prisoners, in the holding cell.
const STATIONS := ["ccpd", "scpd", "gcpd"]
const BUNKER_SUITS := ["green_arrow", "speedy", "black_canary", "spartan", "wild_dog", "arsenal"]
const NAMES := {"star_labs": "S.T.A.R. Labs", "bunker": "The Arrow Bunker", "jitters": "Jitters",
	"catco": "CatCo Worldwide", "deo": "The D.E.O.", "waverider": "The Waverider",
	"batcave": "The Batcave", "kent_barn": "The Kent Barn", "jsa_hq": "JSA Headquarters",
	"queen_consolidated": "Queen Consolidated", "ccpd": "CCPD", "l_corp": "L-Corp", "iron_heights": "Iron Heights",
	"arkham": "Arkham Asylum", "garfield": "Garfield High",
	"scpd": "SCPD", "gcpd": "GCPD", "daily_planet": "The Daily Planet", "flash_museum": "The Flash Museum",
	"pit_stop": "The Pit Stop", "whitmore_house": "The Whitmore-Dugan House", "clinic": "Freeland Clinic",
	"blue_valley_high": "Blue Valley High"}
## Room footprints (width, height, depth). The doorway is in the middle of
## the +Z wall, which faces the street when a room sits in its building.
const SIZES := {"star_labs": Vector3(34, 6, 28), "bunker": Vector3(30, 5, 22), "jitters": Vector3(20, 4.2, 16),
	"catco": Vector3(36, 4.6, 26), "deo": Vector3(34, 7, 30), "waverider": Vector3(40, 7, 72),
	"batcave": Vector3(30, 9, 26), "kent_barn": Vector3(20, 8, 28), "jsa_hq": Vector3(30, 6, 24),
	"queen_consolidated": Vector3(30, 7, 26), "ccpd": Vector3(32, 6, 26), "l_corp": Vector3(30, 7, 26),
	"iron_heights": Vector3(40, 6, 30), "arkham": Vector3(34, 6, 28), "garfield": Vector3(32, 5, 24),
	"scpd": Vector3(30, 5, 24), "gcpd": Vector3(30, 6, 24), "daily_planet": Vector3(32, 6, 26),
	"flash_museum": Vector3(36, 8, 28), "pit_stop": Vector3(28, 4.8, 14), "whitmore_house": Vector3(20, 4.2, 14),
	"clinic": Vector3(28, 5, 22), "blue_valley_high": Vector3(36, 6, 28)}
const DOOR_W := 3.4
const DOOR_H := 3.4

## Where each room is on the current map: id -> {origin, yaw, remote}.
static var placed: Dictionary = {}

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
		b.finish()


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
		hospital_bed(Vector3(x - 0.3, 0, z), -PI * 0.5)
		box(Vector3(x + 1.25, 2.4, z), Vector3(0.1, 0.9, 0.3), "#60ff90", false, 1.4)
		box(Vector3(x + 1.25, 2.4, z), Vector3(0.1, 0.3, 0.9), "#60ff90", false, 1.4)
		interactable("Med bay: patch up", Vector3(x - 2.2, 0.5, z), "medbay")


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
	# Under Verdant: raw concrete, green light, the salmon ladder and a wall
	# of suits either side of the way in.
	room(SIZES[id], "#5c5e60", "#5a5d60", "#2a2c30", CONCRETE, CONCRETE, "#26282c")
	for x in [-9.0, 0.0, 9.0]:
		for z in [-5.0, 5.0]:
			ceiling_light(x, z, Color(0.78, 1.0, 0.82), 1.3, 14.0)
	for x in [-5.0, 5.0]:
		for z in [-9.8, 7.2]:
			surface(Vector3(x, 2.5, z), Vector3(0.7, 5.0, 0.7), "#4a4c50", CONCRETE)
	# Sparring mat, with a training dummy
	rug(Vector3(0, 0, 1.5), Vector2(8.0, 6.0), "#2c4030", "#1c2620")
	piece(Vector3(2.6, 0, 3.2))
	disc(Vector3(0, 0.06, 0), 0.4, 0.12, "#2a2a2c")
	disc(Vector3(0, 1.1, 0), 0.17, 1.4, "#8a6a44")
	disc(Vector3(0, 1.95, 0), 0.12, 0.26, "#8a6a44")
	for y in [0.9, 1.4]:
		part(Vector3(0, y, 0.25), Vector3(0.07, 0.07, 0.5), "#6a4a2c", false, 0.0, y)
	# Salmon ladder
	piece(Vector3(-9.5, 0, -8.6))
	for side in [-1.0, 1.0]:
		part(Vector3(side * 1.1, 2.4, 0), Vector3(0.16, 4.8, 0.2), "#7a7e84", true)
		for k in 9:
			part(Vector3(side * 1.1, 1.3 + k * 0.38, 0.16), Vector3(0.14, 0.05, 0.16), "#b8bcc2")
	disc(Vector3(0, 2.9, 0.16), 0.025, 2.7, "#e0e2e6", 0.0, -1.0, true)
	# Felicity's station: a ring of screens on a raised platform
	surface(Vector3(5.5, 0.12, -7.6), Vector3(10.0, 0.24, 5.4), "#3a3d42", CONCRETE)
	box(Vector3(5.5, 0.2, -4.88), Vector3(10.0, 0.06, 0.04), "#5aff8a", false, 1.8)
	for k in 3:
		var x := 2.6 + k * 2.9
		workstation(Vector3(x, 0.24, -8.6), PI, "#22252a", "#3ad070")
		screen(Vector3(x, 3.0, -10.6), Vector2(2.7, 1.5), ["#1f7a48", "#2a9a5c", "#1c6a7a"][k])
	person(Vector3(5.6, 0.24, -6.4), 0.4)
	server_rack(Vector3(12.0, 0, -10.0), 0.0)
	server_rack(Vector3(12.9, 0, -10.0), 0.0)
	server_rack(Vector3(13.8, 0, -10.0), 0.0)
	var slots := [-11.5, -8.5, -5.5, 5.5, 8.5, 11.5]
	for k in BUNKER_SUITS.size():
		mannequin(BUNKER_SUITS[k], Vector3(slots[k], 0.2, 9.4))
		box(Vector3(slots[k], 3.6, 10.6), Vector3(1.8, 0.08, 0.1), "#9affb8", false, 2.0)
	# Arrows and bows along the wall
	piece(Vector3(14.5, 0, -2.0), -PI * 0.5)
	part(Vector3(0, 1.6, 0), Vector3(5.0, 2.4, 0.1), "#26282c")
	for k in 14:
		part(Vector3(-2.2 + k * 0.2, 1.6, 0.1), Vector3(0.025, 1.3, 0.025), "#c8b090")
		part(Vector3(-2.2 + k * 0.2, 2.2, 0.1), Vector3(0.07, 0.2, 0.02), "#2fa05a")
	for k in 7:
		var b := (k - 3) * 0.26
		part(Vector3(1.6 - cos(b) * 0.35, 1.7 + sin(b) * 1.1, 0.1), Vector3(0.06, 0.32, 0.05), "#2f6a40")
	kit("Prop_Crate", Vector3(-13.4, 0, -9.6), 0.2)
	kit("Prop_Crate_Tarp", Vector3(-13.2, 0, -7.4), 0.1)
	table(Vector3(-4.0, 0, -9.2), Vector2(2.6, 1.0), "#3a3d42")
	stations()
	spawn(Vector3(0, 0.5, 5))
	exit_door(Vector3(0, 0, 10.75), "Verdant")


func _jitters() -> void:
	# The coffee shop where Team Flash hangs out: brick, dark wood, warm bulbs.
	room(SIZES[id], "#8a5c38", "#a8624a", "#4a3828", BOARDS, BRICK, "#2e1e14")
	for x in [-5.0, 5.0]:
		light(Vector3(x, 3.4, 0.5), Color(1, 0.86, 0.66), 1.4, 13.0)
	light(Vector3(0, 3.2, -6.4), Color(1, 0.88, 0.7), 1.0, 8.0)
	for x in [-4.0, -2.0, 0.0, 2.0, 4.0]:
		pendant(x, -4.7, 2.5)
	counter(Vector3(0, 0, -4.9), Vector2(11.0, 0.9), "#6a4228", "#2a1a10")
	# On the counter: the till, the espresso machine, cakes under glass
	piece(Vector3(2.2, 1.11, -4.9))
	part(Vector3(0, 0.16, 0), Vector3(0.4, 0.32, 0.36), "#24262a")
	part(Vector3(0, 0.38, -0.05), Vector3(0.36, 0.24, 0.05), "#5a90b8", false, 0.7)
	piece(Vector3(-3.6, 1.11, -5.0))
	part(Vector3(0, 0.34, 0), Vector3(1.3, 0.62, 0.6), "#b8bcc2")
	part(Vector3(0, 0.7, 0), Vector3(1.34, 0.08, 0.64), "#8a2a1e")
	for x in [-0.35, 0.35]:
		disc(Vector3(x, 0.3, 0.34), 0.06, 0.1, "#2a2c30")
		part(Vector3(x, 0.25, 0.46), Vector3(0.05, 0.05, 0.22), "#2a1a10")
	pane(Vector3(-0.6, 1.42, -4.9), Vector3(2.0, 0.6, 0.7), false)
	piece(Vector3(-0.6, 1.11, -4.9))
	for k in 6:
		disc(Vector3(-0.8 + k * 0.32, 0.12, 0.1 * (k % 2)), 0.11, 0.16, ["#c88a4a", "#5a3420", "#e8c8a0"][k % 3])
		disc(Vector3(-0.8 + k * 0.32, 0.4, 0.0), 0.1, 0.1, ["#d8a868", "#a83a3a", "#7a4a2a"][k % 3])
	for k in 5:
		cup(Vector3(3.2 + k * 0.16, 1.11, -4.8 + (k % 2) * 0.16))
	# Behind it: shelves of tins and mugs, and the chalkboards
	for x in [-4.4, 4.4]:
		shelves(Vector3(x, 0, -7.4), 0.0, 3.4, 2.2, ["#c8a878", "#7a3a2a", "#e8e0d0", "#3a5a4a"], "#4a2e1c")
	for k in 3:
		piece(Vector3(-3.4 + k * 3.4, 3.1, -7.66))
		part(Vector3.ZERO, Vector3(3.1, 1.3, 0.06), "#5a3a22")
		part(Vector3(0, 0, 0.03), Vector3(2.9, 1.1, 0.03), "#23282a")
		for n in 6:
			part(Vector3(-0.7, 0.4 - n * 0.16, 0.05), Vector3(0.9 + (n * 3 % 4) * 0.1, 0.03, 0.01), "#d8d4c4")
			part(Vector3(0.95, 0.4 - n * 0.16, 0.05), Vector3(0.24, 0.03, 0.01), "#e8c070")
	person(Vector3(1.2, 0, -6.2))
	# Tables
	for p in [Vector3(-3.4, 0, -1.2), Vector3(3.4, 0, -1.2), Vector3(-3.4, 0, 2.6), Vector3(3.6, 0, 2.4)]:
		round_table(p, 0.6, "#7a5030")
		for a in [0.4, 0.4 + PI]:
			chair(p + Vector3(sin(a), 0, cos(a)) * 1.0, a + PI, "#3e281a", true)
		cup(p + Vector3(0.2, 0.78, 0.1))
		cup(p + Vector3(-0.22, 0.78, -0.12), "#c83a2a")
	# The sofa corner
	rug(Vector3(-7.6, 0, 3.0), Vector2(3.6, 4.6), "#6a2e26")
	sofa(Vector3(-9.1, 0, 3.0), PI * 0.5, "#7a4a30", 2.6)
	sofa(Vector3(-7.4, 0, 5.6), PI, "#4a5a4c", 1.4)
	table(Vector3(-7.4, 0, 3.0), Vector2(0.8, 1.4), "#4a2e1c", 0.42)
	cup(Vector3(-7.4, 0.45, 2.7))
	floor_lamp(Vector3(-9.3, 0, 5.4))
	bookshelf(Vector3(-9.55, 0, -0.6), PI * 0.5, 2.2, 2.2)
	picture(Vector3(-9.72, 2.9, 3.0), PI * 0.5, Vector2(1.6, 1.0), ["#d8b070", "#8a5a34", "#3a2a1e"])
	picture(Vector3(9.72, 2.3, -2.4), -PI * 0.5, Vector2(1.2, 1.6), ["#8aa8b8", "#c89a5a", "#5a3a2a"])
	# A bar with stools at the street windows
	for x in [-5.8, 5.8]:
		window_wall(Vector3(x, 2.3, 7.7), PI, Vector2(5.6, 2.2), "#2e1e14")
	table(Vector3(6.0, 0, 7.0), Vector2(5.0, 0.5), "#5a3a22", 1.05)
	for k in 4:
		stool(Vector3(4.2 + k * 1.2, 0, 6.1))
	person(Vector3(8.6, 0, 1.4), -PI * 0.5)
	person(Vector3(-1.9, 0, -0.6), -PI * 0.6)
	plant_pot(Vector3(9.2, 0, 4.4), 1.2, "#7a4a34")
	plant_pot(Vector3(-2.7, 0, 7.2), 1.0, "#7a4a34")
	spawn(Vector3(0, 0.5, 5))
	exit_door(Vector3(0, 0, 7.7), "Jitters")


func _catco() -> void:
	# Cat Grant's empire: white, bright and glossy, her glass office at the
	# back with its wall of televisions, and covers all down one side.
	room(SIZES[id], "#dcdad6", "#eceae6", "#f0f0ee", MARBLE, PLASTER, "#c8c4bc")
	for x in [-12.0, 0.0, 12.0]:
		for z in [-6.0, 6.0]:
			ceiling_light(x, z, Color(1, 0.99, 0.95), 1.0, 14.0)
	for row in 2:
		for k in 4:
			var p := Vector3(-13.0 + k * 4.4, 0, -3.0 + row * 5.0)
			workstation(p, 0.0, "#e8e6e2", "#6ab0e0", "civilian" if (k + row) % 3 == 0 else "")
			box(p + Vector3(0, 1.0, 0.5), Vector3(1.9, 0.6, 0.05), "#8fb4c8", false)
	# Her office
	glass_office(Vector3(11.4, 0, -8.6), Vector2(12.4, 8.0), 4.4, "#b8b4ac")
	glass_side(Vector3(5.2, 0, -8.6), 8.0, 4.4, "#b8b4ac")
	rug(Vector3(11.4, 0, -8.6), Vector2(8.0, 5.6), "#d8d0c4", "#b89a6a")
	piece(Vector3(11.4, 0, -9.6))
	part(Vector3(0, 0.76, 0), Vector3(3.0, 0.07, 1.2), "#f4f2ee", true)
	for x in [-1.3, 1.3]:
		part(Vector3(x, 0.37, 0), Vector3(0.1, 0.74, 1.1), "#c8a45a")
	disc(Vector3(-1.1, 0.95, 0), 0.1, 0.3, "#e8b0c0", 0.0, 0.14)
	chair(Vector3(11.4, 0, -10.6), 0.0, "#f0eeea")
	sofa(Vector3(8.0, 0, -6.4), PI * 0.25, "#f0ece4", 2.4)
	for k in 8:
		screen(Vector3(8.7 + (k % 4) * 1.8, 2.3 + (k / 4) * 1.15, -12.6), Vector2(1.7, 1.05), ["#5a90c8", "#c86a5a", "#6aa878", "#d8b060"][(k * 3) % 4])
	# Magazine covers along the back
	for k in 7:
		picture(Vector3(-15.6 + k * 2.9, 2.5, -12.7), 0.0, Vector2(1.6, 2.2),
			[["#d84a5a", "#f0d0b0", "#2a2a3a"], ["#4a8ac8", "#e8c8a8", "#c83a3a"], ["#e8c04a", "#d8a888", "#3a3a4a"]][k % 3], "#f8f8f6")
	# Reception
	counter(Vector3(6.6, 0, 7.4), Vector2(4.4, 1.0), "#f2f0ec", "#c8a45a", -0.4)
	person(Vector3(7.2, 0, 6.2), 0.0)
	sofa(Vector3(14.6, 0, 9.4), -PI * 0.5, "#c8b8a4", 3.0)
	table(Vector3(12.8, 0, 9.4), Vector2(0.8, 1.6), "#f4f2ee", 0.42)
	plant_pot(Vector3(16.8, 0, 11.6), 1.5)
	plant_pot(Vector3(-16.4, 0, 11.6), 1.5)
	plant_pot(Vector3(4.4, 0, -3.6), 1.3)
	# Balcony with a view (Kara's favourite spot)
	window_wall(Vector3(-17.7, 2.3, 0), PI * 0.5, Vector2(12.0, 3.6), "#d0ccc4")
	sofa(Vector3(-15.0, 0, 9.4), PI * 0.5, "#8fa8b8", 2.4)
	interactable("Step out onto the balcony", Vector3(-16, 0.5, 0), "balcony")
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 12.7), "CatCo Worldwide")


func _deo() -> void:
	# The desert base's city twin: dark steel, a glowing table and Kara's
	# sun bed in the med bay.
	room(SIZES[id], "#4a5058", "#454c56", "#262a30", TILES, CONCRETE, "#1c2026")
	for x in [-10.0, 10.0]:
		for z in [-9.0, 6.0]:
			ceiling_light(x, z, Color(0.8, 0.88, 1.0), 1.3, 16.0)
	light(Vector3(0, 2.4, 0), Color(0.45, 0.72, 1.0), 1.6, 9.0)
	# The holo table
	piece(Vector3.ZERO)
	disc(Vector3(0, 0.45, 0), 2.7, 0.9, "#20252c", 0.0, 2.3)
	disc(Vector3(0, 0.95, 0), 2.7, 0.12, "#3a424c")
	disc(Vector3(0, 1.02, 0), 2.35, 0.03, "#2f7fd0", 1.4)
	for k in 9:
		disc(Vector3(sin(k * 2.4) * (0.4 + k * 0.17), 1.1 + (k % 4) * 0.09, cos(k * 2.4) * (0.4 + k * 0.17)), 0.12, 0.1 + (k % 4) * 0.18, "#8fd0ff", 1.8)
	city.add_cylinder_collision(_w(Vector3(0, 0.5, 0)), 2.7, 1.0)
	# The command wall
	surface(Vector3(0, 0.25, -11.6), Vector3(22.0, 0.5, 5.6), "#3a4048", CONCRETE)
	stairs(Vector3(0, 0, -7.6), PI, 0.5, 1.2, 4.0, "#3a4048")
	screen(Vector3(0, 3.9, -14.6), Vector2(8.0, 4.0), "#2a62b0")
	for x in [-7.0, 7.0]:
		screen(Vector3(x, 4.6, -14.6), Vector2(5.0, 2.4), "#1f4f90")
		screen(Vector3(x, 2.2, -14.6), Vector2(5.0, 1.8), "#2f7a9a")
	for x in [-8.0, -4.6, 4.6, 8.0]:
		workstation(Vector3(x, 0.5, -11.4), PI, "#2c3138", "#4f9ae0", "civilian" if x == -4.6 else "")
	# Agents' desks
	for x in [-9.5, -5.5, 5.5, 9.5]:
		workstation(Vector3(x, 0, 7.0), 0.0, "#30363e", "#4f9ae0", "police" if x == 9.5 else "")
	# Glass meeting room on the right, servers on the left
	glass_side(Vector3(10.6, 0, -4.0), 7.0, 3.2, "#5a636e")
	table(Vector3(13.8, 0, -4.0), Vector2(1.6, 4.4), "#22272e")
	for k in 3:
		chair(Vector3(12.5, 0, -5.4 + k * 1.4), PI * 0.5, "#20242a")
		chair(Vector3(15.1, 0, -5.4 + k * 1.4), -PI * 0.5, "#20242a")
	for k in 5:
		server_rack(Vector3(-16.2, 0, -7.0 + k * 1.0), PI * 0.5, "#4fb0ff")
	# The emblem behind glass, and the sun bed
	hospital_bed(Vector3(-13.0, 0, 1.2), PI * 0.5)
	box(Vector3(-13.0, 2.7, 1.2), Vector3(2.2, 0.12, 1.2), "#ffd86a", false, 2.6)
	light(Vector3(-13.0, 2.3, 1.2), Color(1, 0.85, 0.45), 1.2, 5.0)
	for x in [-6.0, 6.0]:
		for z in [-7.0, 3.6]:
			surface(Vector3(x * 2.0, 3.5, z), Vector3(0.6, 7.0, 0.6), "#2c3138", CONCRETE)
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


## A seat for the bridge: a padded seat and back with the crew's harness.
func _ship_chair(p: Vector3, color: String, k := 1.0, rot := 0.0) -> void:
	var back := Vector3(0, 0.95, 0.5).rotated(Vector3.UP, rot) * k
	box(p + Vector3(0, 0.25, 0), Vector3(0.9, 0.5, 0.9) * k, "#2a2f36", true, 0.0, rot)
	box(p + Vector3(0, 0.6, 0), Vector3(1.0, 0.2, 1.0) * k, color, false, 0.0, rot)
	box(p + back, Vector3(1.0, 1.5, 0.22) * k, color, false, 0.0, rot)
	box(p + back + Vector3(0, 0.0, -0.13).rotated(Vector3.UP, rot), Vector3(0.12, 1.2, 0.04) * k, "#ffb04a", false, 1.2, rot)


func _batcave() -> void:
	# Under Wayne Tower: rough stone, a wall of screens, the suit, the car.
	room(SIZES[id], "#3c3e44", "#3a3c42", "#1e1f24", CONCRETE, CONCRETE)
	for x in [-9.0, 9.0]:
		light(Vector3(x, 7.4, 1), Color(0.62, 0.72, 0.95), 1.5, 20.0)
	light(Vector3(0, 3.2, -8), Color(0.45, 0.65, 1.0), 1.5, 11.0)
	# Rock: leaning columns round the walls and stalactites overhead
	for k in 13:
		var x := -14.0 + k * 2.33
		box(Vector3(x, 4.5 + sin(k * 1.7) * 0.6, -12.5), Vector3(2.5, 9.0, 1.2 + (k % 3) * 0.35), ["#33353b", "#2c2e34", "#3a3c42"][k % 3], true, 0.0, k * 0.3)
	for side in [-1.0, 1.0]:
		for k in 5:
			box(Vector3(side * 14.6, 4.5, -9.0 + k * 3.0), Vector3(0.9 + (k % 3) * 0.3, 9.0, 2.6), ["#30323a", "#383a42"][k % 2], true, 0.0, side * 0.2 * (k % 3))
	for k in 22:
		piece(Vector3(-13.0 + fposmod(k * 7.3, 26.0), 0, -11.0 + fposmod(k * 4.7, 21.0)), k)
		var l := 0.7 + (k * 5 % 7) * 0.22
		disc(Vector3(0, 9.0 - l * 0.5, 0), 0.08, l, "#2e3036", 0.0, 0.42)
	# The computer, up two steps
	surface(Vector3(0, 0.2, -9.0), Vector3(13.0, 0.4, 5.0), "#2e3036", TILES)
	stairs(Vector3(0, 0, -5.5), PI, 0.4, 1.0, 5.0, "#2e3036")
	box(Vector3(0, 0.43, -6.52), Vector3(13.0, 0.05, 0.05), "#ff3a3a", false, 1.5)
	for k in 5:
		var a := (k - 2) * -0.24
		screen(Vector3((k - 2) * 2.5, 2.7, -10.9 + absf(k - 2.0) * 0.32), Vector2(2.4, 1.5), ["#2a4a9a", "#2f6ab8", "#3a80d0", "#2f6ab8", "#7a2a34"][k], a)
	screen(Vector3(0, 4.8, -11.3), Vector2(7.4, 2.2), "#23408c")
	piece(Vector3(0, 0.4, -9.2), PI)
	part(Vector3(0, 0.8, 0), Vector3(8.4, 0.08, 1.1), "#16181c", true)
	part(Vector3(0, 0.4, 0.4), Vector3(8.2, 0.8, 0.1), "#22252b")
	for k in 6:
		part(Vector3(-3.2 + k * 1.28, 0.86, -0.1), Vector3(0.9, 0.03, 0.3), "#33405a", false, 0.5)
	chair(Vector3(0, 0.4, -7.9), PI, "#16181c")
	person(Vector3(-2.2, 0.4, -7.6), PI)
	mannequin("batwoman", Vector3(-11, 0.2, 1.4), 1.0)
	box(Vector3(-11, 3.4, 1.0), Vector3(1.6, 0.08, 0.6), "#ff5a5a", false, 2.0)
	# Trophies
	for k in 3:
		display_case(Vector3(-11.6, 0, -2.0 - k * 1.9), PI * 0.5, "#22252b")
	piece(Vector3(-11.6, 1.0, -2.0))
	disc(Vector3(0, 0.03, 0), 0.2, 0.05, "#c8ccd4")
	piece(Vector3(-11.6, 1.0, -3.9))
	part(Vector3(0, 0.1, 0), Vector3(0.2, 0.2, 0.34), "#7a2a9a", false, 0.5)
	kit("Gun_Pistol", Vector3(-11.6, 1.0, -5.8), 0.3, Vector3.ONE, false)
	# The car on its turntable
	piece(Vector3(9, 0, 2.6))
	disc(Vector3(0, 0.05, 0), 4.0, 0.1, "#3c4048")
	disc(Vector3(0, 0.11, 0), 3.7, 0.03, "#2a2d33")
	for k in 12:
		var a := k * TAU / 12.0
		part(Vector3(sin(a) * 3.85, 0.13, cos(a) * 3.85), Vector3(0.5, 0.04, 0.08), "#ff5a4a", false, 1.8, a)
	car(Vector3(9, 0.12, 2.6), 0.5, "#121418")
	piece(Vector3(9, 0.12, 2.6), 0.5)
	for x in [-0.85, 0.85]:
		part(Vector3(x, 1.15, -2.0), Vector3(0.07, 0.7, 1.2), "#16181c")
	part(Vector3(0, 0.9, 1.5), Vector3(0.5, 0.08, 1.4), "#8a1420")
	for k in 3:
		server_rack(Vector3(13.2, 0, -6.4 - k), -PI * 0.5, "#ff6a4a")
	stations()
	spawn(Vector3(0, 0.5, 8))
	exit_door(Vector3(0, 0, 12.75), "Wayne Tower")


func _kent_barn() -> void:
	room(SIZES[id], "#7a6040", "#8a5434", "#4a3626", BOARDS, BOARDS)
	light(Vector3(0, 6.6, -4), Color(1, 0.88, 0.66), 1.4, 18.0)
	light(Vector3(0, 6.0, 7), Color(1, 0.86, 0.62), 1.3, 16.0)
	# Posts and roof beams
	for z in [-10.0, -4.0, 2.0, 8.0]:
		for x in [-9.4, 9.4]:
			box(Vector3(x, 4.0, z), Vector3(0.35, 8.0, 0.35), "#4a3220")
		box(Vector3(0, 7.6, z), Vector3(19.4, 0.4, 0.35), "#4a3220", false)
		_brace(Vector3(-8.2, 6.6, z), 0.8, Vector3(3.0, 0.22, 0.22), "#4a3220")
		_brace(Vector3(8.2, 6.6, z), -0.8, Vector3(3.0, 0.22, 0.22), "#4a3220")
	# Hay bales and the loft where Clark used to watch the stars
	for k in 11:
		var p := Vector3(-8.2 + (k % 2) * 1.7, 0.5 + (k / 6) * 1.0, -12.2 + (k % 6) * 1.35)
		box(p, Vector3(1.6, 0.96, 1.2), "#d0ac58" if k % 2 else "#c49e4c", true, 0.0, (k % 3 - 1) * 0.06)
		for x in [-0.4, 0.4]:
			box(p + Vector3(x, 0, 0), Vector3(0.05, 0.99, 1.23), "#8a6a34", false, 0.0, (k % 3 - 1) * 0.06)
	surface(Vector3(5.6, 3.4, -9.0), Vector3(8.2, 0.24, 9.6), "#7a5836", BOARDS)
	for x in [1.7, 9.0]:
		box(Vector3(x, 1.65, -4.5), Vector3(0.3, 3.3, 0.3), "#4a3220")
	railing(Vector3(1.6, 3.5, -4.3), Vector3(7.0, 3.5, -4.3), "#6a4a2e")
	railing(Vector3(1.6, 3.5, -13.4), Vector3(1.6, 3.5, -4.3), "#6a4a2e")
	stairs(Vector3(8.4, 0, 0.9), PI, 3.5, 5.2, 1.5, "#6a4a2e")
	sofa(Vector3(5.6, 3.52, -12.6), 0.0, "#7a3a2e", 2.0)
	bookshelf(Vector3(8.6, 3.52, -13.2), 0.0, 1.6, 1.8)
	rug(Vector3(5.4, 3.52, -10.4), Vector2(3.0, 2.2), "#3a4a6a")
	piece(Vector3(3.0, 3.52, -11.6), 0.7)   # the telescope
	disc(Vector3(0, 0.6, 0), 0.03, 1.2, "#2a2c30")
	city.add_box_xf(Transform3D(Basis(Vector3.UP, yaw + 0.7) * Basis(Vector3.RIGHT, -0.5), _w(Vector3(3.0, 4.8, -11.6))), Vector3(0.16, 0.16, 1.2), _m("#e8e8ea"), false)
	window_wall(Vector3(5.6, 5.8, -13.7), 0.0, Vector2(3.0, 1.8), "#e8e0d0")
	# The tractor
	piece(Vector3(-6.6, 0, 4.4), 0.25)
	part(Vector3(0, 1.1, 0.7), Vector3(0.9, 0.8, 2.0), "#2f8a3a", true)
	part(Vector3(0, 0.75, -0.6), Vector3(1.0, 0.4, 1.4), "#26282c")
	part(Vector3(0, 1.25, -0.9), Vector3(0.6, 0.12, 0.5), "#e8c83a")
	part(Vector3(0, 1.6, -1.15), Vector3(0.6, 0.6, 0.1), "#e8c83a")
	part(Vector3(0, 1.1, 1.72), Vector3(0.8, 0.6, 0.05), "#e8c83a")
	disc(Vector3(0.28, 1.9, 1.1), 0.05, 0.9, "#26282c")
	disc(Vector3(0, 1.62, -0.2), 0.22, 0.05, "#1a1c20")
	for x in [-0.85, 0.85]:
		wheel(Vector3(x, 0.8, -0.8), 0.8, 0.4)
		wheel(Vector3(x * 0.85, 0.42, 1.3), 0.42, 0.26)
	# The ship that brought Kal-El, under a tarp of light
	piece(Vector3(5.4, 0, 6.6), -0.3)
	part(Vector3(0, 0.2, 0), Vector3(1.8, 0.4, 2.6), "#5a4028", true)
	disc(Vector3(0, 0.62, 0), 0.7, 0.45, "#a8b0ba", 0.0, 1.0)
	disc(Vector3(0, 0.98, 0), 1.0, 0.28, "#c8d0d8", 0.0, 0.6)
	disc(Vector3(0, 1.14, 0), 0.55, 0.1, "#8ad8ff", 1.6, 0.3)
	for k in 3:
		part(Vector3(sin(k * TAU / 3.0) * 1.0, 0.86, cos(k * TAU / 3.0) * 1.0), Vector3(0.2, 0.14, 1.1), "#8a929c", false, 0.0, k * TAU / 3.0)
	light(Vector3(5.4, 1.8, 6.6), Color(0.6, 0.85, 1.0), 0.8, 5.0)
	# Workbench and tools
	table(Vector3(-8.8, 0, 9.6), Vector2(1.0, 3.4), "#6a4a2e", 0.9)
	piece(Vector3(-9.66, 1.9, 9.6), PI * 0.5)
	part(Vector3.ZERO, Vector3(3.4, 1.3, 0.06), "#5a4028")
	for k in 7:
		part(Vector3(-1.4 + k * 0.46, 0.0, 0.06), Vector3(0.05, 0.7 - (k % 3) * 0.14, 0.04), "#a8aeb6")
		part(Vector3(-1.4 + k * 0.46, 0.3 - (k % 3) * 0.05, 0.07), Vector3(0.22 - (k % 2) * 0.1, 0.12, 0.05), ["#a83a2a", "#8a9098", "#6a7078"][k % 3])
	kit("Prop_Barrel1", Vector3(8.6, 0, 11.6))
	kit("Prop_Barrel1", Vector3(8.8, 0, 10.4))
	mannequin("superman", Vector3(-3.6, 0.2, -12.5), 1.0)
	mannequin("supergirl", Vector3(-0.9, 0.2, -12.5), 1.0)
	spawn(Vector3(0, 0.5, 10))
	exit_door(Vector3(0, 0, 13.75), "Kent Farm")


func _jsa_hq() -> void:
	# The Justice Society's old brownstone: wood panels, the round table, and
	# the costumes of the Golden Age on display.
	room(SIZES[id], "#6a4428", "#6a4028", "#3a2a1e", BOARDS, PANELS, "#3a2212")
	for x in [-9.0, 9.0]:
		light(Vector3(x, 4.8, 1), Color(1, 0.86, 0.62), 1.4, 16.0)
	light(Vector3(0, 4.4, -8.0), Color(1, 0.9, 0.72), 1.2, 13.0)
	for x in [-1.6, 0.0, 1.6]:
		pendant(x, -2.0, 3.3, Color(1, 0.86, 0.6), 0.8 if x == 0.0 else 0.0)
	rug(Vector3(0, 0, -2), Vector2(11.0, 9.5), "#5a1e22")
	# The round table, with a chair for every member.
	piece(Vector3(0, 0, -2))
	disc(Vector3(0, 0.78, 0), 2.7, 0.1, "#7a4c28")
	disc(Vector3(0, 0.835, 0), 2.3, 0.02, "#8a5a32")
	disc(Vector3(0, 0.85, 0), 0.9, 0.02, "#d8aa3a")
	disc(Vector3(0, 0.4, 0), 0.5, 0.76, "#4a2c18", 0.0, 0.8)
	city.add_cylinder_collision(_w(Vector3(0, 0.45, -2)), 2.6, 0.9)
	for k in 8:
		var ang := (k + 0.5) * TAU / 8.0
		var p := Vector3(sin(ang) * 3.3, 0, -2 + cos(ang) * 3.3)
		chair(p, ang + PI, "#3e2414", true)
		piece(p, ang + PI)
		part(Vector3(0, 0.51, 0), Vector3(0.44, 0.05, 0.44), "#8a2a2a")
	# The trophy wall: suits of the JSA, each in its own lit alcove.
	var suits := ["stargirl", "starman", "wildcat", "hourman", "dr_midnite", "dr_fate", "green_lantern", "hawkman"]
	for k in suits.size():
		var x := -12.25 + k * 3.5
		mannequin(suits[k], Vector3(x, 0.2, -10.2), 1.0)
		box(Vector3(x, 3.1, -10.9), Vector3(1.4, 0.08, 0.3), "#ffe0a0", false, 2.0)
	for k in 9:
		box(Vector3(-14.0 + k * 3.5, 1.9, -11.2), Vector3(0.3, 3.8, 1.0), "#4a2a16")
	box(Vector3(0, 3.9, -11.2), Vector3(29.0, 0.3, 1.2), "#4a2a16", false)
	# Oil paintings of the founders above
	for k in 5:
		picture(Vector3(-10.0 + k * 5.0, 5.0, -11.65), 0.0, Vector2(1.8, 1.2), [["#5a4a38", "#8a6a4a", "#2a3a6a"], ["#4a4438", "#a88060", "#7a2a2a"], ["#3e4a48", "#9a7858", "#c89a3a"]][k % 3], "#c89a4a")
	# Library, fire and armchairs
	for k in 2:
		bookshelf(Vector3(14.6, 0, -5.6 + k * 2.6), -PI * 0.5, 2.4, 3.2, "#4a2a16")
		bookshelf(Vector3(-14.6, 0, -5.6 + k * 2.6), PI * 0.5, 2.4, 3.2, "#4a2a16")
	fireplace(Vector3(14.5, 0, 1.0), -PI * 0.5)
	sofa(Vector3(11.6, 0, -0.4), PI * 0.35, "#6a2a22", 1.3)
	sofa(Vector3(11.6, 0, 2.6), PI * 0.65, "#6a2a22", 1.3)
	# The Thunderbolt's pen, Fate's helmet and the hourglass, under glass
	for z in [-0.4, 1.8]:
		display_case(Vector3(-13.0, 0, z), PI * 0.5, "#4a2a16")
	piece(Vector3(-13.0, 0.94, -0.4))
	disc(Vector3(0, 0.05, 0), 0.03, 0.4, "#ff6aa0", 1.0, -1.0, true)
	piece(Vector3(-13.0, 0.94, 1.8))
	disc(Vector3(0, 0.18, 0), 0.16, 0.34, "#e0b03a", 0.3, 0.12)
	floor_lamp(Vector3(13.8, 0, 3.6))
	interactable("Call the Justice Society (recruit three members)", Vector3(0, 0.5, 2.5), "jsa_rollcall")
	interactable("Start the Survival Simulator", Vector3(6, 0.5, 6), "training")
	stations()
	spawn(Vector3(0, 0.5, 8))
	exit_door(Vector3(0, 0, 11.75), "JSA Headquarters")


## A row of barred cells down both side walls.
func _cells() -> void:
	var size: Vector3 = SIZES[id]
	var glow := "#9ad0ff" if id == "iron_heights" else "#b8e0b0"
	for p in cell_points(id):
		var side := signf(p.x)
		var front_x: float = p.x - side * 2.0
		bars(Vector3(front_x, 0, p.z - 2.0), Vector3(front_x, 0, p.z + 2.0))
		surface(Vector3(p.x, 1.7, p.z + 2.1), Vector3(4.4, 3.4, 0.2), "#6a6e74", CONCRETE)
		surface(Vector3(p.x, 1.7, p.z - 2.1), Vector3(4.4, 3.4, 0.16), "#6a6e74", CONCRETE)
		surface(Vector3(p.x, 3.45, p.z), Vector3(4.4, 0.16, 4.4), "#4a4d52", CONCRETE)
		# Bunk, basin and a caged lamp
		piece(p + Vector3(side * 1.4, -0.4, -0.9))
		part(Vector3(0, 0.42, 0), Vector3(0.9, 0.08, 2.0), "#5a5f66", true)
		part(Vector3(0, 0.53, 0), Vector3(0.84, 0.14, 1.9), "#9a9c90")
		part(Vector3(0, 0.63, -0.7), Vector3(0.6, 0.1, 0.36), "#c8c8c0")
		piece(p + Vector3(side * 1.6, -0.4, 1.5))
		disc(Vector3(0, 0.24, 0), 0.18, 0.44, "#d0d4d6", 0.0, 0.22)
		part(Vector3(0, 0.7, 0.2), Vector3(0.4, 0.14, 0.3), "#d0d4d6")
		box(Vector3(p.x, 3.3, p.z), Vector3(1.2, 0.08, 0.2), glow, false, 2.2)
		interactable("Cell", Vector3(front_x - side * 1.0, 0.5, p.z), "cell", str(cell_points(id).find(p)))


func _queen_consolidated() -> void:
	# The lobby of Queen Consolidated: marble, glass and the elevator up, with
	# Oliver's old office behind glass.
	room(SIZES[id], "#d4d2ca", "#3a4a40", "#e4e2dc", MARBLE, MARBLE, "#22302a")
	for x in [-9.0, 0.0, 9.0]:
		for z in [-6.0, 5.0]:
			ceiling_light(x, z, Color(1, 0.97, 0.9), 1.1, 15.0)
	for x in [-9.0, 9.0]:
		for z in [-3.0, 3.6]:
			pillar(Vector3(x, 0, z), 0.9, "#d8d4c8")
	rug(Vector3(0, 0, 5.0), Vector2(4.4, 13.0), "#24443a", "#c8a86a")
	counter(Vector3(0, 0, -3.4), Vector2(7.0, 1.0), "#26302c", "#d8d4c8")
	person(Vector3(-1.4, 0, -4.7))
	person(Vector3(1.6, 0, -4.7))
	for x in [-1.4, 1.6]:
		screen(Vector3(x, 1.35, -3.5), Vector2(0.6, 0.4), "#3a8a6a", PI)
	# The company's mark on a green wall behind the desk
	box(Vector3(0, 3.6, -7.0), Vector3(8.0, 7.0, 0.3), "#1c2c26")
	piece(Vector3(0, 4.4, -6.8))
	for k in 20:
		var a := k * TAU / 20.0
		part(Vector3(sin(a) * 1.1, cos(a) * 1.1, 0), Vector3(0.3, 0.3, 0.06), "#6affa0", false, 1.2)
	part(Vector3(0.7, -0.75, 0), Vector3(0.7, 0.24, 0.06), "#6affa0", false, 1.2)
	# Waiting area under the windows
	for side in [-1.0, 1.0]:
		window_wall(Vector3(side * 8.0, 3.2, 12.7), PI, Vector2(9.0, 4.6), "#22302a")
		sofa(Vector3(side * 12.6, 0, 6.4), -side * PI * 0.5, "#2c3a34", 3.0)
		table(Vector3(side * 10.8, 0, 6.4), Vector2(0.8, 1.8), "#d8d4c8", 0.42)
		plant_pot(Vector3(side * 13.6, 0, 11.6), 1.6)
		plant_pot(Vector3(side * 2.9, 0, 11.8), 1.3)
	person(Vector3(-10.0, 0, 8.6), PI * 0.6)
	# The office
	glass_office(Vector3(-10.0, 0, -9.8), Vector2(9.6, 5.8), 4.0, "#22302a")
	workstation(Vector3(-10.0, 0, -10.4), 0.0, "#2a2622", "#3ad080")
	mannequin("green_arrow", Vector3(-13.4, 0.2, -11.6), 1.0)
	bookshelf(Vector3(-7.0, 0, -12.5), 0.0, 2.6, 2.8)
	picture(Vector3(-10.0, 3.0, -12.7), 0.0, Vector2(2.4, 1.3), ["#a8b8c0", "#5a7a6a", "#2a3a34"])
	elevator(Vector3(8.0, 0, -12.65))
	elevator(Vector3(12.0, 0, -12.65))
	interactable("Take the elevator to the roof", Vector3(10, 0.5, -10.5), "elevator", id)
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 12.75), "Queen Consolidated")


func _ccpd() -> void:
	# The Central City Police Department: the bullpen under its great mural,
	# Singh's office, the holding cell and Barry's lab up the stairs.
	room(SIZES[id], "#8a7a62", "#a08a68", "#5a5040", TILES, PLASTER, "#4a3420")
	for x in [-9.0, 0.0, 9.0]:
		for z in [-2.0, 6.0]:
			ceiling_light(x, z, Color(1, 0.94, 0.8), 1.1, 14.0)
	light(Vector3(8, 4.8, -9), Color(0.92, 0.97, 1.0), 1.4, 11.0)
	for x in [-6.4, 6.4]:
		for z in [1.6, 9.0]:
			pillar(Vector3(x, 0, z), 0.7, "#b8a684")
	# Detectives' desks, in pairs
	for k in 6:
		var p := Vector3(-9.6 + (k % 3) * 4.0, 0, -1.6 + (k / 3) * 4.6)
		workstation(p, 0.0 if k < 3 else PI, "#7a5c3c", "#7aa8c8", ["police", "", "civilian", "", "police", ""][k])
	# The front desk
	counter(Vector3(6.6, 0, 6.6), Vector2(5.0, 1.0), "#6a4a2c", "#3a2616", -PI * 0.5)
	person(Vector3(8.2, 0, 6.6), -PI * 0.5, "police")
	bench(Vector3(3.4, 0, 12.2), PI, 2.4)
	# The mural: figures of justice in bronze and gold
	box(Vector3(-6.0, 3.9, -12.7), Vector3(13.0, 3.4, 0.12), "#5a3c22", false)
	for k in 13:
		piece(Vector3(-11.8 + k * 0.97, 3.9, -12.6))
		part(Vector3.ZERO, Vector3(0.93, 3.1, 0.05), ["#b8894a", "#c89a58", "#a87a40"][k % 3])
		if k % 2 == 0:
			part(Vector3(0, -0.3, 0.04), Vector3(0.44, 1.8, 0.06), ["#6a4424", "#7a4e2a", "#8a5a30"][k / 2 % 3])
			disc(Vector3(0, 0.85, 0.05), 0.17, 0.34, "#8a5e36")
			part(Vector3(0.24, 0.3, 0.06), Vector3(0.12, 1.1, 0.05), "#d8b060", false, 0.0)
	# Holding cell for anyone you bring in
	bars(Vector3(-15.6, 0, -7.6), Vector3(-10.6, 0, -7.6))
	bars(Vector3(-10.6, 0, -7.6), Vector3(-10.6, 0, -12.6))
	bench(Vector3(-13.2, 0, -12.1), 0.0, 3.6, "#6a6e74")
	# The captain's office
	glass_office(Vector3(-5.4, 0, -10.0), Vector2(8.4, 5.4), 3.2, "#5a4028")
	glass_side(Vector3(-1.2, 0, -10.0), 5.4, 3.2, "#5a4028")
	workstation(Vector3(-5.6, 0, -10.6), 0.0, "#5a3c22", "#7aa8c8")
	filing_cabinet(Vector3(-9.2, 0, -12.2))
	filing_cabinet(Vector3(-8.6, 0, -12.2))
	# Barry's lab, up the stairs
	surface(Vector3(8.4, 0.9, -9.2), Vector3(14.6, 1.8, 7.2), "#7a6a54", PANELS)
	surface(Vector3(8.4, 1.82, -9.2), Vector3(14.6, 0.06, 7.2), "#8a8478", BOARDS)
	stairs(Vector3(3.0, 0, -1.8), PI, 1.84, 3.8, 2.4, "#5a4630")
	railing(Vector3(4.4, 1.84, -5.7), Vector3(15.4, 1.84, -5.7), "#4a3420")
	window_wall(Vector3(8.6, 4.2, -12.68), 0.0, Vector2(8.0, 2.8), "#3a3228")
	evidence_board(Vector3(15.7, 3.4, -9.4), -PI * 0.5, 4.4)
	table(Vector3(8.6, 1.84, -8.6), Vector2(4.4, 1.2), "#4a4e54", 0.92)
	piece(Vector3(8.6, 2.8, -8.6))
	for k in 8:
		disc(Vector3(-1.8 + k * 0.42, 0.12, 0.2 * (k % 2)), 0.08, 0.24, ["#5ab8d8", "#e8a83a", "#8ad86a", "#d85a5a"][k % 4], 0.4, 0.04)
	part(Vector3(1.8, 0.25, 0), Vector3(0.24, 0.5, 0.34), "#e8eaec")
	workstation(Vector3(12.6, 1.84, -7.6), PI * 0.5, "#5a4630", "#e8c050")
	shelves(Vector3(3.4, 1.84, -12.4), 0.0, 3.0, 2.2, ["#5a9ab0", "#c8a04a", "#8aa870", "#b85a4a"])
	whiteboard(Vector3(14.0, 3.6, -12.66), 0.0, 2.4)
	water_cooler(Vector3(-15.4, 0, 0.6), PI * 0.5)
	for k in 3:
		filing_cabinet(Vector3(-15.4, 0, -3.6 + k * 0.56), PI * 0.5)
	evidence_board(Vector3(-15.7, 2.2, 3.4), PI * 0.5, 3.0)
	stations(false, true)
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 12.75), "CCPD")


func _l_corp() -> void:
	# Lena's tower: pale stone, white orchids and a lab behind glass.
	room(SIZES[id], "#e0e0e0", "#d4d8dc", "#f0f0f2", MARBLE, PLASTER, "#8a94a0")
	for x in [-9.0, 0.0, 9.0]:
		for z in [-7.0, 4.0]:
			ceiling_light(x, z, Color(0.97, 0.98, 1.0), 1.0, 15.0)
	box(Vector3(0, 3.5, -5.4), Vector3(7.6, 7.0, 0.3), "#3a4450")
	for k in 6:
		box(Vector3(-2.2 + k * 0.5, 4.2 - k * 0.12, -5.2), Vector3(0.24, 2.4 - k * 0.24, 0.08), "#e8f0f8", false, 0.9)
	counter(Vector3(0, 0, -2.0), Vector2(6.0, 1.0), "#f2f2f2", "#3a4450")
	person(Vector3(-1.0, 0, -3.4))
	person(Vector3(4.6, 0, 1.6), -PI * 0.7)
	for x in [-2.4, 2.4]:
		piece(Vector3(x, 1.12, -2.0))
		disc(Vector3(0, 0.14, 0), 0.08, 0.28, "#3a4450", 0.0, 0.11)
		for k in 5:
			disc(Vector3(sin(k * 1.3) * 0.12, 0.4 + k * 0.07, cos(k * 1.3) * 0.12), 0.06, 0.05, "#ffffff")
			part(Vector3(sin(k * 1.3) * 0.06, 0.36 + k * 0.05, cos(k * 1.3) * 0.06), Vector3(0.015, 0.3, 0.015), "#4a7a4a")
	# The lab: a kryptonite sample under glass
	glass_office(Vector3(-9.4, 0, -9.0), Vector2(10.6, 7.4), 4.0, "#8a94a0")
	glass_side(Vector3(-4.1, 0, -9.0), 7.4, 4.0, "#8a94a0")
	counter(Vector3(-9.0, 0, -8.4), Vector2(4.6, 1.1), "#e8eaec", "#c0c6cc", 0.0, 0.92)
	piece(Vector3(-9.0, 0.98, -8.4))
	disc(Vector3(0, 0.05, 0), 0.4, 0.1, "#3a4450")
	for k in 5:
		part(Vector3(sin(k * 2.4) * 0.12, 0.26, cos(k * 2.4) * 0.12), Vector3(0.1, 0.32 + (k % 3) * 0.1, 0.1), "#5aff6a", false, 1.8, k * 0.7)
	pane(Vector3(-9.0, 1.36, -8.4), Vector3(0.8, 0.7, 0.8), false)
	light(Vector3(-9.0, 2.0, -8.0), Color(0.5, 1.0, 0.5), 0.9, 5.0)
	screen(Vector3(-9, 2.9, -12.6), Vector2(5, 2), "#3aa05a")
	workstation(Vector3(-12.6, 0, -10.6), PI, "#e8eaec", "#5ac87a")
	shelves(Vector3(-5.6, 0, -12.4), 0.0, 2.0, 2.2, ["#e8eaec", "#9ab8c8", "#6a7a88"], "#a8b0b8")
	person(Vector3(-7.0, 0, -7.2), PI)
	# Waiting area
	for side in [-1.0, 1.0]:
		window_wall(Vector3(side * 8.0, 3.2, 12.7), PI, Vector2(9.0, 4.6), "#8a94a0")
		plant_pot(Vector3(side * 13.6, 0, 11.6), 1.6)
		plant_pot(Vector3(side * 4.6, 0, -4.6), 1.3)
	sofa(Vector3(9.2, 0, 3.0), PI, "#f4f2ee", 3.0)
	sofa(Vector3(9.2, 0, -1.4), 0.0, "#f4f2ee", 3.0)
	table(Vector3(9.2, 0, 0.8), Vector2(2.0, 1.0), "#3a4450", 0.42)
	rug(Vector3(9.2, 0, 0.8), Vector2(5.0, 6.0), "#a8b4c0", "#e8e8e8")
	elevator(Vector3(8.0, 0, -12.65))
	elevator(Vector3(12.0, 0, -12.65))
	interactable("Take the elevator to the roof", Vector3(10, 0.5, -10.5), "elevator", id)
	stations(true, true)
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 12.75), "L-Corp")


func _iron_heights() -> void:
	# Iron Heights: the meta wing, with power-dampening cells down both walls
	# and a guard post watching over them.
	room(SIZES[id], "#6a6e72", "#7a7e84", "#3a3d42", CONCRETE, CONCRETE, "#33363a")
	for z in [-9.0, 0.0, 9.0]:
		for x in [-7.0, 7.0]:
			ceiling_light(x, z, Color(0.88, 0.94, 1.0), 1.2, 15.0)
	_cells()
	for x in [-12.6, 12.6]:
		box(Vector3(x, 0.015, -0.8), Vector3(0.16, 0.03, 26.0), "#e8c02a", false)
	# The guard post
	surface(Vector3(0, 0.2, -10.0), Vector3(11.0, 0.4, 6.0), "#5a5e64", CONCRETE)
	stairs(Vector3(0, 0, -6.0), PI, 0.4, 1.0, 3.0, "#5a5e64")
	counter(Vector3(0, 0.4, -9.2), Vector2(7.0, 0.9), "#3a3e44", "#22252a")
	for x in [-2.2, 0.0, 2.2]:
		screen(Vector3(x, 1.85, -9.4), Vector2(1.0, 0.6), "#4a90c8", PI)
		screen(Vector3(x * 1.4, 3.6, -14.6), Vector2(2.8, 1.6), ["#3a6a8a", "#4a7a9a", "#33608a"][int(x + 2.2) % 3])
	person(Vector3(-1.2, 0.4, -10.6), 0.0, "police")
	person(Vector3(1.4, 0.4, -10.6), 0.0, "police")
	person(Vector3(-4.4, 0, 9.0), 0.8, "police")
	person(Vector3(9.6, 0, -2.0), PI * 0.5, "police")
	for x in [-5.6, 5.6]:
		locker_row(Vector3(x * 1.35, 0, -14.4), 0.0, 6, "#4a5058")
	# Tables in the day room, bolted down
	for z in [-1.6, 3.6]:
		for x in [-4.6, 4.6]:
			table(Vector3(x, 0, z), Vector2(2.4, 1.0), "#8a9098", 0.76)
			for s in [-1.0, 1.0]:
				bench(Vector3(x, 0, z + s * 0.9), 0.0, 2.2, "#8a9098")
	# The gate
	bars(Vector3(-12.0, 0, 11.6), Vector3(-3.0, 0, 11.6), 3.6)
	bars(Vector3(3.0, 0, 11.6), Vector3(12.0, 0, 11.6), 3.6)
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 14.75), "Iron Heights")


func _arkham() -> void:
	# Arkham: green tiles, bad light and iron doors.
	room(SIZES[id], "#6a7466", "#8a967e", "#3e443a", TILES, TILES, "#2e342c")
	for z in [-8.0, 0.0, 8.0]:
		ceiling_light(0, z, Color(0.86, 1.0, 0.84), 1.3 if z != 0.0 else 0.7, 15.0)
	_cells()
	for x in [-5.6, 5.6]:
		for z in [-6.0, 1.0, 8.0]:
			surface(Vector3(x, 3.0, z), Vector3(0.8, 6.0, 0.8), "#5a6454", BRICK)
			_brace(Vector3(x * 0.82, 5.2, z), signf(x) * -0.8, Vector3(2.0, 0.25, 0.3), "#3a4036")
	# Nurses' station
	counter(Vector3(0, 0, -8.6), Vector2(6.0, 1.0), "#4a5446", "#2c322a")
	person(Vector3(-1.0, 0, -10.0))
	person(Vector3(3.6, 0, 3.0), -PI * 0.5, "police")
	shelves(Vector3(-3.4, 0, -13.4), 0.0, 3.0, 2.2, ["#c87a2a", "#e8e4d8", "#5a8a7a", "#a83a34"])
	for k in 4:
		filing_cabinet(Vector3(1.6 + k * 0.56, 0, -13.3), 0.0, "#5a6458")
	# A gurney with straps, a wheelchair, and what somebody scratched on the wall
	hospital_bed(Vector3(-2.4, 0, 3.4), 0.3)
	piece(Vector3(-2.4, 0, 3.4), 0.3)
	for z in [-0.2, 0.6]:
		part(Vector3(0, 0.82, z), Vector3(1.0, 0.04, 0.12), "#5a3a22")
	piece(Vector3(2.4, 0, 6.6), -0.8)
	part(Vector3(0, 0.5, 0), Vector3(0.5, 0.06, 0.5), "#2a2c2a")
	part(Vector3(0, 0.85, -0.25), Vector3(0.5, 0.6, 0.05), "#2a2c2a")
	for x in [-0.32, 0.32]:
		disc(Vector3(x, 0.32, -0.08), 0.32, 0.04, "#6a7068", 0.0, -1.0, true)
	for k in 9:
		box(Vector3(-0.8 + k * 0.2, 3.3 + sin(k * 2.0) * 0.1, -13.7), Vector3(0.03, 0.5, 0.02), "#2e342c", false)
	spawn(Vector3(0, 0.5, 10))
	exit_door(Vector3(0, 0, 13.75), "Arkham Asylum")


func _garfield() -> void:
	# Garfield High: lockers, the trophy case, Principal Pierce's office and a
	# classroom with the lesson still on the board.
	room(SIZES[id], "#b8a888", "#d0c09a", "#e4dccb", TILES, PLASTER, "#2a4a7a")
	for x in [-10.0, 0.0, 10.0]:
		for z in [-5.0, 5.0]:
			ceiling_light(x, z, Color(1, 0.96, 0.86), 1.0, 13.0)
	box(Vector3(0, 0.02, 2.0), Vector3(3.4, 0.03, 19.0), "#2a5a9a", false)
	for x in [-1.85, 1.85]:
		box(Vector3(x, 0.02, 2.0), Vector3(0.14, 0.035, 19.0), "#e8b83a", false)
	locker_row(Vector3(-15.5, 0, -1.2), PI * 0.5, 12, "#2a5a9a")
	locker_row(Vector3(-7.6, 0, 11.5), PI, 14, "#2a5a9a")
	trophy_case(Vector3(0, 0, -11.5), 0.0, 4.4)
	picture(Vector3(0, 3.4, -11.7), 0.0, Vector2(3.4, 1.4), ["#2a5a9a", "#e8b83a", "#1a2a4a"], "#e8e0d0")
	# The principal's office
	glass_office(Vector3(10.0, 0, -8.6), Vector2(11.4, 6.4), 3.4, "#6a4a2e")
	glass_side(Vector3(4.3, 0, -8.6), 6.4, 3.4, "#6a4a2e")
	workstation(Vector3(9.0, 0, -9.0), 0.0, "#6a4424", "#e8b86a")
	person(Vector3(7.0, 0, -9.6), 0.0)
	bookshelf(Vector3(6.4, 0, -11.4), 0.0, 2.6, 2.4)
	picture(Vector3(10.4, 2.5, -11.7), 0.0, Vector2(1.2, 0.9), ["#c8b890", "#7a5a3a", "#3a3a4a"])
	for x in [8.2, 9.8]:
		chair(Vector3(x, 0, -7.2), PI, "#2a4a7a", true)
	mannequin("black_lightning", Vector3(13, 0.2, -10.5), 1.0)
	# Classroom corner
	whiteboard(Vector3(-9.0, 1.9, -11.68), 0.0, 5.0)
	for k in 6:
		var p := Vector3(-12.2 + (k % 3) * 2.9, 0, -8.2 + (k / 3) * 2.4)
		table(p, Vector2(1.2, 0.6), "#c8a06a", 0.74)
		chair(p + Vector3(0, 0, 0.7), PI, "#2a5a9a", true)
		part(Vector3(-0.1, 0.8, 0.72), Vector3(0.3, 0.03, 0.22), ["#c83a2a", "#3a7a4a", "#e8e0d0"][k % 3])
	person(Vector3(-6.0, 0, -10.6))
	person(Vector3(-4.0, 0, 6.0), 1.2)
	person(Vector3(-5.2, 0, 6.6), 2.2)
	bench(Vector3(7.0, 0, 11.2), PI, 3.0, "#2a5a9a")
	stations(true, true)
	spawn(Vector3(0, 0.5, 8))
	exit_door(Vector3(0, 0, 11.75), "Garfield High")


func _scpd() -> void:
	# Star City's precinct: Lance's station, blue-grey and overworked.
	room(SIZES[id], "#6e7478", "#74828a", "#4a5054", TILES, PLASTER, "#2c3a44")
	for x in [-9.0, 0.0, 9.0]:
		for z in [-5.0, 5.0]:
			ceiling_light(x, z, Color(0.94, 0.97, 1.0), 1.1, 13.0)
	counter(Vector3(5.6, 0, 6.0), Vector2(5.4, 1.0), "#3a4a56", "#20282e", -PI * 0.5)
	person(Vector3(7.2, 0, 6.0), -PI * 0.5, "police")
	for k in 6:
		workstation(Vector3(-9.0 + (k % 3) * 4.2, 0, -2.6 + (k / 3) * 4.8), 0.0 if k < 3 else PI, "#5a6268", "#6aa0c0", ["", "police", "", "civilian", "", "police"][k])
	glass_office(Vector3(-1.4, 0, -9.0), Vector2(8.0, 5.6), 3.2, "#2c3a44")
	glass_side(Vector3(2.6, 0, -9.0), 5.6, 3.2, "#2c3a44")
	glass_side(Vector3(-5.4, 0, -9.0), 5.6, 3.2, "#2c3a44")
	workstation(Vector3(-1.6, 0, -9.6), 0.0, "#4a3a2c", "#6aa0c0")
	bookshelf(Vector3(1.0, 0, -11.5), 0.0, 2.0, 2.4)
	picture(Vector3(-2.6, 2.5, -11.7), 0.0, Vector2(1.6, 1.0), ["#8a9aa8", "#5a6a78", "#2c3a44"])
	bars(Vector3(5.6, 0, -6.6), Vector3(14.6, 0, -6.6))
	bars(Vector3(5.6, 0, -6.6), Vector3(5.6, 0, -11.6))
	bench(Vector3(10.4, 0, -11.2), 0.0, 5.0, "#7a8288")
	evidence_board(Vector3(-14.7, 2.1, -3.0), PI * 0.5, 4.0)
	evidence_board(Vector3(-10.4, 2.1, -11.7), 0.0, 4.4)
	table(Vector3(-10.4, 0, -9.4), Vector2(3.2, 1.2), "#5a6268")
	for k in 4:
		filing_cabinet(Vector3(-14.5, 0, 2.0 + k * 0.56), PI * 0.5, "#5a666e")
	water_cooler(Vector3(-14.5, 0, 5.2), PI * 0.5)
	for x in [-9.0, 9.5]:
		window_wall(Vector3(x, 2.6, 11.7), PI, Vector2(6.0, 2.4), "#2c3a44")
	bench(Vector3(-8.0, 0, 10.8), PI, 3.4, "#4a5a66")
	bench(Vector3(-4.0, 0, 10.8), PI, 3.4, "#4a5a66")
	stations(false, true)
	spawn(Vector3(0, 0.5, 8))
	exit_door(Vector3(0, 0, 11.75), "SCPD")


func _gcpd() -> void:
	# Gotham's police headquarters: old brick, green lamps, dark wood and the
	# stair to the roof where the Signal stands.
	room(SIZES[id], "#5a4632", "#6a4438", "#2e2a26", BOARDS, BRICK, "#241a14")
	for x in [-9.0, 0.0, 9.0]:
		for z in [-5.0, 5.0]:
			light(Vector3(x, 4.6, z), Color(1, 0.86, 0.62), 1.2, 12.0)
			pendant(x, z, 3.9)
	for x in [-6.6, 6.6]:
		for z in [-4.6, 4.4]:
			surface(Vector3(x, 3.0, z), Vector3(0.7, 6.0, 0.7), "#4a3a30", PANELS)
			_brace(Vector3(x + 0.9, 5.3, z), 0.8, Vector3(2.0, 0.2, 0.25), "#241a14")
			_brace(Vector3(x - 0.9, 5.3, z), -0.8, Vector3(2.0, 0.2, 0.25), "#241a14")
	# The sergeant's high desk
	surface(Vector3(0, 0.15, -4.6), Vector3(8.0, 0.3, 3.4), "#3a281a", BOARDS)
	counter(Vector3(0, 0.3, -3.4), Vector2(7.0, 0.8), "#4a2e1c", "#241a14", 0.0, 1.2)
	person(Vector3(-1.0, 0.3, -4.5), 0.0, "police")
	for x in [-2.8, 2.8]:
		piece(Vector3(x, 1.56, -3.4))
		disc(Vector3(0, 0.04, 0), 0.12, 0.05, "#c89a4a")
		disc(Vector3(0, 0.2, 0), 0.02, 0.36, "#c89a4a")
		disc(Vector3(0, 0.42, 0), 0.2, 0.14, "#2fa060", 1.0, 0.08)
	for k in 4:
		var side := -1.0 if k < 2 else 1.0
		workstation(Vector3(side * 10.4, 0, -1.8 + (k % 2) * 4.0), 0.0, "#4a2e1c", "#a8884a", ["police", "", "", "civilian"][k])
	bars(Vector3(-14.6, 0, -6.4), Vector3(-6.0, 0, -6.4), 3.6, "#3a3d42")
	bars(Vector3(-6.0, 0, -6.4), Vector3(-6.0, 0, -11.6), 3.6, "#3a3d42")
	bench(Vector3(-10.4, 0, -11.2), 0.0, 5.0)
	# The commissioner's door, files, and the case nobody can close
	evidence_board(Vector3(3.6, 2.4, -11.7), 0.0, 5.0)
	for k in 5:
		filing_cabinet(Vector3(7.6 + k * 0.56, 0, -11.3), 0.0, "#4a4238")
	bookshelf(Vector3(12.6, 0, -11.5), 0.0, 2.6, 3.0)
	fireplace(Vector3(14.4, 0, -6.4), -PI * 0.5)
	for x in [-9.0, 9.0]:
		window_wall(Vector3(x, 3.4, 11.7), PI, Vector2(4.0, 3.4), "#1e1a18", 0.6)
	bench(Vector3(-5.0, 0, 10.8), PI, 3.0, "#4a2e1c")
	bench(Vector3(5.0, 0, 10.8), PI, 3.0, "#4a2e1c")
	stations(false, true)
	spawn(Vector3(0, 0.5, 8))
	exit_door(Vector3(0, 0, 11.75), "GCPD")


func _daily_planet() -> void:
	# The bullpen of the Daily Planet: deco stone, a globe in the middle,
	# clocks for the world's cities and presses' worth of paper.
	room(SIZES[id], "#c8bca0", "#d0c0a0", "#e0d8c4", MARBLE, PLASTER, "#7a5a2e")
	for x in [-10.0, 0.0, 10.0]:
		for z in [-6.0, 5.0]:
			ceiling_light(x, z, Color(1, 0.95, 0.82), 1.0, 14.0)
	for x in [-5.6, 5.6]:
		for z in [-4.4, 7.4]:
			pillar(Vector3(x, 0, z), 0.8, "#c8b48a")
	# The globe
	piece(Vector3(0, 0, 1.4))
	disc(Vector3(0, 0.2, 0), 1.5, 0.4, "#7a5a2e")
	disc(Vector3(0, 0.6, 0), 0.24, 0.5, "#c8983a")
	city.add_cylinder_collision(_w(Vector3(0, 1.4, 1.4)), 1.3, 2.8)
	for k in 9:
		var y := (k - 4) * 0.25
		var r := sqrt(1.3225 - y * y)
		var r2 := sqrt(maxf(1.3225 - (y + 0.25) * (y + 0.25), 0.01))
		if k < 8:
			disc(Vector3(0, 2.0 + y + 0.125, 0), maxf(r, 0.1), 0.25, "#d8a83e" if k % 2 else "#c8983a", 0.15, r2)
	for k in 24:
		var a := k * TAU / 24.0
		part(Vector3(sin(a) * 1.55, 2.0 + sin(a) * 0.4, cos(a) * 1.55), Vector3(0.42, 0.14, 0.05), "#f0d070", false, 0.6, a)
	# Reporters
	for k in 8:
		var p := Vector3([-13.0, -8.8, 8.8, 13.0][k % 4], 0, -2.0 + (k / 4) * 4.6)
		workstation(p, 0.0, "#6a4a2c", "#a8c0d0", "civilian" if k in [1, 2, 4, 7] else "")
		piece(p + Vector3(-0.6, 0.78, 0.25))
		part(Vector3(0, 0.12, 0), Vector3(0.36, 0.24, 0.28), "#d8d2c0")
	# Perry's office
	glass_office(Vector3(0, 0, -9.6), Vector2(9.0, 6.0), 3.6, "#7a5a2e")
	glass_side(Vector3(-4.5, 0, -9.6), 6.0, 3.6, "#7a5a2e")
	glass_side(Vector3(4.5, 0, -9.6), 6.0, 3.6, "#7a5a2e")
	workstation(Vector3(0, 0, -10.2), 0.0, "#5a3a20", "#a8c0d0")
	for k in 3:
		picture(Vector3(-2.6 + k * 2.6, 2.6, -12.7), 0.0, Vector2(1.5, 1.9), ["#e8e2d0", "#8a8478", "#4a4640"], "#5a3a20")
	# World clocks
	for k in 4:
		piece(Vector3([-13.0, -8.6, 8.6, 13.0][k], 4.2, -12.68))
		for n in 12:
			var a := n * TAU / 12.0
			part(Vector3(sin(a) * 0.62, cos(a) * 0.62, 0.05), Vector3(0.07, 0.07, 0.03), "#3a2c1a")
		part(Vector3.ZERO, Vector3(1.1, 1.1, 0.05), "#f4eeda")
		part(Vector3(0, 0, 0.0), Vector3(1.5, 0.75, 0.045), "#f4eeda")
		part(Vector3(0, 0, 0.0), Vector3(0.75, 1.5, 0.045), "#f4eeda")
		part(Vector3(0.12 * (k - 1.5), 0.2, 0.06), Vector3(0.05, 0.46, 0.02), "#1e1a16")
		part(Vector3(0.18, 0.06 * (k - 1), 0.06), Vector3(0.36, 0.05, 0.02), "#1e1a16")
	# Front pages, bundles for the vans, the archive
	for side in [-1.0, 1.0]:
		for k in 4:
			picture(Vector3(side * 15.7, 2.6, -8.6 + k * 2.6), -side * PI * 0.5, Vector2(1.3, 1.8), ["#e8e2d0", ["#7a7a80", "#a88a6a", "#6a7a8a"][k % 3], "#4a4640"], "#2a241c")
		window_wall(Vector3(side * 8.6, 3.0, 12.7), PI, Vector2(9.0, 3.8), "#7a5a2e")
		for k in 6:
			box(Vector3(side * (12.0 + (k % 3) * 0.8), 0.2 + (k / 3) * 0.36, 11.4), Vector3(0.7, 0.34, 0.9), "#d8d2c0" if k % 2 else "#cac2ae", true, 0.0, (k % 3) * 0.08)
	for k in 4:
		filing_cabinet(Vector3(-15.2, 0, 5.2 + k * 0.56), PI * 0.5, "#6a5a40")
	water_cooler(Vector3(15.3, 0, 6.0), -PI * 0.5)
	spawn(Vector3(0, 0.5, 8))
	exit_door(Vector3(0, 0, 12.75), "The Daily Planet")


func _flash_museum() -> void:
	# A city's thank-you: his suit, his treadmill and his Rogues' weapons.
	room(SIZES[id], "#d8d0c0", "#8a2a26", "#e8e2d4", MARBLE, PLASTER, "#d8a83a")
	for x in [-11.0, 0.0, 11.0]:
		for z in [-7.0, 6.0]:
			ceiling_light(x, z, Color(1, 0.95, 0.84), 1.1, 16.0)
	rug(Vector3(0, 0, 4.0), Vector2(4.0, 18.0), "#a82620", "#e8b83a")
	for side in [-1.0, 1.0]:
		for z in [-6.0, 1.0, 8.0]:
			pillar(Vector3(side * 6.4, 0, z), 0.9, "#e4dcc8")
	# The centrepiece: him, mid-stride, trailing lightning
	surface(Vector3(0, 0.3, -7.0), Vector3(8.0, 0.6, 5.0), "#c8bca0", MARBLE)
	mannequin("flash", Vector3(0, 0.6, -7.2), 1.0)
	for k in 7:
		var x := -3.4 + k * 1.13
		_brace(Vector3(x, 4.6 + (k % 2) * 0.5, -13.6), 0.7 if k % 2 else -0.7, Vector3(1.6, 0.16, 0.08), "#ffd23a")
	box(Vector3(0, 4.8, -13.72), Vector3(10.0, 3.4, 0.06), "#6a1a18", false)
	light(Vector3(0, 4.0, -5.6), Color(1, 0.85, 0.5), 1.4, 8.0)
	mannequin("kid_flash", Vector3(-9.6, 0.2, -11.8), 1.0)
	mannequin("jay_garrick", Vector3(9.6, 0.2, -11.8), 1.0)
	mannequin("reverse_flash", Vector3(13.6, 0.2, -11.8), 1.0)
	mannequin("xs", Vector3(-13.6, 0.2, -11.8), 1.0)
	# The Rogues' gallery, under glass
	var spots := [Vector3(10.6, 0, -4.0), Vector3(10.6, 0, 0.4), Vector3(10.6, 0, 4.8)]
	for k in 3:
		display_case(spots[k], -PI * 0.5, "#4a2220")
	kit("Gun_Rifle", spots[0] + Vector3.UP * 0.98, 0.4, Vector3.ONE * 0.8, false)
	box(spots[0] + Vector3(0, 0.96, 0), Vector3(0.5, 0.03, 0.9), "#8ad8ff", false, 1.2)
	kit("Gun_Pistol", spots[1] + Vector3.UP * 0.98, 0.4, Vector3.ONE, false)
	box(spots[1] + Vector3(0, 0.96, 0), Vector3(0.5, 0.03, 0.9), "#ff8a3a", false, 1.2)
	piece(spots[2] + Vector3.UP * 0.95)
	disc(Vector3(0, 0.03, 0), 0.24, 0.05, "#c8d0d8")
	disc(Vector3(0, 0.2, 0), 0.03, 0.34, "#e8d8a0", 0.8)
	# The cosmic treadmill
	piece(Vector3(-11.0, 0, -2.0))
	part(Vector3(0, 0.25, 0), Vector3(2.6, 0.5, 5.4), "#3a3d44", true)
	part(Vector3(0, 0.52, 0), Vector3(1.9, 0.05, 5.0), "#17181c")
	for x in [-1.15, 1.15]:
		part(Vector3(x, 1.1, -2.0), Vector3(0.12, 1.3, 0.12), "#c8ccd2")
		part(Vector3(x, 0.56, 0), Vector3(0.14, 0.06, 5.2), "#ffd23a", false, 1.2)
	part(Vector3(0, 1.75, -2.0), Vector3(2.5, 0.5, 0.16), "#22252a")
	part(Vector3(0, 1.75, -1.9), Vector3(2.2, 0.36, 0.02), "#ff7a3a", false, 1.2)
	# His story, wall by wall, and the gift shop
	for side in [-1.0, 1.0]:
		for k in 5:
			picture(Vector3(side * 17.7, 3.0, -8.6 + k * 3.6), -side * PI * 0.5, Vector2(2.4, 1.6),
				[["#e8c878", "#c83a2a", "#5a1a1a"], ["#4a6a9a", "#e8b83a", "#8a2a26"], ["#2a2a3a", "#8ad0ff", "#c83a2a"]][(k + int(side)) % 3], "#d8a83a")
	counter(Vector3(-11.4, 0, 8.4), Vector2(4.4, 1.0), "#a82620", "#e8b83a", PI * 0.5)
	shelves(Vector3(-17.3, 0, 8.4), PI * 0.5, 4.0, 2.2, ["#c8281e", "#e8b83a", "#f0e8d8"], "#6a4a2c")
	person(Vector3(-13.2, 0, 8.4), PI * 0.5)
	person(Vector3(3.2, 0, -2.6), PI * 0.9)
	person(Vector3(8.4, 0, 0.6), PI * 0.5)
	person(Vector3(-8.0, 0, -2.6), -PI * 0.5)
	bench(Vector3(3.6, 0, 1.4), PI, 2.4)
	bench(Vector3(-3.6, 0, 1.4), PI, 2.4)
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 13.75), "The Flash Museum")


func _pit_stop() -> void:
	# Pat Dugan's garage. The engine at the back is not from any car.
	room(SIZES[id], "#7a7a78", "#b8b0a0", "#4a4a48", CONCRETE, BRICK, "#8a2a20")
	for x in [-9.0, 0.0, 9.0]:
		ceiling_light(x, 0.0, Color(1, 0.96, 0.88), 1.4, 13.0)
	# A car up on the lift, another waiting
	for x in [-10.6, -7.4]:
		box(Vector3(x, 1.4, -1.0), Vector3(0.3, 2.8, 0.4), "#c8a02a")
		box(Vector3(x * 0.96 - 0.36, 1.42, -1.0), Vector3(1.0, 0.12, 2.4), "#c8a02a", false)
	car(Vector3(-9.0, 0, -1.0), 0.0, "#2a5a8a", 1.3)
	car(Vector3(6.6, 0, 2.6), 0.15, "#b8862a")
	# Tyres, drums and the bench
	for k in 9:
		piece(Vector3(-13.0 + (k % 3) * 0.85, 0.16 + (k / 3) * 0.28, 5.6))
		disc(Vector3.ZERO, 0.4, 0.26, "#1a1b1e")
		disc(Vector3(0, 0.02, 0), 0.22, 0.26, "#3a3c40")
	kit("Prop_Barrel1", Vector3(-3.4, 0, -6.0))
	kit("Prop_Barrel1", Vector3(-2.5, 0, -6.2))
	counter(Vector3(2.4, 0, -6.2), Vector2(6.0, 0.9), "#8a2a20", "#5a5e64", 0.0, 0.92)
	piece(Vector3(2.4, 2.3, -6.7))
	part(Vector3.ZERO, Vector3(6.0, 1.7, 0.06), "#d8d2c4")
	for k in 13:
		part(Vector3(-2.7 + k * 0.45, 0.1 - (k % 4) * 0.06, 0.06), Vector3(0.05, 0.6 + (k % 4) * 0.12, 0.03), "#7a828c")
		part(Vector3(-2.7 + k * 0.45, 0.42 + (k % 3) * 0.06, 0.07), Vector3(0.18 - (k % 3) * 0.05, 0.12, 0.04), ["#8a929c", "#c83a2a", "#8a929c"][k % 3])
	piece(Vector3(1.0, 0.98, -6.2))
	part(Vector3(0, 0.12, 0), Vector3(0.6, 0.24, 0.3), "#c83a2a")
	disc(Vector3(1.6, 0.14, 0), 0.12, 0.28, "#3a6a9a")
	# S.T.R.I.P.E., sitting out of sight behind the shelving
	if not Game.get_character("stripe").is_empty():
		mannequin("stripe", Vector3(10.6, 0.2, -5.4), 1.0)
	shelves(Vector3(7.6, 0, -6.5), 0.0, 2.6, 2.2, ["#c83a2a", "#3a6a9a", "#e8c83a", "#5a5e64"])
	# The front office
	counter(Vector3(2.8, 0, 4.4), Vector2(2.8, 0.8), "#6a4a2c", "#3a2a1c", -PI * 0.5)
	person(Vector3(-1.4, 0, -4.4), PI)
	person(Vector3(9.4, 0, 3.2), -PI * 0.5)
	for x in [-6.0, 8.6]:
		window_wall(Vector3(x, 2.4, 6.7), PI, Vector2(6.0, 2.0), "#8a2a20")
	picture(Vector3(-13.7, 2.4, -2.0), PI * 0.5, Vector2(1.8, 1.2), ["#c83a2a", "#e8e0d0", "#2a4a7a"])
	piece(Vector3(13.2, 0, 0.4), -PI * 0.5)       # the soda machine
	part(Vector3(0, 0.95, 0), Vector3(1.0, 1.9, 0.8), "#b82a20", true)
	part(Vector3(-0.1, 1.2, 0.41), Vector3(0.6, 1.0, 0.02), "#f0e8d8", false, 0.9)
	interactable("Armory: change your loadout", Vector3(2.4, 0.5, -4.8), "armory")
	spawn(Vector3(0, 0.5, 4))
	exit_door(Vector3(0, 0, 6.75), "The Pit Stop")


func _whitmore_house() -> void:
	# Courtney's home: the sofa, the kitchen, and the trunk in the corner that
	# started it all.
	room(SIZES[id], "#8a6240", "#c8d0c0", "#eae6da", BOARDS, PLASTER, "#f4f0e6")
	for x in [-5.0, 5.0]:
		light(Vector3(x, 3.5, 0.5), Color(1, 0.92, 0.78), 1.4, 11.0)
	# Living room
	rug(Vector3(-5.6, 0, 0.6), Vector2(5.0, 4.2), "#4a5a7a", "#e0d4b8")
	sofa(Vector3(-5.6, 0, 3.0), PI, "#7a8a6a", 2.8)
	sofa(Vector3(-2.6, 0, 0.8), -PI * 0.5, "#b8885a", 1.2)
	table(Vector3(-5.6, 0, 0.9), Vector2(1.6, 0.8), "#6a4628", 0.42)
	cup(Vector3(-5.3, 0.45, 0.8), "#c83a4a")
	fireplace(Vector3(-5.6, 0, -6.4))
	for k in 5:
		picture(Vector3(-6.6 + k * 0.5, 2.3, -6.1), 0.0, Vector2(0.24, 0.3), ["#e8dcc0", "#a87a5a", "#3a5a9a"], "#c8a45a")
	picture(Vector3(-5.6, 3.2, -6.66), 0.0, Vector2(1.6, 0.9), ["#a8c8d8", "#c8b070", "#6a8a4a"])
	bookshelf(Vector3(-9.4, 0, -2.4), PI * 0.5, 2.4, 2.2)
	piece(Vector3(-8.6, 0, -5.8), 0.5)        # the television
	part(Vector3(0, 0.3, 0), Vector3(1.6, 0.6, 0.5), "#5a3a22", true)
	part(Vector3(0, 1.1, 0), Vector3(1.6, 0.95, 0.06), "#16181c")
	part(Vector3(0, 1.1, 0.04), Vector3(1.5, 0.85, 0.01), "#5a88a8", false, 0.8)
	floor_lamp(Vector3(-9.2, 0, 3.8))
	# Kitchen
	counter(Vector3(6.0, 0, -6.2), Vector2(7.0, 0.8), "#e8e4d8", "#8a7a64", 0.0, 0.92)
	for k in 5:
		box(Vector3(3.2 + k * 1.4, 2.6, -6.5), Vector3(1.34, 0.9, 0.5), "#e8e4d8", false)
		box(Vector3(3.6 + k * 1.4, 2.4, -6.23), Vector3(0.04, 0.2, 0.03), "#8a7a64", false)
	box(Vector3(5.2, 0.99, -6.2), Vector3(0.9, 0.04, 0.5), "#b8bec4", false)
	box(Vector3(7.6, 1.0, -6.2), Vector3(0.8, 0.03, 0.6), "#26282c", false)
	piece(Vector3(9.3, 0, -3.8), -PI * 0.5)     # the fridge
	part(Vector3(0, 1.0, 0), Vector3(1.0, 2.0, 0.8), "#dfe3e6", true)
	part(Vector3(0, 1.32, 0.41), Vector3(0.98, 0.02, 0.01), "#8a9096")
	for k in 4:
		part(Vector3(-0.3 + (k % 2) * 0.4, 1.5 + (k / 2) * 0.24, 0.41), Vector3(0.2, 0.16, 0.01), ["#e8c83a", "#c83a4a", "#3a7ac8", "#f0ece0"][k])
	table(Vector3(5.6, 0, -1.4), Vector2(2.6, 1.3), "#8a5a34")
	for x in [4.8, 6.4]:
		chair(Vector3(x, 0, -2.5), 0.0, "#6a4628", true)
		chair(Vector3(x, 0, -0.3), PI, "#6a4628", true)
	pendant(5.6, -1.4, 2.4, Color(1, 0.85, 0.6))
	piece(Vector3(5.6, 0.8, -1.4))
	disc(Vector3(0, 0.08, 0), 0.24, 0.12, "#4a7aa8", 0.0, 0.32)
	for k in 4:
		disc(Vector3(sin(k * 1.6) * 0.12, 0.18, cos(k * 1.6) * 0.12), 0.08, 0.13, ["#c83a2a", "#e8b83a", "#6aa04a", "#d86a2a"][k])
	person(Vector3(3.2, 0, -4.8), PI)
	person(Vector3(-3.4, 0, -3.0), 0.5)
	# Stairs up, and Pat's trunk beside them
	piece(Vector3(9.0, 0, 5.6), PI)
	for k in 8:
		part(Vector3(0, 0.25 * (k + 1) * 0.5, k * 0.42), Vector3(1.4, 0.25 * (k + 1), 0.42), "#e8e2d4" if k % 2 else "#dcd4c4", true)
	piece(Vector3(6.6, 0, 5.2), PI)
	part(Vector3(0, 0.3, 0), Vector3(1.4, 0.6, 0.8), "#5a3a22", true)
	part(Vector3(0, 0.62, 0), Vector3(1.3, 0.04, 0.7), "#ffe08a", false, 1.6)
	for x in [-0.6, 0.0, 0.6]:
		part(Vector3(x, 0.3, 0.41), Vector3(0.08, 0.62, 0.03), "#c89a4a")
	light(Vector3(6.6, 1.4, 4.6), Color(1, 0.86, 0.5), 0.8, 4.0)
	interactable("Suit up as Stargirl (Pat's old trunk)", Vector3(6.6, 0.5, 3.8), "suit", "stargirl")
	for x in [-5.6, 4.6]:
		window_wall(Vector3(x, 2.2, 6.7), PI, Vector2(2.8, 1.7), "#f4f0e6")
	plant_pot(Vector3(-9.2, 0, 5.9), 1.1, "#a86a4a")
	spawn(Vector3(0, 0.5, 4))
	exit_door(Vector3(0, 0, 6.75), "Courtney's House")


func _clinic() -> void:
	# Freeland's free clinic: a waiting room, and beds that are never empty.
	room(SIZES[id], "#c8d0ce", "#d4dcd6", "#eef0ec", TILES, PLASTER, "#3a8a84")
	for x in [-8.0, 0.0, 8.0]:
		for z in [-6.0, 4.0]:
			ceiling_light(x, z, Color(0.96, 1.0, 0.98), 1.0, 12.0)
	counter(Vector3(0, 0, -1.6), Vector2(6.0, 1.0), "#e8ecea", "#3a8a84")
	screen(Vector3(-1.6, 1.35, -1.6), Vector2(0.6, 0.4), "#5ab8a8", PI)
	person(Vector3(-1.4, 0, -2.9))
	person(Vector3(1.6, 0, -2.9))
	box(Vector3(0, 3.0, -4.2), Vector3(6.4, 0.9, 0.1), "#3a8a84", false)
	box(Vector3(0, 3.0, -4.12), Vector3(0.7, 0.2, 0.06), "#ffffff", false, 0.9)
	box(Vector3(0, 3.0, -4.12), Vector3(0.2, 0.7, 0.06), "#ffffff", false, 0.9)
	for x in [-3.1, 3.1]:
		box(Vector3(x, 2.5, -4.2), Vector3(0.14, 5.0, 0.14), "#3a8a84")
	# Beds along the back, curtained
	for k in 5:
		var x := -11.0 + k * 5.5
		hospital_bed(Vector3(x, 0, -9.2))
		box(Vector3(x, 1.9, -10.68), Vector3(3.0, 0.5, 0.06), "#a8c8c4", false)
		if k < 4:
			for n in 7:
				box(Vector3(x + 2.75 + (n % 2) * 0.08, 1.5, -10.2 + n * 0.5), Vector3(0.05, 2.4, 0.5), "#7ab8b0" if n % 2 else "#8ac4bc", false)
			box(Vector3(x + 2.78, 2.75, -8.7), Vector3(0.05, 0.05, 3.8), "#a8b0b0", false)
		interactable("Lie down and get patched up", Vector3(x, 0.5, -7.2), "medbay")
	person(Vector3(-9.4, 0, -7.6), -2.4)
	# Waiting room
	for side in [-1.0, 1.0]:
		for k in 5:
			chair(Vector3(side * 13.2, 0, 0.2 + k * 1.1), -side * PI * 0.5, "#3a8a84", true)
		window_wall(Vector3(side * 8.0, 2.6, 10.7), PI, Vector2(7.0, 2.4), "#3a8a84")
		plant_pot(Vector3(side * 13.2, 0, 9.8), 1.3)
	person(Vector3(11.6, 0, 3.0), -PI * 0.5)
	person(Vector3(-11.4, 0, 1.4), PI * 0.6)
	table(Vector3(-9.6, 0, 3.4), Vector2(1.2, 0.8), "#d8c8a8", 0.42)
	for k in 3:
		picture(Vector3(13.7, 2.4, -5.6 + k * 1.8), -PI * 0.5, Vector2(0.9, 1.2), ["#f0ece0", ["#5ab8a8", "#e88a5a", "#6a8ac8"][k], "#e8e0d0"], "#ffffff")
	shelves(Vector3(-13.5, 0, -5.0), PI * 0.5, 3.0, 2.2, ["#ffffff", "#8ac4bc", "#e8a84a"], "#c8d0d0")
	water_cooler(Vector3(5.2, 0, -3.9))
	spawn(Vector3(0, 0.5, 7))
	exit_door(Vector3(0, 0, 10.75), "Freeland Clinic")


func _blue_valley_high() -> void:
	# Blue Valley High: the hall, the cafeteria where nobody sits with the new
	# girl, a classroom and a corner of the gym.
	room(SIZES[id], "#d0c8b4", "#c8d4dc", "#ece8dc", TILES, PLASTER, "#a82a34")
	for x in [-11.0, 0.0, 11.0]:
		for z in [-8.0, 6.0]:
			ceiling_light(x, z, Color(1, 0.98, 0.92), 1.0, 15.0)
	for x in [-1.7, 1.7]:
		box(Vector3(x, 0.02, 3.0), Vector3(0.16, 0.03, 20.0), "#a82a34", false)
	locker_row(Vector3(-9.0, 0, 13.5), PI, 20, "#a83a42")
	locker_row(Vector3(9.0, 0, 13.5), PI, 20, "#a83a42")
	trophy_case(Vector3(0, 0, -13.4), 0.0, 4.6)
	piece(Vector3(0, 4.3, -13.7))
	part(Vector3.ZERO, Vector3(5.0, 1.6, 0.05), "#a82a34")
	for k in 5:
		part(Vector3(sin(k * TAU / 5.0) * 0.4, cos(k * TAU / 5.0) * 0.4, 0.04), Vector3(0.24, 0.24, 0.03), "#ffffff")
	# Cafeteria
	for k in 6:
		var p := Vector3(6.6 + (k % 2) * 5.4, 0, -1.6 + (k / 2) * 3.8)
		table(p, Vector2(3.6, 0.9), "#e0d8c4", 0.74)
		for s in [-1.0, 1.0]:
			bench(p + Vector3(0, 0, s * 0.85), 0.0, 3.4, "#4a7a9a")
		piece(p + Vector3(-0.8 + (k % 3) * 0.7, 0.78, 0.1), 0.1 * k)
		part(Vector3.ZERO, Vector3(0.45, 0.03, 0.32), ["#a83a42", "#4a7a9a", "#d8a83a"][k % 3])
		disc(Vector3(0.1, 0.08, 0), 0.04, 0.12, "#f0ece0")
	counter(Vector3(10.0, 0, -7.4), Vector2(9.0, 1.0), "#b8c0c6", "#8a9298", 0.0, 0.98)
	for k in 6:
		box(Vector3(6.6 + k * 1.3, 1.08, -7.4), Vector3(1.0, 0.06, 0.6), ["#d8a04a", "#6aa04a", "#c85a3a", "#e8d8a0"][k % 4], false)
	pane(Vector3(10.0, 1.6, -7.0), Vector3(9.0, 0.5, 0.05), false)
	person(Vector3(10.6, 0, -8.8))
	shelves(Vector3(12.0, 0, -13.4), 0.0, 4.0, 2.2, ["#e8e4d8", "#c8a04a", "#8aa870"], "#a8b0b8")
	# Classroom
	glass_side(Vector3(-5.2, 0, -8.6), 9.6, 3.4, "#a82a34")
	whiteboard(Vector3(-11.4, 2.0, -13.68), 0.0, 6.0)
	workstation(Vector3(-15.0, 0, -11.8), 0.0, "#8a6038", "#7aa8c0")
	for k in 9:
		var p := Vector3(-14.6 + (k % 3) * 3.0, 0, -8.8 + (k / 3) * 2.2)
		table(p, Vector2(1.2, 0.6), "#c8a06a", 0.74)
		chair(p + Vector3(0, 0, 0.7), PI, "#4a7a9a", true)
	person(Vector3(-9.0, 0, -12.2))
	bookshelf(Vector3(-17.5, 0, -5.0), PI * 0.5, 3.0, 2.2)
	# The gym's corner: boards, a hoop and a rack of balls
	surface(Vector3(-11.6, 0.02, 5.4), Vector3(12.0, 0.04, 9.6), "#c8904a", BOARDS, false)
	for x in [-17.0, -6.2]:
		box(Vector3(x, 0.045, 5.4), Vector3(0.1, 0.01, 9.4), "#f4f0e6", false)
	piece(Vector3(-17.6, 3.4, 5.4), PI * 0.5)
	part(Vector3(0, 0.3, 0.1), Vector3(1.8, 1.1, 0.06), "#f4f4f2")
	part(Vector3(0, 0.1, 0.14), Vector3(0.6, 0.45, 0.02), "#c83a2a")
	part(Vector3(0, 0.1, 0.15), Vector3(0.5, 0.35, 0.02), "#f4f4f2")
	for k in 12:
		var a := k * TAU / 12.0
		part(Vector3(sin(a) * 0.23, -0.12, 0.46 + cos(a) * 0.23), Vector3(0.13, 0.03, 0.03), "#e85a2a", false, 0.0, a)
		part(Vector3(sin(a) * 0.19, -0.35, 0.46 + cos(a) * 0.19), Vector3(0.015, 0.42, 0.015), "#f4f4f2")
	for k in 4:
		piece(Vector3(-7.4, 0.3, 8.0 + k * 0.36))
		disc(Vector3.ZERO, 0.1, 0.12, "#d8702a", 0.0, 0.13)
		disc(Vector3(0, 0.1, 0), 0.13, 0.12, "#d8702a", 0.0, 0.08)
	person(Vector3(-12.0, 0, 4.0), PI * 0.5)
	person(Vector3(8.6, 0, 7.6), -2.0)
	person(Vector3(-3.0, 0, 9.6), 1.4)
	person(Vector3(-3.6, 0, 8.4), 0.2)
	spawn(Vector3(0, 0.5, 9))
	exit_door(Vector3(0, 0, 13.75), "Blue Valley High")
