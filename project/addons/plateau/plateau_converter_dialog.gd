@tool
extends RefCounted

## PLATEAU Export Dialog
## Creates a dialog for configuring and executing mesh export to glTF/GLB/OBJ.

# Settings file path
const SETTINGS_PATH := "user://plateau_exporter_settings.cfg"

# Japan coordinate zone names (JGD2011 / Japan Plane Rectangular CS)
const ZONE_NAMES := {
	1: "Zone 1 (長崎)",
	2: "Zone 2 (福岡, 佐賀)",
	3: "Zone 3 (山口, 島根)",
	4: "Zone 4 (鹿児島, 宮崎)",
	5: "Zone 5 (熊本, 大分)",
	6: "Zone 6 (大阪, 京都, 兵庫, 奈良)",
	7: "Zone 7 (愛知, 岐阜, 三重)",
	8: "Zone 8 (石川, 富山, 福井)",
	9: "Zone 9 (東京, 神奈川, 埼玉, 千葉)",
	10: "Zone 10 (新潟, 長野, 山梨)",
	11: "Zone 11 (北海道 中央)",
	12: "Zone 12 (北海道 北部)",
	13: "Zone 13 (北海道 東部)",
	14: "Zone 14 (青森, 秋田)",
	15: "Zone 15 (岩手, 宮城)",
	16: "Zone 16 (山形, 福島)",
	17: "Zone 17 (栃木, 群馬)",
	18: "Zone 18 (茨城)",
	19: "Zone 19 (沖縄)",
}

# Zone origin coordinates (latitude, longitude) for auto-detection
const ZONE_ORIGINS := {
	1: [33.0, 129.5],
	2: [33.0, 131.0],
	3: [36.0, 132.167],
	4: [33.0, 131.0],
	5: [33.0, 131.0],
	6: [36.0, 136.0],
	7: [36.0, 137.167],
	8: [36.0, 138.5],
	9: [36.0, 139.833],
	10: [40.0, 140.833],
	11: [44.0, 140.25],
	12: [44.0, 142.25],
	13: [44.0, 144.25],
	14: [40.0, 140.0],
	15: [38.0, 140.833],
	16: [36.0, 140.0],
	17: [36.0, 139.833],
	18: [36.0, 140.5],
	19: [26.0, 127.5],
}

# Mesh granularity options
const GRANULARITY_OPTIONS := {
	PLATEAUGranularityConverter.CONVERT_GRANULARITY_ATOMIC: "Per Atomic Feature",
	PLATEAUGranularityConverter.CONVERT_GRANULARITY_PRIMARY: "Per Primary Feature",
	PLATEAUGranularityConverter.CONVERT_GRANULARITY_AREA: "Per City Model Area",
}

# Coordinate system options (matches PLATEAUMeshExtractOptions)
const COORDINATE_SYSTEM_OPTIONS := {
	3: "EUN (Godot標準)",  # 東(X)上(Y)北(Z) - Godot default
	0: "ENU (PLATEAU標準)", # 東(X)北(Y)上(Z) - PLATEAU standard
	1: "WUN (glTF標準)",   # 西(X)上(Y)北(Z) - glTF standard
}

# Transform type options
const TRANSFORM_TYPE_OPTIONS := {
	0: "Local (相対座標)",
	1: "PlaneCartesian (平面直角座標)",
}

# Export format options
const FORMAT_OPTIONS := {
	0: "glTF (.gltf)",
	1: "GLB (.glb)",
	2: "OBJ (.obj)",
	3: "FBX (.fbx)",
}

# Texture packing resolution options
const TEXTURE_RESOLUTION_OPTIONS := [512, 1024, 2048, 4096, 8192]

# Package flags (bit positions match libplateau's PredefinedCityModelPackage)
const PACKAGE_BUILDING := 1 << 0
const PACKAGE_ROAD := 1 << 1
const PACKAGE_URBAN_PLANNING := 1 << 2
const PACKAGE_LAND_USE := 1 << 3
const PACKAGE_CITY_FURNITURE := 1 << 4
const PACKAGE_VEGETATION := 1 << 5
const PACKAGE_RELIEF := 1 << 6
const PACKAGE_DISASTER_RISK := 1 << 7
const PACKAGE_RAILWAY := 1 << 8
const PACKAGE_WATERWAY := 1 << 9
const PACKAGE_WATER_BODY := 1 << 10
const PACKAGE_BRIDGE := 1 << 11
const PACKAGE_TRACK := 1 << 12
const PACKAGE_SQUARE := 1 << 13
const PACKAGE_TUNNEL := 1 << 14
const PACKAGE_UNDERGROUND_FACILITY := 1 << 15
const PACKAGE_UNDERGROUND_BUILDING := 1 << 16
const PACKAGE_AREA := 1 << 17
const PACKAGE_OTHER_CONSTRUCTION := 1 << 18
const PACKAGE_GENERIC := 1 << 19
const PACKAGE_UNKNOWN := 1 << 31
const PACKAGE_ALL := 0x000FFFFF | (1 << 31)

const PACKAGE_OPTIONS := [
	["Building (建物)", PACKAGE_BUILDING],
	["Road (道路)", PACKAGE_ROAD],
	["Relief (地形)", PACKAGE_RELIEF],
	["Land Use (土地利用)", PACKAGE_LAND_USE],
	["Vegetation (植生)", PACKAGE_VEGETATION],
	["City Furniture (都市設備)", PACKAGE_CITY_FURNITURE],
	["Bridge (橋)", PACKAGE_BRIDGE],
	["Water Body (水域)", PACKAGE_WATER_BODY],
	["Other (その他)", PACKAGE_URBAN_PLANNING | PACKAGE_DISASTER_RISK | PACKAGE_RAILWAY | PACKAGE_WATERWAY | PACKAGE_TUNNEL | PACKAGE_GENERIC | PACKAGE_UNKNOWN],
]

# Prefecture code to Zone ID mapping
const PREFECTURE_TO_ZONE := {
	1: 11, 2: 14, 3: 15, 4: 15, 5: 14, 6: 16, 7: 16, 8: 18, 9: 17, 10: 17,
	11: 9, 12: 9, 13: 9, 14: 9, 15: 10, 16: 8, 17: 8, 18: 8, 19: 10, 20: 10,
	21: 7, 22: 7, 23: 7, 24: 7, 25: 6, 26: 6, 27: 6, 28: 6, 29: 6, 30: 6,
	31: 3, 32: 3, 33: 3, 34: 3, 35: 3, 36: 4, 37: 4, 38: 4, 39: 4, 40: 2,
	41: 2, 42: 1, 43: 2, 44: 2, 45: 2, 46: 2, 47: 19,
}


# Estimate zone ID from dataset folder name
static func _estimate_zone_from_folder_name(folder_path: String) -> int:
	var folder_name = folder_path.get_file()
	if folder_name.is_empty():
		folder_name = folder_path.get_base_dir().get_file()
	var regex = RegEx.new()
	regex.compile("^(\\d{2})\\d{3}")
	var result = regex.search(folder_name)
	if result:
		var pref_code = result.get_string(1).to_int()
		if pref_code in PREFECTURE_TO_ZONE:
			return PREFECTURE_TO_ZONE[pref_code]
	return 0


static func _estimate_zone_from_path_hierarchy(folder_path: String) -> int:
	var current_path = folder_path
	for i in range(5):
		var zone = _estimate_zone_from_folder_name(current_path)
		if zone > 0:
			return zone
		var parent = current_path.get_base_dir()
		if parent == current_path or parent.is_empty():
			break
		current_path = parent
	return 0


static func _estimate_zone_from_mesh_code(mesh_code: String) -> int:
	if mesh_code.length() < 4:
		return 0
	var lat_code = mesh_code.substr(0, 2).to_int()
	var lon_code = mesh_code.substr(2, 2).to_int()
	var lat = lat_code / 1.5 + 0.33
	var lon = lon_code + 100.0 + 0.5
	return _find_nearest_zone(lat, lon)


static func _find_nearest_zone(lat: float, lon: float) -> int:
	var best_zone = 9
	var min_distance = INF
	for zone_id in ZONE_ORIGINS:
		var origin = ZONE_ORIGINS[zone_id]
		var dlat = lat - origin[0]
		var dlon = lon - origin[1]
		var distance = dlat * dlat + dlon * dlon
		if distance < min_distance:
			min_distance = distance
			best_zone = zone_id
	return best_zone


static func _load_settings() -> Dictionary:
	var config = ConfigFile.new()
	var err = config.load(SETTINGS_PATH)
	if err != OK:
		return {}
	var settings = {}
	for key in config.get_section_keys("paths"):
		settings[key] = config.get_value("paths", key, "")
	return settings


static func _save_setting(key: String, value: String) -> void:
	var config = ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("paths", key, value)
	config.save(SETTINGS_PATH)


static func create_dialog() -> AcceptDialog:
	var dialog = AcceptDialog.new()
	dialog.title = "PLATEAU Converter"
	dialog.ok_button_text = "Close"
	dialog.size = Vector2i(550, 700)

	# Main container
	var main_vbox = VBoxContainer.new()
	main_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_vbox.offset_left = 8
	main_vbox.offset_top = 8
	main_vbox.offset_right = -8
	main_vbox.offset_bottom = -50
	dialog.add_child(main_vbox)

	# Scroll container for options
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_vbox.add_child(scroll)

	var options_vbox = VBoxContainer.new()
	options_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(options_vbox)

	# === Input Source Section ===
	var input_section = _create_section("Input Source", options_vbox)

	# Radio buttons for source type
	var radio_hbox = HBoxContainer.new()
	var source_radio_dataset = CheckBox.new()
	source_radio_dataset.name = "SourceRadioDataset"
	source_radio_dataset.text = "Dataset Folder"
	source_radio_dataset.button_pressed = true
	radio_hbox.add_child(source_radio_dataset)

	var radio_spacer = Control.new()
	radio_spacer.custom_minimum_size = Vector2(20, 0)
	radio_hbox.add_child(radio_spacer)

	var source_radio_gml = CheckBox.new()
	source_radio_gml.name = "SourceRadioGml"
	source_radio_gml.text = "GML File"
	source_radio_gml.button_pressed = false
	radio_hbox.add_child(source_radio_gml)

	input_section.add_child(radio_hbox)

	# Input path with browse button
	var path_hbox = HBoxContainer.new()
	var input_path = LineEdit.new()
	input_path.name = "InputPath"
	input_path.placeholder_text = "Select a dataset folder..."
	input_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input_path.editable = false
	path_hbox.add_child(input_path)

	var browse_btn = Button.new()
	browse_btn.name = "BrowseButton"
	browse_btn.text = "Browse..."
	path_hbox.add_child(browse_btn)

	input_section.add_child(path_hbox)

	# Info label
	var input_info_label = Label.new()
	input_info_label.name = "InputInfoLabel"
	input_info_label.text = ""
	input_info_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	input_section.add_child(input_info_label)
	var server_button := CheckBox.new()
	server_button.text = "Download from PLATEAU server"
	input_section.add_child(server_button)
	var server := preload("plateau_server.gd").new()
	server.setup()
	server.hide()
	input_section.add_child(server)
	server_button.toggled.connect(server.set_visible)
	server.ready_folder.connect(func(folder):
		source_radio_dataset.button_pressed = true
		input_path.text = folder
		_update_dataset_info(dialog, folder))


	# === Package Filter Section (for dataset mode) ===
	var filter_section = _create_section("Package Filter", options_vbox)
	filter_section.name = "FilterSection"

	var filter_container = VBoxContainer.new()
	filter_container.name = "FilterContainer"
	filter_section.add_child(filter_container)

	for pkg_info in PACKAGE_OPTIONS:
		var check = CheckBox.new()
		check.name = "PkgCheck_" + str(pkg_info[1])
		check.text = pkg_info[0]
		check.button_pressed = (pkg_info[0].begins_with("Building"))
		check.set_meta("package_flag", pkg_info[1])
		check.toggled.connect(func(_pressed): _on_package_filter_changed(dialog))
		filter_container.add_child(check)
	var overrides := HFlowContainer.new()
	overrides.name = "PackageOptions"
	filter_section.add_child(overrides)
	var code := LineEdit.new()
	code.placeholder_text = "bldg, tran…"
	code.custom_minimum_size.x = 112
	overrides.add_child(code)
	var low := SpinBox.new()
	var high := SpinBox.new()
	for field in [low,high]:
		field.max_value = 4
		field.prefix = "LOD"
		overrides.add_child(field)
	high.value = 3
	var texture := CheckBox.new()
	texture.text = "Textures"
	overrides.add_child(texture)
	var apply := Button.new()
	apply.text = "Set package"
	overrides.add_child(apply)
	var rules := Label.new()
	filter_section.add_child(rules)
	dialog.set_meta("package_options", {})
	apply.pressed.connect(func():
		var key := code.text.strip_edges().to_lower()
		var table: Dictionary = dialog.get_meta("package_options")
		if key.is_empty():
			table.clear()
		elif key.is_valid_identifier() and low.value <= high.value:
			table[key] = [int(low.value), int(high.value), texture.button_pressed]
		rules.text = str(table) if not table.is_empty() else ""
	)
	apply.tooltip_text = "Use the package abbreviation from the GML filename. Leave it empty to reset all rules."


	# === Mesh Code Filter Section (for dataset mode) ===
	var mesh_filter_section = _create_section("Mesh Code Filter (地域)", options_vbox)
	mesh_filter_section.name = "MeshSection"

	var mesh_info_label = Label.new()
	mesh_info_label.name = "MeshInfoLabel"
	mesh_info_label.text = "Select a dataset to see available mesh codes"
	mesh_info_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	mesh_filter_section.add_child(mesh_info_label)

	# Buttons for select all / deselect all
	var mesh_btn_hbox = HBoxContainer.new()
	var mesh_select_all_btn = Button.new()
	mesh_select_all_btn.name = "MeshSelectAllBtn"
	mesh_select_all_btn.text = "Select All"
	mesh_select_all_btn.disabled = true
	mesh_btn_hbox.add_child(mesh_select_all_btn)

	var mesh_deselect_all_btn = Button.new()
	mesh_deselect_all_btn.name = "MeshDeselectAllBtn"
	mesh_deselect_all_btn.text = "Deselect All"
	mesh_deselect_all_btn.disabled = true
	mesh_btn_hbox.add_child(mesh_deselect_all_btn)

	mesh_filter_section.add_child(mesh_btn_hbox)

	# Scrollable list for mesh codes
	var mesh_scroll = ScrollContainer.new()
	mesh_scroll.custom_minimum_size = Vector2(0, 120)
	mesh_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mesh_filter_section.add_child(mesh_scroll)

	var mesh_grid = GridContainer.new()
	mesh_grid.name = "MeshCodeGrid"
	mesh_grid.columns = 4
	mesh_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var area := preload("plateau_area_map.gd").new()
	area.setup(mesh_filter_section, mesh_grid)
	mesh_scroll.add_child(mesh_grid)

	# Connect mesh code buttons
	mesh_select_all_btn.pressed.connect(func():
		for child in mesh_grid.get_children():
			if child is CheckBox and child.visible:
				child.button_pressed = true
		_update_mesh_info_label(dialog)
	)

	mesh_deselect_all_btn.pressed.connect(func():
		for child in mesh_grid.get_children():
			if child is CheckBox and child.visible:
				child.button_pressed = false
		_update_mesh_info_label(dialog)
	)

	# === Coordinate System Section ===
	var coord_section = _create_section("Coordinate System", options_vbox)

	var zone_desc = Label.new()
	zone_desc.text = "日本測地系2011の平面直角座標系ゾーン。データの地域に合わせて選択してください。"
	zone_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	zone_desc.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	coord_section.add_child(zone_desc)

	var zone_hbox = HBoxContainer.new()

	var zone_label = Label.new()
	zone_label.text = "Zone ID:"
	zone_hbox.add_child(zone_label)

	var zone_dropdown = OptionButton.new()
	zone_dropdown.name = "ZoneDropdown"
	for zone_id in range(1, 20):
		if zone_id in ZONE_NAMES:
			zone_dropdown.add_item(ZONE_NAMES[zone_id], zone_id)
	zone_dropdown.select(8)  # Default: Zone 9 (Tokyo)
	zone_hbox.add_child(zone_dropdown)

	coord_section.add_child(zone_hbox)

	# Coordinate Axis
	var axis_hbox = HBoxContainer.new()

	var axis_label = Label.new()
	axis_label.text = "Axis:"
	axis_hbox.add_child(axis_label)

	var axis_dropdown = OptionButton.new()
	axis_dropdown.name = "AxisDropdown"
	# EUN (Godot), ENU, WUN の順で追加
	axis_dropdown.add_item(COORDINATE_SYSTEM_OPTIONS[3], 3)  # EUN
	axis_dropdown.add_item(COORDINATE_SYSTEM_OPTIONS[0], 0)  # ENU
	axis_dropdown.add_item(COORDINATE_SYSTEM_OPTIONS[1], 1)  # WUN
	axis_dropdown.select(0)  # Default: EUN (Godot標準)
	axis_hbox.add_child(axis_dropdown)

	coord_section.add_child(axis_hbox)

	# Transform Type
	var transform_hbox = HBoxContainer.new()

	var transform_label = Label.new()
	transform_label.text = "Transform:"
	transform_hbox.add_child(transform_label)

	var transform_dropdown = OptionButton.new()
	transform_dropdown.name = "TransformDropdown"
	transform_dropdown.add_item(TRANSFORM_TYPE_OPTIONS[0], 0)  # Local
	transform_dropdown.add_item(TRANSFORM_TYPE_OPTIONS[1], 1)  # PlaneCartesian
	transform_dropdown.select(0)  # Default: Local
	transform_hbox.add_child(transform_dropdown)

	coord_section.add_child(transform_hbox)

	var transform_desc = Label.new()
	transform_desc.text = "Local: ルート位置からの相対座標\nPlaneCartesian: 基準点からの絶対座標（GIS連携用）"
	transform_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	transform_desc.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	coord_section.add_child(transform_desc)

	# === Mesh Options Section ===
	var mesh_options_section = _create_section("Mesh Options", options_vbox)

	# Granularity
	var granularity_hbox = HBoxContainer.new()
	var granularity_label = Label.new()
	granularity_label.text = "Granularity:"
	granularity_hbox.add_child(granularity_label)

	var granularity_dropdown = OptionButton.new()
	granularity_dropdown.name = "GranularityDropdown"
	for id in GRANULARITY_OPTIONS.keys():
		granularity_dropdown.add_item(GRANULARITY_OPTIONS[id], id)
	granularity_dropdown.select(1)  # Default: Per Primary Feature
	granularity_hbox.add_child(granularity_dropdown)

	mesh_options_section.add_child(granularity_hbox)

	# LOD Range
	var lod_hbox = HBoxContainer.new()
	var lod_range_label = Label.new()
	lod_range_label.text = "LOD Range:"
	lod_hbox.add_child(lod_range_label)

	var lod_min_label = Label.new()
	lod_min_label.text = "Min"
	lod_hbox.add_child(lod_min_label)

	var lod_min_spin = SpinBox.new()
	lod_min_spin.name = "LODMinSpin"
	lod_min_spin.min_value = 0
	lod_min_spin.max_value = 4
	lod_min_spin.value = 0
	lod_hbox.add_child(lod_min_spin)

	var lod_spacer = Control.new()
	lod_spacer.custom_minimum_size = Vector2(10, 0)
	lod_hbox.add_child(lod_spacer)

	var lod_max_label = Label.new()
	lod_max_label.text = "Max"
	lod_hbox.add_child(lod_max_label)

	var lod_max_spin = SpinBox.new()
	lod_max_spin.name = "LODMaxSpin"
	lod_max_spin.min_value = 0
	lod_max_spin.max_value = 4
	lod_max_spin.value = 4
	lod_hbox.add_child(lod_max_spin)

	mesh_options_section.add_child(lod_hbox)

	# Highest LOD Only
	var highest_lod_check = CheckBox.new()
	highest_lod_check.name = "HighestLODCheck"
	highest_lod_check.text = "Highest LOD Only (推奨)"
	highest_lod_check.button_pressed = true
	mesh_options_section.add_child(highest_lod_check)

	# === Texture Section ===
	var texture_section = _create_section("Texture", options_vbox)

	var texture_check = CheckBox.new()
	texture_check.name = "TextureCheck"
	texture_check.text = "Export Textures"
	texture_check.button_pressed = true
	texture_section.add_child(texture_check)

	var packing_hbox = HBoxContainer.new()
	var texture_packing_check = CheckBox.new()
	texture_packing_check.name = "TexturePackingCheck"
	texture_packing_check.text = "Enable Texture Packing"
	texture_packing_check.button_pressed = false
	packing_hbox.add_child(texture_packing_check)

	var packing_spacer = Control.new()
	packing_spacer.custom_minimum_size = Vector2(10, 0)
	packing_hbox.add_child(packing_spacer)

	var res_label = Label.new()
	res_label.text = "Resolution:"
	packing_hbox.add_child(res_label)

	var texture_res_dropdown = OptionButton.new()
	texture_res_dropdown.name = "TextureResDropdown"
	for res in TEXTURE_RESOLUTION_OPTIONS:
		texture_res_dropdown.add_item(str(res), res)
	texture_res_dropdown.select(2)  # Default: 2048
	texture_res_dropdown.disabled = true
	packing_hbox.add_child(texture_res_dropdown)

	texture_section.add_child(packing_hbox)

	# === Export Section ===
	var export_section = _create_section("Export (External)", options_vbox)

	var export_desc = Label.new()
	export_desc.text = "外部アプリやiOS/Android向けにglTF/GLB/OBJ形式で出力"
	export_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	export_desc.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	export_section.add_child(export_desc)

	# Per-file export option (memory optimization)
	var per_file_check = CheckBox.new()
	per_file_check.name = "PerFileExportCheck"
	per_file_check.text = "GMLファイル単位でエクスポート (メモリ節約)"
	per_file_check.button_pressed = true
	export_section.add_child(per_file_check)

	var per_file_desc = Label.new()
	per_file_desc.text = "大量のGMLファイルを処理する際のメモリ不足を防止します"
	per_file_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	per_file_desc.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	export_section.add_child(per_file_desc)

	# Format selection
	var format_hbox = HBoxContainer.new()
	var format_label = Label.new()
	format_label.text = "Format:"
	format_hbox.add_child(format_label)

	var format_dropdown = OptionButton.new()
	format_dropdown.name = "FormatDropdown"
	# GLB, glTF, OBJ の順で追加（GLBがデフォルト）
	format_dropdown.add_item(FORMAT_OPTIONS[1], 1)  # GLB
	format_dropdown.add_item(FORMAT_OPTIONS[0], 0)  # glTF
	format_dropdown.add_item(FORMAT_OPTIONS[2], 2)  # OBJ
	format_dropdown.add_item(FORMAT_OPTIONS[3], 3)
	format_dropdown.select(0)  # Default: GLB (first item)
	format_hbox.add_child(format_dropdown)

	export_section.add_child(format_hbox)

	# Output path
	var output_path_hbox = HBoxContainer.new()
	var output_path = LineEdit.new()
	output_path.name = "OutputPath"
	output_path.placeholder_text = "Select output file..."
	output_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	output_path.editable = false
	output_path_hbox.add_child(output_path)

	var output_browse_btn = Button.new()
	output_browse_btn.name = "OutputBrowseButton"
	output_browse_btn.text = "Browse..."
	output_path_hbox.add_child(output_browse_btn)

	export_section.add_child(output_path_hbox)

	# Export button
	var export_btn = Button.new()
	export_btn.name = "ExportButton"
	export_btn.text = "Export to File"
	export_section.add_child(export_btn)

	# === Import Section ===
	var import_section = _create_section("Import (Project)", options_vbox)

	var import_desc = Label.new()
	import_desc.text = "PC向けにプロジェクト内に.tscnシーンとして取り込み"
	import_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	import_desc.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	import_section.add_child(import_desc)

	var tiled := CheckBox.new()
	tiled.name = "TileOutput"
	tiled.text = "区画ごとに保存（大規模地域向け）"
	import_section.add_child(tiled)
	var tile_options := HBoxContainer.new()
	tile_options.visible = false
	tiled.toggled.connect(tile_options.set_visible)
	import_section.add_child(tile_options)
	var budget_label := Label.new()
	budget_label.text = "区画あたりの地物ノード数"
	tile_options.add_child(budget_label)
	var budget := SpinBox.new()
	budget.name = "TileBudget"
	budget.min_value = 1
	budget.max_value = 60000
	budget.value = 2000
	tile_options.add_child(budget)
	var collisions := CheckBox.new()
	collisions.name = "TileCollisions"
	collisions.text = "衝突判定を生成"
	import_section.add_child(collisions)
	var compression := CheckBox.new()
	compression.name = "TileCompression"
	compression.text = "不透明画像を圧縮（S3TC対応PC向け）"
	tile_options.add_child(compression)

	# LOD auto-switch option
	var lod_switch_check = CheckBox.new()
	lod_switch_check.name = "LODSwitchCheck"
	lod_switch_check.text = "LOD自動切り替え (距離ベース)"
	lod_switch_check.button_pressed = true
	import_section.add_child(lod_switch_check)

	# LOD distance settings
	var lod_distance_hbox = HBoxContainer.new()
	lod_distance_hbox.name = "LODDistanceHBox"

	var lod_dist_label = Label.new()
	lod_dist_label.text = "LOD2距離:"
	lod_distance_hbox.add_child(lod_dist_label)

	var lod2_dist_spin = SpinBox.new()
	lod2_dist_spin.name = "LOD2DistSpin"
	lod2_dist_spin.min_value = 50
	lod2_dist_spin.max_value = 2000
	lod2_dist_spin.value = 200
	lod2_dist_spin.suffix = "m"
	lod_distance_hbox.add_child(lod2_dist_spin)

	var lod1_label = Label.new()
	lod1_label.text = " LOD1:"
	lod_distance_hbox.add_child(lod1_label)

	var lod1_dist_spin = SpinBox.new()
	lod1_dist_spin.name = "LOD1DistSpin"
	lod1_dist_spin.min_value = 100
	lod1_dist_spin.max_value = 5000
	lod1_dist_spin.value = 500
	lod1_dist_spin.suffix = "m"
	lod_distance_hbox.add_child(lod1_dist_spin)

	import_section.add_child(lod_distance_hbox)

	# Import output path
	var import_path_hbox = HBoxContainer.new()
	var import_path = LineEdit.new()
	import_path.name = "ImportPath"
	import_path.placeholder_text = "Select project folder... (res://)"
	import_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	import_path.editable = false
	import_path_hbox.add_child(import_path)

	var import_browse_btn = Button.new()
	import_browse_btn.name = "ImportBrowseButton"
	import_browse_btn.text = "Browse..."
	import_path_hbox.add_child(import_browse_btn)

	import_section.add_child(import_path_hbox)

	# Import button
	var import_btn = Button.new()
	import_btn.name = "ImportButton"
	import_btn.text = "Import to Project"
	import_section.add_child(import_btn)

	var attach := Button.new()
	attach.name = "AttachButton"
	attach.text = "開いているシーンに追加"
	attach.visible = source_radio_gml.button_pressed
	source_radio_gml.toggled.connect(attach.set_visible)
	tiled.toggled.connect(attach.set_disabled)
	attach.pressed.connect(func(): _on_import_confirmed(dialog, true))
	import_section.add_child(attach)

	# Connect LOD switch checkbox
	lod_switch_check.toggled.connect(func(pressed):
		lod_distance_hbox.visible = pressed
	)

	# === Progress Section ===
	var progress_section = _create_section("Progress", options_vbox)
	progress_section.name = "ProgressSection"
	progress_section.visible = false

	var progress_bar = ProgressBar.new()
	progress_bar.name = "ProgressBar"
	progress_bar.custom_minimum_size = Vector2(0, 20)
	progress_section.add_child(progress_bar)

	var progress_label = Label.new()
	progress_label.name = "ProgressLabel"
	progress_label.text = "Preparing..."
	progress_section.add_child(progress_label)
	var stop := Button.new()
	stop.name = "StopTileImport"
	stop.text = "区画の変換を中止"
	stop.hide()
	progress_section.add_child(stop)

	# Load saved settings
	var saved_settings = _load_settings()

	# Store file dialogs as metadata
	var input_folder_dialog = FileDialog.new()
	input_folder_dialog.name = "InputFolderDialog"
	input_folder_dialog.title = "Select Dataset Folder"
	input_folder_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	input_folder_dialog.access = FileDialog.ACCESS_FILESYSTEM
	if saved_settings.has("last_input_folder"):
		input_folder_dialog.current_dir = saved_settings["last_input_folder"]
	dialog.add_child(input_folder_dialog)

	var input_file_dialog = FileDialog.new()
	input_file_dialog.name = "InputFileDialog"
	input_file_dialog.title = "Select GML File"
	input_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	input_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	input_file_dialog.filters = PackedStringArray(["*.gml ; CityGML Files"])
	if saved_settings.has("last_input_file_folder"):
		input_file_dialog.current_dir = saved_settings["last_input_file_folder"]
	dialog.add_child(input_file_dialog)

	var output_file_dialog = FileDialog.new()
	output_file_dialog.name = "OutputFileDialog"
	output_file_dialog.title = "Save Export File"
	output_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	output_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	if saved_settings.has("last_output_folder"):
		output_file_dialog.current_dir = saved_settings["last_output_folder"]
	dialog.add_child(output_file_dialog)

	# Import folder dialog (project-internal)
	var import_folder_dialog = FileDialog.new()
	import_folder_dialog.name = "ImportFolderDialog"
	import_folder_dialog.title = "Select Import Folder (Project)"
	import_folder_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	import_folder_dialog.access = FileDialog.ACCESS_RESOURCES  # res:// only
	import_folder_dialog.current_dir = "res://"
	dialog.add_child(import_folder_dialog)

	# Connect signals
	var filter_section_parent = filter_section.get_parent().get_parent()
	var mesh_section_parent = mesh_filter_section.get_parent().get_parent()

	source_radio_dataset.toggled.connect(func(pressed):
		if pressed:
			source_radio_gml.button_pressed = false
			input_path.text = ""
			input_path.placeholder_text = "Select a dataset folder..."
			input_info_label.text = ""
			filter_section_parent.visible = true
			mesh_section_parent.visible = true
			_clear_mesh_code_grid(dialog)
	)

	source_radio_gml.toggled.connect(func(pressed):
		if pressed:
			source_radio_dataset.button_pressed = false
			input_path.text = ""
			input_path.placeholder_text = "Select a GML file..."
			input_info_label.text = ""
			filter_section_parent.visible = false
			mesh_section_parent.visible = false
	)

	browse_btn.pressed.connect(func():
		if source_radio_dataset.button_pressed:
			input_folder_dialog.popup_centered(Vector2i(800, 600))
		else:
			input_file_dialog.popup_centered(Vector2i(800, 600))
	)

	input_folder_dialog.dir_selected.connect(func(path):
		input_path.text = path
		_update_dataset_info(dialog, path)
		_save_setting("last_input_folder", path)
	)

	input_file_dialog.file_selected.connect(func(path):
		input_path.text = path
		var filename = path.get_file()
		_save_setting("last_input_file_folder", path.get_base_dir())

		# Try to detect zone from filename mesh code first
		var detected_zone = 0
		var regex = RegEx.new()
		regex.compile("^(\\d{4,8})")
		var result = regex.search(filename)
		if result:
			detected_zone = _estimate_zone_from_mesh_code(result.get_string(1))

		# If not detected, try parent folders
		if detected_zone == 0:
			detected_zone = _estimate_zone_from_path_hierarchy(path.get_base_dir())

		if detected_zone > 0:
			for i in range(zone_dropdown.item_count):
				if zone_dropdown.get_item_id(i) == detected_zone:
					zone_dropdown.select(i)
					break
			input_info_label.text = "Selected: %s (Zone %d detected)" % [filename, detected_zone]
			input_info_label.add_theme_color_override("font_color", Color(0.4, 0.8, 0.4))
		else:
			input_info_label.text = "Selected: " + filename
			input_info_label.remove_theme_color_override("font_color")
	)

	texture_packing_check.toggled.connect(func(pressed):
		texture_res_dropdown.disabled = not pressed
	)

	format_dropdown.item_selected.connect(func(_idx):
		_update_output_filter(dialog)
	)

	output_browse_btn.pressed.connect(func():
		_update_output_filter(dialog)
		output_file_dialog.popup_centered(Vector2i(800, 600))
	)

	output_file_dialog.file_selected.connect(func(path):
		output_path.text = path
		_save_setting("last_output_folder", path.get_base_dir())
	)

	# Connect import browse button
	import_browse_btn.pressed.connect(func():
		import_folder_dialog.popup_centered(Vector2i(800, 600))
	)

	import_folder_dialog.dir_selected.connect(func(path):
		import_path.text = path
	)

	# Connect import button
	import_btn.pressed.connect(func():
		_on_import_confirmed(dialog)
	)

	# Connect export button
	export_btn.pressed.connect(func():
		_on_export_confirmed(dialog)
	)

	return dialog


static func _create_section(title: String, parent: Control) -> VBoxContainer:
	var section = VBoxContainer.new()

	var label = Label.new()
	label.text = title + ":"
	section.add_child(label)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	section.add_child(margin)

	var content = VBoxContainer.new()
	margin.add_child(content)

	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	section.add_child(spacer)

	parent.add_child(section)
	return content


static func _update_dataset_info(dialog: AcceptDialog, folder_path: String) -> void:
	var info_label: Label = dialog.find_child("InputInfoLabel", true, false)
	var zone_dropdown: OptionButton = dialog.find_child("ZoneDropdown", true, false)
	if not info_label:
		return

	var source = PLATEAUDatasetSource.create_local(folder_path)
	if not source.is_valid():
		info_label.text = "Invalid dataset folder"
		info_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
		dialog.set_meta("dataset_source", null)
		return

	# ソースをダイアログに保存
	dialog.set_meta("dataset_source", source)

	var gml_files = source.get_gml_files(PACKAGE_ALL)
	var count = gml_files.size()

	# Auto-detect zone
	var detected_zone = _estimate_zone_from_folder_name(folder_path)
	var detection_source = "folder"

	if detected_zone == 0 and gml_files.size() > 0:
		var mesh_code = gml_files[0].mesh_code
		if not mesh_code.is_empty():
			detected_zone = _estimate_zone_from_mesh_code(mesh_code)
			detection_source = "mesh code"

	if detected_zone == 0:
		detected_zone = 9
		detection_source = "default"

	if zone_dropdown:
		for i in range(zone_dropdown.item_count):
			if zone_dropdown.get_item_id(i) == detected_zone:
				zone_dropdown.select(i)
				break

	if detection_source == "default":
		info_label.text = "Dataset: %d GML file%s found" % [count, "s" if count != 1 else ""]
	else:
		info_label.text = "Dataset: %d GML file%s found (Zone %d detected)" % [count, "s" if count != 1 else "", detected_zone]
	info_label.add_theme_color_override("font_color", Color(0.4, 0.8, 0.4))

	# 選択されたパッケージでメッシュコードグリッドを更新
	var package_flags = _get_selected_package_flags(dialog)
	_update_mesh_code_grid(dialog, source, package_flags)


static func _get_selected_package_flags(dialog: AcceptDialog) -> int:
	var filter_container: VBoxContainer = dialog.find_child("FilterContainer", true, false)
	var flags: int = 0
	if filter_container:
		for child in filter_container.get_children():
			if child is CheckBox and child.button_pressed:
				flags |= child.get_meta("package_flag", 0)
	return flags if flags > 0 else PACKAGE_ALL


static func _on_package_filter_changed(dialog: AcceptDialog) -> void:
	var source = dialog.get_meta("dataset_source") if dialog.has_meta("dataset_source") else null
	if source == null or not source.is_valid():
		return

	var package_flags = _get_selected_package_flags(dialog)
	_update_mesh_code_grid(dialog, source, package_flags)


static func _clear_mesh_code_grid(dialog: AcceptDialog) -> void:
	var mesh_grid: GridContainer = dialog.find_child("MeshCodeGrid", true, false)
	var mesh_info_label: Label = dialog.find_child("MeshInfoLabel", true, false)
	var select_btn: Button = dialog.find_child("MeshSelectAllBtn", true, false)
	var deselect_btn: Button = dialog.find_child("MeshDeselectAllBtn", true, false)

	if mesh_grid:
		for child in mesh_grid.get_children():
			mesh_grid.remove_child(child)
			child.queue_free()
		dialog.find_child("AreaMap",true,false).rebuild()

	if mesh_info_label:
		mesh_info_label.text = "Select a dataset to see available mesh codes"

	if select_btn:
		select_btn.disabled = true
	if deselect_btn:
		deselect_btn.disabled = true


static func _update_mesh_code_grid(dialog: AcceptDialog, source, package_flags: int = PACKAGE_ALL) -> void:
	var mesh_grid: GridContainer = dialog.find_child("MeshCodeGrid", true, false)
	var mesh_info_label: Label = dialog.find_child("MeshInfoLabel", true, false)
	var select_btn: Button = dialog.find_child("MeshSelectAllBtn", true, false)
	var deselect_btn: Button = dialog.find_child("MeshDeselectAllBtn", true, false)

	if not mesh_grid:
		return

	for child in mesh_grid.get_children():
		mesh_grid.remove_child(child)
		child.queue_free()
	dialog.find_child("AreaMap",true,false).rebuild()

	# 選択されたパッケージに対応するGMLファイルからメッシュコードを抽出
	var gml_files = source.get_gml_files(package_flags)
	var mesh_code_set = {}
	for file_info in gml_files:
		var mc = file_info.mesh_code
		if not mc.is_empty():
			mesh_code_set[mc] = true

	var mesh_codes = mesh_code_set.keys()
	mesh_codes.sort()

	if mesh_codes.is_empty():
		if mesh_info_label:
			mesh_info_label.text = "No mesh codes found"
		return

	if select_btn:
		select_btn.disabled = false
	if deselect_btn:
		deselect_btn.disabled = false

	for mesh_code in mesh_codes:
		var check = CheckBox.new()
		check.text = mesh_code
		check.button_pressed = true
		check.set_meta("mesh_code", mesh_code)
		check.toggled.connect(func(_pressed):
			if not dialog.has_meta("mesh_label_pending"):
				dialog.set_meta("mesh_label_pending", true)
				_update_mesh_info_label.call_deferred(dialog))
		mesh_grid.add_child(check)
	dialog.find_child("AreaMap",true,false).rebuild()
	_update_mesh_info_label(dialog)


static func _update_mesh_info_label(dialog: AcceptDialog) -> void:
	if not is_instance_valid(dialog):
		return
	dialog.remove_meta("mesh_label_pending")
	var mesh_grid: GridContainer = dialog.find_child("MeshCodeGrid", true, false)
	var mesh_info_label: Label = dialog.find_child("MeshInfoLabel", true, false)

	if not mesh_grid or not mesh_info_label:
		return

	var total = 0
	var selected = 0
	for child in mesh_grid.get_children():
		if child is CheckBox:
			total += 1
			if child.button_pressed:
				selected += 1

	mesh_info_label.text = "%d / %d mesh codes selected" % [selected, total]


static func _update_output_filter(dialog: AcceptDialog) -> void:
	var format_dropdown: OptionButton = dialog.find_child("FormatDropdown", true, false)
	var output_file_dialog: FileDialog = dialog.find_child("OutputFileDialog", true, false)
	var output_path: LineEdit = dialog.find_child("OutputPath", true, false)
	if not format_dropdown or not output_file_dialog:
		return

	var format_id = format_dropdown.get_selected_id()
	var ext = "fbx" if format_id == 3 else PLATEAUMeshExporter.get_format_extension(format_id)
	var format_name = "FBX" if format_id == 3 else PLATEAUMeshExporter.get_supported_formats()[format_id]
	output_file_dialog.filters = PackedStringArray(["*." + ext + " ; " + format_name + " Files"])
	output_file_dialog.current_file = "export." + ext

	# 既存の出力パスがあれば拡張子を更新
	if output_path and not output_path.text.is_empty():
		var current_path = output_path.text
		var base_name = current_path.get_basename()
		output_path.text = base_name + "." + ext


static func _on_export_confirmed(dialog: AcceptDialog) -> void:
	var source_radio_dataset: CheckBox = dialog.find_child("SourceRadioDataset", true, false)
	var input_path: LineEdit = dialog.find_child("InputPath", true, false)
	var zone_dropdown: OptionButton = dialog.find_child("ZoneDropdown", true, false)
	var granularity_dropdown: OptionButton = dialog.find_child("GranularityDropdown", true, false)
	var lod_min_spin: SpinBox = dialog.find_child("LODMinSpin", true, false)
	var lod_max_spin: SpinBox = dialog.find_child("LODMaxSpin", true, false)
	var highest_lod_check: CheckBox = dialog.find_child("HighestLODCheck", true, false)
	var texture_check: CheckBox = dialog.find_child("TextureCheck", true, false)
	var texture_packing_check: CheckBox = dialog.find_child("TexturePackingCheck", true, false)
	var texture_res_dropdown: OptionButton = dialog.find_child("TextureResDropdown", true, false)
	var format_dropdown: OptionButton = dialog.find_child("FormatDropdown", true, false)
	var output_path: LineEdit = dialog.find_child("OutputPath", true, false)
	var progress_section: Control = dialog.find_child("ProgressSection", true, false)
	var progress_bar: ProgressBar = dialog.find_child("ProgressBar", true, false)
	var progress_label: Label = dialog.find_child("ProgressLabel", true, false)

	# Validation
	if input_path.text.is_empty():
		progress_section.visible = true
		progress_bar.value = 0
		progress_label.text = "Error: No input path specified"
		progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
		return

	if output_path.text.is_empty():
		progress_section.visible = true
		progress_bar.value = 0
		progress_label.text = "Error: No output path specified"
		progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
		return

	var axis_dropdown: OptionButton = dialog.find_child("AxisDropdown", true, false)
	var transform_dropdown: OptionButton = dialog.find_child("TransformDropdown", true, false)

	var per_file_check: CheckBox = dialog.find_child("PerFileExportCheck", true, false)

	var is_dataset = source_radio_dataset.button_pressed
	var zone_id = zone_dropdown.get_selected_id()
	var coordinate_system = axis_dropdown.get_selected_id()
	var transform_type = transform_dropdown.get_selected_id()
	var granularity = granularity_dropdown.get_selected_id()
	var lod_min = int(lod_min_spin.value)
	var lod_max = int(lod_max_spin.value)
	var highest_lod_only = highest_lod_check.button_pressed
	var export_textures = texture_check.button_pressed
	var texture_packing = texture_packing_check.button_pressed
	var texture_resolution = texture_res_dropdown.get_selected_id()
	var export_format = format_dropdown.get_selected_id()
	var per_file_export = per_file_check.button_pressed if per_file_check else true

	# Collect package filter flags and mesh codes
	var package_flags: int = 0
	var selected_mesh_codes: PackedStringArray = PackedStringArray()

	if is_dataset:
		var filter_container: VBoxContainer = dialog.find_child("FilterContainer", true, false)
		if filter_container:
			for child in filter_container.get_children():
				if child is CheckBox and child.button_pressed:
					package_flags |= child.get_meta("package_flag", 0)
		if package_flags == 0:
			progress_section.visible = true
			progress_bar.value = 0
			progress_label.text = "Error: No package type selected"
			progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			return

		var mesh_grid: GridContainer = dialog.find_child("MeshCodeGrid", true, false)
		if mesh_grid:
			for child in mesh_grid.get_children():
				if child is CheckBox and child.button_pressed:
					selected_mesh_codes.append(child.get_meta("mesh_code", ""))
		if selected_mesh_codes.is_empty():
			progress_section.visible = true
			progress_bar.value = 0
			progress_label.text = "Error: No mesh code selected"
			progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			return
	else:
		package_flags = PACKAGE_ALL

	# Show progress
	progress_section.visible = true
	progress_bar.value = 0
	progress_label.text = "Preparing..."
	progress_label.remove_theme_color_override("font_color")

	var export_btn: Button = dialog.find_child("ExportButton", true, false)
	if export_btn:
		export_btn.disabled = true

	print("[PLATEAU Converter] Starting export:")
	print("  Input: ", input_path.text)
	print("  Is Dataset: ", is_dataset)
	print("  Package Flags: ", package_flags)
	print("  Mesh Codes: ", selected_mesh_codes.size())
	print("  Zone: ", zone_id)
	print("  Coordinate System: ", coordinate_system)
	print("  Transform Type: ", transform_type)
	print("  Granularity: ", granularity)
	print("  LOD: ", lod_min, " - ", lod_max)
	print("  Highest LOD Only: ", highest_lod_only)
	print("  Textures: ", export_textures)
	print("  Texture Packing: ", texture_packing)
	print("  Output: ", output_path.text)
	print("  Format: ", export_format)
	print("  Per-file Export: ", per_file_export)

	_do_export.call_deferred(
		dialog, is_dataset, input_path.text, package_flags, selected_mesh_codes,
		zone_id, coordinate_system, transform_type, granularity, lod_min, lod_max,
		highest_lod_only, export_textures, texture_packing, texture_resolution,
		export_format, output_path.text, per_file_export, progress_bar, progress_label
	)


static func _do_export(
	dialog: AcceptDialog,
	is_dataset: bool,
	input_path: String,
	package_flags: int,
	selected_mesh_codes: PackedStringArray,
	zone_id: int,
	coordinate_system: int,
	transform_type: int,
	granularity: int,
	lod_min: int,
	lod_max: int,
	highest_lod_only: bool,
	export_textures: bool,
	texture_packing: bool,
	texture_resolution: int,
	export_format: int,
	output_path: String,
	per_file_export: bool,
	progress_bar: ProgressBar,
	progress_label: Label
) -> void:

	var start_time := Time.get_ticks_msec()
	var gml_paths: Array[String] = []

	if is_dataset:
		progress_label.text = "Scanning dataset folder..."
		var source = PLATEAUDatasetSource.create_local(input_path)
		if not source.is_valid():
			push_error("[PLATEAU Converter] Invalid dataset folder: " + input_path)
			_export_finished(dialog, false, progress_label)
			return

		# パッケージタイプでGMLファイルを取得
		var gml_files = source.get_gml_files(package_flags)

		# メッシュコードでフィルタリング（GDScript側で実行）
		for file_info in gml_files:
			var file_mesh_code = file_info.mesh_code
			if selected_mesh_codes.is_empty() or selected_mesh_codes.has(file_mesh_code):
				gml_paths.append(file_info.get_path())

		if gml_paths.is_empty():
			progress_label.text = "Error: No GML files match the selected filters"
			progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			push_error("[PLATEAU Converter] No GML files found for selected package/mesh code combination")
			var export_btn_err: Button = dialog.find_child("ExportButton", true, false)
			if export_btn_err:
				export_btn_err.disabled = false
			return

		print("[PLATEAU Converter] Found %d GML files for selected filters" % gml_paths.size())
	else:
		gml_paths.append(input_path)

	progress_bar.value = 5

	var total_files = gml_paths.size()
	var total_meshes = 0
	var export_count = 0
	var success = true

	# Per-file export mode: export each GML to a separate file
	if per_file_export and total_files > 1:
		var output_dir = output_path.get_base_dir()
		var output_ext = output_path.get_extension()

		for i in range(total_files):
			var gml_path = gml_paths[i]
			var file_name = gml_path.get_file()
			progress_label.text = "Processing: %s (%d/%d)" % [file_name, i + 1, total_files]

			var mesh_data = _extract_meshes_from_gml(
				gml_path, zone_id, coordinate_system, transform_type, granularity,
				lod_min, lod_max, highest_lod_only, export_textures, texture_packing,
				texture_resolution, dialog.get_meta("package_options", {})
			)

			if mesh_data.is_empty():
				var progress = 5 + int(90.0 * (i + 1) / total_files)
				progress_bar.value = progress
				continue

			total_meshes += mesh_data.size()

			# Create output path for this file
			var file_output_name = file_name.get_basename() + "." + output_ext
			var file_output_path = output_dir.path_join(file_output_name)

			progress_label.text = "Exporting: %s (%d/%d)" % [file_name, i + 1, total_files]

			var exporter = PLATEAUMeshExporter.new()

			# Set texture directory
			var gml_dir = gml_path.get_base_dir()
			var parent_dir = gml_dir.get_base_dir()
			exporter.texture_directory = parent_dir

			var file_success = preload("plateau_fbx.gd").new().save(mesh_data, file_output_path) == OK if export_format == 3 else exporter.export_to_file(mesh_data, file_output_path, export_format)

			if file_success:
				export_count += 1
				print("[PLATEAU Converter] Exported: %s (%d meshes)" % [file_output_path, mesh_data.size()])
			else:
				push_error("[PLATEAU Converter] Failed to export: " + file_output_path)
				success = false

			# Clear references to release memory
			mesh_data.clear()
			exporter = null

			var progress = 5 + int(90.0 * (i + 1) / total_files)
			progress_bar.value = progress

		progress_bar.value = 100

		var elapsed := (Time.get_ticks_msec() - start_time) / 1000.0

		if export_count > 0:
			print("[PLATEAU Converter] Export completed in %.2f seconds" % elapsed)
			print("[PLATEAU Converter] Total files: %d, Total meshes: %d" % [export_count, total_meshes])
			print("[PLATEAU Converter] Output directory: %s" % output_dir)
		else:
			push_error("[PLATEAU Converter] No files exported")
			success = false

	else:
		# Single file export mode (original behavior)
		var all_mesh_data: Array = []

		for i in range(total_files):
			var gml_path = gml_paths[i]
			var file_name = gml_path.get_file()
			progress_label.text = "Processing: %s (%d/%d)" % [file_name, i + 1, total_files]

			var mesh_data = _extract_meshes_from_gml(
				gml_path, zone_id, coordinate_system, transform_type, granularity,
				lod_min, lod_max, highest_lod_only, export_textures, texture_packing,
				texture_resolution, dialog.get_meta("package_options", {})
			)

			for md in mesh_data:
				all_mesh_data.append(md)

			var progress = 5 + int(75.0 * (i + 1) / total_files)
			progress_bar.value = progress

		if all_mesh_data.is_empty():
			push_warning("[PLATEAU Converter] No meshes extracted from GML files")

		progress_bar.value = 85
		progress_label.text = "Exporting to file..."

		var exporter = PLATEAUMeshExporter.new()

		# Set texture directory
		if gml_paths.size() > 0:
			var gml_dir = gml_paths[0].get_base_dir()
			var parent_dir = gml_dir.get_base_dir()
			exporter.texture_directory = parent_dir

		success = preload("plateau_fbx.gd").new().save(all_mesh_data, output_path) == OK if export_format == 3 else exporter.export_to_file(all_mesh_data, output_path, export_format)

		progress_bar.value = 100

		var elapsed := (Time.get_ticks_msec() - start_time) / 1000.0

		if success:
			print("[PLATEAU Converter] Export completed in %.2f seconds" % elapsed)
			print("[PLATEAU Converter] Total meshes: %d" % all_mesh_data.size())
			print("[PLATEAU Converter] Output: %s" % output_path)
		else:
			push_error("[PLATEAU Converter] Export failed")

	_export_finished(dialog, success, progress_label)


static func _extract_meshes_from_gml(
	gml_path: String,
	zone_id: int,
	coordinate_system: int,
	transform_type: int,
	granularity: int,
	lod_min: int,
	lod_max: int,
	highest_lod_only: bool,
	export_textures: bool,
	texture_packing: bool,
	texture_resolution: int, package_options := {}
) -> Array:

	var result: Array = []

	var city_model = PLATEAUCityModel.new()
	if not city_model.load(gml_path):
		push_error("[PLATEAU Converter] Failed to load: " + gml_path)
		return result

	var options = PLATEAUMeshExtractOptions.new()
	options.coordinate_zone_id = zone_id
	options.coordinate_system = coordinate_system
	if transform_type == 0:
		options.reference_point = city_model.get_projected_center(zone_id, coordinate_system)

	options.mesh_granularity = granularity
	options.min_lod = lod_min
	options.max_lod = lod_max
	options.highest_lod_only = highest_lod_only
	options.export_appearance = export_textures
	options.enable_texture_packing = texture_packing
	options.unit_scale = 1.0  # メートル単位
	options.texture_packing_resolution = texture_resolution

	preload("plateau_tile_writer.gd").apply_options(options, gml_path, package_options, [lod_min,lod_max,export_textures])
	var extracted = city_model.extract_meshes(options)

	var all_meshes: Array = []
	for root_mesh in extracted:
		_flatten_mesh_data(root_mesh, all_meshes)

	# 重複除去: 同じ名前のメッシュがある場合、頂点数が多い方を保持
	var mesh_by_name: Dictionary = {}
	for md in all_meshes:
		var name = md.get_name()
		var mesh = md.get_mesh()
		var vertex_count = 0
		if mesh != null:
			for surf_idx in range(mesh.get_surface_count()):
				var arrays = mesh.surface_get_arrays(surf_idx)
				if arrays.size() > Mesh.ARRAY_VERTEX:
					var vertices = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
					vertex_count += vertices.size()

		if name in mesh_by_name:
			var existing = mesh_by_name[name]
			if vertex_count > existing["vertex_count"]:
				mesh_by_name[name] = {"mesh_data": md, "vertex_count": vertex_count}
		else:
			mesh_by_name[name] = {"mesh_data": md, "vertex_count": vertex_count}

	for name in mesh_by_name:
		result.append(mesh_by_name[name]["mesh_data"])

	return result


static func _flatten_mesh_data(mesh_data, result: Array) -> void:
	if mesh_data.get_mesh() != null:
		result.append(mesh_data)

	for child in mesh_data.get_children():
		_flatten_mesh_data(child, result)


static func _export_finished(dialog: AcceptDialog, success: bool, progress_label: Label) -> void:
	var export_btn: Button = dialog.find_child("ExportButton", true, false)
	if export_btn:
		export_btn.disabled = false

	if success:
		progress_label.text = "Export completed!"
		progress_label.add_theme_color_override("font_color", Color(0.4, 0.8, 0.4))
	else:
		progress_label.text = "Export failed. Check console for details."
		progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))


static func _on_import_confirmed(dialog: AcceptDialog, attach := false) -> void:
	var source_radio_dataset: CheckBox = dialog.find_child("SourceRadioDataset", true, false)
	var input_path: LineEdit = dialog.find_child("InputPath", true, false)
	var zone_dropdown: OptionButton = dialog.find_child("ZoneDropdown", true, false)
	var granularity_dropdown: OptionButton = dialog.find_child("GranularityDropdown", true, false)
	var lod_min_spin: SpinBox = dialog.find_child("LODMinSpin", true, false)
	var lod_max_spin: SpinBox = dialog.find_child("LODMaxSpin", true, false)
	var highest_lod_check: CheckBox = dialog.find_child("HighestLODCheck", true, false)
	var texture_check: CheckBox = dialog.find_child("TextureCheck", true, false)
	var texture_packing_check: CheckBox = dialog.find_child("TexturePackingCheck", true, false)
	var texture_res_dropdown: OptionButton = dialog.find_child("TextureResDropdown", true, false)
	var import_path: LineEdit = dialog.find_child("ImportPath", true, false)
	var lod_switch_check: CheckBox = dialog.find_child("LODSwitchCheck", true, false)
	var lod2_dist_spin: SpinBox = dialog.find_child("LOD2DistSpin", true, false)
	var lod1_dist_spin: SpinBox = dialog.find_child("LOD1DistSpin", true, false)
	var progress_section: Control = dialog.find_child("ProgressSection", true, false)
	var progress_bar: ProgressBar = dialog.find_child("ProgressBar", true, false)
	var progress_label: Label = dialog.find_child("ProgressLabel", true, false)

	# Validation
	if input_path.text.is_empty():
		progress_section.visible = true
		progress_bar.value = 0
		progress_label.text = "Error: No input path specified"
		progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
		return

	if not attach and import_path.text.is_empty():
		progress_section.visible = true
		progress_bar.value = 0
		progress_label.text = "Error: No import folder specified"
		progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
		return

	var axis_dropdown: OptionButton = dialog.find_child("AxisDropdown", true, false)
	var transform_dropdown: OptionButton = dialog.find_child("TransformDropdown", true, false)

	var is_dataset = source_radio_dataset.button_pressed
	var zone_id = zone_dropdown.get_selected_id()
	var coordinate_system = axis_dropdown.get_selected_id()
	var transform_type = transform_dropdown.get_selected_id()
	var granularity = granularity_dropdown.get_selected_id()
	var lod_min = int(lod_min_spin.value)
	var lod_max = int(lod_max_spin.value)
	var highest_lod_only = highest_lod_check.button_pressed
	var export_textures = texture_check.button_pressed
	var texture_packing = texture_packing_check.button_pressed
	var texture_resolution = texture_res_dropdown.get_selected_id()
	var lod_auto_switch = lod_switch_check.button_pressed
	var lod2_distance = lod2_dist_spin.value
	var lod1_distance = lod1_dist_spin.value

	# Collect package filter flags and mesh codes
	var package_flags: int = 0
	var selected_mesh_codes: PackedStringArray = PackedStringArray()

	if is_dataset:
		var filter_container: VBoxContainer = dialog.find_child("FilterContainer", true, false)
		if filter_container:
			for child in filter_container.get_children():
				if child is CheckBox and child.button_pressed:
					package_flags |= child.get_meta("package_flag", 0)
		if package_flags == 0:
			progress_section.visible = true
			progress_bar.value = 0
			progress_label.text = "Error: No package type selected"
			progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			return

		var mesh_grid: GridContainer = dialog.find_child("MeshCodeGrid", true, false)
		if mesh_grid:
			for child in mesh_grid.get_children():
				if child is CheckBox and child.button_pressed:
					selected_mesh_codes.append(child.get_meta("mesh_code", ""))
		if selected_mesh_codes.is_empty():
			progress_section.visible = true
			progress_bar.value = 0
			progress_label.text = "Error: No mesh code selected"
			progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			return
	else:
		package_flags = PACKAGE_ALL

	# Show progress
	progress_section.visible = true
	progress_bar.value = 0
	progress_label.text = "Preparing import..."
	progress_label.remove_theme_color_override("font_color")

	var import_btn: Button = dialog.find_child("ImportButton", true, false)
	if import_btn:
		import_btn.disabled = true

	print("[PLATEAU Converter] Starting import:")
	print("  Input: ", input_path.text)
	print("  Output: ", import_path.text)
	print("  Is Dataset: ", is_dataset)
	print("  Zone: ", zone_id)
	print("  Granularity: ", granularity)
	print("  LOD: ", lod_min, " - ", lod_max)
	print("  Highest LOD Only: ", highest_lod_only)
	print("  Textures: ", export_textures)
	print("  LOD Auto Switch: ", lod_auto_switch)

	_do_import.call_deferred(
		dialog, is_dataset, input_path.text, package_flags, selected_mesh_codes,
		zone_id, coordinate_system, transform_type, granularity, lod_min, lod_max,
		highest_lod_only, export_textures, texture_packing, texture_resolution,
		import_path.text, lod_auto_switch, lod2_distance, lod1_distance,
		progress_bar, progress_label, attach
	)


static func _do_import(
	dialog: AcceptDialog,
	is_dataset: bool,
	input_path: String,
	package_flags: int,
	selected_mesh_codes: PackedStringArray,
	zone_id: int,
	coordinate_system: int,
	transform_type: int,
	granularity: int,
	lod_min: int,
	lod_max: int,
	highest_lod_only: bool,
	export_textures: bool,
	texture_packing: bool,
	texture_resolution: int,
	import_folder: String,
	lod_auto_switch: bool,
	lod2_distance: float,
	lod1_distance: float,
	progress_bar: ProgressBar,
	progress_label: Label,
	attach := false
) -> void:

	var start_time := Time.get_ticks_msec()
	var gml_paths: Array[String] = []

	if is_dataset:
		progress_label.text = "Scanning dataset folder..."
		var source = PLATEAUDatasetSource.create_local(input_path)
		if not source.is_valid():
			push_error("[PLATEAU Converter] Invalid dataset folder: " + input_path)
			_import_finished(dialog, false, progress_label)
			return

		var gml_files = source.get_gml_files(package_flags)

		for file_info in gml_files:
			var file_mesh_code = file_info.mesh_code
			if selected_mesh_codes.is_empty() or selected_mesh_codes.has(file_mesh_code):
				gml_paths.append(file_info.get_path())

		if gml_paths.is_empty():
			progress_label.text = "Error: No GML files match the selected filters"
			progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			var import_btn_err: Button = dialog.find_child("ImportButton", true, false)
			if import_btn_err:
				import_btn_err.disabled = false
			return

		print("[PLATEAU Converter] Found %d GML files for selected filters" % gml_paths.size())
	else:
		gml_paths.append(input_path)

	progress_bar.value = 5

	# Create output directories
	var scene_name = input_path.get_file().get_basename() if not is_dataset else "plateau_import"
	var output_base = import_folder.path_join(scene_name)
	var options := PLATEAUMeshExtractOptions.new()
	options.coordinate_zone_id = zone_id
	options.coordinate_system = coordinate_system
	options.mesh_granularity = granularity
	options.min_lod = lod_min
	options.max_lod = lod_max
	options.highest_lod_only = highest_lod_only
	options.export_appearance = export_textures
	options.enable_texture_packing = texture_packing
	options.texture_packing_resolution = texture_resolution
	var collision: CheckBox = dialog.find_child("TileCollisions", true, false)
	if not attach and dialog.find_child("TileOutput", true, false).button_pressed:
		var writer := preload("plateau_tile_writer.gd").new()
		writer.package_options = dialog.get_meta("package_options", {})
		writer.local_origin = transform_type == 0
		writer.levels = lod_auto_switch
		writer.near_distance = lod2_distance
		writer.middle_distance = lod1_distance
		writer.tile_budget = int(dialog.find_child("TileBudget", true, false).value)
		writer.collision = dialog.find_child("TileCollisions", true, false).button_pressed
		writer.compress_opaque = dialog.find_child("TileCompression", true, false).button_pressed
		writer.progress.connect(func(done, count, source_path):
			progress_label.text = "Processing %s (%d/%d)" % [source_path.get_file(), done + 1, count]
			progress_bar.value = 5.0 + 95.0 * done / count)
		var entry := String(output_base).path_join(scene_name + "_tiles.tscn")
		var stop: Button = dialog.find_child("StopTileImport", true, false)
		var cancel := func(): writer.cancelled = true
		stop.show()
		stop.pressed.connect(cancel)
		dialog.tree_exiting.connect(cancel)
		var status := await writer.convert(PackedStringArray(gml_paths), entry, options, dialog.get_tree())
		if not is_instance_valid(dialog):
			return
		stop.pressed.disconnect(cancel)
		dialog.tree_exiting.disconnect(cancel)
		stop.hide()
		if status == ERR_SKIP:
			_import_finished(dialog, false, progress_label)
			progress_label.text = "変換を中止しました。以前の入口シーンを引き続き使用できます。"
			return
		if status != OK:
			push_error("PLATEAU: %s (%s)" % [error_string(status), entry])
		else:
			progress_bar.value = 100
			print("[PLATEAU Converter] Saved ", entry)
		_import_finished(dialog, status == OK, progress_label)
		return
	var root := PLATEAUInstancedCityModel.new()
	root.name = scene_name.validate_node_name()
	root.zone_id = zone_id
	root.coordinate_system = coordinate_system
	root.mesh_granularity = granularity
	root.min_lod = lod_min
	root.max_lod = lod_max
	root.lod_auto_switch_enabled = lod_auto_switch
	root.lod2_distance = lod2_distance
	root.lod1_distance = lod1_distance
	root.lod_disable_in_editor = true

	var entry_path := String(output_base).path_join(scene_name + ".tscn")
	var status := _build_import(root, gml_paths, options, transform_type == 0,
			"" if attach else entry_path, progress_bar, progress_label, collision != null and collision.button_pressed, dialog.get_meta("package_options", {}))
	if status == OK and attach:
		var editor := Engine.get_singleton("EditorInterface")
		var target: Node = editor.get_edited_scene_root() if editor else null
		if target:
			target.add_child(root, true)
			root.owner = target
			preload("plateau_portable.gd")._set_owner_recursive(root, target)
			editor.mark_scene_as_unsaved()
		else:
			status = ERR_UNCONFIGURED
			push_warning("Open a scene before importing.")
	if not root.get_parent():
		root.free()
	if status == OK:
		progress_bar.value = 100
		print("[PLATEAU Converter] Imported in ", Time.get_ticks_msec() - start_time, " ms")
	else:
		push_warning("[PLATEAU Converter] Import failed: " + error_string(status))
	_import_finished(dialog, status == OK, progress_label)


## Publish only after the complete hierarchy and all external resources reopen.
static func _build_import(root: PLATEAUInstancedCityModel, paths: Array[String],
		options: PLATEAUMeshExtractOptions, local: bool, entry: String,
		bar: ProgressBar, label: Label, collision: bool, package_options := {}) -> Error:
	var defaults := [options.min_lod,options.max_lod,options.export_appearance]
	var err := OK
	var folder := ""
	if not entry.is_empty():
		folder = entry.get_base_dir().path_join("meshes_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
		if DirAccess.dir_exists_absolute(folder):
			return ERR_ALREADY_EXISTS
		err = DirAccess.make_dir_recursive_absolute(folder)
		if err != OK:
			return err
	var geo := root.get_geo_reference()
	var count := 0
	for i in paths.size():
		var path := paths[i]
		label.text = "Processing " + path.get_file()
		var model := PLATEAUCityModel.new()
		model.log_level = PLATEAUCityModel.LOG_LEVEL_NONE
		if not model.load(ProjectSettings.globalize_path(path)):
			push_warning("Could not load " + path)
			return ERR_FILE_CANT_READ
		if i == 0 and local:
			options.reference_point = model.get_projected_center(geo.zone_id, geo.coordinate_system, geo.unit_scale)
			root.set_reference_point(options.reference_point)
			geo = root.get_geo_reference()
		preload("plateau_tile_writer.gd").apply_options(options, path, package_options, defaults)
		var data := model.extract_meshes(options)
		if data.is_empty():
			return ERR_FILE_MISSING_DEPENDENCIES
		var importer := PLATEAUImporter.new()
		importer.show_only_max_lod = false
		importer.generate_collision = collision
		var branch := importer.import_to_portable_scene(data, path.get_file().get_basename(), geo, options, path)
		importer.free()
		if not branch:
			return ERR_CANT_CREATE
		root.add_child(branch, true)
		var meshes := branch.find_children("*", "MeshInstance3D", true, false)
		if meshes.is_empty():
			return ERR_INVALID_DATA
		for mi in meshes:
			if entry.is_empty():
				count += 1
				continue
			var mesh_path := folder.path_join("%d.res" % count)
			err = ResourceSaver.save(mi.mesh, mesh_path)
			if err != OK:
				return err
			mi.mesh = ResourceLoader.load(mesh_path, "ArrayMesh", ResourceLoader.CACHE_MODE_IGNORE)
			if not mi.mesh:
				return ERR_FILE_CORRUPT
			count += 1
		bar.value = 5 + 85.0 * (i + 1) / paths.size()
	if count == 0:
		return ERR_INVALID_DATA
	label.text = "Verifying scene..."
	root.apply_lod_settings()
	if entry.is_empty():
		return OK
	var pending := folder.path_join("entry.tscn")
	var portable := preload("plateau_portable.gd")
	err = portable.save_scene(root, pending)
	if err != OK:
		return err
	var packed := ResourceLoader.load(pending, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	if not packed:
		return ERR_FILE_CORRUPT
	var restored := packed.instantiate()
	if not restored:
		return ERR_FILE_CORRUPT
	var valid := _mesh_signature(root) == _mesh_signature(restored)
	restored.free()
	if not valid:
		return ERR_FILE_CORRUPT
	return DirAccess.rename_absolute(pending, entry)


static func _mesh_signature(root: Node) -> Array:
	var rows := []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var row := [root.get_path_to(mi), mi.mesh.get_surface_count() if mi.mesh else -1]
		for key in ["gml_id", "city_object_type", "attributes", "city_objects", "plateau_features"]:
			if mi.has_meta(key):
				row.append(mi.get_meta(key))
		rows.append(row)
	return rows


static func _import_finished(dialog: AcceptDialog, success: bool, progress_label: Label) -> void:
	var import_btn: Button = dialog.find_child("ImportButton", true, false)
	if import_btn:
		import_btn.disabled = false

	if success:
		progress_label.text = "Import completed!"
		progress_label.add_theme_color_override("font_color", Color(0.4, 0.8, 0.4))

		# Refresh the FileSystem dock to show new files
		if Engine.is_editor_hint():
			var editor_interface = Engine.get_singleton("EditorInterface")
			if editor_interface:
				editor_interface.get_resource_filesystem().scan()
	else:
		progress_label.text = "Import failed. Check console for details."
		progress_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
