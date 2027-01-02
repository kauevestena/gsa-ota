extends SceneTree
const Dog=preload("res://science/original_early_alley_dogs.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var trace:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://science/original_early_alley_dogs.json"))
	if trace.homes!=Dog.HOMES:push_error("Dog source anchors differ");quit(1);return
	var count:=0
	for sequence in trace.sequences:
		var model:=Dog.new()
		for row in sequence.steps:
			var events:=model.advance(row.dt,Dog.HOMES[0][1]+row.east_offset,Dog.HOMES[0][2],row.mode,row.protected,row.fled)
			var d:Dictionary=model.dogs[0];var exp:Array=row.expected
			if d.active!=exp[0] or absf(d.elapsed-exp[1])>1e-8 or absf(d.cooldown-exp[2])>1e-8 or absf(d.position[0]-Dog.HOMES[0][1]-exp[3])>1e-8 or events.warning!=exp[4] or events.bark!=exp[5] or events.contact!=exp[6]:
				push_error("Alley dog source trace differs "+str([row,d,events]));quit(1);return
			if model.dogs[1].active or model.dogs[2].active:push_error("Unrelated dog activated");quit(1);return
			count+=1
	if count!=18:push_error("Trace count");quit(1);return
	print("GSA_OTA_ORIGINAL_EARLY_ALLEY_DOGS_PASS ",count)
	quit.call_deferred()
