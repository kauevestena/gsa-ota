extends RefCounted
## Independent check coordinates enter QC only.

const Contract := preload("res://science/facade_contract.gd")


static func evaluate(product: Dictionary, check_enu: Dictionary) -> Dictionary:
	var squares := 0.0
	for feature in Contract.FEATURES:
		if not product.points.has(feature):
			return {"qc": "missing_features", "rmse_m": null}
		if not check_enu.has(feature):
			return {"qc": "missing_reference", "rmse_m": null}
		for axis in range(3):
			var residual: float = product.points[feature][axis] - check_enu[feature][axis]
			squares += residual * residual
	var rmse := sqrt(squares / Contract.FEATURES.size())
	var qc := "approved"
	if not is_finite(rmse) or rmse > 0.10:
		qc = "rmse_limit"
	elif product.area_m2 < 12 * 0.90:
		qc = "coverage_limit"
	elif product.total <= 0 or float(product.qualified) / product.total < 0.80:
		qc = "quality_limit"
	return {"qc": qc, "rmse_m": rmse}
