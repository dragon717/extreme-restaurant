extends VBoxContainer

const Story = preload("res://scripts/core/story_covers.gd")
signal finished

var _keys: Array[String]
var _at := 0
var _date: int
var _cache: Story.ArtCache
var _art := TextureRect.new()
var _heading := Label.new()
var _copy := Label.new()
var _next := Button.new()
var _fade: Tween

func setup(keys: Array[String], day: int, cache: Story.ArtCache) -> void:
	_keys = keys
	_date = day
	_cache = cache
	name = "StoryCover"
	add_theme_constant_override("separation", 10)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.custom_minimum_size.y = clampf(get_viewport_rect().size.y * .46, 230.0, 430.0)
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	_heading.add_theme_font_size_override("font_size", 24)
	_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_heading)
	_copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_copy)
	_next.custom_minimum_size.y = 42
	_next.pressed.connect(_advance)
	add_child(_next)
	_show_current()
	_next.grab_focus.call_deferred()

func _show_current() -> void:
	var key := _keys[_at]
	var words := Story.copy_for(key)
	_heading.text = tr("第 %d 天 · %s") % [_date, tr(str(words[0]))]
	_copy.text = tr(str(words[1]))
	_next.text = tr("下一幕  %d / %d") % [_at + 1, _keys.size()] if _at + 1 < _keys.size() else tr("打开营业复盘")
	if _fade != null and _fade.is_running(): _fade.kill()
	_art.texture = null
	_art.modulate.a = 0.0
	_cache.request(key)
	set_process(true)
	_process(0.0)

func _process(_delta: float) -> void:
	if _cache == null or _keys.is_empty(): return
	_cache.poll()
	var key := _keys[_at]
	if not _cache.ready.has(key): return
	_art.texture = _cache.ready[key]
	_art.visible = _art.texture != null
	if _art.visible:
		_fade = create_tween()
		_fade.tween_property(_art, "modulate:a", 1.0, .22)
	set_process(false)

func _advance() -> void:
	_at += 1
	if _at >= _keys.size():
		set_process(false)
		finished.emit()
		return
	_art.show()
	_show_current()
