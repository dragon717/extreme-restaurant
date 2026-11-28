extends SceneTree
func _initialize():run.call_deferred()
func run():
	var lab=preload("res://tools/gm/lab.tscn").instantiate()
	root.add_child(lab)
	lab._filter("Brand")
	lab.repeats.value=1
	lab._start_comparison()
	var until:=Time.get_ticks_msec()+30000
	while lab.running and Time.get_ticks_msec()<until:await process_frame
	var ok:bool=not lab.running and lab.cast_count[1]>0 and lab.cast_count[0]==0
	print("GM paired run: ",lab.output.text)
	lab.tabs.current_tab=1
	lab._shoot()
	while lab.effect_until<0 and lab.testing_fx and Time.get_ticks_msec()<until:await process_frame
	ok=ok and lab.effect_until>0 and lab.world.abilities.debug_targets and not lab.world.abilities.effects.is_empty()
	print("GM effect: ",lab.stats_label.text)
	lab.queue_free()
	await create_timer(.65).timeout
	quit(0 if ok else 1)
