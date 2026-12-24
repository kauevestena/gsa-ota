extends SceneTree
const VIEW:=Vector2i(960,540)
const Art=preload("res://street/street_vehicle_art.gd")
var _scope_only:bool="--geometry-only" in OS.get_cmdline_user_args()
var _census:bool="--census-only" in OS.get_cmdline_user_args()
func _initialize(): _run.call_deferred()
## Compare the moving delivery van on the actual keyboard-driven street route.
const Pickup=preload("res://street/street_service_pickup.gd")
const PAINT:=Color("#8a9986")
const SOUTH:=[[KEY_S,90],[KEY_NONE,2280],[KEY_D,125],[KEY_NONE,2280],[KEY_D,186],[KEY_NONE,2280]]
var _out:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
class Baseline extends "res://street/street_vehicle_builder.gd":
    func _delivery_round_wheels()->bool:
        return false

func _run()->void:
    root.size=VIEW
    var bank:=Art._read_fleet_bank(Art.FLEET_BANK_PATH)
    if bank.size()!=5 or Pickup.new()._delivery_round_wheels():
        return _fail("Fleet bank or parked pickup tessellation changed")
    var key:=[Art.Style.DELIVERY,PAINT,false]
    var stock_mesh:ArrayMesh
    var trial_mesh:ArrayMesh
    for variant in bank:
        var old:Array=Baseline.new()._surface_arrays(variant[0],variant[1],variant[2])
        var trial:Array=Art.new()._surface_arrays(variant[0],variant[1],variant[2])
        if var_to_bytes(trial)!=var_to_bytes(bank[variant]):
            return _fail("Authored mesh and baked bank differ")
        if variant!=key:
            if var_to_bytes(old)!=var_to_bytes(trial):
                return _fail("Another fleet variant changed")
            continue
        if not scope(old,trial):
            return _fail("Wheel tessellation changed non-wheel geometry or envelope")
        var a:=Art._make_mesh_instance(old);stock_mesh=a.mesh;a.free()
        var b:=Art._make_mesh_instance(trial);trial_mesh=b.mesh;b.free()
    if stock_mesh==null or trial_mesh==null:return _fail("Missing delivery")
    print("GSA_OTA_DELIVERY_WHEEL_CENSUS_PASS 4 10 12 64")
    if _scope_only: quit(0);return
    if DisplayServer.get_name()=="headless" and not _census:return _fail("Rendered review required")
    change_scene_to_file("res://Title.tscn");await scene_changed
    if not current_scene.get_node("Center/Content/Street").has_focus():
        return _fail("Title focus")
    _key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
    var actor:CharacterBody3D=current_scene.get_node("Walker")
    var car:CharacterBody3D=current_scene.get_node("TrafficDockVan")
    var shell:MeshInstance3D=car.get_node("TrafficDelivery")
    var live:=shell.mesh as ArrayMesh
    if var_to_bytes(live.surface_get_arrays(0))!=var_to_bytes(trial_mesh.surface_get_arrays(0)):
        return _fail("Live delivery did not use candidate geometry")
    var collision:Array=_shape_signature(car)
    if collision.size()!=1 or collision[0][4]!=Vector3(1.73,1.24,3.82):
        return _fail("Original collision dimensions changed")
    var camera:=root.get_camera_3d()
    var sun:=Vector3.ZERO
    for n in current_scene.get_children():
        if n is DirectionalLight3D and n.shadow_enabled:sun=n.global_basis.z;break
    if sun.y<=.05:return _fail("Sun unavailable")
    var hits:Dictionary={}
    var last:=car.global_position
    var tick:=0
    RenderingServer.render_loop_enabled=false
    for command: Array in SOUTH:
        if hits.size()==2:break
        if command[0]!=KEY_NONE:_key(command[0],true)
        for i in command[1]:
            await physics_frame;tick+=1
            var speed:=last.distance_to(car.global_position)*60.0;last=car.global_position
            if speed<.25 or not actor.is_on_floor() or camera!=root.get_camera_3d():continue
            var side:=signf(car.to_local(camera.global_position).x)
            if side==0:continue
            var outward:=shell.global_basis.x*side
            for axle:float in [-1.2,1.2]:
                var center:=shell.to_global(Vector3(side*.84,-.33,axle))
                var distance:=center.distance_to(camera.global_position)
                if distance<3.5 or distance>11 or outward.dot(center.direction_to(camera.global_position))<.45:continue
                if not _visible(center+outward*.2,camera.global_position,car,actor):continue
                var target:=wheel_rect(shell,camera,side,axle,sun,false)
                if target.size.x<22 or target.size.y<22 or not Rect2(Vector2.ZERO,VIEW).grow(-18).encloses(target):continue
                if outward.dot(sun)<=.16:continue
                var light:="sun" if _visible(center+outward*.2,center+sun*45,car,actor) else "shade"
                if hits.has(light):continue
                if _census:
                    print("GSA_OTA_DELIVERY_WHEEL_FRAME ",JSON.stringify([tick,light,distance,str(target)]))
                    hits[light]=true
                    continue
                var scopes:Array[Rect2i]=[]
                for sx:float in [-1,1]:
                    for az:float in [-1.2,1.2]:
                        scopes.append(Rect2i(wheel_rect(shell,camera,sx,az,sun,false).grow(6)))
                        scopes.append(Rect2i(wheel_rect(shell,camera,sx,az,sun,true).grow(6)))
                shell.mesh=stock_mesh;var before:=snapshot()
                shell.mesh=live;var after:=snapshot()
                shell.mesh=stock_mesh;var again:=snapshot()
                shell.mesh=live
                if before==null or after==null or again==null or before.get_size()!=VIEW or before.get_data()!=again.get_data():
                    return _fail("A/A wheel comparison not exact")
                var diff:=scan_wheels(before,after,Rect2i(target.grow(3)),scopes)
                if diff.y>0:continue
                if diff.x>=12 and diff.z>=8:
                    print("GSA_OTA_DELIVERY_WHEEL_RGB ",JSON.stringify([tick,light,distance,diff.x,diff.y,diff.z]))
                    if _out.is_empty() or before.save_png(_out.path_join("delivery-wheel-"+light+"-before.png"))!=OK or after.save_png(_out.path_join("delivery-wheel-"+light+"-after.png"))!=OK:
                        return _fail("Could not preserve ordinary gameplay frames")
                    hits[light]=true
            if hits.size()==2:break
        if command[0]!=KEY_NONE:_key(command[0],false)
    RenderingServer.render_loop_enabled=true
    if hits.size()!=2:return _fail("No sun/shade wheel witness")
    if _shape_signature(car)!=collision:return _fail("Traffic collision changed during normal route")
    var street_id:=current_scene.get_instance_id()
    _key(KEY_ESCAPE,true);await scene_changed;_key(KEY_ESCAPE,false)
    if current_scene.scene_file_path!="res://Title.tscn":return _fail("Normal Title exit missing")
    if not _census:
        await RenderingServer.frame_post_draw
        var stop:=Time.get_ticks_msec()+300
        while Time.get_ticks_msec()<stop:await process_frame
    for i in 4:await process_frame
    if is_instance_id_valid(street_id):return _fail("Street scene did not retire")
    print("GSA_OTA_DELIVERY_WHEEL_FRAMING_PASS 2" if _census else "GSA_OTA_DELIVERY_WHEEL_NATIVE_PASS 2")
    quit.call_deferred()
func scope(a:Array,b:Array)->bool:
    if b[Mesh.ARRAY_VERTEX].size()>3000 or b[Mesh.ARRAY_INDEX].size()>4000 or b[Mesh.ARRAY_INDEX].size()-a[Mesh.ARRAY_INDEX].size()!=192:return false
    if nonwheel(a)!=nonwheel(b):return false
    var first:=outer_dirs(a);var next:=outer_dirs(b)
    if first.size()!=4 or next.size()!=4:return false
    for k in first:
        if first[k].size()!=10 or not next.has(k) or next[k].size()!=12:return false
    return true
func nonwheel(a:Array)->Array:
    var out:Array=[]
    var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
    for j in idx:
        if a[Mesh.ARRAY_TEX_UV2][j].x!=0.0:
            out.append([a[Mesh.ARRAY_VERTEX][j],a[Mesh.ARRAY_NORMAL][j],a[Mesh.ARRAY_COLOR][j],a[Mesh.ARRAY_TEX_UV][j],a[Mesh.ARRAY_TEX_UV2][j]])
    return out
func outer_dirs(a:Array)->Dictionary:
    var out:Dictionary={}
    for i in a[Mesh.ARRAY_VERTEX].size():
        if a[Mesh.ARRAY_TEX_UV2][i].x!=0.0:continue
        var p:Vector3=a[Mesh.ARRAY_VERTEX][i]
        var axle:=1.2 if p.z>0 else -1.2
        var side:=1 if p.x>0 else -1
        var r:=Vector2(p.y+.33,p.z-axle)
        if r.length()>.34001 or absf(p.x)>.94901:return {}
        if absf(r.length()-.34)>.00001:continue
        var k:=Vector2(side,axle)
        if not out.has(k):out[k]={}
        out[k][posmod(roundi(rad_to_deg(atan2(r.y,-r.x))),360)]=true
    return out
func wheel_rect(shell:MeshInstance3D,camera:Camera3D,side:float,axle:float,sun:Vector3,shadow:bool)->Rect2:
    var rect:=Rect2()
    var first:=true
    var center:=shell.to_global(Vector3(side*.84,-.33,axle))
    for x:float in [-.38,.38]:
        for y:float in [-.38,.38]:
            for z:float in [-.38,.38]:
                var p:=shell.to_global(Vector3(side*.84+x,-.33+y,axle+z))
                if shadow:
                    for ground in [center.y-.42,center.y-.26]:
                        var cast:=p-sun*maxf(0.0,(p.y-ground)/sun.y)
                        if camera.is_position_behind(cast):continue
                        var uv:=camera.unproject_position(cast)
                        rect=Rect2(uv,Vector2.ONE) if first else rect.expand(uv);first=false
                else:
                    if camera.is_position_behind(p):continue
                    var uv:=camera.unproject_position(p)
                    rect=Rect2(uv,Vector2.ONE) if first else rect.expand(uv);first=false
    return rect
func snapshot()->Image:
    RenderingServer.force_draw(true,0.0)
    return root.get_texture().get_image()
func scan_wheels(a:Image,b:Image,target:Rect2i,scopes:Array[Rect2i])->Vector3i:
    var old:=a.get_data();var next:=b.get_data()
    if old.size()!=next.size() or old.is_empty():return Vector3i(0,1,0)
    var stride:=old.size()/(VIEW.x*VIEW.y)
    var result:=Vector3i.ZERO
    for i in VIEW.x*VIEW.y:
        var k:=i*stride
        var delta:=maxi(absi(old[k]-next[k]),maxi(absi(old[k+1]-next[k+1]),absi(old[k+2]-next[k+2])))
        if delta==0:continue
        var p:=Vector2i(i%VIEW.x,i/VIEW.x)
        var inside:=false
        for area in scopes:
            if area.has_point(p):inside=true;break
        if not inside:result.y+=1
        elif target.has_point(p):
            if delta>=4:result.x+=1
            result.z=maxi(result.z,delta)
    return result

func _key(code:Key,pressed:bool)->void:
    var event:=InputEventKey.new()
    event.keycode=code;event.physical_keycode=code;event.pressed=pressed
    Input.parse_input_event(event);Input.flush_buffered_events()
func _fail(reason:String)->void:
    push_error(reason);quit(1)
func _visible(from:Vector3,to:Vector3,car:CharacterBody3D,actor:CharacterBody3D)->bool:
    var query:=PhysicsRayQueryParameters3D.create(from,to)
    query.exclude=[car.get_rid(),actor.get_rid()]
    return car.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
func _shape_signature(car:Node3D)->Array:
    var result:Array=[]
    for node:CollisionShape3D in car.find_children("*","CollisionShape3D",true,false):
        if node.shape is BoxShape3D:
            result.append([node.get_instance_id(),node.shape.get_instance_id(),node.transform,node.disabled,node.shape.size])
    return result
