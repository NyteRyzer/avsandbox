extends Node
## Pedestrians in the live city: godot --path . res://tools/rig_street.tscn -- out.png
func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	Game.no_cinematics = true
	var w := World.new()
	add_child(w)
	w.population.enabled = false
	w.events.cooldown = 9999.0
	w.char_missions.enabled = false
	w.street_crime.enabled = false
	w.day_night.frozen = true
	w.day_night.hour = 14.0
	w.spawn_player("flash", Vector3(560, 0.5, -440))
	w.player.visible = false
	for i in 14:
		w.population.spawn_civilian(Vector3(552 + (i % 5) * 3.2, 0.5, -450 - (i / 5) * 4.0))
	for i in 100:
		await get_tree().physics_frame
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 50
	cam.global_position = Vector3(559, 2.0, -441)
	cam.look_at(Vector3(559, 1.2, -455))
	cam.make_current()
	for c in w.get_children():
		if c is CanvasLayer:
			c.visible = false
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()
