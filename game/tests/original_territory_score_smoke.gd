extends SceneTree
const Tracker = preload("res://science/original_territory_score.gd")

func _initialize() -> void:
	var trace: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://science/original_territory_score_trace.json"))
	if not trace is Dictionary or trace.scope != "original_score_and_idle_state_only" or trace.steps.size()!=17 or trace.zones.size()!=2:
		_fail("Pinned shared trace missing");return
	if trace.source.revision!="1f7aa32c804eb4b7e59c6071059f27b480e4560a" or trace.source.blob!="5541f92d766a5f6a7485dcb22b16a40527af2a10":
		_fail("Source provenance mismatch");return
	var tracker = Tracker.new()
	if not tracker.configure(trace.zones):
		_fail("Valid zone configuration rejected");return
	for row: Dictionary in trace.steps:
		var state: Variant = tracker.advance(row)
		if not state is Array or state.size()!=2:
			_fail("Trace step was rejected");return
		for j: int in 2:
			if state[j] != {"zone_id": trace.zones[j], "score":row.expected.scores[j], "idle_s":row.expected.idle_s[j]}:
				_fail("Trace state mismatch: "+str(row));return
	var separate = Tracker.new()
	var zone: String = trace.zones[0]
	if not separate.configure(trace.zones) or separate.advance(_sample(zone,5,1,true,false))[0].score!=5 or tracker.snapshot()[0].score!=0:
		_fail("Independent instance failure");return
	var detached: Array[Dictionary] = separate.snapshot()
	detached[0].score=999
	var before: Array[Dictionary]=separate.snapshot()
	if before[0].score!=5:
		_fail("Snapshot aliases private state");return
	var invalid := [_sample(zone,0,1,true,false),_sample(zone,-1,1,true,false),
		_sample(zone,INF,1,true,false),_sample(zone,NAN,1,true,false),
		_sample(zone,1,-0.1,true,false),_sample(zone,1,1.1,true,false),
		_sample(zone,1,INF,true,false),_sample(zone,1,NAN,true,false),
		_sample(" ",1,1,true,false),_sample(123,1,1,true,false),
		_sample(zone,1,1,1,false),_sample(zone,1,1,true,0)]
	for row: Dictionary in invalid:
		if separate.advance(row)!=null or separate.snapshot()!=before:
			_fail("Invalid sample changed state");return
	if separate.configure([zone,zone]) or separate.snapshot()!=before:
		_fail("Invalid configuration changed state");return
	var enrolled: Variant = separate.advance(_sample("prepared_additional_zone",1,1,true,false))
	if enrolled.size()!=3 or enrolled[0].score!=3 or enrolled[2].score!=1 or separate.advance(_sample(null,1,1,false,false))[2].score!=0:
		_fail("Independent zone registration/exit mismatch");return
	print("GSA_OTA_ORIGINAL_TERRITORY_SCORE_PASS 17 12")
	quit()

func _sample(zone: Variant, dt: Variant, gain: Variant, active: Variant, suppressed: Variant) -> Dictionary:
	return {"zone":zone,"dt_s":dt,"gain_multiplier":gain,"active_capture":active,"suppressed":suppressed}

func _fail(message: String) -> void:
	printerr("Original territory score: "+message)
	quit(1)
