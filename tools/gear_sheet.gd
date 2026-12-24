extends Node3D
## args: out.png - every weapon and gadget, close up.
func _ready() -> void:
	get_window().size = Vector2i(1800, 1000)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.sky = sky
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8fa3b5")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 0.8
	add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.6
	cam.position = Vector3(0, 0, 6)
	add_child(cam)
	var kinds := ["bow", "katana", "sword", "scimitar", "dagger", "cicada_dagger", "staff", "cosmic_staff", "weather_wand", "mace", "cold_gun", "heat_gun", "shield", "boomerang", "heavy_claws", "ring", "crossbow", "gauntlet", "quiver", "arrow", "batarang"]
	var zoom := {"dagger": 1.6, "cicada_dagger": 1.4, "cold_gun": 1.9, "heat_gun": 1.8, "ring": 8.0, "heavy_claws": 2.2, "gauntlet": 2.6, "boomerang": 1.8, "batarang": 2.2, "quiver": 1.3, "crossbow": 1.5, "weather_wand": 1.3, "staff": 0.6, "cosmic_staff": 0.45, "shield": 1.1, "arrow": 1.1}
	for i in kinds.size():
		var mb := MeshBuilder.new()
		var glow := MeshBuilder.new()
		match kinds[i]:
			"quiver": Gear.quiver(mb, Transform3D(), Color("#3a2a1a"))
			"arrow": Gear.arrow(mb, Transform3D(), Color("#1c1c1e"), Gear.STEEL)
			"batarang": Gear.batarang(mb, Transform3D(), Color("#1c1c1e"))
			_: Gear.build(kinds[i], mb, glow, Transform3D(), {"accent": "#a01a20"})
		var n := Node3D.new()
		add_child(n)
		n.position = Vector3((i % 7 - 3) * 0.9, 1.1 - 1.15 * (i / 7), 0)
		n.scale = Vector3.ONE * float(zoom.get(kinds[i], 0.85))
		n.rotation = Vector3(0.0, PI * 0.5 - 0.35, 0.0) if not kinds[i] in ["staff", "cosmic_staff", "gauntlet", "quiver", "ring", "heavy_claws"] else Vector3(0.2, PI - 0.4, 0.5)
		if kinds[i] in ["boomerang", "batarang"]:
			n.rotation = Vector3(1.1, 0.3, 0)
		mb.make_instance(n, "gear")
		glow.make_instance(n, "glow")
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
