@tool
extends Node3D

## This script is embedded in the entry scene. Keep it independent of the SDK.
@export_storage var catalog: Dictionary
@export_storage var directory: String
@export_range(1, 10000) var max_tiles := 128
@export_range(1, 1000000) var max_nodes := 50000
@export var auto_update := true
@export var preview_in_editor := false

var _loaded := {}
var _retiring := {}
var _wanted := {}
var _failed := {}
var _last_position := Vector3.INF
var _reserved_nodes := 0

func _ready() -> void:
	set_process(true)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint() and not preview_in_editor:
		if not _loaded.is_empty():
			clear_tiles()
		return
	if auto_update:
		var camera := get_viewport().get_camera_3d()
		if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
			var editor := Engine.get_singleton("EditorInterface")
			camera = editor.get_editor_viewport_3d(0).get_camera_3d()
		if camera:
			var pos := to_local(camera.global_position)
			if _last_position.distance_squared_to(pos) > 25:
				update_position(pos)
	step()

static func bounds(tile: Dictionary) -> AABB:
	var e: Dictionary = tile.extent
	return AABB(Vector3(e.x, e.y, e.z), Vector3(e.width, e.height, e.depth))

static func _distance(box: AABB, pos: Vector3) -> float:
	return pos.distance_squared_to(pos.clamp(box.position, box.end))

func update_position(local_position: Vector3) -> void:
	_last_position = local_position
	_wanted.clear()
	_failed.clear()
	var sorted: Array = catalog.tiles.duplicate()
	sorted.sort_custom(func(a, b): return _distance(bounds(a), local_position) < _distance(bounds(b), local_position))
	var total := 0
	for tile in sorted:
		if _wanted.size() >= max_tiles:
			break
		if total + tile.nodes <= max_nodes:
			_wanted[tile.address] = tile
			total += int(tile.nodes)

func _release(key: String) -> void:
	var instance: Node = _loaded[key]
	_retiring[key] = [weakref(instance), int(instance.get_meta("plateau_cost"))]
	_loaded.erase(key)
	instance.queue_free()

func _collect() -> void:
	for key in _retiring.keys():
		if not _retiring[key][0].get_ref():
			_reserved_nodes -= int(_retiring[key][1])
			_retiring.erase(key)

func clear_tiles() -> void:
	_last_position = Vector3.INF
	_wanted.clear()
	for key in _loaded.keys():
		_release(key)

func usage() -> Dictionary:
	_collect()
	return {"tiles": _loaded.size() + _retiring.size(), "nodes": _reserved_nodes,
		"retiring": _retiring.size(), "failed": _failed.size()}

## Perform at most one synchronous instantiation per frame. Retiring nodes keep their reservation.
func step() -> void:
	_collect()
	for key in _loaded.keys():
		if not _wanted.has(key):
			_release(key)
	for key in _wanted:
		if _loaded.has(key) or _failed.has(key) or _retiring.has(key):
			continue
		var tile: Dictionary = _wanted[key]
		if _reserved_nodes + tile.nodes > max_nodes or _loaded.size() + _retiring.size() >= max_tiles:
			return
		_reserved_nodes += int(tile.nodes)
		var instance := instantiate_tile(tile)
		if not instance:
			_reserved_nodes -= int(tile.nodes)
			_failed[key] = true
			return
		instance.set_meta("plateau_cost", tile.nodes)
		_loaded[key] = instance
		add_child(instance)
		return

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
