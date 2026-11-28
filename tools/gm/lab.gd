extends Control
## Developer-only entry point. Both arms run the production simulation in
## memory with the same crew, chapter, layout and arrival seed.
const Sim = preload("res://scripts/core/simulation.gd")
const Catalog = preload("res://scripts/core/catalog.gd")
const Crew = preload("res://scripts/core/crew_roster.gd")
const Style = preload("res://scripts/ui/style.gd")
const World = preload("res://scripts/ui/world_view.gd")
var hero := OptionButton.new()
var role := OptionButton.new()
var chapter := OptionButton.new()
var day := SpinBox.new()
var seeds := SpinBox.new()
var repeats := SpinBox.new()
var output := RichTextLabel.new()
var stats_label := Label.new()
var tabs := TabContainer.new()
var preview := Control.new()
var world
var laboratory
var testing_fx := false
var effect_until := 0
var clock := 0.
var comparison := []
var totals := [{},{}]
var cast_count := [0,0]
var config := {}
var trial := 0
var request_id := ""
var request_role := ""
var first_seed := 0
var trials := 0
var test_day := 1
var running := false
var hero_ids: Array = []

func _ready() -> void:
	theme = Style.list_theme()
	var page := VBoxContainer.new()
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.offset_left=24
	page.offset_right=-24
	page.offset_top=16
	page.offset_bottom=-16
	page.add_child(Style.text("峡谷餐厅 · GM",26,Style.GOLD))
	var controls := HFlowContainer.new()
	page.add_child(controls)
	var filter:=LineEdit.new()
	filter.placeholder_text="搜索英雄"
	filter.custom_minimum_size.x=150
	controls.add_child(filter)
	controls.add_child(hero)
	controls.add_child(role)
	filter.text_changed.connect(_filter)
	hero.item_selected.connect(func(_i):_roles())
	_filter("")
	chapter.add_item("召唤师峡谷")
	chapter.add_item("符文大厨斗")
	controls.add_child(chapter)
	for pair in [[day,"营业日",1,28,1],[seeds,"种子",0,999999,781],[repeats,"样本",1,24,3]]:
		controls.add_child(Style.text(pair[1],15))
		var spin:SpinBox=pair[0]
		spin.min_value=pair[2]
		spin.max_value=pair[3]
		spin.value=pair[4]
		controls.add_child(spin)
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	page.add_child(tabs)
	var calc:=VBoxContainer.new()
	calc.name="数值对照"
	tabs.add_child(calc)
	calc.add_child(Style.text("同一岗位、同一种子各跑一遍完整营业日。对照组关闭大招，实验组自动使用所选英雄的大招。",16,Style.MUTED,true))
	var start:=Style.button("运行对照",true)
	calc.add_child(start)
	start.pressed.connect(_start_comparison)
	output.size_flags_vertical=Control.SIZE_EXPAND_FILL
	calc.add_child(output)
	var effects:=VBoxContainer.new()
	effects.name="技能靶场"
	tabs.add_child(effects)
	var fire:=Style.button("准备真实订单并试放",true)
	effects.add_child(fire)
	fire.pressed.connect(_shoot)
	stats_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	effects.add_child(stats_label)
	preview.size_flags_vertical=Control.SIZE_EXPAND_FILL
	preview.clip_contents=true
	effects.add_child(preview)
	tabs.tab_changed.connect(func(_n):testing_fx=false;running=false)

func _filter(value: String) -> void:
	hero.clear()
	hero_ids.clear()
	for id in Crew.PROFILES:
		var h:Dictionary=Crew.PROFILES[id]
		if not h.has("ability") or (not value.is_empty() and value.to_lower() not in (str(h.name)+" "+str(h.asset)+" "+str(h.skill)).to_lower()):continue
		hero_ids.append(id)
		hero.add_item(str(h.name)+" · "+str(h.skill))
	_roles()

func _roles() -> void:
	role.clear()
	if hero.selected<0:return
	for job in Crew.PROFILES[hero_ids[hero.selected]].roles:role.add_item("厨师" if job=="chef" else "服务员")

func _configuration() -> bool:
	if hero.selected<0 or role.selected<0:return false
	request_id=hero_ids[hero.selected]
	request_role=Crew.PROFILES[request_id].roles[role.selected]
	first_seed=int(seeds.value)
	test_day=int(day.value)
	trials=int(repeats.value)
	config=Catalog.load_all("street_corner" if chapter.selected==0 else "market_lane")
	return true

func _visit(seed_value: int):
	var sim=Sim.new(config)
	sim.new_run(seed_value)
	sim.day=test_day
	sim.crew_lineup=[{"id":request_id,"role":request_role}]
	sim.start_day()
	return sim

func _pair() -> void:
	comparison=[_visit(first_seed+trial),_visit(first_seed+trial)]
	comparison[1].ultimate_cast.connect(func(_id,_p,_t): cast_count[1]+=1)

func _start_comparison() -> void:
	if not _configuration():return
	trial=0
	totals=[{},{}]
	cast_count=[0,0]
	_pair()
	running=true
	output.text="计算中…"

func _shoot() -> void:
	if not _configuration():return
	if world:
		preview.remove_child(world)
		world.queue_free()
	laboratory=_visit(first_seed)
	world=World.new()
	world.sim=laboratory
	preview.add_child(world)
	world.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world.camera_input_enabled=false
	world._process(.016)
	laboratory.ultimate_cast.connect(_cast_observed)
	stats_label.text="在真实调度中等待可用目标…"
	effect_until=-1
	clock=0.
	testing_fx=true

func _cast_observed(id: String, at: Vector2, targets: Array) -> void:
	stats_label.text="%s · %s　施法格 %s　命中 %d 个目标 %s　营业 tick %d"%[Crew.PROFILES[id].name,Crew.PROFILES[id].skill,at.snapped(Vector2.ONE*.1),targets.size(),str(targets),laboratory.tick]
	effect_until=laboratory.tick+ceili(2.0*1000./laboratory.tick_ms)
	if id == "pc_anivia": effect_until = maxi(effect_until, int(laboratory.ultimate_until.get("heat", effect_until)) + 1)
	var area := Rect2(at, Vector2.ZERO)
	for cell in targets: area = area.expand(Vector2(cell))
	var extent: Vector2 = world.camera_extent()
	var tile_size := minf(72., minf(extent.x / (area.size.x + 6.), extent.y / (area.size.y + 5.)))
	var base: float = world._home_unit() / world.zoom
	world.zoom = clampf(tile_size / base, 1., world._zoom_limit())
	world.camera_pan += extent * .5 - world.screen_point(area.get_center())
	world.abilities.debug_targets=true

func _process(delta: float) -> void:
	var start:=Time.get_ticks_usec()
	if testing_fx:
		if effect_until<0:
			while laboratory.phase=="DAY" and Time.get_ticks_usec()-start<4500 and effect_until<0:
				laboratory.step()
				if request_id!="ferrier" or not laboratory._active_foods("PASS").is_empty():laboratory.cast_ultimate(request_id)
			if laboratory.phase!="DAY" and effect_until<0:
				testing_fx=false
				stats_label.text="本营业日没有出现该技能所需的目标。"
		else:
			clock+=delta
			while clock>=laboratory.tick_ms/1000. and laboratory.tick<effect_until:
				clock-=laboratory.tick_ms/1000.
				laboratory.step()
			if laboratory.tick>=effect_until or laboratory.phase!="DAY":testing_fx=false
		world.set_render_clock(laboratory.tick,minf(1.,clock*1000./laboratory.tick_ms),not testing_fx)
	if not running:return
	while Time.get_ticks_usec()-start<6000 and running:
		for i in 2:
			var sim=comparison[i]
			if sim.phase=="DAY":
				sim.step()
				if i==1:sim.try_auto_ultimates(request_id)
		if comparison[0].phase=="DAY" or comparison[1].phase=="DAY":continue
		for i in 2:
			var report:Dictionary=comparison[i].last_report
			for key in ["order_wait_summary","food_wait_summary"]:
				var samples:Array=report.get("order_waits" if key=="order_wait_summary" else "food_waits",[])
				var seconds:=0.
				for entry in samples: seconds+=float(entry.get("seconds",0.))
				totals[i][key]=float(totals[i].get(key,0.)) + seconds/maxi(1,samples.size())
			for key in ["income","completed","refused","produced","stars_earned","rep_base"]:
				totals[i][key]=float(totals[i].get(key,0.))+float(report.get(key,0))
		trial+=1
		if trial>=trials:
			running=false
			output.text="%s · %s　%d 个配对种子　施放 %d 次\n\n指标　　　关闭　　　开启　　　差值（每局均值）\n"%[Crew.PROFILES[request_id].name,Crew.PROFILES[request_id].skill,trials,cast_count[1]]
			var names={"income":"营收","completed":"完餐","refused":"拒客","produced":"出餐","stars_earned":"闪星","rep_base":"基础声望","order_wait_summary":"等点单（秒）","food_wait_summary":"等餐（秒）"}
			for key in names:
				var off:float=totals[0][key]/trials
				var on:float=totals[1][key]/trials
				output.text+="%s　　　%.2f　　　%.2f　　　%+.2f\n"%[names[key],off,on,on-off]
		else:
			output.text="已完成 %d / %d 个配对种子"%( [trial,trials] )
			_pair()
