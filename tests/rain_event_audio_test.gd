extends SceneTree

const Sim = preload("res://scripts/core/simulation.gd")
const Store = preload("res://scripts/core/save_store.gd")
const Weather = preload("res://scripts/visuals/restaurant_weather.gd")

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if "--ui-test" not in OS.get_cmdline_user_args():
		quit(1)
		return
	var rain: AudioStreamWAV = Weather.RAIN_AUDIO
	var samples := rain.data
	var seam := absi(samples.decode_s16(0) - samples.decode_s16(samples.size() - 2))
	check(rain.format == AudioStreamWAV.FORMAT_16_BITS and rain.loop_mode == AudioStreamWAV.LOOP_FORWARD, "雨声直接循环 PCM")
	check(seam < 650, "雨声音频首尾电平连续")
	var fixture := Sim.new()
	fixture.day = 16
	var game = load("res://scenes/main.tscn").instantiate()
	game.save_path = Store.default_path("rain_event_audio", true)
	Store.write_checkpoint(fixture.export_state(), game.save_path)
	root.add_child(game)
	game.guide.skip()
	var score = game.soundtrack
	var music_bus: int = score.bus_index
	var weather_bus := AudioServer.get_bus_index(&"Weather")
	var probes: Array[AudioEffectCapture] = []
	for bus in [music_bus, weather_bus]:
		var probe := AudioEffectCapture.new()
		probe.buffer_length = 5.0
		AudioServer.add_bus_effect(bus, probe)
		probes.append(probe)
	var recording: AudioEffectRecord
	if "--record-audio" in OS.get_cmdline_user_args():
		recording = AudioEffectRecord.new()
		AudioServer.add_bus_effect(0, recording)
		recording.set_recording_active(true)
	await create_timer(1.4).timeout
	var playback = score.active.get_stream_playback()
	var rain_player = game.world.weather.rain_audio
	var rain_clock = rain_player.get_stream_playback()
	for p in probes: p.clear_buffer()
	game._show_major_event()
	# Deliberately stall simulation and rendering for several audio buffers.
	OS.delay_msec(260)
	await create_timer(.75).timeout
	check(game.modal_kind == "major_event" and game.sim.major_event_views.has("bad_weather"), "雷雨公告实际打开")
	check(score.active.get_stream_playback() == playback and rain_player.get_stream_playback() == rain_clock, "弹窗保持两条播放头")
	for i in probes.size():
		var frames := probes[i].get_buffer(probes[i].get_frames_available())
		var window := roundi(AudioServer.get_mix_rate() * .025)
		var lowest := INF
		for offset in range(0, frames.size() - window, window):
			var energy := 0.0
			for j in range(offset, offset + window): energy += frames[j].length_squared()
			lowest = minf(lowest, sqrt(energy / (2 * window)))
		print(["BGM", "Rain"][i], " mixed frames ", frames.size(), " lowest 25ms RMS ", lowest)
		check(frames.size() > .65 * AudioServer.get_mix_rate() and lowest > .0001 and probes[i].get_discarded_frames() == 0, "弹窗混音有持续输出")
	for bus in [music_bus, weather_bus]: AudioServer.remove_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
	if recording != null:
		await create_timer(8.5).timeout
		recording.set_recording_active(false)
		recording.get_recording().save_to_wav("res://.local/雷雨公告混音.wav")
		AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	playback = null
	rain_clock = null
	game.queue_free()
	await create_timer(.7).timeout
	print("Rain/event audio failures: ", failures)
	quit(1 if failures else 0)
