extends SceneTree
const Game=preload("res://scenes/main.tscn")
const Sim=preload("res://scripts/core/simulation.gd")
const Store=preload("res://scripts/core/save_store.gd")
const Prefs=preload("res://scripts/core/game_preferences.gd")
const Plan=preload("res://scripts/visuals/canyon_plan.gd")
var failures:=0
func check(ok:bool,label:String):
	if not ok:failures+=1;push_error(label)
func _initialize():run.call_deferred()
func settle(count:=5):
	for i in count:await process_frame
func run():
	if not "--ui-test" in OS.get_cmdline_user_args():quit(1);return
	var game=Game.instantiate()
	game.save_path=Store.default_path("preferences_test",true)
	game.tutorial_path=Store.default_path("preferences_test_tour",true)
	Store.write_checkpoint(Sim.new().export_state(),game.save_path)
	Store.write_checkpoint({"mode":"ask","seen":{}},game.tutorial_path)
	root.add_child(game)
	await settle()
	var b=game.guide.bubble
	check(b.get_global_rect().end.y-b.actions.get_global_rect().end.y<24.,"首开导览按实际内容收底")
	game.guide.skip()
	game._show_plot_confirmation("purchase_annex")
	var unlock=game.modal_frame.find_child("ConfirmLandUnlock",true,false)
	check(unlock.disabled and unlock.text==tr("未达解锁条件"),"未满足开放日的地块显示锁定原因")
	game._close_modal()
	game._show_settings()
	var settings=game.modal_layer
	check(settings.find_child("Sections",true,false).get_tab_count()==3,"三类设置")
	var blur=settings.find_child("PauseOnBlur",true,false)
	var automatic=settings.find_child("AutoUltimate",true,false)
	var enhanced := settings.find_child("EnhancedLighting",true,false) as CheckButton
	check(enhanced != null and enhanced.button_pressed == Prefs.enhanced_lighting,"设置显示当前光影选项")
	enhanced.set_pressed_no_signal(false)
	enhanced.toggled.emit(false)
	await settle()
	var stage = game.world.district_3d
	check(not Prefs.enhanced_lighting,"关闭增强光影写入偏好")
	if stage != null:
		check(not stage.environment.glow_enabled and not stage.atmosphere.air.visible and not stage.atmosphere.water.visible,"近景立即停用增强光晕、水和云雾")
	enhanced.set_pressed_no_signal(true)
	enhanced.toggled.emit(true)
	await settle()
	if stage != null:
		check(stage.environment.glow_enabled and stage.atmosphere.air.visible and stage.atmosphere.water.visible,"在相同时间立即恢复增强光影")
	blur.toggled.emit(false)
	automatic.toggled.emit(true)
	check(not Prefs.pause_on_blur and Prefs.auto_ultimate,"两个偏好独立切换")
	game._show_key_settings()
	var devices=game.modal_frame.find_children("*","TabContainer",true,false)[0]
	devices.current_tab=1
	await settle()
	for line in devices.get_child(1).find_children("*","Label",true,false):
		check(line.size.x>150.,"手柄说明获得整行剩余宽度")
	game._close_modal()
	game._open_day()
	game._on_focus_lost()
	check(not game.sim.paused,"关闭失焦暂停后营业继续")
	Prefs.pause_on_blur=true
	game._on_focus_lost()
	check(game.sim.paused,"恢复失焦暂停后停住时钟")
	Prefs.auto_ultimate=false
	if game.world.district_3d!=null:
		var board=game.world
		for place in ["gallery","dock","freight"]:
			board.enter_feature(Plan.landmark(place),2.1)
			for frame in 70:
				await process_frame
				var unit:float=board._unit()
				var view_rect:=Rect2(-board._origin()/unit,board.size/unit)
				check(Plan.bounds().grow(.02).encloses(view_rect),"聚焦时镜头四角仍在地图内")
			board.end_feature()
			await create_timer(.62).timeout
	game.queue_free()
	await create_timer(.7).timeout
	print("Settings, first visit and camera failures: ",failures)
	quit(1 if failures else 0)
