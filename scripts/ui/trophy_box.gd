extends VBoxContainer

const Style = preload("res://scripts/ui/style.gd")
const Trophies = preload("res://scripts/core/trophies.gd")
const TrophyArt = preload("res://scripts/visuals/trophy_art.gd")
const Grid = preload("res://scripts/core/layout.gd")

signal coffer_unsealed
signal coffer_charged(tier: int)
signal draw_requested
signal bag_requested
signal place_requested(facility_id: String)

var sim
var opening := false
var reel := Reel.new()
var buy: Button
var skip: Button
var bag: Button
var place: Button
var balance: Label
var ledger: Label
var effect: Label
var prize: Label
var odds_labels: Array[Label] = []

func _ready() -> void:
	name = "TrophyBoxContents"
	add_theme_constant_override("separation", 11)
	var header := HBoxContainer.new()
	add_child(header)
	ledger = Style.text("", 14, Style.MUTED)
	ledger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(ledger)
	balance = Style.readout(header, "coins", "", "当前金币余额", Style.GOLD)
	reel.custom_minimum_size.y = 248
	reel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reel.clip_contents = true
	add_child(reel)
	reel.opened.connect(_finish_opening)
	reel.unsealed.connect(coffer_unsealed.emit)
	reel.tier_reached.connect(coffer_charged.emit)
	var probabilities := HBoxContainer.new()
	probabilities.add_theme_constant_override("separation", 6)
	add_child(probabilities)
	for grade in range(1, 6):
		var tint = Trophies.grade_color(grade)
		var label = Style.text("", 14, tint)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.tooltip_text = tr("营业日越晚、累计开箱越多，高品质越常见。")
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		probabilities.add_child(label)
		odds_labels.append(label)
	var hint := VBoxContainer.new()
	hint.add_theme_constant_override("separation", 3)
	add_child(hint)
	prize = Style.text("", 18, Style.INK)
	hint.add_child(prize)
	effect = Style.text("", 14, Style.MUTED, true)
	hint.add_child(effect)
	var actions := HFlowContainer.new()
	add_child(actions)
	buy = Style.button("", true)
	buy.name = "OpenTrophyBox"
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.pressed.connect(draw_requested.emit)
	actions.add_child(buy)
	skip = Style.button("跳过动效")
	skip.name = "SkipTrophyOpening"
	skip.pressed.connect(reel.finish)
	actions.add_child(skip)
	place = Style.button("摆放奖杯")
	place.name = "PlaceDrawnTrophy"
	place.pressed.connect(_place)
	actions.add_child(place)
	bag = Style.button("奖杯背包")
	bag.name = "OpenDrawTrophyBag"
	bag.pressed.connect(bag_requested.emit)
	actions.add_child(bag)

func configure(simulation) -> void:
	sim = simulation
	if not sim.last_trophy_id.is_empty(): reel.show_reward(sim.relic_defs[sim.last_trophy_id])
	refresh()

func refresh(offer: Dictionary = {}) -> void:
	var quote = sim.trophy_box_offer() if offer.is_empty() else offer
	balance.text = tr("%d 金币") % sim.gold
	ledger.text = tr("今晚第 %d 箱 · 累计 %d 箱") % [sim.trophy_draws_today + (0 if opening else 1), sim.trophy_draws_total]
	ledger.tooltip_text = tr("每开一箱，今晚下一箱更贵。次日恢复首箱价。")
	for index in odds_labels.size():
		var chance = float(quote.odds[index])
		var amount = "%.2f%%" % chance if chance > 0.0 and chance < 1.0 else "%.1f%%" % chance
		odds_labels[index].text = "%s  %s" % [Trophies.grade_name(index+1), amount]
	var price = int(quote.gold)
	var empty = int(quote.remaining) == 0
	buy.disabled = opening or empty or sim.gold < price
	buy.text = tr("开箱中…") if opening else (tr("奖杯已集齐") if empty else tr("打开盲盒 · %d 金币") % price)
	buy.tooltip_text = (tr("还差 %d 金币") % (price - sim.gold)) if sim.gold < price and not empty and not opening else ""
	buy.mouse_filter = Control.MOUSE_FILTER_IGNORE if opening else Control.MOUSE_FILTER_STOP
	skip.visible = opening
	bag.disabled = opening
	place.hide()
	if opening:
		prize.text = tr("奖杯即将揭晓")
		prize.add_theme_color_override("font_color", Style.INK)
		effect.text = tr("即使关闭页面，开出的奖杯也会留在背包。")
	elif sim.last_trophy_id.is_empty():
		prize.text = tr("展廊收藏")
		prize.add_theme_color_override("font_color", Style.INK)
		effect.text = tr("开出未收藏的奖杯，放进展廊即可生效。")
	else:
		var trophy = sim.relic_defs[sim.last_trophy_id]
		prize.text = tr("%s · %s品质") % [tr(trophy.name), Trophies.grade_name(int(trophy.rarity))]
		prize.add_theme_color_override("font_color", Trophies.grade_color(int(trophy.rarity)))
		effect.text = Trophies.description(trophy)
		var id = "trophy_" + sim.last_trophy_id
		var facility = Grid.find(sim.layout, id)
		place.visible = not Grid.placed(facility)
		place.disabled = Grid.facilities(sim.layout, "trophy").size() >= int(sim.attributes.relic_slots)
		place.tooltip_text = tr("展示位已满，可在奖杯背包收起现有奖杯") if place.disabled else tr("到展廊选择展示位置")

func animate_opening(result: Dictionary, offer: Dictionary) -> void:
	opening = true
	refresh(offer)
	reel.open_coffer(sim.relic_defs[result.id])

func _finish_opening() -> void:
	opening = false
	refresh()

func _place() -> void:
	if not opening and not sim.last_trophy_id.is_empty():
		place_requested.emit("trophy_" + sim.last_trophy_id)

class Reel extends Control:
	signal opened
	signal unsealed
	signal tier_reached(tier: int)

	const CHARGE := preload("res://assets/audio/hextech/charge.wav")
	const LATCH := preload("res://assets/audio/hextech/latch.wav")
	const AWARDS := [preload("res://assets/audio/hextech/reveal-1.wav"),preload("res://assets/audio/hextech/reveal-2.wav"),preload("res://assets/audio/hextech/reveal-3.wav"),preload("res://assets/audio/hextech/reveal-4.wav"),preload("res://assets/audio/hextech/reveal-5.wav")]
	var lock_sound := AudioStreamPlayer.new()
	var sparks := CPUParticles2D.new()
	var glints := CPUParticles2D.new()
	var light_column := TextureRect.new()

	var font: Font
	var pending_reward: Dictionary = {}
	var reward: Dictionary = {}
	var rolling := false
	var motion: Tween
	var click := AudioStreamPlayer.new()
	var chime := AudioStreamPlayer.new()
	const CASE = preload("res://assets/interface/hextech-coffer.webp")
	var case_art := TextureRect.new()
	var core_material := ShaderMaterial.new()
	var released := false
	var charge := 0.0:
		set(value):
			charge = value
			queue_redraw()
	var stage_box: StyleBox
	var lid_phase := 0.0:
		set(value):
			lid_phase = value
			queue_redraw()
	var shine := 1.0:
		set(value):
			shine = value
			queue_redraw()

	func _ready() -> void:
		name = "TrophyReel"
		font = Style.font()
		stage_box = Style.art_plate()
		core_material.shader = preload("res://scripts/ui/hextech_core.gdshader")
		case_art.material = core_material
		case_art.texture = CASE
		case_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		case_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(case_art)
		resized.connect(queue_redraw)
		for player in [click,chime,lock_sound]:
			player.bus = &"Interface"
			if OS.has_feature("web"): player.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
		click.volume_db = -8.
		chime.volume_db = -5.
		lock_sound.volume_db = -6.
		lock_sound.stream = LATCH
		add_child(lock_sound)
		var additive:=CanvasItemMaterial.new()
		additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
		light_column.texture=preload("res://assets/abilities/shaft.webp")
		light_column.material=additive
		light_column.mouse_filter=Control.MOUSE_FILTER_IGNORE
		light_column.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		light_column.z_index=1
		add_child(light_column)
		light_column.hide()
		for emitter in [sparks,glints]:
			emitter.emitting=false
			emitter.one_shot=true
			emitter.z_index=2
			emitter.material=additive
			emitter.amount=30 if emitter==sparks else 16
			emitter.lifetime=.62
			emitter.explosiveness=.94
			emitter.direction=Vector2.UP
			emitter.spread=95.
			emitter.gravity=Vector2(0,110)
			emitter.initial_velocity_min=38.
			emitter.initial_velocity_max=125.
			emitter.scale_amount_min=.012
			emitter.scale_amount_max=.052
			emitter.texture=preload("res://assets/abilities/crystal.webp") if emitter==sparks else preload("res://assets/abilities/brass.webp")
			add_child(emitter)
		add_child(click)
		add_child(chime)

	func show_reward(item: Dictionary) -> void:
		reward = item
		charge = float(item.rarity)
		lid_phase = 3.
		shine = 1.0

	func open_coffer(item: Dictionary) -> void:
		if rolling: return
		if motion != null and motion.is_valid(): motion.kill()
		pending_reward = item
		reward = {}
		rolling = true
		released = false
		lid_phase = 0.
		charge = 0.
		light_column.hide()
		click.stream = CHARGE
		motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		for grade in range(1, int(item.rarity)+1):
			motion.tween_callback(_charge_tier.bind(grade))
			motion.tween_property(self, "charge", float(grade), .38)
			motion.parallel().tween_property(self, "lid_phase", .72+.05*grade, .38)
			motion.tween_interval(.10+.025*grade)
		motion.tween_interval(.27)
		motion.tween_callback(_release_latch)
		motion.tween_property(self, "lid_phase", 3., .49).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		motion.tween_callback(finish)

	func _charge_tier(tier: int) -> void:
		click.pitch_scale = .78 + tier*.15
		click.play()
		_emit(sparks,Vector2(size.x*.49,size.y*.48),Trophies.grade_color(tier))
		tier_reached.emit(tier)

	func _release_latch() -> void:
		if released: return
		released = true
		lock_sound.play()
		_emit(glints,Vector2(size.x*.49,size.y*.51),Style.GOLD)
		unsealed.emit()

	func _charge_color() -> Color:
		var level := clampf(charge,1.,5.)
		return Trophies.grade_color(floori(level)).lerp(Trophies.grade_color(ceili(level)),smoothstep(0.,1.,fmod(level,1.)))

	func finish() -> void:
		if not rolling: return
		tier_reached.emit(int(pending_reward.rarity))
		_release_latch()
		rolling = false
		if motion != null and motion.is_valid(): motion.kill()
		show_reward(pending_reward)
		pending_reward = {}
		shine = 0.0
		var grade = int(reward.rarity)
		chime.stream = AWARDS[grade-1]
		click.stop()
		_emit(sparks,Vector2(size.x*.69,size.y*.48),Trophies.grade_color(grade))
		light_column.size=Vector2(size.y*.54,size.y*.8)
		light_column.position=Vector2(size.x*.69-light_column.size.x*.5,0)
		light_column.modulate=Color(Trophies.grade_color(grade),.44)
		light_column.show()
		var fade:=create_tween()
		fade.tween_property(light_column,"modulate:a",0.,.53)
		fade.tween_callback(light_column.hide)
		chime.play()
		motion = create_tween()
		motion.tween_property(self, "shine", 1.0, .58 + .17 * grade)
		opened.emit()

	func _emit(emitter: CPUParticles2D, at: Vector2, tint: Color) -> void:
		emitter.position=at
		emitter.color=tint
		emitter.restart()
		emitter.emitting=true

	func _draw() -> void:
		if font==null or size.x<2.:return
		draw_style_box(stage_box,Rect2(Vector2.ZERO,size))
		var h := minf(size.y*.94,size.x*.44)
		var reveal := 0. if reward.is_empty() else smoothstep(0.,.53,shine)
		var center := Vector2(size.x*lerpf(.49,.36,reveal),size.y*.51)
		var tint := _charge_color()
		var beat := sin(PI*fmod(charge,1.)) if rolling else 0.
		var scale_bump := 1. + .026*beat
		case_art.size = Vector2.ONE*h*scale_bump
		case_art.position = center-case_art.size*.5
		core_material.set_shader_parameter("lid_phase", lid_phase)
		core_material.set_shader_parameter("charged",1. if rolling or not reward.is_empty() else 0.)
		core_material.set_shader_parameter("core_color",tint)
		core_material.set_shader_parameter("prismatic",charge>=4.96)
		if rolling:
			var radius := h*(.43+.022*beat)
			for i in 6:
				var angle := TAU*float(i)/6.+charge*.40
				var color := Color(Trophies.PRISM[i]) if charge>=4.96 else tint
				draw_arc(center,radius,angle,angle+.74,14,Color(color,.49+.28*beat),2.,true)
				for spark in 3:
					var u := fposmod(charge*.89+spark*.33+i*.17,1.)
					var p := center+Vector2.from_angle(angle+u*.66)*radius*lerpf(1.42,.46,u)
					_diamond(p,1.3+u*2.3,Color(color,sin(PI*u)*.82))
		if not reward.is_empty():
			var prize_at := Vector2(size.x*.69,size.y*.53)
			var impact := sin(PI*minf(1.,shine*2.))
			if impact>.001:
				draw_circle(prize_at, h*(.20+.33*shine),Color(tint,impact*.21))
				draw_arc(prize_at,h*(.20+.64*shine),0.,TAU,48,Color(tint,.82*impact),1.+4.*impact,true)
			_draw_reward(prize_at)

	func _draw_reward(center: Vector2) -> void:
		var grade = int(reward.rarity)
		var tint = Trophies.grade_color(grade)
		var ease_out = 1.0 - pow(1.0 - shine, 3.0)
		var still = minf(1.0, shine * 3.0)
		var ring_count = 1 + grade
		for i in ring_count:
			var radius = 48.0 + i * (12.0 if grade < 4 else 13.5) + (1.0 - still) * 11.0
			var glow_tint = Color(Trophies.PRISM[i % Trophies.PRISM.size()]) if grade == 5 else tint
			draw_circle(center, radius, Color(glow_tint, (.13 + .019 * grade) * still), false, 1.2, true)
			if i > 0 and grade >= 3:
				draw_arc(center, radius, i * .92 - shine * 1.5, i * .92 - shine * 1.5 + 1.18, 24, Color(glow_tint, .51 * still), 2, true)
		if grade >= 4:
			_draw_rays(center, grade, ease_out)
		var particle_count = [7, 14, 25, 43, 64][grade - 1]
		for i in particle_count:
			var angle = i * 2.39996
			var distance = (39.0 + float(i * 37 % 70)) * (ease_out * .76 + .24)
			var point = center + Vector2.from_angle(angle) * distance
			var glitter = Color(Trophies.PRISM[i % Trophies.PRISM.size()]) if grade == 5 else tint.lightened(.2)
			var opacity = (.28 + .44 * sin(angle + shine * 7.0) ** 2.0) * still
			if i % 3 == 0:
				_diamond(point, 2.0 + .22 * grade, Color(glitter, opacity))
			else:
				draw_circle(point, 1.05 + .17 * grade, Color(glitter, opacity), true, -1, true)
		_diamond(center, 47, Color(tint, .13))
		draw_set_transform(center + Vector2(0, -6), 0.0, Vector2.ONE * (1.04 + ease_out * .81))
		TrophyArt.paint(self, reward)
		draw_set_transform(Vector2.ZERO)
		_centered(tr("%s品质") % Trophies.grade_name(grade), Vector2(center.x, size.y - 38), 14, tint, 160)

	func _draw_rays(center: Vector2, grade: int, progress: float) -> void:
		var count = 11 if grade == 4 else 16
		for index in count:
			var angle = TAU * float(index) / count + progress * .32
			var tint = Style.GOLD if grade == 4 else Color(Trophies.PRISM[index % Trophies.PRISM.size()])
			var start = center + Vector2.from_angle(angle) * 29.0
			var ray = Vector2.from_angle(angle) * lerpf(size.y*.16, size.y*.36, progress)
			draw_colored_polygon(PackedVector2Array([start, start + ray + ray.orthogonal() * .042, start + ray - ray.orthogonal() * .057]), Color(tint, .10 if grade == 4 else .14))

	func _diamond(center: Vector2, radius: float, tint: Color) -> void:
		draw_colored_polygon(PackedVector2Array([center + Vector2.UP * radius, center + Vector2.RIGHT * radius, center + Vector2.DOWN * radius, center + Vector2.LEFT * radius]), tint)

	func _centered(label: String, at: Vector2, font_size: int, tint: Color, width: float) -> void:
		var step = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, at - Vector2(minf(step, width) * .5, 0.0), label, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, tint)
