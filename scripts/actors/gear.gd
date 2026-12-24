class_name Gear
extends RefCounted
## Weapons and gear, built into a MeshBuilder in "grip space": the origin is
## the centre of the fist, -Y runs out past the knuckles along the forearm,
## and -Z points forward when the arm hangs at the side. So a pistol barrel
## runs along -Y (it aims wherever the arm points) and a sword blade runs
## along -Z (it stands up when the arm is raised).

## What each part is made of travels in the colour's alpha; shaders/gear.gdshader
## turns it into brushed steel, wood grain, cord wrap and so on.
const MADE := {"steel": 1, "edge": 2, "gun": 3, "wood": 4, "leather": 5, "brass": 6, "polymer": 7, "carbon": 8, "string": 9, "bone": 10, "cord": 11}
const WOOD := Color(0.29, 0.2, 0.13, 4.0 / 15.0)
const DARK := Color(0.07, 0.072, 0.08, 7.0 / 15.0)
const STEEL := Color(0.72, 0.74, 0.77, 1.0 / 15.0)
const EDGE := Color(0.9, 0.92, 0.95, 2.0 / 15.0)
const GUNMETAL := Color(0.2, 0.21, 0.23, 3.0 / 15.0)
const BRASS := Color(0.74, 0.62, 0.36, 6.0 / 15.0)
const HIDE := Color(0.2, 0.13, 0.08, 5.0 / 15.0)
const CORD := Color(0.1, 0.1, 0.11, 11.0 / 15.0)


static func made(c: Color, of: String) -> Color:
	return Color(c, float(MADE[of]) / 15.0)


## A smooth bar through `pts`; `size` gives half-width (across) and half-depth
## at each point. Four sides make a bevelled blade, more make a rod or limb.
static func sweep(mb: MeshBuilder, pts: Array, size: Array, xf: Transform3D, color: Color, across := Vector3.RIGHT, sides := 8) -> void:
	var base := mb.verts.size()
	var n := pts.size()
	for i in n:
		var d: Vector3 = ((pts[mini(i + 1, n - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var u := (across - d * across.dot(d)).normalized()
		var v := d.cross(u)
		var r: Vector2 = size[i]
		for j in sides:
			var a := TAU * j / sides
			var nrm := (u * cos(a) * maxf(r.y, 0.0005) + v * sin(a) * maxf(r.x, 0.0005)).normalized()
			mb.verts.append(xf * ((pts[i] as Vector3) + u * cos(a) * r.x + v * sin(a) * r.y))
			mb.normals.append((xf.basis * nrm).normalized())
			mb.colors.append(color)
	for i in n - 1:
		for j in sides:
			var a := base + i * sides + j
			var b := base + i * sides + (j + 1) % sides
			mb.indices.append_array([a, a + sides, b, b, a + sides, b + sides])
	for e in [0, n - 1]:
		var c := mb.verts.size()
		var d: Vector3 = ((pts[0] as Vector3) - (pts[1] as Vector3)) if e == 0 else ((pts[n - 1] as Vector3) - (pts[n - 2] as Vector3))
		var nrm := (xf.basis * d).normalized()
		mb.verts.append(xf * (pts[e] as Vector3))
		mb.normals.append(nrm)
		mb.colors.append(color)
		for j in sides:
			mb.verts.append(mb.verts[base + e * sides + j])
			mb.normals.append(nrm)
			mb.colors.append(color)
		for j in sides:
			var p := c + 1 + j
			var q := c + 1 + (j + 1) % sides
			mb.indices.append_array([c, p, q] if e == 0 else [c, q, p])


static func ringed(mb: MeshBuilder, a: Vector3, b: Vector3, r: float, count: int, wide: float, xf: Transform3D, color: Color) -> void:
	for i in count:
		var p := a.lerp(b, i / float(maxi(1, count - 1)))
		var d := (b - a).normalized() * wide * 0.5
		sweep(mb, [p - d, p - d * 0.6, p + d * 0.6, p + d], [Vector2(r * 0.88, r * 0.88), Vector2(r, r), Vector2(r, r), Vector2(r * 0.88, r * 0.88)], xf, color, Vector3.RIGHT if absf(d.normalized().x) < 0.9 else Vector3.UP, 14)


static func build(kind: String, mb: MeshBuilder, glow: MeshBuilder, xf: Transform3D, look: Dictionary) -> void:
	var accent := Color(str(look.get("accent", "#333333")))
	match kind:
		"bow":
			bow(mb, xf, Color(str(look.get("bow_color", "#1c1e1c"))))
		"katana":
			blade(mb, xf, 0.95, 0.017, STEEL, CORD, made(Color("#8a5a18"), "brass"), true, true)
		"sword":
			blade(mb, xf, 0.9, 0.026, STEEL, HIDE, BRASS, false)
		"scimitar":
			blade(mb, xf, 0.85, 0.03, STEEL, HIDE, BRASS, true)
		"dagger":
			blade(mb, xf, 0.28, 0.017, STEEL, CORD, GUNMETAL, false)
		"cicada_dagger":
			blade(glow, xf, 0.42, 0.03, Color("#ff3a2a"), DARK, DARK, true)
			mb.tube(Vector3(0, 0, 0.05), Vector3(0, 0, -0.06), 0.018, 0.018, xf, DARK)
		"staff":
			var c := made(Color(str(look.get("staff_color", "#b8bcc2"))), "steel")
			mb.tube(Vector3(-0.85, 0, 0), Vector3(0.85, 0, 0), 0.0145, 0.0145, xf, c, 14)
			for s in [-1.0, 1.0]:
				mb.tube(Vector3(s * 0.8, 0, 0), Vector3(s * 0.87, 0, 0), 0.018, 0.018, xf, GUNMETAL, 14)
				ringed(mb, Vector3(s * 0.5, 0, 0), Vector3(s * 0.62, 0, 0), 0.0165, 5, 0.008, xf, GUNMETAL)
			mb.tube(Vector3(-0.2, 0, 0), Vector3(0.2, 0, 0), 0.0165, 0.0165, xf, CORD, 14)
			ringed(mb, Vector3(-0.21, 0, 0), Vector3(0.21, 0, 0), 0.0185, 2, 0.02, xf, GUNMETAL)
		"cosmic_staff":
			# Starman's Cosmic Staff: a long brass-and-steel rod with a leather
			# grip, banded segments, and a forked crescent head around a glowing core.
			var brass := Color("#c9a85a")
			var steel := Color("#b8bec6")
			mb.tube(Vector3(0, 0.78, 0), Vector3(0, -0.98, 0), 0.019, 0.017, xf, steel, 10)
			mb.tube(Vector3(0, 0.1, 0), Vector3(0, -0.12, 0), 0.023, 0.023, xf, Color("#3a2a1e"), 10)
			for y in [0.62, 0.38, 0.16, -0.16, -0.42, -0.68]:
				mb.tube(Vector3(0, y + 0.018, 0), Vector3(0, y - 0.018, 0), 0.025, 0.025, xf, brass, 10)
			mb.tube(Vector3(0, 0.78, 0), Vector3(0, 0.84, 0), 0.026, 0.012, xf, brass, 10)
			mb.tube(Vector3(0, -0.96, 0), Vector3(0, -1.03, 0), 0.03, 0.036, xf, brass, 10)
			for side in [-1.0, 1.0]:
				var pts := [Vector3(side * 0.03, -1.02, 0), Vector3(side * 0.085, -1.1, 0), Vector3(side * 0.095, -1.2, 0),
					Vector3(side * 0.06, -1.29, 0), Vector3(side * 0.018, -1.33, 0)]
				for k in pts.size() - 1:
					mb.tube(pts[k], pts[k + 1], 0.012, 0.009, xf, brass, 6)
			glow.ellipsoid(Vector3(0, -1.17, 0), Vector3(0.045, 0.06, 0.045), xf, Color("#fff2a0"))
			glow.ellipsoid(Vector3(0, -1.17, 0), Vector3(0.02, 0.09, 0.02), xf, Color("#ffffff"))
		"weather_wand":
			mb.tube(Vector3(0, 0.08, 0), Vector3(0, -0.45, 0), 0.016, 0.012, xf, DARK)
			glow.ellipsoid(Vector3(0, -0.5, 0), Vector3(0.035, 0.05, 0.035), xf, Color("#bfe0ff"))
		"mace":
			mb.tube(Vector3(0, 0, 0.13), Vector3(0, 0, -0.52), 0.016, 0.018, xf, WOOD, 14)
			mb.tube(Vector3(0, 0, 0.1), Vector3(0, 0, -0.1), 0.02, 0.02, xf, HIDE, 14)
			ringed(mb, Vector3(0, 0, 0.12), Vector3(0, 0, -0.115), 0.025, 2, 0.022, xf, BRASS)
			ringed(mb, Vector3(0, 0, -0.42), Vector3(0, 0, -0.53), 0.026, 3, 0.02, xf, BRASS)
			mb.ellipsoid(Vector3(0, 0, -0.62), Vector3(0.088, 0.088, 0.088), xf, made(Color("#8a6a2a"), "brass"), 24, 16)
			for i in 14:
				var y := 1.0 - 2.0 * (i + 0.5) / 14.0
				var a := i * 2.39996
				var d := Vector3(cos(a) * sqrt(1.0 - y * y), sin(a) * sqrt(1.0 - y * y), y)
				var o := Vector3(0, 0, -0.62)
				sweep(mb, [o + d * 0.08, o + d * 0.092, o + d * 0.15], [Vector2(0.022, 0.022), Vector2(0.017, 0.017), Vector2(0.001, 0.001)], xf, STEEL, Vector3.RIGHT if absf(d.x) < 0.8 else Vector3.UP, 8)
		"pistol", "pistol_big":
			pistol(mb, xf, GUNMETAL, 1.0 if kind == "pistol" else 1.3)
		"cold_gun":
			mb.box(Vector3(0, -0.04, -0.02), Vector3(0.07, 0.2, 0.11), xf, Color("#c8d6e0"))
			mb.tube(Vector3(0, -0.12, -0.02), Vector3(0, -0.36, -0.02), 0.035, 0.028, xf, Color("#6a7a88"))
			mb.box(Vector3(0, 0.03, 0.05), Vector3(0.05, 0.11, 0.05), xf, DARK)
			glow.tube(Vector3(0, -0.36, -0.02), Vector3(0, -0.385, -0.02), 0.03, 0.03, xf, Color("#8fe0ff"))
			glow.tube(Vector3(0, -0.18, -0.065), Vector3(0, -0.3, -0.065), 0.008, 0.008, xf, Color("#8fe0ff"))
		"heat_gun":
			mb.box(Vector3(0, -0.04, -0.02), Vector3(0.08, 0.22, 0.12), xf, Color("#5a5048"))
			mb.tube(Vector3(0, -0.12, -0.03), Vector3(0, -0.42, -0.03), 0.04, 0.032, xf, BRASS)
			mb.box(Vector3(0, 0.03, 0.05), Vector3(0.05, 0.11, 0.05), xf, DARK)
			glow.tube(Vector3(0, -0.42, -0.03), Vector3(0, -0.445, -0.03), 0.033, 0.033, xf, Color("#ff8a1e"))
		"shield":
			# Domed round shield strapped to the outside (-X) of the left forearm.
			var t := xf * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-0.055, 0.12, 0))
			var paint := made(Color("#7a8494"), "steel")
			mb.loft([{"y": -0.012, "rx": 0.3, "rz": 0.3}, {"y": 0.004, "rx": 0.312, "rz": 0.312}, {"y": 0.016, "rx": 0.3, "rz": 0.3}], t, STEEL, 40)
			mb.loft([{"y": 0.012, "rx": 0.296, "rz": 0.296}, {"y": 0.034, "rx": 0.235, "rz": 0.235}, {"y": 0.05, "rx": 0.16, "rz": 0.16}], t, paint, 40, false, false)
			mb.loft([{"y": 0.046, "rx": 0.168, "rz": 0.168}, {"y": 0.058, "rx": 0.155, "rz": 0.155}, {"y": 0.062, "rx": 0.1, "rz": 0.1}], t, STEEL, 40, false, false)
			mb.loft([{"y": 0.058, "rx": 0.104, "rz": 0.104}, {"y": 0.076, "rx": 0.07, "rz": 0.07}, {"y": 0.086, "rx": 0.0, "rz": 0.0}], t, GUNMETAL, 32)
			for i in 12:
				var a := TAU * i / 12.0
				mb.ellipsoid(Vector3(cos(a) * 0.27, 0.024, sin(a) * 0.27), Vector3(0.011, 0.008, 0.011), t, STEEL, 8, 5)
			for y in [0.05, 0.2]:
				mb.loft([{"y": y - 0.02, "rx": 0.052, "rz": 0.052}, {"y": y + 0.02, "rx": 0.054, "rz": 0.054}], xf, HIDE, 16, false, false)
		"boomerang":
			boomerang(mb, xf * Transform3D(Basis(), Vector3(0, -0.02, -0.12)), Color("#aeb4bc"))
		"heavy_claws":
			sweep(mb, [Vector3(-0.045, -0.045, -0.03), Vector3(0, -0.05, -0.036), Vector3(0.045, -0.045, -0.03)], [Vector2(0.016, 0.013), Vector2(0.018, 0.014), Vector2(0.016, 0.013)], xf, GUNMETAL, Vector3.UP, 8)
			for x in [-0.032, 0.0, 0.032]:
				sweep(mb, [Vector3(x, -0.045, -0.035), Vector3(x * 1.1, -0.12, -0.052), Vector3(x * 1.25, -0.21, -0.05), Vector3(x * 1.4, -0.3, -0.02)],
					[Vector2(0.006, 0.011), Vector2(0.005, 0.013), Vector2(0.004, 0.01), Vector2(0.0005, 0.0005)], xf, EDGE, Vector3.RIGHT, 4)
		"ring":
			var green := Color(str(look.get("glow", "#3aff6a")))
			for i in 14:
				var a := TAU * i / 14.0
				var b := TAU * (i + 1) / 14.0
				mb.tube(Vector3(cos(a) * 0.012, -0.055 + 0.0, sin(a) * 0.012 - 0.01), Vector3(cos(b) * 0.012, -0.055, sin(b) * 0.012 - 0.01), 0.0035, 0.0035, xf, made(green.darkened(0.35), "brass"), 6)
			mb.tube(Vector3(0, -0.055, -0.022), Vector3(0, -0.055, -0.03), 0.012, 0.01, xf, made(green.darkened(0.4), "brass"), 16)
			glow.ellipsoid(Vector3(0, -0.055, -0.03), Vector3(0.007, 0.007, 0.004), xf, green)
		"crossbow":
			# Stock and rail, steel prod, string, scope and a loaded bolt.
			sweep(mb, [Vector3(0, 0.22, -0.03), Vector3(0, 0.1, -0.035), Vector3(0, -0.05, -0.05), Vector3(0, -0.34, -0.055)], [Vector2(0.02, 0.05), Vector2(0.017, 0.026), Vector2(0.02, 0.028), Vector2(0.017, 0.02)], xf, made(Color("#17181a"), "polymer"), Vector3.RIGHT, 10)
			sweep(mb, [Vector3(0, 0.02, -0.03), Vector3(0, 0.035, 0.05)], [Vector2(0.015, 0.022), Vector2(0.014, 0.02)], xf, DARK, Vector3.RIGHT, 10)
			mb.box(Vector3(0, -0.14, -0.079), Vector3(0.012, 0.42, 0.008), xf, GUNMETAL)
			for s in [-1.0, 1.0]:
				sweep(mb, [Vector3(0, -0.32, -0.06), Vector3(s * 0.1, -0.325, -0.06), Vector3(s * 0.19, -0.29, -0.06), Vector3(s * 0.25, -0.22, -0.06)], [Vector2(0.01, 0.017), Vector2(0.008, 0.016), Vector2(0.006, 0.013), Vector2(0.004, 0.008)], xf, made(Color("#26282c"), "carbon"), Vector3.UP, 8)
				mb.tube(Vector3(s * 0.248, -0.222, -0.07), Vector3(0, -0.02, -0.083), 0.0016, 0.0016, xf, made(Color("#d8d4c8"), "string"), 5)
			mb.tube(Vector3(0, 0.05, -0.115), Vector3(0, -0.09, -0.115), 0.014, 0.017, xf, GUNMETAL, 14)
			glow.ellipsoid(Vector3(0, -0.092, -0.115), Vector3(0.012, 0.002, 0.012), xf, Color("#7a4aff"))
			arrow(mb, xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, -0.18, -0.09)), Color("#1c1c1e"), STEEL, 0.32)
		"t_gauntlet", "gauntlet":
			var shell := made(accent.lerp(Color("#4a4e56"), 0.45), "steel")
			var lamp := Color(str(look.get("glow", "#4fc3ff")))
			mb.loft([{"y": 0.0, "rx": 0.044, "rz": 0.046}, {"y": 0.03, "rx": 0.05, "rz": 0.053}, {"y": 0.12, "rx": 0.056, "rz": 0.06}, {"y": 0.2, "rx": 0.062, "rz": 0.066}, {"y": 0.215, "rx": 0.058, "rz": 0.062}], xf, GUNMETAL, 20, false, false)
			for k in 3:
				var y := 0.045 + k * 0.055
				mb.loft([{"y": y - 0.02, "rx": 0.056 + k * 0.003, "rz": 0.06 + k * 0.003}, {"y": y - 0.014, "rx": 0.061 + k * 0.003, "rz": 0.065 + k * 0.003}, {"y": y + 0.018, "rx": 0.063 + k * 0.003, "rz": 0.067 + k * 0.003}, {"y": y + 0.024, "rx": 0.058 + k * 0.003, "rz": 0.062 + k * 0.003}], xf, shell, 20, false, false)
			sweep(mb, [Vector3(-0.04, -0.035, -0.036), Vector3(0, -0.04, -0.044), Vector3(0.04, -0.035, -0.036)], [Vector2(0.02, 0.008), Vector2(0.024, 0.01), Vector2(0.02, 0.008)], xf, shell, Vector3.UP, 8)
			mb.tube(Vector3(0, 0.1, -0.06), Vector3(0, 0.1, -0.078), 0.024, 0.02, xf, GUNMETAL, 18)
			glow.tube(Vector3(0, 0.1, -0.074), Vector3(0, 0.1, -0.0795), 0.015, 0.014, xf, lamp, 18)
			for s in [-1.0, 1.0]:
				glow.box(Vector3(s * 0.034, 0.1, -0.0575), Vector3(0.004, 0.12, 0.006), xf, lamp)


static func bow(mb: MeshBuilder, xf: Transform3D, color: Color) -> void:
	# A modern recurve standing along grip-space Z (vertical when aiming):
	# machined riser, laminated carbon limbs, string, rest and sight.
	var riser := made(color.lightened(0.06), "gun")
	var limb := made(color, "carbon")
	sweep(mb, [Vector3(0, -0.075, -0.24), Vector3(0, -0.055, -0.17), Vector3(0, -0.02, -0.09), Vector3(0, 0.0, -0.05), Vector3(0, 0.0, 0.05), Vector3(0, -0.02, 0.09), Vector3(0, -0.055, 0.17), Vector3(0, -0.075, 0.24)],
		[Vector2(0.019, 0.01), Vector2(0.015, 0.017), Vector2(0.014, 0.022), Vector2(0.017, 0.02), Vector2(0.017, 0.02), Vector2(0.014, 0.022), Vector2(0.015, 0.017), Vector2(0.019, 0.01)], xf, riser, Vector3.RIGHT, 8)
	mb.tube(Vector3(0, 0.002, -0.055), Vector3(0, 0.002, 0.055), 0.0215, 0.0215, xf, CORD, 14)
	for s in [-1.0, 1.0]:
		var pts := []
		var size := []
		for i in 12:
			var t := i / 11.0
			pts.append(Vector3(0, -0.08 + 0.115 * pow(t, 1.6) - 0.05 * pow(t, 7.0), s * (0.2 + 0.44 * t)))
			size.append(Vector2(lerpf(0.021, 0.008, t), lerpf(0.0065, 0.0035, t)))
		sweep(mb, pts, size, xf, limb, Vector3.RIGHT, 8)
		mb.tube(Vector3(0, -0.062, s * 0.225), Vector3(0, -0.092, s * 0.225), 0.009, 0.009, xf, STEEL, 10)
		mb.tube(pts[11] + Vector3(-0.008, 0.002, -s * 0.012), pts[11] + Vector3(0.008, 0.002, -s * 0.012), 0.004, 0.004, xf, STEEL, 8)
		mb.tube(pts[11] + Vector3(0, 0.003, -s * 0.012), Vector3(0, 0.012, 0), 0.0016, 0.0016, xf, made(Color("#d8d4c8"), "string"), 5)
	mb.box(Vector3(0.016, -0.02, -0.065), Vector3(0.012, 0.03, 0.005), xf, STEEL)
	mb.tube(Vector3(0.012, -0.03, -0.1), Vector3(0.012, -0.12, -0.1), 0.004, 0.004, xf, GUNMETAL, 8)
	mb.tube(Vector3(0, -0.04, 0.09), Vector3(0, -0.2, 0.09), 0.008, 0.011, xf, limb, 12)


static func arrow(mb: MeshBuilder, xf: Transform3D, shaft: Color, tip: Color, length := 0.78) -> void:
	# Points along -Z: carbon shaft, three-bladed broadhead, vanes and nock.
	var h := length * 0.5
	mb.tube(Vector3(0, 0, h), Vector3(0, 0, -h), 0.0042, 0.0042, xf, made(shaft, "carbon"), 8)
	mb.tube(Vector3(0, 0, -h + 0.02), Vector3(0, 0, -h - 0.03), 0.006, 0.005, xf, GUNMETAL, 8)
	mb.tube(Vector3(0, 0, -h - 0.03), Vector3(0, 0, -h - 0.085), 0.005, 0.0, xf, made(tip, "edge"), 8)
	mb.tube(Vector3(0, 0, h + 0.014), Vector3(0, 0, h - 0.006), 0.0055, 0.0055, xf, made(Color("#3a8a4a"), "polymer"), 8)
	for a in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
		var turn := Basis(Vector3.BACK, a) * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)
		mb.prism(PackedVector2Array([Vector2(0, 0), Vector2(0.022, 0.03), Vector2(0.024, 0.085), Vector2(0, 0.1)]), 0.0012, xf * Transform3D(turn, Vector3(0, 0, h - 0.11)), made(Color("#4a8a4a") if a == 0.0 else Color("#1c1e1c"), "string"))
		mb.prism(PackedVector2Array([Vector2(0, -0.075), Vector2(0.017, -0.012), Vector2(0.013, -0.006), Vector2(0, -0.012)]), 0.0014, xf * Transform3D(turn, Vector3(0, 0, -h - 0.012)), made(tip, "edge"))


static func blade(mb: MeshBuilder, xf: Transform3D, length: float, width: float, steel: Color, grip: Color, guard: Color, curved: bool, eastern := false) -> void:
	var g := 0.13 if length > 0.5 else 0.055
	var back := 0.19 if eastern else (0.12 if length > 0.5 else 0.07)
	mb.tube(Vector3(0, 0, back), Vector3(0, 0, -0.05), 0.0135, 0.0155, xf, grip, 14)
	if eastern:
		mb.tube(Vector3(0, 0, -0.054), Vector3(0, 0, -0.062), 0.042, 0.042, xf, guard, 24)
		ringed(mb, Vector3(0, 0, -0.048), Vector3(0, 0, back), 0.0175, 2, 0.016, xf, guard)
	else:
		sweep(mb, [Vector3(0, -g * 0.62, -0.075), Vector3(0, -g * 0.45, -0.06), Vector3(0, 0, -0.055), Vector3(0, g * 0.45, -0.06), Vector3(0, g * 0.62, -0.075)],
			[Vector2(0.009, 0.006), Vector2(0.01, 0.008), Vector2(0.017, 0.013), Vector2(0.01, 0.008), Vector2(0.009, 0.006)], xf, guard, Vector3.RIGHT, 10)
		mb.ellipsoid(Vector3(0, 0, back + 0.008), Vector3(0.019, 0.019, 0.016), xf, guard, 14, 9)
	var pts := []
	var size := []
	var lit := []
	var bend := (0.07 if eastern else 0.13) * length if curved else 0.0
	for i in 15:
		var t := i / 14.0
		pts.append(Vector3(0, bend * t * t, -0.062 - t * length))
		var w := width * (1.0 - 0.22 * t) * sqrt(maxf(0.0, 1.0 - pow(t, 14.0 if length > 0.5 else 6.0)))
		size.append(Vector2(0.0042 * (1.0 - 0.4 * t), maxf(w, 0.0004)))
		lit.append(Vector2(0.0014, maxf(w * 1.07, 0.0004)))
	sweep(mb, pts, size, xf, steel, Vector3.RIGHT, 4)
	if steel.a < 0.99:
		sweep(mb, pts, lit, xf, EDGE, Vector3.RIGHT, 4)


static func pistol(mb: MeshBuilder, xf: Transform3D, color: Color, k: float) -> void:
	sweep(mb, [Vector3(0, 0.045, -0.05) * k, Vector3(0, -0.13, -0.05) * k], [Vector2(0.014, 0.017) * k, Vector2(0.013, 0.016) * k], xf, color, Vector3.RIGHT, 8)
	sweep(mb, [Vector3(0, 0.0, -0.03) * k, Vector3(0, 0.025, 0.05) * k], [Vector2(0.013, 0.022) * k, Vector2(0.014, 0.024) * k], xf, DARK, Vector3.RIGHT, 10)
	mb.tube(Vector3(0, -0.12, -0.05) * k, Vector3(0, -0.14, -0.05) * k, 0.007 * k, 0.007 * k, xf, GUNMETAL, 10)


## A thin throwing plate with a ground, brighter bevel around a raised core.
static func _plate(mb: MeshBuilder, outline: PackedVector2Array, depth: float, xf: Transform3D, color: Color) -> void:
	mb.prism(outline, depth * 0.45, xf, EDGE)
	for inner in Geometry2D.offset_polygon(outline, -0.008):
		mb.prism(inner, depth, xf, made(color, "steel"))


static func boomerang(mb: MeshBuilder, xf: Transform3D, color: Color) -> void:
	var up := PackedVector2Array()
	var low := PackedVector2Array()
	for i in 15:
		var t := i / 7.0 - 1.0
		var y := 0.09 - 0.17 * pow(absf(t), 1.5)
		up.append(Vector2(t * 0.21, y + 0.022 * (1.0 - pow(absf(t), 6.0))))
		low.append(Vector2(t * 0.2, y - 0.03 * (1.0 - pow(absf(t), 6.0))))
	low.reverse()
	up.append_array(low)
	_plate(mb, up, 0.013, xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), color)


static func batarang(mb: MeshBuilder, xf: Transform3D, color: Color) -> void:
	var pts := PackedVector2Array()
	for p in Emblems._bat_points():
		pts.append((Vector2(p.x, -p.y) - Vector2(0.5, -0.5)) * 0.3)
	mb.prism(pts, 0.012, xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), color)


static func shuriken(mb: MeshBuilder, xf: Transform3D, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := i * PI / 4.0
		var r := 0.1 if i % 2 == 0 else 0.03
		pts.append(Vector2(cos(a) * r, sin(a) * r))
	_plate(mb, pts, 0.008, xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), color)


static func quiver(mb: MeshBuilder, xf: Transform3D, color: Color) -> void:
	var hide := made(color, "leather")
	mb.loft([{"y": -0.27, "rx": 0.03, "rz": 0.026}, {"y": -0.25, "rx": 0.046, "rz": 0.038}, {"y": 0.2, "rx": 0.056, "rz": 0.046}, {"y": 0.22, "rx": 0.054, "rz": 0.044}], xf, hide, 20, true, false)
	mb.loft([{"y": 0.2, "rx": 0.05, "rz": 0.04}, {"y": 0.12, "rx": 0.05, "rz": 0.04}], xf, made(Color("#050505"), "leather"), 20, true, false)
	for y in [-0.2, 0.0, 0.19]:
		mb.loft([{"y": y - 0.013, "rx": 0.057, "rz": 0.048}, {"y": y + 0.013, "rx": 0.06, "rz": 0.05}], xf, made(color.darkened(0.45), "leather"), 20, false, false)
		mb.box(Vector3(0.0, y, 0.05), Vector3(0.02, 0.018, 0.006), xf, STEEL)
	for i in 7:
		var a := TAU * i / 7.0
		var at := Vector3(cos(a) * 0.028 if i else 0.0, 0.0, sin(a) * 0.022 if i else 0.0)
		arrow(mb, xf * Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -PI * 0.5 + 0.03 * sin(i * 2.0)), at + Vector3(0, 0.05 + 0.012 * (i % 3), 0)), Color("#1c1c1e"), STEEL, 0.56)
