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


## Use a short-lived thread for resource loading. Pooled loads retained
## renderer resources across repeated visits in the Godot 4.8 OpenGL test.
class TileRead:
	var path: String
	var _worker := Thread.new()

	func _init(file: String) -> void:
		path = file

	func start() -> bool:
		return _worker.start(_load_scene.bind(path)) == OK

	static func _load_scene(file: String) -> PackedScene:
		return ResourceLoader.load(file, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene

	func running() -> bool:
		return _worker.is_alive()

	func finish() -> PackedScene:
		return _worker.wait_to_finish() as PackedScene


## The scheduler owns the read jobs and cleanup task handles. Its queues stay on the main thread.
class TileScheduler:
	var pending := {}
	var ready := {}
	var disposals: Array[int] = []
	var peak_jobs := 0
	var discard := []

	var _state: TileState
	var _planner: TilePlanner

	func _init(state: TileState, planner: TilePlanner) -> void:
		_state = state
		_planner = planner

	func active_count() -> int:
		return pending.size() + disposals.size()

	func busy() -> bool:
		return not (pending.is_empty() and ready.is_empty() and discard.is_empty() and disposals.is_empty())

	func finish() -> void:
		for task in pending.values():
			task.finish()
		pending.clear()
		ready.clear()
		for task in disposals:
			WorkerThreadPool.wait_for_task_completion(task)
		disposals.clear()
		discard.clear()

	func take(key: String) -> PackedScene:
		var packed: PackedScene = ready[key]
		ready.erase(key)
		return packed

	func discard_ready(threaded_loading: bool) -> void:
		if threaded_loading:
			discard.append_array(ready.values())
		ready.clear()

	func poll(city: Node3D) -> void:
		for key in pending.keys():
			var task: TileRead = pending[key]
			if task.running():
				continue
			var packed := task.finish()
			pending.erase(key)
			if _planner.wanted.has(key) and city.tile_path(_planner.wanted[key]) == task.path:
				ready[key] = packed
			elif packed:
				discard.append(packed)
		for key in ready.keys():
			if not _planner.wanted.has(key):
				discard.append(ready[key])
				ready.erase(key)

	func request(city: Node3D, retiring := 0) -> void:
		# Stop speculative reads while cancelled scenes await disposal.
		if not discard.is_empty() or _state.resident.size() == _planner.wanted.size():
			return
		var levels: bool = city.catalog.get("levels", false)
		# Prepare only one node-heavy scene at a time. Other slots can still
		# serve merged tiles, including while a large subtree is being removed.
		var large_busy := retiring >= LARGE_TILE_NODES
		if levels:
			for key in pending.keys() + ready.keys():
				if int(_planner.wanted.get(key, {}).get("nodes", 0)) >= LARGE_TILE_NODES:
					large_busy = true
					break
		for key in _planner.wanted:
			if not _state.available(key) or pending.has(key) or ready.has(key):
				continue
			# All base tiles precede details. Count outstanding base reads against
			# the travel limit before dispatching any detail requests.
			var overview := levels and int(_planner.wanted[key].zoom_level) == 9
			var limit: int = city.overview_reads if overview else city.parallel_reads
			if active_count() >= city.max_parallel_jobs or pending.size() + ready.size() >= limit:
				break
			if levels and int(_planner.wanted[key].get("nodes", 0)) >= LARGE_TILE_NODES:
				if large_busy:
					continue
				large_busy = true
			var path: String = city.tile_path(_planner.wanted[key])
			var task := TileRead.new(path)
			if FileAccess.file_exists(path) and task.start():
				pending[key] = task
				peak_jobs = maxi(peak_jobs, active_count())
			else:
				ready[key] = null

	static func _drop_references(batch: Array) -> void:
		# Never clear the dictionaries themselves. Feature queries can retain them.
		batch.clear()

	func pump_disposal(threaded_loading: bool, parallel_disposals: int, max_jobs: int) -> void:
		for i in range(disposals.size() - 1, -1, -1):
			if WorkerThreadPool.is_task_completed(disposals[i]):
				WorkerThreadPool.wait_for_task_completion(disposals[i])
				disposals.remove_at(i)
		if not threaded_loading:
			discard.clear()
			return
		# Only the task's private wrapper is cleared. Workers never touch
		# live nodes or the shared queue.
		while not discard.is_empty() and disposals.size() < parallel_disposals and active_count() < max_jobs:
			var batch := [discard.pop_front()]
			var task := WorkerThreadPool.add_task(_drop_references.bind(batch), false, "PLATEAU tile cleanup")
			if task >= 0:
				disposals.append(task)
				peak_jobs = maxi(peak_jobs, active_count())
			else:
				_drop_references(batch)


## Own all scene-tree mutations here. The scheduler never receives a live tile.
class TileLifecycle:
	var _state: TileState
	var _planner: TilePlanner
	var _jobs: TileScheduler
	var retries := 0

	func _init(state: TileState, planner: TilePlanner, jobs: TileScheduler) -> void:
		_state = state
		_planner = planner
		_jobs = jobs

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

	func _retire(city: Node3D, all: bool) -> int:
		# Bound waiting metadata as well as the number of running workers.
		var slots: int = city.parallel_disposals - _jobs.discard.size()
		if not all and city.threaded_loading and slots <= 0:
			return 0
		var cost := 0
		for entry in _state.retiring.values():
			var instance: Node = entry.node.get_ref()
			if not instance:
				continue
			if not all and cost and cost + entry.cost > city.unload_budget:
				break
			if not instance.is_queued_for_deletion():
				if city.threaded_loading:
					_hold_metadata(instance, entry.metadata)
				instance.queue_free()
			# A second step in the same frame still consumes these reservations.
			cost += int(entry.cost)
			slots -= 1
			if not all and city.threaded_loading and slots <= 0:
				break
		return cost

	func release_unwanted(city: Node3D, all := false) -> int:
		var leaving := []
		for key in _state.resident:
			if not _planner.wanted.has(key):
				leaving.append(key)
		# Start small merged subtrees first. Their large dictionaries can then
		# be released while the main thread removes the node-heavy detail tiles.
		if city.threaded_loading and leaving.size() > 1:
			leaving.sort_custom(func(a, b):
				return _state.resident[a].get_meta("plateau_cost") < _state.resident[b].get_meta("plateau_cost"))
		for key in leaving:
			_release(key)
		var retiring := _retire(city, all)
		_refresh_visibility()
		return retiring

	func integrate_next(city: Node3D) -> void:
		for key in _planner.wanted:
			if _jobs.pending.has(key) or (city.threaded_loading and not _jobs.ready.has(key)):
				continue
			if not _state.available(key):
				continue
			var tile: Dictionary = _planner.wanted[key]
			if not _state.fits(tile.nodes, city.max_nodes, city.max_tiles):
				return
			var instance: Node3D
			if city.threaded_loading:
				instance = instantiate_scene(_jobs.take(key))
				# A threaded read can fail transiently when revisiting a recently unloaded scene.
				if not instance and FileAccess.file_exists(city.tile_path(tile)):
					retries += 1
					instance = city.instantiate_tile(tile)
			else:
				instance = city.instantiate_tile(tile)
			if not instance:
				_state.fail(tile, city.catalog.get("levels", false))
				# Discard the incomplete layer as a unit on the next frame.
				city._dirty = true
				return
			_state.admit(key, instance, tile.nodes)
			city.add_child(instance)
			_refresh_visibility()
			return

	static func instantiate_scene(packed: PackedScene) -> Node3D:
		if not packed:
			return null
		var node := packed.instantiate() as Node3D
		if node:
			node.set_meta("plateau_transient_tile", true)
		return node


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
## Shared admission limit. Existing jobs finish when this is lowered.
@export_range(1, 16) var max_parallel_jobs := 7:
	set(value):
		max_parallel_jobs = clampi(value, 1, 16)
@export_range(100,50000) var unload_budget := 512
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
var _jobs := TileScheduler.new(_state, _planner)
var _scene := TileLifecycle.new(_state, _planner, _jobs)
var _dirty := false

func _ready() -> void:
	# The headless dummy renderer cannot safely allocate RIDs from worker threads.
	if DisplayServer.get_name() == "headless":
		threaded_loading = false
	set_process(true)

func _exit_tree() -> void:
	finish_reads()

func finish_reads() -> void:
	_jobs.finish()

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

func clear_tiles() -> void:
	_jobs.discard_ready(threaded_loading)
	_state.retry()
	_last_position = Vector3.INF
	_planner.wanted.clear()
	_planner.layers.clear()
	_scene.release_unwanted(self, true)

func usage() -> Dictionary:
	return _state.usage()

func is_streaming() -> bool:
	return (_jobs.busy() or not _state.retiring.is_empty()
		or (_dirty and _last_position.is_finite()) or not _state.matches(_planner.wanted))

func diagnostics() -> Dictionary:
	var result := usage()
	result["reading"] = _jobs.pending.keys()
	result["waiting"] = _jobs.ready.keys()
	result["wanted"] = _planner.wanted.size()
	result["requested"] = _planner.wanted.keys()
	result["resident"] = _state.resident.keys()
	result["errors"] = _state.failed.keys()
	result["retries"] = _scene.retries
	result["discard_batches"] = _jobs.discard.size()
	result["disposing"] = not _jobs.disposals.is_empty()
	result["disposal_tasks"] = _jobs.disposals.size()
	result["active_jobs"] = _jobs.active_count()
	result["peak_jobs"] = _jobs.peak_jobs
	return result

func _service_workers() -> void:
	_state.collect(_jobs.discard)
	_jobs.poll(self)
	_jobs.pump_disposal(threaded_loading, parallel_disposals, max_parallel_jobs)

## Only instantiate on the main thread. Retiring nodes keep their reservation.
func step() -> void:
	_service_workers()
	if _dirty and _last_position.is_finite():
		_plan(_last_position)
	var retiring := _scene.release_unwanted(self)
	if threaded_loading:
		_jobs.request(self, retiring)
	else:
		_jobs.ready.clear()
	# A packed tile is indivisible. Avoid stacking large subtree deletion
	# and instantiation in one frame, even when a reader finishes early.
	if retiring < LARGE_TILE_NODES:
		var waiting := _jobs.ready.size()
		_scene.integrate_next(self)
		# Refill the released read slot before rendering this frame.
		if threaded_loading and not _dirty and _jobs.ready.size() < waiting:
			_jobs.request(self, retiring)

func tile_path(tile: Dictionary) -> String:
	return scene_file_path.get_base_dir().path_join(directory).path_join(tile.address + ".scn")

func instantiate_tile(tile: Dictionary) -> Node3D:
	var path := tile_path(tile)
	if not ResourceLoader.exists(path):
		return null
	var packed := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	return TileLifecycle.instantiate_scene(packed)
