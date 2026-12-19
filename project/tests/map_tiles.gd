extends SceneTree

func _tile(x: int, file: String) -> PLATEAUVectorTile:
	var coord := PLATEAUTileCoordinate.new()
	coord.column = x
	coord.row = 10
	var tile := PLATEAUVectorTile.new()
	tile.set_coordinate(coord)
	tile.set_success(not file.is_empty())
	tile.image_path = file
	return tile

func _init() -> void:
	var downloader := PLATEAUVectorTileDownloader.new()
	var rgb := Image.create_empty(4, 4, false, Image.FORMAT_RGB8)
	var rgba := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	rgb.fill(Color.RED)
	rgba.fill(Color.BLUE)
	var prefix := "user://plateau-map-%d-" % OS.get_process_id()
	var a := _tile(10, prefix + "a.png")
	var b := _tile(10, prefix + "b.png")
	var c := _tile(12, prefix + "b.png")
	var ok := rgb.save_png(a.image_path) == OK and rgba.save_png(b.image_path) == OK
	var tiles: Array[PLATEAUVectorTile] = []
	ok = ok and downloader.create_combined_texture(tiles) == null
	tiles.append(a)
	var single := downloader.create_combined_texture(tiles)
	ok = ok and single != null and single.get_width() == 4
	a.clear_image_cache()
	# The final placement of a must cover b without racing the first load.
	tiles.append_array([b, c, a, null, PLATEAUVectorTile.new(), _tile(13, "")])
	var texture := downloader.create_combined_texture(tiles)
	ok = ok and texture != null and texture.get_size() == Vector2(16, 4)
	ok = ok and b.load_image().get_format() == Image.FORMAT_RGBA8
	if ok and DisplayServer.get_name() != "headless":
		var combined := texture.get_image()
		ok = combined.get_pixel(0,0) == Color.RED and combined.get_pixel(8,0) == Color.BLUE
		for x in [4,12]:
			var pixel := combined.get_pixel(x,0)
			ok = ok and absf(pixel.r - 0.5) < 0.005 and pixel.r == pixel.g and pixel.g == pixel.b
	DirAccess.remove_absolute(ProjectSettings.globalize_path(a.image_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(b.image_path))
	print("map tiles ok=", ok)
	quit(0 if ok else 1)
