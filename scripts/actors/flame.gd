class_name Flame
extends RefCounted
## Living fire worn on the body (Firestorm's and Deathstorm's burning heads).

static var _shader: Shader


static func crown(parent: Node3D, color: Color, k := 1.0) -> void:
	if _shader == null:
		_shader = load("res://shaders/flame.gdshader")
	for layer in 3:
		var mi := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = (0.125 - layer * 0.02) * k
		ball.height = ball.radius * 2.0
		ball.radial_segments = 28
		ball.rings = 20
		mi.mesh = ball
		mi.position = Vector3(0, 0.075, 0.018) * k
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("tint", color.lerp(Color("#ffc860") if color.r > color.b else Color("#c8dcff"), layer * 0.3))
		m.set_shader_parameter("tall", (0.17 - layer * 0.04) * k)
		m.set_shader_parameter("seed", layer * 3.7)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	# Licks and sparks that break away and trail as the wearer moves.
	var p := CPUParticles3D.new()
	p.amount = 46
	p.lifetime = 0.55
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.075 * k
	p.position = Vector3(0, 0.1, 0.03) * k
	p.direction = Vector3.UP
	p.spread = 14.0
	p.gravity = Vector3(0, 1.6, 0)
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.7
	p.angle_max = 360.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 0.6))
	shrink.add_point(Vector2(0.25, 1.0))
	shrink.add_point(Vector2(1, 0.05))
	p.scale_amount_curve = shrink
	var hot := color.lerp(Color("#ffd860") if color.r > color.b else Color("#d8ecff"), 0.7)
	var fade := Gradient.new()
	fade.set_color(0, Color(hot, 0.0))
	fade.set_color(1, Color(color.darkened(0.6), 0.0))
	fade.add_point(0.15, Color(hot, 0.75))
	fade.add_point(0.55, Color(color, 0.55))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(0.13, 0.13) * k
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	glow.vertex_color_use_as_albedo = true
	glow.albedo_texture = _puff()
	q.material = glow
	p.mesh = q
	parent.add_child(p)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.2
	light.omni_range = 3.5
	light.position = Vector3(0, 0.25, 0)
	parent.add_child(light)


static func _puff() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.4, Color(1, 1, 1, 0.6))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t
