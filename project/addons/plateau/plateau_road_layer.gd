@tool
extends "plateau_road_display.gd"

## Only the editable graph belongs to the scene. Surface nodes are transient.
signal network_changed

var model: PLATEAURnModel
var items := {}
var selected_id := 0
var _highlight := StandardMaterial3D.new()

@export_storage var network_data := PackedByteArray():
	set(value):
		if network_data == value:
			return
		network_data = value
		if is_node_ready():
			_restore()

func _ready() -> void:
	_highlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight.albedo_color = Color(0.05, 0.76, 1.0, 0.55)
	_restore()

func _restore() -> void:
	items.clear()
	model = editable_copy()
	for item in model.get_roads() + model.get_intersections():
		items[item.id] = item
	regenerate(model)
	select_item(selected_id)
	network_changed.emit()

func editable_copy() -> PLATEAURnModel:
	if not network_data.is_empty():
		var data = bytes_to_var(network_data)
		if data is Dictionary:
			return PLATEAURnModel.deserialize(data)
	return PLATEAURnModel.new()

func select_item(id: int) -> void:
	var old := get_surface(selected_id)
	if old:
		old.material_overlay = null
	selected_id = id if items.has(id) else 0
	if selected_id:
		get_surface(selected_id).material_overlay = _highlight
