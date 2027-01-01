extends "res://street/street.gd"
## A playable 1,000 × 1,000 m Old Center increment. Existing Depot is unaffected.
## The avenue envelopes and route are original; non-landmark facades are
## provisional original OTA art, not yet a reproduction of the full city.
const Layout := preload("res://city/sao_datum_layout.gd")
const Stream := preload("res://city/sector_stream.gd")
const ACTIVE_BOUNDS := [500000.0,7400000.0,501000.0,7401000.0]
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
const CITY_MESH_BUNDLE_BYTES := 8 * 1024 * 1024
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
	return "São Datum  /  Old Center preview"

func _ready() -> void:
	_active_viewport=get_viewport()
	_previous_viewport_occlusion=_active_viewport.use_occlusion_culling
	_active_viewport.use_occlusion_culling=true
	_setup_light()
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
	var ground=_uv_box(self,Vector3(500,-0.15,-500),Vector3(1000,.3,1000),_concrete,true,33)
	ground.name="OldCenterGround"
	ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_roads=Layout.clipped_roads(ACTIVE_BOUNDS)
	_build_avenues()
	_populate_curbside_cars()
	_populate_city_sidewalks()
	_build_city_streetlamps()
	_build_city_benches()
	_plan_blocks()
	_build_frontage_trees()
	_build_pocket_greens()
	_stream_initial()
	_build_park()
	_build_city_hall()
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
	var text:="1,000 × 1,000 m district preview · Drive %.0f m · No campaign credit" % _meters
	if _meter_label.text!=text:_meter_label.text=text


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
	for row in 7:
		for col in 8:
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
	for e in [120.0,240.0,360.0,480.0,600.0,720.0,840.0,960.0]:
		for n in range(116,957,120):
			for side in [-1.0,1.0]:
				for lane in range(-5,6):
					var x:float=e+float(lane)*1.14
					var y:float=float(n)+side*9.2
					var p:=Layout.to_local(500000.0+x,7400000.0+y)
					_box_batched(holder,p+Vector3.UP*.045,Vector3(.68,.007,2.5),_crossing_paint,false,false)
					_street_fixture_count+=1
				# Transverse zebra on each east-west approach.
				for lane in range(-5,6):
					var x:float=e+side*9.2
					var y:float=float(n)+float(lane)*1.14
					var p:=Layout.to_local(500000.0+x,7400000.0+y)
					_box_batched(holder,p+Vector3.UP*.045,Vector3(2.5,.007,.68),_crossing_paint,false,false)
					_street_fixture_count+=1
	_flush_building_batch(holder)



# Separate the original 13.5 m avenue into two 3.25 m through
# lanes and 3.5 m curbside strips (2.4 m bay + 1.1 m buffer). Paint / surface only: the source
# ENU envelope, roads, collision, survey targets, and route stay exact.
# Leave junctions and the zebra approaches completely unobstructed.
func _build_curbside_parking()->void:
	var holder:=Node3D.new();holder.name="CityCurbsideParking";add_child(holder)
	var pads:=SurfaceTool.new();pads.begin(Mesh.PRIMITIVE_TRIANGLES)
	var buffers:=SurfaceTool.new();buffers.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lines:=SurfaceTool.new();lines.begin(Mesh.PRIMITIVE_TRIANGLES)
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
		for j in range(-1,9):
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


func _parking_rect(builder:SurfaceTool,east:bool,a:float,z:float,lo:float,hi:float,y:float,scale:float)->void:
	# Single upward-facing plane, not a 3D box; no extra collision,
	# occluder, underside, walls or individual render nodes.
	var e0:=a if east else lo
	var e1:=z if east else hi
	var n0:=lo if east else a
	var n1:=hi if east else z
	var points:=[Layout.to_local(e0,n0),Layout.to_local(e1,n0),
		Layout.to_local(e1,n1),Layout.to_local(e0,n1)]
	for i in [0,2,1,0,3,2]:
		var point:Vector3=points[i]
		point.y=y
		builder.set_normal(Vector3.UP)
		builder.set_uv(Vector2(point.x,point.z)*(16.0/scale))
		builder.add_vertex(point)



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
		[197.0,121.55,PI/2,A.Style.DELIVERY,"#8a9986"]
	]
	for slot in slots:
		var vehicle:=StaticBody3D.new()
		vehicle.name="CityParked_%02d"%holder.get_child_count()
		vehicle.position=Layout.to_local(500000.0+slot[0],7400000.0+slot[1])+Vector3.UP*.67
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
		[848.5,130.0,848.5,222.0,.15,1.36,"#65705c","#7a6951","#d29970"]
	]
	for row in routes:
		var actor:=Pedestrian.new()
		actor.name="CityResident_%02d"%parent.get_child_count()
		actor.start=Vector3(row[0],.072,-row[1]);actor.finish=Vector3(row[2],.072,-row[3])
		actor.phase=row[4];actor.pace=row[5]
		actor.jacket=Color(row[6]);actor.trousers=Color(row[7]);actor.skin=Color(row[8])
		actor.variant=parent.get_child_count()%5
		actor.attention_target=_walker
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
	for e in [120.0,240.0]:
		for n in [158.0,278.0]:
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

# Small planters in the separate building-side frontage band.
# The clear sidewalk remains 3.5 m; crowns begin above pedestrian head
# height. Art is provisional and has no survey/mission feature ID.
func _build_frontage_trees()->void:
	var holder:=Node3D.new();holder.name="CityFrontageTrees";add_child(holder)
	var pots:Array[Transform3D]=[]
	var soils:Array[Transform3D]=[]
	var trunks:Array[Transform3D]=[]
	var dark_crowns:Array[Transform3D]=[]
	var light_crowns:Array[Transform3D]=[]
	var mid_crowns:Array[Transform3D]=[]
	var branches:Array[Transform3D]=[]
	var pot:=CylinderMesh.new();pot.top_radius=.37;pot.bottom_radius=.31;pot.height=.37;pot.radial_segments=10;pot.rings=0
	var soil:=CylinderMesh.new();soil.top_radius=.32;soil.bottom_radius=.32;soil.height=.025;soil.radial_segments=10;soil.rings=0
	var trunk:=CylinderMesh.new();trunk.top_radius=.07;trunk.bottom_radius=.12;trunk.height=3.02;trunk.radial_segments=8;trunk.rings=0
	var twig:=CylinderMesh.new();twig.top_radius=.035;twig.bottom_radius=.075;twig.height=1.0;twig.radial_segments=6;twig.rings=0
	var crown:=SphereMesh.new();crown.radius=1.0;crown.height=2.0;crown.radial_segments=9;crown.rings=4
	for e in [120.0,240.0,480.0,720.0]:
		for n in [180.0,300.0]:
			for side in [-1.0,1.0]:
				var at:=Layout.to_local(500000+e+side*11.0,7400000+n)
				pots.append(Transform3D(Basis.IDENTITY,at+Vector3.UP*.20))
				soils.append(Transform3D(Basis.IDENTITY,at+Vector3.UP*.39))
				trunks.append(Transform3D(Basis.IDENTITY,at+Vector3.UP*1.91))
				# Canopies extend over the sidewalk only ABOVE a 2.4 m
				# clear band. Their asymmetric branches lean toward the curb,
				# away from the provisional facade and outside road space.
				dark_crowns.append(Transform3D(Basis.from_scale(Vector3(1.35,1.00,1.45)),at+Vector3(-1.15*side,3.72,-.25)))
				light_crowns.append(Transform3D(Basis(Vector3.UP,.35*side).scaled(Vector3(.98,.85,1.10)),at+Vector3(-1.65*side,4.13,.48)))
				mid_crowns.append(Transform3D(Basis(Vector3.UP,-.25*side).scaled(Vector3(.92,.95,1.05)),at+Vector3(-.55*side,4.00,.75)))
				for tip in [Vector3(-1.30*side,3.14,-.20),Vector3(-.60*side,3.34,.60)]:
					var a:=at+Vector3.UP*2.16
					var b:Vector3=at+tip
					var y:Vector3=(b-a).normalized()
					var x:=y.cross(Vector3.FORWARD).normalized()
					var z:=x.cross(y).normalized()
					branches.append(Transform3D(Basis(x,y,z).scaled_local(Vector3(1.0,a.distance_to(b),1.0)),(a+b)*.5))
				var body:=StaticBody3D.new();body.name="Planter_%02d"%holder.get_child_count()
				body.position=at+Vector3.UP*.20
				var collider:=CollisionShape3D.new();var shape:=CylinderShape3D.new();shape.radius=.37;shape.height=.37
				collider.shape=shape;body.add_child(collider);holder.add_child(body)
	_road_batch("CityTreePlanters",pot,_surface(Color("#908574"),.16,25),pots)
	_road_batch("CityTreeSoil",soil,_surface(Color("#514739")),soils)
	_road_batch("CityTreeTrunks",trunk,_surface(Color("#69523b"),.19,25),trunks)
	_road_batch("CityTreeDarkCrowns",crown,_surface(Color("#4c653d"),.15,25),dark_crowns)
	_road_batch("CityTreeLightCrowns",crown,_surface(Color("#678052"),.15,25),light_crowns)
	_road_batch("CityTreeMidCrowns",crown,_surface(Color("#587448"),.15,25),mid_crowns)
	_road_batch("CityTreeBranches",twig,_surface(Color("#69523b"),.19,25),branches)
	for label in ["CityTreeDarkCrowns","CityTreeLightCrowns","CityTreeMidCrowns","CityTreeTrunks","CityTreeBranches"]:
		get_node(label).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON


# A few visually distinct open lots soften the otherwise uniform
# provisional ground. These are not new roads, buildings, targets or
# designated parks. Choose only clear parcels outside the walkway and
# source reserves, with no physical or survey effect.
var _pocket_green_bounds:Array=[]
func _build_pocket_greens()->void:
	var grass:Array[Transform3D]=[]
	var border:Array[Transform3D]=[]
	var shrubs:Array[Transform3D]=[]
	var shrub_tips:Array[Transform3D]=[]
	var mulch:Array[Transform3D]=[]
	var reserve:Array=[500281.0,7400358.0,500419.0,7400450.0]
	for row in range(7):
		var row_start:=_pocket_green_bounds.size()
		for slot in range(7):
			var col:=1+posmod(row*3+slot,7)
			for side in [-1.0,1.0]:
				for along in [40.0,60.0,80.0]:
					for offset in [18.0,32.0,46.0] if row%2==0 else [46.0,18.0,32.0]:
						if _pocket_green_bounds.size()>=24 or _pocket_green_bounds.size()-row_start>=4:break
						var e:float=500000.0+col*120.0+side*offset
						var n:float=7400116.0+row*120.0+along
						var b:Array=[e-4.5,n-8.0,e+4.5,n+8.0]
						if not _available_provisional_lot(b,reserve):continue
						var overlap:=false
						for items in _sector_specs.values():
							for item in items:
								var q:=Layout.to_enu(item.position)
								var envelope:=[q[0]-item.width*.5,q[1]-item.depth*.5,q[0]+item.width*.5,q[1]+item.depth*.5]
								if Layout.overlaps(b,envelope,.40):overlap=true;break
							if overlap:break
						if overlap:continue
						for previous in _pocket_green_bounds:
							if Layout.overlaps(b,previous,.5):overlap=true;break
						if overlap:continue
						_pocket_green_bounds.append(b)
						var at:=Layout.to_local(e,n)
						border.append(Transform3D(Basis.IDENTITY,at+Vector3.UP*.021))
						grass.append(Transform3D(Basis.IDENTITY,at+Vector3.UP*.029))
						# Low ground cover within the plot; preserve a walkable
						# center, with no new physical or survey targets.
						for edge in [-1.0,1.0]:
							mulch.append(Transform3D(Basis.IDENTITY,at+Vector3(edge*3.25,.042,0)))
							for j in range(5):
								var z:float=-5.4+2.7*j
								var phase:float=sin(float(row*7+col*3+j)*1.7)
								var x:float=edge*(3.20+.15*phase)
								shrubs.append(Transform3D(Basis.from_scale(Vector3(.72+.08*phase,.35,.78)),at+Vector3(x,.20,z)))
								shrub_tips.append(Transform3D(Basis.from_scale(Vector3(.49,.26,.55)),at+Vector3(x-edge*.19,.32,z+.13)))
	var stone:=BoxMesh.new();stone.size=Vector3(9,.012,16)
	var lawn:=BoxMesh.new();lawn.size=Vector3(8.55,.010,15.55)
	_road_batch("CityPocketGreenBorders",stone,_surface(Color("#9b9788"),.21,33),border)
	_road_batch("CityPocketGreenGrass",lawn,_surface(Color("#758052"),.23,42),grass)
	var bed:=BoxMesh.new();bed.size=Vector3(1.45,.012,13.3)
	var shrub:=SphereMesh.new();shrub.radius=.5;shrub.height=1.0;shrub.radial_segments=7;shrub.rings=3
	_road_batch("CityPocketPlantingBeds",bed,_surface(Color("#766353"),.22,31),mulch)
	_road_batch("CityPocketShrubBases",shrub,_surface(Color("#48633c"),.12,24),shrubs)
	_road_batch("CityPocketShrubTips",shrub,_surface(Color("#68874c"),.10,24),shrub_tips)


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
	for row in 7:
		for col in 8:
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
					var cell:=Layout.sector_at(e,n)
					if not _sector_specs.has(cell):_sector_specs[cell]=[]
					_sector_specs[cell].append({"position":Layout.to_local(e,n),"width":w,"height":h,
						"depth":depth,"yaw":0.0 if face==0 else PI,"color":colors[(col+row+bay+face)%colors.size()],
						"name":"PreviewBuilding_%d_%d_%d_%d"%[col,row,face,bay]})
					_district_blocks+=1


# The original lot acceptance rules apply to both the existing position
# and the candidate. Do not move or newly fill source-reserved lots.
func _available_provisional_lot(b:Array,reserved:Array)->bool:
	if Layout.overlaps(b,reserved,3):return false
	if Layout.overlaps(b,[500435.0,7400482.0,500489.0,7400528.0],3):return false
	if Layout.overlaps(b,[500604.0,7400468.0,500756.0,7400491.0],3):return false
	var n:float=(b[1]+b[3])*.5
	var half_depth:float=(b[3]-b[1])*.5
	if b[0]<500420.0 and (absf(n-7400140.0)<half_depth+9.0 or absf(n-7400310.0)<half_depth+9.0 or absf(n-7400362.4)<half_depth+9.0):return false
	for road in _roads:
		if Layout.overlaps(b,road.bounds,4):return false
	return true


# Bounded buildings stream by canonical 100 m ENU sector. Roads and
# their ground collision are never removed under a player or vehicle.
func _observer_enu()->PackedFloat64Array:
	return Layout.to_enu(_car.global_position if _car.occupied else _walker.global_position)

func _load_sector(cell:Vector2i)->void:
	if _sector_nodes.has(cell) or not _sector_specs.has(cell):return
	var holder:=Node3D.new();holder.name="Sector_%d_%d"%[cell.x,cell.y]
	add_child(holder);_sector_nodes[cell]=holder
	for item:Dictionary in _sector_specs[cell]:
		var block:=_building(item.position,item.width,item.height,item.depth,item.yaw,item.color,"")
		block.name=item.name
		block.reparent(holder,true)
		_add_provisional_shopfront(block,item)

# Six small businesses add pedestrian-scale frontage to provisional
# shells only. The awning remains within the building-side strip and
# retires with its sector; it contributes no collision or survey IDs.
const SHOPFRONTS := {
	"PreviewBuilding_1_0_1_0":["PADARIA","#846044"],
	"PreviewBuilding_1_0_1_1":["CAFÉ","#73604f"],
	"PreviewBuilding_1_1_0_1":["LIVRARIA","#536d68"],
	"PreviewBuilding_2_0_1_0":["MERCEARIA","#6b7050"],
	"PreviewBuilding_2_1_0_1":["BARBEARIA","#6c5650"],
	"PreviewBuilding_3_1_0_1":["FARMÁCIA","#52716b"]
}
func _add_provisional_shopfront(block:Node3D,item:Dictionary)->void:
	if not SHOPFRONTS.has(item.name):return
	var entry:Array=SHOPFRONTS[item.name]
	var parent:=Node3D.new();parent.name="ProvisionalShopfront";block.add_child(parent)
	var front:float=item.depth*.5
	var canopy:=_box(parent,Vector3(0,2.81,front+.60),Vector3(4.8,.12,1.15),_surface(Color(entry[1])))
	canopy.name="CanvasAwning";canopy.rotation.x=.14
	var fascia:=_box(parent,Vector3(0,2.64,front+1.15),Vector3(4.8,.25,.07),_surface(Color(entry[1]).darkened(.14)))
	fascia.name="AwningFascia"
	var label:=Label3D.new();label.name="OriginalFictionalShopLabel";label.text=entry[0]
	label.font_size=64;label.pixel_size=.0065;label.modulate=Color("#e9dcc0")
	label.position=Vector3(0,2.64,front+1.19);label.no_depth_test=false
	parent.add_child(label)

	# Thin frames make the previously featureless ground-floor panes
	# read as individual display windows at ordinary walking height.
	# The opaque core, original glass panels, entry and sidewalks remain.
	var detail:=Node3D.new();detail.name="WindowAndDoorTrim";parent.add_child(detail)
	var frame:=_surface(Color("#4d524c"))
	var handle:=_surface(Color("#a7a28c"))
	var door_glass:=_surface(Color("#3d5355"))
	var opening:float=item.width*.34
	_begin_building_batch()
	for side in [-1.0,1.0]:
		var x:float=side*item.width*.29
		for offset in [-.5,-.167,.167,.5]:
			_box_batched(detail,Vector3(x+opening*offset,1.63,front+.154),Vector3(.085,1.86,.075),frame,false,false)
		for y in [.70,2.03,2.56]:
			_box_batched(detail,Vector3(x,y,front+.154),Vector3(opening+.085,.085,.075),frame,false,false)
		_box_batched(detail,Vector3(x,.68,front+.20),Vector3(opening+.12,.06,.22),handle,false,false)
	# Glass is an opaque original-style inset, never an interior view.
	_box_batched(detail,Vector3(0,1.78,front+.225),Vector3(.86,1.22,.04),door_glass,false,false)
	for x in [-.46,.46]:
		_box_batched(detail,Vector3(x,1.78,front+.255),Vector3(.065,1.29,.055),frame,false,false)
	for y in [1.13,2.43]:
		_box_batched(detail,Vector3(0,y,front+.255),Vector3(.97,.065,.055),frame,false,false)
	_box_batched(detail,Vector3(.42,1.05,front+.27),Vector3(.085,.19,.09),handle,false,false)
	_flush_building_batch(detail)


func _stream_initial()->void:
	var p:=_observer_enu()
	_last_stream_cell=Layout.sector_at(p[0],p[1])
	_wanted=Stream.wanted(p[0],p[1],ACTIVE_BOUNDS)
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
		_wanted=Stream.wanted(p[0],p[1],ACTIVE_BOUNDS)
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


func _build_preview_edges()->void:
	var edge:=_surface(Color("#857354"))
	for b in [[0.0,-500.0,0.6,1000.0],[1000.0,-500.0,0.6,1000.0],[500.0,0.0,1000.0,0.6],[500.0,-1000.0,1000.0,0.6]]:
		_box(self,Vector3(b[0],.65,b[1]),Vector3(b[2],1.3,b[3]),edge,true).name="PreviewBoundary"
