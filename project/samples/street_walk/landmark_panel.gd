extends PanelContainer

const Highlight = preload("res://addons/plateau/highlight/plateau_highlight.gd")
const FADE_SECONDS := 0.26
const ACCENT := Color("73efff")

@onready var address: Label = $Rows/Location/Address
@onready var title: Label = $Rows/Title
@onready var details: Label = $Rows/Details

func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	$Rows/Location/Pin.draw.connect(_pin)

func _fit() -> void:
	var area := get_viewport_rect().size
	var factor := minf(1.0, minf(area.x / 600, area.y / 330))
	pivot_offset = Vector2(size.x, 0)
	scale = Vector2.ONE * factor
	position = Vector2(area.x - size.x - 24 * factor, 24 * factor)

func _pin() -> void:
	var pin: Control = $Rows/Location/Pin
	var center := Vector2(8, pin.size.y * 0.5 - 2)
	pin.draw_arc(center, 5.5, -PI * 1.25, PI * 0.25, 26, ACCENT, 1.8, true)
	pin.draw_polyline(PackedVector2Array([center + Vector2(-4, 3.8),
		center + Vector2(0, 9), center + Vector2(4, 3.8)]), ACCENT, 1.8, true)
	pin.draw_circle(center, 1.8, ACCENT, true, -1, true)

func _label(fields: Dictionary) -> void:
	title.text = fields["gml:name"]
	address.text = fields.get("xAL:LocalityName", "")
	$Rows/Location.visible = not address.text.is_empty()
	var row := PackedStringArray()
	var usage: String = fields.get("bldg:usage", "")
	if not usage.is_empty() and usage != "不明":
		row.append(usage)
	var floors := int(fields.get("bldg:storeysaboveground", 0))
	if floors > 0 and floors < 9999:
		row.append("地上%d階" % floors)
	var height := float(fields.get("bldg:measuredheight", 0))
	if height > 0.0 and height < 9999.0:
		row.append("高さ %s m" % String.num(height, 1))
	details.text = "   ·   ".join(row)
	details.visible = not row.is_empty()

func present(source: MeshInstance3D, highlight: Highlight, id: String, dt: float, snap := false) -> void:
	# Swap geometry and text together while both are invisible.
	if id.is_empty() and highlight.selected_id.is_empty():
		visible = false
	elif id != highlight.selected_id:
		modulate.a = move_toward(modulate.a, 0.0, dt / FADE_SECONDS)
		if snap or is_zero_approx(modulate.a):
			visible = highlight.select_feature(source, id)
			if visible:
				_label(source.get_meta("plateau_features")[id].attributes)
			modulate.a = 1.0 if snap else 0.0
	elif visible:
		modulate.a = move_toward(modulate.a, 1.0, dt / FADE_SECONDS)
	highlight.opacity = modulate.a
