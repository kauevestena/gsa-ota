extends RefCounted
## Original live event handler; physical proximity before cooldown.
## The caller owns lens obstruction and event scheduling.
var dwell_s:=0.0
var cooldown_s:=0.0

static func flock_position(e:float,n:float)->Array:
	if n<7400090.0:return [clampf(e,500060.0,500190.0),7399996.0,102.6]
	return [500350.0,7400380.0,103.5]

func advance(dt:float,e:float,n:float,event:String,shown:bool,calm:bool,smoke:bool=false)->Dictionary:
	if not is_finite(dt) or dt<0.0 or not is_finite(e) or not is_finite(n):return {}
	var flock:Variant=null
	var splash:=false
	if smoke:return {"flock":flock,"splash":splash}
	if calm or event.is_empty():dwell_s=0.0
	elif event=="pigeon" and shown:
		flock=flock_position(e,n)
		var dx:float=e-flock[0];var dy:float=n-flock[1]
		if dx*dx+dy*dy<=5.5*5.5 and cooldown_s<=0.0:
			dwell_s+=dt
			if dwell_s>=1.6:
				dwell_s=0.0;cooldown_s=25.0;splash=true
		else:dwell_s=maxf(0.0,dwell_s-dt)
	cooldown_s=maxf(0.0,cooldown_s-dt)
	return {"flock":flock,"splash":splash}
