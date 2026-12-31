extends SceneTree
const H=preload("res://street/street_human.gd")
const F=preload("res://street/street_face.gd")
const E=preload("res://street/street_ear.gd")
const B=preload("res://street/street_head_detail_bank.gd")
func _initialize()->void:
	var a:=B._read(B.PATH)
	if a.size()!=2 or not B._read("res://street/no_head_detail_samples.zst").is_empty():
		push_error("Head bank fallback or layout mismatch")
		quit(1)
		return
	var bad_path := "user://head-detail-bank-corrupt.zst"
	var bad := FileAccess.get_file_as_bytes(B.PATH)
	bad[bad.size() / 2] ^= 1
	var f := FileAccess.open(bad_path, FileAccess.WRITE)
	if f == null:
		push_error("Cannot write head-detail bank corruption fixture")
		quit(2)
		return
	f.store_buffer(bad)
	f.close()
	var rejected := B._read(bad_path).is_empty()
	DirAccess.remove_absolute(bad_path)
	if not rejected:
		push_error("The head-detail bank accepted corrupt bytes")
		quit(1)
		return
	for key in a[0]:
		assert(a[0][key]==E._paired_arrays(key[0],key[1]))
		var mesh:=E.mesh_pair(key[0],key[1])
		assert(mesh.get_surface_count()==1 and not B._ears.has(key))
		var right:=E.mesh_pair(key[0],key[1])
		assert(right!=mesh and right.surface_get_arrays(0)==mesh.surface_get_arrays(0))
	var row:Vector4=H.HEADS[0]
	var skin:=Color("#a67f61")
	var hair:=Color("#392f2b")
	var scalp:PackedVector3Array=F.mesh_and_probe_triangles(row.z,row.w,0,skin)[1]
	assert(a[1][3]==F._fit_nape_samples(scalp,hair,skin))
	var nape:=F.field_nape(scalp,hair,skin)
	assert(B._nape.is_empty() and nape.get_surface_count()==1)
	# Editable palettes and a modified scalp stay on the procedural path.
	scalp[0].z += 0.001
	var custom := F.field_nape(scalp,hair,skin)
	assert(custom!=nape and custom.get_surface_count()==1)
	# The exact default inputs must still reproduce without a bundled row.
	E._ear_surfaces.clear()
	F._nape_samples.clear()
	B._ears.clear()
	B._nape.clear()
	B._checked = true
	for key in a[0]:
		var produced := E.mesh_pair(key[0], key[1])
		assert(E._ear_surfaces[key] == a[0][key] and produced.get_surface_count() == 1)
	var fallback := F.field_nape(a[1][0], hair, skin)
	assert(fallback.surface_get_arrays(0) == nape.surface_get_arrays(0))
	print("GSA_OTA_HEAD_DETAIL_EXACT_PASS 7")
	quit()
