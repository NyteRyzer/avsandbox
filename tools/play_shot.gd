extends SceneTree
## args: out_prefix character - the running game: HUD, a street fight, effects.
func _initialize() -> void:
	go()
func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + n + ".png")
func go() -> void:
	await process_frame
	root.size = Vector2i(1600, 900)
	var g = root.get_node("Game")
	g.settings["graphics"] = 1.0
	g.no_cinematics = true
	g.mode = "sandbox"
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 3: await process_frame
	main.title.queue_free()
	main._start_world(OS.get_cmdline_user_args()[1])
	var t := 0
	while main.world == null and t < 300:
		await process_frame
		t += 1
	var w = main.world
	w.day_night.hour = 13.0
	for i in 20: await process_frame
	await shot("hud")
	var p = w.player
	var fwd: Vector3 = p.forward()
	for k in 4:
		w.population.spawn_thug(p.global_position + fwd * 6.0 + Vector3(k * 1.6 - 2.4, 0.3, 0))
	for i in 25: await process_frame
	var at: Vector3 = p.global_position + fwd * 9.0 + Vector3.UP
	load("res://scripts/combat/abilities.gd").explode(w, at + fwd.cross(Vector3.UP) * 4.0, 3.0, 1.0, p)
	var fx = load("res://scripts/combat/fx.gd")
	fx.lightning(w, p.chest() + Vector3.UP, at + Vector3.UP, Color("#6ab8ff"), 0.9, 0.5, 8, 3)
	fx.ring(w, p.global_position + Vector3.UP * 0.2, Color("#ffd23a"), 5.0, 0.9)
	fx.line(w, p.chest() + Vector3.LEFT, at + Vector3.LEFT * 3.0, Color("#ff4030"), 0.12, 0.9)
	for i in 3: await process_frame
	await shot("fight")
	quit()
