extends SceneTree
## Diagnostic: same mesh/material/transforms, batches restricted to individual frontage.
const VIEW := Vector2i(960,540)
const Raw := preload("res://campaign/hist_01_raw_image.gd")
var originals:Array[MeshInstance3D]=[]
var batches:Array[MultiMeshInstance3D]=[]
func _initialize()->void:_run.call_deferred()
func fail(message:String)->void:push_error(message);quit(1)
func key(code:Key,pressed:bool)->void:
    var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=pressed
    Input.parse_input_event(e);Input.flush_buffered_events()
func toggle(stock:bool)->void:
    for n in originals:n.visible=stock
    for n in batches:n.visible=not stock
func measure(stock:bool,viewport:Viewport)->Dictionary:
    toggle(stock)
    var start:=Time.get_ticks_usec()
    RenderingServer.force_draw(true,0.0)
    var submit:=Time.get_ticks_usec()
    var im:=viewport.get_texture().get_image()
    return {"image":im.get_data(),"submit_us":submit-start,"elapsed_us":Time.get_ticks_usec()-start,
        "calls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
        "primitives":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
func compare(label:String,v:Viewport)->bool:
    var a:=measure(true,v);var b:=measure(false,v);var aa:=measure(true,v)
    if a.image!=aa.image or a.image!=b.image:
        var count:=0;var peak:=0
        if a.image.size()==b.image.size():
            for i in a.image.size():
                var delta:=absi(int(a.image[i])-int(b.image[i]));count+=int(delta>0);peak=maxi(peak,delta)
        print("RECON_BATCH_DELTA ",label," ",count," ",peak," baseline_repeat=",a.image==aa.image)
        return false
    var data:=[]
    for i in 8:
        var row:={}
        for stock:bool in ([true,false] if i%2==0 else [false,true]):
            var r:=measure(stock,v)
            if r.image!=a.image:return false
            r.erase("image");row["stock" if stock else "batch"]=r
        data.append(row)
    print("RECON_BATCH ",label," ",JSON.stringify(data))
    return true
func _run()->void:
    root.size=VIEW
    change_scene_to_file("res://campaign/hist_01_recon.tscn");await scene_changed
    var scene:=current_scene
    var groups:={}
    for child:Node in scene.get_children():
        if not child is MeshInstance3D or not child.mesh is BoxMesh or not child.has_meta("photo_semantic_frontage"):continue
        var id: Array=[child.mesh,child.material_override,child.layers,child.cast_shadow,child.get_meta("photo_semantic_frontage")]
        if not groups.has(id):groups[id]=[]
        groups[id].append(child)
    for group:Array in groups.values():
        if group.size()<2:continue
        var first:MeshInstance3D=group[0]
        var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=first.mesh;mm.instance_count=group.size()
        for i in group.size():
            var actor:MeshInstance3D=group[i]
            mm.set_instance_transform(i,actor.transform);originals.append(actor)
            if DisplayServer.get_name()!="headless" and mm.get_instance_transform(i)!=actor.transform:return fail("Transform changed")
        var batch:=MultiMeshInstance3D.new();batch.multimesh=mm;batch.material_override=first.material_override;batch.layers=first.layers;batch.cast_shadow=first.cast_shadow
        batch.hide();scene.add_child(batch);batches.append(batch)
    print("RECON_BATCH_SCOPE ",originals.size()," ",batches.size()," walls=",scene.get("_photo_support").surface_count())
    if originals.size()!=160 or batches.size()!=40 or scene.get("_photo_support").surface_count()!=20:return fail("Missing expected upper-window groups")
    if "--geometry-only" in OS.get_cmdline_user_args():quit();return
    var cart:Node3D=scene.get_node("Cart")
    for visit in 3:
        if visit>0:
            key(KEY_D,true)
            for i in 150:await physics_frame
            key(KEY_D,false)
        RenderingServer.render_loop_enabled=false
        if not compare("view-%d"%visit,root):return fail("Player view changed")
        var sensor:=SubViewport.new();sensor.size=Raw.IMAGE_SIZE;sensor.world_3d=scene.get_world_3d();sensor.render_target_update_mode=SubViewport.UPDATE_ALWAYS
        scene.add_child(sensor)
        var optic:=Camera3D.new();optic.keep_aspect=Camera3D.KEEP_HEIGHT;optic.fov=Raw.FOV_Y_DEG;optic.cull_mask=1;sensor.add_child(optic);optic.global_transform=Raw.optical_pose(cart.global_position);optic.make_current()
        # Keep stock actual sensor cull mask, world, and photo dimensions.
        if not compare("sensor-%d"%visit,sensor):return fail("Raw image changed")
        sensor.free();toggle(true);RenderingServer.render_loop_enabled=true
    key(KEY_ESCAPE,true);await scene_changed;key(KEY_ESCAPE,false)
    originals.clear();batches.clear()
    for i in 4:await process_frame
    print("RECON_BATCH_EXACT");quit()
