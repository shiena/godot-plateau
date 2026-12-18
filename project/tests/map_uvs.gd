extends SceneTree

func _init() -> void:
	var geo := PLATEAUGeoReference.new()
	geo.zone_id = 9
	geo.reference_point = geo.project(Vector3(35,139,0))
	var points := PackedVector3Array()
	var shift := Vector3(10, 0, -8)
	for p in [Vector3(36,138,0),Vector3(36,140,0),Vector3(34,138,0),Vector3(34,140,0),Vector3(35,139,0)]:
		points.append(geo.project(p)-shift)
	var t := Transform3D(Basis.IDENTITY, shift)
	var uv := geo.map_uvs(points,t,34,138,36,140)
	var ok := true
	var photo := Image.create(257,257,false,Image.FORMAT_RGB8)
	for row in 257:
		photo.fill_rect(Rect2i(0,row,257,1),Color(float(row)/256,0,0))
	var expected := [Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE,Vector2(0.5,0.5030557)]
	for i in points.size():
		ok = ok and uv[i].distance_to(expected[i]) < 0.00001
		ok = ok and absf(photo.get_pixelv(Vector2i((uv[i]*256).round())).r - expected[i].y) < 0.005
	var left := geo.map_uvs(points,t,34,138,36,139)
	var right := geo.map_uvs(points,t,34,139,36,140)
	ok = ok and (left[4]-Vector2.RIGHT).distance_to(right[4]) < 0.00001
	print("UV=", uv, " ok=",ok)
	quit(0 if ok else 1)
