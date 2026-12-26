extends SceneTree
## Two modeled cab pulls in the existing opaque bank. Exact old triangle stream, envelope and collider.
const VIEW:=Vector2i(960,540)
const Art=preload("res://street/street_vehicle_art.gd")
const Van=preload("res://street/street_depot_panelvan.gd")
var _scope_only:bool="--geometry-only" in OS.get_cmdline_user_args()
var _census:bool="--census-only" in OS.get_cmdline_user_args()
var _out:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
class Stock extends "res://street/street_depot_panelvan.gd":
    func _cab_pulls_enabled()->bool:
        return false

func _initialize()->void: _run.call_deferred()

func _run()->void:
    root.size=VIEW
    Van._van_samples=[]
    var old:=Stock.new().make_van()
    var a:=Van._van_samples
    Van._van_samples=[]
    var trial:=Van.new().make_van()
    var b:=Van._van_samples
    if var_to_bytes(b)!=var_to_bytes(Van.ParkedFactory.read_van()):
        old.free();trial.free();return _fail("Van author and verified packet differ")
    var old_shell:MeshInstance3D=old.get_node("PanelVanBody")
    var trial_shell:MeshInstance3D=trial.get_node("PanelVanBody")
    var old_mesh:=old_shell.mesh as ArrayMesh
    var new_mesh:=trial_shell.mesh as ArrayMesh
    if not scope(a,b) or old_mesh.get_aabb()!=new_mesh.get_aabb():
        old.free();trial.free();return _fail("Van cab pulls escape scope")
    if old_shell.material_override.albedo_texture!=trial_shell.material_override.albedo_texture:
        old.free();trial.free();return _fail("Van atlas changed")
    var ac:CollisionShape3D=old.get_child(1)
    var bc:CollisionShape3D=trial.get_child(1)
    if ac.transform!=bc.transform or ac.shape.size!=bc.shape.size or bc.shape.size!=Vector3(1.90,1.82,3.92):
        old.free();trial.free();return _fail("Van collision changed")
    old.free();trial.free()
    print("GSA_OTA_PARKED_VAN_CAB_PULL_SCOPE_PASS 2 32")
    if _scope_only:quit();return
    if not _census and DisplayServer.get_name()=="headless":return _fail("Native pull witness required")
    for east:bool in [true,false]:
        var light:=await _route(east,old_mesh,new_mesh)
        if light.is_empty():return _fail("No ordinary cab pull view")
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
    print("GSA_OTA_PARKED_VAN_CAB_PULL_FRAMING_PASS 2" if _census else "GSA_OTA_PARKED_VAN_CAB_PULL_NATIVE_PASS 2")
    quit.call_deferred()

func _route(east:bool,stock:ArrayMesh,trial:ArrayMesh)->String:
    change_scene_to_file("res://Title.tscn");await scene_changed
    if not current_scene.get_node("Center/Content/Street").has_focus():return ""
    _key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
    var actor:CharacterBody3D=current_scene.get_node("Walker")
    var car:StaticBody3D=current_scene.get_node("DepotPanelVan")
    var shell:MeshInstance3D=car.get_node("PanelVanBody")
    var live:=shell.mesh as ArrayMesh
    if var_to_bytes(live.surface_get_arrays(0))!=var_to_bytes(trial.surface_get_arrays(0)):return ""
    var collision:=_shape_signature(car)
    if collision.size()!=1 or collision[0][4]!=Vector3(1.90,1.82,3.92):return ""
    var camera:=root.get_camera_3d()
    var sun:=Vector3.ZERO
    for n in current_scene.get_children():
        if n is DirectionalLight3D and n.shadow_enabled:sun=n.global_basis.z;break
    if sun.y<=.05:return ""
    RenderingServer.render_loop_enabled=false
    var wanted:=21.0 if east else 14.45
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
        var outward:=shell.global_basis.x*side
        for axle:float in [-.275]:
            var center:=shell.to_global(Vector3(side*.9,.2045,axle))
            var distance:=center.distance_to(camera.global_position)
            if distance<2.5 or distance>9.0 or outward.dot(center.direction_to(camera.global_position))<.30:continue
            if not _visible(center+outward*.075,camera.global_position,car,actor):continue
            var target:=pull_rect(shell,camera,side,sun,false)
            if target.size.x<8 or target.size.y<4 or not Rect2(Vector2.ZERO,VIEW).grow(-18).encloses(target):continue
            var lit:=outward.dot(sun)>.16 and _visible(center+outward*.075,center+sun*45,car,actor)
            var light:="sun" if lit else "shade"
            var view:="east" if east else "west"
            if _census:
                _key(KEY_W,false)
                print("GSA_OTA_PARKED_VAN_CAB_PULL_FRAME ",JSON.stringify([tick,view,light,distance,str(target)]))
                return light
            var scopes:Array[Rect2i]=[]
            for sx:float in [-1,1]:
                scopes.append(Rect2i(pull_rect(shell,camera,sx,sun,false).grow(5)))
                scopes.append(Rect2i(pull_rect(shell,camera,sx,sun,true).grow(6)))
            shell.mesh=stock;var before:=snapshot()
            shell.mesh=live;var after:=snapshot()
            shell.mesh=stock;var again:=snapshot()
            shell.mesh=live
            if before==null or after==null or again==null or before.get_size()!=VIEW or before.get_data()!=again.get_data():continue
            var diff:=scan_wheels(before,after,Rect2i(target.grow(3)),scopes)
            if diff.y!=0 or diff.x<8 or diff.z<8:continue
            if _out.is_empty() or before.save_png(_out.path_join("van-cab-pull-"+view+"-before.png"))!=OK or after.save_png(_out.path_join("van-cab-pull-"+view+"-after.png"))!=OK:
                _key(KEY_W,false);return ""
            _key(KEY_W,false)
            print("GSA_OTA_PARKED_VAN_CAB_PULL_RGB ",JSON.stringify([tick,view,light,distance,diff.x,diff.y,diff.z]))
            return light if _shape_signature(car)==collision else ""
    _key(KEY_W,false)
    return ""
func scope(a:Array,b:Array)->bool:
    var old:PackedInt32Array=a[Mesh.ARRAY_INDEX]
    var fresh:PackedInt32Array=b[Mesh.ARRAY_INDEX]
    if old.size()!=2778 or fresh.size()!=2874:return false
    var counts:=Vector2i.ZERO
    for i in old.size():
        for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_COLOR]:
            if a[attr][old[i]]!=b[attr][fresh[i]]:return false
    for i in range(old.size(),fresh.size(),3):
        var side:=signf(b[Mesh.ARRAY_VERTEX][fresh[i]].x)
        for j in 3:
            var k:=fresh[i+j]
            var v:Vector3=b[Mesh.ARRAY_VERTEX][k]
            if absf(v.x)<.881 or absf(v.x)>.901 or signf(v.x)!=side or v.y<.169 or v.y>.240 or v.z<-.386 or v.z>-.164:return false
            if b[Mesh.ARRAY_TEX_UV][k]!=Art.Glass.SOLID_UV:return false
        counts[int(side>0.0)]+=1
    return counts==Vector2i(16,16)

func pull_rect(shell:MeshInstance3D,camera:Camera3D,side:float,sun:Vector3,shadow:bool)->Rect2:
    var rect:=Rect2()
    var first:=true
    for x:float in [.882,.900]:
        for y:float in [.170,.239]:
            for z:float in [-.385,-.165]:
                var p:=shell.to_global(Vector3(side*x,y,z))
                if shadow:
                    # Cover the tiny extrusion's cast on nearby body or ground.
                    for t:float in [0.04,0.12,0.32,1.2]:
                        var q:=p-sun*t
                        if camera.is_position_behind(q):continue
                        var uv:=camera.unproject_position(q)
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
