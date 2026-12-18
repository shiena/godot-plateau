@tool
extends Node3D

## This script is embedded in the entry scene. Keep it independent of the SDK.
@export_storage var catalog: Dictionary
@export_storage var directory: String

func tile_path(tile: Dictionary) -> String:
	return scene_file_path.get_base_dir().path_join(directory).path_join(tile.address + ".scn")

func instantiate_tile(tile: Dictionary) -> Node3D:
	var path := tile_path(tile)
	if not ResourceLoader.exists(path):
		return null
	var packed := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not packed:
		return null
	var node := packed.instantiate() as Node3D
	if node:
		node.set_meta("plateau_transient_tile", true)
	return node
