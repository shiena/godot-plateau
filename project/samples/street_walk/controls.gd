## Keep each key and its action together on narrow screens.
extends PanelContainer

signal language_requested

const Localizer = preload("res://addons/plateau/localization/plateau_localization.gd")

const FONT = preload("walk_font.tres")
const GAP := 20
const PADDING := 18

var _groups := BoxContainer.new()
var _keys := HBoxContainer.new()
var _view := HBoxContainer.new()
var _speed: Label
var _pause: Label
var _language := Button.new()
var _labels: Localizer
var _captions := {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("07162ae8")
	panel.set_corner_radius_all(10)
	panel.set_content_margin_all(10)
	panel.content_margin_left = PADDING
	panel.content_margin_right = PADDING
	panel.shadow_color = Color("0011263d")
	panel.shadow_size = 6
	add_theme_stylebox_override("panel", panel)
	_groups.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_groups)
	for row in [_keys, _view]:
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", GAP)
		_groups.add_child(row)
	_speed = _hint(_keys, "Space")
	_pause = _hint(_keys, "P")
	_hint(_keys, "S", "WALK_CHARACTER")
	_hint(_keys, "C", "WALK_VIEW")
	_hint(_keys, "Tab", "WALK_UI")
	_hint(_view, "WALK_DRAG", "WALK_ORBIT")
	_hint(_view, "WALK_WHEEL", "WALK_ZOOM")
	_hint(_view, "R", "WALK_RESET")
	_pair(_view, "L").add_child(_language)
	_language.name = "Language"
	_language.focus_mode = Control.FOCUS_NONE
	_language.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_language.flat = true
	_language.add_theme_font_override("font", FONT)
	_language.add_theme_font_size_override("font_size", 15)
	_language.add_theme_color_override("font_color", Color("8af2ff"))
	_language.pressed.connect(language_requested.emit)
	get_viewport().size_changed.connect(_fit)

func _pair(row: HBoxContainer, key: String) -> HBoxContainer:
	var pair := HBoxContainer.new()
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pair.add_theme_constant_override("separation", 7)
	row.add_child(pair)
	var cap := Label.new()
	_captions[cap] = key
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.custom_minimum_size.x = 27
	cap.add_theme_font_override("font", FONT)
	cap.add_theme_font_size_override("font_size", 14)
	cap.add_theme_color_override("font_color", Color("8af2ff"))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("153449")
	style.set_corner_radius_all(5)
	style.set_border_width_all(1)
	style.border_color = Color("407186")
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	cap.add_theme_stylebox_override("normal", style)
	pair.add_child(cap)
	return pair

func _hint(row: HBoxContainer, key: String, action := "") -> Label:
	var pair := _pair(row, key)
	var label := Label.new()
	if not action.is_empty():
		_captions[label] = action
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 15)
	pair.add_child(label)
	return label

func set_labels(labels: Localizer, dashing: bool, moving: bool) -> void:
	_labels = labels
	for control in _captions:
		var key: String = _captions[control]
		control.text = labels.text(key, key)
	_language.text = labels.text("WALK_LANGUAGE", "English")
	_reserve(_speed, "WALK_RUN", "WALK_WALK")
	_reserve(_pause, "WALK_PAUSE", "WALK_RESUME")
	set_actions(dashing, moving)
	_fit()

# Keep adjacent keys still when the shorter action is shown.
func _reserve(label: Label, first: String, second: String) -> void:
	label.text = _labels.text(first, first)
	var width := label.get_minimum_size().x
	label.text = _labels.text(second, second)
	label.custom_minimum_size.x = maxf(width, label.get_minimum_size().x)

func set_actions(dashing: bool, moving: bool) -> void:
	_speed.text = _labels.text("WALK_WALK", "歩く") if dashing else _labels.text("WALK_RUN", "ダッシュ")
	_pause.text = _labels.text("WALK_PAUSE", "一時停止") if moving else _labels.text("WALK_RESUME", "再開")

func _fit() -> void:
	var area := get_viewport_rect().size
	var full_width := _keys.get_combined_minimum_size().x + _view.get_combined_minimum_size().x + GAP + 2 * PADDING
	_groups.vertical = area.x < full_width * 0.9 + 24
	_groups.add_theme_constant_override("separation", 6 if _groups.vertical else GAP)
	reset_size()
	var margin := 8.0 if _groups.vertical else 18.0
	var factor := minf(1.0, minf(maxf(area.x - 24, 1.0) / size.x, area.y * 0.17 / (size.y + margin)))
	scale = Vector2.ONE * factor
	position = Vector2((area.x - size.x * factor) * 0.5, area.y - (size.y + margin) * factor).round()
