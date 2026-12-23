## Renders the original cast side by side: godot --path . res://tools/rig_lineup.tscn -- out.png
extends Node3D
func _ready():
	get_window().size = Vector2i(1600,900)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8fa3b5"); env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color=Color("#b8c4d8"); env.environment.ambient_light_energy=0.6; add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees=Vector3(-40,30,0); sun.light_energy=1.1; sun.shadow_enabled=true; add_child(sun)
	var cam := Camera3D.new(); cam.position=Vector3(0,1.25,6.2); cam.fov=45; add_child(cam); cam.look_at(Vector3(0,0.95,0))
	var L: Array = Game.roster.filter(func(c): return c["show"] == "Originals").map(func(c): return c["look"])
	var clips := ["Melee_Hook", "NinjaJump_Idle", "Sword_Regular_A", "OverhandThrow", "Slide", "Idle_FoldArms", "Zombie_Walk_Fwd", "Hit_Knockback"]
	if OS.get_cmdline_user_args().has("idle"):
		clips.fill("Idle")
		cam.fov = 41
	if OS.get_cmdline_user_args().has("street"):
		clips.fill("Walk")
		cam.fov = 41
		L = []
		for w in [{"shirt": ["#c8d4e0"], "trousers": ["#3a4460"], "shoes": ["#5a3a24"], "belt": ["#3a2416"]}, {"hoodie": ["#8a3a34"], "trousers": ["#33415c"], "shoes": ["#e8e4dc", "#c04030"]},
				{"tee": ["#d8a848"], "shorts": ["#6a6450"], "shoes": ["#404040"]}, {"under": ["#e8e4dc"], "jacket": ["#4a3222"], "trousers": ["#2c3a58"], "shoes": ["#2a1a12"], "belt": ["#1a1210"]},
				{"shirt": ["#e8d8dc"], "skirt": ["#3a4a66"], "shoes": ["#1a1a1e"]}, {"under": ["#c04858"], "coat": ["#b89868"], "tucked": ["#20222a"], "boots": ["#3a2418"]},
				{"tee": ["#58a088"], "trousers": ["#c8b890"], "shoes": ["#f0ece4"], "belt": ["#6a4a2a"]}, {"hoodie": ["#5a5a78"], "shorts": ["#2a2a34"], "shoes": ["#c8c8c8"]}]:
			L.append({"rig": "male" if L.size() < 4 else "female", "hair_style": ["short", "buzz", "curly", "slick", "long", "buns", "bob", "ponytail"][L.size()], "outfit": {"wear": w}})
	if OS.get_cmdline_user_args().has("close"):
		cam.fov = 21
		cam.position = Vector3(0.0, 1.35, 6.2)
		cam.look_at(Vector3(0.0, 1.2, 0))
	for i in L.size():
		var b := RigBody.new(); add_child(b); b.build(L[i]); b.position.x=(i-3.5)*1.0; b.rotation.y=0.25
		b.go(clips[i], 1.0, 0.0); b.player.seek(0.35,true); b.player.pause()
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]); get_tree().quit()
