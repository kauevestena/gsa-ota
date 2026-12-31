extends SceneTree
## Parked pickup recessed mirror lenses: existing casing, atlas and collider.
const VIEW:=Vector2i(960,540)
const Art=preload("res://street/street_vehicle_art.gd")
const Pickup=preload("res://street/street_service_pickup.gd")
var _scope_only:bool="--geometry-only" in OS.get_cmdline_user_args()
var _census:bool="--census-only" in OS.get_cmdline_user_args()
var _out:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
class Stock extends "res://street/street_service_pickup.gd":
    func _init()->void:
        mirror_lens_finish=false

func _initialize()->void: _run.call_deferred()

func _run()->void:
    root.size=VIEW
    Pickup._pickup_samples=[]
    var old:=Stock.new().make_pickup()
    var a:=Pickup._pickup_samples
    Pickup._pickup_samples=[]
    var trial:=Pickup.new().make_pickup()
    var b:=Pickup._pickup_samples
    var old_shell:MeshInstance3D=old.get_node("ServicePickupBody")
    var trial_shell:MeshInstance3D=trial.get_node("ServicePickupBody")
    var old_mesh:=old_shell.mesh as ArrayMesh
    var new_mesh:=trial_shell.mesh as ArrayMesh
    if not scope(a,b) or old_mesh.get_aabb()!=new_mesh.get_aabb():
        old.free();trial.free();return _fail("Pickup mirror geometry escapes scope")
    if old_shell.material_override.albedo_texture!=trial_shell.material_override.albedo_texture:
        old.free();trial.free();return _fail("Pickup atlas changed")
    var ac:CollisionShape3D=old.get_child(1)
    var bc:CollisionShape3D=trial.get_child(1)
    if ac.transform!=bc.transform or ac.shape.size!=bc.shape.size or bc.shape.size!=Vector3(1.88,1.54,4.12):
        old.free();trial.free();return _fail("Pickup collision changed")
    old.free();trial.free()
    print("GSA_OTA_PICKUP_MIRROR_LENS_SCOPE_PASS 8 40")
    if _scope_only:quit();return
    if not _census and DisplayServer.get_name()=="headless":return _fail("Native paint witness required")
    for east:bool in [true,false]:
        var light:=await _route(east,old_mesh,new_mesh)
        if light.is_empty():return _fail("No ordinary pickup mirror view")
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
    print("GSA_OTA_PICKUP_MIRROR_LENS_NORMAL_EXIT_PASS")
    print("GSA_OTA_PICKUP_MIRROR_LENS_FRAMING_PASS 2" if _census else "GSA_OTA_PICKUP_MIRROR_LENS_NATIVE_PASS 2")
    quit.call_deferred()

func _route(east:bool,stock:ArrayMesh,trial:ArrayMesh)->String:
    change_scene_to_file("res://Title.tscn");await scene_changed
    if not current_scene.get_node("Center/Content/Street").has_focus():return ""
    _key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
    var actor:CharacterBody3D=current_scene.get_node("Walker")
    var car:StaticBody3D=current_scene.get_node("DepotServicePickup")
    var shell:MeshInstance3D=car.get_node("ServicePickupBody")
    var live:=shell.mesh as ArrayMesh
    if var_to_bytes(live.surface_get_arrays(0))!=var_to_bytes(trial.surface_get_arrays(0)):return ""
    var collision:=_shape_signature(car)
    if collision.size()!=1 or collision[0][4]!=Vector3(1.88,1.54,4.12):return ""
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
        if side != (-1.0 if east else 1.0):continue
        var outward:Vector3=(shell.global_basis*Vector3(side*.15,0,-1)).normalized()
        var center:=shell.to_global(Vector3(side*.86,.39,-.76))
        var distance:=center.distance_to(camera.global_position)
        if distance<2.5 or distance>6.5 or outward.dot(center.direction_to(camera.global_position))<.28:continue
        if not _visible(center+outward*.02,camera.global_position,car,actor):continue
        var target:=coat_rect(shell,camera,side)
        if target.size.x<5 or target.size.y<5 or not Rect2(Vector2.ZERO,VIEW).grow(-18).encloses(target):continue
        var lit:=outward.dot(sun)>.16 and _visible(center+outward*.02,center+sun*45,car,actor)
        var light:="sun" if lit else "shade"
        var view:="east" if east else "west"
        if _census:
            _key(KEY_W,false)
            print("GSA_OTA_PICKUP_MIRROR_LENS_FRAME ",JSON.stringify([tick,view,light,distance,str(target)]))
            return light
        var scopes:Array[Rect2i]=[]
        for sx:float in [-1,1]:
            scopes.append(Rect2i(coat_rect(shell,camera,sx).grow(6)))
        shell.mesh=stock;var before:=snapshot()
        shell.mesh=live;var after:=snapshot()
        shell.mesh=stock;var again:=snapshot()
        shell.mesh=live
        if before==null or after==null or again==null or before.get_size()!=VIEW or before.get_data()!=again.get_data():continue
        var diff:=scan_coat(before,after,Rect2i(target.grow(3)),scopes)
        if diff.y!=0 or diff.x<6 or diff.z<8:continue
        if _out.is_empty() or before.save_png(_out.path_join("pickup-mirror-"+view+"-before.png"))!=OK or after.save_png(_out.path_join("pickup-mirror-"+view+"-after.png"))!=OK:
            _key(KEY_W,false);return ""
        _key(KEY_W,false)
        print("GSA_OTA_PICKUP_MIRROR_LENS_RGB ",JSON.stringify([tick,view,light,distance,diff.x,diff.y,diff.z]))
        return light if _shape_signature(car)==collision else ""
    _key(KEY_W,false)
    return ""
func _triangles(rows:Array)->Dictionary:
    var result:Dictionary={}
    var ids:PackedInt32Array=rows[Mesh.ARRAY_INDEX]
    for i in range(0,ids.size(),3):
        var corners:Array=[]
        for j in range(i,i+3):
            var v:=ids[j]
            corners.append([rows[Mesh.ARRAY_VERTEX][v],rows[Mesh.ARRAY_NORMAL][v],rows[Mesh.ARRAY_COLOR][v],rows[Mesh.ARRAY_TEX_UV][v]])
        var key:=var_to_bytes(corners).hex_encode()
        result[key]=result.get(key,0)+1
    return result
func scope(a:Array,b:Array)->bool:
    if a[Mesh.ARRAY_INDEX].size()!=3054 or b[Mesh.ARRAY_INDEX].size()!=3150:return false
    var old:=_triangles(a)
    var live:=_triangles(b)
    var counts:Array[int]=[]
    for pair in [[old,live],[live,old]]:
        var affected:=0
        for key:String in pair[0]:
            var n:int=pair[0][key]-pair[1].get(key,0)
            if n<=0:continue
            for record in bytes_to_var(key.hex_decode()):
                var v:Vector3=record[0]
                if absf(v.x)<.788 or absf(v.x)>.929 or v.y<.331 or v.y>.455 or v.z<-.773 or v.z>-.653:
                    print("OUTSIDE_MIRROR ",v);return false
            affected+=n
        counts.append(affected)
    print("PICKUP_MIRROR_SCOPE_COUNTS ",counts)
    return counts==[8,40]

func coat_rect(shell:MeshInstance3D,camera:Camera3D,side:float)->Rect2:
    var rect:=Rect2()
    var first:=true
    for x:float in [.78,.94]:
        for y:float in [.32,.46]:
            for z:float in [-.78,-.64]:
                var p:=shell.to_global(Vector3(side*x,y,z))
                if camera.is_position_behind(p):return Rect2()
                var uv:=camera.unproject_position(p)
                rect=Rect2(uv,Vector2.ONE) if first else rect.expand(uv);first=false
    return rect
func snapshot()->Image:
    RenderingServer.force_draw(true,0.0)
    return root.get_texture().get_image()
func scan_coat(a:Image,b:Image,target:Rect2i,scopes:Array[Rect2i])->Vector3i:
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
