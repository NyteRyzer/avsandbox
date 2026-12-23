class_name RigBody
extends Node3D
## A rigged base body (Quaternius, CC0) in a shader-drawn outfit, animated by
## the Universal Animation Library. CharacterModel drives it when a look has
## "rig": "male" or "female". Model space faces +Z, feet at y = 0.

const DIR := "res://models/quaternius/"
const BODY := {"male": "bodies/Superhero_Male_FullBody.gltf", "female": "bodies/Superhero_Female_FullBody.gltf"}
const SKIN := {
	"male": ["bodies/T_Superhero_Male_Light.png", "bodies/T_Superhero_Male_Normal.png"],
	"female": ["bodies/T_Superhero_Female_Light_BaseColor.png", "bodies/T_Superhero_Female_Normal.png"],
}
const HAIR := {"long": "Hair_Long", "buns": "Hair_Buns", "buzz": "Hair_Buzzed", "short": "Hair_SimpleParted"}
const MEASURE := {
	"male": {"neck_y": 1.53, "waist_y": 1.02, "shoulder_x": 0.21, "wrist_x": 0.70},
	"female": {"neck_y": 1.475, "waist_y": 1.0, "shoulder_x": 0.155, "wrist_x": 0.635},
}
## Which clip an action plays. Lists alternate by combo step.
const ACTIONS := {
	"punch": ["Punch_Jab", "Punch_Cross"], "flurry": ["Punch_Jab", "Punch_Cross"], "claw": ["Punch_Cross", "Punch_Jab"],
	"kick": ["Punch_Cross"], "heavy": ["Punch_Cross"], "stretch": ["Punch_Jab"],
	"staff": ["Sword_Attack"], "blade": ["Sword_Attack"], "slam": ["Sword_Attack"], "throw": ["Sword_Attack"],
	"gun": ["Pistol_Shoot"], "dual_guns": ["Pistol_Shoot"], "bow": ["Pistol_Aim_Neutral"],
}
const CAST := "Spell_Simple_Shoot"

static var _library: AnimationLibrary
static var _meshes := {}
static var _shader: Shader

var skeleton: Skeleton3D
var player: AnimationPlayer
var clip := ""


## The clip library, without the position tracks that would bend other bodies
## to the mannequin's proportions (only the pelvis moves).
static func library() -> AnimationLibrary:
	if _library:
		return _library
	var src := (load(DIR + "anim/UAL1_Standard.glb") as PackedScene).instantiate()
	var from: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
	_library = AnimationLibrary.new()
	for n in from.get_animation_list():
		var a: Animation = from.get_animation(n).duplicate(true)
		for t in range(a.get_track_count() - 1, -1, -1):
			var kind := a.track_get_type(t)
			if kind == Animation.TYPE_SCALE_3D or (kind == Animation.TYPE_POSITION_3D
					and not str(a.track_get_path(t)).ends_with(":pelvis")):
				a.remove_track(t)
		# The importer turns a "_Loop" suffix into the loop flag and drops it.
		if str(n).ends_with("_Loop"):
			a.loop_mode = Animation.LOOP_LINEAR
		_library.add_animation(str(n).trim_suffix("_Loop"), a)
	src.free()
	return _library


## The body mesh with each vertex's rest position kept in CUSTOM0.
static func _with_rest(m: Mesh, key: String) -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	var arr := m.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var rest := PackedFloat32Array()
	rest.resize(vs.size() * 4)
	for i in vs.size():
		rest[i * 4] = vs[i].x
		rest[i * 4 + 1] = vs[i].y
		rest[i * 4 + 2] = vs[i].z
	arr[Mesh.ARRAY_CUSTOM0] = rest
	for extra in [Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		arr[extra] = null
	var flags: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	flags |= (m as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	_meshes[key] = out
	return out


func build(look: Dictionary) -> void:
	var sex := "female" if str(look.get("rig")) == "female" else "male"
	var scene := (load(DIR + BODY[sex]) as PackedScene).instantiate()
	add_child(scene)
	skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	var hair_color := Color(str(look.get("hair", "#2a1c12")))
	for c in skeleton.get_children():
		if not (c is MeshInstance3D):
			continue
		var mi := c as MeshInstance3D
		if str(mi.name).to_lower().begins_with("superhero"):
			mi.mesh = _with_rest(mi.mesh, sex)
			mi.set_surface_override_material(0, _outfit(look, sex))
		elif str(mi.name) == "Eyebrows":
			mi.set_surface_override_material(0, _hair_mat(hair_color.darkened(0.25)))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_hair(str(look.get("hair_style", "short")), hair_color, sex)
	if look.get("facial", "") in ["beard", "goatee"]:
		_wear("Hair_Beard", hair_color)
	player = AnimationPlayer.new()
	scene.add_child(player)
	player.add_animation_library("", library())
	go("Idle")
	player.seek(randf() * 2.0)


func _add_hair(style: String, color: Color, sex: String) -> void:
	if style in ["bald", "none"]:
		return
	var pick: String = {"ponytail": "buns", "bob": "long", "wild": "long", "curly": "buns" if sex == "female" else "short",
		"slick": "short"}.get(style, style)
	_wear(HAIR.get(pick, "Hair_SimpleParted"), color)


## Moves a head-rigged hair mesh onto this skeleton (the bones match by name).
func _wear(file: String, color: Color) -> void:
	var scene := (load(DIR + "hair/" + file + ".gltf") as PackedScene).instantiate()
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var copy := MeshInstance3D.new()
		copy.name = file
		copy.mesh = mi.mesh
		copy.skin = mi.skin
		copy.set_surface_override_material(0, _hair_mat(color))
		skeleton.add_child(copy)
		copy.skeleton = NodePath("..")
	scene.free()


static func _hair_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	m.normal_enabled = true
	m.normal_texture = load(DIR + "hair/T_Hair_1_Normal.png")
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _outfit(look: Dictionary, sex: String) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://shaders/rig_outfit.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("skin_tex", load(DIR + SKIN[sex][0]))
	m.set_shader_parameter("normal_tex", load(DIR + SKIN[sex][1]))
	for k in MEASURE[sex]:
		m.set_shader_parameter(k, MEASURE[sex][k])
	# Skin colours are absolute in a look; the light texture averages this tone.
	var skin := Color(str(look.get("skin", "#e0ac86")))
	var base := Color("#dcae8c")
	m.set_shader_parameter("skin_tint", Color(skin.r / base.r, skin.g / base.g, skin.b / base.b))
	var o: Dictionary = look.get("outfit", {})
	for k in ["top", "accent", "pants", "boots", "gloves", "belt"]:
		if o.has(k):
			m.set_shader_parameter(k, Color(str(o[k])))
	for k in ["sleeve", "glove", "boot_h", "loose", "pattern", "emblem", "mask", "glow"]:
		if o.has(k):
			m.set_shader_parameter(k, o[k])
	return m


func go(n: String, speed := 1.0, blend := 0.18, restart := false) -> void:
	if not player.has_animation(n):
		return
	player.speed_scale = speed
	if n == clip and not restart:
		return
	clip = n
	if restart:
		player.stop(true)
	player.play(n, blend)


## Plays what the character is doing. `fresh` restarts a repeated action.
func animate(delta: float, s: Dictionary) -> void:
	var speed: float = s["speed"]
	var tilt := 0.0
	if s["dead"]:
		go("Death01")
	elif s["action"] != "":
		var a: String = s["action"]
		var list: Array = ACTIONS.get(a, [CAST])
		var n: String = list[int(s["step"]) % list.size()]
		if s["fresh"] or clip != n:
			go(n, clampf(player.get_animation(n).length / maxf(0.15, s["length"]), 0.7, 3.0), 0.08, true)
	elif s["flying"]:
		# No flight clip: the airborne pose, tipped forward with speed.
		go("Jump", 0.5, 0.3)
		tilt = clampf(speed / 25.0, 0.0, 1.0) * 1.25
	elif s["rolling"]:
		go("Roll", 1.6)
	elif s["hit"]:
		go("Hit_Chest", 1.4, 0.08)
	elif not s["grounded"]:
		go("Jump")
	elif speed > 6.5:
		go("Sprint", clampf(speed / 7.5, 0.8, 2.4))
	elif speed > 2.6:
		go("Jog_Fwd", clampf(speed / 4.0, 0.7, 1.7))
	elif speed > 0.3:
		go("Walk", clampf(speed / 1.5, 0.6, 1.8))
	else:
		go("Idle")
	# Tip about the hips rather than the feet.
	rotation.x = lerpf(rotation.x, tilt, minf(1.0, delta * 6.0))
	position = Vector3(0, 0.95, 0) - basis * Vector3(0, 0.95, 0)
