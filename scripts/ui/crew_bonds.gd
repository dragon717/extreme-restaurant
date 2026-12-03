extends VBoxContainer

const Style = preload("res://scripts/ui/style.gd")
const Crew = preload("res://scripts/core/crew_roster.gd")
const BONDS = [
	{"name":"炉火搭档", "role":"chef", "members":["kilnkeeper","hearthling"], "icon":preload("res://assets/interface/trait-hearth.webp"), "effect":"布兰德与安妮同任厨师，备锅时相距不超过 2 格，安妮的锅可立即成为烈焰风暴的目标。"},
	{"name":"河道搭档", "role":"waiter", "members":["ferrier","riverclaw"], "icon":preload("res://assets/interface/trait-river.webp"), "effect":"希维尔与峡谷迅捷蟹同任服务员。迅捷蟹离开急送区域后，移速加成保留 4 秒，比平时多 1 秒。"}
]
var lineup: Array = []
var live_tracker := false
var show_unfielded := false
var counts: Array[int] = []
var badges: Array[Button] = []
var indicators: Array[Dictionary] = []
var title_button: Button
var detail: PanelContainer
var detail_layer := CanvasLayer.new()
var leave_timer := Timer.new()
var opened := -1
var pinned := false

func _ready() -> void:
	name = "CrewBonds"
	add_theme_constant_override("separation",3)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var canvas := get_canvas_layer_node()
	detail_layer.layer = canvas.layer+1 if canvas else 1
	add_child(detail_layer)
	leave_timer.one_shot = true
	leave_timer.wait_time = .17
	leave_timer.timeout.connect(_check_leave)
	add_child(leave_timer)
	if live_tracker:
		title_button = Style.button(tr("羁绊"))
		title_button.pressed.connect(func():
			show_unfielded = not show_unfielded
			_sync_rows()
		)
		Style.standard_a_tab(title_button)
		add_child(title_button)
	else:
		var title := Style.text(tr("羁绊"),15,Style.GOLD)
		_shadow_letters(title)
		add_child(title)
	for i in BONDS.size():
		var button := Style.button("")
		button.set_meta("unframed_readout",true)
		Style.grouped_icon(button)
		button.add_theme_stylebox_override("normal", Style.inset(0,0))
		button.add_theme_stylebox_override("focus", Style.wash(.19,0,0))
		var row := HBoxContainer.new()
		row.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		row.add_theme_constant_override("separation",6)
		button.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var medal := TextureRect.new()
		medal.texture = preload("res://assets/interface/trait-medal.webp")
		medal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		medal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		medal.custom_minimum_size = Vector2(34,38)
		row.add_child(medal)
		var glyph := TextureRect.new()
		glyph.texture = BONDS[i].icon
		glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		glyph.self_modulate = Color("201c17")
		medal.add_child(glyph)
		glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glyph.offset_left=7; glyph.offset_right=-7; glyph.offset_top=8; glyph.offset_bottom=-8
		var number := Style.text("0",15,Style.INK)
		number.custom_minimum_size.x=19
		number.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		_shadow_letters(number)
		row.add_child(number)
		var caption := VBoxContainer.new()
		caption.add_theme_constant_override("separation",0)
		caption.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(caption)
		var name_label := Style.text(tr(BONDS[i].name),15,Style.INK)
		var threshold := Style.text(tr("2 人激活"),12,Style.MUTED)
		_shadow_letters(name_label)
		_shadow_letters(threshold)
		caption.add_child(name_label)
		caption.add_child(threshold)
		var fit_row := func(): button.custom_minimum_size = row.get_combined_minimum_size().max(Vector2(135,44))
		row.minimum_size_changed.connect(fit_row)
		fit_row.call()
		indicators.append({"medal":medal,"count":number,"title":name_label,"threshold":threshold})
		button.mouse_entered.connect(_preview.bind(i))
		button.mouse_exited.connect(_leave.bind(i))
		button.focus_entered.connect(_preview.bind(i))
		button.focus_exited.connect(_leave.bind(i))
		button.pressed.connect(_toggle.bind(i))
		add_child(button)
		badges.append(button)
	visibility_changed.connect(func():
		if not is_visible_in_tree(): _close()
	)
	_sync_rows()

func _shadow_letters(label: Label) -> void:
	label.add_theme_color_override("font_shadow_color", Color(.018,.033,.045,.95))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 2)

func update_roster(entries: Array) -> void:
	if entries == lineup and not counts.is_empty(): return
	lineup = entries.duplicate(true)
	_sync_rows()
	if opened >= 0: _show_detail(opened)

func _sync_rows() -> void:
	counts.clear()
	var order: Array[int] = []
	for i in badges.size():
		var bond: Dictionary = BONDS[i]
		var duty := Crew.by_role(lineup, bond.role)
		var count := 0
		for id in bond.members:
			if id in duty: count += 1
		counts.append(count)
		order.append(i)
		var lit: bool = count == bond.members.size()
		var button := badges[i]
		var indicator := indicators[i]
		indicator.count.text = str(count)
		indicator.medal.self_modulate = Color("ffc080") if lit else Color("87949c")
		indicator.title.add_theme_color_override("font_color",Style.INK if count else Style.MUTED)
		indicator.threshold.text = tr("✓ 2 人档") if lit else tr("2 人激活")
		indicator.threshold.add_theme_color_override("font_color",Style.GOLD if lit else Style.MUTED)
		button.accessibility_name = "%s %d/%d" % [tr(bond.name),count,bond.members.size()]
		button.visible = not live_tracker or show_unfielded or count>0
		button.accessibility_description = tr(bond.effect)
	order.sort_custom(func(a,b): return counts[a]>counts[b] if counts[a]!=counts[b] else a<b)
	for i in order: move_child(badges[i],-1)
	if title_button:
		title_button.visible = counts.has(0)
		title_button.text = tr("收起羁绊") if show_unfielded else tr("查看羁绊")

func _preview(i: int) -> void:
	leave_timer.stop()
	if not pinned and opened != i: _show_detail(i)

func _leave(i: int) -> void:
	if opened == i and not pinned and leave_timer.is_inside_tree(): leave_timer.start()

func _check_leave() -> void:
	if pinned or opened < 0 or not is_instance_valid(detail): return
	var mouse := get_global_mouse_position()
	if detail.get_global_rect().has_point(mouse) or badges[opened].get_global_rect().has_point(mouse):return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and detail.is_ancestor_of(focus): return
	_close()

func _toggle(i: int) -> void:
	if pinned and opened == i: _close(); return
	pinned = true
	_show_detail(i)

func _show_detail(i: int) -> void:
	if not is_inside_tree(): return
	if is_instance_valid(detail): detail.free()
	opened = i
	var bond: Dictionary = BONDS[i]
	var duty := Crew.by_role(lineup,bond.role)
	detail = PanelContainer.new()
	detail.name = "BondDetails"
	detail.add_theme_stylebox_override("panel",Style.art_plate())
	detail.mouse_entered.connect(leave_timer.stop)
	detail.mouse_exited.connect(_leave.bind(i))
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_PASS
	rows.add_theme_constant_override("separation",8)
	detail.add_child(rows)
	var head := HBoxContainer.new()
	rows.add_child(head)
	var crest := TextureRect.new()
	crest.texture = bond.icon
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.custom_minimum_size=Vector2(28,28)
	crest.self_modulate=Style.GOLD
	head.add_child(crest)
	head.add_child(Style.text(tr(bond.name),20,Style.GOLD))
	var lit: bool = counts[i] == bond.members.size()
	var status := tr("已激活") if lit else tr("还差 %d 位") % (bond.members.size()-counts[i])
	rows.add_child(Style.text(tr("%d 人档 · %s") % [bond.members.size(),status],15,Style.GREEN if lit else Style.MUTED))
	var viewport_rect := get_viewport_rect()
	var effect := Style.text(tr(bond.effect),15,Style.INK,true)
	effect.custom_minimum_size.x = minf(276.,viewport_rect.size.x-68.)
	rows.add_child(effect)
	var members := HBoxContainer.new()
	members.add_theme_constant_override("separation",10)
	rows.add_child(members)
	for id in bond.members:
		# A chapter can still feature a character who is outside this edition's hire pool.
		var person: Dictionary = Crew.PROFILES.get(id, Crew.ORIGINAL.get(id))
		var portrait := TextureRect.new()
		var path := str(person.get("portrait_icon",person.badge))
		portrait.texture = load(path)
		portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.custom_minimum_size=Vector2(38,38)
		portrait.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		portrait.self_modulate = Color.WHITE if id in duty else Color(.48,.48,.48)
		portrait.tooltip_text = tr(person.name) + " · " + (tr("当班") if id in duty else tr("缺少"))
		portrait.mouse_filter = Control.MOUSE_FILTER_PASS
		var member := VBoxContainer.new()
		members.add_child(member)
		member.add_child(portrait)
		member.add_child(Style.text(("✓ " if id in duty else "○ ")+tr(person.name),13,Style.GREEN if id in duty else Style.MUTED))
		if not Crew.PROFILES.has(id):
			member.add_child(Style.text(tr("本版不可招募"),12,Style.MUTED))
	detail_layer.add_child(detail)
	detail.reset_size()
	var anchor := badges[i].get_global_rect()
	var place := Vector2(anchor.end.x+3.,anchor.position.y)
	if place.x+detail.size.x>viewport_rect.end.x-8.: place.x=anchor.position.x-detail.size.x-3.
	if place.x<8.: place=Vector2(anchor.position.x,anchor.end.y+3.)
	detail.position=place.clamp(Vector2(8,8),(viewport_rect.size-detail.size-Vector2(8,8)).max(Vector2(8,8)))

func _input(event: InputEvent) -> void:
	if not is_instance_valid(detail): return
	if event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
	elif (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		if not badges[opened].get_global_rect().has_point(event.position) and not detail.get_global_rect().has_point(event.position): _close()

func _close() -> void:
	if is_instance_valid(detail): detail.queue_free()
	detail = null
	opened = -1
	pinned = false

func _exit_tree() -> void: _close()
