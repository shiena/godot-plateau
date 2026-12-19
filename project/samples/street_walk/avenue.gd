extends Node3D

## Street furniture is decorative. The road and building mesh comes from PLATEAU.
const Loop = preload("res://samples/street_walk/block_loop.gd")
const TAUPE := Color("b9b1a0")
const STEEL := Color("2b4248")
const WOOD := Color("99512c")
const PAINT := Color("f5efe3")
const BLUE := Color("126088")
const GREEN := Color("598633")
var rng := RandomNumberGenerator.new()
var batches := {}
var obstacles: Array[Vector2] = []
var planters: Array[AABB] = []
var vehicles: Array[Node3D] = []
var box := BoxMesh.new()
var pole := CylinderMesh.new()
var crown := SphereMesh.new()
var pebble := SphereMesh.new()
var spray := ArrayMesh.new()

func _ready() -> void:
	rng.seed = 53394525
	pole.radial_segments = 9
	pole.rings = 1
	pole.height = 1
	crown.height = 1
	crown.radial_segments = 9
	crown.rings = 5
	pebble.height = 1
	pebble.radial_segments = 5
	pebble.rings = 3
	_make_leaves()
	_road()
	_kiosk(-48, "CAFE", Color("157469"))
	_kiosk(68, "BOOKS", Color("224677"))
	_kiosk(179, "COFFEE", Color("cd532b"))
	for x in range(-77, 238, 12):
		_tree(x, -9.25, 1.0)
		var inner := mini(x + 5, 237)
		_tree(inner, -19.55, 0.84)
		_tree(x, 10.1, 1.07)
		_planter(x, -9.25)
		_planter(inner, -19.55)
		if (x + 77) % 24 == 0:
			_light(x + 4, -8.55, 1)
			_light(x + 4, 9.15, -1)
			_bench(x + 9, -18.72)
		else:
			_bench(x + 4, -9.47)
	for x in range(-76, 237, 4):
		_hedge(x, 0.08, 0.85, 3.8)
	for x in range(-80, 241, 20):
		_tree(x, 18.0, 1.24)
	_block()
	_build_batch()
	_traffic()

func _add(mesh: Mesh, pos: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	if not batches.has(mesh):
		batches[mesh] = []
	batches[mesh].append([Transform3D(basis.scaled_local(size), pos), color])

func _build_batch(parent: Node3D = self) -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.81
	for mesh in batches:
		var data: Array = batches[mesh]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = mesh
		batch.instance_count = data.size()
		for i in data.size():
			batch.set_instance_transform(i, data[i][0])
			batch.set_instance_color(i, data[i][1])
		var node := MultiMeshInstance3D.new()
		node.multimesh = batch
		if mesh == spray:
			var leaves := ShaderMaterial.new()
			leaves.shader = preload("foliage.gdshader")
			node.material_override = leaves
		else:
			node.material_override = material
		parent.add_child(node)
	batches.clear()

func _rod(a: Vector3, b: Vector3, r: float, color: Color) -> void:
	_add(pole, (a + b) * 0.5, Vector3(2*r, a.distance_to(b), 2*r), color,
		Basis(Quaternion(Vector3.UP, a.direction_to(b))))

func _road() -> void:
	for side in [-1, 1]:
		var edge := -7.57 if side < 0 else 8.06
		_add(box, Vector3(79,0.06,edge), Vector3(322,0.135,0.24), TAUPE)
		_add(box, Vector3(79,0.008,edge - 0.39*side), Vector3(321,0.012,0.14), PAINT)
		_add(box, Vector3(79,0.008,1.64*side), Vector3(316,0.012,0.12), Color("ffc147"))
		for x in range(-75,237,8):
			_add(box, Vector3(x,0.008,4.52*side), Vector3(4.2,0.01,0.15), PAINT)
		for x in [-80,239]:
			for stripe in 8:
				_add(box,Vector3(x,0.017,side*(1.72 + stripe*0.78)),Vector3(4,0.02,0.39),PAINT)
	# Tactile guidance strip with longitudinal raised ribs.
	_add(box, Vector3(79,0.123,-14.1), Vector3(317,0.006,0.34), Color("dc9b31"))
	for i in 4:
		_add(box, Vector3(79,0.129,-14.22 + i * 0.08), Vector3(317,0.009,0.035), Color("ffc350"))
	for x in range(-78, 238, 18):
		_add(pole, Vector3(x,0.125,-15.45), Vector3(0.58,0.012,0.58), STEEL)
		_add(pole, Vector3(x,0.133,-15.45), Vector3(0.49,0.01,0.49), Color("536369"))

func _block() -> void:
	for crossing: Rect2 in Loop.CROSSINGS:
		var across := crossing.size.x > crossing.size.y
		var center := crossing.get_center()
		var size := crossing.size
		var span := maxf(size.x, size.y)
		var stripes := floori(span / 0.82)
		var origin := Vector3(center.x, 0.06, center.y)
		_add(box, origin, Vector3(size.x, 0.122, size.y), Color("484c52"))
		for i in stripes:
			var along := (i - (stripes - 1) * 0.5) * 0.82
			var offset := Vector3(along, 0.062, 0) if across else Vector3(0, 0.062, along)
			var paint := Vector3(0.42, 0.002, 3.12) if across else Vector3(3.12, 0.002, 0.42)
			_add(box, origin + offset, paint, PAINT)
		for side in [-1, 1]:
			var delta: float = (span / 2.0 + 0.36) * side
			var tile := Vector3(delta, 0.064, 0) if across else Vector3(0, 0.064, delta)
			var pad := Vector3(0.42, 0.008, 2.9) if across else Vector3(2.9, 0.008, 0.42)
			_add(box, origin + tile, pad, Color("f4ac36"))
	# Dress the three additional streets with the same batched props as the avenue.
	for z in range(-158, -24, 12):
		if absf(z + 72.6) > 7 and absf(z + 129.6) > 7:
			_tree(247.0, z, 0.86)
		_tree(-103.25, z, 1.06)
		_tree(270.0, z, 1.12)
		_tree(-134.0, z, 1.15)
	for x in range(-88, 231, 12):
		if absf(x + 47) < 18 or (x > 109 and x < 151):
			continue
		_tree(x, -179.3, 0.91)
		_tree(x + 3, -201.2, 1.15)
		if (x + 88) % 24 == 0:
			_light(x + 4, -179.55, -1)
			_bench(x + 7, -175.8)
	for x in [-169, 298]:
		for z in range(-196, -20, 16):
			_tree(x, z, 1.45)
	for z in range(-158, -24, 8):
		for x in [-126, -111, 252, 264]:
			_add(box, Vector3(x, 0.008, z), Vector3(0.14, 0.01, 3.8), PAINT)
	for x in range(-94, 239, 8):
		for z in [-184.6, -195.2]:
			_add(box, Vector3(x, 0.008, z), Vector3(3.8, 0.01, 0.14), PAINT)
	# Support the elevated solids on either side of the passage.
	for z in [-171.0, -208.0]:
		for x in [-49, -44.6]:
			_add(box, Vector3(x, 3.3, z), Vector3(1.6, 6.6, 2.4), TAUPE)
			_add(box, Vector3(x, 6.16, z), Vector3(3.1, 0.9, 3.1), STEEL)
	for x in [-54.0, -46.8, -39.0]:
		_add(box, Vector3(x, 6.5, -189.9), Vector3(0.44, 0.21, 26.5), STEEL)
		for z in range(-201, -174, 5):
			_add(box, Vector3(x, 6.37, z), Vector3(0.34, 0.08, 2.4), PAINT)

func _tree(x: float, z: float, size: float) -> void:
	var foot := Vector3(x,0.12,z)
	obstacles.append(Vector2(x,z))
	var height := rng.randf_range(5.4, 7.6) * size
	var bark := Color("77543d").darkened(rng.randf_range(0, 0.25))
	var fork := foot + Vector3(rng.randf_range(-0.21, 0.21), height * 0.43, 0)
	_rod(foot, fork, 0.19 * size, bark)
	var hue := rng.randf_range(0.19, 0.33)
	for i in 9:
		var angle := i * 2.4
		var spread := Vector3(cos(angle),0,sin(angle)) * (1.85 - i * 0.15) * size
		var tip := foot + spread + Vector3.UP * (height + (i - 5) * 0.27)
		var joint := fork.lerp(tip, 0.54) + spread * 0.24
		_rod(fork, joint, (0.067 + i * 0.004) * size, bark)
		_rod(joint, tip, 0.048 * size, bark)
		var tint := Color.from_hsv(hue + rng.randf_range(-0.025,0.025),0.69,0.44 + i * 0.043)
		_add(crown, tip, Vector3(2.25,2.14,2.28)*size, tint.darkened(0.22))
		for j in 18:
			var off := Vector3(rng.randf_range(-1,1),rng.randf_range(-1,1),rng.randf_range(-1,1)).normalized()
			var leafy := tint.lightened(maxf(0, off.y)*0.12).darkened(maxf(-off.y,0)*0.2)
			var extent := Vector3(1.35,1.12,1.55)*rng.randf_range(0.57,1.0)*size
			_add(spray,tip + off*1.1*size,extent,leafy,Basis(Vector3.UP,angle + j))

func _hedge(x: float, z: float, y: float, length: float) -> void:
	for i in 14:
		var color := Color.from_hsv(rng.randf_range(0.22,0.31),0.7,rng.randf_range(0.40,0.66))
		var p := Vector3(x + length * (i/13.0 - 0.5), y + rng.randf_range(-0.07,0.08),z + rng.randf_range(-0.24,0.24))
		_add(pebble, p, Vector3(0.68,0.62,0.78), color)
		_add(spray, p, Vector3(0.82,0.7,0.91), color.lightened(0.08))

func _planter(x: float, z: float) -> void:
	planters.append(AABB(Vector3(x - 2.55, 0, z - 1.05), Vector3(5.1, 1.3, 2.1)))
	_add(box, Vector3(x,0.29,z), Vector3(4.5,0.34,1.36), Color("999489"))
	_add(box, Vector3(x,0.47,z), Vector3(4.58,0.1,1.44), TAUPE)
	_add(box, Vector3(x,0.525,z), Vector3(4.3,0.04,1.24), Color("493829"))
	_hedge(x,z,0.72,3.9)
	for i in 25:
		var p := Vector3(x + rng.randf_range(-2.0,2.0),rng.randf_range(0.79,0.97),z + rng.randf_range(-0.39,0.39))
		_add(spray, p - Vector3.UP*0.14, Vector3(0.34,0.38,0.34), GREEN)
		_add(pebble,p,Vector3(0.13,0.12,0.13),Color("f16672") if i % 2 else Color("fff0cd"))

func _bench(x: float, z: float) -> void:
	var back := -1 if z < -14 else 1
	for s in [-1,1]:
		_add(box, Vector3(x+s*0.74,0.35,z),Vector3(0.08,0.46,0.56),STEEL)
		_add(box, Vector3(x+s*0.74,0.77,z+back*0.26),Vector3(0.07,0.72,0.07),STEEL)
	for i in 5:
		_add(box, Vector3(x,0.59,z + i*0.115 - 0.23), Vector3(2,0.066,0.107),WOOD)
	for i in 3:
		_add(box, Vector3(x,0.80 + i*0.125,z + back*0.22),Vector3(2,0.11,0.056),WOOD)

func _light(x: float, z: float, side: int) -> void:
	var head := Vector3(x,6.35,z)
	obstacles.append(Vector2(x,z))
	_rod(Vector3(x,0,z),head,0.074,STEEL)
	_rod(Vector3(x,0,z),Vector3(x,0.8,z),0.14,STEEL)
	_rod(head,head+Vector3(0,0.52,1.72*side),0.053,STEEL)
	_add(box,head+Vector3(0,0.52,1.9*side),Vector3(0.42,0.13,1.03),STEEL)
	_add(box,head+Vector3(0,0.435,1.9*side),Vector3(0.34,0.05,0.94),PAINT)
	_add(box,head+Vector3(0,-1.94,-0.56*side),Vector3(0.035,1.92,0.78),BLUE)
	_add(box,head+Vector3(0,-2.73,-0.56*side),Vector3(0.044,0.11,0.78),Color("ffba52"))
	_add(pole,head+Vector3(0,-1.64,-0.56*side),Vector3(0.48,0.05,0.48),PAINT,Basis(Vector3.BACK,PI*0.5))

func _make_leaves() -> void:
	# Use one irregular cluster for both tree crowns and low hedges.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 42:
		var axis := Vector3(rng.randf_range(-1,1),rng.randf_range(-1,1),rng.randf_range(-1,1)).normalized()
		var base := axis * rng.randf_range(0.18,0.38)
		var right := axis.cross(Vector3.UP).normalized().rotated(axis, i * 2.4) * 0.16
		var normal := (axis + Vector3.UP * 0.36).normalized()
		for p in [base - right, base + right, axis * rng.randf_range(0.46,0.74)]:
			surface.set_normal(normal)
			surface.add_vertex(p)
	surface.commit(spray)

func _kiosk(x: float, title: String, accent: Color) -> void:
	var center := Vector3(x,0,-24.2)
	_add(box,center+Vector3.UP*1.68,Vector3(9,3.4,4.3),Color("463c35"))
	_add(box,center+Vector3(0,1.55,2.18),Vector3(8.8,2.7,0.12),Color("20353c"))
	_add(box,center+Vector3(0,0.48,2.24),Vector3(8.9,0.96,0.12),WOOD)
	_add(box,center+Vector3(0,1.0,2.48),Vector3(9,0.1,0.69),TAUPE)
	for i in range(-4,5):
		_add(box,center+Vector3(i,1.85,2.26),Vector3(0.06,1.7,0.065),STEEL)
		for y in [1.37,1.87]:
			var tone := [PAINT, Color("ffbe5f"), accent][(i+5)%3] as Color
			_add(box,center+Vector3(i+0.24,y,2.26),Vector3(0.29,0.15,0.1),tone)
	for i in 21:
		var color := accent if i%3 else Color("ffeecf")
		_add(box,center+Vector3((i-10)*0.45,2.91,2.73),Vector3(0.45,0.1,1.38),color,Basis(Vector3.RIGHT,0.30))
		_add(box,center+Vector3((i-10)*0.45,2.61,3.37),Vector3(0.45,0.24,0.075),color)
	_add(box,center+Vector3(0,3.42,0),Vector3(9.6,0.23,4.8),accent)
	_add(box,center+Vector3(0,3.88,1.61),Vector3(5.2,1.1,0.21),STEEL)
	for side in [-1,1]:
		_add(box,center+Vector3(side*4.5,2.07,0),Vector3(0.13,0.84,3.3),accent)
		_sign(center+Vector3(side*4.58,2.07,0),title,side*PI/2.0,0.008)
	_sign(center+Vector3(0,3.88,1.73),title,0,0.013)
	for dx in [-7,7]:
		var p := center + Vector3(dx,0,2.3)
		_rod(p, p+Vector3.UP*2.55, 0.035, STEEL)
		_add(pole,p+Vector3.UP*0.78,Vector3(1.18,0.08,1.18),WOOD)
		_add(crown,p+Vector3.UP*2.46,Vector3(3.3,0.62,3.3),accent)
		for side in [-1,1]:
			var q: Vector3 = p + Vector3.RIGHT * side * 0.89
			_rod(q,q+Vector3.UP*0.43,0.085,STEEL)
			_add(pole,q+Vector3.UP*0.43,Vector3(0.53,0.09,0.53),WOOD)

func _sign(pos: Vector3, title: String, angle: float, pixel: float) -> void:
	var label := Label3D.new()
	label.text = title
	label.position = pos
	label.rotation.y = angle
	label.pixel_size = pixel
	label.font_size = 66
	label.outline_size = 0
	label.modulate = PAINT
	add_child(label)

# Intersect the camera boom with the trunks and posts in the XZ plane.
func clearance(start: Vector3, end: Vector3) -> float:
	var offset := end - start
	var delta := Vector2(offset.x,offset.z)
	var direction := delta.normalized()
	var distance := delta.length()
	for point in obstacles:
		var relative := point - Vector2(start.x,start.z)
		var along := relative.dot(direction)
		if along <= 0 or along > distance + 0.55:
			continue
		var across := absf(relative.cross(direction))
		if across < 0.55:
			distance = minf(distance,along - sqrt(0.55 * 0.55 - across * across))
	# At low angles the camera can pass through a hedge even when it misses the trunk.
	if end.y < 1.3:
		for planter in planters:
			var hit = planter.intersects_segment(start, end)
			if hit != null:
				distance = minf(distance, Vector2(hit.x - start.x, hit.z - start.z).length())
	return clampf(distance / delta.length(), 0.0, 1.0)

func _traffic() -> void:
	var colors := [Color("e5edea"),Color("173646"),Color("f7a735"),Color("8d4044")]
	for i in 12:
		var vehicle := Node3D.new()
		var side := 1 if i % 2 else -1
		var lane := -5.76 if side == 1 else 5.76
		vehicle.position = Vector3(-67 + floori(i * 0.5)*56 + side*12, 0, lane)
		vehicle.rotation.y = 0.0 if side == 1 else PI
		add_child(vehicle)
		vehicles.append(vehicle)
		var color: Color = colors[i % colors.size()]
		_add(box,Vector3(0,0.58,0),Vector3(4.1,0.72,1.72),color)
		_add(box,Vector3(-0.21,1.18,0),Vector3(2.35,0.56,1.53),Color("213342"))
		_add(box,Vector3(-0.21,1.48,0),Vector3(2.36,0.09,1.54),color)
		if i%4 == 2:
			_add(box,Vector3(0,1.63,0),Vector3(0.35,0.17,0.48),PAINT)
		for s in [-1,1]:
			_add(box,Vector3(-0.13,1.19,s*0.77),Vector3(0.09,0.57,0.03),color)
			_add(box,Vector3(2.06,0.71,s*0.57),Vector3(0.04,0.19,0.48),PAINT)
			_add(box,Vector3(-2.06,0.72,s*0.58),Vector3(0.035,0.24,0.49),Color("e33128"))
			for wheel in [-1,1]:
				var hub := Vector3(wheel*1.36,0.34,0)
				_rod(hub + Vector3.BACK * s * 0.72, hub + Vector3.BACK * s * 0.91, 0.34, Color("19212c"))
				_rod(hub + Vector3.BACK * s * 0.91, hub + Vector3.BACK * s * 0.92, 0.21, TAUPE)
		_build_batch(vehicle)

func _process(delta: float) -> void:
	for vehicle in vehicles:
		var direction := 1.0 if vehicle.position.z < 0 else -1.0
		vehicle.position.x = wrapf(vehicle.position.x + direction * delta * 7.4, -89.0, 247.0)
		var x := vehicle.position.x
		vehicle.visible = x > -85.0 and x < 243.0
