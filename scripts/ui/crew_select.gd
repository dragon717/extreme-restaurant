extends VBoxContainer

signal accepted(lineup: Array)
signal cancelled

const Roster = preload("res://scripts/core/crew_roster.gd")
const Style = preload("res://scripts/ui/style.gd")
const Icon = preload("res://scripts/ui/ui_icon.gd")

var profile: RefCounted
var lineup: Array = []
var cards := {}
var editing_group := -1
var drafts := {}
@export var management_only := false
var initial_lineup: Array = []
var shift_only := false
var helper_staff := {}
var capacity := {"chef":2,"waiter":4}
var bonds := preload("res://scripts/ui/crew_bonds.gd").new()
var helper_controls


func _ready() -> void:
	profile = Roster.new("--ui-test" in OS.get_cmdline_user_args())
	%Confirm.pressed.connect(_confirm)
	%Cancel.pressed.connect(cancelled.emit)
	%Clear.pressed.connect(_clear_selection)
	%SaveGroup.pressed.connect(_save_group)
	%NewGroup.pressed.connect(_new_group)
	%GroupName.text_changed.connect(func(_value): _sync_group_rows())
	%GroupName.text_submitted.connect(func(_value):
		if management_only and not %SaveGroup.disabled: _save_group()
	)
	%DraftRow.pressed.connect(_select_draft)
	%DraftRow.set_meta("unframed_readout",true)
	Style.quiet_button(%DraftRow)
	%DraftRow.add_theme_stylebox_override("focus",Style.wash(.18))
	Style.accent_button(%Confirm)
	if not has_node("%Lineup") and not %Counts.get_parent().has_node("PartyCountIcon"):
		var people := Icon.make("crowd", Style.GREEN, 19)
		people.name = "PartyCountIcon"
		%Counts.get_parent().add_child(people)
		%Counts.get_parent().move_child(people,%Counts.get_index())
	if has_node("%Lineup"): get_node("%Lineup").add_child(bonds)
	else: %Cooperation.get_parent().add_child(bonds)
	%Cooperation.hide()
	lineup = initial_lineup.duplicate(true)
	if not management_only:
		helper_controls = preload("res://scripts/ui/helper_assignment.gd").new()
		if has_node("%HelperMount"):
			get_node("%HelperMount").add_child(helper_controls)
		else:
			add_child(helper_controls)
			move_child(helper_controls,%Pool.get_index())
	%Title.text = tr("编辑并保存局外分组") if management_only else (tr("安排今天的员工岗位") if shift_only else tr("选出本局的五位特色员工"))
	%Confirm.visible = not management_only
	%GroupTools.visible = not shift_only
	var available: Array = lineup.map(func(entry): return entry.id) if shift_only and not lineup.is_empty() else profile.unlocked
	for id in available: _add_candidate(str(id))
	_refresh_groups()
	_update()
	_focus_first_candidate()

func _focus_first_candidate() -> void:
	for card in cards.values():
		if card.pick.is_visible_in_tree() and not card.pick.disabled:
			card.pick.grab_focus()
			break

func _add_candidate(id: String) -> void:
	var definition: Dictionary = Roster.PROFILES[id]
	var card := Style.card()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Style.inset(8,10))
	%Pool.add_child(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	card.add_child(body)
	var row := HBoxContainer.new()
	body.add_child(row)
	var insignia := TextureRect.new()
	insignia.texture = load(definition.badge)
	insignia.custom_minimum_size = Vector2(31,31)
	insignia.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	insignia.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	insignia.tooltip_text = tr(definition.reference_skill) if not definition.reference_skill.is_empty() else tr(definition.name)
	row.add_child(insignia)
	var check := Icon.make("check", Style.GOLD, 16)
	check.visible = false
	var pick := Style.button(tr(definition.name))
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.toggle_mode = true
	pick.add_theme_stylebox_override("pressed", Style.wash(.24))
	pick.pressed.connect(_toggle.bind(id))
	row.add_child(pick)
	row.add_child(check)
	var position := Style.button("")
	position.pressed.connect(_swap_role.bind(id))
	position.visible = definition.roles.size() > 1
	row.add_child(position)
	var caption := Style.text("", 15, Style.INK)
	body.add_child(caption)
	if not definition.title.is_empty(): body.add_child(Style.text(tr(definition.title),13,Style.GOLD))
	body.add_child(Style.text(definition.copy, 13, Style.MUTED, true))
	cards[id] = {"pick":pick, "position":position, "caption":caption, "check":check}

func _index(id: String) -> int:
	return lineup.find_custom(func(entry): return entry.id == id)

func _toggle(id: String, preferred_role := "") -> void:
	var index := _index(id)
	if index >= 0:
		lineup.remove_at(index)
	elif lineup.size() < Roster.LIMIT:
		var roles: Array = Roster.PROFILES[id].roles
		lineup.append({"id":id,"role":preferred_role if preferred_role in roles else roles[0]})
	_update()

func _swap_role(id: String) -> void:
	var index := _index(id)
	if index < 0: return
	lineup[index].role = "waiter" if lineup[index].role == "chef" else "chef"
	_update()

func _refresh_groups() -> void:
	for item in %GroupList.get_children():
		%GroupList.remove_child(item)
		item.queue_free()
	for i in profile.groups.size():
		var group: Dictionary = profile.groups[i]
		var row := Style.button(str(group.name))
		row.name = "SavedGroup%d" % i
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.tooltip_text = str(group.name)
		row.custom_minimum_size.y = 44
		row.pressed.connect(_apply_group.bind(i))
		%GroupList.add_child(row)
	%GroupScroll.visible = not profile.groups.is_empty()
	%GroupScroll.custom_minimum_size.y = minf(218.,profile.groups.size()*48.)
	_sync_group_rows()

func _remember_edit() -> void:
	if not management_only: return
	var current := {"name":%GroupName.text, "crew":lineup.duplicate(true)}
	if editing_group >= 0 and current == profile.groups[editing_group]: drafts.erase(editing_group)
	elif editing_group >= 0 or not lineup.is_empty() or not %GroupName.text.is_empty() or drafts.has(-1):
		drafts[editing_group] = current

func _sync_group_rows() -> void:
	_remember_edit()
	for i in %GroupList.get_child_count():
		var row := %GroupList.get_child(i) as Button
		row.text = str(profile.groups[i].name)
		if drafts.has(i): row.text += "  ·  " + tr("未保存修改")
		row.add_theme_stylebox_override("normal",Style.standard_a(1. if editing_group==i else .66,14,8))
		row.icon = Icon.texture_for("check") if editing_group==i else null
		row.add_theme_constant_override("icon_max_width",16)
	%DraftRow.visible = management_only and drafts.has(-1)
	if %DraftRow.visible:
		var label := str(drafts[-1].name).strip_edges()
		%DraftRow.text = (tr("新编队") if label.is_empty() else label) + "  ·  " + tr("未保存")

func _apply_group(index: int) -> void:
	if index < 0 or index >= profile.groups.size(): return
	_remember_edit()
	editing_group = index
	var group: Dictionary = drafts.get(index,profile.groups[index])
	lineup = group.crew.duplicate(true)
	%GroupName.text = group.name
	_status("")
	_update()

func _select_draft() -> void:
	_remember_edit()
	if not drafts.has(-1): return
	editing_group = -1
	lineup = drafts[-1].crew.duplicate(true)
	%GroupName.text = drafts[-1].name
	_status("")
	_update()
	%GroupName.grab_focus()

func _clear_selection() -> void:
	_remember_edit()
	lineup.clear()
	editing_group = -1
	%GroupName.clear()
	_status("")
	_update()
	_focus_first_candidate()

func _new_group() -> void:
	_remember_edit()
	if not drafts.has(-1): drafts[-1] = {"name":"", "crew":[]}
	_select_draft()

func _save_group() -> void:
	var before: int = profile.groups.size()
	var error: String = profile.save_group(editing_group, %GroupName.text, lineup)
	if not error.is_empty():
		_status(error, true)
		return
	drafts.erase(editing_group)
	if profile.groups.size() > before: editing_group = profile.groups.size() - 1
	%GroupName.text = profile.groups[editing_group].name
	_refresh_groups()
	_status(tr("分组已保存。"))
	_update()

func _confirm() -> void:
	if not Roster.valid(lineup, profile.unlocked) and not (shift_only and lineup.is_empty() and initial_lineup.is_empty()): return
	accepted.emit(lineup.duplicate(true))

func _update() -> void:
	var chefs := Roster.by_role(lineup, "chef").size()
	var waiters := lineup.size() - chefs
	%Counts.text = tr("已选 %d / 5    厨师 %d / 2    服务员 %d / 4") % [lineup.size(), chefs, waiters]
	%Counts.add_theme_color_override("font_color", Style.GOLD if chefs <= 2 and waiters <= 4 else Style.RED)
	var ready := Roster.valid(lineup, profile.unlocked)
	if ready: %Counts.text += "    " + (tr("小兵补前厅") if chefs == 2 else tr("小兵补后厨"))
	var manual: Array[String] = []
	for entry in lineup:
		var hero: Dictionary = Roster.PROFILES[entry.id]
		if hero.has("ability"): manual.append(tr(hero.reference_skill))
	%Skills.visible = not manual.is_empty()
	%Skills.text = tr("白天手动应急 · %s") % " / ".join(manual)
	%Skills.add_theme_color_override("font_color", Style.MUTED)
	bonds.update_roster(lineup)
	if helper_controls != null: helper_controls.roster(lineup,capacity,helper_staff)
	%Confirm.disabled = not ready and not (shift_only and lineup.is_empty() and initial_lineup.is_empty())
	%SaveGroup.disabled = not ready
	_sync_group_rows()
	_update_cards()

func _update_cards() -> void:
	for id in cards:
		var card: Dictionary = cards[id]
		var picked := _index(str(id))
		var definition: Dictionary = Roster.PROFILES[id]
		var role: String = str(lineup[picked].role) if picked >= 0 else definition.roles[0]
		var role_title := tr("厨师") if role == "chef" else tr("服务员")
		card.pick.set_pressed_no_signal(picked >= 0)
		card.check.visible = picked >= 0
		card.pick.disabled = picked < 0 and lineup.size() >= Roster.LIMIT
		card.position.text = role_title + " ↔"
		card.position.disabled = picked < 0
		card.caption.text = "%s  ·  %s" % [role_title, tr(definition.skill)]

func _status(message: String, error := false) -> void:
	%Status.text = message
	%Status.visible = not message.is_empty()
	%Status.add_theme_color_override("font_color", Style.RED if error else Style.GREEN)
