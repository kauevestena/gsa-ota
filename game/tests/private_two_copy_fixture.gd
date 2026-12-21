extends RefCounted
const Sensor := preload("res://campaign/hist_01_raw_image.gd")


static func fixtures(seed: int) -> Array:
	var result := []
	var image := Image.create(Sensor.IMAGE_SIZE.x, Sensor.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	for i in 24:
		var c := float(i + seed * 24) / 80.0
		image.fill(Color(0.45, c, 0.67))
		for row in range(0, Sensor.IMAGE_SIZE.y, 21):
			image.fill_rect(Rect2i(0, row, Sensor.IMAGE_SIZE.x, 3), Color(0.63, 0.26, c))
		var pose := Sensor.optical_pose(Vector3(20.125 + i * 0.12, 0.0, 0.0))
		result.append(Sensor.from_render(image, pose, "facade_%02d" % (i % 20 + 1),
			200 + seed * 100 + i, "hist01-capture-%04d" % (i + 1), 100 + seed * 100).snapshot())
	return result
