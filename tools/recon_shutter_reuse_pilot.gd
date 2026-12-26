extends SceneTree
## Native isolated diagnostic. Compare the actual Recon sensor configuration
## with a disabled viewport retained for subsequent exposures in the same scene.
const Raw=preload("res://campaign/hist_01_raw_image.gd")
const VIEW:=Vector2i(960,540)
var persistent:SubViewport
var persistent_optic:Camera3D
func _initialize()->void:_run.call_deferred()
func fail(message:String)->void:push_error(message);quit(1)
func key(code:Key,pressed:bool)->void:
    var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=pressed
    Input.parse_input_event(e);Input.flush_buffered_events()
func build(scene:Node3D)->Array:
    var sensor:=SubViewport.new()
    sensor.size=Raw.IMAGE_SIZE
    sensor.world_3d=scene.get_world_3d()
    sensor.render_target_update_mode=SubViewport.UPDATE_DISABLED
    sensor.gui_disable_input=true
    scene.add_child(sensor)
    var optic:=Camera3D.new()
    optic.keep_aspect=Camera3D.KEEP_HEIGHT
    optic.fov=Raw.FOV_Y_DEG
    optic.cull_mask=1
    sensor.add_child(optic)
    return [sensor,optic]
func shot(scene:Node3D,pose:Transform3D,reuse:bool)->Dictionary:
    var start:=Time.get_ticks_usec()
    var sensor:SubViewport
    var optic:Camera3D
    if reuse:
        if persistent==null:
            var nodes:=build(scene);persistent=nodes[0];persistent_optic=nodes[1]
        sensor=persistent;optic=persistent_optic
    else:
        var nodes:=build(scene);sensor=nodes[0];optic=nodes[1]
    optic.global_transform=pose;optic.make_current()
    var build_end:=Time.get_ticks_usec()
    sensor.render_target_update_mode=SubViewport.UPDATE_ONCE
    RenderingServer.force_draw(true,0.0)
    var draw_end:=Time.get_ticks_usec()
    var image:=sensor.get_texture().get_image()
    var read_end:=Time.get_ticks_usec()
    if not reuse:sensor.free()
    if image==null or image.get_size()!=Raw.IMAGE_SIZE:return {}
    return {"pixels":image.get_data(),"format":image.get_format(),"build_us":build_end-start,"draw_us":draw_end-build_end,
        "read_us":read_end-draw_end,"total_us":Time.get_ticks_usec()-start}
func compare(scene:Node3D,pose:Transform3D,label:String)->bool:
    RenderingServer.render_loop_enabled=false
    var rid:=root.get_viewport_rid()
    var mode:=RenderingServer.viewport_get_update_mode(rid)
    RenderingServer.viewport_set_update_mode(rid,RenderingServer.VIEWPORT_UPDATE_DISABLED)
    var a:=shot(scene,pose,false);var b:=shot(scene,pose,true);var aa:=shot(scene,pose,false)
    var passed:bool=not a.is_empty() and not b.is_empty() and not aa.is_empty() and a.format==b.format and a.format==aa.format and a.pixels==b.pixels and a.pixels==aa.pixels
    var samples:=[]
    if passed:
        for i in 10:
            var row:={}
            for reuse:bool in ([false,true] if i%2==0 else [true,false]):
                var d:=shot(scene,pose,reuse)
                if d.is_empty() or d.format!=a.format or d.pixels!=a.pixels:
                    passed=false;break
                d.erase("pixels");d.erase("format");row["reuse" if reuse else "fresh"]=d
            if not passed:break
            samples.append(row)
    RenderingServer.viewport_set_update_mode(rid,mode)
    RenderingServer.render_loop_enabled=true
    print("SHUTTER_REUSE ",label," exact=",passed," ",JSON.stringify(samples))
    return passed
func _run()->void:
    root.size=VIEW
    change_scene_to_file("res://campaign/hist_01_recon.tscn");await scene_changed
    var scene:=current_scene
    if DisplayServer.get_name()=="headless":
        var a:=build(scene)
        assert(a[0].size==Raw.IMAGE_SIZE and a[0].world_3d==scene.get_world_3d() and a[1].cull_mask==1)
        a[0].free()
        print("SHUTTER_REUSE_SCOPE");quit();return
    var cart:Node3D=scene.get_node("Cart")
    for visit:int in 4:
        if visit>0:
            key(KEY_D,true)
            for i in 150:await physics_frame
            key(KEY_D,false)
        await RenderingServer.frame_post_draw
        var pose:=Raw.optical_pose(cart.global_position,0.0 if visit%2==0 else 26.0,0.0 if visit<2 else (15.0 if visit==2 else -15.0))
        if not compare(scene,pose,"pose-%d"%visit):return fail("Sensor RGB bytes changed or timing incomplete")
        await RenderingServer.frame_post_draw
    # Scene retirement releases the single retained sensor with its parent.
    var sensor_id:=persistent.get_instance_id()
    persistent=null;persistent_optic=null
    key(KEY_ESCAPE,true);await scene_changed;key(KEY_ESCAPE,false)
    for i in 4:await process_frame
    if is_instance_id_valid(sensor_id):return fail("Sensor survived scene exit")
    print("SHUTTER_REUSE_EXACT");quit()
