extends RefCounted
## Original shared early fictional spotter behavior (#307), not F16
## territory escalation. The host supplies actual physical time and ENU.
const SOURCE = [
	["spotter_commerce_west",500058.0,7400002.6,100.0,"TERRA PLANA"],
	["spotter_commerce_mid",500152.0,7400002.6,100.0,"MAPA 1974"],
	["spotter_drainage",500315.0,7400138.8,100.0,"MAPAFÁCIL"],
	["spotter_signs",500330.0,7400360.8,100.0,"SEM GPS!"]
]
var attention:=0.0
var cooldown:=0.0
var warning:=false
var active:Variant=null

func advance(dt:float,east:float,north:float,collecting:bool,protected_now:bool)->Dictionary:
	if not is_finite(dt) or dt<0.0 or not is_finite(east) or not is_finite(north):
		return {}
	cooldown=maxf(0.0,cooldown-dt)
	var nearest:Variant=null
	var distance:=15.0
	if collecting and not protected_now:
		for row in SOURCE:
			var dx:float=east-row[1];var dy:float=north-row[2]
			var d:=sqrt(dx*dx+dy*dy)
			if d<distance:nearest=row[0];distance=d
	var warned:=false;var flyer:=false
	if nearest!=null and cooldown<=0.0:
		active=nearest
		attention+=dt
		if attention>=1.0 and not warning:warning=true;warned=true
		if attention>=4.2 and distance<=14.0:
			attention=0.0;cooldown=35.0;warning=false;flyer=true
	else:
		attention=maxf(0.0,attention-1.5*dt)
		if attention<=.1:warning=false;active=null
	return {"attention":attention,"cooldown":cooldown,"warning":warning,"active":active,
		"warning_event":warned,"flyer_event":flyer}
