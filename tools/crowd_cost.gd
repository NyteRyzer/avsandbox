extends Node3D
## CPU cost of animating 40 walkers: built-in bodies, then rigged ones.
func _ready() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	for kind in ["built-in", "rig near", "rig spread"]:
		var ms := []
		for i in 40:
			var m := CharacterModel.new()
			add_child(m)
			var look := {"suit": "#446688", "accent": "#223344", "skin": "#c89070", "hair": "#201810", "extras": []}
			if kind != "built-in":
				look.merge({"rig": "male", "outfit": {"top": "#446688"}})
			m.build(look)
			m.position = Vector3(0, 0, -5.0 if kind == "rig near" else -5.0 - i * 2.0)
			ms.append(m)
		await get_tree().process_frame
		var times := []
		for f in 200:
			var t := Time.get_ticks_usec()
			for m in ms:
				m.animate(0.016, 1.5, true, false, 0.0, false)
			times.append(Time.get_ticks_usec() - t)
		times.sort()
		print("CPU %s: median %.2f ms, best %.2f ms per frame for 40" % [kind, times[100] / 1000.0, times[5] / 1000.0])
		for m in ms:
			m.free()
	get_tree().quit()
