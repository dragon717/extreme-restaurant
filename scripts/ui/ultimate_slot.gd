extends Button
const Inputs = preload("res://scripts/ui/input_surface.gd")
const Heroes=preload("res://scripts/core/crew_roster.gd")
const Style=preload("res://scripts/ui/style.gd")
var hero_id := ""
func configure(id: String) -> void:
	hero_id = id
	var hero: Dictionary = Heroes.PROFILES[id]
	%Icon.texture = load(hero.badge)
	%Title.text = tr(hero.reference_skill)
	%Function.text = tr(hero.short)
	tooltip_text = tr(hero.reference_skill)+" · "+tr(hero.copy)
	accessibility_name = tooltip_text
	for state in ["normal","hover","pressed","disabled"]: add_theme_stylebox_override(state,Style.inset(2,1))
func refresh(remaining: int, total: int, tick_ms: int, blocked: bool) -> void:
	disabled = remaining>0 or blocked
	%Shade.visible = remaining>0
	%Shade.value = float(remaining)/maxi(1,total)
	%Seconds.text = str(ceili(remaining*tick_ms/1000.)) if remaining>0 else ""
	%Icon.modulate = Color(.68,.68,.68) if disabled else Color.WHITE

func show_binding(slot: int, bindings) -> void:
	var prompt: HBoxContainer = get_node_or_null("InputPrompt")
	if prompt == null:
		prompt = HBoxContainer.new()
		prompt.name = "InputPrompt"
		prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prompt.position = Vector2(0,30)
		prompt.add_theme_constant_override("separation",0)
		add_child(prompt)
		for i in 2:
			var cap := TextureRect.new()
			cap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			cap.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cap.custom_minimum_size = Vector2(22,22)
			prompt.add_child(cap)
	var pad := Inputs.mode == "gamepad"
	var key: int = bindings.SKILL_KEYS[slot]
	prompt.visible = Inputs.mode != "touch" and (pad or bindings.action_for(key).is_empty())
	if not prompt.visible: return
	prompt.get_child(0).texture = Inputs.pad(6) if pad else Inputs.keycap(key)
	prompt.get_child(1).visible = pad
	if pad: prompt.get_child(1).texture = Inputs.pad([0,1,2,3,5][slot])
