extends RefCounted
## Canonical horizontal city layout, source-pinned to original GSA.
## Road strips are physical road envelopes, not a lane/traffic graph.
## Only the first Old Center preview is currently instantiated.
const SOURCE_REVISION := "babe171a62490d7e338d924fbfa574ca68148340"
const SOURCE_REGION := "src/Gsa.Core/World/RegionalCityExpansion.cs"
const SOURCE_WEST := "src/Gsa.Core/World/WesternNeighborhoods.cs"
const SOURCE_ROADS := "src/Gsa.Engine/Visuals/GsaCityLandmarksBuilder.cs"
const FRAME := preload("res://science/map_frame.gd")
const ORIGIN := [500000.0,7400000.0,99.64]
const CITY := [498000.0,7400000.0,502000.0,7402000.0]
const MVP := [500000.0,7400000.0,500500.0,7400500.0]
const SECTOR_M := 100.0
const REGIONS := [
	["old_center","region.old_center.name",500000,7400000,501000,7401000],
	["port","region.port.name",500000,7401000,501000,7402000],
	["waterfront","region.waterfront.name",501000,7400000,502000,7401000],
	["serra","region.serra.name",501000,7401000,502000,7402000],
]
# These are western district keys, not new campaign region IDs.
const WEST_DISTRICTS := [
	["district.west.market",498000,7400000,500000,7401000],
	["district.west.freight",498000,7401000,500000,7402000],
]
const OLD_CENTER_ROUTE := [
	[500120.0,7400116.0],[500240.0,7400116.0],[500360.0,7400116.0],
	[500480.0,7400116.0],[500480.0,7400236.0],[500480.0,7400356.0],
	[500360.0,7400356.0],[500240.0,7400356.0],[500120.0,7400356.0],[500120.0,7400236.0],
]
const MARKET := [499272.0,7400329.0,100.0]
const FREIGHT_DEPOT := [498452.0,7401525.0,100.0]
const PARK := [500350.0,7400410.0,100.0]
const CITY_HALL := [500462.0,7400505.0,100.0]


static func to_local(e: float,n: float,u: float=99.64) -> Vector3:
	return FRAME.to_local(PackedFloat64Array([e,n,u]),PackedFloat64Array(ORIGIN))


static func to_enu(p: Vector3) -> PackedFloat64Array:
	return FRAME.to_enu(p,PackedFloat64Array(ORIGIN))


static func road_strips() -> Array[Dictionary]:
	var roads:Array[Dictionary]=[]
	# Original main city visual avenue grid, exact dimensions.
	for n in range(120,1801,120):
		var width:=1860.0 if n<=1000 else 960.0
		var center:=500930.0 if n<=1000 else 500480.0
		roads.append(_strip("east_n_"+str(n),center,7400000.0+n-4.0,width,13.5,"east"))
	for e in range(0,1801,120):
		var length:=1760.0 if e<1000 else 980.0
		var center:=7400900.0 if e<1000 else 7400490.0
		roads.append(_strip("east_e_"+str(e),500000.0+e,center,13.5,length,"north"))
	# WesternNeighborhoods.CreateStreets, including the through-route
	# south of the nominal city footprint. Preserve it for the next phase.
	var left:=498040.0
	var right:=499960.0
	roads.append(_strip("west_south_access",(left+500000.0)*.5,7399989.0,500000.0-left,13.5,"east"))
	for n in range(116,1797,240):
		roads.append(_strip("west_n_"+str(n),(left+500000.0)*.5,7400000.0+n,500000.0-left,13.5,"east"))
	roads.append(_strip("west_n_1956",(left+right)*.5,7401956.0,right-left,13.5,"east"))
	for e in range(40,1961,240):
		roads.append(_strip("west_e_"+str(e),498000.0+e,7400972.5,13.5,1967.0,"north"))
	return roads


static func _strip(id:String,e:float,n:float,w:float,d:float,axis:String)->Dictionary:
	return {"id":id,"bounds":[e-w*.5,n-d*.5,e+w*.5,n+d*.5],"axis":axis}


static func clipped_roads(bounds:Array)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	for road in road_strips():
		var r:Array=road.bounds
		var box:Array=[maxf(r[0],bounds[0]),maxf(r[1],bounds[1]),minf(r[2],bounds[2]),minf(r[3],bounds[3])]
		if box[0]<box[2] and box[1]<box[3]:
			result.append({"id":road.id,"bounds":box,"axis":road.axis})
	return result


static func overlaps(a:Array,b:Array,margin:float=0.0)->bool:
	return a[0]<b[2]+margin and a[2]>b[0]-margin and a[1]<b[3]+margin and a[3]>b[1]-margin


static func sector_at(e:float,n:float)->Vector2i:
	return Vector2i(floori((e-500000.0)/SECTOR_M),floori((n-7400000.0)/SECTOR_M))


static func in_bounds(e:float,n:float,bounds:Array)->bool:
	return e>=bounds[0] and e<=bounds[2] and n>=bounds[1] and n<=bounds[3]
