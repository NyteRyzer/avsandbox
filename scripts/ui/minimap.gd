class_name Minimap
extends Control
## Camera-aligned radar: nearby buildings, people (red = hostile, blue =
## allies, grey = civilians), the active event and the player.

var world
var meters := 130.0


func _ready() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(230, 230)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color(0.03, 0.05, 0.09, 0.8))
	if world == null or world.player == null or not is_instance_valid(world.player):
		return
	var player: Actor = world.player
	var p := player.global_position
	var yaw: float = world.cam.yaw
	var right := Vector2(cos(yaw), -sin(yaw))
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var center := size * 0.5
	var k := size.x * 0.5 / meters
	var to_screen := func(wx: float, wz: float) -> Vector2:
		var rel := Vector2(wx - p.x, wz - p.z)
		return center + Vector2(rel.dot(right), -rel.dot(fwd)) * k

	var quad := func(r: Rect2) -> PackedVector2Array:
		return PackedVector2Array([to_screen.call(r.position.x, r.position.y), to_screen.call(r.end.x, r.position.y),
			to_screen.call(r.end.x, r.end.y), to_screen.call(r.position.x, r.end.y)])
	var here := Rect2(p.x - meters * 1.5, p.z - meters * 1.5, meters * 3.0, meters * 3.0)
	if world.city.kind == "metro":
		# The land from above, then roads, blocks and parks.
		draw_polygon(quad.call(Terrain.map_rect()), PackedColorArray([Color.WHITE]), PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), Terrain.map_texture())
		for road in Terrain.roads:
			var line := PackedVector2Array()
			var pts: PackedVector3Array = road["pts"]
			for i in range(0, pts.size(), 3):
				if here.has_point(Vector2(pts[i].x, pts[i].z)):
					line.append(to_screen.call(pts[i].x, pts[i].z))
				elif line.size() > 1:
					draw_polyline(line, Color("#8b8f94"), 14.0 * k, true)
					line.clear()
				else:
					line.clear()
			if line.size() > 1:
				draw_polyline(line, Color("#8b8f94"), 14.0 * k, true)
		for b in world.city.bridges:
			if here.intersects(b):
				draw_colored_polygon(quad.call(b), Color("#8b8f94"))
		for isl in world.city.islands:
			var grid: Rect2 = isl["grid"].grow(City.ROAD * 0.5)
			if not here.intersects(grid):
				continue
			draw_colored_polygon(quad.call(grid), Color("#6f747a"))
			var lo: Vector2 = ((here.position - isl["grid"].position) / City.CELL).floor().max(Vector2.ZERO)
			var hi: Vector2 = ((here.end - isl["grid"].position) / City.CELL).ceil().min(Vector2(City.N, City.N))
			for i in range(int(lo.x), int(hi.x)):
				for j in range(int(lo.y), int(hi.y)):
					draw_colored_polygon(quad.call(world.city._block_rect(isl["center"], i, j)), Color("#34383e"))
		for g in world.city.parks:
			if here.intersects(g):
				draw_colored_polygon(quad.call(g), Color("#4a6238"))
	else:
		for isl in world.city.islands:
			draw_colored_polygon(quad.call(isl["land"]), Color(0.12, 0.13, 0.15, 0.9))
	for b in world.city.buildings_near(p, meters * 1.5):
		var h: float = b["h"]
		var shade := clampf(0.36 + h / 400.0, 0.36, 0.68)
		draw_colored_polygon(quad.call(b["rect"]), Color(shade, shade + 0.02, shade + 0.05) if h >= 0.0 else Color(0.4, 0.7, 0.9, 0.6))
	for a in world.get_tree().get_nodes_in_group("actors"):
		if a == player or a.dead:
			continue
		var s: Vector2 = to_screen.call(a.global_position.x, a.global_position.z)
		if not rect.has_point(s):
			continue
		var col := Color(0.75, 0.75, 0.75, 0.8)
		var radius := 2.5
		if a.is_ally_of_player():
			col = Color("#5fa8ff")
			radius = 4.0
		elif a.is_hostile_to(player) or player.is_hostile_to(a):
			col = Color("#ff4848")
			radius = 3.5
		elif a.team == "police":
			col = Color("#8ab4ff")
		elif a.team != "civilian":
			col = Color("#ffd27a")
			radius = 3.0
		if a.def.get("id", "") not in ["civilian", "police", "thug"]:
			radius += 1.5
		draw_circle(s, radius, col)
	if not world.events.active.is_empty():
		var ep: Vector3 = world.events.active["pos"]
		var s: Vector2 = to_screen.call(ep.x, ep.z)
		var clamped := center + (s - center).limit_length(size.x * 0.5 - 10.0)
		draw_circle(clamped, 7.0, Color("#ffd23a"))
		draw_circle(clamped, 4.0, Color("#1a1a1a"))
	if world.waypoint != Vector3.INF:
		var ws: Vector2 = to_screen.call(world.waypoint.x, world.waypoint.z)
		draw_circle(center + (ws - center).limit_length(size.x * 0.5 - 10.0), 6.0, Color("#3affd0"))
	var rp: Vector3 = world.race.target_pos()
	if rp != Vector3.INF:
		var s2: Vector2 = to_screen.call(rp.x, rp.z)
		draw_circle(center + (s2 - center).limit_length(size.x * 0.5 - 10.0), 7.0, Color("#3affd0"))
	var mp: Vector3 = world.missions.target_pos()
	if mp != Vector3.INF:
		var s: Vector2 = to_screen.call(mp.x, mp.z)
		var clamped := center + (s - center).limit_length(size.x * 0.5 - 10.0)
		draw_circle(clamped, 8.0, Color("#ff6a4a"))
		draw_circle(clamped, 3.5, Color("#ffffff"))
	for st in world.city.subways:
		var sp: Vector3 = st["pos"]
		var q: Vector2 = to_screen.call(sp.x, sp.z)
		if q.distance_to(center) < size.x * 0.5 - 6.0:
			draw_rect(Rect2(q - Vector2(3.5, 3.5), Vector2(7, 7)), Color("#3aff6a"))
	for pt in world.city.points:
		var pp: Vector3 = pt["pos"]
		var q2: Vector2 = to_screen.call(pp.x, pp.z)
		if q2.distance_to(center) < size.x * 0.5 - 6.0 and pt["kind"] != "subway":
			draw_circle(q2, 2.0, Color("#ffd27a"))
	# Most Wanted (magenta diamond) and supply drops (green square).
	for pair in [[world.side_jobs.bounty_pos(), Color("#ff5ad0")], [world.side_jobs.drop_pos(), Color("#7aff7a")]]:
		var wp: Vector3 = pair[0]
		if wp != Vector3.INF:
			var q3: Vector2 = center + (to_screen.call(wp.x, wp.z) - center).limit_length(size.x * 0.5 - 10.0)
			draw_colored_polygon(PackedVector2Array([q3 + Vector2(0, -7), q3 + Vector2(7, 0), q3 + Vector2(0, 7), q3 + Vector2(-7, 0)]), pair[1])
	# Someone nearby asking for a hand
	var owner_npc: Actor = world.side_jobs.owner_npc if is_instance_valid(world.side_jobs.owner_npc) else null
	if owner_npc:
		var s5: Vector2 = to_screen.call(owner_npc.global_position.x, owner_npc.global_position.z)
		draw_circle(center + (s5 - center).limit_length(size.x * 0.5 - 10.0), 5.5, Color("#7aff8a"))
	var mg: Vector3 = world.street_crime.target_pos()
	if mg != Vector3.INF:
		var s4: Vector2 = to_screen.call(mg.x, mg.z)
		draw_circle(center + (s4 - center).limit_length(size.x * 0.5 - 10.0), 6.0, Color("#ffb070"))
	var cp: Vector3 = world.char_missions.target_pos()
	if cp != Vector3.INF:
		var s3: Vector2 = to_screen.call(cp.x, cp.z)
		var cl := center + (s3 - center).limit_length(size.x * 0.5 - 10.0)
		draw_circle(cl, 8.0, Color("#3ab8ff"))
		draw_circle(cl, 3.5, Color("#ffffff"))
	# Player arrow (always points up: the map rotates with the camera).
	var facing: float = -(player.rotation.y - yaw)
	var tip := Vector2(0, -9).rotated(facing)
	var l := Vector2(-6, 6).rotated(facing)
	var rr := Vector2(6, 6).rotated(facing)
	draw_colored_polygon(PackedVector2Array([center + tip, center + rr, center + l]), Color.WHITE)
	# Frame and compass
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.18), false, 2.0)
	draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), Color(0, 0, 0, 0.5), false, 1.0)
	var north: Vector2 = (to_screen.call(p.x, p.z - 100.0) - center).normalized()
	var np := center + north * (size.x * 0.5 - 12.0)
	np = np.clamp(Vector2(10, 12), size - Vector2(10, 4))
	draw_circle(np, 9.0, Color(0.05, 0.06, 0.1, 0.9))
	draw_string(ThemeDB.fallback_font, np + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.ACCENT)
	draw_rect(rect, Color(1, 1, 1, 0.15), false, 2.0)
