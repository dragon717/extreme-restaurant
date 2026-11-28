extends Control

const Style = preload("res://scripts/ui/style.gd")
var day = 1
var phase = "NIGHT"
var progress = 0.0
var font: Font
var icon_motion: Tween
var rainy := false
var storm := false
var daylight := 0.0:
	set(value):
		daylight = value
		queue_redraw()

func _ready() -> void:
	font = Style.font()
	custom_minimum_size = Vector2(72, 60)
	mouse_filter = Control.MOUSE_FILTER_PASS

func set_state(value: int, mode: String, ratio: float) -> void:
	if day == value and phase == mode and is_equal_approx(progress, ratio): return
	if (phase == "DAY") != (mode == "DAY"):
		if icon_motion != null and icon_motion.is_valid(): icon_motion.kill()
		icon_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		icon_motion.tween_property(self, "daylight", 1.0 if mode == "DAY" else 0.0, .38)
	if mode=="DAY" and mode==phase and (icon_motion==null or not icon_motion.is_running()):
		daylight=1.-smoothstep(.64,.94,ratio)
	day = value
	phase = mode
	progress = ratio
	queue_redraw()

func set_weather(has_rain: bool, has_thunder: bool) -> void:
	if rainy == has_rain and storm == has_thunder: return
	rainy = has_rain
	storm = has_thunder
	queue_redraw()

const Icon = preload("res://scripts/ui/ui_icon.gd")

func _draw() -> void:
	if font == null: return
	var center := size * 0.5
	var icon_bounds := Rect2(center - Vector2(12,23), Vector2(24,24))
	if rainy:
		draw_texture_rect_region(Icon.SHEET, icon_bounds, Icon.region("rain"), Color("ddd6ff") if storm else Color.WHITE)
	else:
		_draw_moon(icon_bounds,1.-daylight)
		draw_texture_rect_region(Icon.SHEET, icon_bounds, Icon.region("sun"), Color(Color.WHITE, daylight))
	draw_string(font, Vector2(0, center.y + 18), tr("第 %d 天") % day, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Style.INK)

func _draw_moon(area: Rect2, opacity: float) -> void:
	if opacity<.01:return
	var center:=area.get_center()
	var radius:=area.size.y*.34
	var phase_angle:=TAU*fposmod(day-1.,29.53)/29.53
	var sign_x:=1. if phase_angle<=PI else -1.
	draw_circle(center,radius,Color("495974",opacity),true,-1,true)
	if absf(1.-cos(phase_angle))>.001:
		var lit:=PackedVector2Array()
		for i in 19:
			var v:=-1.+i/9.
			lit.append(center+Vector2(sign_x*sqrt(maxf(0.,1.-v*v)),v)*radius)
		for i in range(18,-1,-1):
			var v:=-1.+i/9.
			lit.append(center+Vector2(sign_x*cos(phase_angle)*sqrt(maxf(0.,1.-v*v)),v)*radius)
		draw_colored_polygon(lit,Color("e8e6cc",opacity))
	for offset in [Vector2(-1.3,-.6),Vector2(1.24,.55)]:
		draw_circle(center+offset*radius,1.1,Color("bfd5f2",opacity),true,-1,true)
