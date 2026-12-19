@tool
extends RefCounted

const Writer = preload("plateau_tile_writer.gd")

## Rebuild one edited tile. The entry and sibling scenes are never rewritten.
static func save(edited: Node3D, path: String, aligner: PLATEAUHeightMapAligner = null) -> Error:
	if edited == null or path.get_extension() != "scn" or not edited.has_meta("plateau_portable"):
		return ERR_INVALID_PARAMETER
	var original := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	if not original:
		return ERR_FILE_CANT_READ
	var before := original.instantiate()
	var same := Writer._signature(before) == Writer._signature(edited)
	before.free()
	if not same:
		return ERR_INVALID_DATA
	var root := edited.duplicate(0) as Node3D
	root.scene_file_path = ""
	var folder := path.get_basename() + "_assets_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var err := DirAccess.make_dir_recursive_absolute(folder)
	if err == OK:
		err = _rebuild(root, folder, aligner)
	if err != OK:
		root.free()
		return err
	var pending := path.get_basename() + "_pending_%d.scn" % Time.get_ticks_usec()
	err = Writer._save_verified(root, pending)
	if err != OK:
		return err
	return DirAccess.rename_absolute(pending, path)

static func _rebuild(root: Node3D, folder: String, aligner: PLATEAUHeightMapAligner) -> Error:
	var materials := {}
	var images := {}
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh is ArrayMesh:
			return ERR_INVALID_DATA
		mi.mesh = mi.mesh.duplicate()
		if aligner:
			var feature := PLATEAUMeshData.new()
			feature.name = mi.name
			feature.mesh = mi.mesh
			var items: Array[PLATEAUMeshData] = [feature]
			if aligner.align(items).is_empty():
				return ERR_CANT_CREATE
			mi.mesh = feature.mesh
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			if not mat:
				continue
			if not materials.has(mat):
				var copy: Material = mat.duplicate()
				if copy is StandardMaterial3D and copy.albedo_texture:
					var tex: Texture2D = copy.albedo_texture
					if not images.has(tex):
						var image_path := folder.path_join("image_%d.res" % images.size())
						var image := tex.get_image()
						if image == null or ResourceSaver.save(ImageTexture.create_from_image(image),image_path) != OK:
							return ERR_FILE_CANT_WRITE
						images[tex] = load(image_path)
					copy.albedo_texture = images[tex]
				var mat_path := folder.path_join("material_%d.res" % materials.size())
				if ResourceSaver.save(copy,mat_path) != OK:
					return ERR_FILE_CANT_WRITE
				# Keep the portable scene self-contained even after moving its folder.
				copy.set_meta("plateau_material_asset", folder.get_file().path_join(mat_path.get_file()))
				if copy is StandardMaterial3D and copy.albedo_texture:
					copy.albedo_texture = ImageTexture.create_from_image(copy.albedo_texture.get_image())
				materials[mat] = copy
			mi.mesh.surface_set_material(s, materials[mat])
			mi.set_surface_override_material(s, null)
		mi.material_override = null
		for collision in mi.find_children("*", "CollisionShape3D", true, false):
			if collision.get_parent().get_parent() == mi and collision.shape is ConcavePolygonShape3D:
				collision.shape = mi.mesh.create_trimesh_shape()
	return OK

# Write a sibling generation. Only the editor switches the entry after
# every scene has been saved and reopened with its original ID signature.
static func adjust_all(city: Node3D, generation: String, material: Material, mask: int, key: String, value: String, package := "", lod := -1) -> Error:
	const Adjust = preload("plateau_adjust.gd")
	if not generation.is_valid_identifier() or not city.has_method("tile_path") or city.scene_file_path.is_empty():
		return ERR_INVALID_PARAMETER
	var folder := city.scene_file_path.get_base_dir().path_join(generation)
	if DirAccess.dir_exists_absolute(folder):
		return ERR_ALREADY_EXISTS
	var err := DirAccess.make_dir_recursive_absolute(folder)
	if err != OK:
		return err
	for tile in city.catalog.tiles:
		var name := str(tile.address)
		if not name.is_valid_filename():
			return ERR_INVALID_DATA
		var block: Node3D = city.instantiate_tile(tile)
		if not block:
			return ERR_FILE_CANT_READ
		block.remove_meta("plateau_transient_tile")
		block.scene_file_path = ""
		for mi in Adjust.meshes([block],package,lod):
			var mesh := Adjust.material_mesh(mi,material,mask,key,value)
			if mesh:
				mi.mesh = mesh
				mi.material_override = null
				for s in mesh.get_surface_count():
					mi.set_surface_override_material(s,null)
		var assets := folder.path_join(name+"_assets")
		err = DirAccess.make_dir_recursive_absolute(assets)
		if err == OK:
			err = _rebuild(block,assets,null)
		if err != OK:
			block.free()
			return err
		err = Writer._save_verified(block,folder.path_join(name+".scn"))
		if err != OK:
			return err
	var file := FileAccess.open(folder.path_join("catalog.json"),FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify(city.catalog,"\t",true,true)):
		return ERR_FILE_CANT_WRITE
	return OK
