extends SceneTree

const Roster=preload("res://scripts/core/crew_roster.gd")
var passed:=0
var failed:=0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	if ok: passed+=1
	else:
		failed+=1
		push_error(message)
func settle() -> void:
	for i in 4: await process_frame
func run() -> void:
	if not "--ui-test" in OS.get_cmdline_user_args():quit(1);return
	var title=load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	await settle()
	title.get_node("Menu/CanyonHub/Places/heroes").pressed.emit()
	var hall=title.place_layer.find_child("HeroTavern",true,false)
	check(hall.management_only and hall.get_node("%TavernTabs").visible,"酒馆直接进入全屏 BP 和编队页签")
	check(hall.get_node("%Portrait").get_global_rect().get_center().x<hall.get_node("%Pool").get_global_rect().get_center().x,"左侧立绘、右侧英雄头像")
	hall.get_node("%Search").text_changed.emit("希维尔")
	hall._inspect("ferrier")
	hall.get_node("%Skin").item_selected.emit(1)
	hall.get_node("%StageMode").pressed.emit()
	check(hall.model_frames.get_meta("hero_asset","")=="SivirPizza" and hall.lineup.is_empty(),"自由浏览和换装不会改变编队，展示披萨全身图")
	hall.get_node("%StageMode").pressed.emit()
	for id in Roster.STARTERS:
		hall.get_node("%Search").text_changed.emit(str(Roster.PROFILES[id].name))
		hall.cards[id].pick.pressed.emit()
		hall.get_node("%Pick").pressed.emit()
	hall.get_node("%FormationTab").pressed.emit()
	var group_name := "峡谷夜班 %d"%Time.get_ticks_usec()
	hall.get_node("%GroupName").text=group_name
	hall.get_node("%SaveGroup").pressed.emit()
	var index: int=hall.get_node("%GroupList").selected
	check(index>0 and hall.profile.groups[index-1].name==group_name,"在酒馆创建并保存命名五人组")
	hall.get_node("%GroupName").text=group_name+"Ⅱ"
	hall.get_node("%SaveGroup").pressed.emit()
	check(hall.profile.groups[index-1].name==group_name+"Ⅱ","同一编队支持改名")
	hall.get_node("%Cancel").pressed.emit()
	title.get_node("Menu/CanyonHub/Places/tavern").pressed.emit()
	await title.get_node("Menu/CanyonHub").at_door
	title.register.get_node("%NewRun").pressed.emit()
	var draft=title.crew_layer.find_child("OpeningDraft",true,false)
	check(not draft.management_only and draft.lineup.is_empty(),"新局仍需确认本局人选")
	draft.get_node("%EditGroups").pressed.emit()
	draft.get_node("%GroupList").select(index)
	draft.get_node("%Apply").pressed.emit()
	check(draft.lineup.size()==5 and not draft.get_node("%Confirm").disabled and not draft.get_node("%SaveGroup").is_visible_in_tree(),"开局可以套用已改名的编队再锁定")
	title.queue_free()
	await create_timer(.5).timeout
	print("HERO TAVERN BP ",passed," passed / ",failed," failed");quit(1 if failed else 0)
