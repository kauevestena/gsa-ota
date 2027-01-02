extends Node3D
## Opt-in ordinary Scout rehearsal only. The camera has a physical lens,
## but neither turning this on nor acting here accepts a campaign contract.
const Pigeon := preload("res://science/original_pigeon_proximity.gd")
const PigeonArt := preload("res://campaign/hist_01_scout_pigeons.gd")
const Dog := preload("res://science/original_early_alley_dogs.gd")
const DogArt := preload("res://campaign/hist_01_scout_dog.gd")
const Mud := preload("res://science/original_mud_puddles.gd")
const Spotter := preload("res://science/original_early_spotter.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const Human := preload("res://street/street_human.gd")

var enabled := false
var obstruction := 0.0
var cleaning_s := 0.0
var _model := Spotter.new()
var _actors: Array[Node3D] = []
var _labels: Array[Label3D] = []
var _last_notice := ""
var _warning := false
var warning_count := 0
var flyer_count := 0
var cleaned_count := 0
var mud_enabled:=false
var mud_count:=0
var last_splatter_kind:="flyer"
var _mud:=Mud.new()
var _puddles:Array[Node3D]=[]
var dog_enabled:=false
var dog_contact_count:=0
var dog_warning_count:=0
var _dog:=Dog.new()
var _dog_actor:Node3D
var _dog_label:Label3D
var _dog_query:=PhysicsShapeQueryParameters3D.new()
var pigeon_remaining:=0.0
var pigeon_count:=0
var _pigeon:=Pigeon.new()
var _flock:Node3D


func setup() -> void:
	name = "ScoutSpotters"
	for i in 2:
		var source: Array = Spotter.SOURCE[i]
		var actor := Node3D.new()
		actor.name = source[0]
		actor.position = Route.local_position(source)
		add_child(actor)
		actor.add_to_group("hist01_dynamic_photo_blocker")
		var human := Human.new()
		human.name = "StreetHuman"
		human.variant = 0 if i == 0 else 2
		human.jacket = Color("#3e435c") if i == 0 else Color("#77644d")
		human.trousers = Color("#444957") if i == 0 else Color("#534d42")
		human.skin = Color("#a47b65") if i == 0 else Color("#c19b76")
		# The source landmark Up remains 100 m; the character stands on
		# the authored 0.12 m Scout sidewalk rather than clipping through it.
		human.position.y = 0.12
		actor.add_child(human)
		human.rotation.y = PI
		human.walk(0.0, 0.0)
		var placard := Label3D.new()
		placard.name = "FictionalFaction"
		placard.text = source[4]
		placard.position = Vector3(0, 2.05, 0)
		placard.layers = 2  # World HUD only, not a photograph's opaque surface.
		placard.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		placard.font_size = 36
		placard.pixel_size = 0.006
		placard.outline_size = 10
		placard.modulate = Color("#ffe0a1")
		actor.add_child(placard)
		_actors.append(actor)
		_labels.append(placard)
	hide()


func toggle() -> void:
	enabled = not enabled
	visible = enabled or mud_enabled or dog_enabled or pigeon_remaining>0.0
	for actor in _actors:actor.visible=enabled
	if not enabled:
		_warning = false
		_last_notice = "Rehearsal paused; lens unchanged."
	else:
		_last_notice = "Avoid the fictional spotters near the Commerce facades."


func toggle_mud()->void:
	if _puddles.is_empty():
		for i in 2:
			var source:Array=Mud.SOURCE[i]
			var puddle:=MeshInstance3D.new()
			puddle.name="MudPuddle_%d"%i
			puddle.position=Vector3(source[0]-Route.ORIGIN_ENU[0],.022,Route.ORIGIN_ENU[1]-source[1])
			var mesh:=CylinderMesh.new();mesh.top_radius=1.5;mesh.bottom_radius=1.5;mesh.height=.022
			puddle.mesh=mesh
			var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#60462d");mat.roughness=.55
			puddle.material_override=mat;puddle.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(puddle);_puddles.append(puddle)
	mud_enabled=not mud_enabled
	visible=enabled or mud_enabled or dog_enabled or pigeon_remaining>0.0
	for actor in _actors:actor.visible=enabled
	for puddle in _puddles:puddle.visible=mud_enabled
	_last_notice="Dry puddles: hold Shift to slow below 1.25 m/s." if mud_enabled else "Mud rehearsal paused; lens unchanged."


func toggle_dog()->void:
	if _dog_actor==null:
		_dog_actor=Node3D.new();_dog_actor.name="CommerceAlleyDog"
		add_child(_dog_actor)
		_dog_actor.add_to_group("hist01_dynamic_photo_blocker")
		_dog_actor.add_child(DogArt.new())
		_dog_actor.position=Route.local_position(Dog.HOMES[0])+Vector3.UP*.12
		_dog_label=Label3D.new();_dog_label.text="Street dog"
		_dog_label.position=Vector3(0,.92,0);_dog_label.layers=2
		_dog_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		_dog_label.font_size=32;_dog_label.pixel_size=.006;_dog_actor.add_child(_dog_label)
		var radius:=SphereShape3D.new();radius.radius=.35;_dog_query.shape=radius
	dog_enabled=not dog_enabled
	visible=enabled or mud_enabled or dog_enabled or pigeon_remaining>0.0
	for actor in _actors:actor.visible=enabled
	_dog_actor.visible=dog_enabled
	_last_notice="Avoid the alley dog or move away during its warning." if dog_enabled else "Dog rehearsal paused."

func toggle_pigeons(cart:Vector3)->void:
	if _flock==null:
		_flock=PigeonArt.new();_flock.name="PigeonFlock";add_child(_flock)
	if pigeon_remaining>0.0:
		pigeon_remaining=0.0;_pigeon.dwell_s=0.0;_flock.hide()
		_last_notice="Pigeon rehearsal stopped; lens unchanged."
	else:
		pigeon_remaining=35.0;_pigeon.dwell_s=0.0
		var p:=Pigeon.flock_position(Route.ORIGIN_ENU[0]+cart.x,Route.ORIGIN_ENU[1]-cart.z)
		_flock.position=Vector3(p[0]-Route.ORIGIN_ENU[0],p[2]-Route.ORIGIN_ENU[2],Route.ORIGIN_ENU[1]-p[1])
		_flock.show();_last_notice="Pigeon flock overhead. Move away before lens splatter."
	visible=enabled or mud_enabled or dog_enabled or pigeon_remaining>0.0


func _step_pigeons(delta:float,cart:Vector3)->bool:
	if _flock==null:return false
	pigeon_remaining=maxf(0.0,pigeon_remaining-delta)
	var active:=pigeon_remaining>0.0
	var event:=_pigeon.advance(delta,Route.ORIGIN_ENU[0]+cart.x,Route.ORIGIN_ENU[1]-cart.z,
		"pigeon" if active else "",active,not active)
	if _flock!=null:
		_flock.visible=active
		if active:
			var p:Array=event.flock
			_flock.position=Vector3(p[0]-Route.ORIGIN_ENU[0],p[2]-Route.ORIGIN_ENU[2],Route.ORIGIN_ENU[1]-p[1])
			_flock.advance(delta)
	if event.splash:
		pigeon_count+=1;last_splatter_kind="pigeon";obstruction=minf(1.0,obstruction+.16)
		cleaning_s=0.0;_last_notice="Pigeons splattered the lens! Review photos and clean."
	visible=enabled or mud_enabled or dog_enabled or active
	return event.splash


func dog_stumble_s()->float:return _dog.stumble

func pacify_dog()->bool:
	if not dog_enabled or _dog_actor==null or not _dog.pacify():return false
	var state:Dictionary=_dog.dogs[0]
	_dog_actor.position=Vector3(state.position[0]-Route.ORIGIN_ENU[0],.12,Route.ORIGIN_ENU[1]-state.position[1])
	_dog_label.text="Street dog"
	_last_notice="Dog calmed. Previous captures and existing stumble are unchanged."
	return true


# The portable Scout uses a conservative sphere check with a planar
# fallback, not a claim of source obstacle-pushout equivalence.
func _resolve_dog_move(previous:Array,proposal:Array)->Array:
	var space:=get_world_3d().direct_space_state
	for p in [proposal,[proposal[0],previous[1]],[previous[0],proposal[1]]]:
		_dog_query.transform=Transform3D(Basis.IDENTITY,Vector3(p[0]-Route.ORIGIN_ENU[0],.50,Route.ORIGIN_ENU[1]-p[1]))
		if space.intersect_shape(_dog_query,1).is_empty():return p
	return previous

func _step_alley_dog(delta:float,cart:Vector3)->void:
	var events:=_dog.advance(delta,Route.ORIGIN_ENU[0]+cart.x,Route.ORIGIN_ENU[1]-cart.z,
		"Handcart",not dog_enabled,false,_resolve_dog_move)
	var state:Dictionary=_dog.dogs[0]
	var next:=Vector3(state.position[0]-Route.ORIGIN_ENU[0],.12,Route.ORIGIN_ENU[1]-state.position[1])
	var offset:=next-_dog_actor.position
	if offset.length_squared()>.000001:_dog_actor.rotation.y=atan2(-offset.x,-offset.z)
	_dog_actor.position=next
	_dog_label.text="! Street dog" if state.active else "Street dog"
	if events.get("warning",false):
		dog_warning_count+=1;_last_notice="Street dog warning! Move away or press E to calm it."
	if events.get("contact",false):
		dog_contact_count+=1;_last_notice="Dog startled the surveyor! Cart slowed briefly. E: calm dog."


# The source's warning and flyer are a shared physical-time accumulator.
# A modal Scout view freezes movement and cleaning; it is not collected
# as safe-to-clean physical time. Disabled (Calm) rehearsal only decays.
func step(delta: float, cart: Vector3, speed_mps: float, cleaning_held: bool) -> bool:
	var was := status_text()
	var pigeon_splash:=_step_pigeons(delta,cart)
	var events := _model.advance(delta, Route.ORIGIN_ENU[0] + cart.x,
		Route.ORIGIN_ENU[1] - cart.z, enabled, not enabled)
	_warning = enabled and events.get("warning", false)
	for i in _actors.size():
		var source: Array = Spotter.SOURCE[i]
		var warned: bool = _warning and events.get("active") == source[0]
		_labels[i].text = ("!  " if warned else "") + source[4]
		_labels[i].modulate = Color("#ff936d") if warned else Color("#ffe0a1")
		if warned:
			var human: Node3D = _actors[i].get_node("StreetHuman")
			var toward := cart - _actors[i].position
			if Vector2(toward.x,toward.z).length_squared() > 0.01:
				human.rotation.y = atan2(-toward.x, -toward.z)
	if events.get("warning_event", false):
		warning_count += 1
		_last_notice = "Spotter warning! Move away before the lens is obstructed."
	var splatter: bool = events.get("flyer_event", false)
	if splatter:
		flyer_count += 1
		last_splatter_kind="flyer"
		obstruction = minf(1.0, obstruction + 0.35)
		cleaning_s = 0.0
		_last_notice = "Flyer on the lens! Retake after cleaning."
	splatter=splatter or pigeon_splash
	var mud_event:=_mud.advance(delta,Route.ORIGIN_ENU[0]+cart.x,Route.ORIGIN_ENU[1]-cart.z,
		"Handcart" if mud_enabled else "OnFoot",speed_mps,false)
	if mud_event.get("splash",false):
		mud_count+=1;last_splatter_kind="mud";obstruction=minf(1.0,obstruction+.28)
		cleaning_s=0.0;splatter=true
		_last_notice="Mud splashed the lens! Retake after cleaning."
	# Original early flyer warning is NOT the later F16 bomb-warning block.
	# Never count the same pre-splatter interval toward cleaning.
	if not cleaning_held or speed_mps >= 0.1 or obstruction <= 0.0:
		cleaning_s = 0.0
	elif not splatter:
		cleaning_s += delta
		if cleaning_s + 1e-9 >= 3.0:
			obstruction = 0.0
			cleaning_s = 0.0
			cleaned_count += 1
			_last_notice = "Lens cleaned. Recorded photos are unchanged."
	if _dog_actor!=null:_step_alley_dog(delta,cart)
	return status_text() != was or _warning


func interrupt_cleaning() -> void:
	cleaning_s = 0.0


func status_text() -> String:
	var mode := "Ordinary Scout rehearsal · H: pause" if enabled else "Scout rehearsal paused · H: resume"
	if not _puddles.is_empty():mode+=" · N: mud %s"%("on" if mud_enabled else "off")
	if _dog_actor!=null:mode+=" · G: dog %s"%("on" if dog_enabled else "off")
	if _flock!=null:mode+=" · J: pigeons %s"%("on" if pigeon_remaining>0.0 else "off")
	var cleaning := " · cleaning %.1f / 3 s" % cleaning_s if cleaning_s > 0.0 else ""
	return "%s · lens %.0f%% · L: hold stopped, 3 s%s\n%s" % [
		mode, 100.0 * obstruction, cleaning, _last_notice]
