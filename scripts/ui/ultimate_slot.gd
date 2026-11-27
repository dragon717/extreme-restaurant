extends Button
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
