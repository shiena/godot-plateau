extends Node3D

const HEIGHT := 1.65
const STRIDE := 0.82

@export var open_eyes: Texture2D
@export var closed_eyes: Texture2D

@onready var player: AnimationPlayer = $AnimationPlayer
@onready var skeleton: Skeleton3D = $Armature/Skeleton3D
@onready var body: MeshInstance3D = $Armature/Skeleton3D/Gobot
var eyes := StandardMaterial3D.new()
var blink_time := 0.0
var sole_offset := 0.0
var feet := {}

func _ready() -> void:
	scale = Vector3.ONE * HEIGHT / body.get_aabb().size.y
	eyes.uv1_offset = Vector3(0.1, 0, 0)
	eyes.texture_repeat = false
	eyes.roughness = 0.6
	eyes.albedo_texture = open_eyes
	body.set_surface_override_material(1, eyes)
	body.set_surface_override_material(2, eyes)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_cache_feet()

func _cache_feet() -> void:
	# Gobot's boots are rigid. Store their vertices in bone space once.
	var arrays := body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var influences := 8 if body.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
	for bind_index in body.skin.get_bind_count():
		var joint := body.skin.get_bind_name(bind_index)
		if joint != &"Foot.L" and joint != &"Foot.R":
			continue
		var boot := PackedVector3Array()
		for i in points.size():
			if bones[i * influences] == bind_index:
				boot.append(points[i])
		feet[skeleton.find_bone(joint)] = body.skin.get_bind_pose(bind_index) * boot

func _ground_feet() -> void:
	# Compensate for toe penetration without lifting the entire character.
	for bone in feet:
		var pose := skeleton.get_bone_global_pose(bone)
		var lowest := INF
		var boot: PackedVector3Array = feet[bone]
		for point in pose * boot:
			lowest = minf(lowest, point.y)
		if lowest < 0.0:
			var position_in_rig := skeleton.get_bone_pose_position(bone)
			skeleton.set_bone_pose_position(bone, position_in_rig - Vector3.UP * lowest)

func stride(metres: float, moving: bool, dt: float) -> void:
	var clip := "Walk" if moving else "Idle"
	if player.current_animation != clip:
		player.play(clip, 0.14)
	player.advance(dt)
	if moving:
		player.seek(fposmod(metres / STRIDE, 1.0) * player.current_animation_length, true)
	_ground_feet()
	blink_time = fposmod(blink_time + dt, 3.9)
	var texture := closed_eyes if blink_time > 3.75 else open_eyes
	if eyes.albedo_texture != texture:
		eyes.albedo_texture = texture
