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
	"punch": ["Punch_Jab", "Punch_Cross", "Melee_Hook"], "flurry": ["Punch_Jab", "Punch_Cross", "Melee_Hook"],
	"claw": ["Zombie_Scratch"], "stretch": ["Punch_Jab"],
	"heavy": ["Melee_Hook"],
	"blade": ["Sword_Regular_A", "Sword_Regular_B"], "staff": ["Sword_Regular_B", "Sword_Regular_A"],
	"throw": ["OverhandThrow"], "gun": ["Pistol_Shoot"], "dual_guns": ["Pistol_Shoot"], 
	"dodge": ["Roll"], "slide": ["Slide"], "mantle": ["ClimbUp_1m"], "shield": ["Idle_Shield"],
	"stagger": ["Hit_Knockback"], "hero_land": ["NinjaJump_Land"],
}
## The wardrobe cut by tools/tailor.gd. fabric: 0 knit 1 twill 2 leather 3 suit.
## The rest says how much skin a piece covers (see rig_outfit.gdshader).
const CLOTHES := {
	"tee": {"sleeve": 0.42}, "under": {"sleeve": 0.12}, "shirt": {"fabric": 1, "sleeve": 0.97}, "hoodie": {"sleeve": 1.0},
	"jacket": {"fabric": 1, "sleeve": 0.98}, "coat": {"fabric": 1, "sleeve": 0.98}, "suit": {"fabric": 3, "sleeve": 0.97},
	"trousers": {"fabric": 1, "leg": 0.045}, "tucked": {"fabric": 1, "leg": 0.16}, "shorts": {"fabric": 1, "leg": 0.57},
	"tights": {"fabric": 3, "leg": 0.16}, "skirt": {"fabric": 1, "leg": 0.66},
	"shoes": {"fabric": 2, "foot": 0.112}, "boots": {"fabric": 2, "foot": 0.42},
	"gloves": {"fabric": 2, "hand": 0.92}, "gauntlets": {"fabric": 2, "hand": 0.6},
	"belt": {"fabric": 2}, "utility": {"fabric": 2}, "yoke": {"fabric": 2}, "chevron": {"fabric": 2}, "sash": {"fabric": 1},
	"vest": {"fabric": 2}, "cape": {"fabric": 0}, "mask": {"fabric": 2},
	"cowl": {"fabric": 2}, "fullmask": {"fabric": 2}, "halfmask": {"fabric": 2}, "helmet": {"fabric": 4}, "lenses": {"fabric": 2},
	"goggles": {"fabric": 2}, "shades": {"fabric": 2}, "hood": {"fabric": 1}, "mane": {"fabric": 6}, "tail": {"fabric": 6},
	"moto": {"fabric": 2, "sleeve": 0.98}, "corset": {"fabric": 2}, "piping": {"fabric": 3}, "tie": {"fabric": 1}, "badge": {"fabric": 3},
	"strap": {"fabric": 2}, "plates": {"fabric": 4}, "pauldrons": {"fabric": 4}, "greaves": {"fabric": 4},
	"cap": {"fabric": 1}, "beanie": {"fabric": 0}, "bandana": {"fabric": 1},
	"panels": {"fabric": 2}, "curls": {"fabric": 7}, "ape": {"fabric": 2}, "shark": {"fabric": 2}, "spikes": {"fabric": 2}, "crest": {"fabric": 4},
}
## Too small or too tucked away to need a shadow of their own.
const NO_SHADOW := ["under", "belt", "mask", "gloves", "chevron", "sash", "yoke", "lenses", "goggles", "shades", "piping", "tie", "badge", "strap", "halfmask"]
const CAST := "Spell_Simple_Shoot"

static var _library: AnimationLibrary
static var _meshes := {}
static var _shader: Shader
static var _cloth: Shader

var skeleton: Skeleton3D
var player: AnimationPlayer
var clip := ""
var swaps := {}             # a look's own clips, e.g. {"Idle": "Idle_FoldArms"}


## The clip library, without the position tracks that would bend other bodies
## to the mannequin's proportions (only the pelvis moves).
static func library() -> AnimationLibrary:
	if _library:
		return _library
	_library = AnimationLibrary.new()
	_add_clips("anim/UAL1_Standard.glb")
	_add_clips("anim/UAL2_Standard.glb")
	return _library


static func _add_clips(file: String) -> void:
	var src := (load(DIR + file) as PackedScene).instantiate()
	var from: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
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
		var title := str(n).trim_suffix("_Loop")
		if not _library.has_animation(title):
			_library.add_animation(title, a)
	src.free()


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
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], _lods(arr, flags), flags)
	_meshes[key] = out
	return out


## Reduced index lists, so distant bodies stay cheap. Worked out once per body:
## Godot 4.3 can't read back the ones the importer made.
static func _lods(arr: Array, flags: int) -> Dictionary:
	var out := {}
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, null, "", flags)
	im.generate_lods(60.0, 25.0, [])
	if (im.get_surface_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() != (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
		return out    # indices would not match our vertices
	for l in im.get_surface_lod_count(0):
		out[im.get_surface_lod_size(0, l)] = im.get_surface_lod_indices(0, l)
	return out


func build(look: Dictionary) -> void:
	swaps = look.get("clips", {})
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
			mi.set_surface_override_material(0, _skin_mat(look, sex))
			_dress(look, sex, mi.skin)
		elif str(mi.name) == "Eyebrows":
			mi.set_surface_override_material(0, _hair_mat(hair_color.darkened(0.25)))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wear := wardrobe(look)
	var hidden := Wardrobe.HIDES_HAIR.any(func(k) -> bool: return wear.has(k))
	_add_hair(str(look.get("hair_style", "short")), hair_color, sex, hidden)
	if look.get("facial", "") in ["beard", "goatee"] and not wear.has("fullmask") and not wear.has("helmet"):
		_wear("Hair_Beard", hair_color)
	player = AnimationPlayer.new()
	scene.add_child(player)
	player.add_animation_library("", library())
	go("Idle")
	player.seek(randf() * 2.0)


## Under a hood or cowl only long hair shows, falling out behind.
func _add_hair(style: String, color: Color, sex: String, hidden := false) -> void:
	if style in ["bald", "none"]:
		return
	if hidden:
		return
	if sex == "female" and style == "curly":
		return      # modelled curls, see _dress
	var pick: String = {"ponytail": "short", "bob": "long", "wild": "long", "curly": "short",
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


## What a look wears: {piece: [colour, trim]}. Looks without a "wear" list get
## a T-shirt, trousers and shoes in their colours.
static func wardrobe(look: Dictionary) -> Dictionary:
	var o: Dictionary = look.get("outfit", {})
	if o.has("wear"):
		return o["wear"]
	return {"tee": [o.get("top", "#506070")], "trousers": [o.get("pants", "#2a3040")], "shoes": [o.get("boots", "#2a2420")]}


func _dress(look: Dictionary, sex: String, skin: Skin) -> void:
	if _cloth == null:
		_cloth = load("res://shaders/cloth.gdshader")
	var o: Dictionary = look.get("outfit", {})
	var wear := wardrobe(look).duplicate()
	var style := str(look.get("hair_style", ""))
	var covered: bool = wear.has("hood") or wear.has("helmet") or wear.has("fullmask")
	if sex == "female" and not covered:
		var hair := str(look.get("hair", "#2a1c12"))
		if style == "curly" and not wear.has("cowl"):
			wear["curls"] = [hair]
		elif style == "ponytail" and not wear.has("cowl"):
			wear["tail"] = [hair]
		elif style in ["long", "wild", "mane"] or ((wear.has("cowl") or wear.has("cap") or wear.has("beanie")) and style != "short"):
			wear["mane"] = [hair]
	for piece in wear:
		var tint: Array = wear[piece]
		var mi := MeshInstance3D.new()
		mi.name = str(piece)
		mi.mesh = load("res://models/clothes/%s_%s.res" % [piece, sex])
		mi.skin = skin
		var m := ShaderMaterial.new()
		m.shader = _cloth
		var color := Color(str(tint[0]))
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("trim", Color(str(tint[1])) if tint.size() > 1 else color.darkened(0.3))
		m.set_shader_parameter("fabric", o["fabric"] if o.has("fabric") and piece in ["suit", "tights", "cowl"] else CLOTHES[piece].get("fabric", 0))
		if piece == "lenses" or (piece == "goggles" and look.has("goggle_glow")):
			m.set_shader_parameter("lamp", 2.5)
		if piece == "badge":
			var e: Dictionary = o.get("badge", {})
			var tex := Emblems.texture(str(e.get("kind", "circle")), Color(str(e.get("c1", "#ffffff"))), Color(str(e.get("c2", "#ffffff"))))
			m.set_shader_parameter("badge_tex", tex)
			m.set_shader_parameter("badge_size", float(e.get("size", 0.15)) * 1.25)
			m.set_shader_parameter("badge_flip", bool(e.get("flip", false)))
			m.set_shader_parameter("lift", 0.016 if ["moto", "jacket", "coat", "plates", "vest"].any(func(k) -> bool: return wear.has(k)) else 0.002)
		if wear.has("skirt") and piece in ["skirt", "belt", "utility", "tights"]:
			m.set_shader_parameter("lift", -0.004 if piece == "tights" else 0.012)
		m.set_shader_parameter("neck_y", MEASURE[sex]["neck_y"])
		if piece in ["suit", "tee", "yoke"] and not (piece == "suit" and wear.has("yoke")):
			m.set_shader_parameter("emblem", o.get("emblem", 0))
			m.set_shader_parameter("mark", Color(str(o.get("mark", "#f0f0f0"))))
			m.set_shader_parameter("glow", o.get("glow", 0.0))
		if piece == "cape":
			m.set_shader_parameter("sway", 1.0)
		mi.set_surface_override_material(0, m)
		if piece in NO_SHADOW:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 60.0
		skeleton.add_child(mi)
		mi.skeleton = NodePath("..")


static func _skin_mat(look: Dictionary, sex: String) -> ShaderMaterial:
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
	# Deep tones need the texture's own warmth taken out, or they go nearly black.
	var base := Color("#b07c58").lerp(Color("#d6a684"), smoothstep(0.3, 0.65, skin.get_luminance()))
	m.set_shader_parameter("skin_tint", Color(skin.r / base.r, skin.g / base.g, skin.b / base.b))
	var cover := {"sleeve": -1.0, "leg": 9.0, "foot": 0.0, "hand": 9.0}
	for piece in wardrobe(look):
		var c: Dictionary = CLOTHES[piece]
		cover["sleeve"] = maxf(cover["sleeve"], c.get("sleeve", -1.0))
		cover["leg"] = minf(cover["leg"], c.get("leg", 9.0))
		cover["foot"] = maxf(cover["foot"], c.get("foot", 0.0))
		cover["hand"] = minf(cover["hand"], c.get("hand", 9.0))
	for k in cover:
		m.set_shader_parameter("hide_" + k, cover[k])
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


## Hand props and headgear ride on the bones. `at` is in skeleton space (rest pose).
func attach(bone: int, at: Transform3D) -> Node3D:
	var b := BoneAttachment3D.new()
	skeleton.add_child(b)
	b.bone_idx = bone
	var n := Node3D.new()
	n.transform = skeleton.get_bone_global_rest(bone).affine_inverse() * at
	b.add_child(n)
	return n


## Model space position of a bone right now.
func bone_point(bone: int) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin


## Closed fists, taken from the punching clip.
static var _fist := {}
var grip := {"l": false, "r": false}

func _close_hands(all: bool) -> void:
	if _fist.is_empty():
		var a := library().get_animation("Punch_Jab")
		for t in a.get_track_count():
			var bone := str(a.track_get_path(t)).get_slice(":", 1)
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D and ["index", "middle", "ring", "pinky", "thumb"].any(func(f) -> bool: return bone.begins_with(f)):
				_fist[bone] = a.rotation_track_interpolate(t, 0.2)
	for bone in _fist:
		if all or grip["l" if str(bone).ends_with("_l") else "r"]:
			var i := skeleton.find_bone(bone)
			if i >= 0:
				skeleton.set_bone_pose_rotation(i, _fist[bone])


const _HALF := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))   # the model faces -Z, the skeleton +Z

static func _turn(b: Basis) -> Basis:
	return _HALF * b.orthonormalized() * _HALF


## Moves one bone toward a rotation given in skeleton space.
func _aim(bone: int, target: Basis, w: float, g: Dictionary) -> void:
	var parent := skeleton.get_bone_parent(bone)
	if not g.has(parent):
		g[parent] = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	var above: Basis = g[parent]
	var q := skeleton.get_bone_pose_rotation(bone).slerp((above.inverse() * target).orthonormalized().get_rotation_quaternion(), w)
	skeleton.set_bone_pose_rotation(bone, q)
	g[bone] = above * Basis(q)


func _rest(bone: int) -> Basis:
	return skeleton.get_bone_global_rest(bone).basis.orthonormalized()


## Lays CharacterModel's hand-made poses (flight, bows, casting, kicks) over
## the clip: `full` for the whole body, `upper` for the spine and arms alone.
func pose_over(m: CharacterModel, full: float, upper: float, point_toes := 0.0) -> void:
	var g := {}
	var hips := _turn(m.hips.basis)
	var body := _turn(m.hips.basis * m.spine.basis)
	var chest := body
	if full > 0.0:
		_aim(1, hips * _rest(1), full, g)
		var lift := Vector3(0, m.hips.position.y - float(m.D["hip_y"]), 0)
		skeleton.set_bone_pose_position(1, skeleton.get_bone_pose_position(1).lerp(
			skeleton.get_bone_global_rest(0).affine_inverse() * (skeleton.get_bone_global_rest(1).origin + lift), full))
		for b in [2, 3, 4, 5]:
			_aim(b, body * _rest(b), full, g)
		_aim(6, _turn(m.hips.basis * m.spine.basis * m.head.basis) * _rest(6), full, g)
		for leg in [[m.th_l, m.kn_l, 55], [m.th_r, m.kn_r, 60]]:
			var thigh: Basis = m.hips.basis * (leg[0] as Node3D).basis
			var shin := _turn(thigh * (leg[1] as Node3D).basis)
			_aim(leg[2], _turn(thigh) * _rest(leg[2]), full, g)
			_aim(leg[2] + 1, shin * _rest(leg[2] + 1), full, g)
			_aim(leg[2] + 2, shin * Basis(Vector3.RIGHT, point_toes) * _rest(leg[2] + 2), full, g)
	else:
		var now := skeleton.get_bone_global_pose(2).basis.orthonormalized()
		_aim(2, _turn(m.spine.basis) * now, upper * 0.8, g)
		g[3] = g[2] * Basis(skeleton.get_bone_pose_rotation(3))
		g[4] = g[3] * Basis(skeleton.get_bone_pose_rotation(4))
		chest = g[4] * _rest(4).inverse()
	var w := maxf(full, upper)
	for arm in [[m.sh_l, m.el_l, 8, -1.0], [m.sh_r, m.el_r, 32, 1.0]]:
		# The skeleton rests in a T-pose; the poses count from arms hanging down.
		var down := Basis(Vector3.BACK, PI * 0.5 * arm[3])
		var up := chest * _turn((arm[0] as Node3D).basis)
		var fore := up * _turn((arm[1] as Node3D).basis)
		g[arm[2] - 1] = g.get(4, skeleton.get_bone_global_pose(4).basis.orthonormalized()) * Basis(skeleton.get_bone_pose_rotation(arm[2] - 1))
		_aim(arm[2], up * down * _rest(arm[2]), w, g)
		_aim(arm[2] + 1, fore * down * _rest(arm[2] + 1), w, g)
		_aim(arm[2] + 2, fore * down * _rest(arm[2] + 2), w, g)


## Actions that are clips from start to finish, feet included.
const WHOLE := ["dodge", "slide", "mantle", "stagger", "hero_land"]
## Idle mannerisms: a clip, or the hand-made arm pose over the breathing idle.
const IDLES := {"arms_crossed": "Idle_FoldArms", "blade_low": "Sword_Idle"}

var _full := 0.0
var _upper := 0.0
var _lean := 0.0
var _layered := false


## Plays what the character is doing. `fresh` restarts a repeated action.
func animate(delta: float, s: Dictionary) -> void:
	var speed: float = s["speed"]
	var model: CharacterModel = s.get("model")
	var action: String = s["action"]
	var acting := action != ""
	var has_clip := ACTIONS.has(action)
	var full := 0.0
	var upper := 0.0
	var toes := 0.0
	var lean := 0.0
	if s["dead"]:
		go("Death01")
	elif s["flying"] and model and not (acting and action in WHOLE):
		go("Idle", 0.4)
		full = 1.0
		toes = 0.9
	elif acting and has_clip and (action in WHOLE or (speed < 3.0 and s["grounded"]) or model == null):
		var list: Array = ACTIONS[action]
		var n: String = list[int(s["step"]) % list.size()]
		if s["fresh"] or clip != n:
			go(n, clampf(player.get_animation(n).length / maxf(0.15, s["length"]), 0.7, 3.0), 0.08, true)
	elif acting and model == null:
		if s["fresh"] or clip != CAST:
			go(CAST, clampf(player.get_animation(CAST).length / maxf(0.15, s["length"]), 0.7, 3.0), 0.08, true)
	else:
		if s["hit"] and not acting:
			go("Hit_Chest", 1.4, 0.08)
		elif not s["grounded"]:
			go(swaps.get("Jump", "NinjaJump_Idle" if speed > 9.0 else "Jump"))
		elif speed > 6.5:
			go(swaps.get("Sprint", "Sprint"), clampf(speed / 7.5, 0.8, 2.6))
		elif speed > 2.6:
			go(swaps.get("Jog_Fwd", "Jog_Fwd"), clampf(speed / 4.0, 0.7, 1.7))
		elif speed > 0.3:
			go(swaps.get("Walk", "Walk"), clampf(speed / 1.5, 0.6, 1.8))
		else:
			var style := str(s.get("idle", ""))
			go(swaps.get("Idle", IDLES.get(style, "Idle")))
			if not IDLES.has(style) and style not in ["", "relaxed", "float"] and not swaps.has("Idle"):
				upper = 0.85
		if acting:
			# On the move the legs keep running and the arms do the work; standing
			# still, kicks, slams and power-ups take the whole body.
			if speed < 1.5 and s["grounded"] and not has_clip:
				full = 1.0
			else:
				upper = 1.0
		elif speed > 14.0 and s["grounded"] and s.get("sprint", "") != "":
			# Speedsters lean into it; some hold their arms a way of their own.
			lean = 0.34
			if s["sprint"] in ["arms_back", "phantom", "armored", "cape"]:
				upper = 0.9
		elif speed > 2.6 and s["grounded"] and s.get("run", "") in ["ninja", "glide", "stalk", "lumber"]:
			upper = 0.75
	var quick := minf(1.0, delta * (16.0 if acting else 8.0))
	_full = lerpf(_full, full, quick) if absf(_full - full) > 0.01 else full
	_upper = lerpf(_upper, upper, quick) if absf(_upper - upper) > 0.01 else upper
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if _layered:
		skeleton.reset_bone_poses()      # bones the clip doesn't move would keep last frame's pose
	_layered = _full > 0.0 or _upper > 0.0 or _lean > 0.0 or lean > 0.0 or grip["l"] or grip["r"]
	player.advance(delta)
	_lean = lerpf(_lean, lean, minf(1.0, delta * 6.0))
	if _lean > 0.01:
		skeleton.set_bone_pose_rotation(1, _rest(0).inverse().get_rotation_quaternion() * Quaternion(Vector3.RIGHT, _lean) * _rest(0).get_rotation_quaternion() * skeleton.get_bone_pose_rotation(1))
	if model and (_full > 0.0 or _upper > 0.0):
		pose_over(model, _full, _upper, toes)
	if grip["l"] or grip["r"] or s["flying"]:
		_close_hands(s["flying"])
	if model and model.stretch_now() > 1.02:
		skeleton.set_bone_pose_scale(33, Vector3(1, model.stretch_now(), 1))
	elif skeleton.get_bone_pose_scale(33).y > 1.01:
		skeleton.set_bone_pose_scale(33, Vector3.ONE)
