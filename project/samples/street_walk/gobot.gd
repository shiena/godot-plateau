extends Node3D

const HEIGHT := 1.65
const Contact = preload("foot_contact.gd")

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
	feet = Contact.cache(body, skeleton, [&"Foot.L", &"Foot.R"])
	player.get_animation("Run").loop_mode = Animation.LOOP_LINEAR

func _ground_feet() -> void:
	# Compensate for toe penetration without lifting the entire character.
	for bone in feet:
		var lowest := Contact.lowest(skeleton, bone, feet[bone])
		if lowest < 0.0:
			var position_in_rig := skeleton.get_bone_pose_position(bone)
			skeleton.set_bone_pose_position(bone, position_in_rig - Vector3.UP * lowest)

func stride(phase: float, moving: bool, dashing: bool, dt: float) -> void:
	var clip := ("Run" if dashing else "Walk") if moving else "Idle"
	if player.current_animation != clip:
		player.play(clip, 0.14)
	player.advance(dt)
	if moving:
		player.seek(phase * player.current_animation_length, true)
	_ground_feet()
	blink_time = fposmod(blink_time + dt, 3.9)
	var texture := closed_eyes if blink_time > 3.75 else open_eyes
	if eyes.albedo_texture != texture:
		eyes.albedo_texture = texture
