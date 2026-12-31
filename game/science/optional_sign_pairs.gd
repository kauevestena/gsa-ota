extends RefCounted
## Optional PROC-PLACAS: compare only adjacent selected IDs, using 3D
## distances. Horizontal values are classroom diagnostics, not gate inputs.
const LIMIT_M := 0.15
static func _point(value: Variant) -> bool:
	if not value is Array or value.size()!=3:
		return false
	for v in value:
		if not (v is float or v is int) or not is_finite(float(v)):
			return false
	return true

static func _distance(a:Array,b:Array,horizontal:bool=false)->float:
	var e:=float(b[0])-float(a[0])
	var n:=float(b[1])-float(a[1])
	var u:=float(b[2])-float(a[2])
	return sqrt(e*e+n*n+(0.0 if horizontal else u*u))

static func evaluate(ids:Array,reference:Dictionary,measured:Dictionary)->Dictionary:
	var pairs:Array=[]
	var sq3:=0.0
	var sq2:=0.0
	var complete:=true
	for id in ids:
		if not _point(measured.get(id)):complete=false
	for i in range(ids.size()-1):
		var a:Variant=ids[i]
		var b:Variant=ids[i+1]
		if not _point(reference.get(a)) or not _point(reference.get(b)) or not _point(measured.get(a)) or not _point(measured.get(b)):
			continue
		var d3:=_distance(measured[a],measured[b])
		var d2:=_distance(measured[a],measured[b],true)
		var r3:=_distance(reference[a],reference[b])
		var r2:=_distance(reference[a],reference[b],true)
		if not is_finite(d3) or not is_finite(d2) or not is_finite(r3) or not is_finite(r2):continue
		var error3:float=(d3-r3)*(d3-r3)
		var error2:float=(d2-r2)*(d2-r2)
		if not is_finite(error3) or not is_finite(error2):continue
		pairs.append({"first":a,"second":b,"distance_3d_m":d3,"horizontal_m":d2})
		sq3+=error3;sq2+=error2
	var count:=pairs.size()
	var r:Variant=sqrt(sq3/count) if count>0 else null
	var h:Variant=sqrt(sq2/count) if count>0 else null
	var passed:bool=r!=null and r<=LIMIT_M+1e-12
	return {"pairs":pairs,"evaluated_pairs":count,"relative_rmse_m":r,"horizontal_diagnostic_rmse_m":h,
		"relative_status":"insufficient_data" if count==0 else ("passed" if passed else "failed"),
		"all_assigned_present":complete,"review_pass_if_other_gates_pass":complete and passed}
