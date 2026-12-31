extends SceneTree
const DT=1./60.
func _initialize()->void:run.call_deferred()
func old(c:Node3D,lean:float,speed:float,curve:float,delta:float)->void:
 var e:=move_toward(c._chassis_lean,lean,delta*.23)
 if not is_equal_approx(e,c._chassis_lean):
  c._chassis_lean=e;c._shell.set_instance_shader_parameter(&"chassis_lean_basis",Vector2.from_angle(e))
 c._suspension_speed=move_toward(c._suspension_speed,speed,delta*13.5)
 var target:=clampf((speed-c._suspension_speed)*.012,-.028,.024)
 e=move_toward(c._chassis_pitch,target,delta*.32)
 if not is_equal_approx(e,c._chassis_pitch):
  c._chassis_pitch=e;c._shell.set_instance_shader_parameter(&"chassis_pitch_basis",Vector2.from_angle(e))
 var l:=atan2(2.4*curve,1.-.846*curve)
 var r:=atan2(2.4*curve,1.+.846*curve)
 var bound:=Vector2(l,r).clamp(-Vector2.ONE*.17,Vector2.ONE*.17)
 var next:Vector2=c._front_steer.move_toward(bound,delta*2.1)
 if not next.is_equal_approx(c._front_steer):
  c._front_steer=next
  var lb:=Vector2.from_angle(next.x);var rb:=Vector2.from_angle(next.y)
  c._shell.set_instance_shader_parameter(&"front_steer_basis",Vector4(lb.x,lb.y,rb.x,rb.y))
func fresh(c:Node3D,lean:float,speed:float,curve:float,delta:float)->void:
 c._set_chassis_lean(lean,delta);c._set_chassis_pitch(speed,delta);c._set_front_steer(curve,delta)
func state(c:Node3D)->Array:
 return [c._chassis_lean,c._suspension_speed,c._chassis_pitch,c._front_steer,
 c._shell.get_instance_shader_parameter(&"chassis_lean_basis"),
 c._shell.get_instance_shader_parameter(&"chassis_pitch_basis"),
 c._shell.get_instance_shader_parameter(&"front_steer_basis")]
func run()->void:
 change_scene_to_file("res://street/street.tscn");await scene_changed
 var a:Node3D=current_scene.get_node("TrafficEast")
 var b:Node3D=current_scene.get_node("TrafficWest")
 for c in [a,b]:
  c.set_physics_process(false);c._chassis_lean=0.;c._suspension_speed=5.;c._chassis_pitch=0.;c._front_steer=Vector2.ZERO
  c._shell.set_instance_shader_parameter(&"chassis_lean_basis",Vector2.RIGHT)
  c._shell.set_instance_shader_parameter(&"chassis_pitch_basis",Vector2.RIGHT)
  c._shell.set_instance_shader_parameter(&"front_steer_basis",Vector4(1,0,1,0))
 var n:=0
 for repeat in 9:
  for row in [[0.,5.,0.],[.021,0.,.22],[-.018,5.,-.19],[0.,5.,0.],[0.,0.,0.],[0.,5.,0.]]:
   for i in 80:
    old(a,row[0],row[1],row[2],DT)
    fresh(b,row[0],row[1],row[2],DT)
    if state(a)!=state(b):push_error("Traffic state mismatch "+str([repeat,row,i,state(a),state(b)]));quit(1);return
    n+=1
 if "--bench" in OS.get_cmdline_user_args():
  for c in [a,b]:
   for i in 80:fresh(c,0.,5.,0.,DT)
  for rep in 6:
   for arm in [0,1,1,0]:
    var start:=Time.get_ticks_usec()
    for i in 30000:
     if arm==0:
      old(a,0.,5.,0.,DT)
     else:
      fresh(b,0.,5.,0.,DT)
    print("TRAFFIC_NEUTRAL_BENCH ",arm," ",Time.get_ticks_usec()-start)
 print("GSA_OTA_TRAFFIC_NEUTRAL_EXACT_PASS ",n)
 var street_id:=current_scene.get_instance_id()
 change_scene_to_file("res://Title.tscn")
 await scene_changed
 for i in 4:await process_frame
 if is_instance_id_valid(street_id):
  push_error("Street did not retire");quit(1);return
 print("GSA_OTA_TRAFFIC_NEUTRAL_NORMAL_EXIT_PASS")
 quit.call_deferred()
