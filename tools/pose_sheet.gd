extends Node3D
## Characters acting. args: out.png id:mode,id:mode... where mode is idle, run, sprint, fly, hover or an action name.
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	get_window().size = Vector2i(1800, 1000)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8fa3b5")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#c8d0dc")
	env.environment.ambient_light_energy = 0.45
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 0.55
	add_child(sun)
	var list := a[1].split(",")
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 5.0
	cam.position = Vector3(0, -0.25, 12)
	add_child(cam)
	for i in list.size():
		var id := list[i].get_slice(":", 0)
		var mode := list[i].get_slice(":", 1)
		var m := CharacterModel.new()
		add_child(m)
		m.build(Game.by_id[id]["look"], id)
		m.position = Vector3((i % 6 - 2.5) * 1.48, 0.0 if i < 6 else -2.5, 0)
		m.rotation.y = PI + deg_to_rad(50)
		var speed: float = {"run": 7.0, "sprint": 25.0, "fly": 30.0}.get(mode, 0.0)
		var flying: bool = mode in ["fly", "hover"]
		for k in 30:
			m.animate(0.04, speed, not flying, flying, 0.0, false)
		if not mode in ["idle", "run", "sprint", "fly", "hover"]:
			m.play(mode, 0.5, i % 2)
			for k in 7:
				m.animate(0.045, 0.0, true, false, 0.0, false)
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[0])
	get_tree().quit()
