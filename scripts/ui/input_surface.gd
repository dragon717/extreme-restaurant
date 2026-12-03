extends Node

signal device_changed
signal safe_area_changed
static var safe_insets := Vector4.ZERO
const SAFE_CONTENT := &"canyon_safe_content"
static var mode := "keyboard"
static var family := "xbox"
var touch := false
var web_text_input: JavaScriptObject
var _pending_fit := false
var initial_size := true
const Preferences = preload("res://scripts/core/game_preferences.gd")
const DESKTOP_MIN := Vector2i(820,600)
const TOUCH_MIN := Vector2i(350,320)
var size_notice: PanelContainer
var size_label: Label
var at_native_limit := false
var hint_stamp := 0
static var keys: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/input_keycaps.json"))
static var glyphs := {}

func _ready() -> void:
	Preferences.load_once()
	if OS.has_feature("web"):
		var browser := JavaScriptBridge.get_interface("window")
		touch = browser.navigator.maxTouchPoints > 0 or browser.matchMedia("(any-pointer: coarse)").matches
		if touch:
			web_text_input = JavaScriptBridge.create_callback(_web_text_edited)
			JavaScriptBridge.get_interface("document").addEventListener("input", web_text_input, true)
	else: touch = DisplayServer.is_touchscreen_available()
	get_tree().node_added.connect(_new_control)
	if touch: mode = "touch"
	get_window().size_changed.connect(_request_fit)
	if get_window().has_signal("dpi_changed"): get_window().connect("dpi_changed",_request_fit)
	_request_fit()

func _exit_tree() -> void:
	if web_text_input != null:
		JavaScriptBridge.get_interface("document").removeEventListener("input", web_text_input, true)

func _web_text_edited(args: Array) -> void:
	# Godot 4.6.3 clears LineEdit before comparing the new virtual-keyboard text.
	# Clearing the last character changes the field but skips its text_changed signal.
	var target: JavaScriptObject = args[0].target
	var field := get_viewport().gui_get_focus_owner() as LineEdit
	if field != null and target.tagName == "INPUT" and target.value == "" and not field.text.is_empty():
		_notify_web_clear.call_deferred(weakref(field))

func _notify_web_clear(ref: WeakRef) -> void:
	var field := ref.get_ref() as LineEdit
	if field != null and field.text.is_empty():
		field.text_changed.emit("")

func _request_fit() -> void:
	if _pending_fit: return
	_pending_fit = true
	_fit.call_deferred()

func _fit() -> void:
	_pending_fit = false
	var win := get_window()
	var points := Vector2i.ZERO
	var insets := Vector4.ZERO
	if OS.has_feature("web"):
		# The canvas backing store can be 2x or 3x the CSS viewport in points.
		var browser := JavaScriptBridge.get_interface("window")
		var doc := JavaScriptBridge.get_interface("document")
		var rect: JavaScriptObject = doc.querySelector("canvas").getBoundingClientRect()
		var probe: JavaScriptObject = doc.getElementById("canyon-safe-area")
		if probe == null:
			probe = doc.createElement("div")
			probe.id = "canyon-safe-area"
			probe.style.cssText = "position:fixed;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)"
			doc.body.appendChild(probe)
		var padding: JavaScriptObject = browser.getComputedStyle(probe)
		points = Vector2i(roundi(rect.width), roundi(rect.height))
		insets = Vector4(
			maxf(0., str(padding.paddingLeft).to_float() - rect.left),
			maxf(0., str(padding.paddingTop).to_float() - rect.top),
			maxf(0., str(padding.paddingRight).to_float() - (browser.innerWidth - rect.right)),
			maxf(0., str(padding.paddingBottom).to_float() - (browser.innerHeight - rect.bottom))
		)
	elif OS.has_feature("mobile"):
		var scale_factor := maxf(1.,DisplayServer.screen_get_scale())
		points = Vector2i(Vector2(win.size) / scale_factor)
		var window_bounds := Rect2i(win.position,win.size)
		var safe := DisplayServer.get_display_safe_area().intersection(window_bounds)
		if safe.has_area():
			var leading := safe.position-window_bounds.position
			var trailing := window_bounds.end-safe.end
			insets = Vector4(leading.x,leading.y,trailing.x,trailing.y)/scale_factor
	elif DisplayServer.get_name() != "headless":
		var density := maxf(1., DisplayServer.screen_get_scale(win.current_screen))
		points = Vector2i((Vector2(win.size)/density).round())
		var usable := DisplayServer.screen_get_usable_rect(win.current_screen).size
		win.min_size = Vector2i((Vector2(DESKTOP_MIN)*density).ceil()).min(usable)
		if initial_size and density>1. and win.mode==Window.MODE_WINDOWED and win.size.x==1440 and not "--resolution" in OS.get_cmdline_args() and not "--ui-test" in OS.get_cmdline_user_args():
			win.size=Vector2i((Vector2(1160,740)*density).round()).min(Vector2i(Vector2(usable)*.92))
			points=Vector2i((Vector2(win.size)/density).round())
		initial_size=false
	if points.x > 0 and points.y > 0:
		var min_points := TOUCH_MIN if touch else DESKTOP_MIN
		_window_hint(points,min_points,not OS.has_feature("web") and not touch)
		var zoom := Preferences.ui_scale
		points = Vector2i((Vector2(points)/zoom).round())
		insets /= zoom
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		if win.content_scale_size != points: win.content_scale_size = points
	if safe_insets != insets:
		safe_insets = insets
		for control in get_tree().get_nodes_in_group(SAFE_CONTENT): _apply_safe_rect(control)
		safe_area_changed.emit()

func _window_hint(points: Vector2i, minimum: Vector2i, constrained: bool) -> void:
	var too_small := points.x < minimum.x or points.y < minimum.y
	if constrained:
		var reached:=points.x<=minimum.x or points.y<=minimum.y
		if reached and at_native_limit:return
		at_native_limit=reached
		too_small=reached
	if too_small and size_notice == null:
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		size_notice = PanelContainer.new()
		size_notice.add_theme_stylebox_override("panel", preload("res://scripts/ui/style.gd").standard_a(.95,12,6))
		size_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(size_notice)
		size_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		size_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
		size_label = Label.new()
		size_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		size_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		size_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_notice.add_child(size_label)
	if size_notice != null:
		size_notice.visible = too_small
		if too_small:
			size_label.custom_minimum_size.x = clampf(points.x / Preferences.ui_scale-60.,100.,440.)
			size_label.text = tr("请放大游戏窗口或旋转设备，建议至少 %d × %d。") % [minimum.x,minimum.y]
			size_notice.offset_top = safe_insets.y+6.
			size_notice.reset_size()
			if constrained:
				hint_stamp+=1
				var stamp:=hint_stamp
				get_tree().create_timer(3.).timeout.connect(func():
					if stamp==hint_stamp:size_notice.hide()
				)

static func _apply_safe_rect(control: Control) -> void:
	control.offset_left = safe_insets.x
	control.offset_top = safe_insets.y
	control.offset_right = -safe_insets.z
	control.offset_bottom = -safe_insets.w

static func contain(control: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control.add_to_group(SAFE_CONTENT)
	_apply_safe_rect(control)

static func mount(parent: Node, child: Control) -> void:
	var safe := Control.new()
	safe.name = "SafeContent"
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(safe)
	contain(safe)
	safe.add_child(child)
	child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _new_control(node: Node) -> void:
	if node is BaseButton and not node.focus_entered.is_connected(_show_focus_cap.bind(node)):
		node.button_down.connect(preload("res://scripts/ui/style.gd").press_feedback.bind(node))
		node.focus_entered.connect(_show_focus_cap.bind(node))
		node.focus_exited.connect(_hide_focus_cap.bind(node))
	if node is Button or (touch and (node is LineEdit or node is Slider)):
		_size_target.call_deferred(weakref(node))

func _size_target(ref: WeakRef) -> void:
	var control := ref.get_ref() as Control
	if control == null or not control.is_inside_tree() or control.get_viewport() != get_window(): return
	# Plain text actions take their size from the localized shaped label and
	# theme margins. Portrait slots, custom card rows and spatial signs have
	# their own geometry.
	if control is Button and control.has_meta("primary_action") and control.get_parent() is VBoxContainer:
		control.size_flags_horizontal = Control.SIZE_FILL
	if touch:
		control.custom_minimum_size = control.custom_minimum_size.max(Vector2(44,44))

func _input(event: InputEvent) -> void:
	var next := mode
	var device_family := family
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > .35):
		next = "gamepad"
		var label := Input.get_joy_name(event.device).to_lower()
		device_family = "ps" if "playstation" in label or "dualsense" in label or "dualshock" in label else ("switch" if "nintendo" in label or "joy-con" in label else "xbox")
	elif event is InputEventScreenTouch or event is InputEventScreenDrag: next = "touch"
	elif event is InputEventKey: next = "keyboard"
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION and event.device != -7:
		if event is InputEventMouseButton or event.relative.length_squared() > 4.: next = "keyboard"
	if mode != next or family != device_family:
		mode = next
		family = device_family
		device_changed.emit()
		var focus := get_viewport().gui_get_focus_owner()
		if focus is BaseButton: _show_focus_cap(focus)

func _hide_focus_cap(button: BaseButton) -> void:
	var cap := button.get_node_or_null("FocusInputCap") as TextureRect
	if cap != null: cap.hide()

func _show_focus_cap(button: BaseButton) -> void:
	if mode == "touch" or button.disabled:
		_hide_focus_cap(button)
		return
	var cap := button.get_node_or_null("FocusInputCap") as TextureRect
	if cap == null:
		cap = TextureRect.new()
		cap.name = "FocusInputCap"
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cap.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		button.add_child(cap)
		cap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		cap.offset_left = -25.
		cap.offset_right = -2.
		cap.offset_top = 1.
		cap.offset_bottom = 21.
	cap.texture = pad(0) if mode == "gamepad" else keycap(KEY_ENTER)
	cap.show()

static func keycap(key: int) -> Texture2D:
	var label: String = {KEY_ESCAPE:"Esc",KEY_SPACE:"Space",KEY_BACKSPACE:"Back",KEY_ENTER:"Enter",KEY_LEFT:"←",KEY_RIGHT:"→",KEY_UP:"↑",KEY_DOWN:"↓"}.get(key, OS.get_keycode_string(key))
	if not keys.has(label): return null
	if not glyphs.has(label):
		var rect: Array = keys[label]
		var atlas := AtlasTexture.new()
		atlas.atlas = load("res://assets/input/keyboard-mouse.png")
		atlas.region = Rect2(rect[0],rect[1],rect[2],rect[3])
		glyphs[label] = atlas
	return glyphs[label]

static func pad(index: int) -> Texture2D:
	var id := family + str(index)
	if not glyphs.has(id):
		var texture := load("res://assets/input/%s.png" % family) as Texture2D
		var cell := texture.get_size() / Vector2(8,4)
		var region := AtlasTexture.new()
		region.atlas = texture
		region.region = Rect2(Vector2(index%8,floori(index/8.0))*cell,cell)
		glyphs[id] = region
	return glyphs[id]

static func diagram() -> Texture2D:
	var art: String = {"ps":"dualsense-front","switch":"switch2-front","xbox":"x25-front"}[family]
	return load("res://assets/input/%s.png" % art)
