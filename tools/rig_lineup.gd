## Renders the original cast side by side: godot --path . res://tools/rig_lineup.tscn -- out.png
extends Node3D
func _ready():
	get_window().size = Vector2i(1600,900)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8fa3b5"); env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color=Color("#b8c4d8"); env.environment.ambient_light_energy=0.6; add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees=Vector3(-40,30,0); sun.light_energy=1.1; sun.shadow_enabled=true; add_child(sun)
	var cam := Camera3D.new(); cam.position=Vector3(0,1.25,6.2); cam.fov=45; add_child(cam); cam.look_at(Vector3(0,0.95,0))
	var L: Array = Game.roster.filter(func(c): return c["show"] == "Originals").map(func(c): return c["look"])
	var clips := ["Idle", "Sprint", "Sword_Idle", "Jump", "Punch_Jab", "Spell_Simple_Shoot", "Walk", "Spell_Simple_Idle"]
	for i in L.size():
		var b := RigBody.new(); add_child(b); b.build(L[i]); b.position.x=(i-3.5)*1.0; b.rotation.y=0.25
		b.go(clips[i]); b.player.seek(0.35,true); b.player.pause()
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]); get_tree().quit()
