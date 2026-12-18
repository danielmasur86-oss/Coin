extends SceneTree
## Zamienia JSON z build_people.py na zasób Godota (assets/people/people.res).
## Użycie: godot --headless --path . -s res://tools/convert_people.gd -- <people.json>

func _t(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))


func _v3(a: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(a.size() / 3)
	for i in out.size():
		out[i] = Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])
	return out


func _v2(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(a.size() / 2)
	for i in out.size():
		out[i] = Vector2(a[i * 2], a[i * 2 + 1])
	return out


func _col(a: Array) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(a.size() / 4)
	for i in out.size():
		out[i] = Color(a[i * 4], a[i * 4 + 1], a[i * 4 + 2], a[i * 4 + 3])
	return out


func _init() -> void:
	var src: String = OS.get_cmdline_user_args()[0]
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(src))
	var D = load("res://scripts/people_data.gd").new()
	D.bones = PackedStringArray(j["bones"])
	var first: Dictionary = j["variants"].values()[0]
	for sname in first["surfaces"]:
		var s: Dictionary = first["surfaces"][sname]
		D.topo[sname] = {"uv": _v2(s["uv"]), "uv2": _v2(s["uv2"]), "col": _col(s["col"]),
			"bones": PackedInt32Array(s["bones"]), "weights": PackedFloat32Array(s["weights"]), "idx": PackedInt32Array(s["idx"])}
	for vname in j["variants"]:
		var v: Dictionary = j["variants"][vname]
		var rests: Array[Transform3D] = []
		var binds: Array[Transform3D] = []
		for r in v["rests"]:
			rests.append(_t(r))
		for g in v["global"]:
			binds.append(_t(g).affine_inverse())
		var surfs := {}
		for sname in v["surfaces"]:
			var s: Dictionary = v["surfaces"][sname]
			var e := {"pos": _v3(s["pos"]), "nrm": _v3(s["nrm"])}
			if s.has("bones") and sname == "longhair":
				e["bones"] = PackedInt32Array(s["bones"])
				e["weights"] = PackedFloat32Array(s["weights"])
			surfs[sname] = e
		D.variants[vname] = {"rests": rests, "binds": binds, "female": v["female"], "surfaces": surfs}
	# Uproszczone wersje siatek (LOD) liczone raz na wspólnej topologii pierwszego wariantu.
	var v0: Dictionary = D.variants.values()[0]["surfaces"]
	for sname in D.topo:
		var t: Dictionary = D.topo[sname]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v0[sname]["pos"]
		arr[Mesh.ARRAY_NORMAL] = v0[sname]["nrm"]
		arr[Mesh.ARRAY_TEX_UV] = t["uv"]
		arr[Mesh.ARRAY_INDEX] = t["idx"]
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
		im.generate_lods(25, 60, [])
		var lods := {}
		for l in im.get_surface_lod_count(0):
			lods[im.get_surface_lod_size(0, l)] = im.get_surface_lod_indices(0, l)
		t["lods"] = lods
		print(sname, " lods ", lods.size())
	var err := ResourceSaver.save(D, "res://assets/people/people.res", ResourceSaver.FLAG_COMPRESS)
	print("zapis: ", err)
	quit()
