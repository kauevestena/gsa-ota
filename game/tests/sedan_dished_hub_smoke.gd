extends SceneTree
## Compare shallow pressed sedan and taxi hubs; the wheel/rim/body stay intact.
const VIEW:=Vector2i(960,540)
const Art=preload("res://street/street_vehicle_art.gd")
const Pickup=preload("res://street/street_service_pickup.gd")
const _shade_route:int=133
const _sun_route:int=90
var _scope_only:bool="--geometry-only" in OS.get_cmdline_user_args()
var _census:bool="--census-only" in OS.get_cmdline_user_args()
var _out:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
class Stock extends "res://street/street_vehicle_builder.gd":
    func _sedan_dished_hubs()->bool:
        return false

func _initialize()->void: _run.call_deferred()

func _run()->void:
    root.size=VIEW
    var bank:=Art._read_fleet_bank(Art.FLEET_BANK_PATH)
    if bank.size()!=5 or Pickup.new()._sedan_dished_hubs():
        return _fail("Five authored presets and original parked pickup required")
    var stock:ArrayMesh
    var trial:ArrayMesh
    var changed:=0
    for key:Array in bank:
        var a:Array=Stock.new()._surface_arrays(key[0],key[1],key[2])
        var b:Array=Art.new()._surface_arrays(key[0],key[1],key[2])
        if var_to_bytes(b)!=var_to_bytes(bank[key]):
            return _fail("Packed fleet differs from builder")
        if key[0]!=Art.Style.SEDAN:
            if var_to_bytes(a)!=var_to_bytes(b):return _fail("Unrelated fleet changed")
            continue
        if not scope(a,b):return _fail("Sedan wheel scope or radius changed")
        var old:=Art._make_mesh_instance(a)
        var next:=Art._make_mesh_instance(b)
        if old.mesh.get_aabb()!=next.mesh.get_aabb() or old.mesh.get_surface_count()!=next.mesh.get_surface_count():
            return _fail("Fleet envelope or surfaces changed")
        if key[2]:stock=old.mesh;trial=next.mesh
        old.free();next.free();changed+=1
    if changed!=2 or stock==null or trial==null:return _fail("Stock sedan and taxi required")
    print("GSA_OTA_SEDAN_DISHED_HUB_SCOPE_PASS 2 48")
    if _scope_only:quit();return
    if not _census and DisplayServer.get_name()=="headless":return _fail("Native wheel comparison required")
    for group in ["sun","shade"]:
        if not await _route(group,stock,trial):
            return _fail("No ordinary "+group+" wheel witness")
        var id:=current_scene.get_instance_id()
        RenderingServer.render_loop_enabled=true
        _key(KEY_ESCAPE,true);await scene_changed;_key(KEY_ESCAPE,false)
        if current_scene.scene_file_path!="res://Title.tscn":return _fail("Normal Title exit missing")
        if not _census:
            await RenderingServer.frame_post_draw
            var stop:=Time.get_ticks_msec()+300
            while Time.get_ticks_msec()<stop:await process_frame
        for i in 4:await process_frame
        if is_instance_id_valid(id):return _fail("Street scene did not retire")
    stock=null;trial=null;bank.clear()
    for i in 8:await process_frame
    print("GSA_OTA_SEDAN_DISHED_HUB_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_DISHED_HUB_NATIVE_PASS 2")
    quit.call_deferred()

func _route(group:String,stock:ArrayMesh,trial:ArrayMesh)->bool:
    change_scene_to_file("res://Title.tscn");await scene_changed
    if not current_scene.get_node("Center/Content/Street").has_focus():return false
    _key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
    var actor:CharacterBody3D=current_scene.get_node("Walker")
    var car:CharacterBody3D=current_scene.get_node("TrafficEast")
    var shell:MeshInstance3D=car.get_node("TrafficSedan")
    var live:=shell.mesh as ArrayMesh
    if var_to_bytes(live.surface_get_arrays(0))!=var_to_bytes(trial.surface_get_arrays(0)):return false
    var collision:Array=_shape_signature(car)
    if collision.size()!=1 or collision[0][4]!=Vector3(1.73,1.24,3.82):return false
    var camera:=root.get_camera_3d()
    var sun:=Vector3.ZERO
    for n in current_scene.get_children():
        if n is DirectionalLight3D and n.shadow_enabled:sun=n.global_basis.z;break
    if sun.y<=.05:return false
    RenderingServer.render_loop_enabled=false
    _key(KEY_S,true)
    for i in (_sun_route if group=="sun" else _shade_route):await physics_frame
    _key(KEY_S,false)
    _key(KEY_W,true)
    for i in 4:await physics_frame
    _key(KEY_W,false)
    for i in 30:await physics_frame
    var prev:=car.global_position
    for tick in 3200:
        await physics_frame
        var speed:=prev.distance_to(car.global_position)*60.0
        prev=car.global_position
        if speed<.25 or not actor.is_on_floor() or camera!=root.get_camera_3d():continue
        var side:=signf(shell.to_local(camera.global_position).x)
        if side==0:continue
        var outward:=shell.global_basis.x*side
        var center:=shell.to_global(Vector3(side*.951,Art.HUB_Y,1.2))
        var distance:=center.distance_to(camera.global_position)
        if distance<5.0 or distance>(8.5 if group=="sun" else 11.5):continue
        if outward.dot(center.direction_to(camera.global_position))<.40 or outward.dot(sun)<.15:continue
        if not _visible(center+Vector3.UP*.03,camera.global_position,car,actor):continue
        var lit:=_visible(center,center+sun*45.0,car,actor)
        if lit!=(group=="sun"):continue
        var target:=wheel_rect(shell,camera,side,1.2,sun,false)
        if target.size.x<20 or target.size.y<20 or not Rect2(Vector2.ZERO,VIEW).grow(-8).encloses(target):continue
        if _census:
            print("GSA_OTA_SEDAN_DISHED_HUB_FRAME ",JSON.stringify([tick,group,distance,str(target)]))
            return true
        var scopes:Array[Rect2i]=[]
        for sx:float in [-1.0,1.0]:
            for az:float in [-1.2,1.2]:
                scopes.append(Rect2i(wheel_rect(shell,camera,sx,az,sun,false).grow(6)))
                scopes.append(Rect2i(wheel_rect(shell,camera,sx,az,sun,true).grow(6)))
        shell.mesh=stock;var before:=snapshot()
        shell.mesh=live;var after:=snapshot()
        shell.mesh=stock;var again:=snapshot()
        shell.mesh=live
        if before==null or after==null or again==null or before.get_size()!=VIEW or before.get_data()!=again.get_data():return false
        var diff:=scan_wheels(before,after,Rect2i(target.grow(3)),scopes)
        if diff.y!=0 or diff.x<12 or diff.z<8:continue
        print("GSA_OTA_SEDAN_DISHED_HUB_RGB ",JSON.stringify([tick,group,distance,diff.x,diff.y,diff.z]))
        if _out.is_empty() or before.save_png(_out.path_join("sedan-dished-hub-"+group+"-before.png"))!=OK or after.save_png(_out.path_join("sedan-dished-hub-"+group+"-after.png"))!=OK:return false
        return true
    return false

func scope(a:Array,b:Array)->bool:
    var old:PackedInt32Array=a[Mesh.ARRAY_INDEX]
    var fresh:PackedInt32Array=b[Mesh.ARRAY_INDEX]
    if old.size()!=fresh.size():print("count",old.size(),fresh.size());return false
    var rims:=0
    for i in range(0,old.size(),3):
        var rim:=true
        for j in 3:
            rim=rim and a[Mesh.ARRAY_TEX_UV][old[i+j]].distance_to(Art.Glass.RIM_ORIGIN)<.188
        var center_count:=0
        var radial_sum:=Vector3.ZERO
        var old_normal:=Vector3.ZERO
        var new_normal:=Vector3.ZERO
        for j in 3:
            var x:=old[i+j];var y:=fresh[i+j]
            for k in [Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_COLOR]:
                if a[k][x]!=b[k][y]:print("attr",i,j,k,a[k][x],b[k][y]);return false
            var pa:Vector3=a[Mesh.ARRAY_VERTEX][x]
            var pb:Vector3=b[Mesh.ARRAY_VERTEX][y]
            var na:Vector3=a[Mesh.ARRAY_NORMAL][x]
            var nb:Vector3=b[Mesh.ARRAY_NORMAL][y]
            if not rim:
                if pa!=pb or na!=nb:print("nonrim",i,j,pa,pb,na,nb,a[Mesh.ARRAY_TEX_UV][x]);return false
                continue
            old_normal=na;new_normal=nb
            if absf(na.x)<.998 or absf(nb.x)<.99 or not nb.is_normalized() or signf(nb.x)!=signf(na.x):print("normal",i,j,na,nb);return false
            if a[Mesh.ARRAY_TEX_UV][x].is_equal_approx(Art.Glass.RIM_ORIGIN):
                center_count+=1
                if absf(absf(pa.x)-.949)>.00001 or absf(absf(pb.x)-.930)>.00001 or pa.y!=pb.y or pa.z!=pb.z:print("center",i,j,pa,pb);return false
            else:
                if pa!=pb:print("edge",i,j,pa,pb);return false
                var axle:=1.2 if pa.z>0 else -1.2
                radial_sum+=Vector3(0,pa.y+.33,pa.z-axle)
        if rim:
            if center_count!=1:print("centers",i,center_count);return false
            var radial:=radial_sum.normalized()
            if old_normal.dot(radial)<.04 or new_normal.dot(radial)>-.055:return false
            rims+=1
    var n:=Art._make_mesh_instance(a);var m:=Art._make_mesh_instance(b)
    var same:=n.mesh.get_aabb()==m.mesh.get_aabb() and m.mesh.get_surface_count()==1
    n.free();m.free()
    return same and rims==48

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
