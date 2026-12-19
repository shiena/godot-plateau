@tool
extends Node3D

## This script is embedded in the entry scene. Keep it independent of the SDK.
const LARGE_TILE_NODES := 128

class RetiringTile:
	var node: WeakRef
	var cost: int
	var metadata := []

	func _init(instance: Node3D) -> void:
		node = weakref(instance)
		cost = instance.get_meta("plateau_cost")


## Only the scene thread changes residency. A tile keeps its reservation
## from admission until its node is actually gone, including queue_free().
class TileState:
	var resident := {}
	var retiring := {}
	var failed := {}
	var failed_groups := {}
	var reserved_nodes := 0

	func available(key: String) -> bool:
		return not (resident.has(key) or retiring.has(key) or failed.has(key))

	func fits(cost: int, max_nodes: int, max_tiles: int) -> bool:
		return reserved_nodes + cost <= max_nodes and resident.size() + retiring.size() < max_tiles

	func admit(key: String, node: Node3D, cost: int) -> void:
		assert(available(key))
		node.set_meta("plateau_cost", cost)
		resident[key] = node
		reserved_nodes += cost

	func retire(key: String) -> void:
		retiring[key] = RetiringTile.new(resident[key])
		resident.erase(key)

	func collect(discard: Array) -> void:
		for key in retiring.keys():
			var entry: RetiringTile = retiring[key]
			if not entry.node.get_ref():
				reserved_nodes -= entry.cost
				if not entry.metadata.is_empty():
					discard.append(entry.metadata)
				retiring.erase(key)

	func fail(tile: Dictionary, levels: bool) -> void:
		failed[tile.address] = true
		if levels and int(tile.zoom_level) != 9:
			failed_groups[tile.group_name] = true

	func retry() -> void:
		failed.clear()
		failed_groups.clear()

	func matches(wanted: Dictionary) -> bool:
		if not wanted.has_all(resident.keys()):
			return false
		# A failed overview stays in the plan until an explicit retry.
		if resident.size() != wanted.size():
			for key in wanted:
				if not resident.has(key) and not failed.has(key):
					return false
		return true

	func usage() -> Dictionary:
		var nodes := reserved_nodes
		var remaining := retiring.size()
		for entry in retiring.values():
			if not entry.node.get_ref():
				nodes -= entry.cost
				remaining -= 1
		return {"tiles": resident.size() + remaining, "nodes": nodes,
			"retiring": remaining, "failed": failed.size()}


## Planning never touches the scene tree or dispatches work.
class TilePlanner:
	var wanted := {}
	var layers := {}
	var max_tiles: int
	var max_nodes: int

	static func bounds(tile: Dictionary) -> AABB:
		var e: Dictionary = tile.extent
		return AABB(Vector3(e.x, e.y, e.z), Vector3(e.width, e.height, e.depth))

	static func _distance(box: AABB, pos: Vector3) -> float:
		return pos.distance_squared_to(pos.clamp(box.position, box.end))

	func build(catalog: Dictionary, local_position: Vector3, state: TileState,
			tile_limit: int, node_limit: int, distances: Vector2, preferred: PackedStringArray) -> void:
		max_tiles = tile_limit
		max_nodes = node_limit
		layers.clear()
		var tiles: Array = catalog.tiles
		wanted.clear()
		if catalog.get("levels", false):
			_plan_levels(tiles, local_position, state, distances, preferred)
			return
		var sorted: Array = tiles.duplicate()
		sorted.sort_custom(func(a, b): return _distance(bounds(a), local_position) < _distance(bounds(b), local_position))
		var total := 0
		for tile in sorted:
			if state.failed.has(tile.address):
				continue
			if wanted.size() >= max_tiles:
				break
			if total + tile.nodes <= max_nodes:
				wanted[tile.address] = tile
				total += int(tile.nodes)

	func _plan_levels(tiles: Array, pos: Vector3, state: TileState,
			distances: Vector2, preferred: PackedStringArray) -> void:
		var groups := {}
		var cost := 0
		for tile in tiles:
			var group: String = tile.group_name
			if not groups.has(group):
				groups[group] = {9: [], 10: [], 11: [], "distance": INF, "id": group}
				layers[group] = {"base": [], "detail": []}
			var data: Dictionary = groups[group]
			data[int(tile.zoom_level)].append(tile)
			data.distance = minf(data.distance, _distance(bounds(tile), pos))
			if int(tile.zoom_level) == 9:
				layers[group].base.append(tile.address)
				wanted[tile.address] = tile
				cost += int(tile.nodes)
		if wanted.size() > max_tiles or cost > max_nodes:
			push_warning("PLATEAU: overview needs max_tiles >= %d and max_nodes >= %d" % [wanted.size(),cost])
			wanted.clear()
			return
		var sorted := groups.values()
		for group in sorted:
			if preferred.has(group.id):
				group.distance = -1
		sorted.sort_custom(func(a,b): return a.distance < b.distance)
		for group in sorted:
			if state.failed_groups.has(group.id):
				continue
			for zoom in [11,10]:
				var radius := distances.x if zoom == 11 else distances.y
				if group.distance > radius * radius or group[zoom].is_empty():
					continue
				var extra := 0
				for tile in group[zoom]:
					extra += int(tile.nodes)
				if cost + extra > max_nodes or wanted.size() + group[zoom].size() > max_tiles:
					continue
				for tile in group[zoom]:
					wanted[tile.address] = tile
					layers[group.id].detail.append(tile.address)
				cost += extra
				break


@export_storage var catalog: Dictionary
@export_storage var directory: String
@export_range(1, 10000) var max_tiles := 128:
	set(value):
		max_tiles = value
		_dirty = true
@export_range(1, 1000000) var max_nodes := 50000:
	set(value):
		max_nodes = value
		_dirty = true
@export var auto_update := true
@export var preview_in_editor := false
@export var threaded_loading := true
@export_range(1,8) var parallel_reads := 2
@export_range(1,8) var overview_reads := 4
@export_range(1,8) var parallel_disposals := 5:
	set(value):
		parallel_disposals = clampi(value, 1, 8)
@export_range(100,50000) var unload_budget := 512
var _retries := 0
var _pending := {}
var _ready_tiles := {}
var _disposals: Array[int] = []
var _discard := []

@export var near_distance := 500.0:
	set(value):
		near_distance = value
		_dirty = true
@export var middle_distance := 1500.0:
	set(value):
		middle_distance = value
		_dirty = true
@export var high_resolution_groups := PackedStringArray():
	set(value):
		high_resolution_groups = value
		_dirty = true

var _planner := TilePlanner.new()
var _last_position := Vector3.INF
var _state := TileState.new()
var _dirty := false

func _ready() -> void:
	# The headless dummy renderer cannot safely allocate RIDs from worker threads.
	if DisplayServer.get_name() == "headless":
		threaded_loading = false
	set_process(true)

func _exit_tree() -> void:
	finish_reads()

func finish_reads() -> void:
	for task in _pending.values():
		task.worker.wait_to_finish()
	_pending.clear()
	_ready_tiles.clear()
	for task in _disposals:
		WorkerThreadPool.wait_for_task_completion(task)
	_disposals.clear()
	_discard.clear()

func _process(_delta: float) -> void:
	if Engine.is_editor_hint() and not preview_in_editor:
		_service_workers()
		if not _state.resident.is_empty():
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
				_plan(pos)
	step()

func update_position(local_position: Vector3) -> void:
	# Explicit requests allow retrying tiles after they have been repaired.
	_state.retry()
	_plan(local_position)

func _plan(local_position: Vector3) -> void:
	_dirty = false
	_last_position = local_position
	_planner.build(catalog, local_position, _state, max_tiles, max_nodes,
		Vector2(near_distance, middle_distance), high_resolution_groups)

static func bounds(tile: Dictionary) -> AABB:
	return TilePlanner.bounds(tile)

func _display(keys: Array, show_layer: bool) -> void:
	for key in keys:
		if _state.resident.has(key):
			var node: Node3D = _state.resident[key]
			node.visible = show_layer
			node.process_mode = Node.PROCESS_MODE_INHERIT if show_layer else Node.PROCESS_MODE_DISABLED

func _refresh_visibility() -> void:
	for layer in _planner.layers.values():
		var ready: bool = not layer.detail.is_empty()
		for key in layer.detail:
			if not _state.resident.has(key):
				ready = false
				break
		_display(layer.base, not ready)
		_display(layer.detail, ready)

func _release(key: String) -> void:
	_display([key], false)
	_state.retire(key)

# Hold references until Godot has removed the node. The last reference to
# a merged tile can own thousands of nested CityGML attribute dictionaries.
static func _hold_metadata(instance: Node, refs: Array) -> void:
	for mi in instance.find_children("*", "MeshInstance3D", true, false):
		for key in [&"city_objects", &"plateau_features", &"attributes"]:
			if mi.has_meta(key):
				refs.append(mi.get_meta(key))

static func _drop_references(batch: Array) -> void:
	# Never clear the dictionaries themselves. Feature queries can retain them.
	batch.clear()

func _pump_disposal() -> void:
	for i in range(_disposals.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_disposals[i]):
			WorkerThreadPool.wait_for_task_completion(_disposals[i])
			_disposals.remove_at(i)
	if not threaded_loading:
		_discard.clear()
		return
	# Only the task's private wrapper is cleared. Workers never touch
	# live nodes or the shared queue.
	while not _discard.is_empty() and _disposals.size() < parallel_disposals:
		var batch := [_discard.pop_front()]
		var task := WorkerThreadPool.add_task(_drop_references.bind(batch), false, "PLATEAU tile cleanup")
		if task >= 0:
			_disposals.append(task)
		else:
			_drop_references(batch)

func _retire(all := false) -> int:
	# Bound waiting metadata as well as the number of running workers.
	var slots := parallel_disposals - _discard.size()
	if not all and threaded_loading and slots <= 0:
		return 0
	var cost := 0
	for entry in _state.retiring.values():
		var instance: Node = entry.node.get_ref()
		if not instance:
			continue
		if not all and cost and cost + entry.cost > unload_budget:
			break
		if not instance.is_queued_for_deletion():
			if threaded_loading:
				_hold_metadata(instance, entry.metadata)
			instance.queue_free()
		# A second step in the same frame still consumes these reservations.
		cost += int(entry.cost)
		slots -= 1
		if not all and threaded_loading and slots <= 0:
			break
	return cost

func _discard_ready() -> void:
	if threaded_loading:
		_discard.append_array(_ready_tiles.values())
	_ready_tiles.clear()

func clear_tiles() -> void:
	_discard_ready()
	_state.retry()
	_last_position = Vector3.INF
	_planner.wanted.clear()
	for key in _state.resident.keys():
		_release(key)
	_retire(true)

func usage() -> Dictionary:
	return _state.usage()

func is_streaming() -> bool:
	if (not _pending.is_empty() or not _ready_tiles.is_empty() or not _state.retiring.is_empty()
		or not _discard.is_empty() or not _disposals.is_empty() or (_dirty and _last_position.is_finite())
		or not _state.matches(_planner.wanted)):
		return true
	return false

func diagnostics() -> Dictionary:
	var result := usage()
	result["reading"] = _pending.keys()
	result["waiting"] = _ready_tiles.keys()
	result["wanted"] = _planner.wanted.size()
	result["requested"] = _planner.wanted.keys()
	result["resident"] = _state.resident.keys()
	result["errors"] = _state.failed.keys()
	result["retries"] = _retries
	result["discard_batches"] = _discard.size()
	result["disposing"] = not _disposals.is_empty()
	result["disposal_tasks"] = _disposals.size()
	return result

static func _load_scene(path: String) -> PackedScene:
	return ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene

func _poll() -> void:
	for key in _pending.keys():
		var task: Dictionary = _pending[key]
		var worker: Thread = task.worker
		if worker.is_alive():
			continue
		var packed = worker.wait_to_finish()
		_pending.erase(key)
		if _planner.wanted.has(key) and tile_path(_planner.wanted[key]) == task.path:
			_ready_tiles[key] = packed
		elif packed:
			_discard.append(packed)
	for key in _ready_tiles.keys():
		if not _planner.wanted.has(key):
			_discard.append(_ready_tiles[key])
			_ready_tiles.erase(key)

func _request(retiring := 0) -> void:
	# Stop speculative reads while cancelled scenes await disposal.
	if not _discard.is_empty() or _state.resident.size() == _planner.wanted.size():
		return
	var levels: bool = catalog.get("levels", false)
	# Prepare only one node-heavy scene at a time. Other slots can still
	# serve merged tiles, including while a large subtree is being removed.
	var large_busy := retiring >= LARGE_TILE_NODES
	if levels:
		for key in _pending.keys() + _ready_tiles.keys():
			if int(_planner.wanted.get(key, {}).get("nodes", 0)) >= LARGE_TILE_NODES:
				large_busy = true
				break
	for key in _planner.wanted:
		if not _state.available(key) or _pending.has(key) or _ready_tiles.has(key):
			continue
		# All base tiles precede details. Count outstanding base reads against
		# the travel limit before dispatching any detail requests.
		var overview := levels and int(_planner.wanted[key].zoom_level) == 9
		var limit := overview_reads if overview else parallel_reads
		if _pending.size() + _ready_tiles.size() >= limit:
			break
		if levels and int(_planner.wanted[key].get("nodes", 0)) >= LARGE_TILE_NODES:
			if large_busy:
				continue
			large_busy = true
		var path := tile_path(_planner.wanted[key])
		var worker := Thread.new()
		if FileAccess.file_exists(path) and worker.start(_load_scene.bind(path)) == OK:
			_pending[key] = {"path":path,"worker":worker}
		else:
			_ready_tiles[key] = null

func _service_workers() -> void:
	_state.collect(_discard)
	_poll()
	_pump_disposal()

## Only instantiate on the main thread. Retiring nodes keep their reservation.
func step() -> void:
	_service_workers()
	if _dirty and _last_position.is_finite():
		_plan(_last_position)
	var leaving := []
	for key in _state.resident:
		if not _planner.wanted.has(key):
			leaving.append(key)
	# Start small merged subtrees first. Their large dictionaries can then
	# be released while the main thread removes the node-heavy detail tiles.
	if threaded_loading and leaving.size() > 1:
		leaving.sort_custom(func(a, b):
			return _state.resident[a].get_meta("plateau_cost") < _state.resident[b].get_meta("plateau_cost"))
	for key in leaving:
		_release(key)
	var retiring := _retire()
	_refresh_visibility()
	if threaded_loading:
		_request(retiring)
	else:
		_ready_tiles.clear()
	# A packed tile is indivisible. Avoid stacking large subtree deletion
	# and instantiation in one frame, even when a reader finishes early.
	if retiring >= LARGE_TILE_NODES:
		return
	for key in _planner.wanted:
		if _pending.has(key) or (threaded_loading and not _ready_tiles.has(key)):
			continue
		if not _state.available(key):
			continue
		var tile: Dictionary = _planner.wanted[key]
		if not _state.fits(tile.nodes, max_nodes, max_tiles):
			return
		var instance: Node3D
		if threaded_loading:
			instance = _instantiate(_ready_tiles[key])
			_ready_tiles.erase(key)
			# A threaded read can fail transiently when revisiting a recently unloaded scene.
			if not instance and FileAccess.file_exists(tile_path(tile)):
				_retries += 1
				instance = instantiate_tile(tile)
		else:
			instance = instantiate_tile(tile)
		if not instance:
			_state.fail(tile, catalog.get("levels", false))
			# Discard the incomplete layer as a unit on the next frame.
			_dirty = true
			return
		_state.admit(key, instance, tile.nodes)
		add_child(instance)
		_refresh_visibility()
		return

func tile_path(tile: Dictionary) -> String:
	return scene_file_path.get_base_dir().path_join(directory).path_join(tile.address + ".scn")

func instantiate_tile(tile: Dictionary) -> Node3D:
	var path := tile_path(tile)
	if not ResourceLoader.exists(path):
		return null
	var packed := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	return _instantiate(packed)

func _instantiate(packed: PackedScene) -> Node3D:
	if not packed:
		return null
	var node := packed.instantiate() as Node3D
	if node:
		node.set_meta("plateau_transient_tile", true)
	return node
