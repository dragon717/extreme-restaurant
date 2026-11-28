extends AudioStreamPlayer

const TRACKS := ["spring", "summer", "autumn", "winter"]
const Seasons = preload("res://scripts/core/seasons.gd")
const BUS := &"RestaurantMusic"
const PREFERENCES := "user://canyon_music.cfg"
const BEAT_SECONDS := 60.0 / 84.0
const LEVEL := 0.5011872 # -6 dB

var season := -1
var muted := false
var bus_index := -1
var decks: Array[AudioStreamPlayer] = []
var active: AudioStreamPlayer
var active_season := -1
var transition: Tween
var web_player: JavaScriptObject
var decode_failed: JavaScriptObject

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bus_index = AudioServer.get_bus_index(BUS)
	var preferences := ConfigFile.new()
	if "--ui-test" not in OS.get_cmdline_user_args() and preferences.load(PREFERENCES) == OK:
		muted = bool(preferences.get_value("music", "muted", false))
	var second := AudioStreamPlayer.new()
	add_child(second)
	decks = [self, second]
	for deck in decks:
		deck.bus = BUS
		deck.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE if OS.has_feature("web") else AudioServer.PLAYBACK_TYPE_STREAM
	if OS.has_feature("web"):
		web_player = preload("res://scripts/audio/browser_audio.gd").channel("CanyonSeasonalMusic")
		decode_failed = JavaScriptBridge.create_callback(_use_engine_decoder)
	_apply_mute()

func set_day(day: int) -> void:
	var next := Seasons.at_day(day)
	if next == season: return
	season = next
	if web_player != null:
		var bytes := FileAccess.get_file_as_bytes(_web_path(season))
		web_player.select(season, Marshalls.raw_to_base64(bytes), decode_failed)
	elif transition == null:
		_start_season()

func _web_path(index: int) -> String:
	return "res://assets/music/%s.web-mp3" % TRACKS[index]

func _use_engine_decoder(_args: Array) -> void:
	if web_player != null:
		web_player.close()
		web_player = null
	_start_season()

func _start_season() -> void:
	if active_season == season: return
	var track: AudioStream
	if OS.has_feature("web"):
		var mp3 := AudioStreamMP3.new()
		mp3.data = FileAccess.get_file_as_bytes(_web_path(season))
		mp3.loop = true
		track = mp3
	else:
		track = load("res://assets/music/%s.ogg" % TRACKS[season])
	var previous := active
	active = decks[1] if previous == decks[0] else decks[0]
	active_season = season
	active.stream = track
	active.volume_linear = 0.0
	var position := 0.0
	if previous != null:
		position = previous.get_playback_position() + AudioServer.get_time_since_last_mix()
	active.play(fposmod(position, track.get_length()))
	transition = create_tween()
	if previous != null:
		transition.tween_interval(fposmod(-position, BEAT_SECONDS))
	var duration := 2.0 * BEAT_SECONDS if previous != null else .25
	transition.tween_method(_blend.bind(previous, active), 0.0, 1.0, duration)
	transition.tween_callback(_finish_change.bind(previous))

func _blend(fraction: float, previous: AudioStreamPlayer, incoming: AudioStreamPlayer) -> void:
	var angle := fraction * PI * .5
	if previous != null: previous.volume_linear = LEVEL * cos(angle)
	incoming.volume_linear = LEVEL * sin(angle)

func _finish_change(previous: AudioStreamPlayer) -> void:
	if previous != null:
		previous.stop()
		previous.stream = null
	transition = null
	if season != active_season: _start_season()

func _apply_mute() -> void:
	AudioServer.set_bus_mute(bus_index, muted)
	if web_player != null: web_player.setMuted(muted)

func set_muted(value: bool) -> void:
	muted = value
	_apply_mute()
	if "--ui-test" not in OS.get_cmdline_user_args():
		var preferences := ConfigFile.new()
		preferences.set_value("music", "muted", value)
		preferences.save(PREFERENCES)

func _exit_tree() -> void:
	if transition != null: transition.kill()
	if web_player != null:
		web_player.close()
		web_player = null
	stop()
