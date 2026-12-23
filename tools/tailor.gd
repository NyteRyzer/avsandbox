extends SceneTree
## Cuts the wardrobe to fit the two base bodies and saves it in models/clothes:
##   godot --headless --path . -s res://tools/tailor.gd [-- only=jacket,boots]
## A garment is a copy of the body surface, relaxed until the muscles are gone,
## lifted off the skin, folded, cut to a pattern and given hems. Skirts, capes
## and shoes are built from rings. All are skinned like the body beneath them.
## CUSTOM0 = rest position + part (0 cloth, 1 trim, 2 metal, 3 sole, 4 lining).
## UV.x = distance to the nearest edge, for stitching.

const OUT := "res://models/clothes/"

var sex := ""
var m := {}                      # RigBody.MEASURE for this body
# the body, welded
var bp := PackedVector3Array()
var bn := PackedVector3Array()
var bw: Array = []               # {bone: weight}
var bt := PackedInt32Array()


## A piece of clothing being made.
class Cloth:
	var p := PackedVector3Array()     # shape
	var r := PackedVector3Array()     # rest position on the body
	var n := PackedVector3Array()
	var w: Array = []
	var t := PackedInt32Array()
	var part := PackedInt32Array()    # per triangle
	var edge := PackedFloat32Array()

	func add(pos: Vector3, rest: Vector3, nor: Vector3, wt: Dictionary) -> int:
		p.append(pos)
		r.append(rest)
		n.append(nor)
		w.append(wt)
		return p.size() - 1

	func tri(a: int, b: int, c: int, id := 0) -> void:
		t.append_array([a, b, c])
		part.append(id)

	func copy() -> Cloth:
		var c := Cloth.new()
		c.p = p.duplicate(); c.r = r.duplicate(); c.n = n.duplicate()
		c.w = w.duplicate(); c.t = t.duplicate(); c.part = part.duplicate()
		return c

	func append(o: Cloth) -> void:
		measure()
		o.measure()
		var base := p.size()
		p.append_array(o.p); r.append_array(o.r); n.append_array(o.n)
		w.append_array(o.w); edge.append_array(o.edge)
		for i in o.t:
			t.append(i + base)
		part.append_array(o.part)

	func normals() -> void:
		n.fill(Vector3.ZERO)
		n.resize(p.size())
		for k in range(0, t.size(), 3):
			var f := (p[t[k + 2]] - p[t[k]]).cross(p[t[k + 1]] - p[t[k]])
			for q in 3:
				n[t[k + q]] += f
		for i in n.size():
			n[i] = n[i].normalized()

	## Directed edges that only one triangle uses.
	func border() -> Array:
		var seen := {}
		for k in range(0, t.size(), 3):
			for q in 3:
				seen[Vector2i(t[k + q], t[k + (q + 1) % 3])] = true
		return seen.keys().filter(func(e: Vector2i) -> bool: return not seen.has(Vector2i(e.y, e.x)))

	func measure() -> void:
		if edge.size() == p.size():
			return
		edge.resize(p.size())
		var on := {}
		for e in border():
			on[e.x] = true
			on[e.y] = true
		var pts := PackedVector3Array()
		for i in on:
			pts.append(p[i])
		for i in p.size():
			var best := 0.1
			if on.has(i):
				best = 0.0
			else:
				for q in pts:
					best = minf(best, p[i].distance_to(q))
			edge[i] = best

	## Turns the edges in toward the body so the cloth has thickness.
	func hem(depth: float) -> void:
		measure()
		var inner := {}
		for e in border():
			for i in [e.x, e.y]:
				if not inner.has(i):
					inner[i] = add(p[i] - n[i] * depth, r[i], n[i], w[i])
					edge.append(0.0)
			tri(e.y, e.x, inner[e.x], 0)
			tri(e.y, inner[e.x], inner[e.y], 0)

	func _mix(a: int, b: int, k: float) -> int:
		var wt := {}
		for i in w[a]:
			wt[i] = w[a][i] * (1.0 - k)
		for i in w[b]:
			wt[i] = wt.get(i, 0.0) + w[b][i] * k
		return add(p[a].lerp(p[b], k), r[a].lerp(r[b], k), n[a].lerp(n[b], k).normalized(), wt)

	## Cuts along f = 0 (measured on the rest position) and keeps f > 0.
	func cut(f: Callable) -> void:
		var v := PackedFloat32Array()
		for q in r:
			v.append(f.call(q))
		var nt := PackedInt32Array()
		var np := PackedInt32Array()
		var made := {}
		for k in range(0, t.size(), 3):
			var poly: Array = []
			for q in 3:
				var a := t[k + q]
				var b := t[k + (q + 1) % 3]
				if v[a] > 0.0:
					poly.append(a)
				if (v[a] > 0.0) != (v[b] > 0.0):
					var key := Vector2i(mini(a, b), maxi(a, b))
					if not made.has(key):
						made[key] = _mix(key.x, key.y, clampf(v[key.x] / (v[key.x] - v[key.y]), 0.001, 0.999))
					poly.append(made[key])
			for q in range(1, poly.size() - 1):
				nt.append_array([poly[0], poly[q], poly[q + 1]])
				np.append(part[k / 3])
		t = nt
		part = np
		tidy()

	func subdivide() -> void:
		var made := {}
		var nt := PackedInt32Array()
		var np := PackedInt32Array()
		for k in range(0, t.size(), 3):
			var mid: Array = []
			for q in 3:
				var key := Vector2i(mini(t[k + q], t[k + (q + 1) % 3]), maxi(t[k + q], t[k + (q + 1) % 3]))
				if not made.has(key):
					made[key] = _mix(key.x, key.y, 0.5)
				mid.append(made[key])
			nt.append_array([t[k], mid[0], mid[2], mid[0], t[k + 1], mid[1], mid[2], mid[1], t[k + 2], mid[0], mid[1], mid[2]])
			for q in 4:
				np.append(part[k / 3])
		t = nt
		part = np

	## Drops unused points.
	func tidy() -> void:
		var o := Cloth.new()
		var at := {}
		for i in t:
			if not at.has(i):
				at[i] = o.add(p[i], r[i], n[i], w[i])
			o.t.append(at[i])
		p = o.p; r = o.r; n = o.n; w = o.w; t = o.t
		edge = PackedFloat32Array()

	func neighbours() -> Array:
		var out: Array = []
		out.resize(p.size())
		for i in p.size():
			out[i] = {}
		for k in range(0, t.size(), 3):
			for q in 3:
				out[t[k + q]][t[k + (q + 1) % 3]] = true
				out[t[k + (q + 1) % 3]][t[k + q]] = true
		return out


func _init() -> void:
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.trim_prefix("only=").split(",")
	DirAccess.make_dir_recursive_absolute(OUT)
	for s in ["male", "female"]:
		sex = s
		m = RigBody.MEASURE[s]
		_load_body()
		for g in _patterns():
			if only.is_empty() or only.has(g):
				_save(g, _patterns()[g].call())
	quit()


func _load_body() -> void:
	var scene := (load(RigBody.DIR + RigBody.BODY[sex]) as PackedScene).instantiate()
	bp.clear(); bn.clear(); bw.clear(); bt.clear()
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		if not str(mi.name).to_lower().begins_with("superhero"):
			continue
		var a: Array = mi.mesh.surface_get_arrays(0)
		var at := {}
		var remap := PackedInt32Array()
		for i in a[Mesh.ARRAY_VERTEX].size():
			var v: Vector3 = a[Mesh.ARRAY_VERTEX][i]
			var key := v.snapped(Vector3.ONE * 0.0001)
			if not at.has(key):
				at[key] = bp.size()
				bp.append(v)
				bn.append(Vector3.ZERO)
				var wt := {}
				for q in 4:
					if a[Mesh.ARRAY_WEIGHTS][i * 4 + q] > 0.0:
						wt[a[Mesh.ARRAY_BONES][i * 4 + q]] = a[Mesh.ARRAY_WEIGHTS][i * 4 + q]
				bw.append(wt)
			bn[at[key]] += a[Mesh.ARRAY_NORMAL][i]
			remap.append(at[key])
		for i in a[Mesh.ARRAY_INDEX]:
			bt.append(remap[i])
	for i in bn.size():
		bn[i] = bn[i].normalized()
	scene.free()


# --- Measuring ----------------------------------------------------------------

func arm(p: Vector3) -> float:
	return (absf(p.x) - m["shoulder_x"]) / (m["wrist_x"] - m["shoulder_x"])


## How far below the neckline: > 0 is inside a garment with a round neck.
func neck(p: Vector3, scoop := 0.0, wide := 0.085) -> float:
	var line: float = m["neck_y"] - 0.02 - (scoop * (1.0 - smoothstep(0.02, 0.11, absf(p.x))) if p.z > -0.02 else 0.0)
	return maxf(line - p.y, Vector2(p.x, p.z + 0.03).length() - wide) if scoop == 0.0 else line - p.y


func front(p: Vector3) -> bool:
	return p.z > -0.02 and arm(p) < 0.0


func _centre(at: Callable) -> Vector3:
	var lo := Vector3.ONE * 9.0
	var hi := -lo
	for v in bp:
		if at.call(v):
			lo = lo.min(v)
			hi = hi.max(v)
	return (lo + hi) * 0.5


## Skin weights for a free-standing point: the average of the nearest skin.
func _weights(p: Vector3, count := 4) -> Dictionary:
	var best: Array = []
	for i in bp.size():
		var d := bp[i].distance_squared_to(p)
		if best.size() < count or d < best[-1][0]:
			best.append([d, i])
			best.sort()
			if best.size() > count:
				best.pop_back()
	var out := {}
	for b in best:
		for k in bw[b[1]]:
			out[k] = out.get(k, 0.0) + bw[b[1]][k] / best.size()
	return out


# --- Making cloth -------------------------------------------------------------

## The body surface where `area` > 0, relaxed and lifted `ease` off the skin.
func shell(area: Callable, ease_m: float, relax := 10, o := {}) -> Cloth:
	var c := Cloth.new()
	var at := {}
	for k in range(0, bt.size(), 3):
		if area.call(bp[bt[k]]) > 0.0 or area.call(bp[bt[k + 1]]) > 0.0 or area.call(bp[bt[k + 2]]) > 0.0:
			for q in 3:
				var i := bt[k + q]
				if not at.has(i):
					at[i] = c.add(bp[i], bp[i], bn[i], bw[i])
			c.tri(at[bt[k]], at[bt[k + 1]], at[bt[k + 2]])
	if not o.get("coarse", false):
		c.subdivide()
	var from := c.p.duplicate()
	var out := c.n.duplicate()
	var near := c.neighbours()
	for pass_no in relax:
		_relax(c, near)
	for again in 3:
		for i in c.p.size():
			var short := ease_m - (c.p[i] - from[i]).dot(out[i])
			if short > 0.0:
				c.p[i] += out[i] * short
		if again < 2:
			_relax(c, near)
	_hang(c, o)
	c.normals()
	# Loose hems stand away from whatever is worn underneath.
	var flare: float = o.get("flare", 0.0)
	if flare > 0.0:
		for i in c.p.size():
			if arm(c.r[i]) < 0.1:
				var side := Vector3(c.p[i].x, 0, c.p[i].z + 0.03).normalized()
				c.p[i] += side * flare * smoothstep(1.17, 1.05, c.r[i].y)
	# Patterns are cut on the finished shape, so lines come out straight.
	c.r = c.p.duplicate()
	var fold: float = o.get("folds", 0.0)
	if fold > 0.0:
		for i in c.p.size():
			c.p[i] += c.n[i] * fold * _folds(c.r[i])
		c.normals()
	return c


func _relax(c: Cloth, near: Array) -> void:
	var next := c.p.duplicate()
	for i in c.p.size():
		if near[i].is_empty():
			continue
		var sum := Vector3.ZERO
		for j in near[i]:
			sum += c.p[j]
		next[i] = c.p[i].lerp(sum / near[i].size(), 0.6)
	c.p = next


## Legs and sleeves hang as tubes rather than hugging the calf and forearm.
func _hang(c: Cloth, o: Dictionary) -> void:
	var leg: Array = o.get("leg", [])        # radius at the knee, at the hem
	var sleeve: Array = o.get("sleeve", [])  # radius at the elbow, at the cuff
	var centres := {}
	for i in c.p.size():
		var q := c.r[i]
		if not leg.is_empty() and q.y < 0.76 and arm(q) < 0.2:
			var key := Vector2i(1 if q.x > 0.0 else -1, int(q.y / 0.04))
			if not centres.has(key):
				centres[key] = _centre(func(v: Vector3) -> bool:
					return signf(v.x) == key.x and absf(v.y - (key.y + 0.5) * 0.04) < 0.03 and absf(v.x) < 0.3 and (v.y > 0.1 or v.z < 0.0))
			var mid: Vector3 = centres[key]
			var want := lerpf(leg[1], leg[0], clampf(q.y / 0.5, 0.0, 1.0)) * smoothstep(0.76, 0.6, q.y)
			var d := Vector2(c.p[i].x - mid.x, c.p[i].z - mid.z)
			if d.length() < want:
				d = d.normalized() * want
				c.p[i] = Vector3(mid.x + d.x, c.p[i].y, mid.z + d.y)
		if not sleeve.is_empty() and arm(q) > 0.12 and q.y > 1.2:
			var key := Vector2i(2 if q.x > 0.0 else -2, int(absf(q.x) / 0.04))
			if not centres.has(key):
				centres[key] = _centre(func(v: Vector3) -> bool:
					return signf(v.x) == signf(key.x) and absf(absf(v.x) - (key.y + 0.5) * 0.04) < 0.03 and v.y > 1.2)
			var mid: Vector3 = centres[key]
			var a := arm(q)
			var want := lerpf(sleeve[0], sleeve[1], clampf((a - 0.45) / 0.5, 0.0, 1.0)) * smoothstep(0.12, 0.3, a)
			var d := Vector2(c.p[i].y - mid.y, c.p[i].z - mid.z)
			if d.length() < want:
				d = d.normalized() * want
				c.p[i] = Vector3(c.p[i].x, mid.y + d.x, mid.z + d.y)


## Creases gather at the elbows, knees, ankles and waist. -1 .. 1
func _folds(p: Vector3) -> float:
	var a := arm(p)
	if a > 0.05:
		var ring := absf(p.x) * 95.0 + sin(p.y * 40.0 + p.z * 25.0) * 1.6
		return sin(ring) * (0.35 + 0.9 * exp(-pow((a - 0.5) * 6.0, 2.0)) + 0.8 * smoothstep(0.75, 1.0, a))
	if p.y < 0.85:
		var ring := p.y * 85.0 + sin(p.x * 45.0 + p.z * 30.0) * 1.8
		return sin(ring) * (0.25 + 0.9 * exp(-pow((p.y - 0.5) * 9.0, 2.0)) + 1.0 * smoothstep(0.3, 0.08, p.y))
	var drape := p.y * 50.0 + absf(p.x) * 55.0 + sin(p.z * 30.0)
	return sin(drape) * (0.2 + 0.8 * exp(-pow((p.y - m["waist_y"] - 0.05) * 9.0, 2.0)))


## A second layer sewn on top of `c` where every cut is > 0.
func patch(c: Cloth, cuts: Array, lift: float, id := 1) -> Cloth:
	var o := c.copy()
	for f in cuts:
		o.cut(f)
	for i in o.p.size():
		o.p[i] += o.n[i] * lift
	o.part.fill(id)
	o.measure()
	var before := o.part.size()
	o.hem(lift + 0.002)
	for k in range(before, o.part.size()):
		o.part[k] = id
	return o


## The point on the front (or back) of `c` nearest to (x, y).
func _on(c: Cloth, x: float, y: float, back := false) -> int:
	var best := 0
	var d := 9.0
	for i in c.p.size():
		if (c.n[i].z < 0.2) if not back else (c.n[i].z > -0.2):
			continue
		var e := Vector2(c.p[i].x - x, c.p[i].y - y).length()
		if e < d:
			d = e
			best = i
	return best


## A small rounded block (button, buckle, pouch) sitting on `c`.
func stud(c: Cloth, x: float, y: float, size: Vector3, id: int, sides := 4) -> Cloth:
	var i := _on(c, x, y)
	var z := c.n[i]
	var side := Vector3.UP.cross(z).normalized()
	var up := z.cross(side)
	var o := Cloth.new()
	var mid := c.p[i] + side * (x - c.p[i].x) + up * (y - c.p[i].y)
	for layer in [[0.0, 1.0], [0.7, 1.0], [1.0, 0.82]]:
		for k in sides:
			var a := TAU * (k + 0.5) / sides
			var e := Vector2(cos(a), sin(a)) * (sqrt(2.0) if sides == 4 else 1.0) * 0.5
			o.add(mid + (side * e.x * size.x + up * e.y * size.y) * layer[1] + z * size.z * layer[0], c.r[i], z, c.w[i])
	for l in 2:
		for k in sides:
			var a: int = l * sides + k
			var b: int = l * sides + (k + 1) % sides
			o.tri(a, a + sides, b, id)
			o.tri(b, a + sides, b + sides, id)
	for k in range(1, sides - 1):
		o.tri(sides * 2, sides * 2 + k + 1, sides * 2 + k, id)
	return _flat(o)


## Splits the points so every face is shaded flat.
func _flat(c: Cloth) -> Cloth:
	var o := Cloth.new()
	for k in range(0, c.t.size(), 3):
		var i: Array = []
		for q in 3:
			i.append(o.add(c.p[c.t[k + q]], c.r[c.t[k + q]], Vector3.UP, c.w[c.t[k + q]]))
		o.tri(i[0], i[1], i[2], c.part[k / 3])
	o.normals()
	o.edge.resize(o.p.size())
	o.edge.fill(0.1)
	return o


## Stitches rows of points together. Rows run around, listed top to bottom.
func rings(rows: Array, weights: Callable, closed := true, id := 0) -> Cloth:
	var o := Cloth.new()
	for row in rows:
		for v in row:
			o.add(v, v, Vector3.UP, weights.call(v))
	var w: int = rows[0].size()
	for j in rows.size() - 1:
		for i in (w if closed else w - 1):
			var a: int = j * w + i
			var b: int = j * w + (i + 1) % w
			o.tri(a, a + w, b, id)
			o.tri(b, a + w, b + w, id)
	o.normals()
	return o


# --- Pieces -------------------------------------------------------------------

func _top_area(sleeve: float) -> Callable:
	return func(p: Vector3) -> float: return minf(sleeve + 0.15 - arm(p), minf(p.y - 0.82, m["neck_y"] + 0.03 - p.y)) if arm(p) < 1.2 else -1.0


func top(sleeve: float, ease_m: float, relax: int, o := {}) -> Cloth:
	var c := shell(_top_area(sleeve), ease_m, relax, o)
	c.cut(func(p: Vector3) -> float: return sleeve - arm(p))
	c.cut(func(p: Vector3) -> float: return p.y - float(o.get("hem", 0.9)))
	c.cut(func(p: Vector3) -> float: return neck(p, o.get("scoop", 0.0), o.get("neck", 0.085)))
	return c


## A ribbed or contrasting band along the cuffs, hem and neck.
func bands(c: Cloth, sleeve: float, hem: float, width: float, lift: float, neck_too := true) -> Array:
	var out := [patch(c, [func(p: Vector3) -> float: return hem + width - p.y], lift),
		patch(c, [func(p: Vector3) -> float: return arm(p) - (sleeve - width * 2.0)], lift)]
	if neck_too:
		out.append(patch(c, [func(p: Vector3) -> float: return 0.022 - neck(p), func(p: Vector3) -> float: return 0.1 - arm(p) if absf(p.x) < 0.2 else -1.0], lift))
	return out


## A collar standing on the neck edge of `c`. `profile` = [out, up] steps.
func collar(c: Cloth, profile: Array, gap := 0.0, id := 0) -> Cloth:
	var o := Cloth.new()
	var made := {}
	for e in c.border():
		var a: Vector3 = c.r[e.x]
		var b: Vector3 = c.r[e.y]
		if absf(a.x) > 0.16 or a.y < m["neck_y"] - 0.2 or b.y < m["neck_y"] - 0.2:
			continue
		if gap > 0.0 and a.z > 0.0 and absf(a.x + b.x) * 0.5 < gap:
			continue
		for i in [e.x, e.y]:
			if made.has(i):
				continue
			var away := Vector3(c.p[i].x, 0, c.p[i].z + 0.03).normalized()
			var col := []
			for s in profile:
				col.append(o.add(c.p[i] + away * s[0] + Vector3.UP * s[1], c.r[i], away, c.w[i]))
			made[i] = col
		for s in profile.size() - 1:
			var l: Array = made[e.x]
			var r: Array = made[e.y]
			o.tri(l[s], r[s], l[s + 1], id)
			o.tri(r[s], r[s + 1], l[s + 1], id)
	o.normals()
	return o


func sew(c: Cloth, extras: Array, thick: float) -> Cloth:
	c.hem(thick)
	for e in extras:
		c.append(e)
	return c


func pocket(c: Cloth, x: float, y: float, w: float, h: float, id := 0) -> Array:
	var out := []
	for s in [-1.0, 1.0]:
		out.append(patch(c, [func(p: Vector3) -> float: return minf(minf(w - absf(p.x - x * s), h - absf(p.y - y)), p.z + 0.02)], 0.005, id))
		out.append(patch(c, [func(p: Vector3) -> float: return minf(minf(w + 0.004 - absf(p.x - x * s), 0.016 - absf(p.y - y - h + 0.012)), p.z + 0.02)], 0.009, id))
	return out


func _tee() -> Cloth:
	var c := top(0.42, 0.011, 14, {"folds": 0.0025, "sleeve": [0.07, 0.07], "neck": 0.082, "flare": 0.016})
	return sew(c, bands(c, 0.42, 0.9, 0.012, 0.0015), 0.008)


func _under() -> Cloth:
	return sew(top(0.12, 0.006, 12, {"neck": 0.08}), [], 0.004)


func _shirt() -> Cloth:
	var c := top(0.97, 0.013, 16, {"folds": 0.003, "sleeve": [0.058, 0.046], "hem": 0.985, "neck": 0.078})
	var x := [collar(c, [[0.0, -0.004], [-0.004, 0.032], [0.006, 0.036], [0.022, 0.002], [0.026, -0.012]], 0.012),
		patch(c, [func(p: Vector3) -> float: return minf(0.016 - absf(p.x), p.z)], 0.003, 0)]
	x.append_array(bands(c, 0.97, 0.0, 0.05, 0.003, false).slice(1))
	x[-1].part.fill(0)
	x.append(patch(c, [func(p: Vector3) -> float: return minf(minf(0.035 - absf(p.x - 0.085), 0.04 - absf(p.y - (m["neck_y"] - 0.2))), p.z)], 0.004, 0))
	for k in 6:
		x.append(stud(c, 0.0, m["neck_y"] - 0.09 - k * 0.075, Vector3(0.012, 0.012, 0.006), 2, 8))
	return sew(c, x, 0.008)


func _hoodie() -> Cloth:
	var c := top(1.0, 0.021, 24, {"folds": 0.0045, "sleeve": [0.066, 0.052], "hem": 0.88, "neck": 0.088, "flare": 0.014})
	var x := bands(c, 1.0, 0.88, 0.05, 0.004, false)
	# The hood lies folded on the shoulders.
	x.append(collar(c, [[-0.012, -0.01], [-0.004, 0.032], [0.02, 0.046], [0.046, 0.026], [0.056, -0.006], [0.036, -0.03]], 0.0, 0))
	x.append(patch(c, [func(p: Vector3) -> float: return minf(minf(0.125 - absf(p.x) - maxf(0.0, p.y - 1.02) * 0.6, 0.065 - absf(p.y - 1.025)), p.z)], 0.007, 0))
	for s in [-1.0, 1.0]:
		x.append(stud(c, 0.03 * s, m["neck_y"] - 0.13, Vector3(0.006, 0.12, 0.007), 1))
	return sew(c, x, 0.012)


func _gap(p: Vector3, base: float, spread: float) -> float:
	return absf(p.x) - base - spread * smoothstep(1.12, m["neck_y"], p.y) if front(p) else 1.0


func _jacket_body(hem: float) -> Array:
	var c := top(0.98, 0.024, 22, {"folds": 0.0035, "sleeve": [0.066, 0.056], "hem": hem, "neck": 0.082, "flare": 0.02})
	c.cut(func(p: Vector3) -> float: return p.x if p.x > 0.0 else 1.0)
	c.cut(func(p: Vector3) -> float: return _gap(p, 0.022, 0.05))
	var x := []
	x.append(patch(c, [func(p: Vector3) -> float: return minf(minf(0.012 + 0.052 * smoothstep(1.1, 1.36, p.y) - _gap(p, 0.022, 0.05), p.y - 1.1), p.z + 0.02) if front(p) else -1.0,
		func(p: Vector3) -> float: return absf(p.y - (m["neck_y"] - 0.095)) - 0.004], 0.007, 1))
	x.append(collar(c, [[-0.004, -0.01], [-0.004, 0.034], [0.008, 0.04], [0.03, 0.006], [0.036, -0.018]], 0.075, 1))
	x.append_array(pocket(c, 0.115, 1.0, 0.045, 0.05))
	return [c, x]


func _jacket() -> Cloth:
	var j := _jacket_body(0.87)
	var x: Array = j[1]
	for k in 3:
		x.append(stud(j[0], 0.036, 1.16 - k * 0.09, Vector3(0.016, 0.016, 0.007), 2, 10))
	x.append(patch(j[0], [func(p: Vector3) -> float: return arm(p) - 0.9], 0.004, 0))
	return sew(j[0], x, 0.012)


## Rows of a skirt from `y0` down to `y1`, open at the front by `slit` radians.
func _skirt_rows(y0: float, y1: float, ease_m: float, flare: float, pleat: float, slit := 0.0) -> Array:
	var rows := []
	var steps := 14
	var around := 72
	var size: Array = []
	for j in steps + 1:
		var y := lerpf(y0, y1, float(j) / steps)
		var lo := Vector3.ONE * 9.0
		var hi := -lo
		for v in bp:
			if absf(v.y - maxf(y, 0.84)) < 0.03 and arm(v) < 0.15:
				lo = lo.min(v)
				hi = hi.max(v)
		size.append([(hi.x - lo.x) * 0.5, (hi.z - lo.z) * 0.5, (hi.z + lo.z) * 0.5])
		if j > 0:
			for k in 2:
				size[j][k] = maxf(size[j][k], size[j - 1][k])
	for j in steps + 1:
		var v := float(j) / steps
		var row := []
		for i in around + (1 if slit > 0.0 else 0):
			var a := PI * 0.5 + slit + (TAU - slit * 2.0) * i / around
			var g := ease_m + flare * v + pleat * v * sin(a * 12.0) + pleat * 0.5 * v * sin(a * 5.0 + 1.0)
			row.append(Vector3(cos(a) * (size[j][0] + g), lerpf(y0, y1, v), size[j][2] + sin(a) * (size[j][1] + g)))
		rows.append(row)
	return rows


## Below the hips cloth follows whichever thigh is nearer.
func _skirt_weights(p: Vector3) -> Dictionary:
	var drop := smoothstep(1.0, 0.78, p.y) * 0.95
	var left := smoothstep(-0.09, 0.09, p.x)
	return {1: 1.0 - drop, 55: drop * left, 60: drop * (1.0 - left)}


func _coat() -> Cloth:
	var j := _jacket_body(0.95)
	var c: Cloth = j[0]
	var tail := rings(_skirt_rows(1.02, 0.42, 0.05, 0.06, 0.007, 0.16), _skirt_weights, false)
	tail.measure()
	tail.hem(0.01)
	var x: Array = j[1]
	x.append(tail)
	x.append(patch(c, [func(p: Vector3) -> float: return 0.03 - absf(p.y - 1.03)], 0.01, 0))
	for k in 3:
		x.append(stud(c, 0.05, 1.3 - k * 0.09, Vector3(0.018, 0.018, 0.007), 2, 10))
	return sew(c, x, 0.012)


func _legs(ease_m: float, relax: int, hem: float, o := {}) -> Cloth:
	var c := shell(func(p: Vector3) -> float: return minf(m["waist_y"] + 0.05 - p.y, p.y - hem + 0.04) if arm(p) < 0.5 else -1.0, ease_m, relax, o)
	c.cut(func(p: Vector3) -> float: return m["waist_y"] + 0.012 - p.y)
	c.cut(func(p: Vector3) -> float: return p.y - hem)
	return c


func _fly(c: Cloth) -> Array:
	var w: float = m["waist_y"]
	var out := [patch(c, [func(p: Vector3) -> float: return p.y - w + 0.03], 0.004, 0),
		patch(c, [func(p: Vector3) -> float: return minf(minf(0.02 - absf(p.x - 0.014), p.y - w + 0.13), p.z)], 0.003, 0)]
	for s in [-1.0, 1.0]:
		out.append(patch(c, [func(p: Vector3) -> float: return minf(minf(0.052 - absf(p.x - 0.09 * s), 0.055 - absf(p.y - (w - 0.13))), -0.05 - p.z)], 0.004, 0))
		out.append(patch(c, [func(p: Vector3) -> float: return minf(0.004 - absf(p.x - s * (0.12 + (w - 0.03 - p.y) * 0.5)), minf(minf(w - 0.03 - p.y, p.y - w + 0.12), p.z))], 0.003, 0))
	return out


func _trousers() -> Cloth:
	var c := _legs(0.013, 16, 0.045, {"folds": 0.0035, "leg": [0.088, 0.082]})
	return sew(c, _fly(c), 0.008)


func _tucked() -> Cloth:
	var c := _legs(0.01, 14, 0.16, {"folds": 0.0025, "leg": [0.078, 0.05]})
	return sew(c, _fly(c), 0.006)


func _shorts() -> Cloth:
	var c := _legs(0.017, 18, 0.57, {"folds": 0.0015, "leg": [0.1, 0.1]})
	return sew(c, _fly(c), 0.01)


## Close-fitting suit legs with raised knee pads.
func _tights() -> Cloth:
	var c := _legs(0.0065, 6, 0.16)
	var x := []
	for s in [-1.0, 1.0]:
		x.append(patch(c, [func(p: Vector3) -> float: return minf(1.0 - Vector2((p.x - 0.11 * s) / 0.052, (p.y - 0.53) / 0.075).length(), p.z + 0.04) * 0.05], 0.009, 1))
	x.append(patch(c, [func(p: Vector3) -> float: return minf(absf(p.x) - 0.155, p.y - 0.56) if p.y < 0.94 else -1.0], 0.004, 1))
	return sew(c, x, 0.004)


func _skirt() -> Cloth:
	var c := rings(_skirt_rows(m["waist_y"] + 0.012, 0.56, 0.02, 0.085, 0.011), _skirt_weights)
	var x := [patch(c, [func(p: Vector3) -> float: return p.y - m["waist_y"] + 0.03], 0.004, 1)]
	return sew(c, x, 0.006)


func _belt_base() -> Cloth:
	var w: float = m["waist_y"]
	var c := shell(func(p: Vector3) -> float: return 0.07 - absf(p.y - w + 0.015) if arm(p) < 0.2 else -1.0, 0.03, 18)
	c.cut(func(p: Vector3) -> float: return 0.021 - absf(p.y - w + 0.012))
	return c


func _belt() -> Cloth:
	var c := _belt_base()
	var y: float = m["waist_y"] - 0.012
	return sew(c, [stud(c, 0.0, y, Vector3(0.056, 0.046, 0.01), 2), stud(c, 0.0, y, Vector3(0.034, 0.026, 0.013), 0)], 0.012)


func _utility() -> Cloth:
	var c := _belt_base()
	var y: float = m["waist_y"] - 0.012
	var x := [stud(c, 0.0, y, Vector3(0.07, 0.058, 0.014), 2, 6)]
	for px in [-0.14, -0.095, 0.095, 0.14]:
		x.append(stud(c, px, y - 0.006, Vector3(0.036, 0.056, 0.026), 0))
		x.append(stud(c, px, y + 0.012, Vector3(0.039, 0.022, 0.03), 1))
	return sew(c, x, 0.012)


## One shoe per foot: an upper from ring sections along the foot, and a sole.
func _feet(lift: float, sole: float) -> Cloth:
	var all := Cloth.new()
	for s in [-1.0, 1.0]:
		var span := [9.0, -9.0]
		var foot: Array = []
		for v in bp:
			if v.x * s > 0.0 and v.y < 0.12 and arm(v) < 0.1:
				foot.append(v)
				span = [minf(span[0], v.z), maxf(span[1], v.z)]
		var steps := 22
		var cut: Array = []
		for j in steps + 1:
			var z := lerpf(span[0], span[1], float(j) / steps)
			var lo := Vector3.ONE * 9.0
			var hi := -lo
			for v in foot:
				if absf(v.z - z) < 0.013:
					lo = lo.min(v)
					hi = hi.max(v)
			cut.append([(lo.x + hi.x) * 0.5, (hi.x - lo.x) * 0.5, hi.y])
		for again in 3:                      # smooth over the toes
			var old := cut.duplicate(true)
			for j in range(1, steps):
				for k in 3:
					cut[j][k] = (old[j - 1][k] + old[j][k] * 2.0 + old[j + 1][k]) / 4.0
		var rows := []
		var under := []
		for j in steps + 1:
			var f := float(j) / steps
			var z: float = lerpf(span[0] - lift, span[1] + lift, f)
			var tip := sqrt(clampf(1.0 - pow(absf(f * 2.0 - 1.0), 5.0), 0.04, 1.0))
			var wide: float = (cut[j][1] + lift) * tip
			var tall: float = maxf(0.045, minf(cut[j][2], 0.105) + lift) * lerpf(0.55, 1.0, tip)
			var row := []
			for i in 15:
				var a := PI * i / 14.0
				row.append(Vector3(cut[j][0] + cos(a) * wide, -0.008 + tall * pow(sin(a), 0.7) if i > 0 and i < 14 else -0.008, z))
			rows.append(row)
			under.append([cut[j][0], wide + 0.005 * tip, z])
		var weigh := func(p: Vector3) -> Dictionary: return _weights(Vector3(p.x, clampf(p.y, 0.0, 0.1), p.z))
		var upper := rings(rows, weigh, false)
		for end in [0, steps]:              # close heel and toe
			for i in range(1, 14):
				var a: int = end * 15
				if end == 0:
					upper.tri(a, a + i, a + i + 1)
				else:
					upper.tri(a, a + i + 1, a + i)
		upper.normals()
		if upper.n[11 * 15 + 7].y < 0.0:
			_flip(upper)
		upper.append(patch(upper, [func(p: Vector3) -> float: return p.z - 0.075], 0.0025, 1))
		for k in 4:
			upper.append(_lace(upper, cut, s, span, 0.5 + k * 0.065, weigh))
		all.append(upper)
		var loops := []
		for y in [0.006, 0.004, -0.008 - sole, -0.01 - sole]:
			var loop := []
			var inset := 0.004 if y in [0.006, -0.01 - sole] else 0.0
			for q in under:
				loop.append(Vector3(q[0] + q[1] - inset, y, q[2]))
			for j in range(under.size() - 1, -1, -1):
				loop.append(Vector3(under[j][0] - under[j][1] + inset, y, under[j][2]))
			loops.append(loop)
		var slab := rings(loops, weigh, true, 3)
		var n: int = loops[0].size()
		for j in under.size() - 1:
			var a: int = 3 * n + j
			var b: int = 3 * n + n - 1 - j
			slab.tri(a, b, a + 1, 3)
			slab.tri(a + 1, b, b - 1, 3)
		slab.normals()
		if slab.n[n + 11].x < 0.0:
			_flip(slab)
		all.append(_flat(slab))
	return all


func _flip(c: Cloth) -> void:
	for k in range(0, c.t.size(), 3):
		var a := c.t[k]
		c.t[k] = c.t[k + 1]
		c.t[k + 1] = a
	c.normals()


func _lace(c: Cloth, _cut: Array, s: float, span: Array, f: float, _w: Callable) -> Cloth:
	var z: float = lerpf(span[0], span[1], f)
	return patch(c, [func(p: Vector3) -> float: return minf(0.0035 - absf(p.z - z), 0.02 - absf(p.x - 0.11 * s)) if p.y > 0.03 else -1.0], 0.005, 2)


func _shoes() -> Cloth:
	var c := shell(func(p: Vector3) -> float: return minf(0.17 - p.y, p.y - 0.03) if arm(p) < 0.2 and p.z < 0.02 else -1.0, 0.009, 8)
	c.cut(func(p: Vector3) -> float: return 0.112 - p.y)
	c.cut(func(p: Vector3) -> float: return p.y - 0.06)
	var x := [patch(c, [func(p: Vector3) -> float: return p.y - 0.098], 0.004, 1), _feet(0.008, 0.012)]
	return sew(c, x, 0.006)


func _boots() -> Cloth:
	var c := shell(func(p: Vector3) -> float: return minf(0.5 - p.y, p.y - 0.03) if arm(p) < 0.2 and p.z < 0.06 else -1.0, 0.017, 14, {"leg": [0.08, 0.062]})
	c.cut(func(p: Vector3) -> float: return 0.43 + 0.025 * clampf(p.z * 12.0 + 1.0, 0.0, 1.0) - p.y)
	c.cut(func(p: Vector3) -> float: return p.y - 0.06)
	var x := [patch(c, [func(p: Vector3) -> float: return p.y - 0.4], 0.006, 1), _feet(0.012, 0.018)]
	for y in [0.13, 0.3]:
		x.append(patch(c, [func(p: Vector3) -> float: return 0.011 - absf(p.y - y)], 0.006, 1))
		for s in [-1.0, 1.0]:
			x.append(stud(c, 0.125 * s, y, Vector3(0.022, 0.028, 0.013), 2))
	return sew(c, x, 0.012)


func _hand(from: float, ease_m: float) -> Cloth:
	var c := shell(func(p: Vector3) -> float: return arm(p) - from + 0.12 if p.y > 1.2 else -1.0, ease_m, 2, {"coarse": true})
	c.cut(func(p: Vector3) -> float: return arm(p) - from)
	return c


func _gloves() -> Cloth:
	var c := _hand(0.92, 0.005)
	return sew(c, [patch(c, [func(p: Vector3) -> float: return 0.96 - arm(p)], 0.004, 1)], 0.004)


func _gauntlets() -> Cloth:
	var c := _hand(0.56, 0.009)
	for i in c.p.size():                   # the cuff flares toward the elbow
		c.p[i] += Vector3(0, c.n[i].y, c.n[i].z) * 0.022 * smoothstep(0.8, 0.56, arm(c.r[i]))
	c.normals()
	var x := [patch(c, [func(p: Vector3) -> float: return 0.61 - arm(p)], 0.004, 1),
		patch(c, [func(p: Vector3) -> float: return minf(0.92 - arm(p), arm(p) - 0.66) if p.y > 1.485 else -1.0], 0.007, 1),
		patch(c, [func(p: Vector3) -> float: return 0.012 - absf(arm(p) - 0.95) * 0.5], 0.005, 1)]
	return sew(c, x, 0.008)


func _suit() -> Cloth:
	var c := top(0.97, 0.008, 7, {"hem": 0.985, "neck": 0.078})
	var x := [collar(c, [[0.0, -0.006], [-0.004, 0.024], [0.004, 0.027], [0.008, 0.0]], 0.0, 1)]
	x.append(patch(c, [func(p: Vector3) -> float: return minf(0.005 - absf(absf(p.x) - 0.1 - 0.05 * (p.y - 1.0)), minf(p.y - 0.96, 1.42 - p.y)) if arm(p) < 0.0 else -1.0], 0.0025, 1))
	return sew(c, x, 0.005)


## Armour and trim worn over the suit, cut from the same shape.
func _over(cuts: Array, lift := 0.011, relax := 10) -> Cloth:
	var c := top(0.4, 0.009, relax, {"hem": 0.95, "neck": 0.09})
	for f in cuts:
		c.cut(f)
	for i in c.p.size():
		c.p[i] += c.n[i] * lift
	var x := [patch(c, [func(p: Vector3) -> float: return -1.0], 0.0)]
	return sew(c, [] if x[0].p.is_empty() else x, lift + 0.003)


func _yoke() -> Cloth:
	var c := _over([func(p: Vector3) -> float: return p.y - (m["neck_y"] - 0.13) if arm(p) < 0.0 else 0.3 - arm(p)], 0.012, 16)
	c.append(stud(c, 0.0, m["neck_y"] - 0.1, Vector3(0.05, 0.05, 0.014), 2, 8))
	return c


func _chevron() -> Cloth:
	return _over([func(p: Vector3) -> float: return minf(0.045 - absf(p.y - (m["neck_y"] - 0.2 + absf(p.x) * 0.75)), 0.16 - arm(p))], 0.015, 14)


func _sash() -> Cloth:
	var c := _over([func(p: Vector3) -> float: return 0.05 - absf(p.x * 0.95 + (p.y - m["waist_y"] - 0.27)) if arm(p) < 0.02 else -1.0], 0.027, 16)
	c.append(stud(c, 0.1, m["waist_y"] + 0.175, Vector3(0.045, 0.045, 0.012), 2, 10))
	return c


func _vest() -> Cloth:
	var c := _over([func(p: Vector3) -> float: return -0.02 - arm(p) + 0.06 * smoothstep(1.3, 1.45, p.y),
		func(p: Vector3) -> float: return absf(p.x) - 0.012 if front(p) else 1.0], 0.014, 16)
	var x := pocket(c, 0.09, 1.08, 0.035, 0.04, 1)
	for k in 4:
		x.append(stud(c, 0.02, 1.3 - k * 0.08, Vector3(0.05, 0.014, 0.01), 2))
	for e in x:
		c.append(e)
	return c


func _cape() -> Cloth:
	var rows := []
	var neck_y: float = m["neck_y"]
	for j in 20:
		var v := j / 19.0
		var row := []
		for i in 41:
			var u := i / 20.0 - 1.0
			var reach := absf(u)
			# Top edge: over the shoulders from collarbone to collarbone.
			var a := u * 2.35
			var hi := Vector3(sin(a) * 0.125, neck_y - 0.005 - 0.045 * smoothstep(0.55, 1.0, reach), -0.03 - cos(a) * 0.115)
			var fold := cos(u * 21.0) * 0.022 * smoothstep(0.1, 0.8, v)
			var lo := Vector3(u * (0.2 + 0.16 * v), neck_y - 0.02 - 1.12 * v, -0.19 - 0.08 * v + fold + 0.05 * reach * reach)
			var over := smoothstep(0.0, 0.16, v)
			var q := hi.lerp(lo, over)
			q.z -= sin(over * PI) * 0.045
			q.y += sin(over * PI) * 0.03
			row.append(q)
		rows.append(row)
	var c := rings(rows, func(_p: Vector3) -> Dictionary: return {4: 1.0}, false)
	if c.n[10 * 41 + 20].z > 0.0:
		_flip(c)
	return sew(c, [], 0.006)


func _mask() -> Cloth:
	var y: float = m["neck_y"] + 0.198
	var c := shell(func(p: Vector3) -> float: return minf(0.06 - absf(p.y - y), p.z + 0.02), 0.0045, 2, {"coarse": true})
	c.cut(func(p: Vector3) -> float: return minf(0.027 + 0.012 * smoothstep(0.03, 0.075, absf(p.x)) - absf(p.y - y - absf(p.x) * 0.14), p.z + 0.005))
	c.cut(func(p: Vector3) -> float: return (Vector2((absf(p.x) - 0.033) / 0.021, (p.y - y) / 0.0125).length() - 1.0) * 0.012)
	return sew(c, [], 0.003)


func _patterns() -> Dictionary:
	return {"tee": _tee, "under": _under, "shirt": _shirt, "hoodie": _hoodie, "jacket": _jacket, "coat": _coat,
		"trousers": _trousers, "tucked": _tucked, "shorts": _shorts, "tights": _tights, "skirt": _skirt,
		"belt": _belt, "utility": _utility, "shoes": _shoes, "boots": _boots, "gloves": _gloves,
		"gauntlets": _gauntlets, "suit": _suit, "yoke": _yoke, "chevron": _chevron, "sash": _sash,
		"vest": _vest, "cape": _cape, "mask": _mask}


func _save(name: String, c: Cloth) -> void:
	c.measure()
	c.normals()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var rest := PackedFloat32Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var index := PackedInt32Array()
	var at := {}
	for k in c.t.size():
		var i := c.t[k]
		var key := Vector2i(i, c.part[k / 3])
		if not at.has(key):
			at[key] = v.size()
			v.append(c.p[i])
			n.append(c.n[i])
			uv.append(Vector2(c.edge[i], 0))
			rest.append_array([c.r[i].x, c.r[i].y, c.r[i].z, float(key.y)])
			var top4: Array = c.w[i].keys()
			top4.sort_custom(func(a, b) -> bool: return c.w[i][a] > c.w[i][b])
			var sum := 0.0
			for q in mini(4, top4.size()):
				sum += c.w[i][top4[q]]
			for q in 4:
				bones.append(top4[q] if q < top4.size() else 0)
				weights.append(c.w[i][top4[q]] / sum if q < top4.size() else 0.0)
		index.append(at[key])
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_CUSTOM0] = rest
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = index
	var flags: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], RigBody._lods(arr, flags), flags)
	var err := ResourceSaver.save(mesh, OUT + "%s_%s.res" % [name, sex], ResourceSaver.FLAG_COMPRESS)
	print("%-10s %-6s %5d points %5d faces %s" % [name, sex, v.size(), index.size() / 3, "" if err == OK else "SAVE FAILED"])
