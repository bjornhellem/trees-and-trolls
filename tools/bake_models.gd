extends SceneTree
## Turns the sculpted files into Godot meshes with less detailed versions for further away. Used by bake_models.sh.
func _init() -> void:
	var from := OS.get_cmdline_user_args()[0]
	for f in DirAccess.get_files_at(from):
		if not f.ends_with(".bin"): continue
		var b := FileAccess.get_file_as_bytes(from + "/" + f)
		var n := b.decode_s32(0)
		var ni := b.decode_s32(4)
		var nb := b.decode_s32(8)
		var fl := b.slice(12, 12 + nb * 12).to_float32_array()
		var rest := PackedVector3Array()
		for i in nb: rest.append(Vector3(fl[i * 3], fl[i * 3 + 1], fl[i * 3 + 2]))
		var o := 12 + nb * 12
		var fv := b.slice(o, o + n * 96).to_float32_array()
		var iv := b.slice(o, o + n * 96).to_int32_array()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		var pos := PackedVector3Array(); var nor := PackedVector3Array(); var col := PackedColorArray()
		var uv := PackedVector2Array(); var cus := PackedFloat32Array(); var bones := PackedInt32Array(); var wei := PackedFloat32Array()
		for i in n:
			var k := i * 24
			pos.append(Vector3(fv[k], fv[k + 1], fv[k + 2]))
			nor.append(Vector3(fv[k + 3], fv[k + 4], fv[k + 5]))
			col.append(Color(fv[k + 6], fv[k + 7], fv[k + 8], fv[k + 9]))           # colour, and soft shadow
			uv.append(Vector2(fv[k + 10], fv[k + 11]))                              # glow, and how much the wind moves it
			cus.append_array(PackedFloat32Array([fv[k], fv[k + 1], fv[k + 2], fv[k + 12]]))   # resting place, for the paint; pattern
			bones.append_array(PackedInt32Array([iv[k + 16], iv[k + 17], iv[k + 18], iv[k + 19]]))
			wei.append_array(PackedFloat32Array([fv[k + 20], fv[k + 21], fv[k + 22], fv[k + 23]]))
		a[Mesh.ARRAY_VERTEX] = pos; a[Mesh.ARRAY_NORMAL] = nor; a[Mesh.ARRAY_COLOR] = col; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_CUSTOM0] = cus
		a[Mesh.ARRAY_INDEX] = b.slice(o + n * 96, o + n * 96 + ni * 4).to_int32_array()
		var arm := f.contains("_arm") or f.begins_with("prop_")      # nothing to bend
		if not arm:
			a[Mesh.ARRAY_BONES] = bones; a[Mesh.ARRAY_WEIGHTS] = wei
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, "", Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		if not arm:
			var skel: Array = []
			for i in nb: skel.append(Transform3D())
			im.generate_lods(25, 60, skel)
		elif f.begins_with("prop_"):
			im.generate_lods(25, 60, [])
		var m := im.get_mesh()
		m.set_meta("rest", rest)
		ResourceSaver.save(m, "res://models/" + f.replace(".bin", ".res"), ResourceSaver.FLAG_COMPRESS)
		print(f, "  ", im.get_surface_lod_count(0), " simpler versions")
	quit()
