extends RefCounted
const SHEETS := {
	"rift":preload("res://assets/recipes/menu-rift.webp"),
	"private":preload("res://assets/recipes/menu-private.webp"),
	"starred":preload("res://assets/recipes/menu-starred.webp")
}
const INK := Color("392a20")
static var served_art := {}
static var order_slip := preload("res://scripts/ui/ui_icon.gd").texture_for("recipe")
static func image(id: String) -> Texture2D:
	if not served_art.has(id):
		var path := "res://assets/recipes/%s.webp" % id
		served_art[id] = load(path) if ResourceLoader.exists(path) else null
	return served_art[id]

static func photo(id: String, extent := 64.) -> TextureRect:
	var tile:=TextureRect.new()
	tile.texture=image(id)
	tile.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	tile.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tile.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tile.custom_minimum_size=Vector2.ONE*extent
	tile.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return tile

static func page(parent: Control, tier := "rift") -> VBoxContainer:
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(center)
	var book := TextureRect.new()
	book.name = "MenuBook"
	book.texture = SHEETS[tier]
	book.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(book)
	var body := ScrollContainer.new()
	body.name = "PrintedPage"
	body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.follow_focus = true
	book.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.anchor_left = .105
	body.anchor_top = .085
	body.anchor_right = .83
	body.anchor_bottom = .92
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",10)
	body.add_child(rows)
	var fit := func():
		var screen := center.get_viewport_rect().size
		var ratio := book.texture.get_size().aspect()
		var height := minf(clampf(screen.y-190.,305.,610.), maxf(150.,screen.x-90.)/ratio)
		book.custom_minimum_size = Vector2(roundf(height*ratio),roundf(height))
	center.get_viewport().size_changed.connect(fit)
	center.tree_exiting.connect(func():
		if center.get_viewport().size_changed.is_connected(fit): center.get_viewport().size_changed.disconnect(fit)
	)
	fit.call()
	return rows
