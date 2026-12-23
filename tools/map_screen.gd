extends Node
func _ready():
	get_window().size = Vector2i(1280,720)
	Game.no_cinematics = true
	var w := World.new(); add_child(w)
	w.population.enabled=false
	w.spawn_player("quillon", Vector3(560,0.5,-440))
	for i in 5: await get_tree().process_frame
	var wm = w.find_children("*","WorldMap",true,false)
	for c in w.get_children():
		if c is WorldMap: wm=[c]
	var m = wm[0]; m.open()
	for k in 2:
		if k==1: m._zoom_at(m._map.size*0.5, 5.0); 
		for i in 4: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]+"screen%d.png"%k)
	get_tree().quit()
