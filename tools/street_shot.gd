extends Node3D
## args: out_prefix night(0..1) - three views of the city without the game round it.
func _ready() -> void:
	get_window().size = Vector2i(1600, 900)
	var args := OS.get_cmdline_user_args()
	var night := float(args[1])
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.sky = sky
	env.environment.background_mode = Environment.BG_SKY
	env.environment.background_energy_multiplier = 1.0 - 0.95 * night
	env.environment.ambient_light_energy = 1.0 - 0.6 * night
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 38, 0)
	sun.light_energy = 1.1 * (1.0 - 0.93 * night)
	sun.shadow_enabled = true
	add_child(sun)
	var city := City.new()
	add_child(city)
	city.generate()
	city.set_night(night)
	var cam := Camera3D.new()
	cam.far = 4000.0
	add_child(cam)
	var places := [1, 7, 6, 0]
	for k in places.size():
		var c: Vector3 = city.nearest_road_point(city.district_center(places[k]) + Vector3(70, 0, 40))
		for i in 25:
			city.facades.update_around(c)
		cam.position = c + Vector3(0, 2.2 if k < 3 else 60.0, 0)
		var best := Vector3.FORWARD
		var clear := -1.0
		await get_tree().physics_frame
		for a in 24:       # look down the longest street
			var d := Vector3(cos(a * TAU / 24.0), 0, sin(a * TAU / 24.0))
			var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(c + Vector3.UP * 2.0, c + Vector3.UP * 2.0 + d * 300.0))
			var far: float = 300.0 if hit.is_empty() else c.distance_to(hit["position"])
			if far > clear:
				clear = far
				best = d
		cam.look_at(cam.position + best.rotated(Vector3.UP, 0.35) * 10.0 + Vector3.UP * (2.2 if k < 3 else -2.5))
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0] + str(k) + ".png")
	get_tree().quit()
