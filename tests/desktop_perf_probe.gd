extends SceneTree
const Sim = preload("res://scripts/core/simulation.gd")
const Catalog = preload("res://scripts/core/catalog.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var times := PackedInt64Array()
	var digests := []
	var begin := Time.get_ticks_usec()
	for chapter in ["street_corner", "market_lane"]:
		var data := Catalog.load_all(chapter)
		if not data.errors.is_empty():
			push_error(str(data.errors))
			quit(2)
			return
		for sample in range(6):
			var sim := Sim.new(data)
			sim.new_run(81001 + sample)
			var first_day := 1 if sample < 3 else 21
			if first_day == 21:
				sim.day = first_day
				sim.gold = 100000
				sim.reputation = 100000
				sim.upgrade("waiters")
				sim.upgrade("waiters")
				var hire := sim.upgrade("chefs")
				if hire.ok: sim.move_facility(hire.facility_id, Vector2i(9, 2))
			for day in range(first_day, first_day + 7):
				var started := sim.start_day()
				if not started.ok:
					push_error(str(started))
					quit(2)
					return
				while sim.phase == "DAY" and sim.tick < 12000:
					var tick_started := Time.get_ticks_usec()
					sim.step()
					times.append(Time.get_ticks_usec() - tick_started)
				if sim.phase != "REPORT":
					push_error("day did not close")
					quit(2)
					return
				digests.append([chapter, sample, day, JSON.stringify(sim.last_report).sha256_text()])
				if sim.last_report.result != "CONTINUE": break
				sim.continue_night()
	var wall := Time.get_ticks_usec() - begin
	var total := 0
	for us in times: total += us
	times.sort()
	print(JSON.stringify({"wall_us":wall, "step_us":total, "ticks":times.size(), "p95_tick_us":times[int((times.size()-1)*.95)], "p99_tick_us":times[int((times.size()-1)*.99)], "reports":digests.size(), "digest":JSON.stringify(digests).sha256_text()}))
	quit()
