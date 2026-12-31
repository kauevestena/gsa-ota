extends SceneTree
## Parked estate raised door grips, unchanged doors, body and collider.
const VIEW:=Vector2i(960,540)
const Art=preload("res://street/street_vehicle_art.gd")
const Pickup=preload("res://street/street_service_pickup.gd")
const PAINT:=Color("#826f58")
var _scope_only:bool="--geometry-only" in OS.get_cmdline_user_args()
var _census:bool="--census-only" in OS.get_cmdline_user_args()
var _out:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
class Stock extends "res://street/street_vehicle_builder.gd":
    func _init()->void:
        parked_wagon_grip_profile=false

func _initialize()->void: _run.call_deferred()

func _run()->void:
    root.size=VIEW
    var bank:=Art._read_fleet_bank(Art.FLEET_BANK_PATH)
    if bank.size()!=5:return _fail("Original pickup and five bank entries required")
    var old_mesh:ArrayMesh
    var new_mesh:ArrayMesh
    var key:=[Art.Style.WAGON,PAINT,true]
    for variant in bank:
        var a:Array=Stock.new()._surface_arrays(variant[0],variant[1],variant[2])
        var b:Array=Art.new()._surface_arrays(variant[0],variant[1],variant[2])
        if var_to_bytes(b)!=var_to_bytes(bank[variant]):return _fail("Builder and bank differ")
        if variant!=key:
            if var_to_bytes(a)!=var_to_bytes(b):return _fail("Another fleet variant changed")
            continue
        if not scope(a,b):return _fail("Parked estate door grip geometry escapes scope")
        var before:=Art._make_mesh_instance(a);old_mesh=before.mesh;before.free()
        var after:=Art._make_mesh_instance(b);new_mesh=after.mesh;after.free()
        if old_mesh.get_aabb()!=new_mesh.get_aabb() or old_mesh.get_surface_count()!=new_mesh.get_surface_count():
            return _fail("Visual envelope or surface count changed")
    var ordinary_a:=Stock.new()._surface_arrays(Art.Style.WAGON,PAINT,false)
    var ordinary_b:=Art.new()._surface_arrays(Art.Style.WAGON,PAINT,false)
    if var_to_bytes(ordinary_a)!=var_to_bytes(ordinary_b) or old_mesh==null or new_mesh==null:
        return _fail("Unstyled wagon or parked variant changed unexpectedly")
    print("GSA_OTA_PARKED_WAGON_GRIP_SCOPE_PASS 4 24")
    if _scope_only:quit();return
    if not _census and DisplayServer.get_name()=="headless":return _fail("Native door grip witness required")
    for east:bool in [true,false]:
        var light:=await _route(east,old_mesh,new_mesh)
        if light.is_empty():return _fail("No ordinary estate door grip view")
        var id:=current_scene.get_instance_id()
        RenderingServer.render_loop_enabled=true
        _key(KEY_ESCAPE,true);await scene_changed;_key(KEY_ESCAPE,false)
        if current_scene.scene_file_path!="res://Title.tscn":return _fail("Normal title exit missing")
        if not _census:
            await RenderingServer.frame_post_draw
            var stop:=Time.get_ticks_msec()+300
            while Time.get_ticks_msec()<stop:await process_frame
        for i in 4:await process_frame
        if is_instance_id_valid(id):return _fail("Street scene did not retire")
    print("GSA_OTA_PARKED_WAGON_GRIP_NORMAL_EXIT_PASS")
    print("GSA_OTA_PARKED_WAGON_GRIP_FRAMING_PASS 2" if _census else "GSA_OTA_PARKED_WAGON_GRIP_NATIVE_PASS 2")
    quit.call_deferred()

func _route(east:bool,stock:ArrayMesh,trial:ArrayMesh)->String:
    change_scene_to_file("res://Title.tscn");await scene_changed
    if not current_scene.get_node("Center/Content/Street").has_focus():return ""
    _key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
    var actor:CharacterBody3D=current_scene.get_node("Walker")
    var car:StaticBody3D=current_scene.get_node("DepotParkedWagon")
    var shell:MeshInstance3D=car.get_node("StationWagon")
    var live:=shell.mesh as ArrayMesh
    if var_to_bytes(live.surface_get_arrays(0))!=var_to_bytes(trial.surface_get_arrays(0)):return ""
    var collision:=_shape_signature(car)
    if collision.size()!=1 or collision[0][4]!=Vector3(1.898,1.432,3.916):return ""
    var camera:=root.get_camera_3d()
    var sun:=Vector3.ZERO
    for n in current_scene.get_children():
        if n is DirectionalLight3D and n.shadow_enabled:sun=n.global_basis.z;break
    if sun.y<=.05:return ""
    RenderingServer.render_loop_enabled=false
    var wanted:=21.0 if east else 13.75
    _key(KEY_D,true)
    for i in 560:
        await physics_frame
        if actor.global_position.x>=wanted:break
    _key(KEY_D,false)
    if absf(actor.global_position.x-wanted)>.4:return ""
    _key(KEY_W,true)
    for tick in 530:
        await physics_frame
        if tick%3!=0 or not actor.is_on_floor() or camera!=root.get_camera_3d():continue
        var side:=signf(shell.to_local(camera.global_position).x)
        if side==0:continue
        var outward:=shell.global_basis*Vector3(side,0,0)
        for axle:float in [-.0983,.8443]:
            var center:=shell.to_global(Vector3(side*.884,.184,axle))
            var distance:=center.distance_to(camera.global_position)
            if distance<2.5 or distance>6.5 or outward.dot(center.direction_to(camera.global_position))<.30:continue
            if not _visible(center+outward*.02,camera.global_position,car,actor):continue
            var target:=wheel_rect(shell,camera,side,axle,sun,false)
            if target.size.x<8 or target.size.y<2 or not Rect2(Vector2.ZERO,VIEW).grow(-18).encloses(target):continue
            var lit:=outward.dot(sun)>.16 and _visible(center+outward*.02,center+sun*45,car,actor)
            var light:="sun" if lit else "shade"
            var view:="east" if east else "west"
            if _census:
                _key(KEY_W,false)
                print("GSA_OTA_PARKED_WAGON_GRIP_FRAME ",JSON.stringify([tick,view,light,distance,str(target)]))
                return light
            var scopes:Array[Rect2i]=[]
            for sx:float in [-1,1]:
                for az:float in [-.0983,.8443]:
                    scopes.append(Rect2i(wheel_rect(shell,camera,sx,az,sun,false).grow(6)))
                    scopes.append(Rect2i(wheel_rect(shell,camera,sx,az,sun,true).grow(6)))
            shell.mesh=stock;var before:=snapshot()
            shell.mesh=live;var after:=snapshot()
            shell.mesh=stock;var again:=snapshot()
            shell.mesh=live
            if before==null or after==null or again==null or before.get_size()!=VIEW or before.get_data()!=again.get_data():continue
            var diff:=scan_wheels(before,after,Rect2i(target.grow(3)),scopes)
            if diff.y!=0 or diff.x<6 or diff.z<3:continue
            if _out.is_empty() or before.save_png(_out.path_join("wagon-grip-"+view+"-before.png"))!=OK or after.save_png(_out.path_join("wagon-grip-"+view+"-after.png"))!=OK:
                _key(KEY_W,false);return ""
            _key(KEY_W,false)
            print("GSA_OTA_PARKED_WAGON_GRIP_RGB ",JSON.stringify([tick,view,light,distance,diff.x,diff.y,diff.z]))
            return light if _shape_signature(car)==collision else ""
    _key(KEY_W,false)
    return ""
func _triangles(rows: Array) -> Dictionary:
    var result := {}
    var ids: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
    for i in range(0,ids.size(),3):
        var corners := []
        for j in range(i,i+3):
            var v := ids[j]
            corners.append([rows[Mesh.ARRAY_VERTEX][v],rows[Mesh.ARRAY_NORMAL][v],
                rows[Mesh.ARRAY_COLOR][v],rows[Mesh.ARRAY_TEX_UV][v],rows[Mesh.ARRAY_TEX_UV2][v]])
        var key := var_to_bytes(corners).hex_encode()
        result[key] = result.get(key,0) + 1
    return result


func scope(old: Array, new: Array) -> bool:
    var before := _triangles(old)
    var after := _triangles(new)
    var counts := {}
    for key in before:
        if before[key]>after.get(key,0):print("REMOVED ",bytes_to_var(key.hex_decode()));return false
    for key: String in after:
        var count:int=after[key]-before.get(key,0)
        if count<=0:continue
        var side:=0.0
        var grip:=0.0
        for row in bytes_to_var(key.hex_decode()):
            var p:Vector3=row[0]
            var n:Vector3=row[1]
            if absf(p.x)<.875 or absf(p.x)>.893 or p.y<.1709 or p.y>.1971 or not n.is_normalized() or row[2].a!=1.0 or row[3]!=Art.Glass.SOLID_UV or row[4]!=Art.SHELL_TAG:print("BAD ",row,n.length());return false
            var z:float=-.0983 if p.z<.3 else .8443
            if absf(p.z-z)>.0861:return false
            if side==0.0:side=signf(p.x);grip=z
            elif signf(p.x)!=side or z!=grip:return false
        var tag:=[side,grip]
        counts[tag]=counts.get(tag,0)+count
    if counts.size()!=4:print("COUNTS ",counts);return false
    for value in counts.values():
        if value!=6:print("COUNTS ",counts);return false
    return true


func wheel_rect(shell:MeshInstance3D,camera:Camera3D,side:float,axle:float,sun:Vector3,shadow:bool)->Rect2:
    var rect:=Rect2()
    var first:=true
    var center:=shell.to_global(Vector3(side*.884,.184,axle))
    for x:float in [-.010,.010]:
        for y:float in [-.015,.015]:
            for z:float in [-.087,.087]:
                var p:=shell.to_global(Vector3(side*.884+x,.184+y,axle+z))
                if shadow:
                    for ground in [0.0,0.06]:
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
func _visible(from:Vector3,to:Vector3,car:StaticBody3D,actor:CharacterBody3D)->bool:
    var query:=PhysicsRayQueryParameters3D.create(from,to)
    query.exclude=[car.get_rid(),actor.get_rid()]
    return car.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
func _shape_signature(car:Node3D)->Array:
    var result:Array=[]
    for node:CollisionShape3D in car.find_children("*","CollisionShape3D",true,false):
        if node.shape is BoxShape3D:
            result.append([node.get_instance_id(),node.shape.get_instance_id(),node.transform,node.disabled,node.shape.size])
    return result
