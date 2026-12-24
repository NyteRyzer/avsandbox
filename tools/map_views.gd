extends Node
## Street and aerial views for checking the map:
##   godot --path . res://tools/map_views.tscn -- <output dir> [name,name]
## Besides the names below: air0..air8 looks down on a city, walk0..walk8 stands
## in one of its streets.
const VIEWS := {
	"state": [Vector3(-400, 5200, 6200), Vector3(-350, 0, 1300)],
	"mountain": [Vector3(-2180, 60, -300), Vector3(-2900, 90, -480)],
	"pass": [Vector3(-2950, 190, -250), Vector3(-3100, 90, -480)],
	"desert": [Vector3(2540, 30, 330), Vector3(2700, 30, -500)],
	"swamp": [Vector3(-470, 7, 2010), Vector3(-380, 0, 2250)],
	"farm": [Vector3(1500, 40, 1180), Vector3(1700, 0, 1600)],
	"keys": [Vector3(700, 70, 4300), Vector3(-200, 0, 4850)],
	"coast": [Vector3(-1100, 40, 2160), Vector3(-1500, 0, 2060)],
	"star": [Vector3(-1500, 190, -120), Vector3(-1440, 20, -500)],
	"corner": [Vector3(566, 3, -434), Vector3(610, 6, -500)],
	"park": [Vector3(700, 12, -400), Vector3(660, 0, -520)],
	"bay": [Vector3(-440, 160, 300), Vector3(-440, 0, -560)],
	"gotham": [Vector3(-1274, 4, 3500), Vector3(-1284, 7, 3400)],
	"town": [Vector3(-3680, 14, 1230), Vector3(-3640, 2, 1150)],
	"national": [Vector3(-1440, 6, 1520), Vector3(-1380, 6, 1420)],
	"smallville": [Vector3(2560, 12, 1500), Vector3(2600, 2, 1400)],
}

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	get_window().size = Vector2i(960, 540)
	Game.no_cinematics = true
	var w := World.new()
	var t0 := Time.get_ticks_msec()
	add_child(w)
	print("saved world in %d ms" % (Time.get_ticks_msec() - t0))
	w.population.enabled = false
	w.events.cooldown = 9999.0
	w.char_missions.enabled = false
	w.street_crime.enabled = false
	w.day_night.frozen = true
	w.day_night.hour = 15.0
	w.spawn_player("quillon", Vector3(560, 0.5, -440))
	w.player.visible = false
	w.player.set_physics_process(false)
	var cam := Camera3D.new()
	cam.far = 12000.0
	cam.fov = 65
	add_child(cam)
	for c in w.get_children():
		if c is CanvasLayer:
			c.visible = false
	for n in (args[1].split(",") if args.size() > 1 else PackedStringArray(VIEWS.keys())):
		var view: Array = VIEWS[n] if VIEWS.has(n) else _city_view(w.city, n)
		w.player.global_position = view[0]
		cam.global_position = view[0]
		cam.global_position.y = maxf(cam.global_position.y, Terrain.height_at(cam.global_position.x, cam.global_position.z) + (1.0 if n.begins_with("walk") else 9.0))
		cam.look_at(view[1])
		cam.make_current()
		cam.near = clampf(cam.global_position.y * 0.01, 0.08, 20.0)
		for i in 30:
			if w.city.facades:
				w.city.facades.update_around(cam.global_position)
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(args[0].path_join("map_%s.jpg" % n), 0.9)
		print("saved %s  draw calls %d  primitives %d" % [n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()


func _city_view(city: City, n: String) -> Array:
	var st: Streets = city.islands[int(n.right(1))]["streets"]
	if n.begins_with("air"):
		return [Vector3(st.centre.x + 120, 620, st.centre.y + 780), Vector3(st.centre.x, 0, st.centre.y + 60)]
	for j in range(9, 13):
		for i in range(8, 13):
			var e := st.v_edge(i, j)
			if st.edges[e]["open"]:
				var a := st.at(e, 60.0)
				var b := st.at(e, 0.0)
				return [Vector3(a[0].x + 2.0, 3.2, a[0].y), Vector3(b[0].x, 4.0, b[0].y)]
	return VIEWS["corner"]
