extends Node3D
const Surface = preload("res://scripts/visuals/canyon_surface.gdshader")
var paints := {}
var dusk_level := -1.
var radiance_paints: Array[ShaderMaterial] = []
func _ready() -> void:
	for landmark in get_children():
		var materials := {}
		for piece: MeshInstance3D in landmark.find_children("*","MeshInstance3D",true,false):
			var original := piece.get_active_material(0) as StandardMaterial3D
			if original == null: continue
			if original.resource_name == "Wharf_Timber":
				# Structural timber uses its own tiled PBR material under the deck.
				var oak := original.duplicate() as StandardMaterial3D
				oak.albedo_color = Color("a18a70")
				oak.cull_mode = BaseMaterial3D.CULL_DISABLED
				piece.material_override = oak
				continue
			if not materials.has(original):
				var painted := ShaderMaterial.new()
				painted.shader = Surface
				painted.set_shader_parameter("painted", original.albedo_texture)
				painted.set_shader_parameter("relief", original.normal_texture)
				painted.set_shader_parameter("orm", original.roughness_texture if original.roughness_texture != null else original.metallic_texture)
				painted.set_shader_parameter("ground_detail",preload("res://assets/materials/canyon-meadow.png"))
				painted.set_shader_parameter("landscape", landmark.name == &"valley")
				materials[original] = painted
				radiance_paints.append(painted)
			piece.material_override = materials[original]
			if landmark.name == &"valley":
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				piece.layers = 1 << 19
		paints[str(landmark.name)] = materials.values()

func season_colors(weights: Vector3) -> void:
	for set_of_paints in paints.values():
		for material in set_of_paints: material.set_shader_parameter("season_weights",weights)

func set_dusk(night: float) -> void:
	if absf(dusk_level-night) < .015: return
	dusk_level = night
	for set_of_paints in paints.values():
		for material in set_of_paints: material.set_shader_parameter("dusk",night)

var moon_state:=Vector2.INF
func set_moon(day:int, visibility:float) -> void:
	var current:=Vector2(day,snappedf(visibility,.025))
	if moon_state==current:return
	moon_state=current
	for paint in paints.get("valley",[]):
		paint.set_shader_parameter("moon_phase",fposmod(day-1.,29.53)/29.53)
		paint.set_shader_parameter("night_sky",current.y)

func set_radiance(active: bool, clear_light: float) -> void:
	for paint in radiance_paints:
		paint.set_shader_parameter("enhanced_lighting", active)
		paint.set_shader_parameter("clear_light", clear_light)

func set_cloud_time(elapsed: float) -> void:
	for paint in radiance_paints:
		paint.set_shader_parameter("air_time", elapsed)
