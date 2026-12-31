extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
const Stream=preload("res://city/sector_stream.gd")
const SurveyCar=preload("res://street/survey_car.gd")
var _keys:Dictionary={}
var _elapsed:Dictionary={"steady":[],"refresh":[],"load":[],"evict":[],"both":[]}
var _loads:=0
var _evictions:=0
var _distance:=0.0
var _max_active:=0
var _max_wanted:=0
var _max_buildings:=0
func _initialize()->void:
	_run.call_deferred()
func key(k:Key,on:bool)->void:
	if _keys.get(k,false)==on:return
	_keys[k]=on
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()
func fail(text:String)->void:
	push_error(text);quit(1)
func road(car:SurveyCar,city:Node)->bool:
	var e:=Layout.to_enu(car.position)
	for r in city._roads:
		if Layout.in_bounds(e[0],e[1],r.bounds):return true
	return false
func tick(city:Node)->void:
	var before:Array=city._sector_nodes.keys()
	var stamp:=Time.get_ticks_usec()
	await physics_frame
	var dt:=Time.get_ticks_usec()-stamp
	var active:Array=city._sector_nodes.keys()
	var l:=0
	var u:=0
	for c in active:
		if not before.has(c):l+=1
	for c in before:
		if not active.has(c):u+=1
	_loads+=l;_evictions+=u
	_max_active=maxi(_max_active,active.size());_max_wanted=maxi(_max_wanted,city._wanted.size())
	var category:="both" if l>0 and u>0 else ("load" if l>0 else ("evict" if u>0 else ("refresh" if city._stream_counter==0 else "steady")))
	_elapsed[category].append(dt)
	if l>0 or u>0:
		var count:=0
		for node in city._sector_nodes.values():count+=node.get_child_count()
		_max_buildings=maxi(_max_buildings,count)
func drive(car:SurveyCar,city:Node,target:Vector2)->bool:
	for i in 2500:
		var offset:=target-Vector2(car.position.x,car.position.z)
		if offset.length_squared()<1.0:return true
		var heading:=atan2(-offset.x,-offset.y)
		var error:=angle_difference(car.rotation.y,heading)
		key(KEY_A,error>.04);key(KEY_D,error<-.04)
		var speed:=minf(clampf(offset.length()*1.1,1.5,9.0),3.0 if absf(error)>.14 else 9.0)
		key(KEY_W,car.speed<speed);key(KEY_SPACE,car.speed>speed+.55)
		var last:=car.position
		await tick(city)
		_distance+=Vector2(car.position.x-last.x,car.position.z-last.z).length()
		if not road(car,city) or absf(car.position.y-.62)>.12 or not car.occupied:
			print("Invalid route pose ",car.position);return false
	print("Could not reach ",target," from ",car.position);return false
func stats(a:Array)->Dictionary:
	if a.is_empty():return {"count":0}
	a.sort()
	return {"count":a.size(),"p50_us":a[floori((a.size()-1)*.50)],"p95_us":a[floori((a.size()-1)*.95)],"p99_us":a[floori((a.size()-1)*.99)],"max_us":a[-1]}
func _run()->void:
	var sandbox:=OS.get_environment("GSA_OTA_CITY_TEST_DATA")
	if sandbox.is_empty() or sandbox!=OS.get_environment("XDG_DATA_HOME") or not FileAccess.file_exists(sandbox.path_join(".ota-city-test-marker")):
		fail("Verifier requires isolated user data");return
	var sentinel:="user://dense-city-save-witness.json"
	var f:=FileAccess.open(sentinel,FileAccess.WRITE)
	if f==null:fail("Cannot create disposable witness");return
	f.store_string('{"prior":"untouched","dense":true}');f.close()
	var fingerprint:=FileAccess.get_sha256(sentinel)
	# Only the test's initial cold spawn differs from the title's default
	# corner. No pose writes after entering the world; all movement is keys.
	var started:=Time.get_ticks_usec()
	var scene:PackedScene=load("res://city/old_center_preview.tscn")
	var city:=scene.instantiate()
	var car:=city.get_node("SurveyCar") as SurveyCar
	var walker:=city.get_node("Walker") as CharacterBody3D
	car.position=Vector3(554,.67,-476);car.rotation.y=-PI/2
	walker.position=Vector3(552.7,.93,-474.1)
	root.add_child(city);current_scene=city
	var scene_ready:=Time.get_ticks_usec()-started
	var plaza:=city.get_node("CityHallPlaza") as MeshInstance3D
	var hall:=city.get_node("CityHallMainCollider") as StaticBody3D
	var collider:=hall.get_child(0) as CollisionShape3D
	if plaza==null or plaza.position.x+plaza.mesh.size.x*.5>473.25+.001 or hall.position!=Layout.to_local(500462,7400507,106.4) or collider.shape.size!=Vector3(28,12.8,20):
		fail("Original City Hall obstacle or clear avenue mismatch");return
	var wanted_initial:int=city._wanted.size()
	var populated_initial:int=city._sector_nodes.size()
	var buildings:=0
	var meshes:=0
	var bodies:=0
	var nodes:=0
	for holder in city._sector_nodes.values():
		buildings+=holder.get_child_count()
		meshes+=holder.find_children("*","MeshInstance3D",true,false).size()
		bodies+=holder.find_children("*","StaticBody3D",true,false).size()
		nodes+=holder.find_children("*","Node",true,false).size()
	_max_buildings=buildings
	RenderingServer.render_loop_enabled=false
	for i in 10:await physics_frame
	key(KEY_E,true);for i in 3:await physics_frame
	key(KEY_E,false)
	for i in 240:
		if car.occupied:break
		await physics_frame
	if not car.occupied:fail("Dense test spawn could not board naturally");return
	var control_ready:=Time.get_ticks_usec()-started
	var data:Array=[Vector2(600,-476),Vector2(720,-476),Vector2(834,-476),
		Vector2(838,-480),Vector2(840,-488),Vector2(840,-596),Vector2(840,-708),
		Vector2(836,-714),Vector2(828,-716),Vector2(720,-716),Vector2(600,-716),
		Vector2(490,-716),Vector2(484,-710),Vector2(480,-702),
		Vector2(480,-596),Vector2(480,-484),Vector2(484,-478),
		Vector2(492,-476),Vector2(554,-476)]
	for target in data:
		if not await drive(car,city,target):fail("Dense reversible grid drive failed");return
	for k in [KEY_A,KEY_D,KEY_W,KEY_S]:key(k,false)
	key(KEY_SPACE,true);for i in 90:await tick(city)
	key(KEY_SPACE,false)
	if _distance<1100 or _loads==0 or _evictions==0 or wanted_initial!=65 or populated_initial!=58 or buildings!=216:
		fail("Dense route did not sufficiently stress the city");return
	print("GSA_CITY_DENSE_PROFILE ",JSON.stringify({"cold_ready_us":scene_ready,"cold_boarded_us":control_ready,
		"initial_wanted":wanted_initial,"initial_populated":populated_initial,"initial_buildings":buildings,"initial_meshes":meshes,
		"initial_bodies":bodies,"initial_nodes":nodes,"max_active":_max_active,"max_wanted":_max_wanted,"max_buildings":_max_buildings,
		"loads":_loads,"evictions":_evictions,"distance_m":snappedf(_distance,.1),
		"frames":{"steady":stats(_elapsed.steady),"load":stats(_elapsed.load),"evict":stats(_elapsed.evict),"both":stats(_elapsed.both),"refresh":stats(_elapsed.refresh)}}))
	RenderingServer.render_loop_enabled=true
	var old:=city.get_instance_id();car=null;walker=null;city=null;plaza=null;hall=null;collider=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(old) or FileAccess.get_sha256(sentinel)!=fingerprint:
		fail("Dense preview changed the prior witness or did not retire");return
	print("GSA_OTA_CITY_HALL_COLLISION_PASS")
	print("GSA_OTA_CITY_DENSE_TRAVERSAL_PASS 65 58 216")
	quit.call_deferred()
