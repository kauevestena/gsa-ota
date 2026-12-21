extends RefCounted
## Only an already opaque, quiescent Office photo may own this local lease.
const SLEEP_USEC := 2000
var _owns := false
var _previous_sleep := 0


func acquire() -> void:
	if _owns or OS.low_processor_usage_mode:
		# Another owner, or an intentional global power setting, is not ours.
		return
	_previous_sleep = OS.low_processor_usage_mode_sleep_usec
	OS.low_processor_usage_mode_sleep_usec = SLEEP_USEC
	OS.low_processor_usage_mode = true
	_owns = true


func release() -> void:
	if not _owns:
		return
	_owns = false
	if OS.low_processor_usage_mode and OS.low_processor_usage_mode_sleep_usec == SLEEP_USEC:
		OS.low_processor_usage_mode = false
		OS.low_processor_usage_mode_sleep_usec = _previous_sleep
