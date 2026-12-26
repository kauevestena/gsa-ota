extends SceneTree
## Diagnostic only: preserve exact boxes, material and transform; batch each track leg.
const VIEW := Vector2i(960,540)
const GATES := preload("res://campaign/park_sprint.gd").GATES
var originals: Array[MeshInstance3D] = []
var batches: Array[MultiMeshInstance3D] = []
var _points := [0, 280, 700, 1200, 1700]
func _initialize() -> void:
    _run.call_deferred()
func _key(code: Key, pressed: bool) -> void:
    if Input.is_physical_key_pressed(code)==pressed:return
    var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=pressed
    Input.parse_input_event(event);Input.flush_buffered_events()
func _fail(message: String) -> void:
    push_error(message);quit(1)
func _draw(stock: bool) -> Dictionary:
    for actor in originals: actor.visible=stock
    for batch in batches: batch.visible=not stock
    var started:=Time.get_ticks_usec()
    RenderingServer.force_draw(true,0.0)
    var submit:=Time.get_ticks_usec()
    var img:=root.get_texture().get_image()
    return {"image":img.get_data(),"draw_us":submit-started,
        "drawcalls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
        "primitives":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
func _compare(tick: int) -> bool:
    RenderingServer.render_loop_enabled=false
    var a:=_draw(true);var b:=_draw(false);var aa:=_draw(true)
    if a.image!=aa.image or a.image!=b.image:
        var count:=0;var peak:=0
        if a.image.size()==b.image.size():
            for i in a.image.size():
                var d:=absi(a.image[i]-b.image[i]);count+=int(d>0);peak=maxi(peak,d)
        print("PARK_DASH_PIXEL_DELTA ",tick," ",count," ",peak)
        RenderingServer.render_loop_enabled=true
        return false
    var pairs=[]
    for i in 8:
        var row={}
        for stock in ([true,false] if i%2==0 else [false,true]):
            var d:=_draw(stock)
            if d.image!=a.image:
                RenderingServer.render_loop_enabled=true
                return false
            d.erase("image");row["stock" if stock else "batch"]=d
        pairs.append(row)
    print("PARK_DASH_RESULT ",tick," ",JSON.stringify(pairs))
    _draw(true);RenderingServer.render_loop_enabled=true
    return true
func _run() -> void:
    root.size=VIEW
    change_scene_to_file("res://Title.tscn");await scene_changed
    current_scene.get_node("ParkSprint").grab_focus()
    _key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false)
    for i in 12:
        await process_frame
        if current_scene.scene_file_path=="res://campaign/park_sprint_preview.tscn":break
    if current_scene.scene_file_path!="res://campaign/park_sprint_preview.tscn":return _fail("Park launch failed")
    var scene:=current_scene
    var groups:Array[Array]=[[],[],[],[]]
    for child in scene.get_children():
        if child is MeshInstance3D and child.mesh is BoxMesh and child.mesh.size==Vector3(.78,.008,.10):
            originals.append(child)
            for leg in 4:
                if child.position.x>=GATES[leg][0] and child.position.x<GATES[leg+1][0]:
                    groups[leg].append(child);break
    var total:=0
    for group in groups:
        if group.size()<2:return _fail("Missing leg dash group")
        total+=group.size();var first:MeshInstance3D=group[0]
        var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
        mm.mesh=first.mesh;mm.instance_count=group.size()
        for i in group.size():
            var actor:MeshInstance3D=group[i]
            if actor.material_override!=first.material_override or actor.mesh.size!=first.mesh.size or actor.cast_shadow!=first.cast_shadow:return _fail("Non-identical box finish")
            mm.set_instance_transform(i,actor.transform)
            if DisplayServer.get_name()!="headless" and mm.get_instance_transform(i)!=actor.transform:return _fail("Native transform encoding changed")
        var mesh:=MultiMeshInstance3D.new();mesh.multimesh=mm;mesh.material_override=first.material_override
        mesh.cast_shadow=first.cast_shadow;mesh.hide();scene.add_child(mesh);batches.append(mesh)
    if total!=originals.size():return _fail("Incomplete dash group")
    print("PARK_DASH_SCOPE ",total," ",batches.size()," ",groups.map(func(g):return g.size()))
    if "--geometry-only" in OS.get_cmdline_user_args():quit();return
    var f:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/park_sprint/controls.json"))
    var trace:Dictionary={}
    for c in f.traces:
        if c.outcome.state=="finished":trace=c;break
    if trace.is_empty():return _fail("No qualified trace")
    var tick:=0
    if not _compare(0):return _fail("Grid changed")
    for command in trace.inputs:
        _key(KEY_W,command[1]==1);_key(KEY_A,command[3]==1);_key(KEY_D,command[3]==-1);_key(KEY_SPACE,command[2]==1)
        for i in int(command[0]):
            await physics_frame
            tick+=1
            if tick in _points and not _compare(tick):return _fail("Ordinary route changed")
    for code in [KEY_W,KEY_A,KEY_D,KEY_SPACE]:_key(code,false)
    var result:Dictionary=scene.rider.score()
    if result.state!=trace.outcome.state or result.medal!=trace.outcome.medal or result.gate!=trace.outcome.gate or absf(result.seconds-trace.outcome.seconds)>1e-7:return _fail("Scoring changed")
    print("PARK_DASH_SCORE ",JSON.stringify(result))
    _key(KEY_ESCAPE,true);await scene_changed;_key(KEY_ESCAPE,false)
    originals.clear();batches.clear()
    for i in 4:await process_frame
    print("PARK_DASH_EXACT");quit.call_deferred()
