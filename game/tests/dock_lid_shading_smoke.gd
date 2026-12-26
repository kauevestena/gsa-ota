extends "res://tests/street_cast_review.gd"
## The two original fitted lids change only paint, including a real walking view.
const Face=preload("res://street/street_face.gd")
const Human=preload("res://street/street_human.gd")
const Probe=preload("res://street/face_skin_probe.gd")
const COMPLEXIONS=[Color("#a67f61"),Color("#ae8065"),Color("#825a4b"),Color("#b28465"),Color("#855942"),Color("#b79471")]
const VIEW=Vector2i(960,540)
const FRONT_ROUTE=[[KEY_D,59],[KEY_W,241],[0,96],[KEY_A,143],[KEY_W,274],[0,1024]]
const OBLIQUE_ROUTE=[[KEY_A,85],[KEY_W,570],[0,2000]]
var _census:bool="--census-only" in OS.get_cmdline_user_args()
var _scope_only:bool="--geometry-only" in OS.get_cmdline_user_args()
var _output:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _prior:Array[ArrayMesh]=[]
var _present:Array[ArrayMesh]=[]
var _eyes:Array[MeshInstance3D]=[]

func _scope()->bool:
    var rows:=Human._read_eye_bank(Human.EYE_BANK_PATH)
    if rows.size()!=6:return false
    var owner:=Human.new()
    var changed:=0
    for id in 6:
        owner.face_id=id;owner.skin=COMPLEXIONS[id]
        var profile:Vector4=Human.HEADS[id]
        var face:=Face._mesh_from_samples(Face._painted_shell(profile.z,profile.w,id,owner.skin)).get_faces()
        var probe:=Probe.new(face)
        var centers:Array=[.033,.035,.034,.035,.036,.032]
        var lift:Array=[.001,0.0,.004,-.002,0.0,.005]
        var y:float=.086+lift[id]*.3
        for eye in 2:
            var side:float=-1.0 if eye==0 else 1.0
            var a:=owner._eyelid_sample_arrays(side,centers[id],y,probe,false)
            var b:=owner._eyelid_sample_arrays(side,centers[id],y,probe)
            if var_to_bytes(b)!=var_to_bytes(rows[id][5][eye][1]):return false
            for field in Mesh.ARRAY_MAX:
                if (field!=Mesh.ARRAY_COLOR or id!=3) and a[field]!=b[field]:return false
            if id!=3:continue
            for i in a[Mesh.ARRAY_COLOR].size():
                var old:Color=a[Mesh.ARRAY_COLOR][i]
                var now:Color=b[Mesh.ARRAY_COLOR][i]
                if old!=now:
                    if old.a!=now.a:return false
                    changed+=1
            var low:=ArrayMesh.new();low.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
            var high:=ArrayMesh.new();high.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,b)
            if low.get_faces()!=high.get_faces() or high.get_faces()!=rows[id][5][eye][2]:return false
            for step in range(-Human.EYE_STEPS,Human.EYE_STEPS+1):
                var at:=Vector2(side*float(centers[id])+float(step)*Human.IRIS_TRAVEL/Human.EYE_STEPS,y+.00015)
                var index:=step+Human.EYE_STEPS
                if var_to_bytes(owner._round_iris_sample_arrays(at,low.get_faces()))!=var_to_bytes(rows[id][5][eye][3][index][1]):return false
    owner.add_child(owner._body);owner.add_child(owner._leg_rig);owner.free()
    if changed!=52:return false
    print("GSA_OTA_DOCK_LID_SHADE_SCOPE_PASS 52")
    return true

func _run()->void:
    if not _scope():return _fail("Dock lids changed geometry, unrelated banks or gaze")
    if _scope_only:quit();return
    root.size=VIEW
    var front:=await _route_view(FRONT_ROUTE,"front")
    if not front:return _fail("No readable ordinary front eye view")
    var oblique:=await _route_view(OBLIQUE_ROUTE,"oblique")
    if not oblique:return _fail("No readable ordinary oblique eye view")
    print("GSA_OTA_DOCK_LID_SHADE_FRAMING_PASS 2" if _census else "GSA_OTA_DOCK_LID_SHADE_NATIVE_PASS 2")
    quit.call_deferred()

func _route_view(route:Array, want:String)->bool:
    change_scene_to_file("res://Title.tscn");await scene_changed
    if not current_scene.get_node("Center/Content/Street").has_focus():printerr("Normal Street focus required");return false
    _key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
    var walker:=current_scene.get_node("Walker") as CharacterBody3D
    var resident:=current_scene.get_node("Pedestrians").get_child(2) as Node3D
    var model:=resident.get_node("StreetHuman")
    var shell:=model.find_child("FaceSkin",true,false) as MeshInstance3D
    if model.face_id!=3 or model.outfit_id!="dock worker" or shell==null:printerr("Ordinary dock worker required");return false
    var probe:=Probe.new(shell.mesh.get_faces())
    var y:=.086-.002*.3
    for side:float in [-1,1]:
        var eye:=model.find_child("LeftLidContour" if side<0 else "RightLidContour",true,false) as MeshInstance3D
        if eye==null:printerr("Expected ordinary lid mesh");return false
        var live:=eye.mesh as ArrayMesh
        var stock:=ArrayMesh.new();stock.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,model._eyelid_sample_arrays(side,.035,y,probe,false))
        if stock.get_faces()!=live.get_faces():printerr("Lid anatomy diverged");return false
        _eyes.append(eye);_present.append(live);_prior.append(stock)
    if not _census and DisplayServer.get_name()=="headless":printerr("Native renderer required");return false
    var camera:=root.get_camera_3d()
    var found:Dictionary={}
    var tick:=0
    RenderingServer.render_loop_enabled=false
    for leg:Array in route:
        var key:Key=leg[0]
        if key!=0:_key(key,true)
        for i in leg[1]:
            await physics_frame;tick+=1
            var feet:Vector3=model.to_global(Vector3(0,.04,0))
            var head:Vector3=model.to_global(Vector3(0,1.72,0))
            var depth:=-(camera.global_transform.affine_inverse()*feet).z
            var incidence:=(-shell.global_basis.z.normalized()).dot(shell.global_position.direction_to(camera.global_position))
            if depth<2.0 or depth>7.2 or incidence<.4 or not walker.is_on_floor() or not _readable(walker,camera,feet,head,depth):continue
            if model._blink_closure>.15 or (want=="front" and incidence<.88) or (want=="oblique" and incidence>.76):continue
            var label:=want
            if found.has(label):continue
            var regions:Array[Rect2i]=[]
            for eye in _eyes:
                var points:PackedVector3Array=eye.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
                var rect:=Rect2(camera.unproject_position(eye.to_global(points[0])),Vector2.ZERO)
                for p in points:rect=rect.expand(camera.unproject_position(eye.to_global(p)))
                if rect.size.x<2 or rect.size.y<1 or not root.get_visible_rect().grow(-8).encloses(rect):break
                regions.append(Rect2i(rect.grow(2)))
            if regions.size()!=2:continue
            if _census or _compare(regions,label,tick):
                found[label]=[tick,depth,incidence,str(regions)]
                if found.size()==1:break
        if key!=0:_key(key,false)
        if found.size()==1:break
    _switch(true);RenderingServer.render_loop_enabled=true
    print("GSA_OTA_DOCK_LID_SHADE_FRAMING ",JSON.stringify(found))
    _eyes.clear();_prior.clear();_present.clear();unload_current_scene()
    for i in 4:await process_frame
    return found.size()==1

func _switch(present:bool)->void:
    for i in 2:_eyes[i].mesh=_present[i] if present else _prior[i]
func _pixels()->PackedByteArray:
    RenderingServer.force_draw(true,0.0)
    var img:=root.get_texture().get_image()
    return img.get_data() if img!=null and img.get_size()==VIEW else PackedByteArray()
func _compare(crops:Array[Rect2i],label:String,tick:int)->bool:
    _switch(false);var a:=_pixels()
    _switch(true);var b:=_pixels()
    _switch(false);var aa:=_pixels()
    _switch(true)
    if a.is_empty() or a.size()!=b.size() or a!=aa:return false
    var channels:=a.size()/(VIEW.x*VIEW.y)
    var strong:=0;var outside:=0;var peak:=0
    for i in VIEW.x*VIEW.y:
        var at:=i*channels
        var delta:=maxi(absi(a[at]-b[at]),maxi(absi(a[at+1]-b[at+1]),absi(a[at+2]-b[at+2])))
        if delta==0:continue
        var pt:=Vector2i(i%VIEW.x,i/VIEW.x)
        if not crops[0].has_point(pt) and not crops[1].has_point(pt):outside+=1
        elif delta>=4:strong+=1;peak=maxi(peak,delta)
    print("DOCK_LID_SHADE_RGB ",JSON.stringify([tick,label,strong,outside,peak]))
    if outside!=0 or strong<4 or peak<8 or _output.is_empty():return false
    for pair in [["before",a],["after",b]]:
        var format:=Image.FORMAT_RGBA8 if channels==4 else Image.FORMAT_RGB8
        if Image.create_from_data(VIEW.x,VIEW.y,false,format,pair[1]).save_png(_output.path_join("dock-lid-"+label+"-"+pair[0]+".png"))!=OK:return false
    return true
