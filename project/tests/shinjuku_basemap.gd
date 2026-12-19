## Benchmark texture composition with original 256x256 roof JPEGs from Shinjuku.
## Pass the 53394535 building appearance directory and an iteration count after --.
extends SceneTree

const SIDE := 8
const SIZE := 256

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var tiles: Array[PLATEAUVectorTile] = []
	var expected := Image.create_empty(SIDE * SIZE, SIDE * SIZE, false, Image.FORMAT_RGB8)
	for file in DirAccess.get_files_at(args[0]):
		if not file.begins_with("Roof") or file.get_extension().to_lower() != "jpg":
			continue
		var path := args[0].path_join(file)
		var image := Image.load_from_file(path)
		if not image or image.get_size() != Vector2i(SIZE, SIZE):
			continue
		var coord := PLATEAUTileCoordinate.new()
		coord.column = tiles.size() % SIDE
		coord.row = floori(float(tiles.size()) / SIDE)
		var tile := PLATEAUVectorTile.new()
		tile.set_coordinate(coord)
		tile.set_success(true)
		tile.image_path = path
		tiles.append(tile)
		image.convert(Image.FORMAT_RGB8)
		expected.blit_rect(image, Rect2i(0,0,SIZE,SIZE), Vector2i(coord.column,coord.row) * SIZE)
		if tiles.size() == SIDE * SIDE:
			break
	if tiles.size() != SIDE * SIDE:
		push_error("Expected 64 original 256x256 JPEG files")
		quit(1)
		return
	var downloader := PLATEAUVectorTileDownloader.new()
	var reference := expected.get_data()
	var ok := true
	for i in maxi(1, args[1].to_int()):
		for tile in tiles:
			tile.clear_image_cache()
		var start := Time.get_ticks_usec()
		var cold := downloader.create_combined_texture(tiles)
		var cold_us := Time.get_ticks_usec() - start
		start = Time.get_ticks_usec()
		var hot := downloader.create_combined_texture(tiles)
		var hot_us := Time.get_ticks_usec() - start
		for texture in [cold, hot]:
			var image: Image = texture.get_image()
			image.convert(Image.FORMAT_RGB8)
			ok = ok and image.get_data() == reference
		print("sample=", i, " cold_us=", cold_us, " hot_us=", hot_us, " hash=", hash(reference))
		await process_frame
	print("static_peak=", OS.get_static_memory_peak_usage(), " basemap ok=", ok)
	quit(0 if ok else 1)
