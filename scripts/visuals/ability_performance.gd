extends Control

const Crew = preload("res://scripts/core/crew_roster.gd")
const SOUNDS := {
	"beam":preload("res://assets/audio/abilities/beam.wav"),
	"dash":preload("res://assets/audio/abilities/dash.wav"),
	"familiar":preload("res://assets/audio/abilities/familiar.wav"),
	"fissure":preload("res://assets/audio/abilities/fissure.wav"),
	"nova":preload("res://assets/audio/abilities/nova.wav"),
	"orb":preload("res://assets/audio/abilities/orb.wav"),
	"rift":preload("res://assets/audio/abilities/rift.wav"),
	"sanctuary":preload("res://assets/audio/abilities/sanctuary.wav"),
	"spear":preload("res://assets/audio/abilities/spear.wav"),
	"storm":preload("res://assets/audio/abilities/storm.wav"),
	"tether":preload("res://assets/audio/abilities/tether.wav"),
	"wave":preload("res://assets/audio/abilities/wave.wav"),
	"wings":preload("res://assets/audio/abilities/wings.wav"),
}
const GLACIAL_STORM := preload("res://assets/abilities/glacial-storm.webp")
const SPELL_ART := {
	"wings":preload("res://assets/abilities/dash.webp"),
	"pyroclasm":preload("res://assets/abilities/pyroclasm.webp"),
	"dash":preload("res://assets/abilities/dash.webp"),
	"sanctuary":preload("res://assets/abilities/sanctuary.webp"),
	"nova":preload("res://assets/abilities/nova.webp"),
	"storm":preload("res://assets/abilities/storm.webp"),
	"familiar":preload("res://assets/abilities/familiar.webp"),
	"spear":preload("res://assets/abilities/spear.webp"),
	"wave":preload("res://assets/abilities/wave.webp"),
	"fissure":preload("res://assets/abilities/fissure.webp"),
	"tether":preload("res://assets/abilities/tether.webp"),
	"orb":preload("res://assets/abilities/orb.webp"),
	"rift":preload("res://assets/abilities/rift.webp"),
	"beam":preload("res://assets/abilities/beam.webp"),
}
const LIFE := 1.10
const MAX_CASTS := 5
const ART_HEADING := {"spear":0., "dash":0., "beam":0., "tether":-PI*.25, "wave":0.}
var voices: Array[AudioStreamPlayer] = []
var effects: Array[Dictionary] = []
var debug_targets := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 3
	for i in 4:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"Abilities"
		voice.volume_db = -12.0
		if OS.has_feature("web"): voice.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
		add_child(voice)
		voices.append(voice)

func cast(hero_id: String, origin: Vector2, cells: Array) -> void:
	var hero: Dictionary = Crew.PROFILES[hero_id]
	var form: String = hero.vfx
	var effect := {"form":form, "hero":hero_id, "start":origin, "cells":cells.duplicate(),
		"color":Color(hero.vfx_color), "pulses":int(hero.get("pulses",1)), "tick":get_parent().sim.tick}
	var board=get_parent()
	effect["lifetime"] = LIFE
	if hero_id == "pc_anivia":
		effect.lifetime = maxf(LIFE, (int(board.sim.ultimate_until.get("heat", board.sim.tick)) - board.sim.tick) * board.sim.tick_ms / 1000.)
	for staff:Dictionary in board.sim.staff:
		if staff.get("crew_id","")==hero_id:
			effect["caster"]="s_%d"%staff.id
			var actor=board.actors.get(effect.caster)
			if actor!=null:actor.cast_tick=board.sim.tick
			break
	var tracked := []
	for index in cells.size():
		tracked.append("g_%d"%board.sim.cast_guests[index] if index<board.sim.cast_guests.size() else "")
	effect["tracked"]=tracked
	if effects.size() >= MAX_CASTS: effects.pop_front()
	effects.append(effect)
	# A new cue can displace the oldest skill voice. Music and weather have
	# dedicated players and never compete with these four voices.
	var voice := voices[0]
	for candidate in voices:
		if not candidate.playing:
			voice = candidate
			break
		if candidate.get_playback_position() > voice.get_playback_position(): voice = candidate
	voice.stream = SOUNDS[form]
	voice.pitch_scale = .89 + float(hero.asset.hash() % 23) / 100.
	voice.play()
	queue_redraw()

func advance() -> void:
	var board = get_parent()
	if board.sim == null or board.sim.phase != "DAY":
		if not effects.is_empty(): effects.clear()
		visible = false
		return
	visible = board.roof_blend < .65 and board.overview_mix < .18
	if not visible: return
	var now: float = board.sim.tick + board._render_fraction()
	for index in range(effects.size() - 1, -1, -1):
		var effect := effects[index]
		if (now - float(effect.tick)) * board.sim.tick_ms >= float(effect.lifetime) * 1000.:
			effects.remove_at(index)
	queue_redraw()

func _draw() -> void:
	var board = get_parent()
	if board.sim == null or board.sim.phase != "DAY": return
	var unit: float = board._unit()
	var tick: float = board.sim.tick + board._render_fraction()
	for effect in effects:
		var elapsed := maxf(0., (tick - float(effect.tick)) * board.sim.tick_ms / 1000.)
		var t := clampf(elapsed / LIFE, 0., 1.)
		if t<.18 or not effect.has("release_cell"):
			effect.release_cell=board.actor_cells.get(effect.get("caster",""),effect.start)
		var source: Vector2 = _project_anchor(board,effect.release_cell,.75)
		var targets: Array[Vector2] = []
		for i in effect.cells.size():
			var cell:Vector2 = board.actor_cells.get(effect.tracked[i],effect.cells[i])
			targets.append(_project_anchor(board, cell, .04 if effect.hero == "pc_anivia" else .50))
		if targets.is_empty(): targets.append(source)
		var hit: Vector2 = targets[0]
		var alpha := 1. - smoothstep(.74, 1., t)
		if effect.hero == "pc_anivia":
			_draw_glacial_storm(hit, unit, elapsed, float(effect.lifetime))
		else:
			_draw_spell(effect, source, targets, unit, t, alpha)
		for target in targets:
			if debug_targets:
				draw_line(source,target,Color("59edce",.76),2.,true)
				draw_arc(target,unit*.25,0.,TAU,24,Color.WHITE,2.,true)
			if t>.62 and effect.hero != "pc_anivia":
				var impact:=smoothstep(.62,1.,t)
				draw_arc(target,unit*(.15+.53*impact),0.,TAU,30,Color(effect.color,1.-impact),2.,true)
		if t>.55 and alpha > 0.:
			var label:=tr(str(Crew.PROFILES[effect.hero].reference_skill))
			draw_string(preload("res://scripts/ui/style.gd").font(),hit-Vector2(75.,unit*(.65+t*.22)),label,HORIZONTAL_ALIGNMENT_CENTER,150,15,Color(1.,.91,.68,alpha))

func _draw_glacial_storm(target: Vector2, unit: float, elapsed: float, duration: float) -> void:
	var alpha := smoothstep(0., .14, elapsed) * (1. - smoothstep(duration - .48, duration, elapsed))
	var frame := floori(elapsed * 24.) % 32
	var tile := Vector2(GLACIAL_STORM.get_width() / 8., GLACIAL_STORM.get_height() / 4.)
	var region := Rect2(Vector2(frame % 8, floori(frame / 8.)) * tile, tile)
	var width := unit * lerpf(.72, 3.45, smoothstep(0., .48, elapsed))
	var area := Rect2(target - Vector2(.5, 151. / 256.) * width, Vector2.ONE * width)
	draw_texture_rect_region(GLACIAL_STORM, area, region, Color(1., 1., 1., alpha))

func _draw_spell(effect: Dictionary, source: Vector2, targets: Array[Vector2], unit: float, t: float, alpha: float) -> void:
	_paint(effect,source,targets,unit,t)
	var art := "pyroclasm" if effect.hero=="kilnkeeper" else str(effect.form)
	var texture:Texture2D=SPELL_ART[art]
	var hit:Vector2=targets[0]
	var travel:=smoothstep(.08,.67,t)
	var tip:=source.lerp(hit,travel)
	if effect.hero=="kilnkeeper":
		var hop:=minf(t,.9999)*targets.size()*2.
		var segment:=floori(hop)
		var stove:Vector2=targets[mini(floori(segment/2.),targets.size()-1)]
		var u:=fmod(hop,1.)
		tip=source.lerp(stove,u) if segment%2==0 else stove.lerp(source,u)
		tip.y-=unit*.65*sin(PI*u)
	var diameter:=unit*lerpf(.50,1.65,smoothstep(0.,.22,t))
	var direction := hit - source
	if ART_HEADING.has(art) and direction.length_squared() > .001:
		draw_set_transform(tip, direction.angle() - float(ART_HEADING[art]))
		draw_texture_rect(texture, Rect2(-Vector2.ONE * diameter * .5, Vector2.ONE * diameter), false, Color(1.,1.,1.,alpha))
		draw_set_transform(Vector2.ZERO)
	else:
		draw_texture_rect(texture, Rect2(tip - Vector2.ONE * diameter * .5, Vector2.ONE * diameter), false, Color(1.,1.,1.,alpha))

func _project_anchor(board, cell: Vector2, height: float) -> Vector2:
	if board.district_3d!=null:
		var foot:=preload("res://scripts/visuals/canyon_plan.gd").foot_point(cell,float(board.sim.layout.entrance[1]),true)
		return board.district_3d.camera.unproject_position(foot+Vector3.UP*height)
	return board.screen_point(cell)-Vector2(0.,board._unit()*height)

func _paint(effect: Dictionary, start: Vector2, targets: Array[Vector2], unit: float, t: float) -> void:
	var dest: Vector2 = targets[0]
	var tint: Color = effect.color
	var alpha := 1. - smoothstep(.69, 1., t)
	var ink := Color(tint, alpha)
	var w := maxf(1.5, unit * .064)
	if effect.hero == "kilnkeeper": return
	var flight := start.lerp(dest, smoothstep(.04,.76,t))
	match str(effect.form):
		"beam", "tether":
			for target in targets:
				draw_line(start, start.lerp(target, clampf(t*5.,0.,1.)), Color(tint, .38*alpha), w*3., true)
				draw_line(start, start.lerp(target, clampf(t*5.,0.,1.)), Color.WHITE * Color(1,1,1,alpha), w*.83, true)
				_sparks(target, unit*.65,t,ink)
		"dash", "spear", "orb":
			var vector := (dest - start).normalized()
			for i in int(effect.pulses):
				var delay := .09*i
				if t < delay: continue
				var u := clampf((t - delay) / (1. - .09*(effect.pulses-1)), 0., 1.)
				if u >= 1.: continue
				var point := start.lerp(dest, smoothstep(.0,.86,u))
				draw_line(point-vector*unit*.65, point, ink, w*1.6, true)
				draw_circle(point,w*(2.3 if effect.form=="orb" else 1.25),Color(1.,1.,1.,alpha),true,-1,true)
			_sparks(flight,unit*.46,t,ink)
		"fissure":
			var head := dest + Vector2(-unit*.6,-unit*2.7).lerp(Vector2.ZERO,smoothstep(.05,.62,t))
			if t < .64: draw_line(head + Vector2(-.26,-.72)*unit,head,ink,w*2.6,true)
			_ring(dest,unit*(.35+1.05*t),ink,w)
			if t>=.50: _sparks(dest,1.2*unit,(t-.5)*2.,ink)
		"wave","wings":
			for i in maxi(3,int(effect.pulses)):
				var at := flight if effect.form == "wave" else start
				var radius := unit * (.34 + t + i*.14)
				draw_arc(at, radius,-PI+.35, -.35,22,Color(tint,alpha*maxf(.2,1.-i*.19)),w,true)
			_sparks(flight,unit*.55,t,ink)
		"rift","sanctuary":
			for target in targets:
				_ring(target,unit*(.45+.76*t),ink,w)
				_ring(target,unit*(.31+.56*t),Color(tint,alpha*.5),w*.55)
				_sparks(target,unit*.7,t,ink)
		"nova","storm","familiar":
			var center := dest if effect.form != "nova" else start
			if effect.pulses > 1: t = fposmod(t*effect.pulses,1.)
			_ring(center,unit*(.20+1.2*t),ink,w*1.4)
			_sparks(center,unit*(1.5 if effect.form=="storm" else 1.1),t,ink)
			if effect.form=="familiar": draw_circle(center+Vector2(0.,-unit*.4*sin(t*PI)),w*3.8,Color(tint,.6*alpha),true,-1,true)

func _ring(at: Vector2, radius: float, tint: Color, width: float) -> void:
	draw_set_transform(at,0.,Vector2(1.,.53))
	draw_arc(Vector2.ZERO,radius,0,TAU,32,tint,width,true)
	draw_set_transform(Vector2.ZERO)

func _sparks(at: Vector2, reach: float, time: float, tint: Color) -> void:
	for i in 11:
		var ray := Vector2.from_angle(i * 2.39996)
		var head := at + ray * reach * time - Vector2(0.,sin(time*PI)*reach*.33)
		draw_line(head-ray*reach*.12,head,Color(tint,tint.a * (1.-time)),maxf(1., reach*.045),true)
