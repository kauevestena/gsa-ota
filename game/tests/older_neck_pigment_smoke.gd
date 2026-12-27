extends "res://tests/street_cast_review.gd"
## Older work-jacket resident collar-to-jaw pigment; exact skinned geometry and upper seam.
const Human=preload("res://street/street_human.gd")
const VIEW:=Vector2i(960,540)
const ROUTE:=[[KEY_D,50],[KEY_W,220],[0,2300]]
var _census:bool="--census-only" in OS.get_cmdline_user_args()
var _scope_only:bool="--geometry-only" in OS.get_cmdline_user_args()
var _out:=OS.get_environment("GSA_OTA_STREET_CAPTURE")

func _run()->void:
    root.size=VIEW
    change_scene_to_file("res://Title.tscn");await scene_changed
    if not current_scene.get_node("Center/Content/Street").has_focus():return _fail("Normal Street focus required")
    _key(KEY_ENTER,true);await process_frame;_key(KEY_ENTER,false);await scene_changed
    var walker:=current_scene.get_node("Walker") as CharacterBody3D
    var model:=current_scene.get_node("Pedestrians").get_child(0).get_node("StreetHuman") as Node3D
    if model.face_id!=1 or model.outfit_id!="work jacket":return _fail("Stock older resident required")
    var shell:=model._body.get_node("StreetNeck") as MeshInstance3D
    var face:=model._head_pivot.get_node("FaceSkin") as MeshInstance3D
    var live:=shell.mesh as ArrayMesh
    var newer:=live.surface_get_arrays(0)
    var width:=lerpf(.91,1.12,inverse_lerp(.88,1.26,Human.BODY_PROFILES[1].x))
    var head_size:=Vector3(Human.HEADS[1].x,Human.HEADS[1].y,1)
    var stock_arrays:Array=model._neck_join_surfaces(width,model._head_pivot.position,head_size,Human.Face.neck_rim(face.mesh))[1]
    var old:=ArrayMesh.new();old.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,stock_arrays)
    if old.get_aabb()!=live.get_aabb() or old.get_surface_count()!=1:return _fail("Neck geometry changed")
    var skin:Color=model.skin
    var stock_material:StandardMaterial3D=model._material(skin)
    var finish:=shell.material_override as StandardMaterial3D
    if not finish.vertex_color_use_as_albedo or not finish.vertex_color_is_srgb or finish.albedo_color!=Color.WHITE or finish!=face.material_override:return _fail("Expected shared face pigment finish, independent of arm skin")
    var colors:PackedColorArray=newer[Mesh.ARRAY_COLOR]
    var weights:PackedFloat32Array=newer[Mesh.ARRAY_WEIGHTS]
    var expected:Array=model._older_neck_pigment(stock_arrays,skin)
    var expected_mesh:=ArrayMesh.new();expected_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,expected)
    if expected_mesh.surface_get_arrays(0)!=newer:return _fail("Packed neck differs from scoped tint")
    var before:=old.surface_get_arrays(0)
    for k in Mesh.ARRAY_MAX:
        if k!=Mesh.ARRAY_COLOR and before[k]!=newer[k]:return _fail("Non-color neck data changed: "+str(k))
    var changed:=0;var joined:=0
    var positions:PackedVector3Array=newer[Mesh.ARRAY_VERTEX]
    for i in colors.size():
        if colors[i].a!=1.0 or colors[i].r>skin.r+.004 or colors[i].g>skin.g+.004 or colors[i].b>skin.b+.004:return _fail("Pigment exceeded complexion")
        if weights[i*4+1]>.99:
            if colors[i].to_html()!=skin.to_html():return _fail("Upper rim color changed")
            joined+=1
        elif colors[i].to_html()!=skin.to_html():changed+=1
    if changed!=120 or joined!=24:return _fail("Wrong neck vertex budget %d %d"%[changed,joined])
    for member in current_scene.get_node("Pedestrians").get_children():
        if member==model.get_parent():continue
        var other:=member.get_node("StreetHuman")
        if other.face_id==4:continue # independently checked by track_neck_pigment_smoke
        if other._body.get_node("StreetNeck").mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]!=null:
            return _fail("Unrelated resident colored")
    print("GSA_OTA_OLDER_NECK_PIGMENT_SCOPE_PASS 120 24")
    if _scope_only:quit();return
    if not _census and DisplayServer.get_name()=="headless":return _fail("Native renderer required")
    var camera:=root.get_camera_3d()
    var found:Dictionary={}
    var tick:=0
    RenderingServer.render_loop_enabled=false
    for leg:Array in ROUTE:
        var key:Key=leg[0]
        if key!=0:_key(key,true)
        for i in leg[1]:
            await physics_frame;tick+=1
            var feet:Vector3=model.to_global(Vector3(0,.04,0))
            var head:Vector3=model.to_global(Vector3(0,1.72,0))
            var depth:=-(camera.global_transform.affine_inverse()*feet).z
            var incidence:=(-face.global_basis.z.normalized()).dot(face.global_position.direction_to(camera.global_position))
            if depth<2 or depth>7.2 or incidence<.4 or not walker.is_on_floor() or not _readable(walker,camera,feet,head,depth):continue
            if incidence<.80 and incidence>=.75:continue
            var label:="front" if incidence>=.80 else "oblique"
            if found.has(label):continue
            var rect:=neck_rect(camera,shell,model._neck_rig,positions,weights)
            if rect.size.x<9 or rect.size.y<5 or not root.get_visible_rect().grow(-8).encloses(rect):continue
            if _census or compare(shell,live,old,finish,stock_material,Rect2i(rect.grow(4)),label,tick):
                found[label]=[tick,depth,incidence,str(rect)]
                if found.size()==2:break
        if key!=0:_key(key,false)
        if found.size()==2:break
    shell.mesh=live;shell.material_override=finish
    RenderingServer.render_loop_enabled=true
    print("GSA_OTA_OLDER_NECK_PIGMENT_FRAMING ",JSON.stringify(found))
    if found.size()!=2:return _fail("Two normal neck views required")
    var street:=current_scene.get_instance_id()
    _key(KEY_ESCAPE,true);await scene_changed;_key(KEY_ESCAPE,false)
    if current_scene.scene_file_path!="res://Title.tscn":return _fail("Normal title exit missing")
    if not _census:
        await RenderingServer.frame_post_draw
        var stop:=Time.get_ticks_msec()+300
        while Time.get_ticks_msec()<stop:await process_frame
    for i in 4:await process_frame
    if is_instance_id_valid(street):return _fail("Street did not retire")
    print("GSA_OTA_OLDER_NECK_PIGMENT_NORMAL_EXIT_PASS")
    print("GSA_OTA_OLDER_NECK_PIGMENT_FRAMING_PASS 2" if _census else "GSA_OTA_OLDER_NECK_PIGMENT_NATIVE_PASS 2")
    quit.call_deferred()

func neck_rect(camera:Camera3D,shell:MeshInstance3D,rig:Skeleton3D,points:PackedVector3Array,weights:PackedFloat32Array)->Rect2:
    var result:=Rect2()
    var pose:=rig.get_bone_global_pose(1)*shell.skin.get_bind_pose(1)
    for i in points.size():
        var local:=points[i].lerp(pose*points[i],weights[i*4+1])
        var projected:=camera.unproject_position(shell.to_global(local))
        result=Rect2(projected,Vector2.ZERO) if i==0 else result.expand(projected)
    return result

func compare(shell:MeshInstance3D,live:ArrayMesh,stock:ArrayMesh,new_mat:Material,old_mat:Material,crop:Rect2i,label:String,tick:int)->bool:
    shell.mesh=stock;shell.material_override=old_mat
    var a:=pixels()
    shell.mesh=live;shell.material_override=new_mat
    var b:=pixels()
    shell.mesh=stock;shell.material_override=old_mat
    var aa:=pixels()
    shell.mesh=live;shell.material_override=new_mat
    if a.is_empty() or a!=aa or a.size()!=b.size():return false
    var channels:=a.size()/(VIEW.x*VIEW.y)
    var strong:=0;var outside:=0;var peak:=0
    for i in VIEW.x*VIEW.y:
        var off:=i*channels
        var d:=maxi(absi(a[off]-b[off]),maxi(absi(a[off+1]-b[off+1]),absi(a[off+2]-b[off+2])))
        if d==0:continue
        if not crop.has_point(Vector2i(i%VIEW.x,i/VIEW.x)):outside+=1
        elif d>=4:strong+=1;peak=maxi(peak,d)
    print("OLDER_NECK_RGB ",JSON.stringify([tick,label,strong,outside,peak]))
    if outside!=0 or strong<10 or peak<8:return false
    if _out.is_empty():return false
    for pair in [["before",a],["after",b]]:
        var format:=Image.FORMAT_RGBA8 if channels==4 else Image.FORMAT_RGB8
        if Image.create_from_data(VIEW.x,VIEW.y,false,format,pair[1]).save_png(_out.path_join("older-neck-"+label+"-"+pair[0]+".png"))!=OK:return false
    return true

func pixels()->PackedByteArray:
    RenderingServer.force_draw(true,0.0)
    var img:=root.get_texture().get_image()
    return img.get_data() if img!=null and img.get_size()==VIEW else PackedByteArray()
