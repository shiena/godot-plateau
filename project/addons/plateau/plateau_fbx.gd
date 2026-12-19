@tool
extends RefCounted

# ASCII FBX 7.4. Bake transforms and use one model per material surface.
const Adjust = preload("plateau_adjust.gd")
var connections := PackedStringArray()
var serial := 100
var file: FileAccess

func array(label: String, values: PackedStringArray) -> void:
	file.store_line("%s: *%d {\n a: %s\n}" % [label,values.size(),",".join(values)])

func vector(values: PackedStringArray, point: Vector3) -> void:
	values.append(str(point.x))
	values.append(str(point.y))
	values.append(str(point.z))

func surface(mesh: ArrayMesh, s: int, label: String, transform: Transform3D, material: Material) -> Error:
	var arrays := mesh.surface_get_arrays(s)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices := Adjust.indices(arrays)
	var xyz := PackedStringArray()
	var normals := PackedStringArray()
	var uv := PackedStringArray()
	var uv2 := PackedStringArray()
	var polygons := PackedStringArray()
	var normal_transform := transform.basis.inverse().transposed()
	for i in points.size():
		vector(xyz,transform*points[i])
		if arrays[Mesh.ARRAY_NORMAL] != null:
			vector(normals,(normal_transform*arrays[Mesh.ARRAY_NORMAL][i]).normalized())
		for channel in [Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
			if arrays[channel] == null:
				continue
			var p: Vector2 = arrays[channel][i]
			var coords := uv if channel == Mesh.ARRAY_TEX_UV else uv2
			coords.append(str(p.x))
			coords.append(str(1.0-p.y if channel == Mesh.ARRAY_TEX_UV else p.y))
	var reverse := transform.basis.determinant() > 0
	for i in range(0,indices.size(),3):
		polygons.append(str(indices[i]))
		polygons.append(str(indices[i+2 if reverse else i+1]))
		polygons.append(str(-indices[i+1 if reverse else i+2]-1))
	serial += 10
	var id := serial
	var title := label.validate_node_name().replace('"','_').replace("\n","_").replace("\r","_")
	file.store_line('Geometry: %d, "Geometry::%s", "Mesh" {' % [id,title])
	array("Vertices",xyz)
	array("PolygonVertexIndex",polygons)
	if not normals.is_empty():
		layer("Normal",0,"Normals",normals)
	if not uv.is_empty():
		layer("UV",0,"UV",uv)
	if not uv2.is_empty():
		layer("UV",1,"UV",uv2)
	file.store_line('LayerElementMaterial: 0 {\n MappingInformationType: "AllSame"\n ReferenceInformationType: "IndexToDirect"\n Materials: *1 { a: 0 }\n}')
	file.store_line("Layer: 0 {\n Version: 100")
	for key in ["Material","Normal","UV"]:
		if (key == "Normal" and normals.is_empty()) or (key == "UV" and uv.is_empty()):
			continue
		file.store_line('LayerElement: {\n Type: "LayerElement%s"\n TypedIndex: 0\n}'%key)
	file.store_line("}")
	if not uv2.is_empty():
		file.store_line('Layer: 1 {\n Version: 100\n LayerElement: {\n Type: "LayerElementUV"\n TypedIndex: 1\n}\n}')
	file.store_line("}")
	file.store_line('Model: %d, "Model::%s", "Mesh" {\n Version: 232\n Shading: T\n}' % [id+1,title])
	var color := Color.WHITE
	if material is StandardMaterial3D:
		color = material.albedo_color
	file.store_line('Material: %d, "Material::%s", "" {\n ShadingModel: "phong"\n Properties70: {\n P: "DiffuseColor", "Color", "", "A", %s,%s,%s\n }\n}' % [id+2,title,color.r,color.g,color.b])
	connections.append('C: "OO",%d,%d'%[id,id+1])
	connections.append('C: "OO",%d,0'%(id+1))
	connections.append('C: "OO",%d,%d'%[id+2,id+1])
	if material is StandardMaterial3D and material.albedo_texture and not uv.is_empty():
		var image: Image = material.albedo_texture.get_image()
		var name := file.get_path().get_basename().get_file()+"_%d.png"%id
		if not image or (image.is_compressed() and image.decompress() != OK) or image.save_png(file.get_path().get_base_dir().path_join(name)) != OK:
			return ERR_FILE_CANT_WRITE
		file.store_line('Video: %d, "Video::%s", "Clip" {\n FileName: "%s"\n RelativeFilename: "%s"\n}' % [id+3,title,name,name])
		file.store_line('Texture: %d, "Texture::%s", "" {\n Type: "TextureVideoClip"\n FileName: "%s"\n RelativeFilename: "%s"\n}' % [id+4,title,name,name])
		connections.append('C: "OO",%d,%d'%[id+3,id+4])
		connections.append('C: "OP",%d,%d,"DiffuseColor"'%[id+4,id+2])
	return file.get_error()

func layer(type: String, index: int, label: String, values: PackedStringArray) -> void:
	file.store_line('LayerElement%s: %d {\n Version: 101\n Name: "%s%d"\n MappingInformationType: "ByVertice"\n ReferenceInformationType: "Direct"' % [type,index,label,index])
	array(label,values)
	file.store_line("}")

func save(items: Array, path: String) -> Error:
	if items.is_empty():
		return ERR_INVALID_PARAMETER
	file = FileAccess.open(path,FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	connections.clear()
	file.store_line('; FBX 7.4.0 project file\nFBXHeaderExtension: {\n FBXHeaderVersion: 1003\n FBXVersion: 7400\n}')
	file.store_line('GlobalSettings: {\n Version: 1000\n Properties70: {\n P: "UnitScaleFactor", "double", "Number", "",100\n P: "UpAxis", "int", "Integer", "",1\n }\n}\nObjects: {')
	for item in items:
		var mesh: ArrayMesh = item.mesh
		if not mesh:
			continue
		var scene := item is MeshInstance3D
		var transform: Transform3D = item.global_transform if scene else item.transform
		var id: String = Adjust.Portable.get_gml_id(item) if scene else item.gml_id
		for s in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var mat: Material = item.get_active_material(s) if scene else mesh.surface_get_material(s)
			var err := surface(mesh,s,str(item.name) if id.is_empty() else id,transform,mat)
			if err != OK:
				file.close()
				return err
	file.store_line("}\nConnections: {\n"+"\n".join(connections)+"\n}")
	file.flush()
	var err := file.get_error()
	file.close()
	return ERR_INVALID_DATA if connections.is_empty() else err
