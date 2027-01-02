extends "res://street/street.gd"
## A playable 1,000 × 1,000 m Old Center or opt-in 1,500 × 1,000 m Waterfront increment. Existing Depot is unaffected.
## The avenue envelopes and route are original; non-landmark facades are
## provisional original OTA art, not yet a reproduction of the full city.
const Layout := preload("res://city/sao_datum_layout.gd")
const Stream := preload("res://city/sector_stream.gd")
const ACTIVE_BOUNDS := [500000.0,7400000.0,501000.0,7401000.0]
const WATERFRONT_BOUNDS := [500000.0,7400000.0,501500.0,7401000.0]
const WATERFRONT_EAST_BOUNDS := [500000.0,7400000.0,502000.0,7401000.0]
const PORT_APPROACH_BOUNDS := [500000.0,7400000.0,501000.0,7401500.0]
const MARKET_EAST_BOUNDS := [499000.0,7400000.0,500000.0,7400500.0]
@export var expand_market_east:=false
@export var expand_market_north:=false
@export var expand_market_full:=false
@export var expand_freight_approach:=false
func _market_west()->float:return 498000.0 if expand_market_full else 499000.0
func _market_extent()->float:return 1500.0 if expand_freight_approach else (1000.0 if expand_market_north else 500.0)
func _market_bounds()->Array:return [_market_west(),7400000.0,500000.0,7400000.0+_market_extent()]
@export var expand_waterfront := false
@export var expand_waterfront_east := false
@export var expand_waterfront_pier := false
@export var expand_port_approach := false
@export var expand_connected_east := false
@export var preview_moving_traffic:=false
@export var preview_vivid_streets:=false
@export var preview_street_infill:=false
@export var preview_commerce_block:=false
var _infill_count:=0
var _infill_frontage_moves:=0
var _infill_bounds:Dictionary={}
func _active_bounds()->Array:
	if expand_connected_east:return WATERFRONT_EAST_BOUNDS
	if expand_port_approach:return PORT_APPROACH_BOUNDS
	return WATERFRONT_EAST_BOUNDS if expand_waterfront_east else (WATERFRONT_BOUNDS if expand_waterfront else ACTIVE_BOUNDS)
func _block_cols()->int:
	return 15 if expand_waterfront_east else (12 if expand_waterfront else 8)
func _block_rows()->int:
	return 11 if expand_port_approach else 7

# The L-shaped union is not the full bounding rectangle. Merge only
# contiguous original road strips by source ID, and never cover Serra.
func _connected_roads()->Array[Dictionary]:
	var roads:=Layout.clipped_roads(_active_bounds())
	if not expand_connected_east:return roads
	for extra in Layout.clipped_roads([500000.0,7401000.0,501000.0,7401500.0]):
		var joined:=false
		for i in roads.size():
			if roads[i].id!=extra.id:continue
			var original:Array=roads[i].bounds
			var next:Array=extra.bounds
			assert(roads[i].axis=="north" and original[3]==next[1] and original[0]==next[0] and original[2]==next[2])
			roads[i].bounds=[original[0],original[1],original[2],next[3]]
			joined=true;break
		if not joined:roads.append(extra)
	return roads
var _sector_specs:Dictionary={}
var _sector_nodes:Dictionary={}
var _wanted:Array[Vector2i]=[]
var _pending_sectors:Array[Vector2i]=[]
var _last_stream_cell:=Vector2i(-999,-999)
var _stream_counter:=0
var _roads:Array[Dictionary]=[]
var _district_blocks := 0
var _meters := 0.0
var _last_vehicle := Vector3.ZERO
var _last_occupied := false
var _meter_label:Label
var _sidewalk_surface:StandardMaterial3D
var _crossing_paint:StandardMaterial3D
var _parking_pad:StandardMaterial3D
var _parking_buffer:StandardMaterial3D
var _parking_line:StandardMaterial3D
var _curbside_count:=0
var _closer_frontage_count:=0
var _street_fixture_count:=0
var _old_center_crossing_count:=0
var _facade_detail_count:=0

var _wall_materials:Dictionary[Color,StandardMaterial3D]={}

# Fixed building wall materials are read-only. All other materials
# retain the original allocation behavior, including mutable park water.
func _surface(color:Color,grain:float=0.0,scale:float=1.0,triplanar:bool=false)->StandardMaterial3D:
	if grain!=0.32 or scale!=29.0 or triplanar:
		return super._surface(color,grain,scale,triplanar)
	if not _wall_materials.has(color):
		_wall_materials[color]=super._surface(color,grain,scale,triplanar)
	return _wall_materials[color]


# Per-scene immutable visual mesh bundles. The source city's repeated
# width/height/depth combinations use the same local mesh arrays even
# with different wall colors or world yaw. Keep independent nodes and
# physics shapes; reuse only identical geometry resources.
const CITY_MESH_BUNDLE_BYTES := 12 * 1024 * 1024
var _city_mesh_bundles:Dictionary={}
var _city_mesh_bundle_bytes:=0
var _city_mesh_bundle_hits:=0

func _building(origin:Vector3,width:float,height:float,depth:float,
		yaw:float,color:String,sign:String)->Node3D:
	if not sign.is_empty():
		return super._building(origin,width,height,depth,yaw,color,sign)
	var key:=Vector3(width,height,depth)
	var wall:=_surface(Color(color),.32,29)
	if not _city_mesh_bundles.has(key):
		var building:=super._building(origin,width,height,depth,yaw,color,sign)
		var records:Array=[]
		var bytes:=0
		for child in building.get_children():
			if child is MeshInstance3D:
				records.append({"mesh":child.mesh,"material":child.material_override,
					"wall":child.material_override==wall,"shadow":child.cast_shadow})
				# Same nominal vertex/index storage accounting as the base cache.
				for surface in child.mesh.get_surface_count():
					bytes+=child.mesh.surface_get_array_len(surface)*32+child.mesh.surface_get_array_index_len(surface)*4
		if bytes<=CITY_MESH_BUNDLE_BYTES-_city_mesh_bundle_bytes:
			_city_mesh_bundles[key]=records
			_city_mesh_bundle_bytes+=bytes
		return building
	var building:=Node3D.new()
	building.position=origin;building.rotation.y=yaw;add_child(building)
	var body:=StaticBody3D.new()
	body.position=Vector3(0,height/2,0);building.add_child(body)
	var collision:=CollisionShape3D.new()
	var shape:=BoxShape3D.new();shape.size=Vector3(width,height,depth)
	collision.shape=shape;body.add_child(collision)
	var core:=BoxOccluder3D.new();core.size=Vector3(width,height,depth)-Vector3(.20,.20,.20)
	var blocker:=OccluderInstance3D.new();blocker.occluder=core
	blocker.position=Vector3(0,height/2,0);building.add_child(blocker)
	for record:Dictionary in _city_mesh_bundles[key]:
		var geometry:=MeshInstance3D.new()
		geometry.mesh=record.mesh
		geometry.material_override=wall if record.wall else record.material
		geometry.cast_shadow=record.shadow
		building.add_child(geometry)
	_facade_detail_count+=1
	_city_mesh_bundle_hits+=1
	return building

func _district_label() -> String:
	if expand_connected_east:return "São Datum  /  Connected eastern city preview"
	if expand_port_approach:return "São Datum  /  Port approach preview"
	if expand_waterfront_pier:return "São Datum  /  Waterfront pier preview"
	return "São Datum  /  Old Center + Waterfront grid preview" if expand_waterfront_east else ("São Datum  /  Old Center + western Waterfront preview" if expand_waterfront else "São Datum  /  Old Center preview")

func _ready() -> void:
	_active_viewport=get_viewport()
	_previous_viewport_occlusion=_active_viewport.use_occlusion_culling
	_active_viewport.use_occlusion_culling=true
	_setup_light()
	if preview_vivid_streets or preview_commerce_block:_walker.city_orbit_enabled=true
	# The wider connected streets need a longer sightline than Depot.
	for child in get_children():
		if child is WorldEnvironment:
			child.environment.fog_depth_begin=110.0
			child.environment.fog_depth_end=370.0
	_asphalt=_surface(Color("#474a49"),0.37,42)
	_concrete=_surface(Color("#969087"),0.22,33)
	_glass=_surface(Color("#303e3c"))
	_steel=_surface(Color("#454c49"))
	_trim=_surface(Color("#6d6255"))
	_paint=_surface(Color("#b4a476"))
	_sidewalk_surface=_surface(Color("#bbb7aa"),.16,25)
	_crossing_paint=_surface(Color("#c8c5b5"),.04,25)
	_parking_pad=_surface(Color("#696965"),.23,42)
	_parking_buffer=_surface(Color("#807d72"),.22,42)
	_parking_line=_surface(Color("#cbc5b0"),.04,25)
	var span:=1880.0 if expand_waterfront_pier else (2000.0 if expand_waterfront_east else (1500.0 if expand_waterfront else 1000.0))
	var length:=1500.0 if expand_port_approach and not expand_connected_east else 1000.0
	var ground=_uv_box(self,Vector3(span*.5,-0.15,-length*.5),Vector3(span,.3,length),_concrete,true,33)
	ground.name="OldCenterGround"
	ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if expand_connected_east:
		var port_ground:=_uv_box(self,Vector3(500,-.15,-1250),Vector3(1000,.3,500),_concrete,true,33)
		port_ground.name="PortExtensionGround"
		port_ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_roads=_connected_roads()
	_build_avenues()
	if expand_market_east:
		_build_market_east()
		_build_market_curbside()
	if preview_commerce_block:_build_original_commerce_block()
	_populate_curbside_cars()
	_populate_city_sidewalks()
	if preview_vivid_streets:_build_vivid_traffic()
	elif preview_moving_traffic:_build_city_moving_traffic()
	if expand_market_east:
		_build_market_population()
		_build_market_midblock_population()
	if expand_market_north:_build_market_north_population()
	if expand_market_full:_build_market_full_population()
	_build_city_streetlamps()
	_build_city_benches()
	_plan_blocks()
	if preview_street_infill:
		_plan_street_infill()
		_align_infill_frontages()
	if expand_market_east:_plan_market_east()
	_stream_initial()
	_build_park()
	_build_city_hall()
	if expand_waterfront_east:_build_waterfront_bridge()
	if expand_waterfront_pier:_build_waterfront_pier()
	if expand_port_approach:_build_port_approach_warehouses()
	_build_preview_edges()
	# Keep the existing display controls and player and car rigs.
	var display_filter:=DisplayFilter.new()
	display_filter.name="CityDisplayFilter"
	add_child(display_filter)
	$HUD.add_child(DisplaySettings.new(display_filter))
	_meter_label=Label.new()
	_meter_label.position=Vector2(16,85)
	_meter_label.add_theme_color_override("font_shadow_color",Color(0,0,0,1))
	_meter_label.add_theme_constant_override("shadow_offset_x",2)
	_meter_label.add_theme_constant_override("shadow_offset_y",2)
	$HUD.add_child(_meter_label)
	if preview_vivid_streets or preview_commerce_block:
		var orbit_hint:=Label.new();orbit_hint.name="OrbitHint";orbit_hint.position=Vector2(16,110)
		orbit_hint.add_theme_constant_override("shadow_offset_x",2);orbit_hint.add_theme_constant_override("shadow_offset_y",2)
		orbit_hint.text="On foot: Q/R orbit camera · WASD camera-relative"
		$HUD.add_child(orbit_hint)
	_last_vehicle=_car.global_position
	if get_tree().has_meta("depot_shader_palette"):
		RenderingServer.frame_post_draw.connect(_release_street_shader_palette,CONNECT_ONE_SHOT)


func _physics_process(delta:float)->void:
	super._physics_process(delta)
	if _car.occupied and _last_occupied:
		var step:=_car.global_position-_last_vehicle
		_meters+=Vector2(step.x,step.z).length()
	_last_vehicle=_car.global_position
	_last_occupied=_car.occupied
	_stream_step()
	var text:=("Old Center + Waterfront grid preview · Drive %.0f m · No campaign credit" if expand_waterfront_east else ("1,500 × 1,000 m district preview · Drive %.0f m · No campaign credit" if expand_waterfront else "1,000 × 1,000 m district preview · Drive %.0f m · No campaign credit")) % _meters
	if expand_port_approach:text="Old Center + Port approach preview · Drive %.0f m · No campaign credit"%_meters
	if expand_connected_east:text="Old Center + Waterfront + Port · Drive %.0f m · No campaign credit"%_meters
	if expand_market_east:text="Eastern City + Market Quarter · Drive %.0f m · No campaign credit"%_meters
	if expand_market_north:text="Eastern City + North Market · Drive %.0f m · No campaign credit"%_meters
	if expand_market_full:text="Eastern City + Full Market · Drive %.0f m · No campaign credit"%_meters
	if expand_freight_approach:text="Eastern City + Freight approach · Drive %.0f m · No campaign credit"%_meters
	if _meter_label.text!=text:_meter_label.text=text
	var hint:Label=$HUD.get_node_or_null("OrbitHint")
	if hint!=null:hint.visible=not _car.occupied


func _rect_box(name:String,b:Array,y:float,height:float,mat:StandardMaterial3D,solid:=false)->MeshInstance3D:
	var center:=Layout.to_local((b[0]+b[2])*.5,(b[1]+b[3])*.5,Layout.ORIGIN[2]+y)
	var mesh:=_uv_box(self,center,Vector3(b[2]-b[0],height,b[3]-b[1]),mat,solid,42)
	mesh.name=name
	return mesh


func _build_avenues()->void:
	for road in _roads:
		var b:Array=road.bounds
		var mesh:=_rect_box(road.id,b,.013,.026,_asphalt)
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var stripe:Array=b.duplicate()
		if road.axis=="east":
			var n:float=(b[1]+b[3])*.5
			stripe[1]=n-.175;stripe[3]=n+.175
		else:
			var e:float=(b[0]+b[2])*.5
			# At the clipped west edge, retain the actual center line.
			if road.id=="east_e_0":e=500000.0
			stripe[0]=maxf(b[0],e-.175);stripe[2]=minf(b[2],e+.175)
		_rect_box(road.id+"_marking",stripe,.032,.008,_paint).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Ground is solid and continuous; the road overlays are visual, so
	# crossings never acquire a collision seam. Keep sidewalks distinct.
	for row in _block_rows():
		for col in _block_cols():
			if expand_connected_east and row>=7 and col>=8:continue
			var e:=500000.0+col*120.0
			var n:=7400116.0+row*120.0
			var edges:Array=[
				[e+6.75,n+6.75,e+113.25,n+10.25],
				[e+6.75,n+109.75,e+113.25,n+113.25],
				[e+6.75,n+10.25,e+10.25,n+109.75],
				[e+109.75,n+10.25,e+113.25,n+109.75],
			]
			for b in edges:
				_rect_box("Sidewalk",b,.04,.06,_sidewalk_surface).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# A thin strip immediately outside the carriageway, purely visual.
				var curb:Array=b.duplicate()
				if b[2]-b[0]>b[3]-b[1]:
					if b[1]<n+60.0:curb[3]=curb[1]+.18
					else:curb[1]=curb[3]-.18
				else:
					if b[0]<e+60.0:curb[2]=curb[0]+.18
					else:curb[0]=curb[2]-.18
				_rect_box("CurbEdge",curb,.057,.052,_trim).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_crossings()
	_build_curbside_parking()


func _build_crossings()->void:
	# All stripes fit the source physical road rectangles; no new road,
	# collision body, traffic rule or survey feature is introduced.
	var holder:=Node3D.new();holder.name="CityCrossingPaint";add_child(holder)
	_begin_building_batch()
	for e in range(120,1801 if expand_waterfront_east else (1441 if expand_waterfront else 961),120):
		for n in range(116,1437 if expand_port_approach else 957,120):
			if expand_connected_east and n>956 and e>960:continue
			for side in [-1.0,1.0]:
				for lane in range(-5,6):
					var x:float=e+float(lane)*1.14
					var y:float=float(n)+side*9.2
					var p:=Layout.to_local(500000.0+x,7400000.0+y)
					_box_batched(holder,p+Vector3.UP*.045,Vector3(.68,.007,2.5),_crossing_paint,false,false)
					_street_fixture_count+=1
					if e<=960 and n<=956:_old_center_crossing_count+=1
				# Transverse zebra on each east-west approach. The original
				# north-of-1000 horizontal avenues end at E960.
				if expand_port_approach and n>1000 and e==960 and side>0:continue
				for lane in range(-5,6):
					var x:float=e+side*9.2
					var y:float=float(n)+float(lane)*1.14
					var p:=Layout.to_local(500000.0+x,7400000.0+y)
					_box_batched(holder,p+Vector3.UP*.045,Vector3(2.5,.007,.68),_crossing_paint,false,false)
					_street_fixture_count+=1
					if e<=960 and n<=956:_old_center_crossing_count+=1
	_flush_building_batch(holder)



# Separate the original 13.5 m avenue into two 3.25 m through
# lanes and 3.5 m curbside strips (2.4 m bay + 1.1 m buffer). Paint / surface only: the source
# ENU envelope, roads, collision, survey targets, and route stay exact.
# Leave junctions and the zebra approaches completely unobstructed.
func _build_curbside_parking()->void:
	var holder:=Node3D.new();holder.name="CityCurbsideParking";add_child(holder)
	var pads:=ParkingPaintMesh.new()
	var buffers:=ParkingPaintMesh.new()
	var lines:=ParkingPaintMesh.new()
	for road in _roads:
		var b:Array=road.bounds
		var east:bool=road.axis=="east"
		var along_min:float=b[0] if east else b[1]
		var along_max:float=b[2] if east else b[3]
		var cross_min:float=b[1] if east else b[0]
		var cross_max:float=b[3] if east else b[2]
		var center:float=(cross_min+cross_max)*.5
		if road.id=="east_e_0":center=500000.0
		var start:float=500000.0 if east else 7400116.0
		for j in range(-1,12 if not east and expand_port_approach else (16 if east and expand_waterfront_east else (13 if east and expand_waterfront else 9))):
			var a:=maxf(along_min,start+120.0*j+12.0)
			var z:=minf(along_max,start+120.0*(j+1)-12.0)
			if z-a<8:continue
			for side in [-1.0,1.0]:
				var inner:float=center+side*3.25
				var bay_inner:float=center+side*4.35
				var outer:float=center+side*6.75
				var lo:=maxf(cross_min,minf(bay_inner,outer))
				var hi:=minf(cross_max,maxf(bay_inner,outer))
				if hi-lo<2.39:continue
				_parking_rect(pads,east,a,z,lo,hi,.029,42.0)
				_parking_rect(buffers,east,a,z,minf(inner,bay_inner),maxf(inner,bay_inner),.029,42.0)
				# Dashed outlines and regularly spaced parking bays; no
				# parking instruction, collision or reserved gameplay slot.
				for mark in range(ceili((z-a)/6.0)):
					var at:=a+float(mark)*6.0
					_parking_rect(lines,east,at,minf(at+2.7,z),inner-.055,inner+.055,.036,25.0)
					if mark>0:
						_parking_rect(lines,east,at-.055,at+.055,lo+.22,hi-.22,.036,25.0)
				_curbside_count+=1
	for pair in [[pads,_parking_pad],[buffers,_parking_buffer],[lines,_parking_line]]:
		var mesh:=MeshInstance3D.new()
		mesh.mesh=pair[0].commit()
		mesh.material_override=pair[1]
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mesh)


# Construct the original nonindexed triangle arrays directly rather than
# making six SurfaceTool calls per vertex. Vertex order, normals, UVs
# and the mesh representation remain identical to the original.
class ParkingPaintMesh extends RefCounted:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uvs:=PackedVector2Array()

	func rectangle(e0:float,e1:float,n0:float,n1:float,y:float,scale:float)->void:
		# Exact same ENU → Godot transform as Layout.to_local for the
		# horizontal components; the paint already sets its local height.
		var x0:=e0-Layout.ORIGIN[0]
		var x1:=e1-Layout.ORIGIN[0]
		var z0:=Layout.ORIGIN[1]-n0
		var z1:=Layout.ORIGIN[1]-n1
		var points:=[Vector3(x0,y,z0),Vector3(x1,y,z0),Vector3(x1,y,z1),Vector3(x0,y,z1)]
		var uv_scale:=16.0/scale
		for index in [0,2,1,0,3,2]:
			var point:Vector3=points[index]
			vertices.append(point)
			normals.append(Vector3.UP)
			uvs.append(Vector2(point.x,point.z)*uv_scale)

	func commit()->ArrayMesh:
		var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_TEX_UV]=uvs
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return mesh


func _parking_rect(builder:ParkingPaintMesh,east:bool,a:float,z:float,lo:float,hi:float,y:float,scale:float)->void:
	# Single upward-facing plane, not a 3D box; no new collision.
	builder.rectangle(a if east else lo,z if east else hi,
		lo if east else a,hi if east else z,y,scale)



# A small, original-art parked fleet in marked curbside bays. All
# vehicle envelopes are confined to those bays, outside through lanes,
# crossings and sidewalks. Normal driving and survey physics remain.
func _populate_curbside_cars()->void:
	var holder:=Node3D.new();holder.name="CityParkedFleet";add_child(holder)
	var A:=AmbientCar.VehicleArt
	var slots:Array=[
		[125.55,143.0,0.0,A.Style.SEDAN,"#6d7b86"],
		[114.45,137.0,PI,A.Style.HATCHBACK,"#815c50"],
		[125.55,173.0,0.0,A.Style.WAGON,"#826f58"],
		[114.45,185.0,PI,A.Style.DELIVERY,"#8a9986"],
		[245.55,161.0,0.0,A.Style.HATCHBACK,"#815c50"],
		[234.45,197.0,PI,A.Style.SEDAN,"#6d7b86"],
		[167.0,110.45,-PI/2,A.Style.WAGON,"#826f58"],
		[197.0,121.55,PI/2,A.Style.DELIVERY,"#8a9986"],
		[1205.55,263.0,0.0,A.Style.SEDAN,"#6d7b86"],
		[1194.45,257.0,PI,A.Style.HATCHBACK,"#815c50"],
		[1325.55,383.0,0.0,A.Style.WAGON,"#826f58"],
		[1251.0,230.45,-PI/2,A.Style.DELIVERY,"#8a9986"],
		[1371.0,721.55,PI/2,A.Style.SEDAN,"#6d7b86"],
		[1565.55,263.0,0.0,A.Style.SEDAN,"#6d7b86"],
		[1674.45,257.0,PI,A.Style.HATCHBACK,"#815c50"],
		[1805.55,623.0,0.0,A.Style.WAGON,"#826f58"],
		[1731.0,230.45,-PI/2,A.Style.DELIVERY,"#8a9986"]
	]
	if not expand_waterfront_east:slots.resize(13 if expand_waterfront else 8)
	if expand_port_approach:slots.append_array([
		[365.55,1107.0,0.0,A.Style.SEDAN,"#6d7b86"],
		[354.45,1140.0,PI,A.Style.HATCHBACK,"#815c50"],
		[485.55,1243.0,0.0,A.Style.DELIVERY,"#8a9986"],
		[441.0,1190.45,-PI/2,A.Style.WAGON,"#826f58"]])
	if expand_market_east:slots.append_array([
		[-754.45,285.0,0.0,A.Style.SEDAN,"#6d7b86"],
		[-765.55,299.0,PI,A.Style.HATCHBACK,"#815c50"],
		[-690.0,350.45,-PI/2,A.Style.WAGON,"#826f58"],
		[-660.0,361.55,PI/2,A.Style.DELIVERY,"#8a9986"],
		[-514.45,250.0,0.0,A.Style.SEDAN,"#5c6858"],
		[-525.55,225.0,PI,A.Style.WAGON,"#8a8774"],
		[-470.0,350.45,-PI/2,A.Style.HATCHBACK,"#8b5c4c"],
		[-426.0,361.55,PI/2,A.Style.WAGON,"#819284"],
		[-390.0,350.45,-PI/2,A.Style.SEDAN,"#637180"],
		[-330.0,361.55,PI/2,A.Style.DELIVERY,"#998975"],
		[-455.0,110.45,-PI/2,A.Style.SEDAN,"#706b79"],
		[-370.0,121.55,PI/2,A.Style.HATCHBACK,"#a18e6d"]])
	if expand_market_north:slots.append_array([
		[-690.0,590.45,-PI/2,A.Style.WAGON,"#7b8480"],
		[-650.0,601.55,PI/2,A.Style.HATCHBACK,"#ae8060"],
		[-620.0,830.45,-PI/2,A.Style.SEDAN,"#78828d"],
		[-550.0,841.55,PI/2,A.Style.DELIVERY,"#a79480"],
		[-754.45,700.0,0.0,A.Style.SEDAN,"#8a7262"],
		[-765.55,740.0,PI,A.Style.HATCHBACK,"#76896e"]])
	for slot in slots:
		var vehicle:=StaticBody3D.new()
		vehicle.name="CityParked_%02d"%holder.get_child_count()
		vehicle.position=Layout.to_local(500000.0+slot[0],7400000.0+slot[1])+Vector3.UP*(.75 if slot[0]<0 else .67)
		vehicle.rotation.y=slot[2]
		var art:=A.make_fleet_car(slot[3],Color(slot[4]),slot[3]==A.Style.WAGON)
		art.name="ParkedShell"
		var finish:=art.material_override.duplicate() as ShaderMaterial
		finish.set_shader_parameter(&"albedo_atlas",A.Glass.empty_cabin_atlas())
		art.material_override=finish
		art.set_instance_shader_parameter(&"wheel_basis",Vector2.RIGHT)
		if slot[3]==A.Style.WAGON:art.set_instance_shader_parameter(&"parked_estate_rear",true)
		vehicle.add_child(art)
		var envelope:AABB=art.mesh.get_aabb()
		var collider:=CollisionShape3D.new();collider.name="ParkedCollider"
		var shape:=BoxShape3D.new();shape.size=envelope.size
		collider.shape=shape;collider.position=envelope.get_center()
		vehicle.add_child(collider)
		holder.add_child(vehicle)

# An opt-in original-art local loop on existing through lanes; no
# imported GTA traffic or campaign hazard. Lane centers offset 1.625 m
# from original road centerlines, clear of curb parking and source Hall.
func _build_city_moving_traffic()->void:
	var route:=Curve3D.new()
	# North on E480, east on N596, south on E600, west on N476.
	# Bezier corners remain within the original junction intersections.
	_traffic_corner(route,Vector3(481.625,0,-480),Vector3.FORWARD)
	_traffic_corner(route,Vector3(481.625,0,-586),Vector3.FORWARD)
	_traffic_corner(route,Vector3(490,0,-594.375),Vector3.RIGHT)
	_traffic_corner(route,Vector3(590,0,-594.375),Vector3.RIGHT)
	_traffic_corner(route,Vector3(598.375,0,-586),Vector3.BACK)
	_traffic_corner(route,Vector3(598.375,0,-486),Vector3.BACK)
	_traffic_corner(route,Vector3(590,0,-477.625),Vector3.LEFT)
	_traffic_corner(route,Vector3(490,0,-477.625),Vector3.LEFT)
	_traffic_corner(route,Vector3(481.625,0,-480),Vector3.FORWARD)
	var traffic_index:=0
	for row in [[0.08,"#a58a4d",AmbientCar.VehicleArt.Style.SEDAN],[0.58,"#6d7b86",AmbientCar.VehicleArt.Style.HATCHBACK]]:
		var vehicle:=AmbientCar.new()
		vehicle.name="CityTraffic_%02d"%traffic_index;traffic_index+=1
		vehicle.route=route;vehicle.start_fraction=row[0];vehicle.body_paint=row[1];vehicle.body_style=row[2] as AmbientCar.VehicleArt.Style;vehicle.show_survey_mount=false
		vehicle.city_walker=_walker;vehicle.city_survey_car=_car
		add_child(vehicle)

# Independent one-way local circuits on separate junctions. This keeps
# this first density trial free of crossing-traffic priority ambiguities.
# Each group shares a route and keeps a safe following gap; no teleporting
# through the player, parked cars or adjacent routes.
func _build_vivid_traffic()->void:
	var circuits:Array=[[120,116],[360,356],[600,716],[1200,236],[1560,596],[360,1076]]
	var colors:Array=["#a58a4d","#6d7b86","#9b6657","#78917f","#c2b9a8","#5d676b","#8b8c7f","#567083","#754f44","#c7a260"]
	var traffic_count:=0
	for circuit in circuits:
		var e:float=circuit[0];var n:float=circuit[1]
		var route:=Curve3D.new()
		_traffic_corner(route,Vector3(e+1.625,0,-n-4),Vector3.FORWARD)
		_traffic_corner(route,Vector3(e+1.625,0,-n-110),Vector3.FORWARD)
		_traffic_corner(route,Vector3(e+10,0,-n-118.375),Vector3.RIGHT)
		_traffic_corner(route,Vector3(e+110,0,-n-118.375),Vector3.RIGHT)
		_traffic_corner(route,Vector3(e+118.375,0,-n-110),Vector3.BACK)
		_traffic_corner(route,Vector3(e+118.375,0,-n-10),Vector3.BACK)
		_traffic_corner(route,Vector3(e+110,0,-n-1.625),Vector3.LEFT)
		_traffic_corner(route,Vector3(e+10,0,-n-1.625),Vector3.LEFT)
		_traffic_corner(route,Vector3(e+1.625,0,-n-4),Vector3.FORWARD)
		var peers:Array[Node3D]=[]
		for i in 8:
			var vehicle:=AmbientCar.new()
			var index:=traffic_count;traffic_count+=1
			vehicle.name="CityTraffic_%02d"%index
			vehicle.route=route;vehicle.start_fraction=fposmod(.05+float(i)*.125+float(circuit[0]%7)*.003,1.0)
			vehicle.body_paint=colors[index%colors.size()]
			vehicle.body_style=((index+int(circuit[0]/120))%4) as AmbientCar.VehicleArt.Style
			vehicle.taxi_finish=index%11==3 and vehicle.body_style==AmbientCar.VehicleArt.Style.SEDAN
			vehicle.show_survey_mount=false;vehicle.city_walker=_walker;vehicle.city_survey_car=_car
			vehicle.city_route_peers=peers
			peers.append(vehicle)
			add_child(vehicle)

func _populate_city_sidewalks()->void:
	# Reuse the refined resident rigs on physical sidewalks only, not
	# provisional road crossings. These are local citizens, not a
	# claim that original crowd density or pedestrian AI is complete.
	var parent:=Node3D.new();parent.name="CityPedestrians";add_child(parent)
	var routes:Array=[
		[128.5,130.0,128.5,222.0,.03,1.23,"#795445","#3a4340","#ae8065"],
		[111.5,130.0,111.5,222.0,.32,1.36,"#536267","#424247","#825a4b"],
		[248.5,130.0,248.5,222.0,.12,1.16,"#735049","#424950","#b28465"],
		[231.5,250.0,231.5,342.0,.65,1.40,"#3a625d","#343d3f","#855942"],
		[368.5,250.0,368.5,342.0,.22,1.18,"#585e53","#a09278","#b79471"],
		[254.0,244.5,346.0,244.5,.52,1.36,"#5d694e","#4b4341","#c18c68"],
		[128.5,610.0,128.5,702.0,.23,1.24,"#89695b","#4d4b43","#a97854"],
		[248.5,610.0,248.5,702.0,.55,1.19,"#49606e","#414b45","#8c6054"],
		[608.5,130.0,608.5,222.0,.46,1.28,"#6d5f46","#48504b","#ad7957"],
		[848.5,130.0,848.5,222.0,.15,1.36,"#65705c","#7a6951","#d29970"],
		[1208.5,250.0,1208.5,342.0,.06,1.26,"#536267","#424247","#825a4b"],
		[1191.5,250.0,1191.5,342.0,.26,1.36,"#735049","#424950","#b28465"],
		[1328.5,250.0,1328.5,342.0,.12,1.22,"#3a625d","#343d3f","#855942"],
		[1214.0,244.5,1306.0,244.5,.52,1.36,"#5d694e","#4b4341","#c18c68"],
		[1328.5,610.0,1328.5,702.0,.23,1.24,"#89695b","#4d4b43","#a97854"],
		[1334.0,707.5,1426.0,707.5,.56,1.18,"#49606e","#414b45","#8c6054"],
		[1568.5,250.0,1568.5,342.0,.09,1.25,"#536267","#424247","#825a4b"],
		[1671.5,250.0,1671.5,342.0,.28,1.36,"#735049","#424950","#b28465"],
		[1808.5,610.0,1808.5,702.0,.15,1.22,"#3a625d","#343d3f","#855942"],
		[1694.0,244.5,1786.0,244.5,.52,1.36,"#5d694e","#4b4341","#c18c68"]
	]
	if not expand_waterfront_east:routes.resize(16 if expand_waterfront else 10)
	if expand_port_approach:routes.append_array([
		[368.5,1090.0,368.5,1182.0,.06,1.26,"#536267","#424247","#825a4b"],
		[351.5,1090.0,351.5,1182.0,.28,1.36,"#735049","#424950","#b28465"],
		[488.5,1210.0,488.5,1302.0,.12,1.22,"#3a625d","#343d3f","#855942"],
		[471.5,1210.0,471.5,1302.0,.52,1.36,"#5d694e","#4b4341","#c18c68"]])
	if preview_vivid_streets:
		# Extra horizontal sidewalk circuits are distinct from earlier
		# north/south resident routes and do not cross intersections.
		for area in [[120,116],[360,356],[600,716],[1200,236],[1560,596],[360,1076]]:
			var e:float=area[0];var n:float=area[1]
			for sidewalk in [n-8.5,n+111.5]:
				for segment in [0,1]:
					var lower:float=e+12.0+float(segment)*48.0
					var upper:float=lower+38.0
					routes.append([lower,sidewalk,upper,sidewalk,.18 if sidewalk<n else .62,1.17+float(segment)*.17,
						"#786c53" if sidewalk<n else "#516a68","#444c51","#b38c70" if segment==0 else "#875e4d"])
		# Add separate parallel walking lanes near the circuits, not in
		# the 6.5 m driving corridor or in the marked parking bays.
		for area in [[120,116],[360,356],[600,716],[1200,236],[1560,596],[360,1076]]:
			var e:float=area[0];var n:float=area[1]
			for sidewalk in [e+9.2,e+110.8]:
				for segment in [0,1]:
					var lower:float=n+12.0+float(segment)*48.0
					var upper:float=lower+38.0
					routes.append([sidewalk,lower,sidewalk,upper,.35 if sidewalk<e+60 else .73,1.12+float(segment)*.17,
						"#806653" if sidewalk<e+60 else "#68788b","#4c504d","#b88b72" if segment==0 else "#956b57"])
	for row in routes:
		var actor:=Pedestrian.new()
		actor.name="CityResident_%02d"%parent.get_child_count()
		actor.start=Vector3(row[0],.072,-row[1]);actor.finish=Vector3(row[2],.072,-row[3])
		actor.phase=row[4];actor.pace=row[5]
		actor.jacket=Color(row[6]);actor.trousers=Color(row[7]);actor.skin=Color(row[8])
		actor.variant=parent.get_child_count()%5
		actor.attention_target=_walker
		if preview_vivid_streets:actor.city_pose_camera=$Camera
		parent.add_child(actor)


# Original-proportion street furniture. Thin poles stand at the edge
# of the 3.5 m sidewalk, not in travel lanes, bays or the main walking
# strip. Preview-only fixtures, not canonical survey features.
func _build_city_streetlamps()->void:
	var holder:=Node3D.new();holder.name="CityStreetlamps";add_child(holder)
	var poles:Array[Transform3D]=[]
	var arms:Array[Transform3D]=[]
	var heads:Array[Transform3D]=[]
	var positions:Array=[]
	for e in [120.0,240.0,480.0,720.0]:
		for n in [164.0,204.0,284.0,324.0]:
			for side in [-1.0,1.0]:
				positions.append([e+side*7.05,n,-side])
	# Each newly connected grid retains the original Old Center fixtures
	# and adds slender poles at safe north/south avenue midblocks.
	var district_columns:Array=[]
	if expand_waterfront or expand_waterfront_east:district_columns.append_array([1080.0,1200.0,1320.0])
	if expand_waterfront_east:district_columns.append_array([1560.0,1680.0,1800.0])
	for e in district_columns:
		for n in [284.0,324.0,644.0,684.0]:
			for side in [-1.0,1.0]:
				positions.append([e+side*7.05,n,-side])
	if expand_port_approach:
		for e in [120.0,360.0,480.0,600.0]:
			for n in [1100.0,1148.0,1220.0,1260.0]:
				for side in [-1.0,1.0]:
					positions.append([e+side*7.05,n,-side])
	var pole_material:=_surface(Color("#474846"))
	var bulb_material:=_surface(Color("#c7bd98"))
	var pole_mesh:=CylinderMesh.new();pole_mesh.top_radius=.065;pole_mesh.bottom_radius=.09
	pole_mesh.height=5.2;pole_mesh.radial_segments=8;pole_mesh.rings=0
	var arm_mesh:=BoxMesh.new();arm_mesh.size=Vector3(1.10,.10,.10)
	var head_mesh:=BoxMesh.new();head_mesh.size=Vector3(.34,.10,.22)
	for row in positions:
		var point:=Layout.to_local(500000.0+row[0],7400000.0+row[1])+Vector3.UP*.07
		poles.append(Transform3D(Basis.IDENTITY,point+Vector3.UP*2.6))
		arms.append(Transform3D(Basis.IDENTITY,point+Vector3(row[2]*.50,5.15,0)))
		heads.append(Transform3D(Basis.IDENTITY,point+Vector3(row[2]*.98,5.06,0)))
		var body:=StaticBody3D.new()
		body.name="LampPole_%02d"%holder.get_child_count()
		body.position=point+Vector3.UP*2.6
		var collider:=CollisionShape3D.new()
		var shape:=CylinderShape3D.new();shape.radius=.09;shape.height=5.2
		collider.shape=shape;body.add_child(collider);holder.add_child(body)
	_road_batch("CityLampPoles",pole_mesh,pole_material,poles)
	_road_batch("CityLampArms",arm_mesh,pole_material,arms)
	_road_batch("CityLampHeads",head_mesh,bulb_material,heads)

# Provisional seats in the 1.5 m building-side frontage strip, not
# in the 3.5 m clear sidewalk or the canonical paved road. No survey
# feature or mission credit. Eight benches share two art batches.
func _build_city_benches()->void:
	var holder:=Node3D.new();holder.name="CityBenches";add_child(holder)
	var slats:Array[Transform3D]=[]
	var legs:Array[Transform3D]=[]
	var metal:=_surface(Color("#4b514c"))
	var wood:=_surface(Color("#82694b"))
	var strip:=BoxMesh.new();strip.size=Vector3(.105,.055,1.6)
	var support:=BoxMesh.new();support.size=Vector3(.48,.40,.085)
	var old_columns:Array=[120.0,240.0]
	var district_columns:Array=[]
	if expand_waterfront or expand_waterfront_east:district_columns.append_array([1200.0,1320.0])
	if expand_waterfront_east:district_columns.append_array([1560.0,1680.0])
	var bench_positions:Array=[]
	for e in old_columns:
		for n in [158.0,278.0]:bench_positions.append([e,n])
	for e in district_columns:
		for n in [278.0,638.0]:bench_positions.append([e,n])
	if expand_port_approach:
		for e in [360.0,480.0]:
			for n in [1098.0,1218.0]:bench_positions.append([e,n])
	for position in bench_positions:
		var e:float=position[0]
		var n:float=position[1]
		for side in [-1.0,1.0]:
			var point:=Layout.to_local(500000+e+side*11.0,7400000+n)
			for x in [-.16,-.045,.07,.185]:
				slats.append(Transform3D(Basis.IDENTITY,point+Vector3(x,.46,0)))
			for y in [.63,.755]:
				var back_basis:=Basis(Vector3.FORWARD,PI/2)
				slats.append(Transform3D(back_basis,point+Vector3(side*.245,y,0)))
			for z in [-.60,.60]:
				legs.append(Transform3D(Basis.IDENTITY,point+Vector3(0,.22,z)))
			var body:=StaticBody3D.new();body.name="CityBench_%02d"%holder.get_child_count()
			body.position=point+Vector3.UP*.42
			var collider:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(.65,.84,1.6);collider.shape=box
			body.add_child(collider);holder.add_child(body)
	_road_batch("CityBenchSlats",strip,wood,slats)
	_road_batch("CityBenchSupports",support,metal,legs)

func _append_building_details(_block:Node3D,width:float,height:float,depth:float)->void:
	# The existing frontage has windows only on +Z. Add restrained
	# fenestration on the otherwise blank flank walls and rear. Geometry
	# is batched by existing materials; no extra physics/occlusion shapes.
	for face in [-1,1,2]:
		var flank:bool=face!=2
		var span:float=depth if flank else width
		var offset:=width*.5 if flank else depth*.5
		var turn:float=PI/2.0*float(face)
		var direction:=Basis(Vector3.UP,turn)
		var center:=direction*Vector3(0,0,offset)
		var base:=Transform3D(direction,center)
		var bays:=maxi(2,int(span/4.2))
		for floor_number in range(1,int(height/2.65)):
			var level:=1.75+floor_number*2.65
			_box_xform(base*Transform3D(Basis.IDENTITY,Vector3(0,level-.94,.06)),Vector3(span,.11,.16),_trim,false)
			for bay in bays:
				var x:float=-span*.5+(float(bay)+.5)*span/float(bays)
				_box_xform(base*Transform3D(Basis.IDENTITY,Vector3(x,level,.055)),Vector3(1.38,1.54,.13),_trim,false)
				_box_xform(base*Transform3D(Basis.IDENTITY,Vector3(x,level,.137)),Vector3(1.13,1.30,.055),_glass,false)
				_box_xform(base*Transform3D(Basis.IDENTITY,Vector3(x,level,.17)),Vector3(.06,1.30,.045),_trim,false)
		_box_xform(base*Transform3D(Basis.IDENTITY,Vector3(0,.43,.06)),Vector3(span,.65,.14),_concrete,false,33.0)
	_facade_detail_count+=1


func _plan_blocks()->void:
	var colors:Array[String]=["#795f4f","#82796b","#6b7367","#766c62","#897858"]
	var reserved:Array=[500281.0,7400358.0,500419.0,7400450.0]
	for row in _block_rows():
		for col in _block_cols():
			if expand_connected_east and row>=7 and col>=8:continue
			var e0:=500000.0+col*120.0
			var n0:=7400116.0+row*120.0
			for face in 2:
				for bay in 3:
					var e:=e0+28.0+bay*32.0
					var n:=n0+31.0+face*58.0
					var w:=22.0+float((row+col+bay)%3)*2.0
					var depth:=24.0
					var b:Array=[e-w*.5,n-depth*.5,e+w*.5,n+depth*.5]
					if not _available_provisional_lot(b,reserved):continue
					# Only provisional shells move. Aim for a 5 m gap from
					# road edge (3.5 m sidewalk + 1.5 m frontage), never
					# inside the canonical roads or reserved survey features.
					var proposed_e:=e
					if bay==0:proposed_e=e0+11.75+w*.5
					elif bay==2:proposed_e=e0+120.0-11.75-w*.5
					var proposed_n:=n0+23.75 if face==0 else n0+96.25
					var proposed:Array=[proposed_e-w*.5,proposed_n-depth*.5,proposed_e+w*.5,proposed_n+depth*.5]
					# Keep the same streaming cell and an east-side pedestrian
					# arrival forecourt, so walking access remains intact.
					var east_footway:Array=[500890.0,7400122.75,500910.0,7400134.0]
					if Layout.sector_at(proposed_e,proposed_n)==Layout.sector_at(e,n) and not Layout.overlaps(proposed,east_footway,.5) and _available_provisional_lot(proposed,reserved):
						e=proposed_e;n=proposed_n;_closer_frontage_count+=1
					var h:=10.0+float((row*7+col*3+bay*5+face*2)%12)
					if expand_port_approach and row>=8:h=8.0+float((row*7+col*3+bay*5+face*2)%8)
					var cell:=Layout.sector_at(e,n)
					if not _sector_specs.has(cell):_sector_specs[cell]=[]
					_sector_specs[cell].append({"position":Layout.to_local(e,n),"width":w,"height":h,
						"depth":depth,"yaw":0.0 if face==0 else PI,"color":colors[(col+row+bay+face)%colors.size()],
						"name":"PreviewBuilding_%d_%d_%d_%d"%[col,row,face,bay]})
					_district_blocks+=1


# Original sector eligibility, as pinned in shared #304, is applied to
# new provisional infill only. Authored tutorial/landmark areas remain
# protected even where they look empty. Existing preview lots are not moved.
static func _infill_source_excluded(x:int,y:int)->bool:
	return x<=2 and y==0 or x>=2 and x<=4 and y>=2 and y<=4 \
		or x>=4 and x<=7 and y>=4 and y<=5 or x>=17 and y in [4,5] \
		or y>=17 and x<10 or x>=10 and y>=10 or x>=18


func _plan_street_infill()->void:
	var occupied_cells:Dictionary={}
	for cell in _sector_specs:
		var bounds:Array[Array]=[]
		for lot:Dictionary in _sector_specs[cell]:
			var at:=Layout.to_enu(lot.position)
			bounds.append([at[0]-float(lot.width)*.5,at[1]-float(lot.depth)*.5,
				at[0]+float(lot.width)*.5,at[1]+float(lot.depth)*.5])
		occupied_cells[cell]=bounds
	var shifts:Array[Vector2i]=[]
	for e in range(-20,21,4):
		for n in range(-20,21,4):shifts.append(Vector2i(e,n))
	shifts.sort_custom(func(a:Vector2i,b:Vector2i):
		if a.length_squared()!=b.length_squared():return a.length_squared()<b.length_squared()
		if a.x!=b.x:return a.x<b.x
		return a.y<b.y)
	var colors:Array[String]=["#8e7b68","#9a9083","#78816d","#786c62","#a08a6d","#7f8584"]
	var reserved:Array=[500281.0,7400358.0,500419.0,7400450.0]
	var candidates:Array[Vector2i]=[]
	# Start with the empty southern rim, all four sides of the spawn
	# blocks and the empty terminal Port band. Other eligible sectors
	# can be filled progressively after native clearance checks.
	for y in 15:
		for x in 18:
			if y==0 or (x<6 and y<4) or (x<10 and y==14):candidates.append(Vector2i(x,y))
	# Continue the exact reviewed near-street band through the rest of
	# the eligible eastern district. Source excluded park, port, tutorial
	# and ocean sectors remain untouched.
	for y in 15:
		for x in 18:
			var cell:=Vector2i(x,y)
			if (x<10 or y<10) and not candidates.has(cell):candidates.append(cell)
	for cell in candidates:
		if _infill_source_excluded(cell.x,cell.y):continue
		var min_e:=500000.0+cell.x*100.0;var min_n:=7400000.0+cell.y*100.0
		# Every accepted rectangle is wholly inside this inner cell. A
		# road that cannot overlap that superset with the original 4 m
		# margin cannot overlap any candidate rectangle in this cell.
		var envelope:Array=[min_e+2,min_n+2,min_e+98,min_n+98]
		var sector_roads:Array[Dictionary]=[]
		for road in _roads:
			if Layout.overlaps(envelope,road.bounds,4):sector_roads.append(road)
		var occupied:Array[Array]=[]
		for dx in [-1,0,1]:
			for dy in [-1,0,1]:
				for other in occupied_cells.get(cell+Vector2i(dx,dy),[]):
					# Candidate bounds are subsets of envelope. Preserve the
					# original strict 2 m overlap test and candidate order.
					if Layout.overlaps(envelope,other,2.0):occupied.append(other)
		if not occupied_cells.has(cell):occupied_cells[cell]=[]
		for slot in 4:
			var e0:=min_e+float([26,74,26,74][slot]);var n0:=min_n+float([26,26,74,74][slot])
			var seed:=absi(31*cell.x+17*cell.y+13*slot)
			var width:=15.0+float(seed%5);var depth:=15.0+float(int(seed/5)%5)
			var height:=6.0+float(seed%6) if cell.x<10 else 12.0+float(seed%7)
			if cell.y>=10:height=6.0+float(seed%4)
			var done:=false
			for factor in [1.,.85,.70,.55]:
				var w:float=width*factor;var d:float=depth*factor
				for shift in shifts:
					var e:=e0+shift.x;var n:=n0+shift.y
					var b:Array=[e-w*.5,n-d*.5,e+w*.5,n+d*.5]
					if b[0]<min_e+2 or b[1]<min_n+2 or b[2]>min_e+98 or b[3]>min_n+98:continue
					if not _available_provisional_lot(b,reserved,sector_roads):continue
					if Layout.overlaps(b,[500890.0,7400122.75,500910.0,7400134.0],.5):continue
					if occupied.any(func(other):return Layout.overlaps(b,other,2.0)):continue
					var name:="StreetInfill_%d_%d_%d"%[cell.x,cell.y,slot]
					if not _sector_specs.has(cell):_sector_specs[cell]=[]
					_sector_specs[cell].append({"position":Layout.to_local(e,n),"width":w,"height":height,
						"depth":d,"yaw":0.0 if slot<2 else PI,"color":colors[seed%colors.size()],"name":name})
					occupied.append(b);occupied_cells[cell].append(b);_infill_bounds[name]=b;_infill_count+=1;_district_blocks+=1
					done=true;break
				if done:break

	# The wide first avenue has an original protected N=140 corridor.
	# Add small corner-front buildings just beyond its protected edge,
	# where the initial street-level camera previously saw a blank lot.
	# Their windows/signs are shallow visual detail, and the physical
	# footprints still pass the same source-sector and margin checks.
	for avenue in [120,240,360,480]:
		for side in [-1,1]:
			var e:float=500000.0+avenue+side*21.0
			var n:=7400155.5
			var b:Array=[e-9.0,n-6.0,e+9.0,n+6.0]
			var cell:=Layout.sector_at(e,n)
			if _infill_source_excluded(cell.x,cell.y) or not _available_provisional_lot(b,reserved):continue
			var min_e:=500000.0+cell.x*100.0;var min_n:=7400000.0+cell.y*100.0
			if b[0]<min_e+2 or b[1]<min_n+2 or b[2]>min_e+98 or b[3]>min_n+98:continue
			var occupied:Array[Array]=[]
			for dx in [-1,0,1]:
				for dy in [-1,0,1]:occupied.append_array(occupied_cells.get(cell+Vector2i(dx,dy),[]))
			if occupied.any(func(other):return Layout.overlaps(b,other,2.0)):continue
			var name:="StreetInfillCorner_%d_%d_0_%d"%[cell.x,cell.y,2 if side<0 else 0]
			var height:=7.0+float((avenue/120+side+4)%3)
			if not _sector_specs.has(cell):_sector_specs[cell]=[]
			_sector_specs[cell].append({"position":Layout.to_local(e,n),"width":18.0,"height":height,
				"depth":12.0,"yaw":0.0,"color":colors[int(avenue/120+side+5)%colors.size()],"name":name})
			if not occupied_cells.has(cell):occupied_cells[cell]=[]
			occupied_cells[cell].append(b);_infill_bounds[name]=b;_infill_count+=1;_district_blocks+=1


# Bring already planned small infill closer to the pedestrian-facing
# street edge without adding new occupied land. This first round concerns
# only the ordinary Old Center grid; do not fill Port yards or reserves.
func _align_infill_frontages()->void:
	var occupied:Dictionary={}
	for cell in _sector_specs:
		for lot:Dictionary in _sector_specs[cell]:
			var at:=Layout.to_enu(lot.position)
			occupied[lot.name]=[at[0]-float(lot.width)*.5,at[1]-float(lot.depth)*.5,at[0]+float(lot.width)*.5,at[1]+float(lot.depth)*.5]
	var reserved:Array=[500281.0,7400358.0,500419.0,7400450.0]
	for cell in _sector_specs:
		if cell.x>9 or cell.y>9 or _infill_source_excluded(cell.x,cell.y):continue
		for lot:Dictionary in _sector_specs[cell]:
			var name:=String(lot.name)
			if not name.begins_with("StreetInfill_"):continue
			var b:Array=occupied[name]
			var moves:Array[Vector2]=[]
			for road in _roads:
				var r:Array=road.bounds
				if road.axis=="north" and b[1]>=r[1]+7 and b[3]<=r[3]-7:
					if b[0]>r[2]+9.25 and b[0]<=r[2]+13:moves.append(Vector2(r[2]+5-b[0],0))
					if b[2]<r[0]-9.25 and b[2]>=r[0]-13:moves.append(Vector2(r[0]-5-b[2],0))
				elif road.axis=="east" and b[0]>=r[0]+7 and b[2]<=r[2]-7:
					if b[1]>r[3]+9.25 and b[1]<=r[3]+13:moves.append(Vector2(0,r[3]+5-b[1]))
					if b[3]<r[1]-9.25 and b[3]>=r[1]-13:moves.append(Vector2(0,r[1]-5-b[3]))
			moves.sort_custom(func(a:Vector2,z:Vector2):return a.length_squared()<z.length_squared())
			for move in moves:
				var proposal:Array=[b[0]+move.x,b[1]+move.y,b[2]+move.x,b[3]+move.y]
				var min_e:float=500000.0+cell.x*100.0;var min_n:float=7400000.0+cell.y*100.0
				if proposal[0]<min_e+2 or proposal[1]<min_n+2 or proposal[2]>min_e+98 or proposal[3]>min_n+98:continue
				if not _available_provisional_lot(proposal,reserved):continue
				if Layout.overlaps(proposal,[500890.0,7400122.75,500910.0,7400134.0],.5):continue
				var collision:=false
				for other in occupied:
					if other!=name and Layout.overlaps(proposal,occupied[other],2.0):collision=true;break
				if collision:continue
				lot.position=Layout.to_local((proposal[0]+proposal[2])*.5,(proposal[1]+proposal[3])*.5)
				lot.frontage_direction=Vector3(move.x,0,-move.y).normalized().rotated(Vector3.UP,-float(lot.yaw))
				occupied[name]=proposal;_infill_bounds[name]=proposal;_infill_frontage_moves+=1
				break


# The original lot acceptance rules apply to both the existing position
# and the candidate. Do not move or newly fill source-reserved lots.
func _available_provisional_lot(b:Array,reserved:Array,sector_roads:Variant=null)->bool:
	if Layout.overlaps(b,reserved,3):return false
	if Layout.overlaps(b,[500435.0,7400482.0,500489.0,7400528.0],3):return false
	if Layout.overlaps(b,[500604.0,7400468.0,500756.0,7400491.0],3):return false
	# New northern preview lots respect original survey corridors and
	# landmark envelopes. Existing Old Center lots are kept unchanged;
	# blocked source areas are reserved rather than assigned new targets.
	if expand_port_approach and b[1]>7400956.0 and (not expand_connected_east or b[0]<501000.0):
		for reserve in [
			[500285.0,7400985.0,500315.0,7401015.0],
			[500891.0,7400900.0,500909.0,7401139.0],
			[500146.0,7401171.0,500174.0,7401189.0],
			[500307.0,7401272.0,500333.0,7401288.0],
			[500608.0,7401189.0,500752.0,7401211.0],
			[500679.6,7401319.9,500680.4,7401320.1],
			[500469.25,7401308.0,500490.75,7401332.0],
			[500202.0,7401346.0,500338.0,7401474.0]]:
			if Layout.overlaps(b,reserve,3.0):return false
	# Source Waterfront region portal, promenade curb and pier control
	# remain reserved for their actual authored geometry/mission gates.
	if expand_waterfront and b[2]>501000.0:
		for reserve in [[500985.0,7400435.0,501015.0,7400465.0],
			[501160.0,7400218.5,501200.0,7400221.5],
			[501319.6,7400309.6,501320.4,7400310.4]]:
			if Layout.overlaps(b,reserve,3):return false
	if expand_waterfront_east and b[2]>501500.0:
		for reserve in [[501609.6,7400519.6,501610.4,7400520.4],
			[501668.0,7400350.0,501692.0,7400370.0],
			[501808.0,7400630.0,501832.0,7400650.0],
			[501730.0,7400476.0,501754.0,7400500.0],
			[501730.0,7400396.0,501754.0,7400420.0],
			[501674.0,7400438.0,501890.0,7400458.0],
			[501784.0,7400030.0,501796.0,7400950.0],
			[501882.5,7400439.0,501977.5,7400457.0]]:
			if Layout.overlaps(b,reserve,3):return false
	var n:float=(b[1]+b[3])*.5
	var half_depth:float=(b[3]-b[1])*.5
	if b[0]<500420.0 and (absf(n-7400140.0)<half_depth+9.0 or absf(n-7400310.0)<half_depth+9.0 or absf(n-7400362.4)<half_depth+9.0):return false
	for road in (_roads if sector_roads==null else sector_roads):
		if Layout.overlaps(b,road.bounds,4):return false
	return true


# Bounded buildings stream by canonical 100 m ENU sector. Roads and
# their ground collision are never removed under a player or vehicle.
func _observer_enu()->PackedFloat64Array:
	return Layout.to_enu(_car.global_position if _car.occupied else _walker.global_position)

# Corner shops dress only the otherwise blank street-facing flank of
# a provisional outer-bay building. The shallow visual layer stays
# within the existing frontage strip and is not a survey feature.
# Three retail and two industrial original-art styles share local meshes.
var _corner_shop_meshes:Dictionary={}
var _corner_shop_color_material:StandardMaterial3D

func _add_corner_shop(block:Node3D,item:Dictionary)->void:
	var parts:=String(item.name).split("_")
	var bay:=int(parts[4])
	if bay==1:return
	var flank:float=(-1.0 if bay==0 else 1.0)*(1.0 if item.yaw==0.0 else -1.0)
	var style: int=(int(parts[1])+2*int(parts[2])+int(parts[3]))%3
	# The newly opened northern Port retains industrial identity: two
	# generic loading/storefront treatments rather than identical cafes.
	if expand_port_approach and int(parts[2])>=7:
		style=3+(int(parts[1])+int(parts[2])+int(parts[3]))%2
	_add_shop_front(block,style,Vector3(flank*float(item.width)*.5,0,0),flank*PI*.5,"CornerShopFront")

func _add_aligned_shop(block:Node3D,item:Dictionary)->void:
	var facing:Vector3=item.frontage_direction
	var extent:float=float(item.depth) if absf(facing.x)>.5 else float(item.width)
	# Keep the existing, pedestrian-scale storefront completely on its
	# own facade; narrow infill houses retain their original shell.
	if extent<12.2:return
	var parts:=String(item.name).split("_")
	var style:int=(int(parts[1])+2*int(parts[2])+int(parts[3]))%3
	var anchor:=Vector3(facing.x*float(item.width)*.5,0,facing.z*float(item.depth)*.5)
	_add_shop_front(block,style,anchor,atan2(facing.x,facing.z),"AlignedShopFront")

# Only selected provisional Market lots get a pedestrian-scale shop;
# other lots retain their residential fronts. Same cached visual meshes.
var _market_row_door:BoxMesh
var _market_row_frame:BoxMesh
func _add_market_shop(block:Node3D,item:Dictionary)->void:
	var id:=int(String(item.name).get_slice("_",1))
	var row_house:=String(item.name).begins_with("MarketRow_")
	var facing:Vector3=item.market_frontage_direction
	var extent:float=float(item.depth) if absf(facing.x)>.5 else float(item.width)
	var anchor:=Vector3(facing.x*float(item.width)*.5,0,facing.z*float(item.depth)*.5)
	var angle:=atan2(facing.x,facing.z)
	if Layout.to_enu(item.position)[1]>=7401000.0:
		_add_shop_front(block,3+id%2,anchor,angle,"MarketShopFront")
		if extent<12.2:block.get_node("MarketShopFront").scale.x=extent/12.2
		return
	if row_house and id%3==0:
		# Simple residential entrances alternate with shopfronts. Two
		# shared visual meshes only, never new collision geometry.
		if _market_row_door==null:
			_market_row_door=BoxMesh.new();_market_row_door.size=Vector3(.92,2.05,.055)
			_market_row_frame=BoxMesh.new();_market_row_frame.size=Vector3(1.16,2.2,.08)
		var entry:=Node3D.new();entry.name="MarketResidentialEntry";entry.position=anchor;entry.rotation.y=angle
		block.add_child(entry)
		for record in [[_market_row_frame,_trim,Vector3(0,1.1,.035)],[_market_row_door,_steel,Vector3(0,1.025,.095)]]:
			var part:=MeshInstance3D.new();part.mesh=record[0];part.material_override=record[1];part.position=record[2]
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;entry.add_child(part)
		return
	if id%3==0 or (not row_house and extent<12.2):return
	_add_shop_front(block,int(id/3.0)%3,anchor,angle,"MarketShopFront")
	if row_house and extent<12.2:
		# Narrow small businesses still have a clear, readable door;
		# the entire cached frontage stays within the physical facade.
		block.get_node("MarketShopFront").scale.x=extent/12.2

func _add_shop_front(block:Node3D,style:int,origin:Vector3,angle:float,node_name:String)->void:
	var shop:=Node3D.new();shop.name=node_name
	shop.position=origin
	shop.rotation.y=angle
	block.add_child(shop)
	if _corner_shop_meshes.has(style):
		for record:Dictionary in _corner_shop_meshes[style]:
			var geometry:=MeshInstance3D.new()
			geometry.mesh=record.mesh;geometry.material_override=record.material
			geometry.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shop.add_child(geometry)
		return
	var painted:=_surface(Color(["#696e59","#865f4d","#597077","#7b735c","#5b7373"][style]))
	var border:=_surface(Color("#c3b79c"))
	var industrial_panel:StandardMaterial3D
	if style>=3:industrial_panel=_surface(Color("#525b5a"))
	_begin_building_batch()
	for x in [-4.0,4.0]:
		# 1.8 m show windows and a 2.35 m entry at pedestrian scale.
		_box_batched(shop,Vector3(x,1.47,.045),Vector3(3.8,1.85,.10),border,false,false)
		_box_batched(shop,Vector3(x,1.47,.106),Vector3(3.46,1.52,.045),industrial_panel if style>=3 else _glass,false,false)
		if style>=3:
			for y in [1.05,1.47,1.89]:
				_box_batched(shop,Vector3(x,y,.138),Vector3(3.46,.065,.04),_trim,false,false)
		else:
			_box_batched(shop,Vector3(x,1.47,.138),Vector3(.09,1.52,.04),_trim,false,false)
		_box_batched(shop,Vector3(x,.48,.10),Vector3(3.8,.16,.16),_trim,false,false)
		_box_batched(shop,Vector3(x,2.78,.075),Vector3(3.8,.48,.15),painted,false,false)
	_box_batched(shop,Vector3(0,1.20,.105),Vector3(1.34,2.35,.17),_steel,false,false)
	_box_batched(shop,Vector3(0,1.64,.202),Vector3(.86,1.20,.025),_glass,false,false)
	_box_batched(shop,Vector3(.45,1.06,.21),Vector3(.12,.065,.035),border,false,false)
	_flush_building_batch(shop)
	# All five source materials share untextured roughness and UV
	# settings; only their exact 8-bit palette colors differ. Keep
	# every indexed vertex/normal/UV and triangle, combining colors
	# into one immutable surface per shop style instead of five draws.
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var colors:=PackedColorArray()
	for geometry:MeshInstance3D in shop.get_children():
		var mat:=geometry.material_override as StandardMaterial3D
		assert(mat.albedo_texture==null and is_equal_approx(mat.roughness,.94))
		for surface in geometry.mesh.get_surface_count():
			var arrays:=geometry.mesh.surface_get_arrays(surface)
			var offset:=vertices.size()
			vertices.append_array(arrays[Mesh.ARRAY_VERTEX])
			normals.append_array(arrays[Mesh.ARRAY_NORMAL])
			uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
			for i in arrays[Mesh.ARRAY_VERTEX].size():colors.append(mat.albedo_color)
			for index in arrays[Mesh.ARRAY_INDEX]:indices.append(offset+index)
		geometry.free()
	_append_shop_lettering(style,vertices,normals,uvs,colors,indices)
	var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uvs
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	var merged:=ArrayMesh.new()
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	if _corner_shop_color_material==null:
		_corner_shop_color_material=_surface(Color.WHITE)
		_corner_shop_color_material.vertex_color_use_as_albedo=true
		_corner_shop_color_material.vertex_color_is_srgb=RenderingServer.get_current_rendering_method()=="gl_compatibility"
	var detail:=MeshInstance3D.new()
	detail.mesh=merged;detail.material_override=_corner_shop_color_material
	detail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shop.add_child(detail)
	_corner_shop_meshes[style]=[{"mesh":merged,"material":_corner_shop_color_material}]



# Original, generic Portuguese storefront labels. The deliberately
# coarse 5x7 lettering is clipped to the two decorative fascia faces.
# It shares the shop's one mesh/material, with no label node, collider,
# survey target, dynamic text rasterization or additional draw call.
const SHOP_LETTERS := {
	"A":[14,17,17,31,17,17,17], "C":[14,17,16,16,16,17,14],
	"D":[30,17,17,17,17,17,30], "E":[31,16,16,30,16,16,31],
	"É":[2,4,31,16,30,16,31], "F":[31,16,16,30,16,16,16],
	"I":[31,4,4,4,4,4,31], "M":[17,27,21,21,17,17,17],
	"N":[17,25,21,19,17,17,17], "O":[14,17,17,17,17,17,14],
	"P":[30,17,17,30,16,16,16], "R":[30,17,17,30,20,18,17],
	"S":[15,16,16,14,1,1,30], "T":[31,4,4,4,4,4,4],
	"U":[17,17,17,17,17,17,14], "Ç":[14,17,16,16,17,14,4],
	"G":[14,17,16,23,17,17,14], "X":[17,17,10,4,10,17,17],
	"Z":[31,1,2,4,8,16,31], "Ó":[2,4,14,17,17,17,14],
}
const SHOP_WORDS := [["CAFÉ","PADARIA"],["MERCADO","FRUTAS"],["OFICINA","PEÇAS"],
	["DEPÓSITO","CARGA"],["ARMAZÉM","CAIXAS"]]

func _append_shop_lettering(style:int,vertices:PackedVector3Array,normals:PackedVector3Array,
		uvs:PackedVector2Array,colors:PackedColorArray,indices:PackedInt32Array)->void:
	var pixel:=.048
	var ink:=Color("#eadfbc")
	for side in 2:
		var word:String=SHOP_WORDS[style][side]
		var start_x:=(-4.0 if side==0 else 4.0)-float(word.length()*6-1)*pixel*.5
		for i in word.length():
			var rows:Array=SHOP_LETTERS[word[i]]
			for row in 7:
				var column:=0
				while column<5:
					if (int(rows[row]) & (1 << (4-column)))==0:column+=1;continue
					var first:=column
					column+=1
					while column<5 and (int(rows[row]) & (1 << (4-column)))!=0:column+=1
					var x:=start_x+float(i*6+first)*pixel
					var right:=start_x+float(i*6+column)*pixel
					var y:=2.78+3.5*pixel-float(row+1)*pixel
					var offset:=vertices.size()
					for p in [Vector3(x,y,.152),Vector3(right,y,.152),Vector3(right,y+pixel,.152),Vector3(x,y+pixel,.152)]:
						vertices.append(p);normals.append(Vector3.BACK);uvs.append(Vector2(p.x,p.y));colors.append(ink)
					for index in [0,2,1,0,3,2]:indices.append(offset+index)


func _freight_shell(item:Dictionary)->Node3D:
	var root:=Node3D.new();root.position=item.position;root.rotation.y=item.yaw;add_child(root)
	var w:float=item.width;var h:float=item.height;var d:float=item.depth
	var wall:=_surface(Color(item.color),.22,29)
	_uv_box(root,Vector3(0,h*.5,0),Vector3(w,h,d),wall,true,29)
	_box(root,Vector3(0,h+.12,0),Vector3(w,.24,d),_steel)
	# A generic pair of industrial loading doors, with horizontal ribs.
	for x in [-w*.23,w*.23]:
		for sign in [-1.0,1.0]:
			var depth:float=sign*(d*.5+.045)
			_box(root,Vector3(x,2.4,depth),Vector3(minf(5.2,w*.38),4.8,.09),_trim)
			_box(root,Vector3(x,2.4,depth+sign*.055),Vector3(minf(4.8,w*.34),4.35,.025),_steel)
			for line in 6:
				_box(root,Vector3(x,.55+float(line)*.72,depth+sign*.075),Vector3(minf(4.8,w*.34),.035,.025),_trim)
	return root


func _load_sector(cell:Vector2i)->void:
	if _sector_nodes.has(cell) or not _sector_specs.has(cell):return
	var holder:=Node3D.new();holder.name="Sector_%d_%d"%[cell.x,cell.y]
	add_child(holder);_sector_nodes[cell]=holder
	for item:Dictionary in _sector_specs[cell]:
		var block:=_freight_shell(item) if item.get("freight_warehouse",false) else _building(item.position,item.width,item.height,item.depth,item.yaw,item.color,"")
		block.name=item.name
		block.reparent(holder,true)
		if String(item.name).begins_with("PreviewBuilding_") or String(item.name).begins_with("StreetInfillCorner_"):_add_corner_shop(block,item)
		elif item.has("frontage_direction"):_add_aligned_shop(block,item)
		elif item.has("market_frontage_direction"):_add_market_shop(block,item)

# The northern half is a separate rectangle, not Serra. Match the
# source radius and stable row-major ordering across the owned union.
func _wanted_cells(e:float,n:float)->Array[Vector2i]:
	var wanted:=Stream.wanted(e,n,_active_bounds())
	if expand_connected_east:
		wanted.append_array(Stream.wanted(e,n,[500000.0,7401000.0,501000.0,7401500.0]))
	if expand_market_east:wanted.append_array(Stream.wanted(e,n,_market_bounds()))
	return wanted

func _stream_initial()->void:
	var p:=_observer_enu()
	_last_stream_cell=Layout.sector_at(p[0],p[1])
	_wanted=_wanted_cells(p[0],p[1])
	for cell in _wanted:_load_sector(cell)
	_pending_sectors=Stream.missing(_wanted,_sector_specs,_sector_nodes)

func _stream_step()->void:
	var p:=_observer_enu()
	var cell:=Layout.sector_at(p[0],p[1])
	_stream_counter+=1
	# Refresh on cell crossing and once every 30 physics ticks:
	# motion within a cell can also bring a sector across the radius.
	if cell!=_last_stream_cell or _stream_counter>=30:
		_stream_counter=0;_last_stream_cell=cell
		_wanted=_wanted_cells(p[0],p[1])
		for active in _sector_nodes.keys():
			if Stream.sector_distance_squared(p[0],p[1],active)>Stream.UNLOAD_M*Stream.UNLOAD_M:
				var holder:Node3D=_sector_nodes[active]
				_sector_nodes.erase(active);holder.queue_free()
		_pending_sectors=Stream.missing(_wanted,_sector_specs,_sector_nodes)
	# Same nearest-first rule, including dynamic distance within a cell.
	# Empty/loaded sectors need not be visited again on every physics tick.
	if not _pending_sectors.is_empty():
		var nearest:Variant=Stream.take_nearest(_pending_sectors,p[0],p[1])
		if nearest!=null:_load_sector(nearest)

func _build_city_hall()->void:
	# Original authored City Hall visual anchor and envelope, not a
	# new commission or interactable interior.
	var hall:=Layout.to_local(Layout.CITY_HALL[0],Layout.CITY_HALL[1],Layout.CITY_HALL[2])
	var marble:=_surface(Color(0.84,0.82,0.78),.23,33)
	var dome:=_surface(Color(0.24,0.46,0.40))
	# Original CityHall_Main is the only source Hall obstacle.
	# Clip the purely visual plaza at the existing E480 avenue curb
	# (E473.25), instead of blocking a paved through-route with it.
	var plaza_width:=473.25-441.0
	_box(self,hall+Vector3(-21.0+plaza_width*.5,.17,0),Vector3(plaza_width,.35,36),_concrete).name="CityHallPlaza"
	_box(self,hall+Vector3(0,.55,12),Vector3(26,.8,8),_concrete).name="CityHallSteps"
	_box(self,hall+Vector3(0,6.4,-2),Vector3(28,12,20),marble).name="CityHallMain"
	var body:=StaticBody3D.new();body.name="CityHallMainCollider"
	body.position=Layout.to_local(500462,7400507,106.4)
	var collider:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(28,12.8,20);collider.shape=shape;body.add_child(collider)
	add_child(body)
	for x in [-10.0,-6.0,-2.0,2.0,6.0,10.0]:
		_park_cylinder("CityHallColumn",hall+Vector3(x,6.2,9.5),.45,.55,10.5,8,marble)
	_box(self,hall+Vector3(0,12.2,9.5),Vector3(26,1.8,3.2),marble).name="CityHallPortico"
	_park_cylinder("CityHallDome",hall+Vector3(0,15.5,-2),5.5,6.2,6.5,10,dome)
	var label:=Label3D.new();label.text="PREFEITURA";label.font_size=60;label.pixel_size=.015
	label.position=hall+Vector3(0,10.2,8.45);add_child(label)


func _build_park()->void:
	var lawn:=_surface(Color("#65764c"),.29,42)
	# Exact original park envelope, split at the avenue to keep
	# both road legs visible during this provisional district increment.
	for b in [[500285.0,7400366.0,500353.25,7400446.0],[500366.75,7400366.0,500415.0,7400446.0]]:
		_rect_box("CentralParkLawn",b,.035,.035,lawn)
	var park:=Layout.to_local(Layout.PARK[0],Layout.PARK[1])
	var font:=Label3D.new()
	font.text="PRAÇA CENTRAL"
	font.font_size=48;font.pixel_size=.012
	font.position=park+Vector3(0,1.5,6)
	font.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	add_child(font)
	# Original crossed footpaths, clipped around the actual avenue.
	for b in [[500347.75,7400373.0,500352.25,7400447.0],
			[500288.0,7400407.75,500353.25,7400412.25],
			[500366.75,7400407.75,500412.0,7400412.25]]:
		_rect_box("CentralParkPath",b,.065,.04,_concrete)
	_park_cylinder("CentralParkFountain",park+Vector3.UP*.35,4.5,4.8,.7,14,_concrete)
	var water:=_surface(Color("#537c85"))
	water.roughness=.5
	_park_cylinder("FountainWater",park+Vector3.UP*.55,4.0,4.0,.4,14,water)
	_park_cylinder("FountainColumn",park+Vector3.UP*2.0,.9,1.3,2.8,8,_concrete)
	# Small ornamental plantings stay outside both source road strips
	# and the clear footpaths; they are provisional art, not landmarks.
	var bark:=_surface(Color("#6b5039"))
	var leaves:=_surface(Color("#556c3e"))
	for e in [500299.0,500332.0,500387.0,500402.0]:
		for n in [7400385.0,7400435.0]:
			var point:=Layout.to_local(e,n)
			_park_cylinder("ParkTreeTrunk",point+Vector3.UP*2.0,.16,.21,4.0,7,bark)
			var crown:=SphereMesh.new();crown.radius=2.4;crown.height=4.5;crown.radial_segments=10;crown.rings=5
			var tree:=MeshInstance3D.new();tree.mesh=crown;tree.material_override=leaves
			tree.position=point+Vector3.UP*4.9;tree.name="ParkTreeCrown";add_child(tree)
	var body:=StaticBody3D.new();body.position=park+Vector3.UP*1.2;add_child(body)
	var collider:=CollisionShape3D.new()
	var shape:=BoxShape3D.new();shape.size=Vector3(8.5,2.8,8.5)
	collider.shape=shape;body.add_child(collider)


func _park_cylinder(label:String,at:Vector3,top:float,bottom:float,height:float,sides:int,mat:StandardMaterial3D)->void:
	var cylinder:=CylinderMesh.new()
	cylinder.top_radius=top;cylinder.bottom_radius=bottom;cylinder.height=height;cylinder.radial_segments=sides
	var visual:=MeshInstance3D.new()
	visual.mesh=cylinder;visual.material_override=mat
	visual.position=at;visual.name=label
	add_child(visual)


# The full neutral tutorial block is copied from the source manifest.
# No story mission credit, geographic scaling or guessed feature IDs.
func _build_original_commerce_block()->void:
	var manifest:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://city/original_commerce_block.json"))
	assert(manifest is Dictionary and manifest.objects.size()==48)
	var holder:=Node3D.new();holder.name="OriginalCommerceBlock";add_child(holder)
	var materials:Dictionary={"asphalt":_asphalt,"concrete":_concrete,"glass":_glass,
		"water":_surface(Color("#607d86"),.3,22),"metal":_steel}
	var shells:Array[Color]=[Color("#9b8577"),Color("#8b9383"),Color("#a39a86"),Color("#78867f"),Color("#a58675")]
	for row in manifest.objects:
		var obj:=Node3D.new();obj.name=row.id;holder.add_child(obj)
		var at:Array=row.position_enu;var size:Array=row.size_enu
		obj.position=Layout.to_local(at[0],at[1],at[2])
		obj.set_meta("source_surface_ids",row.surface_ids)
		obj.set_meta("source_tags",row.tags)
		obj.set_meta("source_id",row.id)
		var mat:StandardMaterial3D=materials.get(row.material,_concrete)
		if row["class"]=="building_shell":mat=_surface(shells[int(String(row.id).right(2))%shells.size()],.32,29)
		var mesh:=_uv_box(obj,Vector3.ZERO,Vector3(size[0],size[2],size[1]),mat,row.collision,28.0)
		mesh.name="SourceGeometry"
		if row.collision:obj.get_child(1).name="SourceCollision"
		if row["class"]=="ground":mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if row["class"]=="building_shell":
			# Above the 2 m survey panel, dress the exact 8×10×8 m
			# building shell without adding a collision or target.
			var detail:=Node3D.new();detail.name="CommerceUpperWindows";obj.add_child(detail)
			_begin_building_batch()
			for level in [-1.2,1.45]:
				for side in [-1.,1.]:
					for x in [-2.0,2.0]:
						_box_batched(detail,Vector3(x,level,side*5.04),Vector3(1.48,1.64,.1),_trim,false,false)
						_box_batched(detail,Vector3(x,level,side*5.11),Vector3(1.25,1.38,.045),_glass,false,false)
					for z in [-2.5,2.5]:
						_box_batched(detail,Vector3(side*4.04,level,z),Vector3(.10,1.64,1.48),_trim,false,false)
						_box_batched(detail,Vector3(side*4.11,level,z),Vector3(.045,1.38,1.25),_glass,false,false)
			_box_batched(detail,Vector3(0,3.86,0),Vector3(8.14,.17,10.14),_trim,false,false)
			_flush_building_batch(detail)
	# The tutorial ground is U=100.0, 0.36 m above the preview avenue.
	# Explicit shallow non-source approaches preserve both original
	# heights; their collision continues below the flat ground to
	# remove the exposed triangle-edge snag at the low end.
	var approach:=Node3D.new();approach.name="CommerceApproach";holder.add_child(approach)
	var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var collision:=PackedVector3Array()
	for axis in [0,1]:
		for run in [6.0,12.0]:
			var end_u:float=100.0-.06*run
			var v:Array=[]
			if axis==0:
				v=[Layout.to_local(500000,7400060,100),Layout.to_local(500240,7400060,100),
					Layout.to_local(500240,7400060+run,end_u),Layout.to_local(500000,7400060+run,end_u)]
			else:
				v=[Layout.to_local(500240,7400000,100),Layout.to_local(500240,7400060,100),
					Layout.to_local(500240+run,7400060,end_u),Layout.to_local(500240+run,7400000,end_u)]
			for i in ([0,2,1,0,3,2] if axis==0 else [0,1,2,0,2,3]):
				if run==6.0:
					surface.set_normal(Vector3(0,1,-.06).normalized() if axis==0 else Vector3(.06,1,0).normalized())
					surface.set_uv(Vector2(v[i].x,v[i].z)*.2);surface.add_vertex(v[i])
				else:collision.append(v[i])
	var corner:=[Layout.to_local(500240,7400060,100),Layout.to_local(500246,7400060,99.64),
		Layout.to_local(500246,7400066,99.64),Layout.to_local(500240,7400066,99.64)]
	for i in [0,2,1,0,3,2]:
		surface.set_normal(Vector3.UP);surface.set_uv(Vector2(corner[i].x,corner[i].z)*.2);surface.add_vertex(corner[i]);collision.append(corner[i])
	var view:=MeshInstance3D.new();view.name="ApproachSurface";view.mesh=surface.commit();view.material_override=_asphalt;approach.add_child(view)
	var body:=StaticBody3D.new();body.name="ApproachCollision";approach.add_child(body)
	var shape:=ConcavePolygonShape3D.new();shape.set_faces(collision);shape.backface_collision=true
	var collider:=CollisionShape3D.new();collider.shape=shape;body.add_child(collider)


# Collision surface follows the source SampleDriveableElevationEnu
# (not the decorative approximation of the original visible deck).
# Existing E1800 avenue passes below the elevated deck.
func _build_waterfront_bridge()->void:
	var parent:=Node3D.new();parent.name="WaterfrontBridge";add_child(parent)
	var mat:=_surface(Color("#464b49"),.37,42)
	var steel:=_surface(Color("#366858"))
	var cable:=_surface(Color("#454b49"))
	var yellow:=_surface(Color("#c3a24c"))
	var builder:=SurfaceTool.new();builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points:=[Vector2(1734,Layout.ORIGIN[2]),Vector2(1740,100.0),
		Vector2(1810,105.2),Vector2(1880,100.0),Vector2(1882.5,100.75) if expand_waterfront_pier else Vector2(1886,Layout.ORIGIN[2])]
	for i in range(points.size()-1):
		var a:Vector2=points[i];var b:Vector2=points[i+1]
		var v:=[Layout.to_local(500000+a.x,7400440,a.y),Layout.to_local(500000+b.x,7400440,b.y),
			Layout.to_local(500000+b.x,7400456,b.y),Layout.to_local(500000+a.x,7400456,a.y)]
		var normal:=Vector3(-(b.y-a.y)/(b.x-a.x),1,0).normalized()
		for index in [0,2,1,0,3,2]:
			var point:Vector3=v[index]
			builder.set_normal(normal);builder.set_uv(Vector2(point.x,point.z)*.14);builder.add_vertex(point)
	var deck:=MeshInstance3D.new();deck.name="SourceHeightDeck"
	deck.mesh=builder.commit();deck.material_override=mat;parent.add_child(deck)
	var body:=StaticBody3D.new();body.name="SourceHeightDeckCollider";parent.add_child(body)
	var shape:=deck.mesh.create_trimesh_shape();shape.backface_collision=true
	if expand_connected_east:
		# Extend the first slope plane under the existing flat ground.
		# The visual deck and all source elevations remain unchanged;
		# the collision mesh no longer has an exposed triangle edge at
		# E=1734 that can catch the box-shaped car at shallow approach angles.
		var solid_points:=points.duplicate()
		solid_points[0]=Vector2(1728,Layout.ORIGIN[2]-.36)
		var faces:=PackedVector3Array()
		for i in range(solid_points.size()-1):
			var a:Vector2=solid_points[i];var b:Vector2=solid_points[i+1]
			var v:=[Layout.to_local(500000+a.x,7400440,a.y),Layout.to_local(500000+b.x,7400440,b.y),
				Layout.to_local(500000+b.x,7400456,b.y),Layout.to_local(500000+a.x,7400456,a.y)]
			for index in [0,2,1,0,3,2]:faces.append(v[index])
		shape=ConcavePolygonShape3D.new()
		shape.set_faces(faces);shape.backface_collision=true
	var coll:=CollisionShape3D.new();coll.shape=shape;body.add_child(coll)
	# Painted center line and slender rails follow the same slope; no
	# invented survey target or mission transfer is added.
	for pair in [[1734.0,Layout.ORIGIN[2],1740.0,100.0],[1740.0,100.0,1810.0,105.2],
			[1810.0,105.2,1880.0,100.0],[1880.0,100.0,1882.5,100.75] if expand_waterfront_pier else [1880.0,100.0,1886.0,Layout.ORIGIN[2]]]:
		var slope:=atan2(pair[3]-pair[1],pair[2]-pair[0])
		var length:=Vector2(pair[2]-pair[0],pair[3]-pair[1]).length()
		var center:float=(pair[0]+pair[2])*.5
		var u:float=(pair[1]+pair[3])*.5
		var line:=_box(parent,Layout.to_local(500000+center,7400448,u+.018),Vector3(length,.024,.32),yellow)
		line.rotation.z=slope
		if pair[0]>=1740 and pair[2]<=1880:
			for n in [7400441.2,7400454.8]:
				var rail:=_box(parent,Layout.to_local(500000+center,n,u+.65),Vector3(length,1.0,.35),steel)
				rail.rotation.z=slope
	for e in [501780.0,501840.0]:
		for n in [7400441.5,7400454.5]:
			_box(parent,Layout.to_local(e,n,109),Vector3(1.6,18,1.6),steel)
			var tower:=StaticBody3D.new();tower.name="SourceBridgeTowerCollider";tower.position=Layout.to_local(e,n,104)
			var collider:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(1.6,14,1.6);collider.shape=box
			tower.add_child(collider);parent.add_child(tower)
			for sign in [-1.0,1.0]:
				var strut:=_box(parent,Layout.to_local(e+sign*11,n,111.4),Vector3(26,.16,.16),cable)
				strut.rotation.z=deg_to_rad(sign*30)
		_box(parent,Layout.to_local(e,7400448,117.5),Vector3(1.6,1.8,14.5),steel)

# Original pier and boat visual geometry from the pinned Waterfront
# landmark builder. The shoreline clipping, safety rail and short deck
# connector are explicit provisional OTA traversal adaptations. Do not
# treat them as authored survey targets, a campaign unlock, or exact
# original collision geometry beyond the source bridge elevation.
func _build_waterfront_pier()->void:
	var parent:=Node3D.new();parent.name="WaterfrontPier";add_child(parent)
	var water:=_surface(Color("#587a83"),.12,42)
	var wood:=_surface(Color("#8b674a"),.21,18)
	var steel:=_surface(Color("#3e5550"))
	var white:=_surface(Color("#d7dedb"))
	var teal:=_surface(Color("#357e8b"))
	var cabin:=_surface(Color("#394b50"))
	var yellow:=_surface(Color("#d4bc58"))
	# Water only beyond E1880; all canonical road strips end at or
	# before E1860. The bounded underwater floor is not a driving route.
	var shore:=_box(parent,Layout.to_local(501940,7400500,97.6),Vector3(120,.18,1000),water)
	shore.name="ProvisionalWaterfrontWater";shore.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(parent,Layout.to_local(501940,7400500,96.9),Vector3(120,.3,1000),_concrete,true).name="PreviewWaterBed"
	_box(parent,Layout.to_local(501930,7400448,100.3),Vector3(95,.9,18),wood,true).name="OriginalPierDeck"
	# Distinct provisional safety rails keep the preview on the deck
	# and stop the player from driving into the unfinished shoreline.
	for n in [7400439.4,7400456.6]:
		_box(parent,Layout.to_local(501930,n,101.2),Vector3(95,.9,.18),steel,true)
	_box(parent,Layout.to_local(501977.4,7400448,101.2),Vector3(.18,.9,17.2),steel,true)
	for span in [[7400000.0,7400439.0],[7400457.0,7401000.0]]:
		_box(parent,Layout.to_local(501879.7,(span[0]+span[1])*.5,100.1),Vector3(.30,1.2,span[1]-span[0]),steel,true)
	# Exact visible survey boat components, floating in the provisional
	# water, no vehicle or gameplay/mission interaction.
	var boat:=Layout.to_local(501945,7400468,98.4)
	_box(parent,boat+Vector3(0,.6,0),Vector3(11.5,1.8,4.2),white).name="OriginalSurveyBoatHull"
	_box(parent,boat+Vector3(0,1.1,0),Vector3(11.6,.35,4.3),teal).name="OriginalSurveyBoatStripe"
	_box(parent,boat+Vector3(-1.2,1.8,0),Vector3(4.2,1.6,2.8),cabin).name="OriginalSurveyBoatCabin"
	_box(parent,boat+Vector3(-1.2,3.2,0),Vector3(.25,2.2,.25),yellow).name="OriginalSurveyBoatMast"

# Pinned RegionalCityExpansion warehouse boxes are source geometry;
# this separate approach preview does not activate the survey targets,
# semantic campaign portal, viaduct or tunnel.
func _build_port_approach_warehouses()->void:
	var metal:=_surface(Color("#848981"),.23,29)
	var concrete:=_surface(Color("#95918b"),.23,33)
	_box(self,Layout.to_local(500160,7401180,104),Vector3(28,9,18),metal,true).name="port_warehouse_01"
	_box(self,Layout.to_local(500320,7401280,104),Vector3(26,8,16),concrete,true).name="port_warehouse_02"
	# Source warehouse base is U=100 m, the preview avenue floor is
	# U=99.64 m. Fill the gap without shifting the authored box.
	_box(self,Layout.to_local(500320,7401280,99.82),Vector3(26,.36,16),concrete,true).name="PortWarehouse02Support"

# First 0.5 km² western Market Quarter increment. The source western
# roads have 240 m grid spacing, not the eastern 120 m spacing.
var _market_roads:Array[Dictionary]=[]
var _market_lots:=0
var _market_frontage_lots:=0
var _market_row_lots:=0
func _build_market_east()->void:
	# Preserve the actual south access strip outside the nominal mapped
	# city, and the source west ground top of 99.72 m.
	var extent:=_market_extent()
	var west:=_market_west()
	var width:=500000.0-west
	var ground:=_uv_box(self,Layout.to_local(west+(width-6)*.5,7400000+(extent-24)*.5,99.62),Vector3(width-6,.2,extent+24),_concrete,false,33)
	ground.name="MarketGround";ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The original west ground is 8 cm above the current east plane.
	# This preview connects the two by a 6 m, 1.33% seam approach.
	# Build a continuous surface collider with no exposed vertical lip.
	var seam:=SurfaceTool.new();seam.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces:=PackedVector3Array()
	for pair in [[-width,.08,-6.0,.08],[-6.0,.08,0.0,0.0],[0.0,0.0,6.0,-.08]]:
		var v:Array=[Vector3(pair[0],pair[1],24),Vector3(pair[2],pair[3],24),
			Vector3(pair[2],pair[3],-extent),Vector3(pair[0],pair[1],-extent)]
		var normal:=Vector3(-(pair[3]-pair[1])/(pair[2]-pair[0]),1,0).normalized()
		for i in [0,2,1,0,3,2]:
			var point:Vector3=v[i];faces.append(point)
			if pair[0]==-6.0:
				seam.set_normal(normal);seam.set_uv(Vector2(point.x,point.z)*.14);seam.add_vertex(point)
	var surface:=MeshInstance3D.new();surface.name="MarketSeamApproach";surface.mesh=seam.commit();surface.material_override=_concrete
	surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(surface)
	var body:=StaticBody3D.new();body.name="MarketContinuousGround";add_child(body)
	var coll:=CollisionShape3D.new();var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(faces);shape.backface_collision=true;coll.shape=shape;body.add_child(coll)
	for row in Layout.clipped_roads([west,7399976.0,500000.0,7400000.0+extent]):
		if not String(row.id).begins_with("west_"):continue
		_market_roads.append(row)
		_roads.append(row)
	for row in _market_roads:
		var b:Array=row.bounds
		var y:=.18 if row.axis=="east" else .20
		_rect_box(row.id,b,y,.03,_asphalt).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var stripe:Array=b.duplicate()
		if row.axis=="east":
			var n:float=(b[1]+b[3])*.5
			stripe[1]=n-.12;stripe[3]=n+.12
		else:
			var e:float=(b[0]+b[2])*.5
			stripe[0]=e-.12;stripe[2]=e+.12
		_rect_box(row.id+"_marking",stripe,y+.06,.03,_paint).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# West sidewalks run along the source corridors, not new roads.
		for side in [-1,1]:
			var walk:Array=b.duplicate()
			if row.axis=="east":
				var edge:float=b[1] if side<0 else b[3]
				walk[1]=edge-3.5 if side<0 else edge;walk[3]=edge if side<0 else edge+3.5
			else:
				var edge:float=b[0] if side<0 else b[2]
				walk[0]=edge-3.5 if side<0 else edge;walk[2]=edge if side<0 else edge+3.5
			if walk[0]>=west and walk[2]<=500000 and walk[1]>=7399976 and walk[3]<=7400000.0+extent:
				var axis:int=0 if row.axis=="east" else 1
				var spans:Array=[[walk[axis],walk[axis+2]]]
				for cross in _market_roads:
					if cross.axis==row.axis or not Layout.overlaps(walk,cross.bounds):continue
					var split:Array=[]
					for span in spans:
						var lo:float=cross.bounds[axis];var hi:float=cross.bounds[axis+2]
						if span[0]<lo:split.append([span[0],minf(span[1],lo)])
						if span[1]>hi:split.append([maxf(span[0],hi),span[1]])
					spans=split
				for span in spans:
					if span[1]-span[0]<.01:continue
					var part:Array=walk.duplicate();part[axis]=span[0];part[axis+2]=span[1]
					_rect_box("MarketSidewalk",part,.12,.06,_sidewalk_surface).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Original western traffic network visit spur: E499272, N7400347.75 to N7400341.
	_rect_box("MarketEntranceSpur",[499271.0,7400341.0,499273.0,7400347.75],.12,.06,_sidewalk_surface).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Authored original Market Hall: 32×6×16 m solid main hall, 5.5×8×5.5
	# m solid tower, original roof and seven alternating awnings.
	var hall:=Node3D.new();hall.name="OriginalMarketHall"
	hall.position=Layout.to_local(Layout.MARKET[0],Layout.MARKET[1],Layout.MARKET[2]);add_child(hall)
	_box(hall,Vector3(0,3,0),Vector3(32,6,16),_surface(Color("#e3bd86")),true).name="Hall"
	_box(hall,Vector3(0,6.4,0),Vector3(35,.9,18.5),_surface(Color("#ad5038"))).name="Roof"
	_box(hall,Vector3(11,10,0),Vector3(5.5,8,5.5),_surface(Color("#f1d298")),true).name="Tower"
	for i in range(-3,4):
		_box(hall,Vector3(i*4.4,3.8,-9),Vector3(4.4,.5,3.5),_surface(Color("#c2523c" if i%2==0 else "#efdaa9"))).name="Awning_%d"%(i+3)
	var label:=Label3D.new();label.text="MERCADO MUNICIPAL";label.position=Vector3(0,5,-11)
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;label.visibility_range_end=90
	label.font_size=36;label.pixel_size=.018;hall.add_child(label)
	var trim:=_surface(Color("#b87542"));var glass:=_surface(Color("#455a54"))
	for z in [-4.8,4.8]:
		_box(hall,Vector3(-16.035,2.45,z),Vector3(.075,2.5,3.9),trim).name="WestWindowFrame"
		_box(hall,Vector3(-16.09,2.43,z),Vector3(.045,2.18,3.55),glass).name="WestWindow"
	_box(hall,Vector3(-16.09,1.30,0),Vector3(.16,2.55,2.4),_surface(Color("#665d45"))).name="WestMarketDoor"
	var sign:=Label3D.new();sign.text="MERCADO";sign.position=Vector3(-16.22,4.60,0)
	sign.rotation.y=-PI/2;sign.font_size=48;sign.pixel_size=.025;sign.outline_size=4
	sign.modulate=Color("#fff0bc");hall.add_child(sign)


func _build_market_curbside()->void:
	var holder:=Node3D.new();holder.name="MarketCurbsideParking";add_child(holder)
	var pads:=ParkingPaintMesh.new();var buffers:=ParkingPaintMesh.new();var lines:=ParkingPaintMesh.new()
	for road in _market_roads:
		var b:Array=road.bounds;var east:bool=road.axis=="east"
		var axis:int=0 if east else 1;var cross_axis:=1-axis
		var center:float=(b[cross_axis]+b[cross_axis+2])*.5
		# Use the original, not clipped, street center for the lane bands.
		for original in Layout.road_strips():
			if original.id==road.id:center=(original.bounds[cross_axis]+original.bounds[cross_axis+2])*.5;break
		var spans:Array=[[b[axis]+5,b[axis+2]-5]]
		for cross in _market_roads:
			if cross.axis==road.axis or not Layout.overlaps(b,cross.bounds):continue
			var split:Array=[];var middle:float=(cross.bounds[axis]+cross.bounds[axis+2])*.5
			for span in spans:
				if span[0]<middle-12:split.append([span[0],minf(span[1],middle-12)])
				if span[1]>middle+12:split.append([maxf(span[0],middle+12),span[1]])
			spans=split
		var paint_y:=.201 if east else .221
		for span in spans:
			if span[1]-span[0]<8:continue
			for side in [-1.0,1.0]:
				var inner:float=center+side*3.25;var bay:float=center+side*4.35;var outer:float=center+side*6.75
				var lo:=maxf(b[cross_axis],minf(bay,outer));var hi:=minf(b[cross_axis+2],maxf(bay,outer))
				if hi-lo<2.39:continue
				_parking_rect(pads,east,span[0],span[1],lo,hi,paint_y,42)
				_parking_rect(buffers,east,span[0],span[1],minf(inner,bay),maxf(inner,bay),paint_y,42)
				for mark in range(ceili((span[1]-span[0])/6)):
					var at:float=span[0]+mark*6.0
					_parking_rect(lines,east,at,minf(at+2.7,span[1]),inner-.055,inner+.055,paint_y+.006,25)
					if mark>0:_parking_rect(lines,east,at-.055,at+.055,lo+.22,hi-.22,paint_y+.006,25)
				_curbside_count+=1
	for pair in [[pads,_parking_pad],[buffers,_parking_buffer],[lines,_parking_line]]:
		var mesh:=MeshInstance3D.new();mesh.mesh=pair[0].commit();mesh.material_override=pair[1]
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;holder.add_child(mesh)

# A connected, low-density west loop on the original 240 m streets,
# and ordinary pedestrians on the actual sidewalk bands.
func _build_market_population()->void:
	var route:=Curve3D.new()
	var e:=-760.0;var n:=116.0
	for row in [[Vector3(e+1.625,0,-n-4),Vector3.FORWARD],[Vector3(e+1.625,0,-n-230),Vector3.FORWARD],
		[Vector3(e+10,0,-n-238.375),Vector3.RIGHT],[Vector3(e+230,0,-n-238.375),Vector3.RIGHT],
		[Vector3(e+238.375,0,-n-230),Vector3.BACK],[Vector3(e+238.375,0,-n-10),Vector3.BACK],
		[Vector3(e+230,0,-n-1.625),Vector3.LEFT],[Vector3(e+10,0,-n-1.625),Vector3.LEFT],
		[Vector3(e+1.625,0,-n-4),Vector3.FORWARD]]:
		_traffic_corner(route,row[0],row[1])
	var peers:Array[Node3D]=[]
	for i in 8:
		var car:=AmbientCar.new();car.name="MarketTraffic_%02d"%i
		car.route=route;car.start_fraction=.025+float(i)*.125
		car.body_paint=["#827a64","#587884","#a47b5f","#6b7770"][i%4]
		car.body_style=(i%4) as AmbientCar.VehicleArt.Style
		car.show_survey_mount=false;car.city_ground_offset=.08
		car.city_walker=_walker;car.city_survey_car=_car;car.city_route_peers=peers
		peers.append(car);add_child(car)
	var holder:=Node3D.new();holder.name="MarketResidents";add_child(holder)
	for i in 12:
		var actor:=Pedestrian.new();actor.name="MarketResident_%02d"%i
		var alley:float=-760.0 if i<6 else -520.0
		var side:float=-8.5 if i%2==0 else 8.5
		var slot:=int(i%6/2)
		var n0:float=130.0+float(slot)*70.0
		actor.start=Vector3(alley+side,.152,-n0);actor.finish=Vector3(alley+side,.152,-n0-48.0)
		actor.phase=float(i%4)*.21;actor.pace=1.15+float(i%3)*.10
		actor.jacket=Color(["#796653","#596b66","#897362","#6d6254"][i%4])
		actor.trousers=Color("#4b504d");actor.skin=Color(["#b38c70","#875e4d","#b88b72"][i%3])
		actor.variant=i%5;actor.attention_target=_walker;actor.city_pose_camera=$Camera
		if i==11:
			# Original visit and return: keep all approach points within the
			# protected Market cell; pause at the published entrance endpoint.
			actor.start=Vector3(-748.0,.152,-347.75)
			actor.waypoints=PackedVector3Array([Vector3(-728.0,.152,-347.75)])
			actor.finish=Vector3(-728.0,.152,-341.0)
			actor.pace=1.25;actor.phase=0.0;actor.endpoint_pause=4.0
		holder.add_child(actor)


func _build_market_north_population()->void:
	var route:=Curve3D.new()
	var e:=-760.0;var n:=596.0
	for row in [[Vector3(e+1.625,0,-n-4),Vector3.FORWARD],[Vector3(e+1.625,0,-n-230),Vector3.FORWARD],
		[Vector3(e+10,0,-n-238.375),Vector3.RIGHT],[Vector3(e+230,0,-n-238.375),Vector3.RIGHT],
		[Vector3(e+238.375,0,-n-230),Vector3.BACK],[Vector3(e+238.375,0,-n-10),Vector3.BACK],
		[Vector3(e+230,0,-n-1.625),Vector3.LEFT],[Vector3(e+10,0,-n-1.625),Vector3.LEFT],
		[Vector3(e+1.625,0,-n-4),Vector3.FORWARD]]:
		_traffic_corner(route,row[0],row[1])
	var peers:Array[Node3D]=[]
	for i in 8:
		var car:=AmbientCar.new();car.name="MarketNorthTraffic_%02d"%i
		car.route=route;car.start_fraction=.025+float(i)*.125
		car.body_paint=["#827a64","#587884","#a47b5f","#6b7770"][i%4]
		car.body_style=(i%4) as AmbientCar.VehicleArt.Style
		car.show_survey_mount=false;car.city_ground_offset=.08
		car.city_walker=_walker;car.city_survey_car=_car;car.city_route_peers=peers
		peers.append(car);add_child(car)
	var holder:=Node3D.new();holder.name="MarketNorthResidents";add_child(holder)
	for i in 12:
		var actor:=Pedestrian.new();actor.name="MarketNorthResident_%02d"%i
		var alley:float=-760.0 if i<6 else -520.0
		var side:float=-8.5 if i%2==0 else 8.5
		var slot:=int(i%6/2)
		var n0:float=610.0+float(slot)*70.0
		actor.start=Vector3(alley+side,.152,-n0);actor.finish=Vector3(alley+side,.152,-n0-48.0)
		actor.phase=float(i%4)*.21;actor.pace=1.15+float(i%3)*.10
		actor.jacket=Color(["#796653","#596b66","#897362","#6d6254"][i%4])
		actor.trousers=Color("#4b504d");actor.skin=Color(["#b38c70","#875e4d","#b88b72"][i%3])
		actor.variant=i%5;actor.attention_target=_walker;actor.city_pose_camera=$Camera
		holder.add_child(actor)



# Small independent ordinary circuits at the eastern approach and western
# extension, spread over the original grid rather than concentrated at the hall.
func _build_market_full_population()->void:
	var circuits:Array=[[-280.0,116.0],[-1240.0,116.0],[-1720.0,116.0],[-1480.0,596.0],[-1000.0,596.0]]
	if expand_freight_approach:circuits.append_array([[-280.0,1076.0],[-760.0,1076.0],[-1240.0,1076.0],[-1720.0,1076.0]])
	var holder:=Node3D.new();holder.name="MarketFullResidents";add_child(holder)
	for index in circuits.size():
		var e:float=circuits[index][0];var n:float=circuits[index][1]
		var route:=Curve3D.new()
		for row in [[Vector3(e+1.625,0,-n-4),Vector3.FORWARD],[Vector3(e+1.625,0,-n-230),Vector3.FORWARD],
			[Vector3(e+10,0,-n-238.375),Vector3.RIGHT],[Vector3(e+230,0,-n-238.375),Vector3.RIGHT],
			[Vector3(e+238.375,0,-n-230),Vector3.BACK],[Vector3(e+238.375,0,-n-10),Vector3.BACK],
			[Vector3(e+230,0,-n-1.625),Vector3.LEFT],[Vector3(e+10,0,-n-1.625),Vector3.LEFT],
			[Vector3(e+1.625,0,-n-4),Vector3.FORWARD]]:
			_traffic_corner(route,row[0],row[1])
		var peers:Array[Node3D]=[]
		for i in 4:
			var car:=AmbientCar.new();car.name="MarketFullTraffic_%02d_%02d"%[index,i]
			car.route=route;car.start_fraction=.045+float(i)*.25
			car.body_paint=["#7a8578","#a17962","#5e7784","#968879"][(i+index)%4]
			car.body_style=(i%4) as AmbientCar.VehicleArt.Style
			car.show_survey_mount=false;car.city_ground_offset=.08
			car.city_walker=_walker;car.city_survey_car=_car;car.city_route_peers=peers
			peers.append(car);add_child(car)
		for i in 8:
			var actor:=Pedestrian.new();actor.name="MarketFullResident_%02d_%02d"%[index,i]
			var north:float=n if i<4 else n+240.0
			var side:float=-8.5 if i%2==0 else 8.5
			var start:float=e+28.0+float(int(i%4/2))*112.0
			actor.start=Vector3(start,.152,-north-side);actor.finish=Vector3(start+65.0,.152,-north-side)
			actor.phase=float((i+index)%5)*.17;actor.pace=1.13+float(i%4)*.09
			actor.jacket=Color(["#9e735f","#4f6974","#81715a","#6e7b69","#a38d72"][(i+index)%5])
			actor.trousers=Color(["#4d555a","#797061","#55524e"][i%3])
			actor.skin=Color(["#ac7d5d","#805342","#c0987d","#986b50"][i%4])
			actor.variant=(i+index)%5;actor.attention_target=_walker;actor.city_pose_camera=$Camera
			holder.add_child(actor)


# Fill the previously quiet midblock between the old Market loop and
# the next original vertical street. The two circuits share a junction
# but have opposite travel lanes on their common vertical avenue.
func _build_market_midblock_population()->void:
	var route:=Curve3D.new()
	var e:=-520.0;var n:=116.0
	for row in [[Vector3(e+1.625,0,-n-4),Vector3.FORWARD],[Vector3(e+1.625,0,-n-230),Vector3.FORWARD],
		[Vector3(e+10,0,-n-238.375),Vector3.RIGHT],[Vector3(e+230,0,-n-238.375),Vector3.RIGHT],
		[Vector3(e+238.375,0,-n-230),Vector3.BACK],[Vector3(e+238.375,0,-n-10),Vector3.BACK],
		[Vector3(e+230,0,-n-1.625),Vector3.LEFT],[Vector3(e+10,0,-n-1.625),Vector3.LEFT],
		[Vector3(e+1.625,0,-n-4),Vector3.FORWARD]]:
		_traffic_corner(route,row[0],row[1])
	var peers:Array[Node3D]=[]
	for i in 8:
		var car:=AmbientCar.new();car.name="MarketMidblockTraffic_%02d"%i
		car.route=route;car.start_fraction=.065+float(i)*.125
		car.body_paint=["#6b7d86","#9d775b","#6b7770","#99806e"][i%4]
		car.body_style=(i%4) as AmbientCar.VehicleArt.Style
		car.show_survey_mount=false;car.city_ground_offset=.08
		car.city_walker=_walker;car.city_survey_car=_car;car.city_route_peers=peers
		peers.append(car);add_child(car)
	var holder:=Node3D.new();holder.name="MarketMidblockResidents";add_child(holder)
	for i in 16:
		var actor:=Pedestrian.new();actor.name="MarketMidblockResident_%02d"%i
		var north:float=116.0 if i<8 else 356.0
		var side:float=-8.5 if i%2==0 else 8.5
		var slot:=int(i%8/2)
		var start:float=-505.0+float(slot)*50.0
		actor.start=Vector3(start,.152,-north-side);actor.finish=Vector3(start+40.0,.152,-north-side)
		actor.phase=float(i%5)*.17;actor.pace=1.13+float(i%4)*.09
		actor.jacket=Color(["#9e735f","#4f6974","#81715a","#6e7b69","#a38d72"][i%5])
		actor.trousers=Color(["#4d555a","#797061","#55524e"][i%3])
		actor.skin=Color(["#ac7d5d","#805342","#c0987d","#986b50"][i%4])
		actor.variant=i%5;actor.attention_target=_walker;actor.city_pose_camera=$Camera
		holder.add_child(actor)



func _plan_market_east()->void:
	# Western source clearance is 2.5 m; use the established 4 m local
	# preview margin for a usable sidewalk. Reserve the entire canonical
	# Market sector (-8,3), not simply the hall footprint.
	var colors:Array[String]=["#ae9878","#8b7867","#a58c73","#87918a","#9b7b69"]
	_plan_market_base(colors,-10,0)
	_plan_market_frontages(colors,0,5)
	if expand_market_north:_plan_market_frontages(colors,5,10)
	_plan_market_rows(0,5)
	if expand_market_north:_plan_market_rows(5,10)
	if expand_market_full:
		_plan_market_base(colors,-20,-10)
		_plan_market_frontages(colors,0,5,-20,-10)
		_plan_market_frontages(colors,5,10,-20,-10)
		_plan_market_rows(0,5,-20,-10)
		_plan_market_rows(5,10,-20,-10)
	if expand_freight_approach:
		_plan_freight_base()
		var industrial:Array[String]=["#888b80","#9b9c93","#8c8275","#758480","#979687"]
		_plan_market_frontages(industrial,10,15,-20,0)
		_plan_market_rows(10,15,-20,0)


func _plan_market_base(colors:Array[String],first_col:int,last_col:int)->void:
	for y in range(mini(10,int(_market_extent()/100.0))):
		for x in range(first_col,last_col):
			var cell:=Vector2i(x,y)
			if cell==Vector2i(-8,3):continue
			var min_e:=500000.0+100*x;var min_n:=7400000.0+100*y
			var lots:Array=[]
			for slot in 4:
				var w:=18.0+float(absi(x*17+y*13+slot)%5);var d:=18.0+float(absi(x*7+y*11+slot)%5)
				var e:=min_e+float([26,74,26,74][slot]);var n:=min_n+float([26,26,74,74][slot])
				for shrink in [1.,.8,.6]:
					var b:Array=[e-w*shrink*.5,n-d*shrink*.5,e+w*shrink*.5,n+d*shrink*.5]
					if _roads.any(func(road):return Layout.overlaps(b,road.bounds,4.0)):continue
					var h:=7.0+float(absi(x*11+y*5+slot*3)%5)
					lots.append({"position":Layout.to_local(e,n,99.72),"width":w*shrink,"height":h,"depth":d*shrink,
						"yaw":0.0 if slot<2 else PI,"color":colors[absi(x+y+slot)%colors.size()],"name":"MarketInfill_%d_%d_%d"%[x,y,slot]})
					_market_lots+=1;_district_blocks+=1;break
			if not lots.is_empty():_sector_specs[cell]=lots

# Industrial approach: same four source slot centers, warehouse proportions
# and muted surfaces. This is provisional OTA infill, not a claim to the
# original RNG inventory. The actual depot lies north of this increment.
func _plan_freight_base()->void:
	var colors:Array[String]=["#888b80","#9b9c93","#8c8275","#758480","#979687"]
	for y in range(10,15):
		for x in range(-20,0):
			var cell:=Vector2i(x,y)
			var min_e:=500000.0+100*x;var min_n:=7400000.0+100*y
			var lots:Array=[]
			for slot in 4:
				var w:=24.0+float(absi(x*17+y*13+slot)%7);var d:=24.0+float(absi(x*7+y*11+slot)%7)
				var e:=min_e+float([26,74,26,74][slot]);var n:=min_n+float([26,26,74,74][slot])
				for shrink in [1.,.8,.6]:
					var bounds:Array=[e-w*shrink*.5,n-d*shrink*.5,e+w*shrink*.5,n+d*shrink*.5]
					if _roads.any(func(road):return Layout.overlaps(bounds,road.bounds,4.0)):continue
					var h:=8.0+float(absi(x*11+y*5+slot*3)%8)
					lots.append({"position":Layout.to_local(e,n,99.72),"width":w*shrink,"height":h,"depth":d*shrink,
						"yaw":0.0 if slot<2 else PI,"color":colors[absi(x+y+slot)%colors.size()],"name":"FreightWarehouse_%d_%d_%d"%[x,y,slot],"freight_warehouse":true})
					_district_blocks+=1;break
			if not lots.is_empty():_sector_specs[cell]=lots


# Put smaller buildings at the street-facing edge in the broad western
# blocks, without touching the existing lot inventory or landmark reserve.
func _plan_market_frontages(colors:Array[String],first_row:int,last_row:int,first_col:int=-10,last_col:int=0)->void:
	var lower:=7399976.0 if first_row==0 else 7400000.0+100.0*first_row
	var upper:=7400000.0+100.0*last_row
	for road in Layout.clipped_roads([500000.0+100.0*first_col,lower,500000.0+100.0*last_col,upper]):
		if not String(road.id).begins_with("west_"):continue
		var r:Array=road.bounds
		var east:bool=road.axis=="east"
		var axis:int=0 if east else 1
		var cross:int=1-axis
		for side in [-1,1]:
			var edge:float=r[cross] if side<0 else r[cross+2]
			var cross_center:float=edge+float(side)*11.0
			var along_start:float=ceilf((r[axis]+13.0)/20.0)*20.0
			for step in ceili((r[axis+2]-along_start-13.0)/20.0):
				var along:float=along_start+20.0*step
				var e:float=along if east else cross_center
				var n:float=cross_center if east else along
				var cell:=Vector2i(floori((e-500000)/100.0),floori((n-7400000)/100.0))
				if cell.x<first_col or cell.x>=last_col or cell.y<first_row or cell.y>=last_row or cell==Vector2i(-8,3):continue
				var w:=14.0 if east else 12.0
				var d:=12.0 if east else 14.0
				var b:Array=[e-w*.5,n-d*.5,e+w*.5,n+d*.5]
				var min_e:float=500000+cell.x*100.0;var min_n:float=7400000+cell.y*100.0
				if b[0]<min_e+2 or b[1]<min_n+2 or b[2]>min_e+98 or b[3]>min_n+98:continue
				if _roads.any(func(r0):return Layout.overlaps(b,r0.bounds,4.0)):continue
				var occupied:=false
				for dx in [-1,0,1]:
					for dy in [-1,0,1]:
						for lot in _sector_specs.get(cell+Vector2i(dx,dy),[]):
							var at:=Layout.to_enu(lot.position)
							var other:Array=[at[0]-float(lot.width)*.5,at[1]-float(lot.depth)*.5,at[0]+float(lot.width)*.5,at[1]+float(lot.depth)*.5]
							if Layout.overlaps(b,other,2.0):occupied=true;break
						if occupied:break
					if occupied:break
				if occupied:continue
				if not _sector_specs.has(cell):_sector_specs[cell]=[]
				var style:=absi(cell.x*17+cell.y*7+step+side)
				_sector_specs[cell].append({"position":Layout.to_local(e,n,99.72),"width":w,"height":6.0+float(style%6),"depth":d,
					"yaw":0.0,"color":colors[style%colors.size()],"name":"MarketFrontage_%d"%_market_frontage_lots,
					"market_frontage_direction":Vector3(0,0,float(side)) if east else Vector3(-float(side),0,0)})
				_market_frontage_lots+=1;_market_lots+=1;_district_blocks+=1


# Continuous small street-facing properties in remaining legal gaps.
# Preserve the entire Market Hall cell and every pre-existing building.
# ENU interval arrays use double precision, not float32 Vector2.
func _plan_market_rows(first_row:int,last_row:int,first_col:int=-10,last_col:int=0)->void:
	var occupied:Array[Array]=[]
	for cell in _sector_specs:
		for lot:Dictionary in _sector_specs[cell]:
			var at:=Layout.to_enu(lot.position)
			occupied.append([at[0]-float(lot.width)*.5,at[1]-float(lot.depth)*.5,at[0]+float(lot.width)*.5,at[1]+float(lot.depth)*.5])
	var colors:Array[String]=["#b3a18b","#a98d78","#b9b5a0","#939e8f","#c4aa87","#959a9c"]
	if first_row>=10:colors=["#888b80","#9b9c93","#8c8275","#758480","#979687","#858d8d"]
	var lower:=7399976.0 if first_row==0 else 7400000.0+first_row*100.0
	var upper:=7400000.0+last_row*100.0
	for road in Layout.clipped_roads([500000.0+100.0*first_col,lower,500000.0+100.0*last_col,upper]):
		if not String(road.id).begins_with("west_"):continue
		var r:Array=road.bounds
		var east:bool=road.axis=="east"
		var axis:int=0 if east else 1;var cross:int=1-axis
		var cross_origin:=500000.0+100.0*first_col if cross==0 else 7400000.0
		var cross_limit:=500000.0+100.0*last_col if cross==0 else upper
		var along_origin:=500000.0+100.0*first_col if axis==0 else 7400000.0
		var along_cells:=range(last_col-first_col) if axis==0 else range(first_row,last_row)
		for side in [-1,1]:
			var edge:float=r[cross] if side<0 else r[cross+2]
			var c0:=0.0;var c1:=0.0;var ccell:=-1
			# Thinner lots (still >=6 m usable depth) fit near cell edges.
			# Move back only when the nearest safe strip cannot fit.
			for setback in [5.0,7.0,9.0,11.5,12.5]:
				var face:float=edge+float(side)*setback
				var k:=floori((face-cross_origin)/100.0)
				var mn:=cross_origin+k*100.0+2;var mx:=cross_origin+(k+1)*100.0-2
				if face<mn or face>mx:continue
				var depth:=minf(10.0,face-mn if side<0 else mx-face)
				if depth<6.0:continue
				c0=minf(face,face+side*depth);c1=maxf(face,face+side*depth)
				if c0<cross_origin or c1>cross_limit:continue
				ccell=k;break
			if ccell<0 or (cross==1 and (ccell<first_row or ccell>=last_row)):continue
			for acell in along_cells:
				var cell:=Vector2i(acell+first_col,ccell) if east else Vector2i(ccell+first_col,acell)
				if cell==Vector2i(-8,3):continue
				var lo:=maxf(r[axis]+4.0,along_origin+100.0*acell+2.0)
				var hi:=minf(r[axis+2]-4.0,along_origin+100.0*(acell+1)-2.0)
				if hi-lo<7.0:continue
				var spans:Array[Array]=[]
				for other in occupied:
					if c0<other[cross+2]+2.0 and c1>other[cross]-2.0:
						var a:=maxf(lo,other[axis]-2.0);var b:=minf(hi,other[axis+2]+2.0)
						if a<b:spans.append([a,b])
				for other in _roads:
					var b:Array=other.bounds
					if c0<b[cross+2]+4.0 and c1>b[cross]-4.0:
						var left:=maxf(lo,b[axis]-4.0);var right:=minf(hi,b[axis+2]+4.0)
						if left<right:spans.append([left,right])
				spans.sort_custom(func(a:Array,b:Array):return a[0]<b[0])
				var gaps:Array[Array]=[];var at:=lo
				for span in spans:
					if span[0]-at>=7.0:gaps.append([at,span[0]])
					at=maxf(at,span[1])
				if hi-at>=7.0:gaps.append([at,hi])
				for gap in gaps:
					var length:float=gap[1]-gap[0]
					var units:=maxi(1,ceili((length+2.0)/16.0))
					var width:float=(length-2.0*(units-1))/units
					if width<7.0:
						units=maxi(1,units-1);width=minf(14.0,(length-2.0*(units-1))/units)
					for slot in units:
						var left:float=gap[0]+slot*(width+2.0);var right:=left+width
						# Safety margin covers float32 scene transforms; the
						# original strict scientific clearances remain 2/4 m.
						var b:Array=[left+.02,c0+.02,right-.02,c1-.02] if east else [c0+.02,left+.02,c1-.02,right-.02]
						if _roads.any(func(other):return Layout.overlaps(b,other.bounds,4.0)):continue
						if occupied.any(func(other):return Layout.overlaps(b,other,2.0)):continue
						var style:=absi(cell.x*31+cell.y*13+_market_row_lots)
						if not _sector_specs.has(cell):_sector_specs[cell]=[]
						_sector_specs[cell].append({"position":Layout.to_local((b[0]+b[2])*.5,(b[1]+b[3])*.5,99.72),"width":b[2]-b[0],"depth":b[3]-b[1],
							"height":5.5+float(style%5)*1.4,"yaw":0.0,"color":colors[style%colors.size()],"name":"MarketRow_%d"%_market_row_lots,
							"market_frontage_direction":Vector3(0,0,float(side)) if east else Vector3(-float(side),0,0)})
						occupied.append(b);_market_row_lots+=1;_market_lots+=1;_district_blocks+=1


func _build_preview_edges()->void:
	var edge:=_surface(Color("#857354"))
	var span:=2000.0 if expand_waterfront_east else (1500.0 if expand_waterfront else 1000.0)
	var length:=1500.0 if expand_port_approach else 1000.0
	var boundary:Array=[[0.0,-length*.5,0.6,length],[span,-length*.5,0.6,length],[span*.5,0.0,span,0.6],[span*.5,-length,span,0.6]]
	if expand_connected_east:
		boundary=[[0.0,-750.0,.6,1500.0],[2000.0,-500.0,.6,1000.0],
			[1000.0,0.0,2000.0,.6],[1500.0,-1000.0,1000.0,.6],
			[1000.0,-1250.0,.6,500.0],[500.0,-1500.0,1000.0,.6]]
	if expand_market_east:
		var extent:=_market_extent()
		boundary[0]=[0.0,-(1500.0+extent)*.5,.6,1500.0-extent]
		if is_equal_approx(extent,1500.0):boundary.remove_at(0)
		boundary.append_array([[_market_west()-500000.,-(extent-24)*.5,.6,extent+24],[(_market_west()-500000.)*.5,24.,500000.-_market_west(),.6],[(_market_west()-500000.)*.5,-extent,500000.-_market_west(),.6],[0.,12.,.6,24.]])
	for b in boundary:
		_box(self,Vector3(b[0],.65,b[1]),Vector3(b[2],1.3,b[3]),edge,true).name="PreviewBoundary"
