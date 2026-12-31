extends Node
## Optional music on the occupied Depot survey car, separate from all
## survey and vehicle audio. Original packaged music, optional local override; no network.

const LOCALIZATION = preload("res://campaign/original_radio_locales.json")
const STATION_FILES := ["", "geodesia.ogg", "multicaminho.ogg", "onda.ogg"]
const RADIO_DIR := "user://radio/"
const PACKAGED_RADIO_DIR := "res://radio/"
const DEFAULT_VOLUME := 45
const MAX_TRACK_BYTES := 32 * 1024 * 1024

var station := 0
var music_volume := DEFAULT_VOLUME
var _notice_seconds := 0.0
var _player := AudioStreamPlayer.new()
var _notice := Label.new()
@onready var _car: Node = $"../SurveyCar"


func _ready() -> void:
	_player.name = "Music"
	add_child(_player)
	_notice.name = "RadioNotice"
	_notice.position = Vector2(16, 82)
	_notice.add_theme_font_size_override("font_size", 15)
	_notice.add_theme_color_override("font_shadow_color", Color.BLACK)
	_notice.add_theme_constant_override("shadow_offset_x", 2)
	_notice.add_theme_constant_override("shadow_offset_y", 2)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.hide()
	get_node("../HUD").add_child(_notice)
	set_process(false)


func station_key() -> String:
	return LOCALIZATION.data.off_label.key if station == 0 else LOCALIZATION.data.stations[station - 1].label.key


func _station_label(locale: String) -> String:
	return LOCALIZATION.data.off_label.text[locale] if station == 0 else LOCALIZATION.data.stations[station - 1].label.text[locale]


func _unhandled_key_input(event: InputEvent) -> void:
	if not _car.occupied or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_J:
			station = (station + 1) % STATION_FILES.size()
			_select_track()
		KEY_BRACKETLEFT:
			music_volume = maxi(0, music_volume - 5)
			_sync_volume()
		KEY_BRACKETRIGHT:
			music_volume = mini(100, music_volume + 5)
			_sync_volume()
		_:
			return
	_show_notice()
	get_viewport().set_input_as_handled()


func _select_track() -> void:
	_player.stop()
	_player.stream = null
	if station == 0:
		return
	var local: String = RADIO_DIR + STATION_FILES[station]
	# An explicitly supplied local override takes precedence. If it is
	# malformed, remain silent rather than secretly switching recordings.
	var stream := _local_track(local) if FileAccess.file_exists(local) else _packaged_track(station)
	if stream != null and stream.get_length() > 0.0:
		stream.loop = true
		_player.stream = stream
		_sync_volume()


static func _local_track(path: String) -> AudioStreamOggVorbis:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 27 or file.get_length() > MAX_TRACK_BYTES:
		return null
	var bytes := file.get_buffer(file.get_length())
	file.close()
	if bytes.slice(0, 4) != "OggS".to_ascii_buffer():
		return null
	return AudioStreamOggVorbis.load_from_buffer(bytes)


static func _packaged_track(index: int) -> AudioStreamOggVorbis:
	if index <= 0 or index >= STATION_FILES.size():
		return null
	var path: String = PACKAGED_RADIO_DIR + STATION_FILES[index]
	if not ResourceLoader.exists(path, "AudioStreamOggVorbis"):
		return null
	var stream := ResourceLoader.load(path, "AudioStreamOggVorbis") as AudioStreamOggVorbis
	return stream.duplicate() as AudioStreamOggVorbis if stream != null else null


func verify_packaged_tracks() -> bool:
	# Explicit package probe only; normal entry must not load any music.
	if station != 0 or _player.stream != null or _player.playing:
		return false
	var expected := [71.111111, 62.950816, 89.302313]
	for index in range(1, STATION_FILES.size()):
		var path: String = PACKAGED_RADIO_DIR + STATION_FILES[index]
		if ResourceLoader.has_cached(path):
			return false
		var stream := _packaged_track(index)
		if stream == null or absf(stream.get_length() - expected[index - 1]) > 0.05:
			return false
	return station == 0 and _player.stream == null and not _player.playing


func _sync_volume() -> void:
	# No effects bus or global mixer changes. Zero is an actual stop, not a
	# faint -60 dB signal; turning it up restarts the selected local track.
	if music_volume == 0 or station == 0:
		_player.stop()
		return
	_player.volume_db = linear_to_db(music_volume / 100.0)
	if _player.stream != null and not _player.playing:
		_player.play()


func _show_notice() -> void:
	var pt := TranslationServer.get_locale().begins_with("pt")
	var locale := "pt-BR" if pt else "en-US"
	var suffix := ""
	if station != 0 and _player.stream == null:
		suffix = " · sem faixa local" if pt else " · no local track"
	var caption := "J Rádio · [ ] Música %d%% · %s%s" if pt else "J Radio · [ ] Music %d%% · %s%s"
	_notice.text = caption % [music_volume, _station_label(locale), suffix]
	_notice_seconds = 3.0
	_notice.show()
	set_process(true)


func _process(delta: float) -> void:
	if not _car.occupied:
		station = 0
		_select_track()
		_notice_seconds = 0.0
		_notice.hide()
		set_process(false)
		return
	_notice_seconds = maxf(0.0, _notice_seconds - delta)
	if _notice_seconds == 0.0:
		_notice.hide()
		if station == 0:
			set_process(false)
