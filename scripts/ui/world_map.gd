class_name WorldMap
extends CanvasLayer
## The full map (M): every island, bridge and landmark, where you are, the
## current event, mission and waypoint. Pick a landmark to set a waypoint, or
## fast-travel to any landmark you've already visited.

var world
var _map: Control
var _list: VBoxContainer
var _selected: Dictionary = {}
var _selected_place := ""   # which Earth _selected belongs to
var _travel: Button
var _info: Label


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 30
	row.offset_top = 30
	row.offset_right = -30
	row.offset_bottom = -30
	row.add_theme_constant_override("separation", 20)
	row.theme = UITheme.get_theme()
	add_child(row)
	_map = Control.new()
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.draw.connect(_draw_map)
	_map.clip_contents = true
	_map.gui_input.connect(_map_input)
	row.add_child(_map)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(340, 0)
	row.add_child(side)
	side.add_child(UITheme.label("MAP", 30, UITheme.ACCENT))
	_info = UITheme.label("", 15, UITheme.DIM)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_info)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(scroll)
	_list = VBoxContainer.new()
	scroll.add_child(_list)
	_travel = UITheme.button("Fast travel", _fast_travel, 320)
	side.add_child(_travel)
	side.add_child(UITheme.button("Clear waypoint", func() -> void:
		world.waypoint = Vector3.INF
		_refresh(), 320))
	side.add_child(UITheme.button("Close  [M]", close, 320))
	var key := RichTextLabel.new()
	key.bbcode_enabled = true
	key.fit_content = true
	key.scroll_active = false
	key.add_theme_font_size_override("normal_font_size", 13)
	key.text = "Wheel: zoom  ·  drag: move  ·  click: waypoint\n[color=#ffd23a]●[/color] landmark   [color=#9aa0a8]●[/color] undiscovered   [color=#3aa0ff]■[/color] way in   [color=#3aff6a]■[/color] subway\n[color=#ff6a4a]●[/color] mission   [color=#3ab8ff]●[/color] personal   [color=#ff4fd8]●[/color] fragment   [color=#3affd0]●[/color] waypoint"
	side.add_child(key)


func toggle() -> void:
	if visible:
		close()
	elif not world.pause_menu.visible and not world.sandbox_menu.visible:
		open()


func open() -> void:
	if world.place_id != _selected_place:
		_selected = {}   # a landmark picked on another Earth isn't here
	visible = true
	get_tree().paused = true
	world.capture_mouse(false)
	_refresh()


func _ride(st: Dictionary) -> void:
	subway_from = ""
	close()
	world.teleport_player(st["pos"] + Vector3.UP * 0.3)
	world.notify("Next stop: " + str(st["name"]), Color("#d8ffe0"))
	Game.record("subway_rides")


func close() -> void:
	subway_from = ""
	visible = false
	get_tree().paused = false
	world.capture_mouse(true)


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("map") or event.is_action_pressed("pause")):
		close()
		get_viewport().set_input_as_handled()


## Subway mode: the list is every station; pick one to ride there.
var subway_from := ""


func open_subway(from: String) -> void:
	subway_from = from
	open()


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	if subway_from != "":
		_info.text = "SUBWAY: pick a station to ride to."
		for st in world.city.subways:
			if st["name"] == subway_from:
				continue
			var stop: Dictionary = st
			var b := UITheme.button(str(st["name"]), func() -> void: _ride(stop), 320)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_list.add_child(b)
		_travel.disabled = true
		_map.queue_redraw()
		return
	var found: Array = Game.progress.get("discovered", [])
	# The current objective, wherever it is: one press gets you there.
	var obj: Array = world.hud.objective() if world.hud else []
	if not obj.is_empty() and world.inside == "" and world.vehicle == null and not world.ship.piloted:
		var dist: float = world.player.global_position.distance_to(obj[0])
		if dist > 250.0:
			var to: Vector3 = obj[0]
			var ob := UITheme.button("Fast travel to your %s objective  (%.1f km)" % [str(obj[2]).to_lower(), dist / 1000.0], func() -> void:
				close()
				travel_to_objective(to), 320)
			ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_list.add_child(ob)
	if world.crisis and world.crisis.target_pos() != Vector3.INF and world.inside == "" and world.vehicle == null:
		var ct: Vector3 = world.crisis.target_pos()
		var cd: float = world.player.global_position.distance_to(ct)
		if cd > 250.0:
			var cb := UITheme.button("Fast travel to the crisis  (%.1f km)" % (cd / 1000.0), func() -> void:
				close()
				travel_to_objective(ct), 320)
			cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_list.add_child(cb)
	# Places you've been come first; the rest say only which district to search.
	var places: Array = world.city.landmarks.filter(func(l): return not l.get("interior", false))
	var seen: Array = places.filter(func(l): return _known(l))
	seen.append_array(places.filter(func(l): return not _known(l)))
	for l in seen:
		var name: String = l["name"]
		var known: bool = found.has(name) or world.place_id != "earth1"
		var mark: Dictionary = l
		var b := UITheme.button(name if known else "???  (" + str(l.get("district", "")) + ")", func() -> void: _pick(mark), 320)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list.add_child(b)
	_travel.disabled = _selected.is_empty() or not _known(_selected)
	_info.text = "Visited %d landmarks · Crisis Fragments %d / %d\nPick a landmark to set a waypoint. Fast travel works once you've been there." % [
		found.size(), world.collectibles.found_count(), Collectibles.TOTAL]
	_map.queue_redraw()


## Fast travel to just short of an objective (on the nearest road).
func travel_to_objective(to: Vector3) -> void:
	var dir: Vector3 = world.player.global_position - to
	dir.y = 0.0
	var at: Vector3 = to + (dir.normalized() * 30.0 if dir.length() > 1.0 else Vector3.ZERO)
	if world.city.kind == "metro":
		var road: Vector3 = world.city.snap_to_road(at)
		# Out of town the nearest street can be a kilometre away over water.
		at = road if Vector2(road.x - to.x, road.z - to.z).length() < 90.0 else to
	FX.flash(world, world.player.chest(), Color("#a0d0ff"), 2.0, 0.3)
	world.teleport_player(at + Vector3.UP * 0.5)
	world.notify("Fast travel: objective", Color("#a0d0ff"))
	Game.record("fast_travels")


func _known(l: Dictionary) -> bool:
	return world.place_id != "earth1" or Game.progress.get("discovered", []).has(l["name"])


func _pick(l: Dictionary) -> void:
	_selected = l
	_selected_place = world.place_id
	world.waypoint = l["pos"]
	_refresh()


func _fast_travel() -> void:
	if _selected.is_empty() or not _known(_selected):
		return
	var pos: Vector3 = _selected["pos"]
	close()
	world.teleport_player(pos)
	world.notify("Fast travel: " + str(_selected["name"]), Color("#a0d0ff"))


var _zoom := 1.0
var _pan := Vector2.ZERO
var _dragging := false
var _pressed_at := Vector2.INF
var _hover: Dictionary = {}


func _map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_at(event.position, 1.25)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_at(event.position, 0.8)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if event.pressed:
				_pressed_at = event.position
			elif _pressed_at.distance_to(event.position) < 5.0:
				_click(event.position)
	elif event is InputEventMouseMotion:
		if _dragging:
			_pan += event.relative
			_map.queue_redraw()
		else:
			var over := _landmark_at(event.position)
			if over != _hover:
				_hover = over
				_map.queue_redraw()


func _landmark_at(at: Vector2) -> Dictionary:
	var best := {}
	var best_d := 12.0
	for l in world.city.landmarks:
		if l.get("interior", false):
			continue
		var d := _to_map(l["pos"].x, l["pos"].z).distance_to(at)
		if d < best_d:
			best_d = d
			best = l
	return best


## Click a landmark to pick it, or anywhere else to drop a waypoint there.
func _click(at: Vector2) -> void:
	if subway_from != "":
		return
	var l := _landmark_at(at)
	if not l.is_empty():
		_pick(l)
		return
	var w := _from_map(at)
	_selected = {}
	world.waypoint = Vector3(w.x, maxf(0.5, Terrain.height_at(w.x, w.y) + 0.5) if world.city.kind == "metro" else 0.5, w.y)
	_refresh()


func _zoom_at(at: Vector2, f: float) -> void:
	var nz := clampf(_zoom * f, 1.0, 12.0)
	var k := nz / _zoom
	# Keep the point under the cursor still.
	_pan = (_pan - (at - _map.size * 0.5)) * k + (at - _map.size * 0.5)
	_zoom = nz
	if _zoom <= 1.0:
		_pan = Vector2.ZERO
	_map.queue_redraw()


## World -> map coordinates: fit the whole play area into the panel.
func _to_map(x: float, z: float) -> Vector2:
	var bounds := Rect2(-850, -850, 1700, 1700)
	if world.city.kind == "metro" and not world.city.islands.is_empty():
		bounds = Rect2(-4500, -2450, 8450, 7950)
	var span := maxf(bounds.size.x, bounds.size.y)
	var center := bounds.get_center()
	var s := minf(_map.size.x, _map.size.y) / span * _zoom
	return _map.size * 0.5 + _pan + (Vector2(x, z) - center) * s


func _from_map(at: Vector2) -> Vector2:
	var o := _to_map(0, 0)
	var s := _to_map(1, 0).x - o.x
	return (at - o) / s


func _rect(r: Rect2, color: Color) -> void:
	var a := _to_map(r.position.x, r.position.y)
	var b := _to_map(r.end.x, r.end.y)
	_map.draw_rect(Rect2(a, b - a), color)


func _shape(pts: PackedVector2Array, color: Color) -> void:
	var out := PackedVector2Array()
	for p in pts:
		out.append(_to_map(p.x, p.y))
	_map.draw_colored_polygon(out, color)


func _draw_map() -> void:
	if world == null:
		return
	_map.draw_rect(Rect2(Vector2.ZERO, _map.size), Color("#173a50"))
	var city: City = world.city
	var px := _to_map(1, 0).x - _to_map(0, 0).x      # screen pixels per metre
	if city.kind == "metro":
		var land := Terrain.map_rect()
		var a := _to_map(land.position.x, land.position.y)
		_map.draw_texture_rect(Terrain.map_texture(), Rect2(a, _to_map(land.end.x, land.end.y) - a), false)
		for road in Terrain.roads:
			var line := PackedVector2Array()
			for q in road["pts"]:
				line.append(_to_map(q.x, q.z))
			_map.draw_polyline(line, Color(0, 0, 0, 0.5), maxf(3.5, 20.0 * px), true)
			_map.draw_polyline(line, Color("#d9c27a"), maxf(1.8, 14.0 * px), true)
		for b in city.bridges:
			_rect(b.grow(3.0 / maxf(px, 0.01) * 0.3), Color("#d9c27a"))
	else:
		for isl in city.islands:
			_rect(isl["land"], Color(0.2, 0.24, 0.2))
	for isl in city.islands:
		if city.kind == "metro":
			var streets: Streets = isl["streets"]
			_shape(streets.outline, Color("#8d8f90"))
			for block in streets.pavements:
				_shape(block, Color("#4b5057"))
		else:
			_rect((isl["grid"] as Rect2).grow(8.0), Color("#8d8f90"))
	for e in city.extra_land:
		if str(e["name"]) not in ["Lian Yu", "National City Beach"]:
			_rect(e["rect"], Color("#6d6f6c"))
	for g in city.parks:
		_shape(g, Color("#5a7a42"))
	# Building footprints, lighter the taller they are.
	if px > 0.12:
		for b in city.buildings:
			var h: float = b["h"]
			_shape(City.footprint(b), Color("#6a7077").lerp(Color("#c9d0d8"), clampf(h / 160.0, 0.0, 1.0)))
	# Entrances, subways and street stops
	for room in Interiors.placed:
		if not Interiors.is_remote(room):
			var op := Interiors.outside_point(room)
			var q := _to_map(op.x, op.z)
			_map.draw_rect(Rect2(q - Vector2(4, 4), Vector2(8, 8)), Color("#3aa0ff"))
	for st in city.subways:
		var sp: Vector3 = st["pos"]
		var q := _to_map(sp.x, sp.z)
		_map.draw_rect(Rect2(q - Vector2(4, 4), Vector2(8, 8)), Color("#3aff6a"))
		_map.draw_rect(Rect2(q - Vector2(4, 4), Vector2(8, 8)), Color.WHITE, false, 1.0)
	if _zoom >= 2.5:
		var cols := {"food_cart": Color("#ffb070"), "vending": Color("#6ad0ff"), "atm": Color("#6ad0ff"), "phone_booth": Color("#3a6aff"),
			"hoop": Color("#e8601a"), "fountain": Color("#bfe8ff")}
		for pt in city.points:
			if cols.has(pt["kind"]):
				var pp: Vector3 = pt["pos"]
				_map.draw_circle(_to_map(pp.x, pp.z), 2.5, cols[pt["kind"]])
	if world.collectibles:
		for s2 in world.collectibles.remaining():
			var fp: Vector3 = s2["pos"]
			if Game.progress["discovered"].size() > 6:
				_map.draw_circle(_to_map(fp.x, fp.z), 3.0, Color("#ff4fd8"))
	for l in city.landmarks:
		if l.get("interior", false):
			continue
		var p: Vector3 = l["pos"]
		var known := _known(l)
		_map.draw_circle(_to_map(p.x, p.z), 4.0, Color("#ffd23a") if known else Color(0.6, 0.6, 0.6, 0.6))
		if l == _selected:
			_map.draw_arc(_to_map(p.x, p.z), 9.0, 0, TAU, 16, Color.WHITE, 2.0)
	if not world.events.active.is_empty():
		var ep: Vector3 = world.events.active["pos"]
		_map.draw_circle(_to_map(ep.x, ep.z), 7.0, Color("#ffd23a"))
	var mp: Vector3 = world.missions.target_pos()
	if mp != Vector3.INF:
		_map.draw_circle(_to_map(mp.x, mp.z), 7.0, Color("#ff6a4a"))
	var cp: Vector3 = world.char_missions.target_pos()
	if cp != Vector3.INF:
		_map.draw_circle(_to_map(cp.x, cp.z), 7.0, Color("#3ab8ff"))
	# Names: cities above their streets, country regions across the land.
	if city.kind == "metro":
		for reg in [["Mount Corvane", Vector2(-2950, -250)], ["The Scald", Vector2(2900, 150)], ["Reedwater", Vector2(-330, 2330)],
				["Lantern Keys", Vector2(-250, 4720)], ["Hollow Pines", Vector2(700, -1400)], ["The Flats", Vector2(2550, 2420)], ["Lian Yu", Vector2(-2900, -2180)]]:
			_name(str(reg[0]), _to_map(reg[1].x, reg[1].y), 14, Color("#e6e2cf"), false)
	for isl in city.islands:
		var g: Rect2 = isl["grid"]
		_name(str(isl["name"]).to_upper(), _to_map(g.get_center().x, g.position.y) - Vector2(0, 9), 15, Color.WHITE, true)
	if world.waypoint != Vector3.INF:
		var wp: Vector3 = world.waypoint
		_map.draw_circle(_to_map(wp.x, wp.z), 8.0, Color("#3affd0"))
	if world.player and is_instance_valid(world.player):
		var pp: Vector3 = world.player.global_position
		var s := _to_map(pp.x, pp.z)
		var f := Vector2(-sin(world.cam.yaw), -cos(world.cam.yaw))
		_map.draw_colored_polygon(PackedVector2Array([s + f * 12.0, s + f.rotated(2.5) * 8.0, s + f.rotated(-2.5) * 8.0]), Color.WHITE)
		_map.draw_polyline(PackedVector2Array([s + f * 12.0, s + f.rotated(2.5) * 8.0, s + f.rotated(-2.5) * 8.0, s + f * 12.0]), Color.BLACK, 1.5, true)
	if not _hover.is_empty():
		var hp: Vector3 = _hover["pos"]
		_name(str(_hover["name"]) if _known(_hover) else "Undiscovered  (%s)" % _hover.get("district", ""), _to_map(hp.x, hp.z) - Vector2(0, 14), 15, Color("#ffd23a"), true)


## Centred text sitting on `at`, on a dark plate when it has to stand out.
func _name(text: String, at: Vector2, size: int, color: Color, plate: bool) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at - Vector2(w * 0.5, 0)
	if plate:
		_map.draw_rect(Rect2(p - Vector2(6, size), Vector2(w + 12, size + 6)), Color(0.04, 0.06, 0.09, 0.82))
	else:
		_map.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.7))
	_map.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
