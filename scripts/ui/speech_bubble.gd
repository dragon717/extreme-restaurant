extends PanelContainer
## A speaker and a message. World bubbles follow an anchor in parent-local pixels;
## the same control can be placed inline in a menu without a world or simulation.

const Style = preload("res://scripts/ui/style.gd")
const SERVER_FRAMES := preload("res://assets/crew/blue-melee.tres")
const PAPER = Color("fff2d6")
const LETTERS = Color("302b24")
var content := VBoxContainer.new()
var actions := HFlowContainer.new()
var tail := Polygon2D.new()
var anchor: Callable
var remaining := -1.0
var keep_on_screen := false
var compact := false
var message_line: Label
var previous_layout := Rect2(Vector2.INF,Vector2.ZERO)
var last_tail := Vector3.INF
var place_above := true

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", Style.box(PAPER, Color("8f6844"), 10, 12))
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 6)
	add_child(content)
	content.add_child(actions)
	actions.hide()
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tail.color = PAPER
	add_child(tail)
	tail.hide()
	set_process(false)

func set_line(speaker: String, message: String, portrait := "") -> void:
	var header = HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(header)
	if not portrait.is_empty():
		var face = TextureRect.new()
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.custom_minimum_size = Vector2(28, 28)
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		# Inline notes use the counter guide's portrait, without spawning a
		# world actor, allocating its nameplate or requesting an animation atlas.
		face.texture = SERVER_FRAMES.get_frame_texture(&"idle", 0)
		header.add_child(face)
	header.add_child(Style.text(speaker, 15, Color("72502f")))
	var line = Style.text(message, 16, LETTERS, true)
	message_line = line
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(line)
	content.move_child(actions, -1)

func set_remark(speaker: String, message: String, accent: Color) -> void:
	compact = true
	accessibility_name = speaker + "：" + message
	var skin = Style.box(Color("fff4df"), accent.darkened(.25), 5, 5)
	skin.content_margin_top = 2
	skin.content_margin_bottom = 2
	add_theme_stylebox_override("panel", skin)
	tail.color = Color("fff4df")
	var measured = Style.font().get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var line = Style.text(message, 12, LETTERS, measured + 12 > 108)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(line)
	custom_minimum_size.x = clampf(ceilf(measured) + 12, 36, 108)

func add_choice(caption: String, callback: Callable, primary := false) -> Button:
	var choice = Style.button(caption, primary)
	choice.pressed.connect(callback)
	actions.add_child(choice)
	actions.show()
	return choice

func follow(get_anchor: Callable, seconds: float, dock_if_offscreen := false) -> void:
	anchor = get_anchor
	remaining = seconds
	keep_on_screen = dock_if_offscreen
	if not compact:
		custom_minimum_size.x = minf(366., maxf(1.,get_parent_control().size.x - 24.))
		mouse_filter = Control.MOUSE_FILTER_STOP
	size.x = custom_minimum_size.x
	_measure_line()
	z_index = 4095
	set_process(true)
	_place()

func _measure_line() -> void:
	if message_line == null: return
	var paper := get_theme_stylebox("panel")
	var inner := maxf(1.,size.x-paper.get_minimum_size().x)
	content.size.x = inner
	actions.size.x = inner
	message_line.size.x = inner

func dismiss() -> void:
	hide()
	set_process(false)
	queue_free()

func _process(delta: float) -> void:
	if remaining >= 0:
		remaining -= delta
		if remaining <= 0:
			dismiss()
			return
	_place(true)

func _place(after_world_update := false) -> void:
	var board = get_parent_control()
	var extent: Vector2 = board.camera_extent() if board.has_method("camera_extent") else board.size
	if not compact:
		var width := minf(366., maxf(1.,extent.x - 24.))
		if custom_minimum_size.x != width:
			custom_minimum_size.x = width
			size.x = width
			_measure_line()
	var point = anchor.call() if anchor.is_valid() else null
	var on_screen: bool = point is Vector2 and Rect2(Vector2.ZERO, extent).has_point(point)
	if not on_screen and not keep_on_screen:
		hide()
		if point == null and after_world_update: dismiss()
		return
	if not visible: show()
	var height := get_combined_minimum_size().y
	var center: Vector2 = point if on_screen else extent * Vector2(.5,.65)
	# Snap the fixed-camera projection to display pixels. Use hysteresis so
	# an animated character near the top boundary cannot flip the dialogue.
	center = center.round()
	var length := 5.0 if compact else 12.0
	var safe_top := minf(76., extent.y * .13)
	var safe_end := maxf(safe_top, extent.y - (10. if keep_on_screen else 16.))
	var above_y := center.y - height - length
	if above_y < safe_top - 3.: place_above = false
	elif above_y > safe_top + 15.: place_above = true
	var above := place_above
	var bubble_y := above_y if above else center.y + length + 3.
	var at := Vector2(clampf(center.x - size.x*.5, 10., maxf(10., extent.x-size.x-10.)),
		clampf(bubble_y, safe_top, maxf(safe_top, safe_end-height))).round()
	var layout := Rect2(at, Vector2(size.x,height))
	var choosing := actions.visible and previous_layout.position.is_finite() and get_global_rect().has_point(get_global_mouse_position())
	if choosing and Rect2(Vector2(0, safe_top), Vector2(extent.x, safe_end - safe_top)).encloses(Rect2(previous_layout.position, layout.size)):
		layout.position = previous_layout.position
	if layout != previous_layout or not is_equal_approx(size.y,height):
		previous_layout = layout
		size.y = height
		position = layout.position
	var tail_length := length

	var inset = 7.0 if compact else 14.0
	var tip = clampf(center.x - position.x, inset, size.x - inset)
	var base = size.y - 2 if above else 2.0
	var end = base + tail_length if above else base - tail_length
	var half_width = 4.0 if compact else 9.0
	var geometry := Vector3(roundf(tip), base, end)
	if geometry != last_tail:
		last_tail = geometry
		tail.polygon = PackedVector2Array([Vector2(geometry.x - half_width, base), Vector2(geometry.x + half_width, base), Vector2(geometry.x, end)])
	tail.visible = on_screen and absf(center.x - position.x - tip) < 12
