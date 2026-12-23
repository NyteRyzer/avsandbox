class_name Pickups
extends Node3D
## Weapons dropped by knocked-out thugs and police. Walk over one to grab it:
## it replaces your primary attack until the ammo runs out.

const DROPS := {
	"thug": [["Pistol", 24], ["Assault Rifle", 40], ["Katana", 30], ["Shotgun", 10]],
	"police": [["Pistol", 24], ["Shotgun", 10], ["Assault Rifle", 40]],
}

var world
var items: Array = []    # {node, weapon, ammo}
var _spin := 0.0


const GUN_MODELS := {"Pistol": "Gun_Pistol", "Shotgun": "Gun_Revolver", "Assault Rifle": "Gun_Rifle"}
const HEALTH := 30.0


func drop_from(a: Actor) -> void:
	var team := str(a.team)
	if DROPS.has(team) and randf() < 0.18:
		spawn_health(a.global_position + Vector3(0.8, 0.6, 0))
	if not DROPS.has(team) or randf() > 0.3:
		return
	var pick: Array = DROPS[team][randi() % DROPS[team].size()]
	spawn(a.global_position + Vector3(0, 0.6, 0), str(pick[0]), int(pick[1]))


## A med kit: walk over it when hurt.
func spawn_health(pos: Vector3) -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_position = pos
	var body := Kit.prop("Prop_HealthPack")
	body.position.y = -0.3
	n.add_child(body)
	n.add_child(_halo(Color("#60ff90")))
	items.append({"node": n, "health": HEALTH, "life": 40.0})


func _halo(color: Color) -> MeshInstance3D:
	var halo := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.65
	halo.mesh = tm
	halo.material_override = FX.glow_mat(color, 0.7)
	halo.position.y = -0.5
	return halo


func spawn(pos: Vector3, weapon_name: String, ammo: int) -> void:
	var weapon := {}
	for w in Loadout.WEAPONS["primary"]:
		if w["name"] == weapon_name:
			weapon = w.duplicate(true)
	if weapon.is_empty():
		return
	var n := Node3D.new()
	add_child(n)
	n.global_position = pos
	if GUN_MODELS.has(weapon_name):
		var gun := Kit.prop(GUN_MODELS[weapon_name])
		gun.scale = Vector3.ONE * 1.4
		n.add_child(gun)
	else:
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.08, 1.1)
		body.mesh = bm
		body.material_override = CharacterModel.mat(Color("#c9ced4"), 0.6)
		n.add_child(body)
	n.add_child(_halo(Color("#ffd23a")))
	var l := Label3D.new()
	l.text = "%s (%d)" % [weapon_name, ammo]
	l.font_size = 48
	l.pixel_size = 0.01
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 0.6
	l.modulate = Color("#ffe8a0")
	n.add_child(l)
	items.append({"node": n, "weapon": weapon, "ammo": ammo, "life": 40.0})


func _process(delta: float) -> void:
	if world == null or world.player == null or not is_instance_valid(world.player):
		return
	_spin += delta
	var p: Actor = world.player
	for it in items.duplicate():
		var n: Node3D = it["node"]
		it["life"] -= delta
		if not is_instance_valid(n) or it["life"] <= 0.0:
			if is_instance_valid(n):
				n.queue_free()
			items.erase(it)
			continue
		n.rotation.y = _spin * 2.0
		var near: bool = not p.dead and n.global_position.distance_to(p.global_position + Vector3.UP * 0.6) < 1.8
		if it.has("health"):
			if near and p.hp < p.max_hp:
				p.heal(it["health"])
				world.notify("Med kit: +%d health" % int(it["health"]), Color("#60ff90"))
				n.queue_free()
				items.erase(it)
			continue
		if not p.civilian and not p.dead and n.global_position.distance_to(p.global_position + Vector3.UP * 0.6) < 1.8:
			p.equip_pickup(it["weapon"], int(it["ammo"]))
			world.notify("Picked up a %s (%d)" % [it["weapon"]["name"], it["ammo"]], Color("#ffe8a0"))
			Game.record("pickups")
			n.queue_free()
			items.erase(it)


func clear() -> void:
	for it in items:
		if is_instance_valid(it["node"]):
			it["node"].queue_free()
	items.clear()
