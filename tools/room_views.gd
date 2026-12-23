extends Node
## Looks inside S.T.A.R. Labs and the Waverider:
##   godot --path . res://tools/room_views.tscn -- <output dir>
const VIEWS := {
	"labs_front": ["star_labs", Vector3(0, 2.2, 8), Vector3(0, 1.8, -8)],
	"labs_desk": ["star_labs", Vector3(4.6, 2.6, -1.0), Vector3(-3, 1.6, -9)],
	"ship_bridge": ["waverider", Vector3(0, 3.0, -12.5), Vector3(0, 1.8, -30)],
	"jitters": ["jitters", Vector3(0, 2.4, 4), Vector3(0, 1.4, -4)],
	"ccpd": ["ccpd", Vector3(0, 2.6, 6), Vector3(0, 1.4, -6)],
	"ship_hall": ["waverider", Vector3(0, 2.4, 13), Vector3(0, 2.4, -10)],
}

func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	Game.no_cinematics = true
	var w := World.new()
	add_child(w)
	w.population.enabled = false
	w.spawn_player("quillon", Vector3(560, 0.5, -440))
	for c in w.get_children():
		if c is CanvasLayer:
			c.visible = false
	var cam := Camera3D.new()
	cam.fov = 80
	add_child(cam)
	w.events.cooldown = 9999.0
	w.char_missions.enabled = false
	w.street_crime.enabled = false
	w.player.set_physics_process(false)
	var args := OS.get_cmdline_user_args()
	for n in (args[1].split(",") if args.size() > 1 else PackedStringArray(VIEWS.keys())):
		var v: Array = VIEWS[n]
		w.player.global_position = Interiors.to_world(v[0], v[1])
		cam.global_position = Interiors.to_world(v[0], v[1])
		cam.look_at(Interiors.to_world(v[0], v[2]))
		cam.make_current()
		w.player.visible = false
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(args[0].path_join("map_%s.jpg" % n), 0.9)
		print("saved ", n)
	get_tree().quit()
