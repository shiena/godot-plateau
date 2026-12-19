## Rank nearby footprints and keep the current label through short camera swings.
extends RefCounted

const INTERVAL := 0.2
const HOLD := 1.0
const VIEW_BONUS := 22.0
const HYSTERESIS := 10.0
const RANGE_LIMIT := 85.0

var current := ""
var _candidate := ""
var _elapsed := 0.0
var _held := 0.0
var _footprints: Dictionary

func _init(mesh: ArrayMesh) -> void:
	_footprints = mesh.get_meta("landmarks", {})

func update(position: Vector3, camera: Camera3D, map: Transform3D, dt: float, reset := false) -> void:
	_elapsed += dt
	if not reset and _elapsed < INTERVAL:
		return
	var next := _best(Vector2(position.x, position.z), camera, map, reset)
	if next != _candidate:
		_candidate = next
		_held = 0.0
	else:
		_held += _elapsed
	_elapsed = 0.0
	if reset or _held >= HOLD:
		current = next

func _best(point: Vector2, camera: Camera3D, map: Transform3D, reset: bool) -> String:
	var best := ""
	var score := INF
	for id in _footprints:
		var ring: PackedVector2Array = _footprints[id]
		var nearest := INF
		for i in range(1, ring.size()):
			var edge := Geometry2D.get_closest_point_to_segment(point, ring[i-1], ring[i])
			nearest = minf(nearest, point.distance_to(edge))
		if nearest > RANGE_LIMIT:
			continue
		# A low point on the facade is more useful than the roof of a tower.
		for corner in ring:
			if camera.is_position_in_frustum(map * Vector3(corner.x, 4, corner.y)):
				nearest -= VIEW_BONUS
				break
		if id == current and not reset:
			nearest -= HYSTERESIS
		if nearest < score:
			score = nearest
			best = id
	return best
