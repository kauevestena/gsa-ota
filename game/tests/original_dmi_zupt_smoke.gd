extends SceneTree
const Ref = preload("res://science/original_dmi_zupt.gd")
const Dmi = preload("res://science/original_wheel_dmi.json")
const Zupt = preload("res://science/original_zupt_sequence.json")
func _initialize() -> void:
	var d:Dictionary=Dmi.data
	var z:Dictionary=Zupt.data
	if d.scope!="original_reference_not_mission_gate" or z.scope!="original_reference_not_mission_gate":
		push_error("Reference scope changed");quit(1);return
	var cases:=0
	var steps:=0
	for c:Dictionary in d.cases:
		var actual:=Ref.wheel(c,d.constants)
		for key in c.expected:
			var want:Variant=c.expected[key]
			if want is float or want is int:
				if absf(actual[key]-want)>1e-10:push_error("Wheel mismatch "+c.id);quit(1);return
			elif actual[key]!=want:push_error("Wheel mismatch "+c.id);quit(1);return
		cases+=1
	for c:Dictionary in z.scenarios:
		var actual:=Ref.zupt(c,z.constants)
		if actual.size()!=c.steps.size():quit(1);return
		for i in actual.size():
			if actual[i].triggered!=c.steps[i].expected.triggered or absf(actual[i].duration_s-c.steps[i].expected.duration_s)>1e-9:
				push_error("ZUPT mismatch "+c.id);quit(1);return
			steps+=1
	print("GSA_OTA_ORIGINAL_DMI_ZUPT_PASS ",cases," ",z.scenarios.size()," ",steps)
	quit()
