extends RefCounted

const PATH := "user://tavern_preferences.cfg"
static var pause_on_blur := true
static var auto_ultimate := false
static var ui_scale := 1.
static var enhanced_lighting := true
static var loaded := false

static func load_once() -> void:
	if loaded: return
	loaded = true
	if "--ui-test" in OS.get_cmdline_user_args(): return
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK: return
	pause_on_blur = bool(cfg.get_value("play","pause_on_blur",true))
	auto_ultimate = bool(cfg.get_value("play","auto_ultimate",false))
	ui_scale = clampf(float(cfg.get_value("display","ui_scale",1.)),.9,1.5)
	enhanced_lighting = bool(cfg.get_value("display", "enhanced_lighting", true))

static func save() -> void:
	if "--ui-test" in OS.get_cmdline_user_args(): return
	var cfg := ConfigFile.new()
	cfg.set_value("play","pause_on_blur",pause_on_blur)
	cfg.set_value("play","auto_ultimate",auto_ultimate)
	cfg.set_value("display","ui_scale",ui_scale)
	cfg.set_value("display", "enhanced_lighting", enhanced_lighting)
	cfg.save(PATH)
