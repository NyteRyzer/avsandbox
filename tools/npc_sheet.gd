extends Node3D
## args: out.png  - pedestrians, police and gang members as the city spawns them.
func _ready() -> void:
	get_window().size = Vector2i(1800, 1000)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8fa3b5")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#c8d0dc")
	env.environment.ambient_light_energy = 0.5
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 0.6
	add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 6.9
	cam.position = Vector3(0, -1.3, 12)
	add_child(cam)
	var pop := Population.new()
	for i in 30:
		var d: Dictionary = pop.civilian_def() if i < 10 else (pop.police_def() if i < 16 else (pop.thug_def(i) if i < 28 else (pop.wraith_def() if i == 28 else pop.shadow_demon_def())))
		var m := CharacterModel.new()
		add_child(m)
		m.build(d["look"], d["id"])
		m.position = Vector3((i % 10 - 4.5) * 1.22, -2.3 * (i / 10), 0)
		m.rotation.y = PI + 0.35
		for k in 12:
			m.animate(0.1, 0.0, true, false, 0.0, false)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
