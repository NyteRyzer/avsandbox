extends Node
## Kit furniture indoors: godot --path . res://tools/kit_rooms.tscn -- out_prefix
func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	Game.no_cinematics = true
	var w := World.new()
	add_child(w)
	w.population.enabled = false
	w.events.cooldown = 9999.0
	for c in w.get_children():
		if c is CanvasLayer:
			c.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 65
	for shot in [["star_labs", Vector3(6, 2.6, 6), Vector3(-6, 0.8, -10)], ["waverider", Vector3(-1, 2.6, 26), Vector3(9, 0.8, 33)]]:
		w.spawn_player("quillon", Interiors.to_world(shot[0], shot[1] + Vector3(0, -2, 2)))
		w.player.visible = false
		for i in 20:
			await get_tree().physics_frame
		cam.global_position = Interiors.to_world(shot[0], shot[1])
		cam.look_at(Interiors.to_world(shot[0], shot[2]))
		cam.make_current()
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + shot[0] + ".png")
	get_tree().quit()
