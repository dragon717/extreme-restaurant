extends "res://scripts/ui/crew_select.gd"
## A pick is a preview until the player adds it. The five-person lock and saved
## groups use the same roster validation as nightly staffing.
const ART := {"kilnkeeper":"Brand","ovenhand":"Pantheon","ferrier":"Sivir","riverclaw":"Scuttler","mosskeeper":"Gromp","hearthling":"Annie"}
var chapter_caption := ""
var inspected := ""
var squad: Array[Button] = []
var portrait_motion: Tween
var catalog_ids: Array = []
var filtered: Array = []
var page_index := 0
var show_model := false
var model_frames: SpriteFrames
var model_time := 0.
var open_formations := false
const Art = preload("res://scripts/visuals/hero_art.gd")
const PAGE_SIZE := 12

func _ready() -> void:
	theme = Style.list_theme()
	%Portrait.material = %Portrait.material.duplicate()
	%Portrait.resized.connect(_fit_portrait)
	_fit_portrait()
	%Chapter.text = chapter_caption
	for i in range(Roster.LIMIT):
		var slot := Style.button("—")
		slot.custom_minimum_size = Vector2(57,53)
		slot.expand_icon = true
		slot.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Style.quiet_button(slot)
		slot.pressed.connect(_inspect_slot.bind(i))
		%Squad.add_child(slot)
		squad.append(slot)
	super()
	if management_only:
		catalog_ids = profile.unlocked.duplicate()
		for id in Roster.PROFILES:
			if id not in catalog_ids: catalog_ids.append(id)
	%Chapter.text = tr("符文之地") if management_only else chapter_caption
	%Title.text = tr("英雄酒馆") if management_only else tr("选择本局英雄")
	%Confirm.visible = true
	%StageTools.visible = management_only
	%TavernTabs.visible = management_only
	%EditGroups.visible = not management_only
	%BrowseTab.pressed.connect(func(): _show_groups(false))
	%FormationTab.pressed.connect(func(): _show_groups(true))
	%ChooseMembers.pressed.connect(func(): _show_groups(false))
	%BrowseTab.set_pressed_no_signal(true)
	%HelperButton.visible = not management_only
	%EditGroups.text = tr("我的编队") if management_only else tr("套用编队")
	%SquadLabel.text = tr("我的编队") if management_only else tr("当班阵容")
	%Search.text_changed.connect(_filter)
	%Previous.pressed.connect(func(): page_index-=1; _page())
	%Next.pressed.connect(func(): page_index+=1; _page())
	%Skin.item_selected.connect(_skin)
	%StageMode.pressed.connect(func():
		show_model=not show_model
		_inspect(inspected)
	)
	%SaveGroup.get_parent().visible = management_only
	resized.connect(_fit_page)
	_fit_page()
	_filter("")
	if not TranslationServer.get_locale().begins_with("en"):
		var serif := preload("res://assets/fonts/title_serif.tres")
		%Title.add_theme_font_override("font",serif)
		%HeroName.add_theme_font_override("font",serif)

	%Confirm.text = tr("保存编队") if management_only else tr("锁定阵容")
	%Pick.pressed.connect(func():
		if management_only and not inspected in profile.unlocked:
			var error: String = profile.recruit(inspected)
			_status(tr("开局时可选择这位英雄") if error.is_empty() else error,not error.is_empty())
			_update_cards()
		else: _toggle(inspected)
	)
	Style.quiet_button(%Pick,true)
	%Position.pressed.connect(func(): _swap_role(inspected))
	%EditGroups.pressed.connect(func(): _show_groups(not %GroupDrawer.visible))
	%HelperButton.pressed.connect(func():
		var show_helper: bool = not %HelperMount.visible
		_show_groups(false)
		%HelperMount.visible=show_helper
		%PoolScroll.visible=not show_helper
		%PoolLabel.visible=not show_helper
		if show_helper: helper_controls.kind.grab_focus()
		else: %HelperButton.grab_focus()
	)
	%HelperMount.add_theme_stylebox_override("panel",Style.art_plate())
	%Backing.add_theme_stylebox_override("panel",Style.art_plate())
	%GroupDrawer.hide()
	if management_only: _inspect("ferrier")
	elif not cards.is_empty(): _inspect(str(cards.keys()[0]))
	if open_formations: _show_groups(true)
	elif cards.has(inspected): cards[inspected].pick.grab_focus()

func _show_groups(opened: bool) -> void:
	%BrowseTab.set_pressed_no_signal(not opened)
	%FormationTab.set_pressed_no_signal(opened)
	%Search.visible=not opened
	%Pages.visible=not opened and filtered.size()>PAGE_SIZE
	%HelperMount.hide()
	%GroupDrawer.visible = opened
	%PoolScroll.visible = not opened
	%PoolLabel.visible = not opened
	if opened: %GroupList.grab_focus()
	elif management_only: %BrowseTab.grab_focus()
	else: %EditGroups.grab_focus()

func _apply_group() -> void:
	super()
	_show_groups(false)

func _clear_selection() -> void:
	_show_groups(false)
	super()

func _fit_portrait() -> void:
	%Portrait.material.set_shader_parameter("panel_size",%Portrait.size)

func _icon_for(id: String) -> Texture2D:
	if not ART.has(id): return load(Roster.PROFILES[id].portrait_icon)
	var name_key: String = ART[id]
	if name_key in ["Scuttler","Gromp"]: return load(Roster.PROFILES[id].badge)
	return load("res://assets/draft/%s-square.webp" % name_key)

func _add_candidate(id: String) -> void:
	catalog_ids.append(id)

func _filter(query: String) -> void:
	page_index=0
	var term:=query.strip_edges().to_lower()
	filtered=catalog_ids.filter(func(id):
		var hero: Dictionary=Roster.PROFILES[id]
		return term.is_empty() or term in ("%s %s %s %s %s"%[hero.name,hero.title,tr(hero.name),tr(hero.title),hero.get("asset","")]).to_lower()
	)
	_page()
	if not filtered.is_empty() and not inspected in filtered: _inspect(filtered[0])

func _page() -> void:
	var last:=maxi(0,ceili(filtered.size()/float(PAGE_SIZE))-1)
	page_index=clampi(page_index,0,last)
	for child in %Pool.get_children():
		%Pool.remove_child(child)
		child.queue_free()
	cards.clear()
	for id in filtered.slice(page_index*PAGE_SIZE,(page_index+1)*PAGE_SIZE): _tile(id)
	%PageNumber.text="%d / %d"%[page_index+1,last+1]
	%Previous.disabled=page_index==0
	%Next.disabled=page_index>=last
	%Pages.visible=last>0
	_update_cards()
	if filtered.is_empty():
		%Pick.disabled=true
		_status(tr("没有匹配的英雄"))
	else: _status("")

func _tile(id: String) -> void:
	var tile := VBoxContainer.new()
	tile.add_theme_constant_override("separation",0)
	%Pool.add_child(tile)
	var button := Style.button("")
	button.custom_minimum_size = Vector2(75,65)
	Style.quiet_button(button)
	var portrait := TextureRect.new()
	portrait.texture = _icon_for(id)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.offset_left = 2
	portrait.offset_top = 4
	portrait.offset_right = -2
	portrait.offset_bottom = -4
	button.accessibility_name = tr(Roster.PROFILES[id].name)
	button.focus_entered.connect(_inspect.bind(id))
	button.pressed.connect(_inspect.bind(id))
	tile.add_child(button)
	var legend := Style.text(tr(Roster.PROFILES[id].name),14,Style.INK)
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.add_child(legend)
	cards[id] = {"pick":button,"caption":legend}

func _inspect_slot(index: int) -> void:
	if index < lineup.size(): _inspect(str(lineup[index].id))

func _inspect(id: String) -> void:
	if not Roster.PROFILES.has(id): return
	var changed := inspected != id
	inspected = id
	var staff: Dictionary = Roster.PROFILES[id]
	%HeroTitle.text = tr(staff.title) if not staff.title.is_empty() else tr("野怪")
	%HeroName.text = tr(staff.name)
	%SkillIcon.texture = load(staff.badge)
	%Skill.text = tr(staff.skill)
	%Description.text = tr(staff.copy)
	var is_beast: bool = id in ["riverclaw","mosskeeper"]
	var appearance:=Roster.artwork(id)
	%Portrait.texture=null
	%Portrait.material.set_shader_parameter("figure_mode",show_model)
	_fit_page()
	model_frames=null
	%Skin.clear()
	%Skin.add_item(tr("经典皮肤"))
	if id=="ferrier": %Skin.add_item(tr("送披萨的小姐姐 希维尔"))
	%Skin.select(1 if appearance==Roster.PIZZA else 0)
	%Skin.disabled=%Skin.item_count==1
	%StageMode.text=tr("查看立绘") if show_model else tr("查看全身形象")
	%Portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if show_model or is_beast else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if show_model:
		if is_beast:
			_model_ready(load("res://assets/crew/%s.tres"%ART[id]),id,appearance)
		else: Art.frames_for(appearance,_model_ready.bind(id,appearance))
	elif is_beast:
		%Portrait.texture=load("res://assets/draft/%s-portrait.webp"%ART[id])
	else:
		Art.image_for(appearance,"portrait",_show_portrait.bind(id,appearance))
	if changed:
		if portrait_motion != null: portrait_motion.kill()
		%Portrait.modulate.a = .45
		portrait_motion = create_tween()
		portrait_motion.tween_property(%Portrait,"modulate:a",1.,.20)
	_update_cards()

func _update_cards() -> void:
	for i in range(squad.size()):
		var slot := squad[i]
		slot.disabled = i >= lineup.size()
		slot.icon = null if slot.disabled else _icon_for(lineup[i].id)
		slot.text = "—" if slot.disabled else ""
		slot.tooltip_text = "" if slot.disabled else tr(Roster.PROFILES[lineup[i].id].name)
	for id in cards:
		var selected := _index(id) >= 0
		cards[id].caption.text = ("✓ " if selected else "") + tr(Roster.PROFILES[id].name)
		cards[id].caption.modulate = Style.GOLD if id == inspected else Color.WHITE
		cards[id].pick.modulate = Color.WHITE if id == inspected or selected else Color(.79,.84,.89)
	if inspected.is_empty(): return
	if management_only and not inspected in profile.unlocked:
		%Pick.text=tr("招募到可调用池")
		%Pick.disabled=false
		%Position.hide()
		return
	var index := _index(inspected)
	var staff: Dictionary = Roster.PROFILES[inspected]
	if management_only:
		%Pick.text = tr("移出编队") if index >= 0 else tr("加入编队")
	else:
		%Pick.text = tr("移出阵容") if index >= 0 else tr("加入阵容")
	%Pick.disabled = index < 0 and lineup.size() >= Roster.LIMIT
	%Position.visible = staff.roles.size() > 1 and index >= 0
	if %Position.visible: %Position.text = (tr("厨师") if lineup[index].role == "chef" else tr("服务员")) + " ↔"

func _input(event: InputEvent) -> void:
	if (%GroupDrawer.visible or %HelperMount.visible) and event.is_action_pressed("ui_cancel"):
		_show_groups(false)
		get_viewport().set_input_as_handled()

func _show_portrait(texture: Texture2D, id: String, look: String) -> void:
	if inspected==id and not show_model and Roster.artwork(id)==look and texture!=null: %Portrait.texture=texture

func _model_ready(frames: SpriteFrames, id: String, look: String) -> void:
	if inspected!=id or not show_model or Roster.artwork(id)!=look or frames==null: return
	model_frames=frames
	model_time=0.
	%Portrait.texture=frames.get_frame_texture("idle",0)

func _process(delta: float) -> void:
	if model_frames==null or not show_model or not is_visible_in_tree(): return
	model_time+=delta
	var frame:=floori(model_time*3.)%model_frames.get_frame_count("idle")
	%Portrait.texture=model_frames.get_frame_texture("idle",frame)

func _skin(index: int) -> void:
	if inspected!="ferrier":return
	var error: String=profile.choose_skin(inspected,Roster.PIZZA if index==1 else "Sivir")
	_status(tr("皮肤已保存") if error.is_empty() else error,not error.is_empty())
	_inspect(inspected)

func _confirm() -> void:
	if management_only:
		_show_groups(true)
		%GroupName.grab_focus()
	else: super()

func _region(control: Control, left: float, top: float, right: float, bottom: float) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control.anchor_left=left
	control.anchor_right=right
	control.anchor_top=top
	control.anchor_bottom=bottom
	control.offset_left=0.
	control.offset_right=0.
	control.offset_top=0.
	control.offset_bottom=0.

func _fit_page() -> void:
	var compact:=size.x<680.
	_region($Page/Backdrop,0.,0.,1.,1.)
	var right_start := .045 if compact else .59
	var right_end := .96 if compact else .971
	_region(%Left,right_start,.39 if compact else .037,right_end,.78)
	_region(%Portrait,0.,.025 if show_model else 0.,1. if compact else .605,
		(.36 if compact else .55) if show_model else (.39 if compact else .805))
	_region(%HeroInfo,.042,0. if compact else .42,.96 if compact else .54,.38 if compact else .775)
	_region($Page/Footer,.046,.795,.955,.90)
	var viewport_height := maxf(300.,size.y)
	_region(%GroupTools,.046,1.-64./viewport_height,.955,1.-16./viewport_height)
	_region(%GroupDrawer,right_start,.49 if compact else .37,right_end,.77)
	_region(%HelperMount,right_start,.49 if compact else .37,right_end,.77)
	%Confirm.custom_minimum_size.x=94 if compact else 145
	%HelperButton.custom_minimum_size.x=65 if compact else 84
	%Skills.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	%Description.visible=not compact
	%Title.add_theme_font_size_override("font_size",23 if compact else 36)
	%HeroName.add_theme_font_size_override("font_size",25 if compact else 39)
	%Pool.columns=clampi(floori(maxf(210.,size.x*(.91 if compact else .38))/85.),2,6)
