class_name Terrain
extends Node3D
## The land the cities stand on: one connected state with a natural coast,
## a mountain range, desert mesas, a wetland, farm country and a chain of
## keys, joined by winding highways.
##
## REGIONS is the whole layout, one letter per 200 m. The letters are blended
## and warped with noise, so no edge follows the grid. Heights live in one
## array (`heights`), which the ground mesh, the collision, the water test and
## the map screens all read. It is worked out once and reused by every Earth.

const X0 := -4500.0
const Z0 := -2500.0
const STEP := 20.0                 # metres between height samples
const NX := 426                    # samples west to east
const NZ := 401                    # samples north to south
const CHUNK := 25                  # height cells per ground mesh
const REGION := 200.0              # metres per letter
const SEA_BED := -3.4
const ROAD_HALF := 7.0
const REGIONS := [
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~jjj~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~jjj~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~jjj~~~~~~~~~~~~~fffff~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~fffff~~~~~ffffffff~~~~ddddd~~~~",
	"~~~~mmmmmmmfffffff~~~~ffffffff~~~dddddddd~~",
	"~~~mmMMMmmff.......~~~........~~~dddDDDdd~~",
	"~~~mMMMMMmff.......~~~........~~~ddDDDDdd~~",
	"~~mmMMMMMMmf.......~~~........~~~ddDDDDdd~~",
	"~~mmMMMMMMmf.......~~~........~~~ddDDDDdd~~",
	"~~mMMMMMMMmf.......~~~........~~~dddDDddd~~",
	"~~mmMMMMMmff.......~~~........~~dddddddddd~",
	"~~mmmMMMmmf~~~~~~~~~~~........~ddddddddddd~",
	"~~ffmmmmmff~~~~~~~~~~.........ddddddddddd~~",
	"~~fffffffffff....~~~..hhh.....ddddddddddd~~",
	"~~.......fffff.....................aaaaaa~~",
	"~........aaa.......aaa.......aaa.........~~",
	"~........aaa.......aaa.......aaa.........~~",
	"~........aaa.......aaa.......aaa.........~~",
	"~........aaa.......www.......aaa.........~~",
	"~........aaa.......www.......aaa.........~~",
	"~........aaa.......www.......aaa.........~~",
	"~~fffffffa~~~~~~~..wwwff.....aaaaaaaaaaaa~~",
	"~~~ffffff~~~~~~~~.wwwwwfff~~ffaaaaaaaaaaa~~",
	"~~~~fff~~~~~~~~..wwwwwwff~~ffffaaaaaaaaaa~~",
	"~~~~~~~~~~~..fffwwwwwwwff.ffffaaaaaaaaaaa~~",
	"~~~~~~~~~~~........~wwww......aaaa.......~~",
	"~~~~~~~~~~~........~~~........~~~........~~",
	"~~~~~~~~~~~........~~~........~~~........~~",
	"~~~~~~~~~~~........~~~........~~~........~~",
	"~~~~~~~~~~~........~~~........~~~........~~",
	"~~~~~~~~~~~........~~~........~~~........~~",
	"~~~~~~~~~~~~......~~~~~......~~~~~......~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~kk~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~kk~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~kk~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~kkk~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~",
]
## letter: [land level, rolling hills, mountains, mesas, ground colour, farmland, name]
const KINDS := {
	"~": [-1.0, 0.0, 0.0, 0.0, "#94845f", 0.0, "Open Water"],
	".": [1.0, 7.0, 0.0, 0.0, "#4b5638", 0.0, "Open Country"],
	"a": [1.0, 3.0, 0.0, 0.0, "#5d5e30", 1.0, "The Flats"],
	"f": [1.0, 26.0, 0.0, 0.0, "#3b482f", 0.0, "Hollow Pines"],
	"h": [1.0, 55.0, 0.0, 0.0, "#505a3a", 0.0, "Greenback Hills"],
	"m": [1.0, 40.0, 60.0, 0.0, "#4c543c", 0.0, "Corvane Foothills"],
	"M": [1.0, 20.0, 270.0, 0.0, "#575648", 0.0, "Mount Corvane"],
	"d": [1.0, 14.0, 0.0, 0.0, "#8a7863", 0.0, "The Scald"],
	"D": [1.0, 14.0, 0.0, 85.0, "#8f7258", 0.0, "The Scald"],
	"w": [0.16, 0.0, 0.0, 0.0, "#454d34", 0.0, "Reedwater"],
	"k": [0.7, 1.5, 0.0, 0.0, "#8f8558", 0.0, "Lantern Keys"],
	"j": [1.0, 4.0, 0.0, 0.0, "#3a4830", 0.0, "Lian Yu"],
}
## Highways between neighbouring cities (island index pairs). The pairs in
## City.BRIDGE_PAIRS cross open water on suspension bridges instead.
const HIGHWAYS := [[0, 2], [2, 3], [1, 3], [2, 4], [3, 5], [3, 6], [5, 7], [2, 8]]
## Back roads, as control points. Each starts (and mostly ends) on a city street.
const BACK_ROADS := {
	"Corvane Pass": [Vector2(-2008, -560), Vector2(-2230, -590), Vector2(-2420, -800), Vector2(-2640, -720), Vector2(-2620, -460),
		Vector2(-2860, -380), Vector2(-3060, -560), Vector2(-3260, -400), Vector2(-3120, -160), Vector2(-3330, 40), Vector2(-3560, 260),
		Vector2(-3400, 520), Vector2(-3440, 720), Vector2(-3440, 872)],
	"Scald Loop": [Vector2(2560, 872), Vector2(2560, 700), Vector2(2690, 480), Vector2(2540, 220), Vector2(2420, -120), Vector2(2540, -480),
		Vector2(2440, -860), Vector2(2720, -1150), Vector2(3120, -1180), Vector2(3420, -900), Vector2(3400, -480), Vector2(3520, -80),
		Vector2(3380, 340), Vector2(3420, 760), Vector2(3330, 1080), Vector2(3128, 1200)],
	"Route 9": [Vector2(960, 8), Vector2(980, 170), Vector2(1200, 330), Vector2(1560, 520), Vector2(1980, 380), Vector2(2320, 520), Vector2(2680, 500)],
	"Pinewater Road": [Vector2(560, -1128), Vector2(560, -1230), Vector2(420, -1380), Vector2(600, -1560), Vector2(860, -1500), Vector2(1060, -1330), Vector2(960, -1128)],
	"Reedwater Causeway": [Vector2(-440, 1440), Vector2(-430, 1620), Vector2(-560, 1880), Vector2(-340, 2140), Vector2(-420, 2420), Vector2(-600, 2660),
		Vector2(-560, 2900), Vector2(-720, 3040), Vector2(-872, 3040)],
	"Keys Highway": [Vector2(560, 4008), Vector2(560, 4220), Vector2(440, 4500), Vector2(60, 4700), Vector2(-340, 4900), Vector2(-660, 5080), Vector2(-920, 5100)],
}

static var heights := PackedFloat32Array()
static var colors := PackedColorArray()       # rgb ground colour, a = farmland
static var road_dist := PackedFloat32Array()  # metres to the nearest highway
static var roads: Array = []                  # {name, pts: PackedVector3Array}
static var _chunks: Array = []                # {mesh, shape, pos}
static var _flora: Dictionary = {}            # "kind" -> {chunk key -> [Transform3D]}
static var _map_image: ImageTexture
static var _coast: FastNoiseLite
static var _hills: FastNoiseLite
static var _ridge: FastNoiseLite

var city
var tint := Color.WHITE
var ground_mat: ShaderMaterial
var bare := false            # ruined Earths have no living trees


# --- Working out the land -----------------------------------------------------

static func _noise(freq: float, octaves: int, p_seed: int, ridged := false) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = p_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED if ridged else FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	return n


static func region_letter(x: float, z: float) -> String:
	var i := clampi(int(roundf((x - X0) / REGION)), 0, 42)
	var j := clampi(int(roundf((z - Z0) / REGION)), 0, REGIONS.size() - 1)
	return REGIONS[j][i]


## Distance outside the nearest flat city plate (negative inside it).
static func plate_distance(x: float, z: float) -> float:
	var best := INF
	for c in City.ISLAND_CENTERS:
		var dx: float = absf(x - c.x) - City.LAND
		var dz: float = absf(z - c.y) - City.LAND
		best = minf(best, Vector2(maxf(dx, 0.0), maxf(dz, 0.0)).length() if maxf(dx, dz) > 0.0 else maxf(dx, dz))
	return best


static func prepare() -> void:
	if not heights.is_empty():
		return
	_coast = _noise(1.0 / 420.0, 4, 11)
	_hills = _noise(1.0 / 620.0, 4, 23)
	_ridge = _noise(1.0 / 900.0, 5, 37, true)
	var table := []
	for row in REGIONS:
		var line := []
		for i in 43:
			var k: Array = KINDS[row[i]]
			var c := Color(str(k[4]))
			line.append(PackedFloat32Array([k[0], k[1], k[2], k[3], c.r, c.g, c.b, k[5]]))
		table.append(line)
	var rows := []
	rows.resize(NZ)
	var job := func(j: int) -> void: rows[j] = _row(j, table)
	var id := WorkerThreadPool.add_group_task(job, NZ)
	WorkerThreadPool.wait_for_group_task_completion(id)
	var h := PackedFloat32Array()
	var c := PackedColorArray()
	for r in rows:
		h.append_array(r[0])
		c.append_array(r[1])
	road_dist.resize(NX * NZ)
	road_dist.fill(1000.0)
	_lay_roads(h)
	heights = h
	colors = c
	_paint()


static func _row(j: int, table: Array) -> Array:
	var hs := PackedFloat32Array()
	var cs := PackedColorArray()
	hs.resize(NX)
	cs.resize(NX)
	var z := Z0 + j * STEP
	var f := PackedFloat32Array()
	f.resize(8)
	for i in NX:
		var x := X0 + i * STEP
		var wx := x + _coast.get_noise_2d(x, z) * 230.0
		var wz := z + _coast.get_noise_2d(x + 5000.0, z - 3000.0) * 230.0
		var u := clampf((wx - X0) / REGION, 0.0, 41.999)
		var v := clampf((wz - Z0) / REGION, 0.0, REGIONS.size() - 1.001)
		var iu := int(u)
		var iv := int(v)
		var a := u - iu
		var b := v - iv
		var p00: PackedFloat32Array = table[iv][iu]
		var p10: PackedFloat32Array = table[iv][iu + 1]
		var p01: PackedFloat32Array = table[iv + 1][iu]
		var p11: PackedFloat32Array = table[iv + 1][iu + 1]
		for k in 8:
			f[k] = lerpf(lerpf(p00[k], p10[k], a), lerpf(p01[k], p11[k], a), b)
		var level := f[0]
		var h := 0.0
		if level < 0.0:
			h = maxf(SEA_BED, level * 7.0)
		else:
			var inland := smoothstep(0.0, 0.8, level)
			var n := _hills.get_noise_2d(x, z) * 0.5 + 0.5
			h = minf(level * 5.0, 1.4)
			h += f[1] * n * n * 1.6 * inland
			if f[2] > 1.0:
				h += f[2] * inland * (0.2 + 0.8 * clampf(_ridge.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0))
			if f[3] > 1.0:
				var mesa := _hills.get_noise_2d(x * 1.7 + 900.0, z * 1.7)
				h += f[3] * (smoothstep(0.02, 0.1, mesa) * 0.6 + smoothstep(0.2, 0.27, mesa) * 0.4)
			# The wetland: ankle-deep pools between low banks.
			if level < 0.5 and region_letter(wx, wz) == "w":
				h = 0.25 + _coast.get_noise_2d(x * 4.0, z * 4.0) * 1.5
		var d := plate_distance(x, z)
		if d <= 0.0:
			h = -0.7 if d < -34.0 else -0.04
		elif h > 0.0:
			h *= smoothstep(0.0, 260.0, d)
		else:
			h *= smoothstep(0.0, 46.0, d)
		# National City's beach: a wide strand along its whole south side.
		if x > City.ISLAND_CENTERS[2].x - City.LAND and x < City.ISLAND_CENTERS[2].x + City.LAND and z > City.ISLAND_CENTERS[2].y + City.LAND and d > 0.0 and d < 200.0:
			h = lerpf(0.12, SEA_BED, smoothstep(44.0 + _coast.get_noise_1d(x * 2.0) * 26.0, 130.0, d))
		if Vector2(x, z).distance_to(City.LIAN_YU) < 215.0:
			h = 0.0
		hs[i] = h
		cs[i] = Color(f[4], f[5], f[6], f[7])
	return [hs, cs]


static func _sample(h: PackedFloat32Array, x: float, z: float) -> float:
	var u := clampf((x - X0) / STEP, 0.0, NX - 1.001)
	var v := clampf((z - Z0) / STEP, 0.0, NZ - 1.001)
	var i := int(u)
	var j := int(v)
	var a := u - i
	var b := v - j
	var k := j * NX + i
	return lerpf(lerpf(h[k], h[k + 1], a), lerpf(h[k + NX], h[k + NX + 1], a), b)


## Ground height anywhere (the sea bed under water).
static func height_at(x: float, z: float) -> float:
	prepare()
	return _sample(heights, x, z)


## The paint on the ground at a point.
static func color_at(x: float, z: float) -> Color:
	prepare()
	return colors[clampi(roundi((z - Z0) / STEP), 0, NZ - 1) * NX + clampi(roundi((x - X0) / STEP), 0, NX - 1)]


static func road_distance(x: float, z: float) -> float:
	prepare()
	return _sample(road_dist, x, z)


## Evenly spaced points along every highway, bending between the cities.
static func _paths() -> Array:
	var out := []
	for k in HIGHWAYS.size():
		var a: Vector2 = City.ISLAND_CENTERS[HIGHWAYS[k][0]]
		var b: Vector2 = City.ISLAND_CENTERS[HIGHWAYS[k][1]]
		var dir := (b - a).normalized()
		var from := a + dir * (City.HALF + City.ROAD * 0.5)
		var to := b - dir * (City.HALF + City.ROAD * 0.5)
		var side := Vector2(-dir.y, dir.x) * (110.0 if k % 2 == 0 else -110.0)
		var pts := PackedVector2Array()
		var n := int(from.distance_to(to) / 10.0)
		for i in n + 1:
			var t := float(i) / n
			pts.append(from.lerp(to, t) + side * sin(TAU * t) * sin(PI * t))
		out.append({"name": "Interstate %d" % (10 + k * 5), "pts": pts})
	for name in BACK_ROADS:
		var curve := Curve2D.new()
		var ctl: Array = BACK_ROADS[name]
		for i in ctl.size():
			var tan: Vector2 = (ctl[mini(i + 1, ctl.size() - 1)] - ctl[maxi(i - 1, 0)]) / 6.0
			curve.add_point(ctl[i], -tan, tan)
		var pts := PackedVector2Array()
		var n := int(curve.get_baked_length() / 10.0)
		for i in n + 1:
			pts.append(curve.sample_baked(curve.get_baked_length() * i / n, true))
		out.append({"name": name, "pts": pts})
	return out


## Gives each highway a gentle grade, then cuts and banks the land to meet it.
static func _lay_roads(h: PackedFloat32Array) -> void:
	roads = []
	var near := {}      # height sample index -> road height there
	for path in _paths():
		var flat: PackedVector2Array = path["pts"]
		var n := flat.size()
		var raw := PackedFloat32Array()
		var sums := PackedFloat32Array([0.0])
		for q in flat:
			raw.append(maxf(_sample(h, q.x, q.y), 0.5))
			sums.append(sums[-1] + raw[-1])
		var pts := PackedVector3Array()
		for i in n:
			var w := mini(18, mini(i, n - 1 - i))
			var y := (sums[i + w + 1] - sums[i - w]) / (2 * w + 1)
			# Meet the city streets at street level.
			var end := 1.0
			if plate_distance(flat[i].x, flat[i].y) < 120.0:
				end = smoothstep(-20.0, 120.0, plate_distance(flat[i].x, flat[i].y))
			pts.append(Vector3(flat[i].x, y * end + 0.08, flat[i].y))
		roads.append({"name": path["name"], "pts": pts})
		for p in pts:
			var ci := int(roundf((p.x - X0) / STEP))
			var cj := int(roundf((p.z - Z0) / STEP))
			for dj in range(-6, 7):
				for di in range(-6, 7):
					var i := ci + di
					var j := cj + dj
					if i < 0 or j < 0 or i >= NX or j >= NZ:
						continue
					var k := j * NX + i
					var d := Vector2(X0 + i * STEP - p.x, Z0 + j * STEP - p.z).length()
					if d < road_dist[k]:
						road_dist[k] = d
						near[k] = p.y
	for k in near:
		if h[k] < -0.4:
			continue       # open water: the road crosses on a causeway
		if plate_distance(X0 + (k % NX) * STEP, Z0 + (k / NX) * STEP) <= 0.0:
			continue
		h[k] = lerpf(near[k] - 0.3, h[k], smoothstep(36.0, 120.0, road_dist[k]))

	# Where two bends of a pass run close together the land between them can
	# still stand proud of the lower one: lift the road over it.
	for road in roads:
		var pts: PackedVector3Array = road["pts"]
		for i in range(1, pts.size() - 1):
			var side := (pts[i + 1] - pts[i - 1]).cross(Vector3.UP).normalized()
			for s in [-ROAD_HALF, 0.0, ROAD_HALF]:
				var q: Vector3 = pts[i] + side * s
				pts[i].y = maxf(pts[i].y, _sample(h, q.x, q.z) + 0.12)
		road["pts"] = pts

## Sand at the waterline, rock on the steeps, dry verges by the roads.
static func _paint() -> void:
	var sand := Color("#94886c")
	var rock := Color("#5b5449")
	var red_rock := Color("#85604a")
	# Distance to open water, in grid steps up to 5: only real shores get sand.
	var shore := PackedInt32Array()
	shore.resize(NX * NZ)
	for k in NX * NZ:
		shore[k] = 0 if heights[k] < -0.25 else 5
	for k in range(NX + 1, NX * NZ):
		shore[k] = mini(shore[k], mini(shore[k - 1], shore[k - NX]) + 1)
	for k in range(NX * NZ - NX - 2, -1, -1):
		shore[k] = mini(shore[k], mini(shore[k + 1], shore[k + NX]) + 1)
	for j in NZ:
		for i in NX:
			var k := j * NX + i
			var h := heights[k]
			var c := colors[k]
			var farm := c.a
			var letter := region_letter(X0 + i * STEP, Z0 + j * STEP)
			var plate := plate_distance(X0 + i * STEP, Z0 + j * STEP)
			if letter != "w":
				c = c.lerp(sand, (1.0 - smoothstep(0.25, 1.5, h)) * (1.0 - smoothstep(2.0, 5.0, shore[k])))
				# Town grass runs out into the country in an uneven edge.
				var beach := City.ISLAND_CENTERS[2].y + City.LAND
				if (h > -0.1 or plate <= 0.0) and not (absf(X0 + i * STEP - City.ISLAND_CENTERS[2].x) < City.LAND and Z0 + j * STEP > beach and Z0 + j * STEP < beach + 200.0):
					c = c.lerp(Color("#4b5638"), 1.0 - smoothstep(15.0, 55.0 + _coast.get_noise_2d(i * 60.0, j * 60.0) * 60.0, plate))
			if i > 0 and j > 0 and i < NX - 1 and j < NZ - 1:
				var slope := Vector2(heights[k + 1] - heights[k - 1], heights[k + NX] - heights[k - NX]).length() / (2.0 * STEP)
				c = c.lerp(red_rock if letter in "dD" else rock, smoothstep(0.42, 0.75, slope))
				if slope > 0.25:
					farm = 0.0
			if road_dist[k] < 30.0 or h < 0.6:
				farm = 0.0
			c.a = farm
			colors[k] = c


static func region_name(p: Vector3) -> String:
	if height_at(p.x, p.z) < -0.25 and region_letter(p.x, p.z) != "w":
		return "The Bay" if p.x > -900.0 and p.x < 100.0 and p.z > -1300.0 and p.z < 700.0 else "Open Water"
	var letter := region_letter(p.x, p.z)
	if letter == "~":
		return "The Coast"
	return KINDS[letter][6]


## The whole state from above, shaded by the sun: used by both maps.
static func map_texture() -> ImageTexture:
	prepare()
	if _map_image:
		return _map_image
	var img := Image.create(NX, NZ, false, Image.FORMAT_RGB8)
	for j in NZ:
		for i in NX:
			var k := j * NX + i
			var h := heights[k]
			var c := Color("#173a50")
			if h < -0.25 and region_letter(X0 + i * STEP, Z0 + j * STEP) == "w":
				c = Color("#2c4a44")
			elif h < -0.25 and h > -0.65 and plate_distance(X0 + i * STEP, Z0 + j * STEP) < 0.0:
				c = Color("#4b5638")
			elif h < -0.25 and plate_distance(X0 + i * STEP, Z0 + j * STEP) > 0.0:
				c = Color("#2f6d7c").lerp(Color("#173a50"), smoothstep(-0.3, -3.2, h))
			else:
				c = colors[k]
				c.a = 1.0
				if i > 0 and j > 0:
					var shade := clampf(1.05 + (h - heights[k - NX - 1]) * 0.035, 0.55, 1.5)
					c = Color(c.r * shade, c.g * shade, c.b * shade)
			img.set_pixel(i, j, c)
	_map_image = ImageTexture.create_from_image(img)
	return _map_image


static func map_rect() -> Rect2:
	return Rect2(X0 - STEP * 0.5, Z0 - STEP * 0.5, NX * STEP, NZ * STEP)


# --- Building it --------------------------------------------------------------

static func _normal(i: int, j: int) -> Vector3:
	var k := j * NX + i
	var l := heights[k - 1] if i > 0 else heights[k]
	var r := heights[k + 1] if i < NX - 1 else heights[k]
	var u := heights[k - NX] if j > 0 else heights[k]
	var d := heights[k + NX] if j < NZ - 1 else heights[k]
	return Vector3(l - r, STEP * 2.0, u - d).normalized()


static func _make_chunks() -> void:
	if not _chunks.is_empty():
		return
	var index := PackedInt32Array()
	for j in CHUNK:
		for i in CHUNK:
			var k := j * (CHUNK + 1) + i
			index.append_array([k, k + 1, k + CHUNK + 1, k + 1, k + CHUNK + 2, k + CHUNK + 1])
	for cj in (NZ - 1) / CHUNK:
		for ci in (NX - 1) / CHUNK:
			var top := -INF
			var verts := PackedVector3Array()
			var normals := PackedVector3Array()
			var cols := PackedColorArray()
			for j in CHUNK + 1:
				for i in CHUNK + 1:
					var gi: int = ci * CHUNK + i
					var gj: int = cj * CHUNK + j
					var k := gj * NX + gi
					top = maxf(top, heights[k])
					verts.append(Vector3(i * STEP, heights[k], j * STEP))
					normals.append(_normal(gi, gj))
					cols.append(colors[k])
			if top < SEA_BED + 0.5:
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = cols
			arrays[Mesh.ARRAY_INDEX] = index
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var shape := mesh.create_trimesh_shape()
			shape.backface_collision = true
			_chunks.append({"mesh": mesh, "shape": shape, "pos": Vector3(X0 + ci * CHUNK * STEP, 0, Z0 + cj * CHUNK * STEP)})


func build(p_city) -> void:
	city = p_city
	prepare()
	_make_chunks()
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = Game.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	var mat := ShaderMaterial.new()
	ground_mat = mat
	mat.shader = preload("res://shaders/ground.gdshader")
	mat.set_shader_parameter("grain", load(Facades.DIR + "T_Dirt_BaseColor.png"))
	mat.set_shader_parameter("tint", tint)
	for ch in _chunks:
		var mi := MeshInstance3D.new()
		mi.mesh = ch["mesh"]
		mi.position = ch["pos"]
		mi.material_override = mat
		add_child(mi)
		var cs := CollisionShape3D.new()
		cs.shape = ch["shape"]
		cs.position = ch["pos"]
		body.add_child(cs)
	for r in roads:
		_build_road(r["pts"], body)
	if not bare:
		_plant(body)


func _build_road(pts: PackedVector3Array, body: StaticBody3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for i in n:
		var dir := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
		var side := Vector3(-dir.z, 0, dir.x).normalized()
		for s in [-1.0, 1.0]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(s * ROAD_HALF, i * 10.0))
			st.add_vertex(pts[i] + side * s * ROAD_HALF)
		if i > 0:
			var k := i * 2
			for v in [k - 2, k, k - 1, k - 1, k, k + 1]:
				st.add_index(v)
		if i == 0:
			continue
		# Guard rails on causeways and mountain drops, a deck over water.
		var a := pts[i - 1]
		var b := pts[i]
		var mid := (a + b) * 0.5
		var ground := _sample(heights, mid.x, mid.z)
		var over_water := ground < -0.35 and plate_distance(mid.x, mid.z) > 0.0
		var len := a.distance_to(b) + 0.4
		var basis := Basis.looking_at((b - a).normalized(), Vector3.UP)
		if over_water:
			city.add_box_xf(Transform3D(basis, mid - Vector3.UP * 0.36), Vector3(ROAD_HALF * 2.0 + 1.6, 0.6, len), city._concrete_mat, false)
			if i % 3 == 0:
				for s in [-1.0, 1.0]:
					city.add_box(mid + side * s * 5.0 - Vector3.UP * 2.2, Vector3(1.0, 3.4, 1.0), city._concrete_mat, false)
		for s in [-1.0, 1.0]:
			var out: Vector3 = mid + side * s * (ROAD_HALF + 14.0)
			var drop := mid.y - _sample(heights, out.x, out.z)
			if over_water or (drop > 2.5 and mid.y > 6.0):
				city.add_box_xf(Transform3D(basis, mid + side * s * (ROAD_HALF + 0.35) + Vector3.UP * 0.62), Vector3(0.12, 0.34, len), city._rail_mat, false)
				city.add_box_xf(Transform3D(basis, a + side * s * (ROAD_HALF + 0.42) + Vector3.UP * 0.35), Vector3(0.14, 0.8, 0.14), city._dark_mat, false)
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = city.highway_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)


# --- Trees, rocks and reeds ------------------------------------------------------

## What grows where, worked out once: kind -> chunk -> transforms.
static func _grow() -> void:
	if not _flora.is_empty():
		return
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for j in range(1, NZ - 1):
		for i in range(1, NX - 1):
			var k := j * NX + i
			if heights[k] < -0.45 or heights[k] == 0.0:
				continue
			var x := X0 + i * STEP + r.randf_range(-9.0, 9.0)
			var z := Z0 + j * STEP + r.randf_range(-9.0, 9.0)
			var roll := r.randf()
			var pick := r.randf()
			var letter := region_letter(x, z)
			if road_dist[k] < 30.0 or plate_distance(x, z) < 12.0:
				continue
			var h := _sample(heights, x, z)
			var slope := 1.0 - _normal(i, j).y
			var kind := ""
			match letter:
				"f", "j":
					if roll < 0.62: kind = "pine" if pick < 0.55 else ("oak" if pick < 0.9 else "bush")
				"m":
					if roll < 0.34: kind = "pine" if pick < 0.75 else ("rock" if pick < 0.88 else "bush")
				"M":
					if roll < 0.2: kind = "pine" if pick < 0.6 and h < 170.0 else "rock"
				"h":
					if roll < 0.16: kind = "oak" if pick < 0.6 else "bush"
				".":
					if roll < 0.1: kind = "oak" if pick < 0.6 else "bush"
				"a":
					if roll < 0.02: kind = "oak"
				"d", "D":
					if roll < 0.13: kind = "cactus" if pick < 0.4 else ("scrub" if pick < 0.8 else "rock")
				"w":
					if roll < 0.55: kind = "reeds" if pick < 0.7 else ("mangrove" if pick < 0.92 else "bush")
				"k":
					if roll < 0.32: kind = "palm" if pick < 0.75 else "bush"
				"~":
					if h > 0.2 and roll < 0.1: kind = "palm" if pick < 0.5 else "scrub"
			if kind == "" or (h < 0.15 and not kind in ["reeds", "mangrove"]) or (slope > 0.2 and kind != "rock"):
				continue
			var size := r.randf_range(0.75, 1.35)
			var xf := Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * size), Vector3(x, h - 0.1, z))
			var key := Vector2i(i / CHUNK, j / CHUNK)
			if not _flora.has(kind):
				_flora[kind] = {}
			if not _flora[kind].has(key):
				_flora[kind][key] = []
			_flora[kind][key].append(xf)


static func flora_count(kind: String) -> int:
	var n := 0
	for list in _flora.get(kind, {}).values():
		n += list.size()
	return n


func _plant(body: StaticBody3D) -> void:
	_grow()
	for kind in _flora:
		for key in _flora[kind]:
			var list: Array = _flora[kind][key]
			Flora.scatter(self, kind, list, tint)
			if kind in ["oak", "pine", "palm", "rock"]:
				for xf in list:
					var cs := CollisionShape3D.new()
					var cyl := CylinderShape3D.new()
					var s: float = xf.basis.get_scale().x
					cyl.radius = 1.1 * s if kind == "rock" else 0.35 * s
					cyl.height = 1.6 * s if kind == "rock" else 4.0
					cs.shape = cyl
					cs.position = xf.origin + Vector3.UP * cyl.height * 0.5
					body.add_child(cs)
