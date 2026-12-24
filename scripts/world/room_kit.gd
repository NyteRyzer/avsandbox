class_name RoomKit
extends RefCounted
## What rooms are made of: walls, floors, lights and furniture, all placed in
## the room's own directions. +Z is the wall with the front door; furniture at
## rotation 0 faces +Z.

const SURFACE := preload("res://shaders/interior.gdshader")
const PLASTER := 0
const BOARDS := 1
const TILES := 2
const CARPET := 3
const CONCRETE := 4
const BRICK := 5
const PANELS := 6
const MARBLE := 7

var city: City
var id := ""
var base := Vector3.ZERO
var yaw := 0.0
var remote := true
var _mats: Dictionary = {}
static var _shapes := {}          # meshes every room shares
var _sets := {}                  # [mesh, material] -> where to draw it
var _turn := 0.0                 # which way the piece being built faces
var _spot := Vector3.ZERO        # and where it stands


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
	var turn := Basis(Vector3.UP, rot + yaw)
	_draw(_cube(), _m(color, emission), Transform3D(turn * Basis.from_scale(s), _w(p)))
	if collide:
		_solid(Transform3D(turn, _w(p)), s)


static func _cube() -> Mesh:
	if not _shapes.has("cube"):
		_shapes["cube"] = BoxMesh.new()
	return _shapes["cube"]


func _solid(xf: Transform3D, s: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = s
	cs.shape = shape
	cs.transform = xf
	city._body.add_child(cs)


func _tilted(xf: Transform3D, s: Vector3, m: Material) -> void:
	_draw(_cube(), m, xf * Transform3D(Basis.from_scale(s), Vector3.ZERO))


func _draw(mesh: Mesh, m: Material, xf: Transform3D) -> void:
	var key := [mesh, m]
	if not _sets.has(key):
		_sets[key] = []
	_sets[key].append(xf)


## Draws everything the room is furnished with. Nobody can see in from down
## the street, so it only exists for the renderer while you are close.
func finish() -> void:
	for key in _sets:
		var list: Array = _sets[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = key[0]
		mm.instance_count = list.size()
		for n in list.size():
			mm.set_instance_transform(n, list[n])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = key[1]
		mmi.visibility_range_end = 110.0 if id == "waverider" else 75.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		city.add_child(mmi)
	_sets.clear()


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


## A floor, wall or other big surface with a pattern on it.
func surface(p: Vector3, s: Vector3, color: String, kind: int, collide := true, rot := 0.0) -> void:
	var key := "%s#%d" % [color, kind]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = SURFACE
		m.set_shader_parameter("color", Color(color))
		m.set_shader_parameter("kind", kind)
		m.set_shader_parameter("yaw", yaw)
		m.set_shader_parameter("origin", base)
		_mats[key] = m
	city.add_box(_w(p), s, _mats[key], collide, rot + yaw)


## A room: floor, ceiling and four walls with an opening for the exit door,
## skirting boards and a strip along the top of the walls.
func room(size: Vector3, floor_color: String, wall_color: String, ceiling_color := "#2a2c30", floor_kind := CONCRETE, wall_kind := PLASTER, trim := "") -> void:
	var h := size.y
	surface(Vector3(0, -0.25, 0), Vector3(size.x, 0.5, size.z), floor_color, floor_kind)
	surface(Vector3(0, h + 0.25, 0), Vector3(size.x, 0.5, size.z), ceiling_color, PLASTER)
	surface(Vector3(-size.x * 0.5, h * 0.5, 0), Vector3(0.5, h, size.z), wall_color, wall_kind)
	surface(Vector3(size.x * 0.5, h * 0.5, 0), Vector3(0.5, h, size.z), wall_color, wall_kind)
	surface(Vector3(0, h * 0.5, -size.z * 0.5), Vector3(size.x, h, 0.5), wall_color, wall_kind)
	# The +Z wall has a doorway in the middle.
	var door := Interiors.DOOR_W
	var side := (size.x - door) * 0.5
	surface(Vector3(-(door + side) * 0.5, h * 0.5, size.z * 0.5), Vector3(side, h, 0.5), wall_color, wall_kind)
	surface(Vector3((door + side) * 0.5, h * 0.5, size.z * 0.5), Vector3(side, h, 0.5), wall_color, wall_kind)
	surface(Vector3(0, (h + Interiors.DOOR_H) * 0.5, size.z * 0.5), Vector3(door, h - Interiors.DOOR_H, 0.5), wall_color, wall_kind)
	if trim == "":
		return
	for y in [0.12, h - 0.1]:
		var t := 0.24 if y < 1.0 else 0.2
		for s in [-1.0, 1.0]:
			box(Vector3(s * (size.x * 0.5 - 0.28), y, 0), Vector3(0.08, t, size.z - 0.5), trim, false)
			box(Vector3(s * (door + side - 0.2) * 0.5, y, size.z * 0.5 - 0.28), Vector3(side - 0.3, t, 0.08), trim, false)
		box(Vector3(0, y, -size.z * 0.5 + 0.28), Vector3(size.x - 0.5, t, 0.08), trim, false)


# --- Furniture ------------------------------------------------------------------

## Starts a piece of furniture; part() then adds to it.
func piece(p: Vector3, rot := 0.0) -> void:
	_spot = p
	_turn = rot


func part(off: Vector3, s: Vector3, color: String, solid := false, glow := 0.0, rot := 0.0) -> void:
	box(_spot + off.rotated(Vector3.UP, _turn), s, color, solid, glow, _turn + rot)


## Something round: a disc, post, wheel or bowl. `lie` tips it onto its side.
func disc(off: Vector3, radius: float, height: float, color: String, glow := 0.0, top := -1.0, lie := false) -> void:
	var taper := 1.0 if top < 0.0 else snappedf(top / radius, 0.05)
	if not _shapes.has(taper):
		var m := CylinderMesh.new()
		m.bottom_radius = 1.0
		m.top_radius = taper
		m.height = 1.0
		m.radial_segments = 20
		m.rings = 1
		_shapes[taper] = m
	var turn := Basis(Vector3.UP, _turn + yaw)
	if lie:
		turn = turn * Basis(Vector3.BACK, PI * 0.5)
	_draw(_shapes[taper], _m(color, glow), Transform3D(turn * Basis.from_scale(Vector3(radius, height, radius)), _w(_spot + off.rotated(Vector3.UP, _turn))))


## A light panel in the ceiling and the light it gives.
func ceiling_light(x: float, z: float, color := Color(1, 0.95, 0.86), energy := 1.5, radius := 16.0) -> void:
	var h: float = Interiors.SIZES[id].y
	box(Vector3(x, h - 0.05, z), Vector3(2.6, 0.1, 0.9), "#50545a", false)
	box(Vector3(x, h - 0.11, z), Vector3(2.4, 0.04, 0.7), "#" + color.to_html(false), false, 2.2)
	light(Vector3(x, h - 1.7, z), color.lerp(Color.WHITE, 0.3), energy, radius)


## A lamp on a cord, for over a table or counter.
func pendant(x: float, z: float, y := 2.6, color := Color(1, 0.8, 0.5), energy := 0.0) -> void:
	var h: float = Interiors.SIZES[id].y
	piece(Vector3(x, 0, z))
	part(Vector3(0, (h + y) * 0.5, 0), Vector3(0.03, h - y, 0.03), "#1a1a1a")
	disc(Vector3(0, y, 0), 0.32, 0.26, "#2a2622", 0.0, 0.08)
	disc(Vector3(0, y - 0.14, 0), 0.24, 0.05, "#" + color.to_html(false), 2.6)
	if energy > 0.0:
		light(Vector3(x, y - 0.5, z), color, energy, 9.0)


func floor_lamp(p: Vector3) -> void:
	piece(p)
	disc(Vector3(0, 0.03, 0), 0.2, 0.06, "#2a2622")
	disc(Vector3(0, 0.9, 0), 0.025, 1.7, "#2a2622")
	disc(Vector3(0, 1.8, 0), 0.28, 0.4, "#ffe2b0", 1.3, 0.18)


func chair(p: Vector3, rot := 0.0, color := "#3a3f46", wood := false) -> void:
	piece(p, rot)
	if wood:
		for x in [-0.2, 0.2]:
			for z in [-0.2, 0.2]:
				part(Vector3(x, 0.23, z), Vector3(0.05, 0.46, 0.05), color)
			part(Vector3(x, 0.75, -0.21), Vector3(0.05, 0.6, 0.05), color)
		part(Vector3(0, 0.47, 0), Vector3(0.48, 0.05, 0.48), color)
		part(Vector3(0, 0.95, -0.21), Vector3(0.42, 0.18, 0.04), color)
		part(Vector3(0, 0.72, -0.21), Vector3(0.42, 0.08, 0.04), color)
	else:
		disc(Vector3(0, 0.05, 0), 0.28, 0.05, "#1c1e22")
		disc(Vector3(0, 0.25, 0), 0.04, 0.4, "#6a7078")
		part(Vector3(0, 0.48, 0), Vector3(0.52, 0.1, 0.5), color)
		part(Vector3(0, 0.88, -0.24), Vector3(0.48, 0.62, 0.08), color)
		for x in [-0.29, 0.29]:
			part(Vector3(x, 0.68, -0.02), Vector3(0.05, 0.05, 0.34), "#1c1e22")


func stool(p: Vector3, color := "#6a2e22") -> void:
	piece(p)
	disc(Vector3(0, 0.02, 0), 0.2, 0.04, "#8a9098")
	disc(Vector3(0, 0.36, 0), 0.03, 0.7, "#8a9098")
	disc(Vector3(0, 0.74, 0), 0.2, 0.09, color)


func table(p: Vector3, s: Vector2, color := "#6a4a2e", height := 0.76, rot := 0.0) -> void:
	piece(p, rot)
	part(Vector3(0, height, 0), Vector3(s.x, 0.06, s.y), color, true)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			part(Vector3(x * (s.x * 0.5 - 0.08), height * 0.5, z * (s.y * 0.5 - 0.08)), Vector3(0.07, height, 0.07), color)


func round_table(p: Vector3, radius := 0.55, color := "#6a4a2e", height := 0.76) -> void:
	piece(p)
	disc(Vector3(0, height, 0), radius, 0.05, color)
	disc(Vector3(0, height * 0.5, 0), 0.05, height, "#26221e")
	disc(Vector3(0, 0.03, 0), radius * 0.5, 0.05, "#26221e")
	city.add_cylinder_collision(_w(p + Vector3.UP * height * 0.5), radius * 0.8, height)


func cup(p: Vector3, color := "#f2efe8") -> void:
	piece(p)
	disc(Vector3(0, 0.055, 0), 0.04, 0.11, color)


func sofa(p: Vector3, rot := 0.0, color := "#4a5560", w := 2.2) -> void:
	piece(p, rot)
	var dark := "#" + Color(color).darkened(0.18).to_html(false)
	part(Vector3(0, 0.22, 0), Vector3(w, 0.34, 0.9), dark, true)
	part(Vector3(0, 0.62, -0.36), Vector3(w, 0.55, 0.22), color)
	for x in [-1.0, 1.0]:
		part(Vector3(x * (w * 0.5 - 0.1), 0.5, 0), Vector3(0.2, 0.32, 0.9), color)
	var seats := maxi(1, int(w / 0.85))
	for k in seats:
		part(Vector3((k - (seats - 1) * 0.5) * (w - 0.45) / seats, 0.46, 0.06), Vector3((w - 0.45) / seats - 0.04, 0.16, 0.72), color)


func bookshelf(p: Vector3, rot := 0.0, w := 1.8, h := 2.4, color := "#4a3020") -> void:
	piece(p, rot)
	part(Vector3(0, h * 0.5, -0.17), Vector3(w, h, 0.04), color, true)
	for x in [-1.0, 1.0]:
		part(Vector3(x * w * 0.5, h * 0.5, 0), Vector3(0.05, h, 0.36), color)
	var rows := int(h / 0.44)
	var colors := ["#6a2a1e", "#27405e", "#5e4a1e", "#22503a", "#4e2a4e", "#b0a488", "#2a2a2e"]
	for r in rows + 1:
		part(Vector3(0, minf(r * 0.44 + 0.04, h), 0), Vector3(w, 0.04, 0.36), color)
		if r == rows:
			break
		var x := -w * 0.5 + 0.08
		var k := r * 5
		while x < w * 0.5 - 0.2:
			k += 1
			var bw := 0.09 + (k * 7 % 5) * 0.035
			if k % 8 != 0:
				part(Vector3(x + bw * 0.5, r * 0.44 + 0.2 + (k % 3) * 0.02, 0.02), Vector3(bw - 0.012, 0.28 + (k % 3) * 0.04, 0.22), colors[(k * 3 + r) % 7])
			x += bw


func plant_pot(p: Vector3, size := 1.0, pot := "#e4e2dc") -> void:
	piece(p)
	disc(Vector3(0, 0.25 * size, 0), 0.2 * size, 0.5 * size, pot, 0.0, 0.27 * size)
	disc(Vector3(0, 0.5 * size, 0), 0.24 * size, 0.02, "#33281e")
	for k in 9:
		var a := k * 2.4
		var lean := 0.35 + (k % 3) * 0.28
		var leaf := Transform3D(Basis(Vector3.UP, yaw + a) * Basis(Vector3.RIGHT, lean), _w(p + (Vector3(sin(a), 0, cos(a)) * 0.22 * lean + Vector3.UP * (0.95 - lean * 0.25)) * size))
		_tilted(leaf, Vector3(0.13, 0.95, 0.03) * size, _m("#3e6b38" if k % 2 else "#2f5730"))


func rug(p: Vector3, s: Vector2, color := "#6a2a2a", border := "#c8a86a") -> void:
	surface(p + Vector3.UP * 0.012, Vector3(s.x, 0.024, s.y), border, CARPET, false)
	surface(p + Vector3.UP * 0.018, Vector3(s.x - 0.4, 0.024, s.y - 0.4), color, CARPET, false)


## A framed picture: bands of colour that read as a landscape or a portrait.
func picture(p: Vector3, rot := 0.0, s := Vector2(1.2, 0.8), colors := ["#8ab0c8", "#c8a878", "#4a5a3a"], frame := "#2a2019") -> void:
	piece(p, rot)
	part(Vector3.ZERO, Vector3(s.x + 0.12, s.y + 0.12, 0.05), frame)
	part(Vector3(0, 0, 0.03), Vector3(s.x, s.y, 0.01), colors[0])
	part(Vector3(0, -s.y * 0.2, 0.037), Vector3(s.x, s.y * 0.6, 0.01), colors[1])
	part(Vector3(s.x * 0.1, -s.y * 0.36, 0.044), Vector3(s.x * 0.8, s.y * 0.28, 0.01), colors[2])


## A pinboard with photographs joined by red string.
func evidence_board(p: Vector3, rot := 0.0, w := 3.0) -> void:
	piece(p, rot)
	part(Vector3.ZERO, Vector3(w, 1.5, 0.06), "#5a4630")
	part(Vector3(0, 0, 0.02), Vector3(w - 0.12, 1.38, 0.05), "#b08c5e")
	var last := Vector3.ZERO
	for k in 9:
		var at := Vector3(-w * 0.42 + k * w * 0.105, 0.42 * sin(k * 2.3), 0.055)
		part(at, Vector3(0.24, 0.3, 0.01), "#efece2" if k % 3 else "#e8d890")
		part(at + Vector3(0, 0.04, 0.007), Vector3(0.18, 0.18, 0.01), ["#56616c", "#7a6a5c", "#3c4650"][k % 3])
		if k > 0:
			var d := at - last
			var mid := _spot + ((at + last) * 0.5 + Vector3(0, 0.1, 0.02)).rotated(Vector3.UP, _turn)
			_tilted(Transform3D(Basis(Vector3.UP, _turn + yaw) * Basis(Vector3.BACK, atan2(d.y, d.x)), _w(mid)), Vector3(d.length(), 0.012, 0.008), _m("#c0281e"))
		last = at


## A desk to work at: screen, keyboard, papers, a mug and a chair. Someone may
## be sitting there. The worker faces +Z at rotation 0.
func workstation(p: Vector3, rot := 0.0, color := "#6b5a44", glow := "#4a86b8", staffed := "") -> void:
	piece(p, rot)
	part(Vector3(0, 0.74, 0), Vector3(1.7, 0.05, 0.85), color, true)
	for x in [-0.8, 0.8]:
		part(Vector3(x, 0.36, 0), Vector3(0.05, 0.72, 0.8), color)
	part(Vector3(0.5, 0.45, 0), Vector3(0.44, 0.52, 0.7), color)
	for y in [0.32, 0.56]:
		part(Vector3(0.5, y, -0.36), Vector3(0.18, 0.03, 0.02), "#b8bcc0")
	part(Vector3(0, 0.78, 0.2), Vector3(0.26, 0.03, 0.2), "#1a1c20")
	part(Vector3(0, 0.88, 0.24), Vector3(0.05, 0.2, 0.04), "#1a1c20")
	part(Vector3(0, 1.12, 0.2), Vector3(0.72, 0.43, 0.04), "#1a1c20")
	part(Vector3(0, 1.12, 0.175), Vector3(0.66, 0.37, 0.01), glow, false, 0.9)
	part(Vector3(0, 0.775, -0.12), Vector3(0.44, 0.02, 0.15), "#26282c")
	part(Vector3(-0.55, 0.78, 0.0), Vector3(0.22, 0.03, 0.3), "#efece2", false, 0.0, 0.15)
	part(Vector3(-0.52, 0.8, 0.02), Vector3(0.22, 0.012, 0.3), "#e4dfd0", false, 0.0, -0.1)
	disc(Vector3(0.38, 0.82, -0.05), 0.04, 0.1, ["#c83a2a", "#2a5aa8", "#efece2"][int(absf(p.x * 3.0 + p.z)) % 3])
	chair(p + Vector3(0, 0, -0.75).rotated(Vector3.UP, rot), rot, "#2c3138")
	if staffed != "":
		person(p + Vector3(1.15, 0, -0.85).rotated(Vector3.UP, rot), rot, staffed)


func whiteboard(p: Vector3, rot := 0.0, w := 2.6) -> void:
	piece(p, rot)
	part(Vector3.ZERO, Vector3(w, 1.3, 0.05), "#9aa0a6")
	part(Vector3(0, 0, 0.02), Vector3(w - 0.1, 1.2, 0.03), "#f2f4f4")
	for k in 7:
		part(Vector3(-w * 0.28 + (k % 3) * 0.12, 0.42 - k * 0.13, 0.04), Vector3(w * (0.22 + (k * 5 % 4) * 0.07), 0.02, 0.01), ["#2a4a9a", "#a83028", "#2a2a2a"][k % 3])
	for k in 8:
		part(Vector3(w * 0.27 + cos(k * PI / 4.0) * 0.24, sin(k * PI / 4.0) * 0.24, 0.04), Vector3(0.07, 0.07, 0.01), "#2a4a9a")


## A tall rack of computers with rows of small lights.
func server_rack(p: Vector3, rot := 0.0, glow := "#4fd08a") -> void:
	piece(p, rot)
	part(Vector3(0, 1.1, 0), Vector3(0.8, 2.2, 0.8), "#17191d", true)
	for k in 8:
		part(Vector3(0, 0.3 + k * 0.24, 0.41), Vector3(0.7, 0.18, 0.02), "#282c32")
		for x in 3:
			if (k * 3 + x) % 4 != 0:
				part(Vector3(-0.25 + x * 0.09, 0.3 + k * 0.24, 0.425), Vector3(0.035, 0.035, 0.01), glow if (k + x) % 3 else "#ffb03a", false, 1.6)


func filing_cabinet(p: Vector3, rot := 0.0, color := "#6a6f72") -> void:
	piece(p, rot)
	part(Vector3(0, 0.66, 0), Vector3(0.5, 1.32, 0.62), color, true)
	for k in 4:
		part(Vector3(0, 0.2 + k * 0.32, 0.315), Vector3(0.44, 0.28, 0.02), "#" + Color(color).lightened(0.1).to_html(false))
		part(Vector3(0, 0.26 + k * 0.32, 0.335), Vector3(0.14, 0.025, 0.02), "#c8ccd0")


func water_cooler(p: Vector3, rot := 0.0) -> void:
	piece(p, rot)
	part(Vector3(0, 0.5, 0), Vector3(0.34, 1.0, 0.34), "#e8eaec", true)
	disc(Vector3(0, 1.22, 0), 0.15, 0.42, "#7fb8e0", 0.15)
	part(Vector3(0, 0.78, 0.19), Vector3(0.18, 0.08, 0.05), "#3a4048")


## Tall windows onto daylight, with bars between the panes.
func window_wall(p: Vector3, rot := 0.0, s := Vector2(4.0, 2.4), frame := "#2a2c30", glow := 1.1) -> void:
	piece(p, rot)
	part(Vector3.ZERO, Vector3(s.x + 0.2, s.y + 0.2, 0.08), frame)
	for k in 5:
		# Paler towards the horizon, like the sky outside.
		part(Vector3(0, -s.y * 0.4 + k * s.y * 0.2, 0.05), Vector3(s.x, s.y * 0.2, 0.02), ["#dfe8ea", "#cfe0ea", "#bcd6e8", "#a8cbe4", "#98c0de"][k], false, glow * 0.55)
	for k in 7:
		part(Vector3(-s.x * 0.43 + k * s.x * 0.143, -s.y * 0.5 + s.y * (0.13 + (k * 3 % 4) * 0.07), 0.065), Vector3(s.x * 0.11, s.y * (0.26 + (k * 3 % 4) * 0.14), 0.01), "#7c93a4", false, 0.25)
	var n := maxi(1, int(round(s.x / 1.2)))
	for k in n + 1:
		part(Vector3(-s.x * 0.5 + k * s.x / n, 0, 0.08), Vector3(0.07, s.y, 0.06), frame)
	for y in [-0.5, 0.0, 0.5]:
		part(Vector3(0, y * s.y, 0.08), Vector3(s.x, 0.07, 0.06), frame)


func pane(p: Vector3, s: Vector3, solid := true, tint := Color(0.75, 0.88, 0.95, 0.16)) -> void:
	var key := "pane" + tint.to_html()
	if not _mats.has(key):
		var glass := StandardMaterial3D.new()
		glass.albedo_color = tint
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.metallic = 0.3
		glass.roughness = 0.05
		_mats[key] = glass
	var turn := Basis(Vector3.UP, yaw)
	_draw(_cube(), _mats[key], Transform3D(turn * Basis.from_scale(s), _w(p)))
	if solid:
		_solid(Transform3D(turn, _w(p)), s)


## A glass-walled office with a gap to walk in by, open on the wall side.
## `p` is the middle of its floor; the front is towards +Z.
func glass_office(p: Vector3, s: Vector2, h: float, frame := "#3a3e44") -> void:
	var gap := 1.6
	var w := s.x - gap
	pane(p + Vector3(-gap * 0.5, h * 0.5, s.y * 0.5), Vector3(w, h, 0.06))
	for x in [-s.x * 0.5, s.x * 0.5 - gap, s.x * 0.5]:
		box(p + Vector3(x, h * 0.5, s.y * 0.5), Vector3(0.1, h, 0.1), frame)
	box(p + Vector3(0, h, s.y * 0.5), Vector3(s.x, 0.14, 0.12), frame, false)
	box(p + Vector3(-gap * 0.5, 0.06, s.y * 0.5), Vector3(w, 0.12, 0.1), frame, false)


## A glass side wall running along Z.
func glass_side(p: Vector3, length: float, h: float, frame := "#3a3e44") -> void:
	pane(p + Vector3.UP * h * 0.5, Vector3(0.06, h, length))
	box(p + Vector3.UP * h, Vector3(0.12, 0.14, length), frame, false)
	box(p + Vector3.UP * 0.06, Vector3(0.1, 0.12, length), frame, false)


func counter(p: Vector3, s: Vector2, color := "#5a3a22", top := "#2a1a10", rot := 0.0, height := 1.05) -> void:
	piece(p, rot)
	part(Vector3(0, height * 0.5, 0), Vector3(s.x, height, s.y), color, true)
	part(Vector3(0, height + 0.03, 0), Vector3(s.x + 0.14, 0.06, s.y + 0.14), top)
	part(Vector3(0, 0.08, 0), Vector3(s.x + 0.02, 0.16, s.y + 0.02), top)
	var n := int(s.x / 1.1)
	for k in n:
		part(Vector3((k - (n - 1) * 0.5) * s.x / n, height * 0.55, s.y * 0.5 + 0.01), Vector3(s.x / n - 0.16, height * 0.62, 0.03), "#" + Color(color).lightened(0.07).to_html(false))


func pillar(p: Vector3, w := 0.8, color := "#c8c4b8") -> void:
	var h: float = Interiors.SIZES[id].y
	surface(p + Vector3.UP * h * 0.5, Vector3(w, h, w), color, MARBLE)
	box(p + Vector3.UP * 0.15, Vector3(w + 0.16, 0.3, w + 0.16), color, false)
	box(p + Vector3.UP * (h - 0.15), Vector3(w + 0.16, 0.3, w + 0.16), color, false)


func railing(from: Vector3, to: Vector3, color := "#8a929c") -> void:
	var d := to - from
	var a := atan2(-d.z, d.x)
	var mid := (from + to) * 0.5
	for y in [1.0, 0.55]:
		box(mid + Vector3.UP * y, Vector3(d.length(), 0.06, 0.06), color, false, 0.0, a)
	var n := maxi(1, int(d.length() / 1.4))
	for k in n + 1:
		box(from.lerp(to, float(k) / n) + Vector3.UP * 0.5, Vector3(0.06, 1.0, 0.06), color, false)
	_solid(Transform3D(Basis(Vector3.UP, a + yaw), _w(mid + Vector3.UP * 0.5)), Vector3(d.length(), 1.0, 0.1))


## Prison bars from one point to another.
func bars(from: Vector3, to: Vector3, h := 3.2, color := "#5a5f68") -> void:
	var d := to - from
	var a := atan2(-d.z, d.x)
	var mid := (from + to) * 0.5
	var n := maxi(1, int(d.length() / 0.28))
	for k in n + 1:
		box(from.lerp(to, float(k) / n) + Vector3.UP * h * 0.5, Vector3(0.05, h, 0.05), color, false)
	for y in [0.06, h * 0.42, h]:
		box(mid + Vector3.UP * y, Vector3(d.length() + 0.1, 0.1, 0.1), color, false, 0.0, a)
	_solid(Transform3D(Basis(Vector3.UP, a + yaw), _w(mid + Vector3.UP * h * 0.5)), Vector3(d.length(), h, 0.12))


## Steps climbing `rise` metres from `p` towards `rot` (0 is +Z), with a ramp
## underfoot so nobody trips.
func stairs(p: Vector3, rot: float, rise: float, run: float, w := 1.6, color := "#4a4a46") -> void:
	var n := maxi(3, int(rise / 0.2))
	piece(p, rot)
	for k in n:
		var y := rise * (k + 1) / n
		part(Vector3(0, y * 0.5, run * (k + 0.5) / n), Vector3(w, y, run / n), color)
	var pitch := atan2(rise, run)
	var turn := Basis(Vector3.UP, rot + yaw)
	var mid := p + Vector3(0, rise * 0.5 + 0.06, run * 0.5 - 0.1).rotated(Vector3.UP, rot)
	_solid(Transform3D(turn * Basis(Vector3.RIGHT, -pitch), _w(mid)), Vector3(w, 0.08, Vector2(rise, run).length() + 0.3))


func display_case(p: Vector3, rot := 0.0, color := "#2a2622") -> void:
	piece(p, rot)
	part(Vector3(0, 0.45, 0), Vector3(1.2, 0.9, 0.8), color, true)
	part(Vector3(0, 0.92, 0), Vector3(1.1, 0.03, 0.7), "#d8d2c4")
	pane(p + Vector3(0, 1.2, 0), Vector3(1.1, 0.55, 0.7) if absf(sin(rot)) < 0.5 else Vector3(0.7, 0.55, 1.1), false)


func hospital_bed(p: Vector3, rot := 0.0) -> void:
	piece(p, rot)
	part(Vector3(0, 0.55, 0), Vector3(0.95, 0.12, 2.0), "#9aa4ac", true)
	part(Vector3(0, 0.68, 0.05), Vector3(0.9, 0.16, 1.9), "#eef2f4")
	part(Vector3(0, 0.79, -0.72), Vector3(0.6, 0.1, 0.36), "#ffffff")
	part(Vector3(0, 0.78, 0.35), Vector3(0.92, 0.05, 1.2), "#8fb8c8")
	part(Vector3(0, 0.95, -1.0), Vector3(0.95, 0.6, 0.05), "#c8d0d6")
	for x in [-0.42, 0.42]:
		for z in [-0.85, 0.85]:
			part(Vector3(x, 0.25, z), Vector3(0.05, 0.5, 0.05), "#9aa4ac")
	part(Vector3(0.8, 0.9, -0.8), Vector3(0.04, 1.8, 0.04), "#9aa4ac")
	part(Vector3(0.8, 1.6, -0.8), Vector3(0.16, 0.26, 0.06), "#cfe4f0")
	part(Vector3(-0.8, 1.25, -0.8), Vector3(0.4, 0.3, 0.08), "#1a1e22")
	part(Vector3(-0.8, 1.25, -0.755), Vector3(0.34, 0.24, 0.01), "#3ad08a", false, 1.0)


## Somebody who works or lives here. They are there while you are in the room.
func person(p: Vector3, rot := 0.0, what := "civilian") -> void:
	if not city.room_people.has(id):
		city.room_people[id] = []
	city.room_people[id].append({"pos": _w(p), "yaw": rot + PI + yaw, "kind": what})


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


## A beam or panel leaning in the X-Y plane by `lean` radians.
func _brace(p: Vector3, lean: float, size: Vector3, color: String) -> void:
	_tilted(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, lean), _w(p)), size, _m(color))


# --- Fittings --------------------------------------------------------------------

func locker_row(p: Vector3, rot := 0.0, count := 8, color := "#2a5a8a") -> void:
	piece(p, rot)
	var w := count * 0.46
	part(Vector3(0, 1.0, 0), Vector3(w, 2.0, 0.5), color, true)
	for k in count:
		var x := -w * 0.5 + (k + 0.5) * 0.46
		part(Vector3(x, 1.0, 0.26), Vector3(0.42, 1.92, 0.02), "#" + Color(color).lightened(0.12 if k % 2 else 0.06).to_html(false))
		for y in 3:
			part(Vector3(x, 1.62 + y * 0.07, 0.275), Vector3(0.22, 0.02, 0.01), "#1a1e24")
		part(Vector3(x + 0.13, 1.05, 0.28), Vector3(0.03, 0.12, 0.03), "#c8ccd0")


## A wheel standing on its edge; its axle runs along the piece's X.
func wheel(off: Vector3, r := 0.36, w := 0.26) -> void:
	disc(off, r, w, "#16171a", 0.0, -1.0, true)
	disc(off, r * 0.58, w + 0.02, "#9aa0a8", 0.0, -1.0, true)


## A parked car, long side along Z, nose towards +Z at rotation 0.
func car(p: Vector3, rot := 0.0, color := "#8a2a22", lift := 0.0) -> void:
	piece(p + Vector3.UP * lift, rot)
	var dark := "#" + Color(color).darkened(0.25).to_html(false)
	part(Vector3(0, 0.62, 0), Vector3(1.86, 0.5, 4.5), color, true)
	part(Vector3(0, 0.42, 0), Vector3(1.8, 0.2, 4.3), dark)
	part(Vector3(0, 1.06, -0.35), Vector3(1.6, 0.46, 2.3), "#1a2028")
	part(Vector3(0, 1.32, -0.4), Vector3(1.5, 0.06, 1.9), color)
	for x in [-0.8, 0.8]:
		part(Vector3(x, 1.06, -0.35), Vector3(0.06, 0.48, 0.1), color)
		part(Vector3(x * 0.8, 0.68, 2.26), Vector3(0.34, 0.16, 0.03), "#fff2d0", false, 0.6)
		part(Vector3(x * 0.8, 0.7, -2.26), Vector3(0.34, 0.14, 0.03), "#c82018", false, 0.6)
	for z in [-1.4, 1.4]:
		for x in [-0.86, 0.86]:
			wheel(Vector3(x, 0.36, z))


## A steel lift door you ride up in.
func elevator(p: Vector3, rot := 0.0) -> void:
	piece(p, rot)
	part(Vector3(0, 1.6, 0), Vector3(3.2, 3.2, 0.2), "#5a5f66", true)
	for x in [-0.66, 0.66]:
		part(Vector3(x, 1.4, 0.11), Vector3(1.28, 2.7, 0.03), "#a8afb8")
	part(Vector3(0, 2.96, 0.13), Vector3(0.7, 0.18, 0.02), "#ffb040", false, 1.8)
	part(Vector3(1.9, 1.2, 0.06), Vector3(0.16, 0.3, 0.05), "#c8ccd0")
	part(Vector3(1.9, 1.24, 0.09), Vector3(0.06, 0.06, 0.02), "#ffd890", false, 1.8)


func trophy_case(p: Vector3, rot := 0.0, w := 3.2) -> void:
	piece(p, rot)
	part(Vector3(0, 1.1, -0.2), Vector3(w, 2.2, 0.06), "#5a3a22", true)
	for y in [0.1, 0.8, 1.45, 2.2]:
		part(Vector3(0, y, 0), Vector3(w, 0.05, 0.42), "#6a4628")
	for y in [0.83, 1.48]:
		for n in int(w / 0.5):
			var x := -w * 0.5 + 0.3 + n * 0.5
			var gold := "#d8a83a" if n % 3 else "#b8bec6"
			disc(Vector3(x, y + 0.04, 0), 0.08, 0.08, "#2a1e16")
			disc(Vector3(x, y + 0.14, 0), 0.02, 0.12, gold)
			disc(Vector3(x, y + 0.27, 0), 0.05, 0.16, gold, 0.0, 0.1)


func bench(p: Vector3, rot := 0.0, w := 2.2, color := "#6a4a2e") -> void:
	piece(p, rot)
	part(Vector3(0, 0.45, 0), Vector3(w, 0.07, 0.45), color, true)
	for x in [-0.42, 0.42]:
		part(Vector3(x * w, 0.21, 0), Vector3(0.08, 0.42, 0.4), "#2a2c30")


## Pigeonholes, tins and bottles: shelving with things on it.
func shelves(p: Vector3, rot := 0.0, w := 2.0, h := 2.2, colors := ["#c8b48a", "#8a5a3a", "#d8d4c8"], frame := "#4a4e54") -> void:
	piece(p, rot)
	for x in [-1.0, 1.0]:
		part(Vector3(x * w * 0.5, h * 0.5, 0), Vector3(0.05, h, 0.45), frame)
	_solid(Transform3D(Basis(Vector3.UP, rot + yaw), _w(p + Vector3.UP * h * 0.5)), Vector3(w, h, 0.45))
	var rows := int(h / 0.55)
	for r in rows + 1:
		part(Vector3(0, r * h / rows, 0), Vector3(w, 0.04, 0.45), frame)
		if r == rows:
			break
		for n in int(w / 0.34):
			if (n * 3 + r * 5) % 7 == 0:
				continue
			var x := -w * 0.5 + 0.2 + n * 0.34
			var c: String = colors[(n + r * 2) % colors.size()]
			if (n + r) % 2:
				part(Vector3(x, r * h / rows + 0.15, 0), Vector3(0.27, 0.26, 0.3), c)
			else:
				disc(Vector3(x, r * h / rows + 0.16, 0), 0.09, 0.28, c)


func fireplace(p: Vector3, rot := 0.0) -> void:
	piece(p, rot)
	part(Vector3(0, 1.0, 0), Vector3(2.4, 2.0, 0.6), "#7a4a3a", true)
	part(Vector3(0, 2.05, 0.05), Vector3(2.7, 0.12, 0.8), "#4a2e1c")
	part(Vector3(0, 0.6, 0.29), Vector3(1.3, 1.0, 0.06), "#120e0c")
	for x in [-0.25, 0.0, 0.25]:
		part(Vector3(x, 0.4 + absf(x) * -0.4, 0.34), Vector3(0.16, 0.5 - absf(x), 0.04), "#ff8a2a", false, 2.6)
	part(Vector3(0, 0.16, 0.38), Vector3(0.9, 0.12, 0.14), "#3a2418")
	light(p + Vector3(0, 0.9, 1.2).rotated(Vector3.UP, rot), Color(1, 0.6, 0.3), 1.0, 6.0)
