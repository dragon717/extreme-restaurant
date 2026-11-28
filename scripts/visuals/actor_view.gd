extends Node2D

const Lighting = preload("res://scripts/visuals/restaurant_lighting.gd")

const Style = preload("res://scripts/ui/style.gd")
var sprite = AnimatedSprite2D.new()
const Roster = preload("res://scripts/core/crew_roster.gd")
const HeroArt = preload("res://scripts/visuals/hero_art.gd")
var appearance := ""
var visual_key = ""
var uses_world_sprite := false
var departure_mood := 0.0
var spell_frames:SpriteFrames
var spell_look:=""
var cast_phase:=-1.
var cast_tick:=-100000
var flight_height := 0.0
var wing_phase := -1.0
var seated := false
var seat_heading := Vector2.DOWN
var specialty_staff := false
var special_guest := false
const MISSING_PING := preload("res://assets/league/missing-ping.png")
const PLATE_ART = preload("res://assets/interface/crew-plate.webp")
const NAMEPLATE = preload("res://scenes/ui/crew_nameplate.tscn")
var overhead: PanelContainer
var overhead_copy: Array = []
var current_action = "idle"
var animation_map: Dictionary = {}
var indicator = ""
var progress = -1.0
var has_food = false
var service_item: Texture2D:
	set(value):
		if service_item == value: return
		service_item = value
		queue_redraw()
var serving_on_table := false
var patience_ratio = -1.0:
	set(value):
		if is_equal_approx(patience_ratio, value): return
		patience_ratio = value
		queue_redraw()
var rare_name = ""
var label_font: Font
var art_scale := 1.0
var faces_left := false
var gait := preload("res://scripts/visuals/staff_stride.gd").new()
var sprite_base_scale = 1.55
var sprite_base_offset = Vector2(0, -6)
var display_zoom = 1.0
var shadow_direction = Vector2.ZERO
var shadow_opacity = 0.16
var world_cell := Vector2.INF
var light_band := -1
var animation_dirty := true
const DEFAULT_SKIN = preload("res://assets/crew/blue-melee.tres")
static var manifest: Variant
static var shared_light_band := -1
static var shared_shadow_direction := Vector2.ZERO
static var shared_evening := 0.0
static var chip_skin = Style.box(Color("233940", .95), Color("667e76"), 6, 0)
static var rare_skin = Style.box(Color("334343", .95), Color("bc945e"), 6, 0)
static var special_skin = Style.box(Color("4a3542", .95), Color("be887e"), 6, 0)

func _init() -> void:
	add_child(sprite)
	sprite.z_index = -1
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.light_mask = 2
	label_font = Style.font()
	_apply_sprite_geometry()

func _apply_sprite_geometry() -> void:
	sprite.scale = Vector2.ONE * sprite_base_scale * art_scale * display_zoom
	sprite.position = sprite_base_offset * display_zoom

func place_in_world(cell: Vector2, point: Vector2, magnification: float) -> void:
	if not uses_world_sprite and world_cell.is_finite() and absf(cell.x - world_cell.x) > .01:
		sprite.flip_h = (cell.x < world_cell.x) != faces_left
	world_cell = cell
	position = point
	z_index = clampi(int(point.y),RenderingServer.CANVAS_ITEM_Z_MIN,RenderingServer.CANVAS_ITEM_Z_MAX)
	set_display_zoom(magnification)

func set_display_zoom(value: float) -> void:
	if is_equal_approx(value, display_zoom): return
	display_zoom = value
	_apply_sprite_geometry()
	_position_overhead()
	queue_redraw()

func set_visual(kind: String) -> void:
	var asset := Roster.artwork(kind)
	if visual_key == kind and asset == appearance: return
	visual_key = kind
	appearance = asset
	gait.reset()
	animation_dirty = true
	if manifest == null:
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/skins.json"))
		manifest = data if data is Dictionary else {}
	var entry = manifest.get(kind, manifest.get("minion_melee", {}))
	var custom = str(entry.get("frames", "")) if entry is Dictionary else str(entry)
	art_scale = float(entry.get("art_scale", 1.0)) if entry is Dictionary else 1.0
	faces_left = bool(entry.get("faces_left", false)) if entry is Dictionary else false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	animation_map = entry.get("animation_map", {}).duplicate() if entry is Dictionary else {}
	sprite_base_scale = float(entry.get("scale", 1.55)) if entry is Dictionary else 1.55
	var offset = entry.get("offset", [0, -6]) if entry is Dictionary else [0, -6]
	sprite_base_offset = Vector2(float(offset[0]), float(offset[1]))
	_apply_sprite_geometry()
	sprite.sprite_frames = load(custom) as SpriteFrames if not custom.is_empty() and ResourceLoader.exists(custom) else DEFAULT_SKIN
	if not asset.is_empty():
		HeroArt.frames_for(asset,_apply_hero_frames.bind(asset))

func _apply_hero_frames(frames: SpriteFrames, asset: String) -> void:
	if frames == null or asset != appearance: return
	sprite.sprite_frames = frames
	var size_in_pixels := frames.get_frame_texture(&"idle",0).get_width()
	var relative_size := 1.
	if visual_key.begins_with("wild_") or visual_key.begins_with("minion_"):
		relative_size=float(Roster.FAUNA.get(asset,{}).get("scale",1.))
	art_scale = 54.0*relative_size / float(size_in_pixels)
	sprite_base_scale = 1.
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite_base_offset = Vector2(0,-23.*relative_size)
	faces_left = true
	animation_map = {"carry":"walk","order":"idle","cook":"idle","eat":"idle","wave":"idle"}
	animation_dirty = true
	_apply_sprite_geometry()
	present(current_action,indicator,progress,has_food,rare_name)

func present(action: String, state_label: String = "", amount: float = -1.0, carrying: bool = false, name_tag: String = "") -> void:
	var new_action = action != current_action or animation_dirty
	if not new_action and state_label == indicator and is_equal_approx(amount, progress) and carrying == has_food and name_tag == rare_name:
		return
	current_action = action
	indicator = state_label
	progress = amount
	has_food = carrying
	rare_name = name_tag
	animation_dirty = false
	if new_action and sprite.sprite_frames != null:
		var desired = str(animation_map.get(action, action))
		var animation = desired if sprite.sprite_frames.has_animation(desired) else str(animation_map.get("idle", "idle"))
		if not sprite.sprite_frames.has_animation(animation):
			var names = sprite.sprite_frames.get_animation_names()
			if names.is_empty(): return
			animation = names[0]
		if sprite.animation != animation or not sprite.is_playing(): sprite.play(animation)
	queue_redraw()

func prepare_cast() -> void:
	if spell_look==appearance or not HeroArt.casts.has(appearance):return
	spell_look=appearance
	spell_frames=null
	HeroArt.cast_frames_for(appearance,_cast_ready.bind(appearance))

func _cast_ready(frames:SpriteFrames,look:String) -> void:
	if spell_look==look:spell_frames=frames

func set_sunlight(minutes: float) -> void:
	var band = floori(minutes / 3.0)
	if band == light_band: return
	light_band = band
	if band != shared_light_band:
		shared_light_band = band
		var hour = band / 20.0
		shared_shadow_direction = Lighting.cast_direction(hour)
		shared_evening = Lighting.lamplight(hour)
	shadow_direction = shared_shadow_direction
	shadow_opacity = lerpf(.22, .14, shared_evening)
	sprite.modulate = Color.WHITE.lerp(Color("c5c7dd"), shared_evening * .72)
	queue_redraw()

func set_overhead(caption: String, role: String, state: String, fraction: float, accent: Color) -> void:
	if caption.is_empty():
		if overhead != null and overhead.visible:
			overhead.hide()
			queue_redraw()
		return
	if overhead == null:
		overhead = NAMEPLATE.instantiate()
		overhead.theme = Style.theme()
		var backing := StyleBoxTexture.new()
		backing.texture = PLATE_ART
		backing.modulate_color = Color(1,1,1,.88)
		for side in [SIDE_LEFT,SIDE_RIGHT]:
			backing.set_texture_margin(side,6)
			backing.set_content_margin(side,4)
		backing.set_content_margin(SIDE_TOP,0)
		backing.set_content_margin(SIDE_BOTTOM,1)
		overhead.add_theme_stylebox_override("panel",backing)
		overhead.minimum_size_changed.connect(_position_overhead)
		add_child(overhead)
		overhead.z_index = 1
	var was_visible := overhead.visible
	overhead.show()
	var copy := [caption, role, state, accent, fraction >= 0.0]
	var meter := overhead.get_node("%Progress") as ProgressBar
	if copy != overhead_copy:
		overhead.get_node("%Name").text = caption
		var role_label := overhead.get_node("%Role") as Label
		role_label.text = role
		role_label.visible = not role.is_empty()
		role_label.add_theme_color_override("font_color", accent)
		var detail := overhead.get_node("%State") as Label
		detail.text = state
		detail.visible = not state.is_empty()
		meter.visible = fraction >= 0.0
		meter.add_theme_stylebox_override("fill", Style.frame(accent, accent, 0))
		overhead_copy = copy
		_position_overhead()
		queue_redraw()
	elif not was_visible:
		_position_overhead()
		queue_redraw()
	if meter.visible and absf(meter.value - fraction) >= .007:
		meter.value = clampf(fraction, 0, 1)

func _position_overhead() -> void:
	if overhead == null or not overhead.visible: return
	overhead.reset_size()
	overhead.position = Vector2(-overhead.size.x * .5, _sprite_top() - overhead.size.y - 5.0)

func _frame_extent() -> Vector2:
	if sprite.sprite_frames != null and sprite.sprite_frames.has_animation(sprite.animation):
		var frame: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation,sprite.frame)
		if frame != null: return frame.get_size()*sprite.scale
	return Vector2(16,24)*sprite_base_scale*display_zoom

func _sprite_top() -> float:
	return sprite.position.y - .5*_frame_extent().y

func _sprite_bottom() -> float:
	return maxf(2.5, sprite.position.y + .5*_frame_extent().y)

func click_rect() -> Rect2:
	var width := maxf(17.*display_zoom,_frame_extent().x*.85)
	var top := _sprite_top()
	if not indicator.is_empty():
		top = minf(top, _sprite_top() - 39.0)
		var tag = 38.0 if indicator == "等餐" else label_font.get_string_size(tr(indicator), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 12
		width = maxf(width, tag)
	var bottom = _sprite_bottom()
	if not rare_name.is_empty():
		width = maxf(width, label_font.get_string_size(tr(rare_name), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 12.0)
		bottom = maxf(bottom, _sprite_bottom() + 30.0)
	var area := Rect2(Vector2(-width*.5,top),Vector2(width,bottom-top))
	if overhead != null and overhead.visible: area = area.merge(Rect2(overhead.position,overhead.size))
	return area

func _draw() -> void:
	var bottom = _sprite_bottom()
	if not uses_world_sprite:
		var footprint = maxf(display_zoom, .5)
		var feet = Vector2(0, bottom - footprint)
		var cast = shadow_direction * Vector2(12, 8) * footprint
		draw_set_transform(feet + cast * .65, 0, Vector2(footprint * (1 + absf(shadow_direction.x) * .42), footprint * .33))
		draw_circle(Vector2.ZERO, 13, Color("37435c", shadow_opacity * .50), true, -1, true)
		draw_circle(Vector2.ZERO, 10, Color("37435c", shadow_opacity * .72), true, -1, true)
		draw_set_transform(feet, 0, Vector2(footprint, footprint * .3))
		draw_circle(Vector2.ZERO, 8, Color("393746", .24), true, -1, true)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if service_item != null and not uses_world_sprite:
		draw_texture_rect(service_item, Rect2(9.,-25.,23.,23.), false)
	if overhead != null and overhead.visible and indicator != "等餐": return
	var chip_top = _sprite_top() - 29.0
	if indicator == "等餐":
		var center := Vector2(0, chip_top + 10)
		if overhead != null and overhead.visible: center.y = overhead.position.y - 20.
		draw_circle(center, 16, Color("21373d"), true, -1, true)
		draw_arc(center, 12, -PI / 2, 3 * PI / 2, 32, Color("657660"), 3)
		draw_arc(center, 12, -PI / 2, -PI / 2 + TAU * clampf(progress, 0, 1), 32, Color("f0bb63"), 3)
		if patience_ratio >= 0:
			draw_arc(center, 19, -PI / 2, -PI / 2 + TAU * clampf(patience_ratio, 0, 1), 32, Color("ef917b") if patience_ratio < 0.3 else Color("8ec6a0"), 2)
		draw_texture_rect(MISSING_PING, Rect2(center - Vector2(10, 10), Vector2(20, 20)), false)
	elif not indicator.is_empty():
		var text_width = label_font.get_string_size(tr(indicator), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var chip_width = text_width + 12
		draw_style_box(chip_skin, Rect2(-chip_width * 0.5, chip_top, chip_width, 21))
		draw_string(label_font, Vector2(-text_width * 0.5, chip_top + 16), tr(indicator), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("f6e5be"))
		if progress >= 0:
			draw_rect(Rect2(-chip_width * 0.5, chip_top - 4, chip_width * clampf(progress, 0, 1), 3), Color("ebbb62"))
	if not rare_name.is_empty():
		var text_width = label_font.get_string_size(tr(rare_name), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var tag_width = text_width + 12
		var tag_top = bottom + 5
		var special = special_guest
		draw_style_box(special_skin if special else rare_skin, Rect2(-tag_width * 0.5, tag_top, tag_width, 21))
		draw_string(label_font, Vector2(-text_width * 0.5, tag_top + 16), tr(rare_name), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ef917b") if special else Color("f0bb63"))
