extends CenterContainer

const Style = preload("res://scripts/ui/style.gd")
const Icon = preload("res://scripts/ui/ui_icon.gd")
const SECTIONS = {
	"cashier_front": "coins", "cashier": "reputation", "trophy_shop": "trophy",
	"trophy_bag": "trophy", "decor_shop": "star_outline", "purchase": "coins", "buy": "recipe", "menu": "recipe",
	"offer_details":"coins", "collection": "recipe", "settings": "settings", "crew_setup": "chef", "key_settings": "keys", "handbook": "recipe", "report": "income", "report_history": "history",
	"plot_unlock": "expand", "major_event": "alert", "restart": "door", "restore_error": "lock", "config_error": "alert",
}

@onready var panel: PanelContainer = %Plate
@onready var scroll: ScrollContainer = %Scroll
@onready var body: VBoxContainer = %Body
@onready var header: MarginContainer = %Header
@onready var feedback: Label = %Feedback
var preferred_width: float
var motion: Tween
var closing := false
var event_page := false
var show_art_motion := false

func build(kind: String, caption: String, width: float, dismiss: Callable) -> void:
	theme = Style.list_theme()
	preferred_width = width
	event_page = kind == "major_event"
	if event_page:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
		scroll.focus_mode = Control.FOCUS_ALL
		scroll.gui_input.connect(_scroll_event)
		var bar := scroll.get_v_scroll_bar()
		bar.custom_minimum_size.x = 16
		for state in ["grabber","grabber_highlight","grabber_pressed"]:
			var thumb := Style.frame(Color("e5bf7c") if state=="grabber" else Color("ffdda0"), Style.GOLD, 6, 4)
			thumb.set_texture_margin(SIDE_TOP, 7)
			thumb.set_texture_margin(SIDE_BOTTOM, 7)
			bar.add_theme_stylebox_override(state,thumb)
		get_parent_control().resized.connect(_fit_event_width)
		_fit_event_width()
	show_art_motion = kind in ["report", "major_event"]
	var accent := Style.GOLD
	if kind in ["restart", "restore_error", "config_error"]: accent = Style.RED
	elif kind in ["cashier", "plot_unlock"]: accent = Style.GREEN
	panel.add_theme_stylebox_override("panel", Style.art_plate())
	# Preserve the proportions of the central lozenge. Only the two engraved
	# lines stretch as the report or a narrow modal changes width.
	for region: Rect2 in [Rect2(0,429,670,166),Rect2(670,429,196,166),Rect2(866,429,670,166)]:
		var strip := AtlasTexture.new()
		strip.atlas = Style.GOLD_THREAD.atlas
		strip.region = region
		strip.filter_clip = true
		var part := TextureRect.new()
		part.texture = strip
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		part.custom_minimum_size.x = 33. if region.size.x == 196. else 0.
		part.size_flags_horizontal = Control.SIZE_FILL if region.size.x == 196. else Control.SIZE_EXPAND_FILL
		%GoldThread.add_child(part)
	%Seal.add_child(Icon.make(SECTIONS.get(kind, "recipe"), accent, 26))
	%Heading.text = caption
	%Heading.add_theme_font_size_override("font_size", 31 if kind in ["settings", "report", "major_event"] else 25)
	if TranslationServer.get_locale().begins_with("en"):
		%Heading.add_theme_font_override("font", Style.DISPLAY_FONT)
	%Close.visible = kind not in ["report", "restore_error", "config_error"]
	Style.close_button(%Close)
	%Close.get_parent().move_child(%Close,0)
	%Close.pressed.connect(dismiss)
	feedback.add_theme_color_override("font_color", Style.RED)
	%Inset.minimum_size_changed.connect(_fit)
	resized.connect(_fit)
	_fit()
	_focus_first.call_deferred()

func animate_in(backdrop: ColorRect, backdrop_opacity: float) -> void:
	position.y = 23.0
	modulate.a = .12
	backdrop.modulate.a = backdrop_opacity
	motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var settle := .38 if show_art_motion else .25
	motion.tween_property(self, "position:y", 0.0, settle).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	motion.tween_property(self, "modulate:a", 1.0, .20)
	motion.tween_property(backdrop, "modulate:a", 1.0, .22)
	if show_art_motion: _reveal_art.call_deferred()

func _reveal_art() -> void:
	if closing or DisplayServer.get_name() == "headless": return
	var burst := Style.REVEAL.instantiate() as Node2D
	%Seal.add_child(burst)
	burst.position = Vector2(16, 22)

func animate_out(backdrop: ColorRect, finished: Callable) -> void:
	if motion != null and motion.is_valid(): motion.kill()
	closing = true
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	motion.tween_property(self, "position:y", 11.0, .15)
	motion.tween_property(self, "modulate:a", 0.0, .15)
	motion.tween_property(backdrop, "modulate:a", 0.0, .15)
	motion.finished.connect(finished)

func _fit_event_width() -> void:
	if not is_inside_tree(): return
	anchor_left = .38 if get_parent_control().size.x >= 1000. else 0.
	offset_right = -14. if anchor_left > 0. else 0.

func pin_event_action(button: Button) -> void:
	button.reparent(%Footer, false)
	%Footer.show()
	_fit.call_deferred()

func _scroll_event(event: InputEvent) -> void:
	if not event.is_pressed() or not scroll.has_focus(): return
	var step := maxf(36., scroll.size.y * .13)
	if event.is_action_pressed("ui_down",true): scroll.scroll_vertical += roundi(step)
	elif event.is_action_pressed("ui_up",true): scroll.scroll_vertical -= roundi(step)
	elif event.is_action_pressed("ui_page_down",true): scroll.scroll_vertical += roundi(scroll.size.y*.85)
	elif event.is_action_pressed("ui_page_up",true): scroll.scroll_vertical -= roundi(scroll.size.y*.85)
	else: return
	scroll.accept_event()

func _fit() -> void:
	panel.custom_minimum_size.x = minf(preferred_width, maxf(1, size.x - 40))
	var available = maxf(40, size.y - header.get_combined_minimum_size().y - 50)
	if %Footer.visible: available -= %Footer.get_combined_minimum_size().y
	if feedback.visible: available -= feedback.get_combined_minimum_size().y
	scroll.custom_minimum_size.y = minf(scroll.get_child(0).get_combined_minimum_size().y, maxf(24.,available))

func show_error(message: String) -> void:
	feedback.text = message
	feedback.visible = not message.is_empty()
	_fit()

func _focus_first() -> void:
	if not is_visible_in_tree() or closing: return
	if event_page:
		scroll.grab_focus()
		return
	var focused = get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused): return
	var fallback: Button
	for button: Button in find_children("*", "Button", true, false):
		if not button.is_visible_in_tree() or button.disabled or button == %Close: continue
		if not fallback: fallback = button
		if button.has_meta("primary_action"):
			button.grab_focus()
			return
	if fallback: fallback.grab_focus()
	elif %Close.visible: %Close.grab_focus()
