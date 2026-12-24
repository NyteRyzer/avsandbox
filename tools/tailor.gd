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


## Height of the eyes.
func eye() -> float:
	return 1.6986 if sex == "male" else 1.656


## Eye holes: > 0 outside them.
func _eyes(p: Vector3, w := 0.023, h := 0.0125) -> float:
	return (Vector2((absf(p.x) - 0.033) / w, (p.y - eye() - (absf(p.x) - 0.033) * 0.12) / h).length() - 1.0) * 0.012 if p.z > 0.0 else 1.0


func _mask() -> Cloth:
	var y := eye()
	var c := shell(func(p: Vector3) -> float: return minf(0.06 - absf(p.y - y), p.z + 0.02), 0.0045, 2, {"coarse": true})
	c.cut(func(p: Vector3) -> float: return minf(0.025 + 0.012 * smoothstep(0.03, 0.075, absf(p.x)) - absf(p.y - y - absf(p.x) * 0.1), p.z + 0.005))
	c.cut(_eyes)
	return sew(c, [], 0.003)


# --- Headwear -----------------------------------------------------------------

## The skull and neck, smoothed over the ears. `low` = how far below the collar.
func _skull(ease_m: float, relax: int, low := 0.03, coarse := true) -> Cloth:
	var base: float = m["neck_y"] - low
	var c := shell(func(p: Vector3) -> float: return minf(p.y - base + 0.04, 0.16 - absf(p.x)), ease_m, relax, {"coarse": coarse})
	c.cut(func(p: Vector3) -> float: return p.y - base)
	c.cut(func(p: Vector3) -> float: return 0.118 - Vector2(p.x, p.z + 0.03).length() if p.y < m["neck_y"] + 0.05 else 1.0)
	return c


## A speedster's or bat's cowl: open at the mouth and chin, strap underneath.
func _cowl() -> Cloth:
	var c := _skull(0.0065, 9)
	var y := eye()
	c.cut(func(p: Vector3) -> float: return -_box_gap(p, y))
	c.cut(func(p: Vector3) -> float: return _eyes(p, 0.024, 0.0135))
	var x := [patch(c, [func(p: Vector3) -> float: return minf(0.007 - absf(_box_gap(p, y) + 0.007), p.z - 0.01)], 0.0025, 0),
		# a brow ridge
		patch(c, [func(p: Vector3) -> float: return minf(0.007 - absf(p.y - y - 0.021 - absf(p.x) * 0.22), minf(p.z - 0.03, 0.062 - absf(p.x)))], 0.004, 0)]
	return sew(c, x, 0.005)


## > 0 inside the opening for nose tip, mouth and chin.
func _box_gap(p: Vector3, y: float) -> float:
	if p.z < 0.005:
		return -0.05
	var top := y - 0.034 - 0.02 * smoothstep(0.015, 0.045, absf(p.x))
	return minf(minf(top - p.y, p.y - (y - 0.122)), 0.05 - absf(p.x) + 0.12 * (p.y - y + 0.06))


## Covers the whole face, with only eye holes.
func _fullmask() -> Cloth:
	var c := _skull(0.0075, 11)
	c.cut(func(p: Vector3) -> float: return _eyes(p, 0.024, 0.012))
	var y := eye()
	var x := [patch(c, [func(p: Vector3) -> float: return 0.003 - absf(p.x) if p.y > y + 0.03 or p.z < 0.0 else -1.0], 0.003, 1),
		patch(c, [func(p: Vector3) -> float: return minf(0.005 - absf(p.y - y + 0.05 + absf(p.x) * 0.35), p.z)], 0.003, 1)]
	return sew(c, x, 0.005)


## One half of the full mask in another colour (worn with "fullmask").
func _halfmask() -> Cloth:
	var c := _skull(0.0098, 11)
	c.cut(func(p: Vector3) -> float: return p.x)
	c.cut(func(p: Vector3) -> float: return _eyes(p, 0.024, 0.012))
	return sew(c, [], 0.003)


## A hard helmet with a dark visor band and raised jaw guards.
func _helmet() -> Cloth:
	var c := _skull(0.021, 26, 0.01)
	var y := eye()
	var x := [patch(c, [func(p: Vector3) -> float: return minf(0.02 + 0.006 * smoothstep(0.0, 0.08, absf(p.x)) - absf(p.y - y), p.z + 0.01)], 0.004, 1),
		patch(c, [func(p: Vector3) -> float: return minf(0.011 - absf(p.x), p.y - y - 0.03)], 0.007, 0)]
	for s in [-1.0, 1.0]:
		x.append(patch(c, [func(p: Vector3) -> float: return minf(minf(p.x * s - 0.022, y - 0.032 - p.y), minf(p.y - y + 0.115, p.z + 0.02))], 0.007, 0))
		x.append(stud(c, 0.108 * s, y - 0.005, Vector3(0.03, 0.03, 0.01), 2, 12))
	return sew(c, x, 0.008)


## Glowing or dark lenses that sit right over the eyes.
func _lenses() -> Cloth:
	var y := eye()
	var c := shell(func(p: Vector3) -> float: return minf(0.05 - absf(p.y - y), p.z), 0.006, 6, {"coarse": true})
	var o := Cloth.new()
	for s in [-1.0, 1.0]:
		o.append(patch(c, [func(p: Vector3) -> float: return -_eyes(p, 0.025, 0.0135), func(p: Vector3) -> float: return p.x * s], 0.0, 1))
	return o


func _goggles() -> Cloth:
	var y := eye()
	var c := _skull(0.012, 16)
	c.cut(func(p: Vector3) -> float: return 0.012 - absf(p.y - y - 0.004))
	c.cut(func(p: Vector3) -> float: return absf(p.x) - 0.045 if p.z > 0.0 else 1.0)
	var full := _skull(0.008, 16)
	var x := []
	for s in [-1.0, 1.0]:
		x.append(stud(full, 0.034 * s, y, Vector3(0.056, 0.047, 0.02), 2, 14))
		x.append(stud(full, 0.034 * s, y, Vector3(0.043, 0.035, 0.0225), 1, 14))
	x.append(patch(full, [func(p: Vector3) -> float: return minf(0.005 - absf(p.y - y - 0.005), minf(0.02 - absf(p.x), p.z))], 0.012, 2))
	return sew(c, x, 0.006)


func _shades() -> Cloth:
	var y := eye()
	var full := _skull(0.009, 14)
	var c := full.copy()
	c.cut(func(p: Vector3) -> float: return minf(0.0025 - absf(p.y - y - 0.006), p.z + 0.02))
	var x := []
	for s in [-1.0, 1.0]:
		x.append(stud(full, 0.033 * s, y - 0.002, Vector3(0.042, 0.03, 0.006), 1, 4))
	return sew(c, x, 0.003)


## A raised hood that falls onto the shoulders.
func _hood() -> Cloth:
	var y := eye()
	var ny: float = m["neck_y"]
	var c := shell(func(p: Vector3) -> float: return minf(p.y - ny + 0.16, 0.24 - absf(p.x)), 0.03, 26)
	for i in c.p.size():
		var q := c.p[i]
		# Hangs as a tube past the neck rather than pinching in.
		var d := Vector2(q.x, q.z + 0.025)
		var want := lerpf(0.15, 0.108, smoothstep(ny - 0.03, ny + 0.1, q.y)) * smoothstep(ny - 0.1, ny - 0.02, q.y)
		if d.length() < want and q.y < y + 0.02:
			d = d.normalized() * want
			q.x = d.x
			q.z = d.y - 0.025
		# The brim reaches forward over the brow, the back falls to a soft point.
		q.z += 0.034 * smoothstep(0.0, 0.09, q.z) * smoothstep(ny - 0.02, y, q.y)
		q.z -= 0.035 * smoothstep(-0.06, -0.14, q.z) * smoothstep(ny + 0.05, y + 0.02, q.y)
		q.y += 0.014 * smoothstep(y + 0.05, y + 0.12, q.y)
		c.p[i] = q
	c.normals()
	c.r = c.p.duplicate()
	c.cut(func(p: Vector3) -> float: return (Vector2(p.x / 0.074, (p.y - y + 0.028) / 0.108).length() - 1.0) * 0.08 if p.z > 0.0 else 1.0)
	c.cut(func(p: Vector3) -> float: return 0.02 + absf(p.x) - 0.1 * (ny + 0.03 - p.y) if p.z > 0.0 and p.y < ny + 0.03 else 1.0)
	c.cut(func(p: Vector3) -> float: return p.y - (ny - 0.085 - 0.03 * smoothstep(0.0, -0.1, p.z) + 0.06 * smoothstep(0.1, 0.2, absf(p.x))))
	for i in c.p.size():
		c.p[i] += c.n[i] * 0.0022 * sin(c.r[i].y * 120.0 + absf(c.r[i].x) * 60.0) * smoothstep(y - 0.03, ny, c.r[i].y)
	c.normals()
	return sew(c, [patch(c, [func(p: Vector3) -> float: return 0.012 - (Vector2(p.x / 0.074, (p.y - y + 0.028) / 0.108).length() - 1.0) * 0.08 if p.z > 0.0 else -1.0], 0.003, 1)], 0.012)


# --- Hair ---------------------------------------------------------------------

func _hair_weights(p: Vector3) -> Dictionary:
	var ny: float = m["neck_y"]
	var head := smoothstep(ny - 0.02, ny + 0.1, p.y)
	return {6: head, 5: (1.0 - head) * 0.4, 4: (1.0 - head) * 0.6}


## Long hair down the back, worn with a cropped front.
func _mane() -> Cloth:
	var y := eye()
	var ny: float = m["neck_y"]
	var all := Cloth.new()
	for layer in 3:
		var rows := []
		var k := layer / 2.0
		for j in 22:
			var v := j / 21.0
			var row := []
			var h := lerpf(y + 0.075 - 0.03 * k, ny - 0.2 - 0.05 * k, v)
			for i in 45:
				var u := i / 22.0 - 1.0
				var a := u * (1.75 - 0.35 * k - 0.2 * v)
				var out := smoothstep(0.0, 0.25, v)
				var r := Vector2(lerpf(0.06, 0.094, out) + 0.035 * smoothstep(0.45, 0.8, v), lerpf(0.09, 0.118, out) + 0.028 * smoothstep(0.4, 0.8, v))
				var lock := 0.006 * sin(u * (17.0 + layer * 5.0) + v * 2.0 + layer) + 0.003 * sin(u * 43.0 + v * 5.0)
				var q := Vector3(sin(a) * (r.x + lock + 0.007 * k), h - 0.03 * absf(u) - (0.035 * absf(sin(u * 11.0 + layer)) * smoothstep(0.7, 1.0, v)), -0.02 - cos(a) * (r.y + lock + 0.007 * k))
				q.z -= 0.03 * smoothstep(0.55, 1.0, v)
				row.append(q)
			rows.append(row)
		var c := rings(rows, _hair_weights, false)
		c.measure()
		c.hem(0.008)
		all.append(c)
	return all


func _tail() -> Cloth:
	var y := eye()
	var all := Cloth.new()
	for layer in 3:
		var rows := []
		for j in 18:
			var v := j / 17.0
			var mid := Vector3((layer - 1) * 0.012 * v, y + 0.055 - 0.36 * v * v - 0.03 * v, -0.115 - 0.13 * sin(minf(v * 2.2, 1.0) * PI * 0.5) + 0.05 * v)
			var r := 0.017 + 0.03 * smoothstep(0.0, 0.3, v) - 0.044 * smoothstep(0.55, 1.0, v)
			var row := []
			for i in 14:
				var a := TAU * i / 14.0
				var l := 1.0 + 0.16 * sin(a * 4.0 + layer * 2.0 + v * 3.0)
				row.append(mid + Vector3(cos(a) * r * l, 0, sin(a) * r * l * 0.8))
			rows.append(row)
		var c := rings(rows, _hair_weights, true)
		all.append(c)
	var band := []
	for h in [0.012, 0.012, -0.012, -0.012]:
		var row := []
		var r: float = 0.022 if band.size() in [1, 2] else 0.012
		for i in 14:
			var a := TAU * i / 14.0
			row.append(Vector3(cos(a) * r, y + 0.052 + h, -0.122 + sin(a) * r))
		band.append(row)
	all.append(rings(band, _hair_weights, true, 1))
	return all


# --- Leather, corsets, piping -------------------------------------------------

## A fitted leather jacket, zipped up, with a standing collar and quilting.
func _moto() -> Cloth:
	var c := top(0.98, 0.017, 13, {"folds": 0.0022, "sleeve": [0.058, 0.047], "hem": 0.93, "neck": 0.08})
	var ny: float = m["neck_y"]
	var x := [collar(c, [[-0.004, -0.01], [-0.008, 0.03], [-0.004, 0.038], [0.004, 0.036], [0.006, 0.0]], 0.012, 1)]
	x.append(patch(c, [func(p: Vector3) -> float: return minf(0.0045 - absf(p.x), p.z)], 0.004, 2))
	x.append(patch(c, [func(p: Vector3) -> float: return minf(minf(0.02 - absf(p.x), absf(p.x) - 0.007), p.z)], 0.003, 1))
	for s in [-1.0, 1.0]:
		# yoke panel, slanted chest pocket and side panel
		x.append(patch(c, [func(p: Vector3) -> float: return minf(minf(p.y - (ny - 0.12 + 0.18 * absf(p.x)), 0.26 - arm(p)), p.x * s - 0.03) if p.z > -0.03 else -1.0], 0.005, 1))
		x.append(patch(c, [func(p: Vector3) -> float: return minf(minf(0.004 - absf(p.y - (ny - 0.2 - (p.x * s - 0.09) * 0.45)), 0.042 - absf(p.x * s - 0.095)), p.z)], 0.004, 2))
		x.append(patch(c, [func(p: Vector3) -> float: return minf(p.x * s - 0.098 - 0.25 * maxf(0.0, p.y - 1.15), 1.33 - p.y) if arm(p) < 0.0 else -1.0], 0.003, 1))
		# ribs of quilting on the upper arms
		for k in 4:
			x.append(patch(c, [func(p: Vector3) -> float: return minf(0.011 - absf(arm(p) - 0.28 - k * 0.055) * 0.48, p.x * s) if p.y > 1.42 or p.z > -0.04 else -1.0], 0.004, 0))
	x.append(patch(c, [func(p: Vector3) -> float: return arm(p) - 0.9], 0.004, 1))
	x.append(patch(c, [func(p: Vector3) -> float: return 0.965 - p.y], 0.004, 1))
	return sew(c, x, 0.009)


func _corset() -> Cloth:
	var ny: float = m["neck_y"]
	var w: float = m["waist_y"]
	var line := func(p: Vector3) -> float: return ny - 0.155 - 0.045 * exp(-pow(p.x / 0.03, 2.0)) - 0.03 * smoothstep(0.09, 0.15, absf(p.x)) - p.y
	var c := _over([line, func(p: Vector3) -> float: return p.y - w + 0.035 - 0.05 * absf(p.x) if arm(p) < 0.0 else -1.0], 0.009, 9)
	var x := []
	for s in [-1.0, 1.0]:
		for q in [0.035, 0.085]:
			x.append(patch(c, [func(p: Vector3) -> float: return minf(0.0035 - absf(p.x * s - q - 0.12 * absf(p.y - 1.12)), p.z)], 0.004, 1))
	x.append(patch(c, [func(p: Vector3) -> float: return 0.009 - line.call(p)], 0.004, 1))
	for k in 6:
		x.append(stud(c, 0.0, w + 0.03 + k * 0.042, Vector3(0.026, 0.007, 0.006), 2))
	for e in x:
		c.append(e)
	return c


## Fine raised lines down the arms, sides and legs of a suit.
func _piping() -> Cloth:
	var c := top(0.97, 0.013, 7, {"hem": 0.985, "neck": 0.078})
	var l := _legs(0.0105, 6, 0.16)
	var ny: float = m["neck_y"]
	var o := Cloth.new()
	for s in [-1.0, 1.0]:
		o.append(patch(c, [func(p: Vector3) -> float: return minf(0.0042 - absf(p.z + 0.055 - 0.02 * sin(arm(p) * 9.0)), minf(p.x * s, 0.93 - arm(p))) if arm(p) > 0.12 and p.y > 1.44 else -1.0], 0.005))
		o.append(patch(c, [func(p: Vector3) -> float: return minf(0.0042 - absf(p.x * s - 0.088 - 0.38 * absf(p.y - 1.13)), minf(p.z + 0.01, ny - 0.13 - p.y)) if arm(p) < 0.06 else -1.0], 0.005))
		o.append(patch(l, [func(p: Vector3) -> float: return minf(0.0048 - absf(p.z + 0.03 - (0.9 - p.y) * 0.12), minf(p.x * s - 0.09, 0.9 - p.y)) if p.y > 0.42 else -1.0], 0.005))
	return o


func _tie() -> Cloth:
	var c := top(0.3, 0.017, 18, {"hem": 0.98, "neck": 0.07})
	var ny: float = m["neck_y"]
	return patch(c, [func(p: Vector3) -> float: return minf(minf(0.012 + 0.03 * clampf((ny - 0.05 - p.y) / 0.4, 0.0, 1.0) - absf(p.x), p.y - 1.06 - absf(p.x)), minf(ny + 0.02 - p.y, p.z))], 0.008, 0)


## A raised badge over the chest. The shader trims it to the emblem's shape.
func _badge() -> Cloth:
	var c := top(0.2, 0.013, 17, {"hem": 1.1, "neck": 0.07})
	return patch(c, [func(p: Vector3) -> float: return minf(0.14 - absf(p.x), minf(0.13 - absf(p.y - m["neck_y"] + 0.17), p.z))], 0.003, 0)


## A thin strap across the chest, for quivers and sheaths.
func _strap() -> Cloth:
	var c := _over([func(p: Vector3) -> float: return 0.017 - absf(p.x * 0.8 + (p.y - m["waist_y"] - 0.27)) if arm(p) < 0.02 else -1.0], 0.025, 16)
	c.append(stud(c, 0.05, m["waist_y"] + 0.23, Vector3(0.036, 0.036, 0.01), 2))
	return c


# --- Armour -------------------------------------------------------------------

## Separate moulded plates over the chest, belly and back.
func _plates() -> Cloth:
	var c := top(0.3, 0.014, 16, {"hem": 0.95, "neck": 0.095})
	var ny: float = m["neck_y"]
	var w: float = m["waist_y"]
	var o := Cloth.new()
	for s in [-1.0, 1.0]:
		o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(p.x * s - 0.006, 0.02 - arm(p) * 0.4), minf(p.y - (ny - 0.225 - 0.12 * absf(p.x)), minf(ny - 0.045 - 0.1 * absf(p.x) - p.y, p.z + 0.03)))], 0.019, 0))
		for k in 3:
			var y0 := ny - 0.262 - k * 0.062
			o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(p.x * s - 0.005, 0.062 - p.x * s), minf(0.027 - absf(p.y - y0 + absf(p.x) * 0.15), p.z))], 0.014, 0))
			o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(p.x * s - 0.07, 0.29 - absf(p.x)), minf(0.026 - absf(p.y - y0 - 0.012 + absf(p.x) * 0.25), p.z + 0.1)) if arm(p) < 0.0 else -1.0], 0.012, 1))
		o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(p.x * s - 0.012, -arm(p) * 0.4), minf(minf(p.y - ny + 0.3, ny - 0.06 - p.y), -0.07 - p.z))], 0.016, 0))
	o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(0.01 - absf(p.x), -0.08 - p.z), minf(p.y - w - 0.02, ny - 0.05 - p.y))], 0.013, 1))
	return o


func _pauldrons() -> Cloth:
	var o := Cloth.new()
	for k in 2:
		var c := shell(func(p: Vector3) -> float: return minf(minf(arm(p) + 0.28, 0.5 - arm(p)), p.y - 1.26), 0.034 - k * 0.01, 22)
		c.cut(func(p: Vector3) -> float: return minf(arm(p) + 0.16 - k * 0.2, 0.17 + k * 0.17 - arm(p)))
		c.cut(func(p: Vector3) -> float: return p.y - (m["neck_y"] - 0.125 - 0.02 * k))
		o.append(sew(c, [patch(c, [func(p: Vector3) -> float: return 0.02 - (0.17 + k * 0.17 - arm(p)) * 0.4], 0.004, 1)], 0.012))
	return o


## Thigh plates, knee caps and shin guards.
func _greaves() -> Cloth:
	var c := _legs(0.02, 14, 0.12, {"leg": [0.078, 0.064]})
	var o := Cloth.new()
	for s in [-1.0, 1.0]:
		var mid := func(p: Vector3) -> float: return p.x * s - 0.115
		o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(0.82 - p.y - 0.4 * maxf(0.0, -mid.call(p)), p.y - 0.63), minf(p.z + 0.035, mid.call(p) + 0.06))], 0.014, 0))
		o.append(patch(c, [func(p: Vector3) -> float: return (1.0 - Vector2(mid.call(p) / 0.05, (p.y - 0.535) / 0.062).length()) * 0.05 if p.z > -0.03 and p.x * s > 0.0 else -1.0], 0.021, 1))
		o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(0.46 - p.y, p.y - 0.17), minf(p.z + 0.055, p.x * s))], 0.016, 0))
	return o


## Raised leather sections, as on the screen-used speedster and hero suits.
func _panels() -> Cloth:
	var c := top(0.97, 0.0115, 8, {"hem": 0.985, "neck": 0.085})
	var l := _legs(0.0095, 6, 0.16)
	var ny: float = m["neck_y"]
	var o := Cloth.new()
	for s in [-1.0, 1.0]:
		# chest, ribs, belly, shoulder blades
		o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(p.x * s - 0.004, 0.02 - arm(p) * 0.4), minf(p.y - (ny - 0.24 - 0.1 * absf(p.x)), minf(ny - 0.075 - 0.12 * absf(p.x) - p.y, p.z + 0.02)))], 0.004, 0))
		o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(p.x * s - 0.062 - 0.1 * absf(p.y - 1.15), ny - 0.275 - 0.25 * absf(p.x) - p.y), minf(p.z + 0.02, p.y - 1.03)) if arm(p) < 0.0 else -1.0], 0.004, 1))
		o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(p.x * s - 0.012, 0.15 - p.x * s), minf(minf(p.y - ny + 0.3, ny - 0.09 - p.y), -0.05 - p.z))], 0.004, 0))
		# shoulder caps, upper arms and forearms
		o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(arm(p) - 0.04, 0.2 - arm(p)) * 0.5, minf(p.x * s, p.y - 1.4)) if p.y > 1.38 else -1.0], 0.005, 0))
		o.append(patch(c, [func(p: Vector3) -> float: return minf(minf(arm(p) - 0.235, 0.42 - arm(p)) * 0.5, minf(p.x * s, p.z + 0.075))], 0.004, 1))
		# thighs
		o.append(patch(l, [func(p: Vector3) -> float: return minf(minf(0.8 - p.y + 0.5 * (p.x * s - 0.1), p.y - 0.6), minf(p.z + 0.03, 0.055 - absf(p.x * s - 0.115)))], 0.004, 1))
	return o


## Tight curls: a rounded cloud of hair.
func _curls() -> Cloth:
	var y := eye()
	var c := _skull(0.02, 16)
	c.cut(func(p: Vector3) -> float: return p.y - (y + 0.045) if p.z > 0.02 else p.y - (y - 0.045 - 0.35 * maxf(0.0, -p.z)))
	for i in c.p.size():
		var q := c.p[i]
		var bump := sin(q.x * 150.0) * sin(q.y * 140.0) * sin(q.z * 145.0)
		var full := smoothstep(y - 0.05, y + 0.09, q.y)
		c.p[i] = q + c.n[i] * (0.034 * full + 0.009 * bump)
	c.normals()
	return c


## A gorilla's head: heavy brow, muzzle and a crest.
func _ape() -> Cloth:
	var y := eye()
	var c := _skull(0.012, 14)
	for i in c.p.size():
		var q := c.p[i]
		var f := smoothstep(0.0, 0.07, q.z)
		q.z += f * 0.07 * exp(-pow((q.y - y + 0.075) / 0.042, 2.0)) * exp(-pow(q.x / 0.055, 2.0))
		q.z += f * 0.032 * exp(-pow((q.y - y - 0.024) / 0.016, 2.0)) * exp(-pow(q.x / 0.075, 4.0))
		q.x *= 1.0 + 0.3 * exp(-pow((q.y - y + 0.085) / 0.05, 2.0))
		q.y += 0.055 * exp(-pow(q.x / 0.04, 2.0)) * smoothstep(y + 0.05, y + 0.12, q.y)
		c.p[i] = q
	c.normals()
	c.r = c.p.duplicate()
	c.cut(func(p: Vector3) -> float: return _eyes(p, 0.02, 0.01) if p.y > y - 0.02 else 1.0)
	var x := [patch(c, [func(p: Vector3) -> float: return minf(minf(p.z - 0.055, 0.068 - absf(p.x)), minf(y + 0.034 - p.y, p.y - y + 0.13))], 0.002, 1)]
	for s in [-1.0, 1.0]:
		x.append(stud(c, 0.013 * s, y - 0.048, Vector3(0.013, 0.01, 0.002), 3, 8))
	x.append(patch(c, [func(p: Vector3) -> float: return minf(0.0022 - absf(p.y - y + 0.09), minf(0.045 - absf(p.x), p.z - 0.05))], 0.004, 3))
	return sew(c, x, 0.004)


## A great white's head with a gaping grin, and the fin down the back.
func _shark() -> Cloth:
	var y := eye()
	var ny: float = m["neck_y"]
	var c := _skull(0.02, 18)
	for i in c.p.size():
		var q := c.p[i]
		var f := smoothstep(-0.02, 0.08, q.z)
		q.z += f * (0.13 * exp(-pow((q.y - y + 0.012) / 0.045, 2.0)) * exp(-pow(q.x / 0.05, 2.0)) + 0.05 * exp(-pow((q.y - y + 0.1) / 0.03, 2.0)) * exp(-pow(q.x / 0.06, 2.0)))
		q.x *= 1.0 + 0.3 * smoothstep(y + 0.05, ny, q.y)
		c.p[i] = q
	c.normals()
	c.r = c.p.duplicate()
	c.cut(func(p: Vector3) -> float: return _eyes(p, 0.018, 0.012) if p.y > y - 0.02 and absf(p.x) > 0.012 else 1.0)
	var x := [patch(c, [func(p: Vector3) -> float: return minf(y - 0.045 - p.y, p.z + 0.03 - 0.3 * absf(p.x))], 0.002, 1)]
	x.append(patch(c, [func(p: Vector3) -> float: return minf(0.013 - absf(p.y - y + 0.068 - 1.6 * p.x * p.x), minf(0.066 - absf(p.x), p.z))], 0.003, 3))
	for i in 11:
		var u := (i - 5) * 0.0105
		for d in [1.0, -1.0]:
			var at := Vector3(u, y - 0.068 + 1.6 * u * u + 0.011 * d, 0.0)
			var k := _on(c, at.x, at.y)
			x.append(_spike(c.p[k] + c.n[k] * 0.003, (Vector3(0, -d, 0.25)).normalized(), 0.015, 0.0052, 2))
	var o := sew(c, x, 0.004)
	var rows := []
	for j in 9:
		var v := j / 8.0
		var row := []
		for i in 12:
			var a := TAU * i / 12.0
			row.append(Vector3(cos(a) * 0.022 * (1.0 - v), ny - 0.17 + sin(a) * 0.13 * (1.0 - v * 0.93) - 0.06 * v * v, -0.09 - 0.2 * v))
		rows.append(row)
	o.append(rings(rows, func(_p: Vector3) -> Dictionary: return {4: 1.0}))
	return o


## A cone of bone, claw or tooth that moves with the body under it.
func _spike(at: Vector3, dir: Vector3, length: float, r: float, id := 0) -> Cloth:
	var w := _weights(at)
	var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := dir.cross(u)
	var rows := []
	for j in 5:
		var t := j / 4.0
		var row := []
		for i in 7:
			var a := TAU * i / 7.0
			row.append(at + dir * length * t + (u * cos(a) + v * sin(a)) * r * (1.0 - t) * (1.0 - 0.2 * t))
		rows.append(row)
	var c := rings(rows, func(_p: Vector3) -> Dictionary: return w, true, id)
	if c.n[0].dot(c.p[0] - at) < 0.0:
		_flip(c)
	return c


## Doomsday's bone growths: knuckles, elbows, shoulders, brow, chest and knees.
func _spikes() -> Cloth:
	var o := Cloth.new()
	var ny: float = m["neck_y"]
	var y := eye()
	for s in [-1.0, 1.0]:
		for d in [[Vector3(0.2, 1.52, -0.04), Vector3(0.35, 0.95, 0.0), 0.15, 0.036], [Vector3(0.15, 1.55, -0.05), Vector3(0.15, 1.0, -0.2), 0.11, 0.03],
			[Vector3(0.26, 1.5, -0.03), Vector3(0.8, 0.7, 0.0), 0.1, 0.028], [Vector3(0.463, 1.455, -0.08), Vector3(0.3, 0.1, -1.0), 0.14, 0.028],
			[Vector3(0.36, 1.49, -0.05), Vector3(0.2, 1.0, 0.0), 0.07, 0.022], [Vector3(0.115, 0.53, 0.04), Vector3(0.1, 0.25, 1.0), 0.1, 0.034],
			[Vector3(0.05, y + 0.045, 0.07), Vector3(0.35, 0.5, 0.8), 0.05, 0.015], [Vector3(0.068, y + 0.03, 0.04), Vector3(0.8, 0.5, 0.4), 0.05, 0.014],
			[Vector3(0.035, y - 0.1, 0.06), Vector3(0.4, -0.8, 0.5), 0.035, 0.012], [Vector3(0.09, ny - 0.19, 0.11), Vector3(0.3, 0.2, 1.0), 0.05, 0.026]]:
			var a: Vector3 = d[0] * Vector3(s, 1, 1)
			o.append(_spike(a, (d[1] * Vector3(s, 1, 1)).normalized(), d[2], d[3]))
		for i in 4:
			o.append(_spike(Vector3(0.79 * s, 1.475, -0.075 + i * 0.022), Vector3(0.7 * s, 0.7, 0), 0.05, 0.012))
	for i in 6:
		o.append(_spike(Vector3(0, ny - 0.06 - i * 0.075, -0.1), Vector3(0, 0.25, -1), 0.09 - i * 0.008, 0.024))
	return o


## Swept metal crests for an armoured mask.
func _crest() -> Cloth:
	var y := eye()
	var o := Cloth.new()
	for d in [[0.0, 0.1, 0.16, 0.05], [0.045, 0.085, 0.13, 0.035], [-0.045, 0.085, 0.13, 0.035], [0.09, 0.03, 0.12, 0.03], [-0.09, 0.03, 0.12, 0.03]]:
		var rows := []
		for j in 7:
			var t := j / 6.0
			var row := []
			for i in 10:
				var a := TAU * i / 10.0
				row.append(Vector3(d[0] * (1.0 + 0.3 * t) + cos(a) * 0.012 * (1.0 - t), y + d[1] + 0.03 + 0.06 * t * t + sin(a) * d[3] * (1.0 - t), 0.03 - d[2] * 1.5 * t))
			rows.append(row)
		var c := rings(rows, func(_p: Vector3) -> Dictionary: return {6: 1.0})
		if c.n[12].dot(c.p[12] - c.p[17]) < 0.0:
			_flip(c)
		o.append(c)
	return o


## A flat, pointed vane (helmet wings, crests).
func _blade(at: Vector3, dir: Vector3, length: float, r: float, id := 0) -> Cloth:
	var d := dir.normalized()
	var side := d.cross(Vector3.RIGHT).normalized()
	var rows := []
	for j in 6:
		var t := j / 5.0
		var w := r * sin(lerpf(0.5, PI, t)) * 1.1
		var row := []
		for i in 8:
			var a := TAU * i / 8.0
			row.append(at + d * length * t + side * cos(a) * w + Vector3.RIGHT * sin(a) * w * 0.22)
		rows.append(row)
	var c := rings(rows, func(_p: Vector3) -> Dictionary: return {6: 1.0}, true, id)
	if c.n[8 * 2 + 1].dot(c.p[8 * 2 + 1] - at - d * length * 0.4) < 0.0:
		_flip(c)
	return c


func _cap() -> Cloth:
	var y := eye()
	var c := _skull(0.013, 16)
	c.cut(func(p: Vector3) -> float: return p.y - y - 0.036)
	var rows := []
	for k in 6:
		var t := k / 5.0
		var row := []
		for i in 15:
			var a := lerpf(0.42, PI - 0.42, i / 14.0)
			row.append(Vector3(cos(a) * 0.09 * (1.0 - 0.05 * t), y + 0.043 - 0.022 * t * sin(a) - 0.02 * absf(cos(a)) * t, 0.0 + sin(a) * (0.1 + 0.075 * t)))
		rows.append(row)
	var b := rings(rows, func(_p: Vector3) -> Dictionary: return {6: 1.0}, false, 1)
	b.measure()
	b.hem(0.004)
	return sew(c, [patch(c, [func(p: Vector3) -> float: return y + 0.052 - p.y], 0.002, 1), b], 0.004)


func _beanie() -> Cloth:
	var y := eye()
	var c := _skull(0.016, 20)
	c.cut(func(p: Vector3) -> float: return p.y - y - 0.03 - 0.12 * minf(0.0, p.z + 0.02))
	return sew(c, [patch(c, [func(p: Vector3) -> float: return y + 0.066 - p.y - 0.12 * minf(0.0, p.z + 0.02) * -1.0], 0.007, 1)], 0.006)


## A scarf tied over the nose and mouth.
func _bandana() -> Cloth:
	var y := eye()
	var ny: float = m["neck_y"]
	var c := _skull(0.012, 20)
	c.cut(func(p: Vector3) -> float: return y - 0.022 - p.y - 0.15 * absf(p.x))
	c.cut(func(p: Vector3) -> float: return p.y - (ny + 0.07 - 0.075 * smoothstep(0.0, 0.1, p.z)))
	return sew(c, [], 0.004)


func _patterns() -> Dictionary:
	return {"cap": _cap, "beanie": _beanie, "bandana": _bandana,
		"panels": _panels, "curls": _curls, "ape": _ape, "shark": _shark, "spikes": _spikes, "crest": _crest,
		"tee": _tee, "under": _under, "shirt": _shirt, "hoodie": _hoodie, "jacket": _jacket, "coat": _coat,
		"trousers": _trousers, "tucked": _tucked, "shorts": _shorts, "tights": _tights, "skirt": _skirt,
		"belt": _belt, "utility": _utility, "shoes": _shoes, "boots": _boots, "gloves": _gloves,
		"gauntlets": _gauntlets, "suit": _suit, "yoke": _yoke, "chevron": _chevron, "sash": _sash,
		"vest": _vest, "cape": _cape, "mask": _mask, "cowl": _cowl, "fullmask": _fullmask, "halfmask": _halfmask,
		"helmet": _helmet, "lenses": _lenses, "goggles": _goggles, "shades": _shades, "hood": _hood, "mane": _mane,
		"tail": _tail, "moto": _moto, "corset": _corset, "piping": _piping, "tie": _tie, "badge": _badge,
		"strap": _strap, "plates": _plates, "pauldrons": _pauldrons, "greaves": _greaves}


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
