class_name Kit
## Props from the Quaternius Sci-Fi Essentials Kit (CC0).

const DIR := "res://models/quaternius/scifi/"
static var _meshes := {}


static func mesh(n: String) -> Mesh:
	if not _meshes.has(n):
		var scene := (load(DIR + n + ".gltf") as PackedScene).instantiate()
		var found := scene.find_children("*", "MeshInstance3D", true, false)
		_meshes[n] = (found[0] as MeshInstance3D).mesh
		scene.free()
	return _meshes[n]


static func prop(n: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh(n)
	return mi
