extends SceneTree
const Dog=preload("res://science/original_early_alley_dogs.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var trace:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://science/original_early_dog_pacification.json"))
	var count:=0
	for row in trace.cases:
		var model:=Dog.new()
		var d:Dictionary=model.dogs[int(row.dog_index)]
		var initial:Array=row.before
		d.active=initial[0];d.position=[d.home[0]+initial[1],d.home[1]]
		d.elapsed=initial[2];d.cooldown=initial[3];d.bark_cooldown=initial[4];d.contact=initial[5]
		model.stumble=row.stumble_s;model.jolt=row.jolt_s
		var handled:=model.pacify()
		var expected:Array=row.after
		if handled!=row.handled or [d.active,d.position[0]-d.home[0],d.elapsed,d.cooldown,d.bark_cooldown,d.contact]!=expected or model.stumble!=row.stumble_s or model.jolt!=row.jolt_s:
			push_error("Pacification differs "+str(row.id));quit(1);return
		count+=1
	if count!=4:push_error("Missing pacification rows");quit(1);return
	print("GSA_OTA_EARLY_DOG_PACIFICATION_PASS ",count)
	quit.call_deferred()
