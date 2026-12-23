## Renders six outfits side by side: godot --path . res://tools/rig_lineup.tscn -- out.png
extends Node3D
func _ready():
	get_window().size = Vector2i(1600,900)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#8fa3b5"); env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color=Color("#b8c4d8"); env.environment.ambient_light_energy=0.6; add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees=Vector3(-40,30,0); sun.light_energy=1.1; sun.shadow_enabled=true; add_child(sun)
	var cam := Camera3D.new(); cam.position=Vector3(0,1.25,5.6); cam.fov=45; add_child(cam); cam.look_at(Vector3(0,0.95,0))
	var L=[
	{"rig":"male","skin":"#8a5a3c","hair":"#1a1210","hair_style":"buzz","outfit":{"top":"#8c2f1c","accent":"#e8913a","pants":"#2b2320","boots":"#8c2f1c","gloves":"#2b2320","belt":"#ffd08a","glove":0.4,"boot_h":0.42,"pattern":2,"emblem":1,"mask":1.0,"glow":0.6}},
	{"rig":"female","skin":"#e0ac86","hair":"#123a44","hair_style":"long","outfit":{"top":"#0f5a66","accent":"#b9e6dc","pants":"#0f5a66","boots":"#0a2f38","gloves":"#0a2f38","belt":"#b9e6dc","glove":0.45,"boot_h":0.46,"pattern":1,"emblem":3}},
	{"rig":"male","skin":"#e6b998","hair":"#6b4a2a","hair_style":"short","facial":"beard","outfit":{"top":"#5c4a78","accent":"#c9a64a","pants":"#2a2438","boots":"#c9a64a","gloves":"#c9a64a","belt":"#c9a64a","glove":0.3,"boot_h":0.4,"pattern":3,"emblem":2}},
	{"rig":"female","skin":"#a8714e","hair":"#1a1210","hair_style":"buns","outfit":{"top":"#c8b03a","accent":"#2c2c30","pants":"#2c2c30","boots":"#c8b03a","gloves":"#2c2c30","belt":"#f2ead0","glove":0.5,"boot_h":0.5,"pattern":4,"emblem":4,"mask":1.0}},
	{"rig":"male","skin":"#d8a27c","hair":"#2a1c12","outfit":{"top":"#4a6a8a","accent":"#e8e4da","pants":"#30343c","boots":"#3a2a20","belt":"#2a1c14","sleeve":0.42,"loose":0.012}},
	{"rig":"female","skin":"#f0c8a8","hair":"#a8743a","hair_style":"long","outfit":{"top":"#7a3a4a","accent":"#e8e4da","pants":"#26324a","boots":"#e8e4da","belt":"#26324a","sleeve":1.0,"loose":0.009,"pattern":5}}]
	var clips=["Idle","Sprint","Spell_Simple_Shoot","Punch_Cross","Walk","Idle_Talking"]
	for i in L.size():
		var b := RigBody.new(); add_child(b); b.build(L[i]); b.position.x=(i-2.5)*0.95; b.rotation.y=0.25
		b.go(clips[i]); b.player.seek(0.35,true); b.player.pause()
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]); get_tree().quit()
