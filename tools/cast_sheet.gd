extends Node3D
## args: out.png id,id,... [yaw] [fov]
func _ready():
	var a := OS.get_cmdline_user_args()
	get_window().size = Vector2i(1800,1000)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8fa3b5"); env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color=Color("#c8d0dc"); env.environment.ambient_light_energy=0.45
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES; add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees=Vector3(-40,30,0); sun.light_energy=0.55; sun.shadow_enabled=true; add_child(sun)
	var ids := a[1].split(",")
	var per := int(a[4]) if a.size() > 4 else 8
	var rows := int(ceil(ids.size() / float(per)))
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 2.35 * rows; cam.position=Vector3(0,1.05 - (rows-1)*1.15,12); add_child(cam)
	for i in ids.size():
		var m := CharacterModel.new(); add_child(m); m.build(Game.by_id[ids[i]]["look"], ids[i])
		m.position = Vector3((i % per - (per-1)/2.0) * 4.1 / per * rows * 1.02, -2.3 * (i / per), 0)
		m.rotation.y = PI + deg_to_rad(float(a[2]) if a.size() > 2 else 20.0)
		for k in 6: m.animate(0.1, 0.0, true, false, 0.0, false)
	for i in 5: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[0]); get_tree().quit()
