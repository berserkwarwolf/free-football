extends SceneTree
## godot --headless --path . --script arte/empaquetar.gd -- INPUT_DIR
## Turns the raw arrays from jugadores.py into skinned meshes with automatic LODs.

func _initialize() -> void:
	var source := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute("res://models")
	for entry in ["cuerpo","cabeza0","cabeza1","cabeza2","cabeza3","cabeza4","cabeza5"]:
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source.path_join(entry+".json")))
		var data := FileAccess.get_file_as_bytes(source.path_join(entry+".bin"))
		var part := func(key: String) -> PackedByteArray:
			return data.slice(int(info[key][0]),int(info[key][0])+int(info[key][1]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var v: PackedFloat32Array = part.call("v").to_float32_array()
		var n: PackedFloat32Array = part.call("n").to_float32_array()
		var c: PackedFloat32Array = part.call("c").to_float32_array()
		var uv: PackedFloat32Array = part.call("uv").to_float32_array()
		var r: PackedFloat32Array = part.call("r").to_float32_array()
		var count := v.size()/3
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var uvs := PackedVector2Array()
		var regions := PackedVector2Array()
		for i in count:
			points.append(Vector3(v[i*3],v[i*3+1],v[i*3+2]))
			normals.append(Vector3(n[i*3],n[i*3+1],n[i*3+2]).normalized())
			colors.append(Color(c[i*4],c[i*4+1],c[i*4+2],c[i*4+3]))
			uvs.append(Vector2(uv[i*2],uv[i*2+1]))
			regions.append(Vector2(r[i],0))
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = regions
		arrays[Mesh.ARRAY_BONES] = part.call("b").to_int32_array()
		arrays[Mesh.ARRAY_WEIGHTS] = part.call("w").to_float32_array()
		arrays[Mesh.ARRAY_INDEX] = part.call("i").to_int32_array()
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES,arrays)
		importer.generate_lods(60.0,25.0,[])
		var levels := []
		for i in importer.get_surface_lod_count(0):
			levels.append([importer.get_surface_lod_size(0,i),importer.get_surface_lod_indices(0,i).size()/3])
		var mesh := importer.get_mesh()
		if info.has("joints"):
			var joints := PackedVector3Array()
			for j in info.joints:
				joints.append(Vector3(j[0],j[1],j[2]))
			mesh.set_meta("joints",joints)
			print("JOINTS ",joints)
		print(entry," ",count," vértices, niveles ",levels," guardar ",ResourceSaver.save(mesh,"res://models/"+entry+".res",ResourceSaver.FLAG_COMPRESS))
	quit()
