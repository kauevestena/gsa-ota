extends SceneTree
const Walker = preload("res://street/walker.gd")
func _initialize() -> void:
	_run.call_deferred()
func _original(w: Walker, side: int, nominal: Transform3D, target: Transform3D, release: float) -> Transform3D:
	var budget := maxf(0.0, Walker.SUPPORT_DIP_BUDGET - w._cut_dip - 0.001)
	if w._avatar.jog_support_drop(side, target) <= budget or w._avatar.jog_support_drop(side, nominal) > budget:
		return target
	var lo := release
	var hi := 1.0
	for iteration in 8:
		var mid := (lo + hi) * 0.5
		var candidate := w._planted_shoes[side].interpolate_with(nominal, mid)
		if w._avatar.jog_support_drop(side, candidate) > budget:
			lo = mid
		else:
			hi = mid
	return w._planted_shoes[side].interpolate_with(nominal, hi)
func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var w: Walker = current_scene.get_node("Walker")
	var rig := w._avatar._leg_rig.global_transform
	var rng := RandomNumberGenerator.new()
	rng.seed=68019
	var cases:Array=[]
	var searched:=0
	for i in 2048:
		var side:=i%2
		var hip := w._avatar._hips[side].position
		var p:=rig*Transform3D(Basis.from_euler(Vector3(rng.randf(),rng.randf(),rng.randf())),hip+Vector3(rng.randf_range(-.09,.09),rng.randf_range(-.72,-.40),rng.randf_range(-1,1)))
		var n:=rig*Transform3D(Basis.from_euler(Vector3(rng.randf(),rng.randf(),rng.randf())),hip+Vector3(rng.randf_range(-.04,.04),rng.randf_range(-.66,-.45),rng.randf_range(-.18,.18)))
		var release:=rng.randf_range(0.0,.45)
		var target:=p.interpolate_with(n,release)
		var dip:=rng.randf_range(0.0,.055)
		w._cut_dip=dip
		w._planted_shoes[side]=p
		var budget:=maxf(0.0,Walker.SUPPORT_DIP_BUDGET-dip-.001)
		if w._avatar.jog_support_drop(side,target)>budget and w._avatar.jog_support_drop(side,n)<=budget:
			searched+=1
			cases.append([side,p,n,target,release,dip])
		var a:=_original(w,side,n,target,release)
		var b:=w._pace_reachable_release(side,n,target,release)
		if a != b:
			printerr("Release discrepancy ",i);quit(1);return
	if searched<256:printerr("Too few bisections ",searched);quit(1);return
	print("GSA_OTA_PACE_RELEASE_ORIGIN_EXACT_PASS 2048 ",searched)
	if "--bench" in OS.get_cmdline_user_args():
		for rep in 4:
			for fast in [false,true,true,false]:
				var sum:=Vector3.ZERO
				var t:=Time.get_ticks_usec()
				for round in 64:
					for c in cases:
						w._planted_shoes[c[0]]=c[1]
						w._cut_dip=c[5]
						var v:=w._pace_reachable_release(c[0],c[2],c[3],c[4]) if fast else _original(w,c[0],c[2],c[3],c[4])
						sum+=v.origin
				print("PACE_BENCH ",fast," ",Time.get_ticks_usec()-t," ",sum)
	quit()
