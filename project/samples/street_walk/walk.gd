extends Node3D

const Loop = preload("res://samples/street_walk/block_loop.gd")
const START := Loop.START
const WALK_SPEED := 0.96
const DASH_SPEED := 2.88
const WALK_CYCLE := 0.82
const DASH_CYCLE := 1.72
const VIEWS := [2.83, 1.32, 0.0]
const DEFAULT_ZOOM := 3.95
const DEFAULT_PITCH := 0.10
const Landmarks = preload("res://samples/street_walk/landmarks.gd")
const Localizer = preload("res://addons/plateau/localization/plateau_localization.gd")

enum Character { GOBOT, SOPHIA }

@export var character: Character = Character.GOBOT:
	set(value):
		character = value
		if is_node_ready():
			_select_character()
			_update_actor(route(distance), 1.0)

var labels := Localizer.new()
var actor: Node3D
@onready var camera: Camera3D = $Camera3D
@onready var landmarks := Landmarks.new($Shinjuku.mesh)
@onready var district: TriangleMesh = $Shinjuku.mesh.generate_triangle_mesh()
var distance := START
var orbit: float = VIEWS[0]
var camera_mode := 0
var pitch := DEFAULT_PITCH
var zoom := DEFAULT_ZOOM
var following := Vector3.ZERO
var heading := 0.0
var moving := true
var dashing := false
var phase := 0.0
var dragging := false
var idle := 0.0
var boom := 1.0
var prior_msaa: Viewport.MSAA

func _ready() -> void:
	for key in ["city_objects", "plateau_features"]:
		$Shinjuku.set_meta(key, $Shinjuku.mesh.get_meta(key))
	prior_msaa = get_viewport().msaa_3d
	if prior_msaa == Viewport.MSAA_DISABLED:
		get_viewport().msaa_3d = Viewport.MSAA_4X
	labels.add_translation(preload("places.ja.translation"))
	labels.add_translation(preload("places.en.translation"))
	labels.add_translation(preload("controls.ja.translation"))
	labels.add_translation(preload("controls.en.translation"))
	$HUD/Controls.language_requested.connect(_toggle_language)
	$HUD/LandmarkPanel.labels = labels
	set_language(TranslationServer.get_locale())
	_select_character()
	reset_view()

func set_language(language: String) -> void:
	labels.locale = "en" if TranslationServer.standardize_locale(language).get_slice("_", 0) == "en" else "ja"
	# Keep the visible building and the fade progress during a language change.
	$HUD/LandmarkPanel.refresh($Shinjuku, $Highlight.selected_id)
	$HUD/Controls.set_labels(labels, dashing, moving)

func _toggle_language() -> void:
	set_language("ja" if labels.locale == "en" else "en")

func _select_character() -> void:
	$Gobot.visible = character == Character.GOBOT
	$Sophia.visible = character == Character.SOPHIA
	actor = $Gobot if character == Character.GOBOT else $Sophia

func _exit_tree() -> void:
	get_viewport().msaa_3d = prior_msaa

func route(metres: float) -> Vector3:
	return Loop.position_at(metres)

func reset_view() -> void:
	following = route(distance)
	boom = 1.0
	var forward := route(distance + 0.1) - following
	heading = atan2(forward.x, forward.z)
	_update_view(1.0)
	landmarks.update(following, camera, $Shinjuku.global_transform, 0, true)
	$HUD/LandmarkPanel.present($Shinjuku, $Highlight, landmarks.current, 0, true)

func _process(delta: float) -> void:
	if moving:
		var travel := delta * (DASH_SPEED if dashing else WALK_SPEED)
		distance += travel
		# Keep foot phase continuous when the stride length changes.
		phase = fposmod(phase + travel / (DASH_CYCLE if dashing else WALK_CYCLE), 1.0)
	idle += delta
	if not dragging and idle > 2.5:
		var target: float = VIEWS[camera_mode]
		orbit = lerp_angle(orbit, target, 1.0 - exp(-2.0 * delta))
	_update_view(delta)
	landmarks.update(route(distance), camera, $Shinjuku.global_transform, delta)
	$HUD/LandmarkPanel.present($Shinjuku, $Highlight, landmarks.current, delta)

func _update_actor(pos: Vector3, dt: float) -> void:
	var forward := (route(distance + 0.12) - route(distance - 0.12)).normalized()
	actor.position = pos + Vector3.UP * actor.sole_offset
	actor.rotation.y = atan2(forward.x, forward.z)
	actor.stride(phase, moving, dashing, dt)

func _update_view(dt: float) -> void:
	var pos := route(distance)
	_update_actor(pos, dt)
	$ContactShadow.position = pos + Vector3.UP * 0.004
	var ahead := (route(distance + 1.25) - pos).normalized()
	heading = lerp_angle(heading, atan2(ahead.x, ahead.z), 1.0 - exp(-3.5 * dt))
	following = following.lerp(pos, 1.0 - exp(-7.0 * dt))
	var direction := Vector3(sin(heading + orbit), 0, cos(heading + orbit))
	var shoulder := direction.cross(Vector3.UP) * 0.34
	var focus := following + shoulder + Vector3.UP * 1.03
	var offset := (Vector3.UP * sin(pitch) - direction * cos(pitch)) * zoom
	var limit: float = $Avenue.clearance(focus, focus + offset)
	# Side views on the narrower sidewalks can swing behind facades.
	var hit := district.intersect_segment(focus, focus + offset)
	if not hit.is_empty():
		limit = minf(limit, maxf(0.1, focus.distance_to(hit.position) - 0.25) / zoom)
	boom = minf(limit, lerpf(boom, limit, 1.0 - exp(-5.0 * dt)))
	camera.position = focus + offset * boom
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(24.5)) / maxf(0.4, boom)))
	camera.look_at(focus + direction * 0.65, Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom + (-0.35 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.35), 2.6, 6.5)
	if event is InputEventMouseMotion and dragging:
		orbit = wrapf(orbit - event.relative.x * 0.006, -PI, PI)
		pitch = clampf(pitch + event.relative.y * 0.004, -0.06, 0.76)
		idle = 0.0
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_L:
				_toggle_language()
				get_viewport().set_input_as_handled()
				return
			KEY_TAB:
				$HUD.visible = not $HUD.visible
				$Highlight.visible = $HUD.visible
				get_viewport().set_input_as_handled()
				return
			KEY_S:
				character = Character.SOPHIA if character == Character.GOBOT else Character.GOBOT
				get_viewport().set_input_as_handled()
			KEY_SPACE:
				dashing = not dashing
				get_viewport().set_input_as_handled()
			KEY_P:
				moving = not moving
			KEY_C:
				idle = 3.0
				camera_mode = (camera_mode + 1) % VIEWS.size()
			KEY_R:
				camera_mode = 0
				distance = START
				orbit = VIEWS[0]
				pitch = DEFAULT_PITCH
				zoom = DEFAULT_ZOOM
				moving = true
				dashing = false
				phase = 0.0
				reset_view()
			_:
				return
		$HUD/Controls.set_actions(dashing, moving)
