extends RefCounted
## Sector selection follows source ENU grid and original 380 m load radius.
## A 50 m unload margin is an engine scheduling guard, not a survey rule.
const Layout := preload("res://city/sao_datum_layout.gd")
const LOAD_M := 380.0
const UNLOAD_M := 430.0

static func sector_distance_squared(e:float,n:float,cell:Vector2i)->float:
	var x0:=Layout.ORIGIN[0]+cell.x*Layout.SECTOR_M
	var y0:=Layout.ORIGIN[1]+cell.y*Layout.SECTOR_M
	var dx:=e-clampf(e,x0,x0+Layout.SECTOR_M)
	var dy:=n-clampf(n,y0,y0+Layout.SECTOR_M)
	return dx*dx+dy*dy

static func wanted(e:float,n:float,bounds:Array,radius:float=LOAD_M)->Array[Vector2i]:
	var min_cell:=Layout.sector_at(bounds[0],bounds[1])
	var max_cell:=Vector2i(ceili((bounds[2]-Layout.ORIGIN[0])/Layout.SECTOR_M)-1,
		ceili((bounds[3]-Layout.ORIGIN[1])/Layout.SECTOR_M)-1)
	var result:Array[Vector2i]=[]
	var x0:=maxi(min_cell.x,ceili((e-radius-Layout.ORIGIN[0])/Layout.SECTOR_M)-1)
	var y0:=maxi(min_cell.y,ceili((n-radius-Layout.ORIGIN[1])/Layout.SECTOR_M)-1)
	var x1:=mini(max_cell.x,floori((e+radius-Layout.ORIGIN[0])/Layout.SECTOR_M))
	var y1:=mini(max_cell.y,floori((n+radius-Layout.ORIGIN[1])/Layout.SECTOR_M))
	for y in range(y0,y1+1):
		for x in range(x0,x1+1):
			var cell:=Vector2i(x,y)
			if sector_distance_squared(e,n,cell)<=radius*radius:
				result.append(cell)
	return result


# Called on the original refresh cadence; preserve the exact wanted
# ordering so ties in the closest sector retain their original winner.
static func missing(wanted_cells:Array[Vector2i],specs:Dictionary,active:Dictionary)->Array[Vector2i]:
	var result:Array[Vector2i]=[]
	for cell in wanted_cells:
		if specs.has(cell) and not active.has(cell):result.append(cell)
	return result

static func take_nearest(pending:Array[Vector2i],e:float,n:float)->Variant:
	var best:=INF
	var index:=-1
	for i in pending.size():
		var d:=sector_distance_squared(e,n,pending[i])
		if d<best:
			best=d;index=i
	if index<0:return null
	var cell:=pending[index]
	pending.remove_at(index)
	return cell
