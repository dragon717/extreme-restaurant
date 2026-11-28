extends "res://scripts/ui/crew_select.gd"
## A pick is a preview until the player adds it. The five-person lock and saved
## groups use the same roster validation as nightly staffing.
const ART := {"kilnkeeper":"Brand","ovenhand":"Pantheon","ferrier":"Sivir","riverclaw":"Scuttler","mosskeeper":"Gromp","hearthling":"Annie"}
var chapter_caption := ""
var inspected := ""
const RosterButton = preload("res://scripts/ui/roster_drag_button.gd")
var squad: Array[Button] = []
var seat_ids: Array[String] = []
const SEAT_ROLES := ["chef","chef","waiter","waiter","waiter","waiter"]
var role_gap := Control.new()
var party_total := Label.new()
var avatar_side := 72
const Inputs = preload("res://scripts/ui/input_surface.gd")
var portrait_motion: Tween
var catalog_ids: Array = []
var filtered: Array = []
var role_filter := ""
var tile_height := 78
var portraits_pending := false
var fit_pending := false
const ROLES := ["", "chef", "waiter"]
const ROW_GAP := 7
const VISIBLE_ROWS := 4.5
var show_model := false
var showcase: SubViewport
const Showcase = preload("res://scripts/visuals/hero_showcase.gd")
var open_formations := false
const Art = preload("res://scripts/visuals/hero_art.gd")


func _ready() -> void:
	theme = Style.list_theme()
	%Portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	%Portrait.material = %Portrait.material.duplicate()
	%Portrait.resized.connect(_fit_portrait)
	_fit_portrait()
	%Chapter.text = chapter_caption
	var header := HBoxContainer.new()
	%Lineup.add_child(header)
	%Lineup.move_child(header,0)
	%SquadLabel.reparent(header,false)
	%SquadLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(Icon.make("crowd",Style.GREEN,18))
	header.add_child(party_total)
	%Squad.add_theme_constant_override("separation",0)
	var rows := {}
	for role in ["chef","waiter"]:
		if role == "waiter": %Squad.add_child(role_gap)
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation",3)
		%Squad.add_child(group)
		var label := Style.text(tr("厨师") if role=="chef" else tr("服务员"),14,Style.GOLD)
		group.add_child(label)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",4)
		group.add_child(row)
		rows[role] = row
	for i in SEAT_ROLES.size():
		var slot := RosterButton.new()
		slot.draft = self
		slot.seat = i
		slot.text = str(i+1)
		slot.custom_minimum_size = Vector2.ONE*avatar_side
		slot.expand_icon = true
		slot.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for state in ["normal","hover","pressed","disabled"]:
			slot.add_theme_stylebox_override(state,Style.standard_a(.82 if state=="disabled" else 1.,5,5))
		slot.add_theme_font_size_override("font_size",19)
		slot.add_theme_color_override("font_disabled_color",Style.GOLD)
		slot.pressed.connect(_inspect_slot.bind(i))
		rows[SEAT_ROLES[i]].add_child(slot)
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
	Style.standard_a_tab(%BrowseTab)
	Style.standard_a_tab(%FormationTab)
	%BrowseTab.set_pressed_no_signal(true)
	%HelperButton.visible = not management_only
	%EditGroups.text = tr("我的编队") if management_only else tr("套用编队")
	%SquadLabel.text = tr("我的编队") if management_only else tr("当班阵容")
	%Search.text_changed.connect(_filter)
	var role_group := ButtonGroup.new()
	for i in ROLES.size():
		var tab := %Roles.get_child(i+1) as Button
		tab.button_group = role_group
		tab.pressed.connect(_select_role.bind(ROLES[i]))
		Style.standard_a_tab(tab)
	%Roles.get_child(1).set_pressed_no_signal(true)
	var bar := %PoolScroll.get_v_scroll_bar() as VScrollBar
	bar.custom_minimum_size.x = 12
	bar.add_theme_stylebox_override("scroll", Style.surface(Style.MUTED,2))
	for state in ["grabber","grabber_pressed","grabber_highlight"]:
		bar.add_theme_stylebox_override(state, Style.standard_a(.95,2,4))
	bar.value_changed.connect(func(_value: float): _queue_portraits())
	%PoolScroll.resized.connect(_queue_portraits)
	%Pool.minimum_size_changed.connect(_sync_pool_extent)
	%Page.resized.connect(_fit_page)
	for block in [%Heading,%HeroInfo,%Footer,%Lineup,%Roles,%Search]:
		block.minimum_size_changed.connect(_schedule_fit)

	%Skin.item_selected.connect(_skin)
	%StageMode.pressed.connect(func():
		show_model=not show_model
		_inspect(inspected,true)
	)
	%SaveGroup.get_parent().visible = management_only
	resized.connect(_fit_page)
	var surface := get_node_or_null("/root/InputSurface")
	if surface: surface.safe_area_changed.connect(_schedule_fit)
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
		else: _toggle(inspected, role_filter)
	)
	Style.accent_button(%Pick)
	%Pick.icon = Icon.texture_for("crowd")
	%Pick.add_theme_constant_override("icon_max_width",22)
	%Pick.add_theme_font_size_override("font_size",19)
	Style.close_button(%Cancel)
	%Position.pressed.connect(func(): _swap_role(inspected))
	%EditGroups.pressed.connect(func(): _show_groups(not %GroupDrawer.visible))
	%HelperButton.pressed.connect(func():
		var show_helper: bool = not %HelperMount.visible
		_show_groups(false)
		%HelperMount.visible=show_helper
		_show_pool(not show_helper)
		if show_helper: helper_controls.kind.grab_focus()
		else: %HelperButton.grab_focus()
	)
	%HelperMount.add_theme_stylebox_override("panel",Style.art_plate())
	%Backing.add_theme_stylebox_override("panel",Style.inset(5,5))
	%GroupDrawer.hide()
	if management_only: _inspect("ferrier")
	elif not cards.is_empty(): _inspect(str(cards.keys()[0]))
	if open_formations: _show_groups(true)
	elif cards.has(inspected): cards[inspected].pick.grab_focus()

func _show_groups(opened: bool) -> void:
	%BrowseTab.set_pressed_no_signal(not opened)
	%FormationTab.set_pressed_no_signal(opened)
	%HelperMount.hide()
	%GroupDrawer.visible = opened
	%Clear.visible = not management_only
	%Confirm.visible = not (management_only and opened)
	_show_pool(not opened)
	if opened:
		if %GroupList.get_child_count()>0: %GroupList.get_child(maxi(0,editing_group)).grab_focus()
		elif management_only: %GroupName.grab_focus()
		else: %Clear.grab_focus()
	elif management_only: %BrowseTab.grab_focus()
	else: %EditGroups.grab_focus()

func _show_pool(opened: bool) -> void:
	%Roles.visible = opened
	%Search.visible = opened
	%PoolScroll.visible = opened
	if opened: _queue_portraits()

func _apply_group(index: int) -> void:
	super(index)
	if not management_only: _show_groups(false)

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

func _select_role(role: String) -> void:
	role_filter = role
	_filter(%Search.text)

func _filter(query: String) -> void:
	var term := query.strip_edges().to_lower()
	filtered.clear()
	for id: String in catalog_ids:
		var hero: Dictionary = Roster.PROFILES[id]
		var matches: bool = role_filter.is_empty() or role_filter in hero.roles
		if matches and not term.is_empty():
			var names := "%s %s %s %s %s" % [hero.name,hero.title,tr(hero.name),tr(hero.title),hero.get("asset","")]
			matches = term in names.to_lower()
		if matches:
			filtered.append(id)
			if not cards.has(id): _tile(id)
		if cards.has(id): cards[id].pick.visible = matches
	%PoolScroll.scroll_vertical = 0
	if filtered.is_empty():
		%Pick.disabled = true
		%Position.hide()
		_status(tr("没有匹配的英雄"))
	else:
		_status("")
		if not inspected in filtered: _inspect(filtered[0])
		else: _update_cards()
	_sync_pool_extent.call_deferred()

func _tile(id: String) -> void:
	var button := RosterButton.new()
	button.draft = self
	button.candidate = id
	Style.quiet_button(button)
	button.custom_minimum_size = Vector2(avatar_side,tile_height)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.accessibility_name = tr(Roster.PROFILES[id].name)
	button.tooltip_text = button.accessibility_name
	%Pool.add_child(button)
	var portrait := TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_size_avatar(portrait)
	var legend := Style.text(button.accessibility_name,14,Style.INK)
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(legend)
	legend.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	legend.offset_top = -22
	legend.offset_bottom = 0
	button.focus_entered.connect(func():
		if preload("res://scripts/ui/input_surface.gd").mode != "touch": _inspect(id)
	)
	button.pressed.connect(_inspect.bind(id))
	cards[id] = {"pick":button,"caption":legend,"portrait":portrait}

func _sync_pool_extent() -> void:
	# The window remains four and a half rows tall when filtering changes the
	# content height. Refresh the scroll container's child extent before sorting.
	%PoolScroll.get_minimum_size()
	%PoolScroll.queue_sort()
	_queue_portraits()

func _queue_portraits() -> void:
	if portraits_pending: return
	portraits_pending = true
	_load_visible_portraits.call_deferred()

func _load_visible_portraits() -> void:
	portraits_pending = false
	if not is_inside_tree() or not %PoolScroll.is_visible_in_tree(): return
	var pitch := float(tile_height + ROW_GAP)
	var columns: int = %Pool.columns
	var first := maxi(0,floori(%PoolScroll.scroll_vertical / pitch)-1)*columns
	var end := mini(filtered.size(),(ceili((%PoolScroll.scroll_vertical + %PoolScroll.size.y)/pitch)+1)*columns)
	for i in range(first,end):
		var id: String = filtered[i]
		var portrait: TextureRect = cards[id].portrait
		if portrait.texture == null: portrait.texture = _icon_for(id)

func _size_avatar(portrait: TextureRect) -> void:
	portrait.offset_left = -avatar_side*.5
	portrait.offset_right = avatar_side*.5
	portrait.offset_top = 2
	portrait.offset_bottom = 2 + avatar_side

func _sync_seat_ids() -> void:
	var current := seat_ids.filter(func(id):return not id.is_empty())
	var assigned := lineup.map(func(entry):return entry.id)
	if seat_ids.size() == SEAT_ROLES.size() and current == assigned:
		var aligned := true
		for entry in lineup:
			if SEAT_ROLES[seat_ids.find(entry.id)] != entry.role: aligned = false
		if aligned: return
	seat_ids.resize(SEAT_ROLES.size())
	seat_ids.fill("")
	for entry in lineup:
		var i := _vacancy(entry.role)
		if i >= 0: seat_ids[i] = entry.id

func _vacancy(role: String) -> int:
	for i in seat_ids.size():
		if seat_ids[i].is_empty() and SEAT_ROLES[i] == role: return i
	return -1

func can_seat(id: String) -> bool:
	return id in catalog_ids and id in profile.unlocked and Roster.PROFILES.has(id)

func can_place_in(id: String, index: int) -> bool:
	if not can_seat(id) or index < 0 or index >= seat_ids.size(): return false
	if SEAT_ROLES[index] not in Roster.PROFILES[id].roles: return false
	var source := seat_ids.find(id)
	var other := seat_ids[index]
	if source == -1: return not other.is_empty() or lineup.size()<Roster.LIMIT
	return other.is_empty() or SEAT_ROLES[source] in Roster.PROFILES[other].roles

func assign_seat(id: String, index: int) -> void:
	_sync_seat_ids()
	if not can_place_in(id,index): return
	var previous := seat_ids.find(id)
	if previous >= 0: seat_ids[previous] = seat_ids[index]
	seat_ids[index] = id
	_commit_seats()
	_inspect(id)

func _commit_seats() -> void:
	lineup.clear()
	for i in seat_ids.size():
		if not seat_ids[i].is_empty(): lineup.append({"id":seat_ids[i],"role":SEAT_ROLES[i]})
	_update()

func _toggle(id: String, _preferred_role := "") -> void:
	_sync_seat_ids()
	var index := seat_ids.find(id)
	if index >= 0:
		seat_ids[index] = ""
		_commit_seats()
		return
	if not can_seat(id): return
	var roles: Array = Roster.PROFILES[id].roles
	for role in ([role_filter] if role_filter in roles else roles):
		var free := _vacancy(role)
		if free >= 0:
			assign_seat(id,free)
			return

func _swap_role(id: String) -> void:
	var source := seat_ids.find(id)
	if source < 0: return
	var new_role: String = "waiter" if SEAT_ROLES[source]=="chef" else "chef"
	assign_seat(id,_vacancy(new_role))

func _inspect_slot(index: int) -> void:
	if seat_ids[index].is_empty():
		if inspected in filtered: assign_seat(inspected,index)
	else: _inspect(seat_ids[index])

func _inspect(id: String, reload_art := false) -> void:
	if not Roster.PROFILES.has(id) or (inspected == id and not reload_art): return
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
	%Skin.clear()
	%Skin.add_item(tr("经典皮肤"))
	if id=="ferrier": %Skin.add_item(tr("送披萨的小姐姐 希维尔"))
	%Skin.select(1 if appearance==Roster.PIZZA else 0)
	%Skin.disabled=%Skin.item_count==1
	%StageMode.text=tr("查看立绘") if show_model else tr("查看全身形象")
	%Portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if show_model or is_beast else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if show_model:
		Art.image_for(appearance,"figure",_show_still.bind(id,appearance))
		_request_rig.call_deferred(id,appearance)
	else:
		_release_showcase()
		Art.image_for(appearance,"figure" if is_beast else "portrait",_show_portrait.bind(id,appearance))
	if changed:
		if portrait_motion != null: portrait_motion.kill()
		%Portrait.modulate.a = .45
		portrait_motion = create_tween()
		portrait_motion.tween_property(%Portrait,"modulate:a",1.,.20)
	_update_cards()

func _update_cards() -> void:
	party_total.text = "%d / %d" % [lineup.size(), Roster.LIMIT]
	_sync_seat_ids()
	for i in squad.size():
		var slot := squad[i]
		var id := seat_ids[i]
		slot.icon = null if id.is_empty() else _icon_for(id)
		slot.text = str(i+1) if id.is_empty() else ""
		slot.tooltip_text = str(i+1) if id.is_empty() else tr(Roster.PROFILES[id].name)
		slot.accessibility_name = slot.tooltip_text
	for id in cards:
		var selected := _index(id) >= 0
		cards[id].caption.text = ("✓ " if selected else "") + tr(Roster.PROFILES[id].name)
		cards[id].caption.modulate = Style.GOLD if id == inspected else Color.WHITE
		cards[id].pick.modulate = Color.WHITE if id == inspected or selected else Color(.79,.84,.89)
	if inspected.is_empty(): return
	if filtered.is_empty():
		%Pick.disabled = true
		%Position.hide()
		return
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
	%Pick.disabled = index < 0 and (lineup.size() >= Roster.LIMIT or not staff.roles.any(func(role): return _vacancy(role)>=0 and (role_filter.is_empty() or role==role_filter)))
	%Position.visible = staff.roles.size() > 1 and index >= 0
	if %Position.visible: %Position.text = (tr("厨师") if lineup[index].role == "chef" else tr("服务员")) + " ↔"

func _input(event: InputEvent) -> void:
	if (%GroupDrawer.visible or %HelperMount.visible) and event.is_action_pressed("ui_cancel"):
		_show_groups(false)
		get_viewport().set_input_as_handled()

func _release_showcase() -> void:
	if is_instance_valid(showcase):
		remove_child(showcase)
		showcase.queue_free()
	showcase = null

func _show_still(texture: Texture2D, id: String, look: String) -> void:
	if texture == null or inspected != id or not show_model or Roster.artwork(id) != look: return
	if is_instance_valid(showcase) and showcase.appearance == look and %Portrait.texture == showcase.get_texture(): return
	var side := texture.get_height()
	var crop := AtlasTexture.new()
	crop.atlas = texture
	crop.region = Rect2((texture.get_width()-side)*.5,0,side,side)
	%Portrait.texture = crop

func _request_rig(id: String, look: String) -> void:
	if inspected == id and show_model and Roster.artwork(id)==look:
		Art.read_file(look+"/stage.glb",_show_rig.bind(id,look))

func _show_rig(bytes: PackedByteArray, id: String, look: String) -> void:
	if inspected != id or not show_model or Roster.artwork(id) != look: return
	if not is_instance_valid(showcase):
		showcase = Showcase.new()
		add_child(showcase)
	if showcase.display(look,bytes,Art.performances[look].stage):
		%Portrait.texture = showcase.get_texture()

func _show_portrait(texture: Texture2D, id: String, look: String) -> void:
	if inspected==id and not show_model and Roster.artwork(id)==look and texture!=null: %Portrait.texture=texture

func _skin(index: int) -> void:
	if inspected!="ferrier":return
	var error: String=profile.choose_skin(inspected,Roster.PIZZA if index==1 else "Sivir")
	_status(tr("皮肤已保存") if error.is_empty() else error,not error.is_empty())
	_inspect(inspected,true)

func _confirm() -> void:
	if management_only:
		if not %GroupName.text.strip_edges().is_empty():
			_save_group()
		else:
			_show_groups(true)
			%GroupName.grab_focus()
	else: super()

func _region(control: Control, left: float, top: float, right: float, bottom: float) -> void:
	control.anchor_left=left
	control.anchor_right=right
	control.anchor_top=top
	control.anchor_bottom=bottom
	control.offset_left=0.
	control.offset_right=0.
	control.offset_top=0.
	control.offset_bottom=0.

func _schedule_fit() -> void:
	if not fit_pending:
		fit_pending = true
		_fit_page.call_deferred()

func _fit_page() -> void:
	fit_pending = false
	var page := %Page as Control
	var width := maxf(1.,page.size.x)
	var inset := Inputs.safe_insets
	var safe_width := maxf(1.,width-inset.x-inset.z)
	var compact := safe_width < 680.
	var margin := 16. if compact else 24.
	var leading := (inset.x + margin)/width
	var right_end := 1.-(inset.z + margin)/width
	var right_start := leading if compact else minf((inset.x+safe_width*.58)/width,right_end-332./width)
	%Chapter.visible = not compact and not %Chapter.text.is_empty()
	%Heading.get_node("Rule").visible = not compact
	%Description.visible = not compact
	%Title.add_theme_font_size_override("font_size",23 if compact else 36)
	%HeroName.add_theme_font_size_override("font_size",25 if compact else 39)
	%Skills.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var top := inset.y + (12. if compact else 20.)
	var short_screen := size.y < (760. if compact else 680.)
	var sidebar := safe_width >= 850. and not short_screen
	var bond_parent: Control = page if sidebar else %Lineup
	if bonds.get_parent() != bond_parent:
		bonds.reparent(bond_parent,false)
		bonds.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	var heading_end: float = top + %Heading.get_combined_minimum_size().y
	var hero_top := heading_end + 6.
	var available_for_pick := width*(right_end-leading) if compact else width*(right_start-leading)-margin
	%Pick.custom_minimum_size = Vector2(clampf(available_for_pick*.54,145.,260.),48.)
	var hero_height: float = %HeroInfo.get_combined_minimum_size().y
	var lineup_top := hero_top + hero_height + 10. if compact else heading_end + 10.
	if short_screen:lineup_top = heading_end+6. if compact else top
	var label_height: float = %SquadLabel.get_combined_minimum_size().y + %Lineup.get_theme_constant("separation")
	var tools_height := maxf(48.,%GroupTools.get_combined_minimum_size().y)
	var footer_height := maxf(24., %Footer.get_combined_minimum_size().y)
	var footer_space := footer_height + 20. + tools_height + margin + inset.w
	var controls_height: float = %Roles.get_combined_minimum_size().y + %Search.get_combined_minimum_size().y + 2. * %Left.get_theme_constant("separation")
	var column_width := width*(right_end-right_start)
	var grid_width: float = column_width - %PoolScroll.get_v_scroll_bar().get_combined_minimum_size().x
	var columns := clampi(floori((grid_width+10.)/85.),2,6)
	var slot_limit := floorf((column_width-16.) / 6.5)
	var cell_limit := floorf((grid_width-(columns-1)*%Pool.get_theme_constant("h_separation"))/columns)
	# Count the lineup square together with the 4.5 grid portraits when
	# solving the vertical budget. Captions sit outside the portrait square.
	var list_top := heading_end+6. if compact else top
	var role_titles:float=%Squad.get_child(0).get_child(0).get_combined_minimum_size().y
	var bond_height: float = 0. if sidebar else bonds.get_combined_minimum_size().y+%Lineup.get_theme_constant("separation")
	var fixed_height: float = lineup_top+bond_height+label_height+role_titles+3.+6.+controls_height+4.*ROW_GAP+VISIBLE_ROWS*24.+(10. if short_screen else footer_space)
	var square_rows := VISIBLE_ROWS+1.
	var next_side := clampi(floori((size.y-fixed_height)/square_rows),48,mini(96,floori(minf(slot_limit,cell_limit))))
	if avatar_side != next_side or tile_height != next_side+24:
		avatar_side = next_side
		tile_height = avatar_side+24
		for slot in squad: slot.custom_minimum_size = Vector2.ONE*avatar_side
		for card in cards.values():
			card.pick.custom_minimum_size = Vector2(avatar_side,tile_height)
			_size_avatar(card.portrait)
	role_gap.custom_minimum_size.x = avatar_side*.5
	var lineup_height: float = %Lineup.get_combined_minimum_size().y
	list_top = lineup_top+lineup_height+6.
	var grid_top := list_top+controls_height
	var grid_height := roundf(VISIBLE_ROWS*tile_height + 4.*ROW_GAP)
	%PoolScroll.custom_minimum_size.y = grid_height
	var grid_end := grid_top + grid_height
	var content_end := grid_end
	if short_screen:
		if compact: hero_top = grid_end + 8.
		content_end = maxf(content_end,hero_top + hero_height)
	var footer_top := maxf(content_end+12.,size.y-footer_space+12.)
	var tools_top := footer_top + footer_height + 8.
	page.custom_minimum_size.y = ceilf(tools_top + tools_height + margin + inset.w)
	var height := maxf(size.y, page.custom_minimum_size.y)
	if sidebar:
		bonds.position = Vector2(leading*width, top+4.)
		bonds.reset_size()
	var stage_end := right_start - margin/width
	var heading_left := leading if short_screen and not compact else right_start
	var heading_right := stage_end if short_screen and not compact else right_end
	_region(%Heading,heading_left,top/height,heading_right,heading_end/height)
	if compact:
		_region(%Portrait,.39,hero_top/height,1.,(hero_top+hero_height)/height)
		_region(%HeroInfo,leading,hero_top/height,right_end,(hero_top+hero_height)/height)
	elif short_screen:
		_region(%Portrait,0.,hero_top/height,.57,content_end/height)
		_region(%HeroInfo,leading,hero_top/height,stage_end,content_end/height)
	else:
		_region(%Portrait,0.,0.,.57,.54 if show_model else .805)
		_region(%HeroInfo,leading,.37,stage_end,.775)
	_region(%Lineup,right_start,lineup_top/height,right_end,(lineup_top+lineup_height)/height)
	_region(%Left,right_start,list_top/height,right_end,grid_end/height)
	_region(%GroupDrawer,right_start,list_top/height,right_end,grid_end/height)
	_region(%HelperMount,right_start,list_top/height,right_end,grid_end/height)
	_region(%Footer,leading,footer_top/height,right_end,(footer_top+footer_height)/height)
	_region(%GroupTools,leading,tools_top/height,right_end,(tools_top+tools_height)/height)
	if %Pool.columns != columns:
		%Pool.columns = columns
		_sync_pool_extent.call_deferred()
	_queue_portraits()
