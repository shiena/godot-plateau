## Rebuild the offline demo mesh from the Shinjuku 2023 udx directory.
extends SceneTree

const Codes = preload("res://addons/plateau/localization/plateau_codelist.gd")

const CELL := "53394525"
const AVENUE := "tran_59a02779-1467-4782-b9b9-420572c4604b"
const NAMES := ["Road", "Paving", "Median", "Buildings"]
const OUTPUT := "res://samples/street_walk/shinjuku.res"

# These three solids cross Route 3 above the street. Preserve their vertical
# separation from the first government building's ground in this flat scene.
const STREET_BASE := 34.63
const OVERHEAD := [
	"bldg_5da56097-5f78-481b-bcb6-a50a2d6aaad1",
	"bldg_45b5ce7d-13c7-4af9-bf5f-a0bb5d7ddbd0",
	"bldg_48ac9ff7-9deb-47dd-b092-f95946ceefc2",
]

var surfaces: Array[SurfaceTool] = []
var counts := [0, 0, 0, 0]
var route_found := false
var city_objects := {}
var records := {}
var landmarks := {}
const FIELDS := ["gml:name", "xAL:LocalityName", "bldg:usage", "bldg:measuredheight", "bldg:storeysaboveground"]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	for label in NAMES:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces.append(surface)
	var geo := PLATEAUGeoReference.new()
	geo.zone_id = 9
	var options := PLATEAUMeshExtractOptions.new()
	options.reference_point = geo.project(Vector3(35.68944, 139.692, 0))
	options.coordinate_zone_id = 9
	options.mesh_granularity = 1
	options.export_appearance = false
	for kind in ["tran", "bldg"]:
		var city := PLATEAUCityModel.new()
		var source := args[0].path_join(kind).path_join("%s_%s_6697_op.gml" % [CELL, kind])
		if not city.load(source):
			quit(1)
			return
		options.min_lod = 2 if kind == "tran" else 1
		options.max_lod = options.min_lod
		for part in city.extract_meshes(options):
			_collect(part, Transform3D.IDENTITY, kind == "bldg")
	if 0 in counts or not route_found:
		push_error("Expected the 2023 road, pavement, median and building geometry.")
		quit(1)
		return
	var mesh := ArrayMesh.new()
	for i in surfaces.size():
		surfaces[i].generate_normals()
		surfaces[i].index()
		surfaces[i].commit(mesh)
		mesh.surface_set_name(i, NAMES[i])
	mesh.set_meta("avenue_id", AVENUE)
	mesh.set_meta("city_objects", city_objects)
	mesh.set_meta("plateau_features", records)
	mesh.set_meta("landmarks", landmarks)
	print("Street features=", records.size(), " landmarks=", landmarks.size())
	var err := ResourceSaver.save(mesh, OUTPUT, ResourceSaver.FLAG_COMPRESS)
	print("Shinjuku triangles=", counts, " saved=", err == OK)
	quit(0 if err == OK else 1)

func _collect(part: PLATEAUMeshData, parent: Transform3D, building: bool) -> void:
	var local := parent * part.transform
	for child in part.get_children():
		_collect(child, local, building)
	if not part.mesh:
		return
	var ids := part.get_city_object_index_map()
	# Secondary medians pass beneath the walkways at flattened grade separations.
	var median_height := 0.16 if part.gml_id == AVENUE else 0.10
	var features := part.get_features()
	var seed_color := Color(float(hash(part.gml_id) % 251) / 250.0, 0, 0)
	var ground := (local * part.mesh.get_aabb()).position.y
	if building and part.gml_id in OVERHEAD:
		ground = STREET_BASE
	var feature_index := city_objects.size()
	var included := false
	var named := building and part.attributes.has("gml:name")
	var footprint := PackedVector2Array()
	# Align the avenue with local X. The 2D road layer has no elevation.
	var frame := Transform3D(Basis(Vector3.UP, atan(0.198)), Vector3.ZERO)
	frame = frame.translated_local(Vector3(0, -ground, -115))
	for i in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(i)
		var vertices: PackedVector3Array = (frame * local) * arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var uv = arrays[Mesh.ARRAY_TEX_UV2]
		for face in range(0, indices.size(), 3):
			var first := indices[face]
			var point := vertices[first]
			if absf(point.x - 80.0) > 480 or absf(point.z) > 320:
				continue
			var surface := 3
			if not building:
				var key := Vector2i(uv[first].round())
				var id: String = ids.get(key, part.gml_id)
				var kind: String = features.get(id, {}).get("attributes", {}).get("tran:function", "")
				surface = 1 if kind == "歩道部" else (2 if kind == "島" else 0)
				if surface == 1 and ids.get(Vector2i(key.x, -1), part.gml_id) == AVENUE:
					route_found = true
			for j in 3:
				var vertex := vertices[indices[face + j]]
				if not building:
					vertex.y = [0.0, 0.12, median_height][surface]
				if named:
					footprint.append(Vector2(vertex.x, vertex.z))
				surfaces[surface].set_uv2(Vector2(feature_index, -1))
				surfaces[surface].set_smooth_group(-1)
				surfaces[surface].set_color(seed_color)
				surfaces[surface].add_vertex(vertex)
			counts[surface] += 1
			included = true
	if not included:
		return
	city_objects[Vector2i(feature_index, -1)] = part.gml_id
	var fields := {}
	for key in FIELDS:
		if part.attributes.has(key):
			fields[key] = part.attributes[key]
	if fields.has("bldg:usage"):
		fields["plateau:codes"] = Codes.codes_for(part.attributes, "bldg:usage")
	records[part.gml_id] = {"attributes": fields, "city_object_type": part.city_object_type}
	if named:
		landmarks[part.gml_id] = Geometry2D.convex_hull(footprint)
