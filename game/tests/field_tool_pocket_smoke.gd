extends "res://tests/street_cast_review.gd"
## Scope and matched real walking camera frames of the existing front vest pockets.
const Painter = preload("res://street/street_wardrobe_painter.gd")
const Wardrobe = preload("res://street/street_wardrobe.gd")
const VIEW := Vector2i(960,540)
const ROUTE := [[[KEY_S],55],[[],25],[[KEY_S,KEY_D],45],[[],30],[[KEY_A],30],[[],20],[[KEY_S],55],[[],30]]
var _census := "--census-only" in OS.get_cmdline_user_args()

func _run() -> void:
	var base := Wardrobe.cloth_tone(Color.WHITE,0,true)
	var old := Painter._paint_torso(base,0,true,true,true,true,true,true,true,true,false)
	var current := Painter._paint_torso(base,0,true)
	var changed := 0
	for y in 96:
		for x in 96:
			if old.get_pixel(x,y)==current.get_pixel(x,y): continue
			if y<38 or y>51 or not ((x>=59 and x<=68) or (x>=74 and x<=85)):
				return _fail("Changed texel outside the front pocket interior")
			changed+=1
	print("FIELD_TOOL_POCKET_CHANGED ",changed)
	if changed!=173:
		return _fail("No new canvas pigment")
	var jackets := [Color("#795445"),Color("#536267"),Color("#735049"),Color("#3a625d"),Color("#585e53")]
	for i in jackets.size():
		var cloth := Wardrobe.cloth_tone(jackets[i],i,false)
		if Painter._paint_torso(cloth,i,false,true,true,true,true,true,true,true,false).get_data()!=Painter._paint_torso(cloth,i,false).get_data():
			return _fail("Unrelated resident atlas changed")
	root.size=VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("The normal Street button lost focus")
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var model: Node3D=walker._avatar
	var camera := root.get_camera_3d()
	var torso:=model.find_child("StreetTorso",true,false) as MeshInstance3D
	if torso==null: return _fail("The surveyor torso is missing")
	var live:=torso.material_override as StandardMaterial3D
	if live==null or live.albedo_texture.get_image().get_data()!=current.get_data():
		return _fail("Live baked vest does not match painter")
	print("GSA_OTA_FIELD_TOOL_POCKET_SCOPE_PASS ",changed)
	var prior:=live.duplicate() as StandardMaterial3D
	prior.albedo_texture=ImageTexture.create_from_image(old)
	var found:={}
	var tick:=0
	RenderingServer.render_loop_enabled=false
	for leg: Array in ROUTE:
		for key: Key in leg[0]: _key(key,true)
		for i in leg[1]:
			await physics_frame
			tick+=1
			var depth:=torso.global_position.distance_to(camera.global_position)
			var incidence: float=(-model._body.global_basis.z.normalized()).dot(model._body.global_position.direction_to(camera.global_position))
			if depth<2.8 or depth>6.0 or incidence<0.40 or not walker.is_on_floor() or not _readable_avatar(walker,camera,model): continue
			if incidence<.80 and incidence>=.75: continue
			var label:="front" if incidence>=.80 else "oblique"
			if found.has(label): continue
			var crop:=Rect2()
			for x: float in [-.25,.25]:
				for y: float in [.80,1.52]:
					for z: float in [-.25,.25]:
						var point:=camera.unproject_position(model.to_global(Vector3(x,y,z)))
						crop=Rect2(point,Vector2.ONE) if crop==Rect2() else crop.expand(point)
			if crop.size.x<24 or crop.size.y<30 or not root.get_visible_rect().grow(-8).encloses(crop): continue
			if _census or _compare(torso,live,prior,Rect2i(crop.grow(6)),label,tick):
				found[label]=[tick,depth,incidence,str(crop)]
			if found.size()==2: break
		for key: Key in leg[0]: _key(key,false)
		if found.size()==2: break
	torso.material_override=live
	RenderingServer.render_loop_enabled=true
	print("GSA_OTA_FIELD_TOOL_POCKET_FRAMING ",JSON.stringify(found))
	unload_current_scene()
	for i in 4: await process_frame
	if found.size()!=2: return _fail("Need two readable walking camera views")
	print("GSA_OTA_FIELD_TOOL_POCKET_FRAMING_PASS 2" if _census else "GSA_OTA_FIELD_TOOL_POCKET_NATIVE_PASS 2")
	quit()

func _readable_avatar(walker: CharacterBody3D,camera: Camera3D,model: Node3D)->bool:
	for p: Vector3 in [Vector3(0,.04,0),Vector3(0,1.72,0)]:
		var point:=model.to_global(p)
		if camera.is_position_behind(point) or not root.get_visible_rect().grow(-15).has_point(camera.unproject_position(point)): return false
	for p: Vector3 in [Vector3(0,.8,0),Vector3(0,1.4,0)]:
		var sight:=PhysicsRayQueryParameters3D.create(camera.global_position,model.to_global(p))
		sight.exclude=[walker.get_rid()]
		if not walker.get_world_3d().direct_space_state.intersect_ray(sight).is_empty(): return false
	return true

func _pixels()->PackedByteArray:
	RenderingServer.force_draw(true,0.0)
	var im:=root.get_texture().get_image()
	return im.get_data() if im!=null and im.get_size()==VIEW else PackedByteArray()

func _compare(torso: MeshInstance3D,live: StandardMaterial3D,prior: StandardMaterial3D,crop: Rect2i,label: String,tick: int)->bool:
	torso.material_override=prior
	var a:=_pixels()
	torso.material_override=live
	var b:=_pixels()
	torso.material_override=prior
	var aa:=_pixels()
	torso.material_override=live
	if a.is_empty() or a.size()!=b.size() or a!=aa: return false
	var count:=0
	var outside:=0
	var channels:=a.size()/(VIEW.x*VIEW.y)
	for i in VIEW.x*VIEW.y:
		var off:=i*channels
		var delta:=maxi(absi(a[off]-b[off]),maxi(absi(a[off+1]-b[off+1]),absi(a[off+2]-b[off+2])))
		if delta>0 and not crop.has_point(Vector2i(i%VIEW.x,i/VIEW.x)): outside+=1
		if delta>=4: count+=1
	print("GSA_OTA_FIELD_TOOL_POCKET_COMPARE ",JSON.stringify([tick,label,count,outside,str(crop)]))
	if outside>0 or count<10: return false
	var folder:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if folder.is_empty(): return false
	for pair in [["before",a],["after",b]]:
		var im:=Image.create_from_data(VIEW.x,VIEW.y,false,Image.FORMAT_RGBA8 if channels==4 else Image.FORMAT_RGB8,pair[1])
		if im.save_png(folder.path_join("field-tool-pocket-"+label+"-"+pair[0]+".png"))!=OK: return false
	return true
