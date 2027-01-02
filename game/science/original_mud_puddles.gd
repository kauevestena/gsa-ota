extends RefCounted
## Shared #308 survey splatter fixture; the host supplies physical motion.
const SOURCE := [[500048.0,7399996.0,100.0],[500128.0,7399995.5,100.0],
	[500202.0,7400137.0,100.0],[500230.0,7400306.0,100.0],[500340.0,7400356.5,100.0]]
const THRESHOLD := {"Handcart":1.25,"Bicycle":2.7,"Scooter":2.7,"Car":3.8,"Kombi":3.8,"Pickup":3.8,"Van":3.8}
var cooldown:=0.0

func advance(dt:float,east:float,north:float,mode:String,speed:float,raining:bool)->Dictionary:
	if not is_finite(dt) or dt<0 or not is_finite(east) or not is_finite(north) or not is_finite(speed):
		return {}
	if mode!="OnFoot" and not THRESHOLD.has(mode):return {}
	cooldown=maxf(0.0,cooldown-dt)
	if cooldown>0 or mode=="OnFoot":return {"splash":false}
	var threshold:float=THRESHOLD[mode]*(.8 if raining else 1.0)
	if absf(speed)<threshold:return {"splash":false}
	for p in SOURCE:
		var dx:float=east-p[0];var dy:float=north-p[1]
		if sqrt(dx*dx+dy*dy)<1.85:
			cooldown=8.0;return {"splash":true}
	return {"splash":false}
