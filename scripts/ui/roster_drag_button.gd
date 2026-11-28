extends Button

var draft: Control
var candidate := ""
var seat := -1
var touch_generation := 0
var touch_origin := Vector2.ZERO
var touch_held := false

func _ready() -> void:
	button_down.connect(_begin_hold)
	button_up.connect(_cancel_hold)

func _hero() -> String:
	return candidate if seat < 0 else draft.seat_ids[seat]

func _payload() -> Dictionary:
	var hero := _hero()
	if hero.is_empty() or not draft.can_seat(hero): return {}
	return {"draft":draft,"hero":hero}

func _preview(hero: String) -> Control:
	var preview := Control.new()
	var icon := TextureRect.new()
	icon.texture = draft._icon_for(hero)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size = Vector2.ONE * draft.avatar_side
	icon.position = -icon.size*.5
	icon.modulate.a = .86
	preview.add_child(icon)
	return preview

func _get_drag_data(_at: Vector2) -> Variant:
	if preload("res://scripts/ui/input_surface.gd").mode == "touch": return null
	var payload := _payload()
	if payload.is_empty(): return null
	set_drag_preview(_preview(payload.hero))
	return payload

func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return seat >= 0 and data is Dictionary and data.get("draft") == draft and draft.can_place_in(data.get("hero",""),seat)

func _drop_data(at: Vector2, data: Variant) -> void:
	if _can_drop_data(at,data): draft.assign_seat(data.hero,seat)

func _begin_hold() -> void:
	if preload("res://scripts/ui/input_surface.gd").mode != "touch": return
	touch_held = true
	touch_origin = get_global_mouse_position()
	touch_generation += 1
	var stamp := touch_generation
	await get_tree().create_timer(.36).timeout
	if not touch_held or stamp != touch_generation or not is_visible_in_tree(): return
	var payload := _payload()
	if not payload.is_empty():
		touch_held = false
		force_drag(payload,_preview(payload.hero))

func _cancel_hold() -> void:
	touch_generation += 1
	touch_held = false

func _gui_input(event: InputEvent) -> void:
	if touch_held and (event is InputEventMouseMotion or event is InputEventScreenDrag):
		if get_global_mouse_position().distance_to(touch_origin) > 7.: _cancel_hold()

func _notification(what: int) -> void:
	if what == NOTIFICATION_SCROLL_BEGIN or what == NOTIFICATION_EXIT_TREE:
		_cancel_hold()
