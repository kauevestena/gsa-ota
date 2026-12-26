extends SceneTree
## Data-only encode/reopen proof. A verified body is not authority or custody.

const Codec := preload("res://campaign/hist_01_assigned_payload_codec.gd")
const Captures := preload("res://campaign/hist_01_assignment_capture.gd")
const Start := preload("res://campaign/hist_01_assignment_start.gd")
const Life := preload("res://campaign/hist_01_lifecycle_proof.gd")
const Raw := preload("res://campaign/hist_01_raw_image.gd")
var _errors: Array[String] = []


func _initialize() -> void:
	var root := DirAccess.create_temp("ota-codec-start")
	var life_root := DirAccess.create_temp("ota-codec-frontier")
	if root == null or life_root == null:
		quit(1)
		return
	var start := Start.open_slot(root.get_current_dir().path_join("start"), "ordinary")
	var old: Dictionary = start.start()
	var life := Life.open_root(life_root, "calm")
	var new: Dictionary = life.start(0)
	var frontier: Life.ActiveGrant = life.grant_capture_frontier()
	var source := Captures.open(start)
	var other := Captures.open_lifecycle(frontier)
	if old.get("outcome") != "started" or new.get("outcome") != "start" or source == null or other == null:
		quit(1)
		return
	var optical := Image.create(Raw.IMAGE_SIZE.x, Raw.IMAGE_SIZE.y, false, Image.FORMAT_RGB8)
	optical.fill(Color.CADET_BLUE)
	# A finite matrix can still describe a scale, shear or reflection.
	for adapter: RefCounted in [source,other]:
		for basis: Basis in [Basis(Vector3.ZERO,Vector3.UP,Vector3.BACK),
				Basis(Vector3.RIGHT*2.0,Vector3.UP,Vector3.BACK),
				Basis(Vector3.RIGHT,Vector3(0.2,1,0),Vector3.BACK),
				Basis(-Vector3.RIGHT,Vector3.UP,Vector3.BACK)]:
			var invalid_lease: RefCounted = adapter.arm_shutter(Transform3D(basis,Vector3.ZERO),"facade_01")
			_check(invalid_lease == null, "nonrigid assigned shutter was armed")
			if invalid_lease != null: adapter.cancel_shutter(invalid_lease)
	var old_selection := _prepare(source, optical)
	var new_selection := _prepare(other, optical)
	_check(old_selection is Captures.PendingBatch and new_selection is Captures.LifecycleSelection,
		"could not produce both issued selection types")
	if old_selection != null and new_selection != null:
		_roundtrip(old_selection.snapshot(), old.assignment, frontier._current_identity())
		_roundtrip(new_selection.snapshot(), frontier._current_identity(), old.assignment)
	_check(root.get_directories().size() == 1 and root.get_files().is_empty() \
		and life_root.get_directories().size() == 1 and life_root.get_files().is_empty(), "codec wrote an artifact")
	for failure: String in _errors:
		push_error(failure)
	if _errors.is_empty():
		print("GSA_OTA_HIST01_ASSIGNED_CODEC_PASS")
		print("GSA_OTA_HIST01_ASSIGNED_EXACT_RETAKES_PASS 64")
		print("GSA_OTA_HIST01_ASSIGNED_DISTINCT_VALIDATION_PASS 16")
		print("GSA_OTA_HIST01_ASSIGNED_RIGID_POSE_PASS 18")
	quit(0 if _errors.is_empty() else 1)


func _roundtrip(snapshot: Dictionary, expected: Dictionary, foreign: Dictionary) -> void:
	var first: Dictionary = snapshot.observations[0]
	var second: Dictionary = snapshot.observations[1]
	var body := Codec.encode(snapshot, expected)
	var digest := Codec.digest(body)
	var verified := Codec.decode(body, digest, expected)
	_check(not verified.is_empty() and body == var_to_bytes(snapshot) and verified.get("payload") == snapshot \
		and verified.get("ids") == [first.observation_id, second.observation_id] \
		and verified.get("digest") == digest and verified.size() == 3 \
		and first.observation_id != second.observation_id and first.raw.png == second.raw.png,
		"codec changed established ordered bytes or conflated distinct same-PNG observations")
	var wrong_variant := expected.duplicate()
	wrong_variant.variant = "ordinary" if expected.variant == "calm" else "calm"
	for wrong: Dictionary in [wrong_variant, foreign, {}]:
		_check(Codec.encode(snapshot, wrong).is_empty() and Codec.decode(body, digest, wrong).is_empty(),
			"matching-looking data accepted under the wrong identity/variant")
	var duplicate := snapshot.duplicate(true)
	duplicate.observations[1] = duplicate.observations[0]
	_reject(duplicate, expected, "duplicate observation")
	var rebound := snapshot.duplicate(true)
	rebound.observations[1].raw.metadata.capture_id = first.raw.metadata.capture_id
	_reject(rebound, expected, "rebound raw capture")
	var corrupt := snapshot.duplicate(true)
	corrupt.observations[0].raw.png = first.raw.png.duplicate()
	corrupt.observations[0].raw.png[0] = 0
	corrupt.observations[0].raw.metadata.png_sha256 = Codec.digest(corrupt.observations[0].raw.png)
	_reject(corrupt, expected, "rehashed corrupt PNG")
	var retake := snapshot.duplicate(true)
	retake.observations[1].raw.png = second.raw.png.duplicate()
	retake.observations[1].raw.png[0] = 0
	_reject(retake, expected, "different bytes claiming the preceding verified PNG")
	retake.observations[1].raw.metadata.png_sha256 = Codec.digest(retake.observations[1].raw.png)
	_reject(retake, expected, "rehashed malformed later PNG")
	var cached_metadata := snapshot.duplicate(true)
	cached_metadata.observations[1].raw.metadata.pose.origin_enu_m[0] = INF
	_reject(cached_metadata, expected, "invalid pose on exact repeated PNG")
	# Re-hashing pixels cannot authorize invalid orientation metadata.
	# Use the second equal-PNG observation so reuse must still validate axes.
	for axes: Array in [
			[[0,0,0],[0,0,-1],[0,1,0]],
			[[2,0,0],[0,0,-1],[0,1,0]],
			[[1,0,0],[0.2,0,-1],[0,1,0]],
			[[-1,0,0],[0,0,-1],[0,1,0]],
			[[1.0e300,0,0],[0,0,-1],[0,1,0]]]:
		var malformed := snapshot.duplicate(true)
		var pose: Dictionary = malformed.observations[1].raw.metadata.pose
		pose.right_enu=axes[0]
		pose.down_enu=axes[1]
		pose.forward_enu=axes[2]
		_reject(malformed,expected,"nonrigid or overrange orientation on repeated PNG")
	var repeated := snapshot.duplicate(true)
	repeated.observations.clear()
	for i in 64:
		var row: Dictionary = first.duplicate(true)
		row.observation_id = "%032x" % (i + 1)
		row.raw.metadata.capture_id = "hist01-assigned-" + row.observation_id
		row.raw.png = first.raw.png.duplicate()
		repeated.observations.append(row)
	var repeated_body := Codec.encode(repeated, expected)
	var repeated_digest := Codec.digest(repeated_body)
	_check(repeated_body == var_to_bytes(repeated) and Codec.decode(repeated_body, repeated_digest, expected).get("payload") == repeated,
		"retakes must keep all 64 logical observation identities")
	repeated.observations[63].raw.png[0] = 0
	repeated.observations[63].raw.metadata.png_sha256 = Codec.digest(repeated.observations[63].raw.png)
	_reject(repeated, expected, "mutation after a previous successful validation")
	# Large batches contain many genuinely distinct PNGs. Ensure the
	# entire queued batch is rejected on one incorrect fingerprint, one
	# malformed stream with a correct hash, or duplicate metadata identity.
	var distinct := snapshot.duplicate(true)
	distinct.observations.clear()
	var jobs: Array[Dictionary] = []
	var image := Image.create(Raw.IMAGE_SIZE.x,Raw.IMAGE_SIZE.y,false,Image.FORMAT_RGB8)
	for i in 16:
		image.fill(Color8(i*13,127,255-i*7))
		var row: Dictionary = first.duplicate(true)
		row.observation_id = "%032x" % (i+1)
		row.raw.metadata.capture_id = "hist01-assigned-"+row.observation_id
		row.raw.png = image.save_png_to_buffer()
		row.raw.metadata.png_sha256 = Codec.digest(row.raw.png)
		jobs.append({"png":row.raw.png,"claimed":row.raw.metadata.png_sha256})
		distinct.observations.append(row)
	var distinct_bytes := Codec.encode(distinct,expected)
	_check(distinct_bytes==var_to_bytes(distinct) and Codec.decode(distinct_bytes,Codec.digest(distinct_bytes),expected).get("payload")==distinct,
		"distinct batch no longer round-trips exactly")
	# Direct worker completion witness remains exercised even on one CPU.
	_check(Codec._verify_tasks(jobs),"valid independent PNG jobs failed")
	jobs[15].claimed = "0".repeat(64)
	_check(not Codec._verify_tasks(jobs),"worker accepted incorrect fingerprint")
	var malformed := PackedByteArray([137,80,78,71,13,10,26,10])
	# A matching hash cannot stand in for a successful decode.
	# Avoid engine stderr from deliberately malformed libpng input in CI:
	# public codec's dimension guard rejects this before scheduling.
	distinct.observations[15].raw.metadata.png_sha256 = "0".repeat(64)
	_reject(distinct,expected,"late incorrect digest in large distinct batch")
	distinct.observations[15].raw.png = malformed
	distinct.observations[15].raw.metadata.png_sha256 = Codec.digest(malformed)
	_reject(distinct,expected,"rehashed invalid later PNG in large distinct batch")
	var extra := body + PackedByteArray([0])
	_check(Codec.decode(body, "f".repeat(64), expected).is_empty() \
		and Codec.decode(body.slice(0, body.size() - 1), digest, expected).is_empty() \
		and Codec.decode(extra, Codec.digest(extra), expected).is_empty(), "digest, truncation or trailing body accepted")
	_check(Codec.encode(snapshot, expected, body.size() - 1).is_empty() \
		and Codec.decode(body, digest, expected, body.size() - 1).is_empty() \
		and Codec.encode(snapshot, expected, body.size()) == body, "exact encoded byte ceiling changed")
	var oversized := PackedByteArray()
	oversized.resize(Codec.MAX_ENCODED_BYTES + 1)
	_check(Codec.decode(oversized, digest, expected).is_empty(), "oversize body decoded")
	if not verified.is_empty():
		verified.payload.observations[0].raw.metadata.pose.origin_enu_m[0] = -40.0
		verified.payload.observations[0].raw.png[0] = 0
		_check(Codec.encode(snapshot, expected) == body, "decoding mutated the original snapshot")


func _reject(snapshot: Dictionary, expected: Dictionary, context: String) -> void:
	var bytes := var_to_bytes(snapshot)
	_check(Codec.encode(snapshot, expected).is_empty() and Codec.decode(bytes, Codec.digest(bytes), expected).is_empty(), context)


func _prepare(source: RefCounted, image: Image) -> RefCounted:
	var observations: Array[RefCounted] = []
	for i in range(2):
		var pose := Raw.optical_pose(Vector3(20, 0, 0), 12.0, 15.0)
		var lease: RefCounted = source.arm_shutter(pose, "facade_01")
		observations.append(source.finish_render(lease, image))
	return source.prepare_pending_batch(observations)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_errors.append(message)
