extends Node
## Writes every city's streets as an SVG plan and checks how blocks fit:
##   godot --headless --path . res://tools/street_plan.tscn -- <output.svg>

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var svg := ""
	for k in City.DISTRICTS.size():
		var c: Vector2 = City.ISLAND_CENTERS[k]
		var st := Streets.for_city(k, c, City.N, City.landmark_cells(k))
		var off := Vector2(660 + (k % 3) * 1300, 660 + (k / 3) * 1300) - c
		svg += _poly(st.outline, off, "#8d8f90")
		var low := 9.0
		var sum := 0.0
		var worst_landmark := 9.0
		for j in st.n:
			for i in st.n:
				var mark := City.landmark_cells(k).has(Vector2i(i, j))
				svg += _poly(st.pavement(i, j), off, "#5a4a78" if mark else "#4b5057")
				var f := st.fit(i, j, false)
				var s: Vector2 = f["size"]
				low = minf(low, minf(s.x, s.y))
				sum += s.x * s.y
				if mark:
					worst_landmark = minf(worst_landmark, minf(s.x, s.y))
				var x := Vector2.from_angle(-f["yaw"])
				var y := Streets.right_of(x)
				var r := PackedVector2Array()
				for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					r.append(f["at"] + x * q.x * 32.0 * s.x + y * q.y * 32.0 * s.y)
				svg += _poly(r, off, "#a06a90" if mark else "#7d8890")
		svg += "<text x='%d' y='%d' font-size='50' fill='white'>%s</text>" % [c.x + off.x - 560, c.y + off.y - 590, City.DISTRICTS[k]]
		var closed := st.edges.filter(func(e): return not e["open"]).size()
		print("%-14s smallest fit %.2f  mean area %.2f  landmark fit %.2f  closed %d" % [City.DISTRICTS[k], low, sum / 196.0, worst_landmark, closed])
	print("laid out in %d ms" % (Time.get_ticks_msec() - t0))
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 3900 3900'><rect width='3900' height='3900' fill='#3a4a34'/>" + svg + "</svg>")
	f.close()
	get_tree().quit()


func _poly(p: PackedVector2Array, off: Vector2, col: String) -> String:
	var s := ""
	for q in p:
		s += "%.1f,%.1f " % [q.x + off.x, q.y + off.y]
	return "<polygon points='%s' fill='%s'/>" % [s, col]
