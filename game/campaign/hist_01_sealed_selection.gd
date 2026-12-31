extends RefCounted
## Defensive in-memory snapshot only; no acquisition or publication authority.

var _header: Dictionary
var _observations: Array[Dictionary]

func snapshot() -> Dictionary:
	var result := _header.duplicate(true)
	var observations: Array[Dictionary] = []
	for original in _observations:
		var entry := original.duplicate()
		entry["raw"] = {
			"metadata": original.raw.metadata.duplicate(true),
			"png": original.raw.png.duplicate(),
		}
		observations.append(entry)
	result["observations"] = observations
	return result
