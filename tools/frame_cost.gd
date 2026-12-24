extends Node
## What a frame costs the processor in a busy street, and what the dearest
## parts of it are:  godot --headless --fixed-fps 60 --path . res://tools/frame_cost.tscn

var world: World


func _measure(what: String) -> void:
	for i in 10:
		await get_tree().process_frame
	var t := Time.get_ticks_usec()
	for i in 90:
		await get_tree().process_frame
	print("COST %-28s frame %5.1f ms  %d actors" % [what, (Time.get_ticks_usec() - t) / 90000.0,
		get_tree().get_nodes_in_group("actors").size()])


func _call_cost(what: String, times: int, f: Callable) -> void:
	var t := Time.get_ticks_usec()
	for i in times:
		f.call()
	print("CALL %-28s %7.3f ms" % [what, (Time.get_ticks_usec() - t) / 1000.0 / times])


func _off(nodes: Array, what: String) -> void:
	for n in nodes:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	await _measure("without " + what)
	for n in nodes:
		n.process_mode = Node.PROCESS_MODE_INHERIT


func _ready() -> void:
	Game.no_cinematics = true
	world = World.new()
	add_child(world)
	world.spawn_player("vibe")
	for i in 400:
		await get_tree().process_frame
	await _measure("everything")
	var npcs := get_tree().get_nodes_in_group("actors").filter(func(a) -> bool: return a != world.player)
	await _off(npcs, "people")
	await _off(get_tree().get_nodes_in_group("props"), "cars and props")
	await _off([world.hud], "hud")
	await _off([world.hud.minimap], "minimap")
	await _off([world.population], "population")
	await _measure("everything again")
	var a: Actor = npcs.filter(func(x) -> bool: return is_instance_valid(x))[0]
	var p := a.global_position
	var st: Streets = world.city.streets_near(p)
	_call_cost("nearest street", 200, func() -> void: st.nearest(Vector2(p.x, p.z)))
	_call_cost("buildings_near", 50, func() -> void: world.city.buildings_near(p, 150.0))
	_call_cost("hud._process", 20, func() -> void: world.hud._process(0.016))
	_call_cost("person physics", 50, func() -> void: a._physics_process(0.016))
	_call_cost("person status", 50, func() -> void: a._tick_status(0.016))
	_call_cost("person move", 50, func() -> void: a._move(0.016))
	_call_cost("person abilities", 50, func() -> void: a._abilities(0.016))
	_call_cost("person animate", 50, func() -> void: a.model.animate(0.016, 1.5, true, false, 0.0, false))
	_call_cost("person animate, close by", 50, func() -> void: a.model.animate(0.2, 1.5, true, false, 0.0, false))
	_call_cost("person brain", 50, func() -> void: if a.brain: a.brain.update(a, 0.016))
	_call_cost("world._process", 20, func() -> void: world._process(0.016))
	get_tree().quit()
