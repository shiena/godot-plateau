extends Node3D

## Drive the rig from travelled metres so planted feet keep their world position.
const HEIGHT := 1.65
const STRIDE := 0.82
@onready var skeleton: Skeleton3D = $rig/Skeleton3D
@onready var body: MeshInstance3D = $rig/Skeleton3D/Sophia
var pose := {}
var bones := {}
var root_index: int
var hips: Vector3
var sole_offset: float
var weight := 1.0

func _ready() -> void:
	var player: AnimationPlayer = $AnimationPlayer
	player.play("Idle")
	player.advance(0.0)
	player.pause()
	for i in skeleton.get_bone_count():
		bones[skeleton.get_bone_name(i).trim_prefix("DEF-")] = i
		pose[i] = skeleton.get_bone_global_pose(i)
	root_index = bones.spine
	hips = skeleton.get_bone_pose_position(root_index)
	var bounds := body.get_aabb()
	scale = Vector3.ONE * HEIGHT / bounds.size.y
	sole_offset = -bounds.position.y * scale.y

# Apply rotations in character space, preserving the imported bone rolls.
func _turn(id: int, rotation: Basis) -> void:
	var parent := skeleton.get_bone_parent(id)
	var basis := rotation * (pose[id] as Transform3D).basis
	if parent >= 0:
		basis = skeleton.get_bone_global_pose(parent).basis.inverse() * basis
	skeleton.set_bone_pose_rotation(id, basis.orthonormalized().get_rotation_quaternion())

func _leg(side: String, phase: float) -> void:
	var thigh: int = bones["thigh" + side]
	var shin: int = bones["shin" + side]
	var foot: int = bones["foot" + side]
	var a: Vector3 = pose[thigh].origin
	var b: Vector3 = pose[shin].origin
	var c: Vector3 = pose[foot].origin
	var hip := skeleton.get_bone_global_pose(thigh).origin
	var upper := a.distance_to(b)
	var lower := b.distance_to(c)
	var swing := clampf(2.0 * phase - 1.0, 0.0, 1.0)
	var step := (0.25 - phase) if phase < 0.5 else (-0.25 + 0.5 * smoothstep(0, 1, swing))
	var lift := sin(swing * PI)
	var target := Vector3(a.x + signf(a.x) * 0.018, c.y + 0.105 * lift, step * STRIDE / scale.y)
	target = c.lerp(target, weight)
	var delta := target - hip
	var length := clampf(delta.length(), 0.001, upper + lower - 0.0001)
	var along := (upper * upper - lower * lower + length * length) / (2.0 * length)
	var axis := delta.normalized()
	var bend := Vector3.BACK.slide(axis).normalized()
	var knee := hip + along * axis + bend * sqrt(maxf(0, upper * upper - along * along))
	_turn(thigh, Basis(Quaternion((b - a).normalized(), (knee - hip).normalized())))
	_turn(shin, Basis(Quaternion((c - b).normalized(), (target - knee).normalized())))
	_turn(foot, Basis(Vector3.RIGHT, 0.29 * lift * (1.0 - swing) * weight))

func stride(metres: float, moving: bool, dt: float) -> void:
	weight = move_toward(weight, 1.0 if moving else 0.0, dt * 5.5)
	var t := fposmod(metres / STRIDE, 1.0)
	var cycle := t * TAU
	var sway := sin(cycle) * weight
	var swing := cos(cycle) * weight
	skeleton.set_bone_pose_position(root_index, hips + Vector3(
		0.026 * sway, (-0.040 - 0.028 * cos(2.0 * cycle)) * weight, 0))
	_turn(root_index, Basis(Vector3.UP, -0.09 * swing))
	_turn(bones["spine.002"], Basis(Vector3.UP, 0.095 * swing))
	_turn(bones["spine.006"], Basis(Vector3.FORWARD, 0.025 * sway))
	_leg(".L", t)
	_leg(".R", fposmod(t + 0.5, 1.0))
	_turn(bones["upper_arm.L"], Basis(Vector3.RIGHT, 0.37 * swing))
	_turn(bones["upper_arm.R"], Basis(Vector3.RIGHT, -0.37 * swing))
