extends Node3D

# The two straight sections lie on the same broad PLATEAU sidewalk.
const WEST := -71.0
const EAST := 229.0
const LENGTH := EAST - WEST
const RADIUS := 2.15
const HALF := LENGTH + PI * RADIUS
const HEIGHT := 0.12
const CENTER := -14.1
const START := 241.0
@onready var actor := $Sophia
@onready var camera: Camera3D = $Camera3D
var distance := START
var orbit := 0.0
var opening := 0.0
var camera_mode := 0
var pitch := 0.13
var zoom := 4.45
var following := Vector3.ZERO
var heading := 0.0
var walking := true
var dragging := false
var idle := 0.0
var boom := 1.0
var prior_msaa: Viewport.MSAA

func _ready() -> void:
	prior_msaa = get_viewport().msaa_3d
	if prior_msaa == Viewport.MSAA_DISABLED:
		get_viewport().msaa_3d = Viewport.MSAA_4X
	orbit = 2.83
	reset_view()

func _exit_tree() -> void:
	get_viewport().msaa_3d = prior_msaa

func route(metres: float) -> Vector3:
	var d := fposmod(metres, HALF * 2.0)
	var side := 1.0 if d < HALF else -1.0
	d = fposmod(d, HALF)
	var pivot := EAST if side > 0 else WEST
	var angle := maxf(0, d - LENGTH) / RADIUS
	var x := pivot + side * (minf(0, d - LENGTH) + RADIUS * sin(angle))
	return Vector3(x, HEIGHT, CENTER - side * RADIUS * cos(angle))

func reset_view() -> void:
	following = route(distance)
	boom = 1.0
	var forward := route(distance + 0.1) - following
	heading = atan2(forward.x, forward.z)
	_update_view(1.0)

func _process(delta: float) -> void:
	if walking:
		distance += delta * 0.96
	idle += delta
	if opening < 7.0:
		if walking:
			opening += delta
		orbit = 2.83 * (1.0 - smoothstep(0.8, 7.0, opening))
	elif not dragging and idle > 2.5:
		var target: float = [0.0, 1.32, 2.58][camera_mode]
		orbit = lerp_angle(orbit, target, 1.0 - exp(-2.0 * delta))
	_update_view(delta)

func _update_view(dt: float) -> void:
	var pos := route(distance)
	var forward := (route(distance + 0.12) - route(distance - 0.12)).normalized()
	actor.position = pos + Vector3.UP * actor.sole_offset
	actor.rotation.y = atan2(forward.x, forward.z)
	actor.stride(distance, walking, dt)
	$ContactShadow.position = pos + Vector3.UP * 0.004
	var ahead := (route(distance + 1.25) - pos).normalized()
	heading = lerp_angle(heading, atan2(ahead.x, ahead.z), 1.0 - exp(-3.5 * dt))
	following = following.lerp(pos, 1.0 - exp(-7.0 * dt))
	var direction := Vector3(sin(heading + orbit), 0, cos(heading + orbit))
	var shoulder := direction.cross(Vector3.UP) * 0.34
	var focus := following + shoulder + Vector3.UP * 1.03
	var offset := (Vector3.UP * sin(pitch) - direction * cos(pitch)) * zoom
	var limit: float = $Avenue.clearance(focus, focus + offset)
	boom = minf(limit, lerpf(boom, limit, 1.0 - exp(-5.0 * dt)))
	camera.position = focus + offset * boom
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(24.5)) / maxf(0.59, boom)))
	camera.look_at(focus + direction * 0.65, Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom + (-0.35 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.35), 2.6, 6.5)
	if event is InputEventMouseMotion and dragging:
		opening = 7.0
		orbit = wrapf(orbit - event.relative.x * 0.006, -PI, PI)
		pitch = clampf(pitch + event.relative.y * 0.004, -0.06, 0.76)
		idle = 0.0
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				walking = not walking
			KEY_C:
				opening = 7.0
				idle = 3.0
				camera_mode = (camera_mode + 1) % 3
			KEY_R:
				opening = 0.0
				camera_mode = 0
				distance = START
				orbit = 2.83
				pitch = 0.13
				zoom = 4.45
				walking = true
				reset_view()
