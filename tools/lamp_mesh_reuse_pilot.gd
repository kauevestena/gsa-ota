extends SceneTree
const VIEW=Vector2i(960,540)
const SIZES=[Vector3(.11,5.5,.11),Vector3(1.22,.11,.11),Vector3(.4,.14,.24)]
var originals:Array[Mesh]=[]
var actors:Array[MeshInstance3D]=[]
var shared:Dictionary={}
func _initialize():call_deferred("_run")
func _key(code:Key,pressed:bool)->void:
    var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=pressed
    Input.parse_input_event(event);Input.flush_buffered_events()
func _draw(stock:bool)->Dictionary:
    for i in actors.size():actors[i].mesh=originals[i] if stock else shared[(originals[i] as BoxMesh).size]
    var start:=Time.get_ticks_usec()
    RenderingServer.force_draw(true,0.0)
    var submit:=Time.get_ticks_usec()
    var img:=root.get_texture().get_image()
    return {"image":img.get_data(),"draw_us":submit-start,
        "drawcalls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
        "primitives":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
func _run():
    root.size=VIEW
    change_scene_to_file("res://Title.tscn");await scene_changed
    _key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
    for child in current_scene.get_children():
        if child is MeshInstance3D and child.mesh is BoxMesh and child.mesh.size in SIZES:
            actors.append(child);originals.append(child.mesh)
            if not shared.has(child.mesh.size):shared[child.mesh.size]=child.mesh
    if actors.size()!=18 or shared.size()!=3:
        push_error("Expected eighteen lamp parts");quit(1);return
    if "--geometry-only" in OS.get_cmdline_user_args():
        print("LAMP_REUSE_SCOPE 18 3");quit();return
    for step in [0,90,140]:
        if step>0:
            _key(KEY_S,true)
            for i in step:await physics_frame
            _key(KEY_S,false)
            for i in 12:await physics_frame
        RenderingServer.render_loop_enabled=false
        var a:=_draw(true);var b:=_draw(false);var aa:=_draw(true)
        if a.image!=b.image or a.image!=aa.image:
            push_error("Lamp reuse changed ordinary rendered image");quit(1);return
        var pairs=[]
        for i in 8:
            var row={}
            for stock in ([true,false] if i%2==0 else [false,true]):
                var d:=_draw(stock)
                if d.image!=a.image:
                    push_error("A/B diverged");quit(1);return
                d.erase("image");row["stock" if stock else "reuse"]=d
            pairs.append(row)
        print("LAMP_REUSE_RESULT ",step," ",JSON.stringify(pairs))
        _draw(true);RenderingServer.render_loop_enabled=true
    _key(KEY_ESCAPE,true);await scene_changed;_key(KEY_ESCAPE,false)
    actors.clear();originals.clear();shared.clear()
    for i in 4:await process_frame
    print("LAMP_REUSE_EXACT");quit.call_deferred()
