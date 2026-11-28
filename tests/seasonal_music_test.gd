extends SceneTree

const Music = preload("res://scripts/audio/seasonal_music.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var music := Music.new()
	root.add_child(music)
	for name in Music.TRACKS:
		var track := load("res://assets/music/%s.ogg" % name) as AudioStreamOggVorbis
		check(track.loop and track.beat_count == 144 and track.bpm == 84, "循环拍数与节拍一致")
		var playback := track.instantiate_playback()
		playback.start(track.get_length() - 0.2)
		var frames := playback.mix_audio(1.0, int(AudioServer.get_mix_rate() * 0.4))
		check(playback.get_loop_count() == 1 and playback.is_playing(), "解码器实际跨过尾首")
		# Check every 20 ms around the join, including both sides of it.
		var window := int(AudioServer.get_mix_rate() * 0.02)
		for at in range(window, frames.size() - window, window):
			var energy := 0.0
			for j in range(at, at + window):
				energy += frames[j].length_squared()
			check(energy / window > 0.000001, "循环接点有声音")
		playback.stop()

	music.set_day(7)
	check(music.season == 0, "第七天仍是春季")
	music.transition.custom_step(1.0)
	for boundary in [[8, 1], [15, 2], [22, 3], [29, 0]]:
		var day: int = boundary[0]
		var previous := music.active
		music.set_day(day)
		var playback := music.active.get_stream_playback()
		var fade := music.transition
		check(music.season == boundary[1] and music.active != previous, "按季换轨")
		music.set_day(day + 1)
		check(music.transition == fade and playback == music.active.get_stream_playback(), "同季保留播放头")
		fade.custom_step(3.0)
		check(music.active.playing and not previous.playing and previous.stream == null, "平时只解码当季音乐")
	music.set_day(8)
	music.set_day(15)
	music.set_day(22)
	music.transition.custom_step(3.0)
	music.transition.custom_step(3.0)
	check(music.active_season == 3 and music.transition == null, "快速重选以最后的季节为准")
	var clock := music.active.get_stream_playback()
	music.set_muted(true)
	check(AudioServer.is_bus_mute(music.bus_index) and music.active.get_stream_playback() == clock, "关闭音乐保留播放头")
	check(not AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Weather")), "音乐静音独立于天气")
	music.set_muted(false)
	check(not AudioServer.is_bus_mute(music.bus_index), "可恢复音乐")
	music.stop()
	music.queue_free()
	await create_timer(1.0).timeout
	print("Seasonal music failures: ", failures)
	quit(1 if failures else 0)
