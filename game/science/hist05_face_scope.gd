extends RefCounted
## Original selected-face fraction only; not privacy, full QC or delivery.
static func evaluate(selected: Array, faces: Dictionary, required_stop_ids: Array) -> Dictionary:
    var seen := {}
    var required := {}
    for id in required_stop_ids:
        if not id is String or id.is_empty(): return {}
        required[id]=true
    var full: Array[String]=[]
    var scoped: Array[String]=[]
    var valid:=0
    for id in selected:
        if not id is String or id.is_empty():return {}
        if seen.has(id):continue
        var face: Variant=faces.get(id)
        if not face is Dictionary or not face.get("sensor_id") is String \
                or not face.get("valid") is bool or not face.get("observed_ids") is Array:
            return {}
        var second: Variant=face.get("second_of_day")
        if not (second is int or second is float) or not is_finite(float(second)) or second<0 or second>=86400:
            return {}
        seen[id]=true
        full.append(id)
        if not face.sensor_id.begins_with("camera-360-") or second<36000 or second>=57600:
            continue
        for stop in face.observed_ids:
            if required.has(stop):
                scoped.append(id)
                valid+=int(face.valid)
                break
    full.sort();scoped.sort()
    var fraction:=float(valid)/scoped.size() if not scoped.is_empty() else 0.0
    return {"full_selected_sweep_ids":full,"fraction_face_ids":scoped,"valid_face_count":valid,
        "valid_image_fraction":fraction,"valid_image_fraction_passed":not scoped.is_empty() and fraction+1e-12>=.9}
