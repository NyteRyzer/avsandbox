extends Node
## Walks and drives the whole map looking for trouble, and prints a line for
## each problem it finds. Pick parts with arguments (default: all of them):
##   godot --headless --fixed-fps 60 --path . res://tools/tour.tscn -- rooms,streets,targets,life
## rooms    walks into every building from the street, and out again
## streets  looks for things standing in the lanes and holes in the ground
## targets  checks that everything you are sent to, or can use, can be reached
## life     watches the traffic and the crowds in every city

var world: World
var problems := 0


func _bad(s: String) -> void:
	problems += 1
	print("PROBLEM ", s)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var parts: Array = args[0].split(",") if args.size() > 0 else ["rooms", "streets", "targets", "life"]
	Game.no_cinematics = true
	world = World.new()
	add_child(world)
	world.spawn_player("vibe")
	world.events.enabled = false
	await _frames(5)
	for part in parts:
		print("TOUR ", part)
		await call("_" + str(part))
	print("TOUR DONE  %d problems" % problems)
	get_tree().quit()


func _hits(p: Vector3, size: Vector3, yaw := 0.0) -> Array:
	var shape := BoxShape3D.new()
	shape.size = size
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(Vector3.UP, yaw), p)
	q.collision_mask = Game.LAYER_WORLD
	return world.get_world_3d().direct_space_state.intersect_shape(q, 2)


func _ground(p: Vector3, from := 3.0) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * from, p + Vector3.DOWN * 30.0, Game.LAYER_WORLD)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return -INF if hit.is_empty() else float(hit["position"].y)


## Holds forward towards a point until close or out of time.
func _go(to: Vector3, seconds: float, near := 1.0) -> bool:
	Input.action_press("move_forward")
	var ok := false
	for i in int(seconds * 60.0):
		var d := to - world.player.global_position
		world.cam.yaw = atan2(-d.x, -d.z)
		if Vector2(d.x, d.z).length() < near:
			ok = true
			break
		await get_tree().physics_frame
	Input.action_release("move_forward")
	return ok


func _rooms() -> void:
	world.population.enabled = false
	world.clear_npcs()
	for id in Interiors.ORDER:
		if Interiors.is_remote(id):
			continue
		var z: float = Interiors.SIZES[id].z * 0.5
		var out := Interiors.to_world(id, Vector3(0, 0.5, z + (18.0 if id == "star_labs" else 7.0)))
		world.spawn_player("vibe", out)
		await _frames(10)
		var target: Vector3 = world.city.landmark("Inside " + Interiors.NAMES[id])["pos"]
		if not await _go(target, 14.0):
			_bad("%s: could not walk in, stopped at %s of the room" % [id, (world.player.global_position - Interiors.origin(id)).rotated(Vector3.UP, -float(Interiors.placed[id]["yaw"]))])
			continue
		await _frames(30)
		if world.inside != id:
			_bad("%s: standing inside but the game thinks '%s'" % [id, world.inside])
		# Turn on the spot: the camera must not end up inside a wall or see out.
		for k in 8:
			world.cam.yaw = k * TAU / 8.0
			await _frames(12)
			var eye: Vector3 = get_viewport().get_camera_3d().global_position
			var q := PhysicsRayQueryParameters3D.create(world.player.chest(), eye, Game.LAYER_WORLD)
			if not world.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				_bad("%s: the camera is behind a wall looking %d degrees (%s)" % [id, k * 45, eye - world.player.global_position])
		if not await _go(out, 14.0, 1.5):
			_bad("%s: could not walk back out" % id)
		await _frames(5)
		if world.inside != "" or not world._staff_here.is_empty():
			_bad("%s: outside, but the game thinks '%s' with %d staff" % [id, world.inside, world._staff_here.size()])
	world.population.enabled = true


func _streets() -> void:
	for isl in world.city.islands.size():
		var st: Streets = world.city.islands[isl]["streets"]
		var seen := {}
		var clear := 0
		for e in st.edges.size():
			if not st.edges[e]["open"]:
				continue
			for lane in [-3.6, 3.6]:
				var at := 10.0
				while at < float(st.edges[e]["length"]) - 10.0:
					var hit: Array = st.at(e, at)
					var d: Vector2 = hit[1]
					var p: Vector2 = hit[0] + Streets.right_of(d) * lane
					var g := _ground(Vector3(p.x, 0, p.y))
					if absf(g) > 0.4:
						seen["ground at %.1f" % g] = Vector2(p)
					elif not _hits(Vector3(p.x, 1.3, p.y), Vector3(2.0, 1.4, 4.2), atan2(d.x, d.y)).is_empty():
						seen["blocked near %s" % (p / 20.0).round()] = Vector2(p)
					else:
						clear += 1
					at += 4.0
		print("  %s: %d lane spots clear, %d not" % [City.DISTRICTS[isl], clear, seen.size()])
		for k in seen:
			_bad("%s street %s (%s)" % [City.DISTRICTS[isl], k, seen[k]])
		# Holes: every ten metres across the city there is something to stand on.
		var c: Vector2 = City.ISLAND_CENTERS[isl]
		var holes := 0
		var where := Vector2.ZERO
		for i in range(-57, 58):
			for j in range(-57, 58):
				var g2 := _ground(Vector3(c.x + i * 10.0, 0, c.y + j * 10.0), 400.0)
				if g2 < -0.6:
					holes += 1
					where = c + Vector2(i, j) * 10.0
		if holes > 0:
			_bad("%s: %d spots with no ground, e.g. %s" % [City.DISTRICTS[isl], holes, where])
		await _frames(1)


func _stuck_at(p: Vector3) -> bool:
	for k in 8:
		var a := k * TAU / 8.0
		var q := p + Vector3(sin(a), 0, cos(a)) * 1.6
		for up in [0.0, 0.7]:
			if _hits(q + Vector3.UP * (0.8 + up), Vector3(0.6, 1.3, 0.6)).is_empty():
				return false
	return true


func _targets() -> void:
	for d in world.city.doors:
		if _stuck_at(d["pos"]):
			_bad("'%s' (%s) is walled in at %s, %s" % [d["name"], d["interior"], d["pos"], world.city.district_at(d["pos"])])
	for l in world.city.landmarks:
		if _stuck_at(l["pos"]):
			_bad("landmark %s is walled in at %s" % [l["name"], l["pos"]])
	for m in Missions.MISSIONS:
		for s in m["steps"]:
			if s.has("at"):
				var p: Vector3 = world.missions._where(str(s["at"]))
				if not world.city.landmark(str(s["at"])).is_empty() and _stuck_at(p):
					_bad("mission %s sends you into a wall at %s (%s)" % [m["id"], s["at"], p])
	for s in world.collectibles.spots:
		if _stuck_at((s["pos"] as Vector3) - Vector3.UP * 0.8) or not _hits(s["pos"], Vector3.ONE * 0.5).is_empty():
			_bad("fragment %s is sealed in at %s (%s)" % [s["id"], s["pos"], world.city.district_at(s["pos"])])


func _life() -> void:
	world.population.enabled = true
	for isl in world.city.islands.size():
		var c: Vector2 = City.ISLAND_CENTERS[isl]
		world.clear_npcs()
		world.spawn_player("vibe", world.city.snap_to_road(Vector3(c.x + 90, 0, c.y + 50)) + Vector3(0, 0.5, 0))
		await _frames(60 * 20)
		var before := {}
		var cars := get_tree().get_nodes_in_group("props").filter(func(p) -> bool: return p is Prop and p.driving)
		var people: Array = get_tree().get_nodes_in_group("actors").filter(func(a) -> bool: return a != world.player and not a.dead)
		for n in cars + people:
			before[n] = n.global_position
		await _frames(60 * 8)
		var parked := 0
		var astray := 0
		var in_wall := 0
		var far := 0.0
		for car in cars:
			if not is_instance_valid(car) or not car.driving:
				continue
			var q := Vector2(car.global_position.x, car.global_position.z)
			parked += 1 if car.global_position.distance_to(before[car]) < 1.0 else 0
			var off: float = world.city.streets_near(car.global_position).nearest(q)["distance"]
			astray += 1 if off > 7.5 else 0
			in_wall += 1 if not _hits(car.global_position + Vector3.UP * 1.2, Vector3(1.4, 0.8, 3.0), car.rotation.y).is_empty() else 0
		var lost := 0
		var on_road := 0
		for a in people:
			if not is_instance_valid(a) or a.dead:
				continue
			if a.global_position.y < -1.0:
				lost += 1
			if world.city.streets_near(a.global_position).nearest(Vector2(a.global_position.x, a.global_position.z))["distance"] < 6.0:
				on_road += 1
		print("  %s: %d cars (%d still, %d off the road, %d in walls), %d people (%d in the road, %d fallen)" % [City.DISTRICTS[isl], cars.size(), parked, astray, in_wall, people.size(), on_road, lost])
		if cars.size() < 3:
			_bad("%s: hardly any traffic (%d)" % [City.DISTRICTS[isl], cars.size()])
		if parked > cars.size() / 2:
			_bad("%s: traffic is jammed (%d of %d)" % [City.DISTRICTS[isl], parked, cars.size()])
		if astray + in_wall + lost > 0:
			_bad("%s: %d cars off the road, %d in walls, %d people fallen" % [City.DISTRICTS[isl], astray, in_wall, lost])
