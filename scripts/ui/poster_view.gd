extends TextureRect
## Shared by the event announcement and the end-of-day story.
var opener := Button.new()
var viewer: Window

func _ready() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	opener.flat = true
	opener.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	opener.tooltip_text = tr("放大海报")
	opener.accessibility_name = opener.tooltip_text
	for state in ["normal", "hover", "pressed", "disabled"]:
		opener.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_child(opener)
	opener.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	opener.pressed.connect(_enlarge)
	opener.disabled = texture == null

func set_art(image: Texture2D) -> void:
	texture = image
	opener.disabled = image == null

func _enlarge() -> void:
	if texture == null or is_instance_valid(viewer): return
	viewer = Window.new()
	viewer.title = tr("海报")
	viewer.transient = true
	viewer.exclusive = true
	viewer.borderless = true
	add_child(viewer)
	var close := Button.new()
	close.text = "×"
	close.accessibility_name = tr("关闭海报")
	var shade := ColorRect.new()
	shade.color = Color("101619")
	viewer.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var art := TextureRect.new()
	art.texture = texture
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shade.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_close_viewer()
	)
	shade.add_child(close)
	close.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close.offset_left = -56
	close.offset_right = -8
	close.offset_top = 8
	close.offset_bottom = 56
	close.pressed.connect(_close_viewer)
	viewer.close_requested.connect(_close_viewer)
	viewer.window_input.connect(func(event):
		if event.is_action_pressed("ui_cancel"): _close_viewer()
	)
	viewer.popup_centered_ratio(.96)
	close.grab_focus()

func _close_viewer() -> void:
	if not is_instance_valid(viewer): return
	viewer.hide()
	viewer.queue_free()
	viewer = null
	opener.grab_focus()
