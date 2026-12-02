extends SceneTree

const Story = preload("res://scripts/core/story_covers.gd")
const CoverView = preload("res://scripts/ui/story_cover_panel.gd")
const Catalog = preload("res://scripts/core/catalog.gd")
const Sim = preload("res://scripts/core/simulation.gd")
var failures := 0
var ended := false

func _initialize() -> void: call_deferred("_run")

func check(value: bool, message: String) -> void:
	if value: return
	failures += 1
	push_error(message)

func _run() -> void:
	for chapter_id in ["street_corner", "market_lane"]:
		var sim := Sim.new(Catalog.load_all(chapter_id))
		var expected := {7:["rent_1"],8:["food_festival"],12:["thug_visit"],13:["group_booking"],14:["rent_2"],15:["food_inspection"],21:["rent_3","bad_weather"],23:["river_lantern_run"],25:["food_review"],28:["rent_4"]}
		for date in range(1,29):
			var events := sim.events_for(date)
			var actual := Story.keys_for_day(sim.chapter, date, events)
			check(actual == expected.get(date, []), "%s day %d mismatch %s" % [chapter_id,date,actual])
		var events := sim.events_for(21)
		check(Story.keys_for_report(sim.chapter, {"day":21,"events":events,"rent_amount":9900,"rent_ok":false}) == ["bad_weather"], "a missed rent must not show a paid-rent plate")
		check(Story.keys_for_report(sim.chapter, {"day":21,"events":events,"rent_amount":9900,"rent_ok":true}) == ["rent_3","bad_weather"], "same-day covers must remain ordered")
	var cache := Story.ArtCache.new()
	for key in ["rent_1","rent_2","rent_3","rent_4"] + Story.EVENT.keys():
		cache.request(key)
	var timeout := Time.get_ticks_msec() + 8000
	while not cache.pending.is_empty() and Time.get_ticks_msec() < timeout:
		cache.poll()
		await process_frame
	check(cache.ready.size() == 11 and cache.pending.is_empty(), "did not load eleven art plates")
	for key in cache.ready:
		var texture: Texture2D = cache.ready[key]
		check(texture != null and texture.get_size() == Vector2(1440,810), key + " wrong texture")
	var panel := CoverView.new()
	root.add_child(panel)
	panel.setup(["rent_3", "bad_weather"], 21, cache)
	panel.finished.connect(func(): ended = true)
	await process_frame
	check(panel._heading.text.contains("雨后不打烊") and panel._art.texture != null, "first plate did not mount")
	panel._art.opener.pressed.emit()
	check(is_instance_valid(panel._art.viewer) and panel._art.viewer.visible, "poster did not enlarge")
	panel._art._close_viewer()
	check(panel._at == 0 and panel._art.viewer == null, "closing the poster advanced the story")
	panel._next.pressed.emit()
	check(panel._heading.text.contains("最后一场雷雨") and panel._art.texture != null and not ended, "next plate did not mount")
	panel._next.pressed.emit()
	check(ended, "story did not return control")
	print("Story cover tests: ", 11 if failures == 0 else 0, "/11 assets; both chapter calendars; stacked covers; missed-rent guard; modal progression.")
	quit(failures)
