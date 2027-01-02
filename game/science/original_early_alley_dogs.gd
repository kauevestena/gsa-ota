extends RefCounted
## Source-pinned early alley dog model (#309), separate from later
## bicycle coordinator. The host can resolve actual proposed movement.
const HOMES := [["street_dog_commerce",500096.0,7400002.0,100.0],
	["street_dog_drainage",500172.0,7400138.0,100.0],["street_dog_sidewalk",500120.0,7400306.5,100.0]]
const EARLY_MODES := ["OnFoot","Handcart","Bicycle","Scooter"]
var dogs:Array[Dictionary]=[]
var stumble:=0.0
var jolt:=0.0

func _init()->void:
	for p in HOMES:
		dogs.append({"id":p[0],"home":[p[1],p[2]],"position":[p[1],p[2]],"active":false,
			"elapsed":0.0,"cooldown":0.0,"bark_cooldown":0.0,"contact":false})

func _distance(a:Array,b:Array)->float:
	var dx:float=a[0]-b[0];var dy:float=a[1]-b[1]
	return sqrt(dx*dx+dy*dy)

func advance(dt:float,east:float,north:float,mode:String,protected_now:bool,fled:bool,resolver:Callable=Callable())->Dictionary:
	if dt<0 or not is_finite(dt) or not is_finite(east) or not is_finite(north):return {}
	stumble=maxf(0.0,stumble-dt);jolt=maxf(0.0,jolt-dt)
	var events:Dictionary={"warning":false,"bark":false,"contact":false}
	var pos:Array=[east,north]
	for dog in dogs:
		dog.cooldown=maxf(0.0,dog.cooldown-dt)
		dog.bark_cooldown=maxf(0.0,dog.bark_cooldown-dt)
		if protected_now or mode not in EARLY_MODES or fled:
			if dog.active:dog.active=false;dog.position=dog.home.duplicate()
			continue
		if not dog.active and dog.cooldown<=0 and _distance(pos,dog.home)<=15 and not dogs.any(func(other):return other.active):
			dog.active=true;dog.elapsed=0.0;dog.contact=false;dog.position=dog.home.duplicate()
			dog.bark_cooldown=1.6;events.warning=true;events.bark=true
		if not dog.active:continue
		dog.elapsed+=dt
		var distance:=_distance(pos,dog.position)
		if distance>24 or dog.elapsed>=10:
			dog.active=false;dog.cooldown=35.0;dog.position=dog.home.duplicate();continue
		if dog.bark_cooldown<=0:
			dog.bark_cooldown=2.1;events.bark=true
		if dog.elapsed>=2.5:
			if distance>.8:
				var proposed:Array=[dog.position[0]+(pos[0]-dog.position[0])/distance*2.6*dt,
					dog.position[1]+(pos[1]-dog.position[1])/distance*2.6*dt]
				dog.position=resolver.call(dog.position,proposed) if resolver.is_valid() else proposed
			if not dog.contact and distance<1.65:
				dog.contact=true;stumble=1.2;jolt=maxf(jolt,.9);events.contact=true
	return events


# Original E direct interaction only while an early street dog is active.
# Preserve already-applied stumble/jolt and every other encounter field.
func pacify()->bool:
	for dog in dogs:
		if not dog.active:continue
		dog.active=false
		dog.cooldown=35.0
		dog.position=dog.home.duplicate()
		return true
	return false
