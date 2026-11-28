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
func verify_pool(hall) -> void:
	var scroll: ScrollContainer = hall.get_node("%PoolScroll")
	var pool: GridContainer = hall.get_node("%Pool")
	var first: Button = hall.cards[hall.filtered[0]].pick
	var fifth: Button = hall.cards[hall.filtered[4*pool.columns]].pick
	var exposed := scroll.get_global_rect().end.y - fifth.global_position.y
	check(absf(exposed - fifth.size.y*.5) <= 1., "初次打开露出第五行半张头像")
	check(scroll.get_v_scroll_bar().visible and not scroll.get_h_scroll_bar().visible, "候选名单只有纵向滚动条")
	for i in hall.squad.size():
		var slot: Button = hall.squad[i]
		check(slot.text == str(i+1) and slot.icon == null and slot.size.is_equal_approx(hall.cards[hall.filtered[0]].portrait.size), "方形空位显示席位号")
	var source: Button = hall.cards["kilnkeeper"].pick
	var target: Button = hall.squad[1]
	var payload = source._payload()
	check(target._can_drop_data(Vector2.ZERO,payload), "第二个厨师位接受已解锁厨师")
	target._drop_data(Vector2.ZERO,payload)
	check(hall.seat_ids == ["","kilnkeeper","","","",""] and hall.lineup.size()==1,"直接落在第二个厨师位，第一席仍然空着")
	hall.assign_seat("ovenhand",0)
	hall.assign_seat("kilnkeeper",0)
	check(hall.seat_ids[0]=="kilnkeeper" and hall.seat_ids[1]=="ovenhand","拖到已有队员的席位时交换")
	check(not hall.can_place_in("ferrier",1),"服务员不能放进厨师位")
	hall.assign_seat("ovenhand",3)
	hall.assign_seat("ferrier",3)
	check(hall.lineup.size()==2 and hall.lineup[1].id=="ferrier","从候选替换单个席位")
	hall.assign_seat("riverclaw",4)
	var trait_button: Button = hall.bonds.badges[1]
	check(trait_button.accessibility_name.contains("2/2") and trait_button.get_index()<hall.bonds.badges[0].get_index(),"已激活的河道羁绊排在部分到岗的炉火羁绊前")
	trait_button.mouse_entered.emit()
	check(hall.bonds.detail.find_children("*","TextureRect",true,false).size() >= 3,"悬停详情显示两位成员的头像和羁绊徽记")
	trait_button.pressed.emit()
	check(hall.bonds.pinned,"触屏或确认键固定羁绊详情")
	hall.bonds._close()
	hall._toggle("riverclaw")
	hall._toggle("ferrier")
	hall._toggle("kilnkeeper")
	first.grab_focus()
	for i in 6:
		for down in [true,false]:
			var joy := InputEventJoypadButton.new()
			joy.button_index = JOY_BUTTON_DPAD_DOWN
			joy.pressed = down
			root.push_input(joy,true)
		await process_frame
	check(scroll.scroll_vertical > 0 and hall.filtered.find(hall.inspected) >= pool.columns*4, "手柄跨行并带动滚动")
	for role in ["chef","waiter"]:
		hall.get_node("%Roles/"+("Chef" if role=="chef" else "Waiter")).pressed.emit()
		var expected := Roster.PROFILES.values().filter(func(hero):return role in hero.roles).size()
		check(hall.filtered.size()==expected and hall.filtered.has("ovenhand") and scroll.scroll_vertical==0, "按可任岗位筛选并回到首行")
	var search: LineEdit = hall.get_node("%Search")
	search.text = "Pantheon"
	search.text_changed.emit(search.text)
	check(hall.filtered == ["ovenhand"], "岗位与英文搜索可以组合")
	hall.get_node("%Pick").pressed.emit()
	check(hall.lineup == [{"id":"ovenhand","role":"waiter"}], "双岗英雄按当前岗位入队")
	hall.get_node("%Pick").pressed.emit()
	search.text = "no champion matches this"
	search.text_changed.emit(search.text)
	check(hall.filtered.is_empty() and hall.get_node("%Pick").disabled, "无结果时无法误选旧预览")
	search.clear()
	hall.get_node("%Roles/All").pressed.emit()
	await settle()
	# Grid and scroll containers settle in separate layout passes after a filter.
	var deadline := Time.get_ticks_msec() + 1500
	var rows := ceili(hall.filtered.size()/float(pool.columns))
	var content_height: float = rows*hall.tile_height + (rows-1)*hall.ROW_GAP
	while scroll.get_v_scroll_bar().max_value < content_height and Time.get_ticks_msec() < deadline:
		await process_frame
	scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
	await settle()
	var last: Dictionary = hall.cards[hall.filtered.back()]
	check(scroll.get_global_rect().encloses(last.pick.get_global_rect()) and last.portrait.texture != null,"末行完整可见并已加载头像")
	scroll.scroll_vertical = 0

func run() -> void:
	if not "--ui-test" in OS.get_cmdline_user_args():quit(1);return
	var title=load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	await settle()
	title.get_node("Menu/CanyonHub/Places/heroes").pressed.emit()
	var hall=title.place_layer.find_child("HeroTavern",true,false)
	await settle()
	await verify_pool(hall)
	check(hall.management_only and hall.get_node("%TavernTabs").visible,"酒馆直接进入全屏 BP 和编队页签")
	check(hall.get_node("%Portrait").get_global_rect().get_center().x<hall.get_node("%Pool").get_global_rect().get_center().x,"左侧立绘、右侧英雄头像")
	hall.get_node("%Search").text_changed.emit("希维尔")
	hall._inspect("ferrier")
	hall.get_node("%Skin").item_selected.emit(1)
	hall.get_node("%StageMode").pressed.emit()
	await settle()
	check(is_instance_valid(hall.showcase) and hall.showcase.appearance=="SivirPizza" and hall.showcase.animation.is_playing() and hall.lineup.is_empty(),"自由浏览和换装不会改变编队，展示披萨全身图")
	hall.get_node("%StageMode").pressed.emit()
	for id in Roster.STARTERS:
		hall.get_node("%Search").text_changed.emit(str(Roster.PROFILES[id].name))
		hall.cards[id].pick.pressed.emit()
		hall.get_node("%Pick").pressed.emit()
	hall.get_node("%FormationTab").pressed.emit()
	var group_name := "峡谷夜班 %d"%Time.get_ticks_usec()
	var saved_rows: int = hall.profile.groups.size()
	check(hall.get_node("%GroupList") is VBoxContainer and hall.get_node("%GroupList").get_child_count()==saved_rows,"已保存编队各占一行")
	check(hall.get_node("%DraftRow").visible and hall.get_node("%DraftRow").get_theme_stylebox("normal") is StyleBoxEmpty,"新编队未保存时无边框")
	hall.get_node("%GroupName").text=group_name
	hall.get_node("%SaveGroup").pressed.emit()
	var index: int=hall.editing_group
	check(index>=0 and hall.profile.groups[index].name==group_name,"在酒馆创建并保存命名五人组")
	hall.get_node("%GroupName").text=group_name+"Ⅱ"
	hall.get_node("%SaveGroup").pressed.emit()
	check(hall.profile.groups[index].name==group_name+"Ⅱ","同一编队支持改名")
	hall.get_node("%NewGroup").pressed.emit()
	hall.get_node("%GroupName").text="新草稿"
	hall.get_node("%GroupName").text_changed.emit("新草稿")
	hall.get_node("%GroupList").get_child(index).pressed.emit()
	check(hall.lineup.size()==5 and hall.get_node("%DraftRow").visible and hall.profile.groups.size()==saved_rows+1,"点一行即载入，另一个未保存草稿仍在")
	hall.get_node("%DraftRow").pressed.emit()
	check(hall.get_node("%GroupName").text=="新草稿" and hall.lineup.is_empty(),"可回到未保存草稿继续编辑")
	hall.get_node("%Cancel").pressed.emit()
	title.get_node("Menu/CanyonHub/Places/tavern").pressed.emit()
	await title.get_node("Menu/CanyonHub").at_door
	title.register.get_node("%NewRun").pressed.emit()
	var draft=title.crew_layer.find_child("OpeningDraft",true,false)
	check(not draft.management_only and draft.lineup.is_empty(),"新局仍需确认本局人选")
	draft.get_node("%EditGroups").pressed.emit()
	draft.get_node("%GroupList").get_child(index).pressed.emit()
	check(draft.lineup.size()==5 and not draft.get_node("%Confirm").disabled and not draft.get_node("%SaveGroup").is_visible_in_tree(),"开局可以套用已改名的编队再锁定")
	title.queue_free()
	await create_timer(.5).timeout
	print("HERO TAVERN BP ",passed," passed / ",failed," failed");quit(1 if failed else 0)
