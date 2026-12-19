@tool
extends VBoxContainer

signal ready_folder(path: String)
var endpoint := LineEdit.new()
var token := LineEdit.new()
var datasets := OptionButton.new()
var files := ItemList.new()
var status := Label.new()
var request := HTTPRequest.new()
var busy := false
var base := ""

func setup() -> void:
	add_child(request)
	request.timeout = 60
	var settings := HBoxContainer.new()
	add_child(settings)
	endpoint.text = PLATEAUDatasetSource.get_default_server_url()
	endpoint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings.add_child(endpoint)
	token.secret = true
	token.placeholder_text = "Bearer token"
	token.custom_minimum_size.x = 124
	settings.add_child(token)
	var connect_button := Button.new()
	connect_button.text = "List datasets"
	connect_button.pressed.connect(fetch)
	settings.add_child(connect_button)
	datasets.fit_to_longest_item = false
	datasets.item_selected.connect(list_files)
	add_child(datasets)
	files.select_mode = ItemList.SELECT_MULTI
	files.custom_minimum_size.y = 124
	add_child(files)
	var download := Button.new()
	download.text = "Use selected GML files in converter"
	download.pressed.connect(download_selected)
	add_child(download)
	add_child(status)

func get_bytes(url: String) -> PackedByteArray:
	var headers := PackedStringArray()
	if url.begins_with(base+"/"):
		headers = PLATEAUDatasetSource.build_auth_headers(token.text,base == PLATEAUDatasetSource.get_default_server_url().trim_suffix("/") and token.text.is_empty())
	if request.request(url,headers) != OK:
		return PackedByteArray()
	var response: Array = await request.request_completed
	if response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200:
		return PackedByteArray()
	return response[3]

func fetch() -> void:
	if busy:
		return
	busy = true
	base = endpoint.text.strip_edges().trim_suffix("/")
	datasets.clear()
	files.clear()
	status.text = "Loading datasets…"
	var raw := await get_bytes(base+"/sdk/datasets")
	var result = JSON.parse_string(raw.get_string_from_utf8()) if not raw.is_empty() else null
	if result is Dictionary:
		for group in result.get("data",[]):
			for data in group.get("data",[]):
				datasets.add_item(str(group.get("title",""))+" / "+str(data.get("title","")))
				datasets.set_item_metadata(datasets.item_count-1,str(data.id))
	busy = false
	status.text = "No datasets. Check server and token."
	if datasets.item_count:
		await list_files(0)

func list_files(index: int) -> void:
	if busy:
		return
	busy = true
	datasets.disabled = true
	status.text = "Loading file list…"
	files.clear()
	var raw := await get_bytes(base+"/sdk/datasets/"+str(datasets.get_item_metadata(index)).uri_encode()+"/files")
	var result = JSON.parse_string(raw.get_string_from_utf8()) if not raw.is_empty() else null
	if result is Dictionary:
		for package in result:
			if not result[package] is Array:
				continue
			for info in result[package]:
				var url: String = info.get("url","")
				var filename := url.get_slice("?",0).get_file()
				if not filename.is_valid_filename() or filename.get_extension().to_lower() != "gml":
					continue
				files.add_item("%s   %s   LOD%d" % [info.get("code",""),package,int(info.get("maxLod",0))])
				files.set_item_metadata(files.item_count-1,{"url":url,"name":filename})
	datasets.disabled = false
	status.text = "%d GML files" % files.item_count
	busy = false

func download_selected() -> void:
	if busy or not files.is_anything_selected():
		return
	busy = true
	var folder := ProjectSettings.globalize_path("user://plateau/%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	var ok := true
	for i in files.get_selected_items():
		var info: Dictionary = files.get_item_metadata(i)
		var package := str(info.name).get_slice("_",1)
		if not package.is_valid_identifier():
			ok = false
			break
		var path := folder.path_join("udx").path_join(package)
		status.text = "Downloading " + info.name
		var raw := await get_bytes(info.url)
		if raw.is_empty() or DirAccess.make_dir_recursive_absolute(path) != OK:
			ok = false
			break
		var target := FileAccess.open(path.path_join(info.name),FileAccess.WRITE)
		if not target or not target.store_buffer(raw):
			ok = false
			break
		target.close()
	busy = false
	status.text = "Ready for import" if ok else "Download failed. Check the file list and retry."
	if ok:
		ready_folder.emit(folder)
