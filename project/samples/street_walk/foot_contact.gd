## Cache shoe vertices by their strongest bone influence, in bone-local space.
extends RefCounted

static func cache(body: MeshInstance3D, skeleton: Skeleton3D, joints: Array) -> Dictionary:
	var arrays := body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var influences := 8 if body.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
	var feet := {}
	for bind_index in body.skin.get_bind_count():
		var joint := body.skin.get_bind_name(bind_index)
		if joint not in joints:
			continue
		var boot := PackedVector3Array()
		for i in points.size():
			if bones[i * influences] == bind_index:
				boot.append(points[i])
		feet[skeleton.find_bone(joint)] = body.skin.get_bind_pose(bind_index) * boot
	return feet

static func lowest(skeleton: Skeleton3D, bone: int, points: PackedVector3Array) -> float:
	var bottom := INF
	for point in skeleton.get_bone_global_pose(bone) * points:
		bottom = minf(bottom, point.y)
	return bottom
