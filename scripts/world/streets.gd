class_name Streets
extends RefCounted
## One city's street network. Every street, kerb, lamp, parked car, lane of
## traffic and line on the map comes from here.
##
## It starts as rows of junctions, then each city bends them its own way:
## districts turned at an angle, avenues that curve, ring roads, and streets
## closed off as walkways so blocks join up. Blocks are then relaxed back
## towards square, so buildings still fit. The middle of town and the four
## avenues the highways arrive on stay where they were.

const CELL := 80.0
const ROAD := 16.0
const KERB := ROAD * 0.5
const STEPS := 8                 # straight pieces per street between junctions
const HASH := 40.0

## turns: districts turned about a point [x, z, radius, degrees] (metres from
## the centre); waves: avenues that bend [along x?, metres, wavelength, phase];
## round: how far the outer streets are pulled into rings; uneven: how much
## the width of blocks varies; closed: the share of streets made walkways.
const LAYOUTS := [
	# Star City: downtown and the Glades were laid out at different angles.
	{"turns": [[-340, -310, 460, -34], [350, 340, 460, 33], [370, -350, 320, 18]], "waves": [[true, 30, 900, 0.6]], "round": 0.35, "uneven": 17, "closed": 0.3},
	# Central City: ring roads round the middle.
	{"turns": [[-360, 350, 340, 18]], "waves": [], "round": 1.0, "uneven": 14, "closed": 0.26},
	# National City: long boulevards sweeping along the coast.
	{"turns": [[-370, -360, 400, 28]], "waves": [[true, 80, 1150, 0.0], [false, 62, 1000, 1.0]], "round": 0.4, "uneven": 20, "closed": 0.3},
	# Freeland: two old neighbourhoods that never lined up.
	{"turns": [[330, -340, 470, -34], [-350, 340, 420, 28]], "waves": [[false, 34, 760, 0.4]], "round": 0.35, "uneven": 16, "closed": 0.32},
	# Gotham: crooked, patched together over centuries.
	{"turns": [[-360, -350, 390, 36], [-350, 330, 390, -30], [360, 360, 350, 32], [380, -340, 350, -28]], "waves": [[true, 26, 520, 0.9]], "round": 0.35, "uneven": 20, "closed": 0.36},
	# Smallville: lanes that wander between the fields.
	{"turns": [[340, 340, 400, -26]], "waves": [[true, 72, 700, 0.5], [false, 66, 820, 1.7]], "round": 0.5, "uneven": 20, "closed": 0.5},
	# Keystone City: streets that follow the bend of the river.
	{"turns": [[360, 350, 380, 28]], "waves": [[true, 105, 1350, 1.2], [false, 34, 900, 0.0]], "round": 0.3, "uneven": 18, "closed": 0.3},
	# Metropolis: grand circles and crescents.
	{"turns": [], "waves": [], "round": 1.25, "uneven": 10, "closed": 0.22},
	# Blue Valley: winding suburban streets.
	{"turns": [[-340, 340, 380, 28]], "waves": [[true, 60, 560, 0.3], [false, 60, 610, 2.0]], "round": 0.7, "uneven": 14, "closed": 0.44},
]

static var _cache := {}

var centre := Vector2.ZERO
var n := 14                       # blocks per side
var nodes := PackedVector2Array() # junctions, (n + 1) x (n + 1)
var edges: Array = []             # {a, b, pts, cum, length, open, along_x}
var adj: Array = []               # junction -> [[edge, leaves from its a end], ...]
var pavements: Array = []         # block -> kerb outline
var outline := PackedVector2Array()
var corners: Array[Vector2i] = [] # corner blocks, laid out as parks
var _hash := {}


## The streets of a city (the same every time).
static func for_city(index: int, at: Vector2, blocks: int, fixed_blocks: Array) -> Streets:
	if not _cache.has(index):
		var s := Streets.new()
		s.centre = at
		s.n = blocks
		s._lay_out(LAYOUTS[index], fixed_blocks, index)
		s._make_edges()
		s._close_some(index, float(LAYOUTS[index]["closed"]), fixed_blocks)
		s._finish()
		_cache[index] = s
	return _cache[index]


## A plain grid, for the small realms.
static func plain(rect: Rect2) -> Streets:
	var s := Streets.new()
	s.centre = rect.get_center()
	s.n = int(rect.size.x / CELL)
	for j in s.n + 1:
		for i in s.n + 1:
			s.nodes.append(rect.position + Vector2(i, j) * CELL)
	s._make_edges()
	s._finish()
	return s


# --- Building it ---------------------------------------------------------------

func node_id(i: int, j: int) -> int:
	return j * (n + 1) + i


func h_edge(i: int, j: int) -> int:
	return j * n + i


func v_edge(i: int, j: int) -> int:
	return n * (n + 1) + j * (n + 1) + i


func _is_fixed(i: int, j: int) -> bool:
	var m := n / 2
	return (absi(i - m) <= 1 and absi(j - m) <= 1) or (i == m and (j == 0 or j == n)) or (j == m and (i == 0 or i == n))


func _lay_out(layout: Dictionary, fixed_blocks: Array, index: int) -> void:
	var half := n * CELL * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + index
	var shift_x := PackedFloat32Array()
	var shift_z := PackedFloat32Array()
	for k in n + 1:
		var free := 0.0 if absi(k - n / 2) <= 1 or k == 0 or k == n else float(layout["uneven"])
		shift_x.append(rng.randf_range(-free, free))
		shift_z.append(rng.randf_range(-free, free))
	var want := PackedVector2Array()
	var fixed := PackedByteArray()
	for j in n + 1:
		for i in n + 1:
			var p := Vector2(i, j) * CELL - Vector2(half, half)
			var home := p
			# Nothing moves where a highway comes in.
			var calm := 1.0
			for gate in [Vector2(half, 0), Vector2(-half, 0), Vector2(0, half), Vector2(0, -half)]:
				calm *= smoothstep(40.0, 330.0, home.distance_to(gate))
			calm *= smoothstep(60.0, 300.0, home.length())
			for w in layout["waves"]:
				var t: float = (home.y if w[0] else home.x) / float(w[2]) * TAU + float(w[3])
				var shift: float = (sin(t) - sin(float(w[3]))) * float(w[1])
				p += Vector2(shift, 0) if w[0] else Vector2(0, shift)
			for turn in layout["turns"]:
				var at := Vector2(turn[0], turn[1])
				var d := home.distance_to(at) / float(turn[2])
				if d < 1.0:
					var k := 1.0 - smoothstep(0.35, 1.0, d)
					p += (home - at).rotated(deg_to_rad(float(turn[3])) * k) - (home - at)
			var r := home.length()
			if r > 1.0:
				# Square loops of streets drawn in towards circles.
				var ring := maxf(absf(home.x), absf(home.y))
				p += (home * (ring / r) - home) * float(layout["round"]) * smoothstep(80.0, 400.0, ring) * 0.75
			p = home + (p - home) * calm + Vector2(shift_x[i], shift_z[j]) * minf(1.0, calm * 2.0)
			var edge := half + 14.0
			want.append(p.clamp(Vector2(-edge, -edge), Vector2(edge, edge)))
			fixed.append(1 if _is_fixed(i, j) else 0)
			if _is_fixed(i, j):
				want[want.size() - 1] = home
	# Pull every block back towards a true square; landmark blocks hardest,
	# since their rooms can't be squeezed.
	nodes = want.duplicate()
	var weights := PackedFloat32Array()
	for j in n:
		for i in n:
			weights.append(9.0 if fixed_blocks.has(Vector2i(i, j)) else 1.0)
	var corner := [Vector2(-40, -40), Vector2(40, -40), Vector2(-40, 40), Vector2(40, 40)]
	for step in 36:
		var sum := PackedVector2Array()
		sum.resize(nodes.size())
		var total := PackedFloat32Array()
		total.resize(nodes.size())
		var pull := 0.5 if step < 26 else 0.12
		for k in nodes.size():
			sum[k] = want[k] * pull
			total[k] = pull
		for j in n:
			for i in n:
				var a := j * (n + 1) + i
				var c := a + n + 1
				var pa := nodes[a]
				var pb := nodes[a + 1]
				var pc := nodes[c]
				var pd := nodes[c + 1]
				var mid := (pa + pb + pc + pd) * 0.25
				var x_axis := (pb - pa + pd - pc + (pa - pc + pb - pd).rotated(PI * 0.5)).normalized()
				var w := weights[j * n + i]
				# Square corners; blocks may stay longer one way than the other.
				var own := 0.0 if w > 1.0 else 0.75
				var y_axis := right_of(x_axis) * lerpf(40.0, clampf(((pc - pa) + (pd - pb)).length() * 0.25, 31.0, 56.0), own)
				x_axis *= lerpf(40.0, clampf(((pb - pa) + (pd - pc)).length() * 0.25, 31.0, 56.0), own)
				sum[a] += (mid - x_axis - y_axis) * w
				sum[a + 1] += (mid + x_axis - y_axis) * w
				sum[c] += (mid - x_axis + y_axis) * w
				sum[c + 1] += (mid + x_axis + y_axis) * w
				total[a] += w
				total[a + 1] += w
				total[c] += w
				total[c + 1] += w
		for k in nodes.size():
			if fixed[k] == 0:
				nodes[k] = (sum[k] / total[k]).clamp(Vector2(-half - 14.0, -half - 14.0), Vector2(half + 14.0, half + 14.0))
	for k in nodes.size():
		nodes[k] += centre


func _tangent(i: int, j: int, along_x: bool) -> Vector2:
	var at := i if along_x else j
	var step := Vector2i(1, 0) if along_x else Vector2i(0, 1)
	var here := Vector2i(i, j)
	if at == 0 or at == n:
		if _is_fixed(i, j):
			return Vector2(step) * CELL      # straight out to the highway
		var other := here + step if at == 0 else here - step
		return (nodes[node_id(other.x, other.y)] - nodes[node_id(i, j)]) * (1.0 if at == 0 else -1.0)
	var next := here + step
	var prev := here - step
	return (nodes[node_id(next.x, next.y)] - nodes[node_id(prev.x, prev.y)]) * 0.5


func _make_edges() -> void:
	for j in n + 1:
		for i in n:
			_add_edge(i, j, i + 1, j, true)
	for j in n:
		for i in n + 1:
			_add_edge(i, j, i, j + 1, false)


func _add_edge(i0: int, j0: int, i1: int, j1: int, along_x: bool) -> void:
	var a := nodes[node_id(i0, j0)]
	var b := nodes[node_id(i1, j1)]
	var ta := _tangent(i0, j0, along_x)
	var tb := _tangent(i1, j1, along_x)
	var pts := PackedVector2Array()
	var cum := PackedFloat32Array()
	var length := 0.0
	for k in STEPS + 1:
		pts.append(a.bezier_interpolate(a + ta / 3.0, b - tb / 3.0, b, float(k) / STEPS))
		if k > 0:
			length += pts[k - 1].distance_to(pts[k])
		cum.append(length)
	edges.append({"a": node_id(i0, j0), "b": node_id(i1, j1), "pts": pts, "cum": cum, "length": length, "open": true, "along_x": along_x})


## Closes some streets to traffic. A junction keeps at least three ways out,
## or two that run straight through. Landmarks and the main avenues keep all
## their streets, and the four corners of the city become parks.
func _close_some(index: int, share: float, fixed_blocks: Array) -> void:
	for corner in [Vector2i(0, 0), Vector2i(n - 1, 0), Vector2i(0, n - 1), Vector2i(n - 1, n - 1)]:
		corners.append(corner)
		for s in [0 if corner.y == 0 else 2, 3 if corner.x == 0 else 1]:
			edges[side(corner.x, corner.y, s)[0]]["open"] = false
	var keep := {}
	for b in fixed_blocks:
		for s in 4:
			keep[side(b.x, b.y, s)[0]] = true
	var options: Array = []
	for j in range(1, n):
		for i in n:
			if j != n / 2:
				options.append(h_edge(i, j))
	for j in n:
		for i in range(1, n):
			if i != n / 2 and not (index == 4 and i == n / 2 + 2):   # Gotham's railway
				options.append(v_edge(i, j))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7100 + index
	for k in range(options.size() - 1, 0, -1):
		var o := rng.randi_range(0, k)
		var t: int = options[k]
		options[k] = options[o]
		options[o] = t
	var left := int(options.size() * share)
	for k in options:
		if left <= 0:
			break
		if keep.has(k):
			continue
		edges[k]["open"] = false
		if _still_works(edges[k]["a"]) and _still_works(edges[k]["b"]):
			left -= 1
		else:
			edges[k]["open"] = true


## The open streets at a junction: how many, and how many run along x.
func _ways(node: int) -> Vector2i:
	var i := node % (n + 1)
	var j := node / (n + 1)
	var out := Vector2i.ZERO
	for e in [h_edge(i - 1, j) if i > 0 else -1, h_edge(i, j) if i < n else -1]:
		if e >= 0 and edges[e]["open"]:
			out += Vector2i(1, 1)
	for e in [v_edge(i, j - 1) if j > 0 else -1, v_edge(i, j) if j < n else -1]:
		if e >= 0 and edges[e]["open"]:
			out.x += 1
	return out


func _still_works(node: int) -> bool:
	var w := _ways(node)
	return w.x >= 3 or (w.x == 2 and w.y != 1)


## False where a street just runs on (nothing to cross or stop for).
func is_junction(node: int) -> bool:
	return adj[node].size() >= 3


func _finish() -> void:
	adj.resize(nodes.size())
	for k in nodes.size():
		adj[k] = []
	for k in edges.size():
		var e: Dictionary = edges[k]
		if not e["open"]:
			continue
		adj[e["a"]].append([k, true])
		adj[e["b"]].append([k, false])
		for s in STEPS:
			var box := Rect2(e["pts"][s], Vector2.ZERO).expand(e["pts"][s + 1])
			var lo := Vector2i((box.position / HASH).floor())
			var hi := Vector2i((box.end / HASH).floor())
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					if not _hash.has(Vector2i(x, y)):
						_hash[Vector2i(x, y)] = PackedInt32Array()
					_hash[Vector2i(x, y)].append(k * STEPS + s)
	for j in n:
		for i in n:
			var sides := []
			for s in 4:
				var d := side(i, j, s)
				var rim := (s == 0 and j == 0) or (s == 1 and i == n - 1) or (s == 2 and j == n - 1) or (s == 3 and i == 0)
				sides.append([_line(d[0], d[1]), KERB if edges[d[0]]["open"] else (-KERB if rim else 0.0)])
			pavements.append(_ring(sides, 4.5))
	var around := []
	for s in 4:
		var line := PackedVector2Array()
		for k in n:
			var d := side(k if s == 0 else (n - 1 if s == 1 else (n - 1 - k if s == 2 else 0)),
				0 if s == 0 else (k if s == 1 else (n - 1 if s == 2 else n - 1 - k)), s)
			var part := _line(d[0], d[1])
			line.append_array(part if k == 0 else part.slice(1))
		around.append([line, -KERB])
	outline = _ring(around, 12.0)


## Edge on one side of a block (0 north, 1 east, 2 south, 3 west) and whether
## it runs clockwise round the block.
func side(i: int, j: int, s: int) -> Array:
	match s:
		0: return [h_edge(i, j), true]
		1: return [v_edge(i + 1, j), true]
		2: return [h_edge(i, j + 1), false]
	return [v_edge(i, j), false]


func _line(edge: int, forward: bool) -> PackedVector2Array:
	var pts: PackedVector2Array = edges[edge]["pts"]
	if not forward:
		pts = pts.duplicate()
		pts.reverse()
	return pts


static func right_of(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)


## The closed outline inside four lines, each moved in by its own amount, with
## rounded corners where two streets meet.
func _ring(sides: Array, radius: float) -> PackedVector2Array:
	var lines := []
	for s in sides:
		var src: PackedVector2Array = s[0]
		var moved := PackedVector2Array()
		for k in src.size():
			var d := (src[mini(k + 1, src.size() - 1)] - src[maxi(k - 1, 0)]).normalized()
			moved.append(src[k] + right_of(d) * float(s[1]))
		lines.append(moved)
	var corners := PackedVector2Array()     # corner k: end of side k, start of side k + 1
	var ins := PackedVector2Array()
	var outs := PackedVector2Array()
	for k in 4:
		var p: PackedVector2Array = lines[k]
		var q: PackedVector2Array = lines[(k + 1) % 4]
		var dp := (p[-1] - p[-2]).normalized()
		var dq := (q[1] - q[0]).normalized()
		var hit = Geometry2D.line_intersects_line(p[-1], dp, q[0], dq)
		corners.append(hit if hit != null else (p[-1] + q[0]) * 0.5)
		ins.append(dp)
		outs.append(dq)
	var out := PackedVector2Array()
	for k in 4:
		var before := (k + 3) % 4
		var r0 := radius if absf(float(sides[before][1])) > 0.1 and absf(float(sides[k][1])) > 0.1 else 0.0
		var r1 := radius if absf(float(sides[k][1])) > 0.1 and absf(float(sides[(k + 1) % 4][1])) > 0.1 else 0.0
		if r0 > 0.0:
			for t in [0.0, 0.25, 0.5, 0.75]:
				var a := corners[before] - ins[before] * r0
				var b := corners[before] + outs[before] * r0
				out.append(a.lerp(corners[before], t).lerp(corners[before].lerp(b, t), t))
		else:
			out.append(corners[before])
		if r0 > 0.0:
			out.append(corners[before] + outs[before] * r0)
		for p in lines[k]:
			if (p - corners[before]).dot(outs[before]) > r0 + 1.0 and (p - corners[k]).dot(ins[k]) < -r1 - 1.0:
				out.append(p)
	return out


# --- Asking it ---------------------------------------------------------------

func pavement(i: int, j: int) -> PackedVector2Array:
	return pavements[j * n + i]


## A point `metres` along an edge and the direction of the street there.
func at(edge: int, metres: float) -> Array:
	var e: Dictionary = edges[edge]
	var cum: PackedFloat32Array = e["cum"]
	var pts: PackedVector2Array = e["pts"]
	var s := clampi(cum.bsearch(metres) - 1, 0, STEPS - 1)
	var d := pts[s + 1] - pts[s]
	return [pts[s] + d * clampf((metres - cum[s]) / maxf(cum[s + 1] - cum[s], 0.001), 0.0, 1.0), d.normalized()]


## The nearest open street: {edge, along, point, dir, distance}.
func nearest(p: Vector2) -> Dictionary:
	var q := p.clamp(outline_rect().position, outline_rect().end)
	var home := Vector2i((q / HASH).floor())
	var best := INF
	var found := -1
	var where := Vector2.ZERO
	for r in 40:
		if found >= 0 and best < (r - 1) * HASH:
			break
		for x in range(home.x - r, home.x + r + 1):
			var rim := absi(x - home.x) == r
			for y in range(home.y - r, home.y + r + 1, 1 if rim or r == 0 else r * 2):
				for id in _hash.get(Vector2i(x, y), PackedInt32Array()):
					var pts: PackedVector2Array = edges[id / STEPS]["pts"]
					var c := Geometry2D.get_closest_point_to_segment(q, pts[id % STEPS], pts[id % STEPS + 1])
					var d := c.distance_to(q)
					if d < best:
						best = d
						found = id
						where = c
	var e: Dictionary = edges[found / STEPS]
	var s := found % STEPS
	return {"edge": found / STEPS, "along": e["cum"][s] + e["pts"][s].distance_to(where), "point": where,
		"dir": (e["pts"][s + 1] - e["pts"][s]).normalized(), "distance": where.distance_to(p)}


var _rect := Rect2()

func outline_rect() -> Rect2:
	if _rect.size == Vector2.ZERO:
		_rect = Rect2(outline[0], Vector2.ZERO)
		for p in outline:
			_rect = _rect.expand(p)
	return _rect


## The lane on the right-hand side of a street, clear of the junctions.
func lane(edge: int, forward: bool, offset: float) -> PackedVector2Array:
	var e: Dictionary = edges[edge]
	var out := PackedVector2Array()
	var trim := KERB + 3.0
	var length: float = e["length"]
	for k in STEPS + 1:
		var a := at(edge, lerpf(trim, length - trim, float(k if forward else STEPS - k) / STEPS))
		var d: Vector2 = a[1] if forward else -a[1]
		out.append(a[0] + right_of(d) * offset)
	return out


## A smooth turn from the end of one lane to the start of the next.
static func turn(from: PackedVector2Array, to: PackedVector2Array) -> PackedVector2Array:
	var a := from[-1]
	var b := to[0]
	var reach := a.distance_to(b) * 0.4
	var ca := a + (a - from[-2]).normalized() * reach
	var cb := b - (to[1] - b).normalized() * reach
	var out := PackedVector2Array()
	for k in range(1, 6):
		out.append(a.bezier_interpolate(ca, cb, b, k / 6.0))
	return out


## The best rectangle for a block's buildings: {at, yaw, size}. `size` is how
## much of the usual 64 m block fits each way.
func fit(i: int, j: int, rigid: bool) -> Dictionary:
	var a := nodes[node_id(i, j)]
	var b := nodes[node_id(i + 1, j)]
	var c := nodes[node_id(i, j + 1)]
	var d := nodes[node_id(i + 1, j + 1)]
	var x_axis := (b - a + d - c + (a - c + b - d).rotated(PI * 0.5)).normalized()
	var y_axis := right_of(x_axis)
	# atan2 of the x axis; a Godot yaw turns the other way.
	var out := {"at": (a + b + c + d) * 0.25, "yaw": -x_axis.angle(), "size": Vector2.ONE}
	if rigid:
		return out
	var sides := []
	for k in 4:
		var e := side(i, j, k)
		sides.append([_line(e[0], e[1]), KERB if edges[e[0]]["open"] else 4.0])
	var poly := _ring(sides, 4.5)
	var around := Rect2((poly[0] - out["at"]).rotated(-x_axis.angle()), Vector2.ZERO)
	for p in poly:
		around = around.expand((p - out["at"]).rotated(-x_axis.angle()))
	out["at"] += around.get_center().rotated(x_axis.angle())
	# Measure the kerb in the block's own directions.
	var local := PackedVector2Array()
	for p in poly:
		local.append(Vector2((p - out["at"]).dot(x_axis), (p - out["at"]).dot(y_axis)))
	var s := 1.3
	while s > 0.4 and not _holds(local, Vector2(s, s) * 32.0):
		s -= 0.02
	var size := Vector2(s, s)
	while size.x < 1.3 and _holds(local, (size + Vector2(0.03, 0)) * 32.0):
		size.x += 0.03
	while size.y < 1.3 and _holds(local, (size + Vector2(0, 0.03)) * 32.0):
		size.y += 0.03
	out["size"] = size
	return out


static func _holds(poly: PackedVector2Array, half: Vector2) -> bool:
	for p in poly:
		if absf(p.x) < half.x - 0.6 and absf(p.y) < half.y - 0.6:
			return false
	for c in [half, -half, Vector2(half.x, -half.y), Vector2(-half.x, half.y)]:
		if not Geometry2D.is_point_in_polygon(c * 0.95, poly):
			return false
	return true
