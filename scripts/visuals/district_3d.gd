extends SubViewportContainer
## The simulation uses 2D tile coordinates. This viewport renders those same
## coordinates as a roofless 3D set. Its fixed camera keeps the ground projection
## aligned with the game board, including its existing hit areas and actor feet.

const RegisterPaper = preload("res://scripts/visuals/register_paper.gd")
const Grid = preload("res://scripts/core/layout.gd")
const Seasons = preload("res://scripts/core/seasons.gd")
const Lighting = preload("res://scripts/visuals/restaurant_lighting.gd")
const Preferences = preload("res://scripts/core/game_preferences.gd")
const Atmosphere = preload("res://scripts/visuals/canyon_atmosphere.gd")
const Geography = preload("res://scenes/canyon/geography.tscn")
const Plan = preload("res://scripts/visuals/canyon_plan.gd")
const X_RAY = preload("res://scripts/visuals/crew_occlusion.gdshader")
const ServiceItem = preload("res://scripts/visuals/service_item.gdshader")
const GroundEffects = preload("res://scripts/visuals/seasonal_ground.gd")
const WeatherField = preload("res://scripts/visuals/district_weather.gd")
const MEADOW_ALBEDO = preload("res://assets/materials/canyon-meadow.png")
const STONE_ALBEDO = preload("res://assets/materials/inn-stone.jpg")
const STONE_NORMAL = preload("res://assets/materials/inn-stone-normal.png")
const OAK_ALBEDO = preload("res://assets/materials/inn-oak.jpg")
const OAK_NORMAL = preload("res://assets/materials/inn-oak-normal.png")
const STRAIGHT_WALL = preload("res://assets/tavern/straight_wall.glb")
const STRAIGHT_SILL = preload("res://assets/tavern/straight_sill.glb")
const HEARTH_BAY = preload("res://assets/tavern/hearth_bay.glb")
const WINDOW_BAY = preload("res://assets/tavern/window_bay.glb")
const VERANDA = preload("res://assets/tavern/river_veranda.glb")
const Canopy = preload("res://scripts/visuals/tavern_canopy.gd")
var canopy := Canopy.new()
var facade_profiles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/architecture/eaves.json"))
const GATE_COURT = preload("res://assets/tavern/gate_court.glb")
const BAY_LAYERS := {"Foundation":"floor", "Structure":"frame"}
var roof_panels: Array[MeshInstance3D] = []
static var relics := {}
static var trophy_paints := {}
const STOVE = preload("res://assets/tavern/hearth_stove.glb")
const DINING_CHAIR = preload("res://assets/tavern/dining_chair.glb")
const TABLE_REVEAL = preload("res://scripts/visuals/table_reveal.gdshader")
var table_preview := Node3D.new()
var preview_shape := []
var wall_preview := MultiMeshInstance3D.new()
var wall_cells := []
var wall_turns := -1
var preview_cell := Vector2i(-1,-1)
var table_finishes := {}
var reveal_tables := false
const DINING_TABLE = preload("res://assets/tavern/round_table.glb")
const RISE := 72.0
const SETBACK := 48.0
const DEPTH := 1.2018504 # Length of the viewing vector divided by its rise.
const STONE := Color("716b60")
const TIMBER := Color("573627")
const BRASS := Color("bb8750")

var view := SubViewport.new()
var camera := Camera3D.new()
var current_decal := Sprite3D.new()
var board: RegisterPaper
var board_stand: MeshInstance3D
var door_camera := 0.
var gate_preview := false
var register_wind := 0.
var doorway: Node3D
var left_hinge: Node3D
var right_hinge: Node3D
var door_open := 0.0
var entrance_glass: StandardMaterial3D
var porch_canopy:Node3D
var lunar_day:=1
var window_light:=MultiMeshInstance3D.new()
var projected_glass:=ShaderMaterial.new()
var warmed_for:=""
var porch_sky: SpotLight3D
var ceiling_panels: Array[Node3D] = []
var roof_shadow_surface := StandardMaterial3D.new()
var frontage := Node3D.new()
var court := GATE_COURT.instantiate() as Node3D
var porch_lamps: Array[OmniLight3D] = []
var frontage_gate := Vector2.INF
var light := DirectionalLight3D.new()
var enhanced_lighting := false
var room_shadow_lamp: OmniLight3D
var atmosphere := Atmosphere.new()
var sand_haze := 0.
var environment := Environment.new()
var district := Geography.instantiate()
var xray_materials := {}
var house_bounds := Rect2()
var exterior_amount := 0.0
var season := -1
var last_sun_minute := -1
var stone_wetness := -1.0
var last_light := Vector4.INF
var season_tween: Tween
var garden := preload("res://scenes/canyon/gate_garden.tscn").instantiate()
var tree_paints: Dictionary = {}
var season_weights := Vector3.ZERO
var projection := preload("res://scripts/visuals/expansion_projection.gd").new()
var rooms := Node3D.new()
var fixtures := Node3D.new()
var portraits := Node3D.new()
var seasonal_ground := GroundEffects.new()
var walkers: Array[Node2D] = []
var promenade := PackedFloat32Array([.24,.60])
var procession_cells := PackedVector2Array()
var wildlife=preload("res://scripts/visuals/rift_wildlife.gd").new()
var walkway_time := 0.0
var weather_field := WeatherField.new()
var actor_planes: Dictionary = {}
var actor_materials: Dictionary = {}
var crew_shadows := preload("res://scripts/visuals/crew_shadows.gd").new()
var site_layout := {}
var ground_view := Rect2()
var lanterns: Array[OmniLight3D] = []
const FurnitureBatch = preload("res://scripts/visuals/furniture_batch.gd")
var furniture_batches := {}
var furniture_parts := {}
var fixture_models := {}
var stove_embers := {}
var ember_tick := -2
var materials := {}
var wings: Dictionary = {}
var construction: Dictionary = {}
var fixture_plots: Dictionary = {}
const BUILD_SECONDS := 1.55
var bake_shells := false
var warmed_shell: PackedScene
var warming_shell := ""
var room_signature := 0
var room_structure: Array = []
var fixture_structure := ""
var fixture_signature := 0
var dragged_fixture := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	stretch = true
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	view.msaa_3d = Viewport.MSAA_2X
	if OS.has_feature("web"): view.positional_shadow_atlas_size = 1024
	add_child(view)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = .10
	camera.far = 400.0
	view.add_child(camera)
	camera.current = true
	environment.background_mode = Environment.BG_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_sky_contribution = 0.0
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	view.add_child(world_environment)
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 125.0
	light.shadow_bias = .035
	view.add_child(light)
	roof_shadow_surface.cull_mode = BaseMaterial3D.CULL_DISABLED
	light.basis = Basis.looking_at(-Lighting.sun_direction(12.0), Vector3.UP)
	for group in [district, rooms, fixtures, portraits, weather_field]:
		view.add_child(group)
	view.add_child(atmosphere)
	view.add_child(wall_preview)
	view.add_child(table_preview)
	table_preview.name = "MovingTable"
	table_preview.hide()
	view.add_child(court)
	view.add_child(garden)
	_prepare_garden()
	_plant_brush()
	view.add_child(crew_shadows)
	view.add_child(frontage)
	window_light.name="StainedGlassOnFloor"
	window_light.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	projected_glass.shader=preload("res://scripts/visuals/window_projection.gdshader")
	window_light.material_override=projected_glass
	window_light.multimesh=MultiMesh.new()
	window_light.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	var light_patch:=PlaneMesh.new()
	light_patch.size=Vector2(1.55,2.65)
	window_light.multimesh.mesh=light_patch
	view.add_child(window_light)
	view.add_child(projection)
	projection.hide()
	current_decal.name = "RiverCurrent"
	current_decal.texture = preload("res://assets/canyon/current.webp")
	current_decal.hframes = 4
	current_decal.axis = Vector3.AXIS_Y
	current_decal.pixel_size = 1.7/128.
	current_decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	current_decal.transparent = true
	current_decal.hide()
	view.add_child(current_decal)
	view.add_child(seasonal_ground)
	for i in range(2):
		var traveler := preload("res://scripts/visuals/actor_view.gd").new()
		traveler.name="RoadTraveler%d"%i
		view.add_child(traveler)
		traveler.hide()
		traveler.set_visual("minion_melee")
		traveler.present("walk")
		walkers.append(traveler)


func frame(board_origin: Vector2, pixels_per_tile: float) -> void:
	if size.is_zero_approx() or pixels_per_tile <= 0.0: return
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = .1
	camera.far = 400.
	door_camera = 0.
	ground_view = Rect2(-board_origin / pixels_per_tile, size / pixels_per_tile)
	var center := ground_view.get_center()
	var target := Vector3(center.x, 0, center.y * DEPTH)
	camera.position = target + Vector3(0, RISE, SETBACK)
	camera.look_at(target)
	camera.size = size.y / pixels_per_tile

# Call after frame(). Varying the field of view and distance together
# preserves the apparent scale at the orthographic end of the approach.
func frame_door(amount: float, crossing := 0.) -> void:
	if amount <= .0001 or not is_instance_valid(doorway): return
	var origin := camera.position - Vector3(0,RISE,SETBACK)
	var start_direction := Vector3(0,RISE,SETBACK).normalized()
	var eye_direction := Vector3(-1.,.085,.53).normalized()
	var right := Vector3.UP.cross(eye_direction).normalized()
	var door_focus := doorway.position + Vector3(.25+crossing*1.35,1.53,-.05) - right*(1.18*(1.-crossing))
	var focus := origin.lerp(door_focus,amount)
	var direction := start_direction.slerp(eye_direction,amount)
	var porch_span := maxf(4.65,7.35*size.y/maxf(size.x,1.))
	var span := exp(lerpf(log(maxf(1.,camera.size)),log(porch_span-crossing*1.3),amount))
	var tangent := maxf(.012,amount*tan(deg_to_rad(39.)*.5))
	var distance := span/(2.*tangent)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.far = distance+360.
	camera.near = maxf(.055,distance-270.)
	camera.fov = rad_to_deg(2.*atan(tangent))
	camera.position = focus+direction*distance
	camera.look_at(focus)
	door_camera = amount

func frame_procession(amount: float) -> void:
	if not is_instance_valid(doorway):return
	# A three-quarter view keeps the queue, the stair treads and the clear
	# doorway in one shot. The same camera returns to the threshold afterward.
	var target:=doorway.position+Vector3(-1.35,1.20,1.46)
	var eye:=target+Vector3(-4.15,2.80,7.0)
	var desired:=Transform3D(Basis.looking_at(target-eye,Vector3.UP),eye)
	camera.transform=camera.transform.interpolate_with(desired,amount)
	camera.fov=lerpf(camera.fov,53.,amount)

func install_register(art: Texture2D) -> void:
	if not is_instance_valid(board):
		board = RegisterPaper.new()
		board.name = "BoundRegister"
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		view.add_child(board)
		board_stand = MeshInstance3D.new()
		var timber := BoxMesh.new()
		timber.size = Vector3(.12,3.05,.13)
		timber.material = _material("wood")
		board_stand.mesh = timber
		view.add_child(board_stand)
	board.bind_page(art)
	_place_register()

func _place_register() -> void:
	if not is_instance_valid(board) or not is_instance_valid(doorway): return
	var out := Vector3(-1,0,.53).normalized()
	var right := Vector3.UP.cross(out).normalized()
	board.position = doorway.position+Vector3.UP*1.69 - right*2.57 + out*1.48
	board.rotation = Vector3(-.065,atan2(out.x,out.z)-.065,0.)
	board_stand.position = board.to_global(Vector3(0,-.19,-.135))
	board_stand.rotation = board.rotation

func register_pixel(screen: Vector2) -> Vector2:
	if not is_instance_valid(board): return Vector2(-1,-1)
	var origin := board.to_local(camera.project_ray_origin(screen))
	var ray := board.global_basis.inverse()*camera.project_ray_normal(screen)
	return board.pixel_at_ray(origin,ray)

func drag_register(screen: Vector2) -> void:
	var origin := board.to_local(camera.project_ray_origin(screen))
	var ray := board.global_basis.inverse()*camera.project_ray_normal(screen)
	board.drag_ray(origin,ray)

func hit_door(point: Vector2) -> bool:
	if not is_instance_valid(doorway): return false
	var outline := PackedVector2Array()
	for local in [Vector3(-1.12,0,0),Vector3(1.12,0,0),Vector3(1.12,3.,0),Vector3(-1.12,3.,0)]:
		outline.append(camera.unproject_position(doorway.to_global(local)))
	return Geometry2D.is_point_in_polygon(point,outline)

# Both moving fanlight halves and the porch lanterns use the same painted
# glass. A stage owns the emission strength for its own hour and weather.
func _bind_entrance_glass(model: Node3D) -> void:
	for mesh_node: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if str(mesh_node.name).begins_with("LanternEmitter"): mesh_node.layers=2
		for surface in mesh_node.mesh.get_surface_count():
			var original := mesh_node.mesh.surface_get_material(surface) as StandardMaterial3D
			if original == null or original.resource_name != "Gate_glass": continue
			if entrance_glass == null: entrance_glass = original.duplicate() as StandardMaterial3D
			mesh_node.set_surface_override_material(surface,entrance_glass)

func open_door(amount: float) -> void:
	door_open = clampf(amount,0.,1.)
	if not is_instance_valid(left_hinge): return
	left_hinge.rotation.y = deg_to_rad(100.)*door_open
	right_hinge.rotation.y = -deg_to_rad(96.)*door_open

func sync_atmosphere(street, weather, hour: float, migration: bool, frozen: bool) -> void:
	register_wind = weather.wind
	var dust := snappedf(weather.dust, 1. / 64.)
	if not is_equal_approx(sand_haze, dust):
		sand_haze = dust
		last_light = Vector4.INF
	weather_field.update(ground_view, DEPTH, weather, migration and hour >= 17.0, Plan.landmark("wood_bridge") + Vector2(4,8), frozen)
	var wetness := snappedf(clampf(float(weather.rain) * 1.2, 0, 1), 1. / 64.)
	if wetness != stone_wetness:
		stone_wetness = wetness
		_material("stone").roughness = lerpf(.91, .43, wetness)
	light_at(hour, weather.cloud_cover, weather.flash, weather.lamp_voltage)

func set_day(day: int) -> void:
	if lunar_day!=day: last_light=Vector4.INF
	lunar_day=day
	var current := Seasons.at_day(day)
	if current == season: return
	var first := season < 0
	season = current
	if season_tween != null: season_tween.kill()
	var target := Seasons.weights(current)
	if first: _tint_season(target)
	else:
		season_tween = create_tween().set_trans(Tween.TRANS_SINE)
		season_tween.tween_method(_tint_season,season_weights,target,1.8)
	weather_field.set_season(current)
	seasonal_ground.set_season(current)

func advance_outdoors(delta: float, frozen: bool) -> void:
	if is_instance_valid(board): board.advance(delta,register_wind,door_camera>.06)
	seasonal_ground.advance(delta,frozen,camera.basis)
	if not frozen: walkway_time += delta
	if enhanced_lighting: district.set_cloud_time(walkway_time)
	atmosphere.advance(camera, ground_view, walkway_time, delta, frozen)
	wildlife.update(self,lunar_day,delta,frozen)
	for i in range(walkers.size()):
		var speed := .066 if i==0 else .014
		var next := fposmod(promenade[i]+(0. if frozen else delta*speed),2.)
		var p := _promenade_position(i,next)
		var clear := true
		for member in procession_cells:
			if ((member-p)*Vector2(1,DEPTH)).length_squared()<1.25:
				clear=false
				break
		if clear: promenade[i]=next
		else: p=_promenade_position(i,promenade[i])
		var actor=walkers[i]
		actor.present("walk" if clear and not frozen else "idle")
		sync_actor(str(actor.name),actor,p,false)
		if not frozen: seasonal_ground.observe(str(actor.name),p,ground_view)

func _plant_brush() -> void:
	var source:Node3D=_service_model("brush").instantiate()
	var part:=source.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	var patch:=MultiMeshInstance3D.new()
	var mesh:=part.mesh.duplicate() as Mesh
	for i in mesh.get_surface_count():mesh.surface_set_material(i,_prop_surface(mesh.surface_get_material(i)))
	patch.multimesh=MultiMesh.new()
	patch.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	patch.multimesh.mesh=mesh
	var sites:=[Vector2(454,430),Vector2(543,374),Vector2(1294,399),Vector2(1001,490),Vector2(578,700),Vector2(906,757)]
	patch.multimesh.instance_count=sites.size()*8
	for n in patch.multimesh.instance_count:
		var cell:=Plan.from_art(sites[floori(n/8.)])+Vector2.from_angle(n*2.4)*(.25+fmod(n*.61,1.35))
		var at:=Plan.foot_point(cell)
		var basis:=Basis(Vector3.UP,n*.82).scaled(Vector3.ONE*(1.7+fmod(n*.47,.8)))
		patch.multimesh.set_instance_transform(n,Transform3D(basis,at))
	patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.name="RiverBrush"
	view.add_child(patch)
	source.free()

func _promenade_position(index: int,cycle: float) -> Vector2:
	var t:=cycle if cycle<1. else 2.-cycle
	return Plan.route(GroundEffects.COURT_PATH,t) if index==0 else Plan.from_art(Plan.route(Plan.GUEST_PATH,t*.62))

func _prepare_garden() -> void:
	for tree: Sprite3D in garden.get_children():
		if tree.texture.resource_path.get_file().get_basename() not in ["spruce", "hemlock"]: continue
		if not tree_paints.has(tree.texture):
			var paint := ShaderMaterial.new()
			paint.shader = preload("res://scripts/visuals/seasonal_tree.gdshader")
			paint.set_shader_parameter("bark_and_needles", tree.texture)
			tree_paints[tree.texture] = paint
		tree.material_override = tree_paints[tree.texture]

func _tint_season(weights: Vector3) -> void:
	season_weights = weights
	district.season_colors(weights)
	for paint in [canopy.coverage,canopy.rim_paint]: paint.set_shader_parameter("season_weights",weights)
	var color := Color.WHITE.lerp(Color("def1c7"),weights.x*.40)
	color = color.lerp(Color("f1bf82"),weights.y*.72)
	color = color.lerp(Color("cadaef"),weights.z*.75)
	for paint in tree_paints.values(): paint.set_shader_parameter("season_weights", weights)
	for item: Sprite3D in garden.get_children():
		if item.material_override == null: item.modulate = color

func light_at(hour: float, overcast: float, flash: float, voltage: float) -> void:
	var enhanced := Preferences.enhanced_lighting
	if enhanced_lighting != enhanced:
		enhanced_lighting = enhanced
		last_light = Vector4.INF
		environment.glow_enabled = enhanced
		environment.glow_intensity = .54
		environment.glow_hdr_threshold = .94
		environment.glow_hdr_scale = 1.3
		environment.glow_bloom = .025
		projected_glass.set_shader_parameter("enhanced_lighting", enhanced)
	var night := Lighting.lamplight(hour)
	if is_instance_valid(room_shadow_lamp):
		# Spend one extra shadow slot on the main dining-room light at close range.
		var center := room_shadow_lamp.global_position
		var near := ground_view.size.x < 44. and ground_view.grow(2.).has_point(Vector2(center.x,center.z / DEPTH))
		room_shadow_lamp.shadow_enabled = enhanced and night > .62 and (door_camera > .06 or (near and exterior_amount < .25))
	if not porch_lamps.is_empty():
		var door_cell := Vector2(doorway.position.x, doorway.position.z/DEPTH)
		var close_to_porch := door_camera > .06 or (ground_view.size.x < 25. and ground_view.grow(1.).has_point(door_cell))
		porch_lamps[0].shadow_enabled = close_to_porch and (door_camera > .06 or night > .18 or overcast > .45)
	# Small shifts in weather otherwise re-submit every lantern and shader uniform.
	hour = snappedf(hour, 1. / 60.)
	overcast = snappedf(overcast, 1. / 64.)
	voltage = snappedf(voltage, 1. / 64.)
	var inputs := Vector4(hour, overcast, flash, voltage)
	if inputs == last_light: return
	# New lamps and wings finishing their reveal need a final update at the same hour.
	last_light = inputs
	district.set_dusk(night)
	district.set_moon(lunar_day,night*(1.-overcast))
	var sun:=Lighting.sun_direction(hour)
	var clear_light := (1. - overcast) * (1. - night) * (1. - flash)
	var tree_tint := Color.WHITE.lerp(Color("7b9fbc"), night * .73).lerp(Color("b2b2ac"), overcast * .44)
	for paint in tree_paints.values(): paint.set_shader_parameter("dusk_tint", tree_tint)
	district.set_radiance(enhanced, clear_light)
	window_light.visible=night<.92 and overcast<.98
	projected_glass.set_shader_parameter("travel",-sun.x)
	projected_glass.set_shader_parameter("stretch",lerpf(1.16,.72,sun.y))
	projected_glass.set_shader_parameter("strength",(.30+.26*absf(sun.x))*(1.-night)*(1.-overcast*.87))
	var minute := roundi(hour * 60.)
	if minute != last_sun_minute:
		last_sun_minute = minute
		light.basis = Basis.looking_at(-Lighting.sun_direction(minute / 60.), Vector3.UP)
	light.light_color = Lighting.sample(hour, Lighting.KEY).lerp(Color("c7d4e3"), overcast * .60)
	light.light_energy = lerpf(1.00, lerpf(.40,.93,Lighting.moon_light(lunar_day)), night) * (1.0 - overcast * .50) + flash * .60
	light.light_color = light.light_color.lerp(Color("e7ba7b"), sand_haze * (.55 if enhanced else .34))
	light.light_energy *= 1. - sand_haze * (.32 if enhanced else .18)
	environment.background_color = Color("9a9f8e").lerp(Color("26364a"), night)
	environment.ambient_light_color = Color("d2deeb").lerp(Color("829cc7"), night)
	environment.ambient_light_energy = lerpf(.68, lerpf(.62,.76,Lighting.moon_light(lunar_day)), night) + flash * .22
	if enhanced:
		var golden_hour := (1. - smoothstep(8.1,11.5,hour) if hour < 12. else smoothstep(15.,18.4,hour)) * clear_light
		light.light_color = light.light_color.lerp(Color("ffc390"), golden_hour * .32)
		light.light_energy *= 1.08 + .28 * clear_light
		environment.ambient_light_color = environment.ambient_light_color.lerp(Color("b1c9e4"), .33 * clear_light)
		environment.ambient_light_energy *= 1. - .19 * clear_light - .12 * night
	atmosphere.set_light(enhanced, (1. - night) * (1. - overcast * .46), night, overcast, sand_haze, hour, season)
	if atmosphere.mirror:
		atmosphere.mirror.environment.background_color = environment.background_color
		atmosphere.mirror.environment.ambient_light_color = environment.ambient_light_color
		atmosphere.mirror.environment.ambient_light_energy = environment.ambient_light_energy
	for lamp in lanterns:
		var level := smoothstep(.98, BUILD_SECONDS, float(construction.get(lamp.get_meta("wing_id", ""), BUILD_SECONDS)))
		lamp.light_energy = (.10 + maxf(night, overcast * .65) * .65) * voltage * level * float(lamp.get_meta("flame_gain",1.0))
		if enhanced: lamp.light_energy *= 1.32 + .56 * night
	if entrance_glass != null:
		entrance_glass.emission_energy_multiplier = (.11 + maxf(night,overcast*.65)*.51)*voltage
		if enhanced: entrance_glass.emission_energy_multiplier += (1.22 * night + .23 * overcast) * voltage
	if is_instance_valid(porch_sky):
		porch_sky.light_color = environment.ambient_light_color.lerp(Color("c1d6e0"),.55)
		porch_sky.light_energy = .22 + .23*night + flash*.21

func sync_layout(layout: Dictionary, street, hide_fixture: String) -> void:
	site_layout = layout
	var refresh_visibility := dragged_fixture != hide_fixture
	dragged_fixture=hide_fixture
	var signature := hash([layout.get("unlocked_plots",[]),layout.width,layout.height,layout.get("kitchen_bounds"),layout.get("wall_cells"),layout.get("plots"),layout.entrance,layout.exit])
	if room_signature != signature:
		room_signature = signature
		# A checkpoint can reorder dictionary keys and decode whole numbers as
		# floats. Compare the architectural dimensions before rebuilding the set.
		var structure := [int(layout.width),int(layout.height),Vector2i(Grid.vec(layout.entrance)),Vector2i(Grid.vec(layout.exit)),layout.get("unlocked_plots",[]).duplicate()]
		var bounds: Array = [Grid.kitchen_bounds(layout)]
		for plot in layout.get("plots",[]):
			structure.append(str(plot.id))
			bounds.append(plot.bounds)
		for rect in bounds:
			structure.append(Rect2i(int(rect.left),int(rect.top),int(rect.right)-int(rect.left)+1,int(rect.bottom)-int(rect.top)+1))
		for cell in layout.get("wall_cells",[]): structure.append(Vector2i(Grid.vec(cell)))
		if structure != room_structure:
			room_structure = structure
			_build_rooms(layout)
	signature = hash(layout.facilities)
	if fixture_signature != signature:
		fixture_signature = signature
		var key := JSON.stringify(layout.facilities.filter(Grid.placed))
		if key != fixture_structure:
			fixture_structure = key
			_build_fixtures(layout)
			refresh_visibility = true
			for wing_id in construction: _set_new_furniture(wing_id,construction[wing_id])
	if refresh_visibility:
		for id in fixture_models:
			fixture_models[id].visible = id != hide_fixture and furniture_revealed(str(id))
		for room in furniture_batches:
			for batch in furniture_batches[room].values(): batch.refresh()

func show_exterior(amount: float, _unlocked: int) -> void:
	if is_equal_approx(exterior_amount, amount): return
	exterior_amount = amount
	if porch_canopy:porch_canopy.visible=amount>.04 or gate_preview or door_camera>.04
	for ceiling in ceiling_panels: ceiling.visible = amount > .001
	canopy.set_cover(amount)
	for panel in roof_panels: panel.visible = amount > .001

func _add_roof_caster(mesh_instance: MeshInstance3D) -> void:
	var holder := mesh_instance.get_parent()
	var caster := MeshInstance3D.new()
	caster.name = "OpaqueRoofShadow"
	caster.mesh = mesh_instance.mesh
	caster.transform = mesh_instance.transform
	caster.material_override = roof_shadow_surface
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	holder.add_child(caster)
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _keep_roof_shadows() -> void:
	if bake_shells: return
	for roof in roof_panels: _add_roof_caster(roof)
	for edge in canopy.front_pieces: _add_roof_caster(edge)
	for ceiling in ceiling_panels:
		for piece: MeshInstance3D in ceiling.find_children("*", "MeshInstance3D", true, false):
			_add_roof_caster(piece)
			var shadow := ceiling.get_child(-1) as MeshInstance3D
			shadow.reparent(ceiling.get_parent(), true)

func _clear(parent: Node3D) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _material(kind := "plain") -> StandardMaterial3D:
	if materials.has(kind): return materials[kind]
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = .87
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	match kind:
		"meadow":
			material.albedo_texture = MEADOW_ALBEDO
			material.uv1_scale = Vector3(.43,.43,1)
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		"glow": material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"stone", "wood":
			var stone := kind == "stone"
			material.albedo_texture = STONE_ALBEDO if stone else OAK_ALBEDO
			material.albedo_color = Color(1.22, 1.19, 1.12) if stone else Color(1.20, 1.13, 1.06)
			material.normal_enabled = true
			material.normal_texture = STONE_NORMAL if stone else OAK_NORMAL
			material.normal_scale = .61 if stone else .39
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	materials[kind] = material
	return material

func sync_actor(id: String, actor: Node2D, cell: Vector2, hero_inside: bool) -> void:
	var indoors := not site_layout.is_empty() and Grid.has_room(site_layout,Vector2i(cell.round()))
	if id.begins_with("g_"):
		if not indoors:
			seasonal_ground.observe(id,cell,ground_view)
		else: seasonal_ground.forget(id)
	var sprite: AnimatedSprite2D = actor.sprite
	if not actor.appearance.is_empty() and sprite.sprite_frames.get_meta("hero_asset","") != actor.appearance:
		sprite.hide()
		if actor_planes.has(id):actor_planes[id].hide()
		return
	if not actor.uses_world_sprite:
		actor.uses_world_sprite = true
		sprite.hide()
		actor.queue_redraw()
	var plane: Sprite3D = actor_planes.get(id)
	var gate_y := float(site_layout.get("entrance",[0,12])[1])
	var ground := Plan.foot_point(cell,gate_y,indoors)
	var in_view := camera.is_position_in_frustum(ground+Vector3.UP*.57) if door_camera>.01 else ground_view.grow(2).has_point(cell)
	if actor.modulate.a<=.08 or not in_view:
		if plane != null: plane.hide()
		crew_shadows.remove_actor(id)
		return
	var cycle := .67 if str(actor.visual_key).begins_with("minion_") or actor.visual_key in ["normal","chef","waiter"] else .94
	if actor.visual_key=="riverclaw": cycle=.61
	if actor.visual_key=="minion_siege": cycle=.46
	var casting:bool=actor.cast_phase>=0. and actor.spell_frames!=null
	var walking: bool=not casting and actor.gait.orient(actor,Vector3(cell.x,0.,cell.y*DEPTH),camera,cycle)
	if actor.seated:
		var direction := Vector3(actor.seat_heading.x, 0., actor.seat_heading.y)
		var depth := direction.dot(camera.basis.z)
		var pose: StringName = &"walk_away" if depth < -.35 else (&"walk" if depth > .35 else &"walk_side")
		if sprite.sprite_frames.has_animation(pose):
			sprite.pause()
			sprite.animation = pose
			sprite.frame = 0
			sprite.flip_h = pose == &"walk_side" and ((direction.dot(camera.basis.x) < 0.) != actor.faces_left)
	var frame := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if casting:
		var frames:SpriteFrames=actor.spell_frames
		frame=frames.get_frame_texture(&"default",clampi(floori(actor.cast_phase*frames.get_frame_count(&"default")),0,frames.get_frame_count(&"default")-1))
	if frame == null: return
	if plane == null:
		plane = Sprite3D.new()
		plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plane.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		portraits.add_child(plane)
		actor_planes[id] = plane
	var atlas: Texture2D=frame.atlas if frame is AtlasTexture else frame
	var skin:=_actor_materials(atlas)
	if plane.texture!=frame: plane.texture=frame
	var surface: Material=skin.mirrored if sprite.flip_h else skin.front
	if plane.material_override!=surface: plane.material_override=surface
	plane.show()
	plane.modulate = actor.modulate
	plane.flip_h = sprite.flip_h
	var art_factor: float = actor.sprite_base_scale * actor.art_scale
	plane.pixel_size = art_factor / 48.0
	var sole: Vector2 = frame.get_meta("sole",Vector2(.5,.5-actor.sprite_base_offset.y/(art_factor*frame.get_height())))
	var pivot: Vector2 = frame.get_meta("pivot", sole)
	var pivot_x := 1. - pivot.x if plane.flip_h else pivot.x
	plane.offset = Vector2((.5 - pivot_x) * frame.get_width(), (pivot.y - .5) * frame.get_height())
	var breath := 1.
	if sprite.animation == &"idle":
		breath += .015*sin(walkway_time*2.65+float(id.hash()%24))
	plane.basis = camera.global_basis.orthonormalized() * Basis.from_scale(Vector3(1,breath,1))
	if actor.departure_mood>.0:
		plane.basis=plane.basis*Basis(Vector3.BACK,-.055+.025*sin(walkway_time*2.4))
	plane.position = ground + Vector3.UP * actor.flight_height
	var shape: String = {"mosskeeper":"toad","riverclaw":"crab","minion_siege":"cart"}.get(actor.visual_key,"person")
	var seated_person: bool = actor.seated and shape == "person"
	if actor.seated and not seated_person: plane.position.y += .37
	if walking or seated_person:
		var legs := Vector3.ZERO
		var seat_height := 0.
		if seated_person:
			# Bend towards the table, with shoes on the tile and hips on the
			# physical chair cushion. Feet and torso have distinct depth.
			legs = plane.global_basis.inverse() * Vector3(actor.seat_heading.x,0,actor.seat_heading.y).normalized() * .19
			seat_height = (.444-ground.y) * camera.global_basis.y.y
		actor.gait.draw(plane,frame,atlas,skin.normal,skin.armour,sole,cycle,shape=="cart" or actor.wing_phase >= 0.,hero_inside,legs,seat_height)
	else: actor.gait.idle(plane)
	var physical_height:=float(frame.get_height())*plane.pixel_size*(.86 if shape=="person" else .67)
	crew_shadows.show_actor(id,shape,ground,maxf(.35,physical_height*(.75 if actor.seated else 1.)),actor.gait.heading,fposmod(actor.gait.travelled/cycle,1.),walking)
	var outline := plane.get_node_or_null("ThroughWall") as Sprite3D
	if hero_inside and not walking and not seated_person:
		if outline == null:
			outline = Sprite3D.new()
			outline.name = "ThroughWall"
			outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			plane.add_child(outline)
		if outline.texture != frame:
			outline.texture = frame
			var art: Texture2D = frame.atlas if frame is AtlasTexture else frame
			outline.material_override = _xray_material(art)
		outline.pixel_size = plane.pixel_size
		outline.offset = plane.offset
		outline.flip_h = plane.flip_h
		outline.show()
	elif outline != null:
		outline.hide()
	_sync_service_item(plane, actor, ground)

func _sync_service_item(plane: Sprite3D, actor, ground: Vector3) -> void:
	var icon := plane.get_node_or_null("ServiceItem") as Sprite3D
	var art: Texture2D = actor.service_item
	if art == null:
		if icon != null: icon.hide()
		return
	if icon == null:
		icon = Sprite3D.new()
		icon.name = "ServiceItem"
		icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		icon.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var ink := ShaderMaterial.new()
		ink.shader = ServiceItem
		icon.material_override = ink
		plane.add_child(icon)
	if icon.texture != art:
		icon.texture = art
		icon.pixel_size = .62 / maxf(1.,maxf(art.get_width(),art.get_height()))
		var ink := icon.material_override as ShaderMaterial
		if art is AtlasTexture:
			var rect: Rect2 = art.region
			var extent: Vector2 = art.atlas.get_size()
			ink.set_shader_parameter("item",art.atlas)
			ink.set_shader_parameter("bounds",Vector4(rect.position.x/extent.x,rect.position.y/extent.y,rect.size.x/extent.x,rect.size.y/extent.y))
		else:
			ink.set_shader_parameter("item",art)
			ink.set_shader_parameter("bounds",Vector4(0.,0.,1.,1.))
	var face := camera.global_basis.orthonormalized()
	var at := plane.global_position + face.x * .43 + face.y * .76 + face.z * .11
	if actor.serving_on_table:
		var heading: Vector2 = actor.seat_heading
		at = ground + Vector3(-heading.x*.62,.76,-heading.y*.62*DEPTH) + face.z * .08
	icon.global_transform = Transform3D(face,at)
	icon.show()

func remove_actor(id: String) -> void:
	crew_shadows.remove_actor(id)
	seasonal_ground.forget(id)
	var plane: Sprite3D = actor_planes.get(id)
	if plane == null: return
	plane.queue_free()
	actor_planes.erase(id)

func _xray_material(sheet: Texture2D) -> ShaderMaterial:
	if not xray_materials.has(sheet):
		if xray_materials.size()>=12:xray_materials.erase(xray_materials.keys()[0])
		var mat := ShaderMaterial.new()
		mat.shader = X_RAY
		mat.set_shader_parameter("character", sheet)
		xray_materials[sheet] = mat
	return xray_materials[sheet]

func _actor_materials(sheet: Texture2D) -> Dictionary:
	if actor_materials.has(sheet):return actor_materials[sheet]
	if actor_materials.size()>=14:actor_materials.erase(actor_materials.keys()[0])
	var baked: Texture2D = sheet.get_meta("normal_atlas") if sheet.has_meta("normal_atlas") else null
	if baked==null and sheet.resource_path.begins_with("res://assets/crew/"):
		baked=load(sheet.resource_path.get_basename()+"-normal.png")
	if baked==null:
		var source:=sheet.get_image()
		if source!=null and not source.is_empty():
			if source.is_compressed():source.decompress()
			source.bump_map_to_normal_map(.45)
			baked=ImageTexture.create_from_image(source)
	var armour:=.72 if sheet.resource_path.get_file().get_basename() in ["blue-melee","blue-caster","blue-siege","Pantheon","Sivir"] else 0.
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://scripts/visuals/crew_surface.gdshader")
	mat.set_shader_parameter("paint",sheet)
	mat.set_shader_parameter("atlas_grid", sheet.get_meta("atlas_grid",Vector2(4,roundf(4.*sheet.get_height()/sheet.get_width()))))
	mat.set_shader_parameter("relief",baked)
	mat.set_shader_parameter("armour",armour)
	var mirror:=mat.duplicate() as ShaderMaterial
	mirror.set_shader_parameter("mirrored",true)
	actor_materials[sheet]={"front":mat,"mirrored":mirror,"normal":baked,"armour":armour}
	return actor_materials[sheet]

func shell_path(layout: Dictionary) -> String:
	var kitchen:=Grid.kitchen_bounds(layout)
	var shape := [int(layout.width),int(layout.height),Grid.vec(layout.entrance),Grid.vec(layout.exit),int(kitchen.left),int(kitchen.top),int(kitchen.right),int(kitchen.bottom)]
	for id in layout.get("unlocked_plots",[]):shape.append(str(id))
	for plot in layout.get("plots",[]):
		var b:Dictionary=plot.bounds
		shape.append([str(plot.id),int(b.left),int(b.top),int(b.right),int(b.bottom)])
	for wall in layout.get("wall_cells",[]):shape.append(Grid.vec(wall))
	return "res://assets/tavern/shells/"+str(shape).md5_text()+".scn"

func warm_expansion(layout: Dictionary, next: Dictionary) -> void:
	if bake_shells or next.is_empty():return
	if not warming_shell.is_empty():
		if ResourceLoader.load_threaded_get_status(warming_shell)==ResourceLoader.THREAD_LOAD_LOADED:
			warmed_shell=ResourceLoader.load_threaded_get(warming_shell)
			warming_shell=""
		else:return
	var planned:=str(room_signature)+"/"+str(next.id)
	if planned==warmed_for:return
	warmed_for=planned
	var future:=layout.duplicate()
	future.unlocked_plots=layout.unlocked_plots.duplicate()
	future.unlocked_plots.append(next.id)
	var path:=shell_path(future)
	if warmed_shell!=null and warmed_shell.resource_path==path:return
	if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path,"PackedScene")==OK:warming_shell=path

func _restore_shell(layout: Dictionary,packed: PackedScene) -> void:
	var previous:=rooms
	rooms=packed.instantiate() as Node3D
	view.add_child(rooms)
	view.remove_child(previous)
	previous.queue_free()
	wings.clear()
	roof_panels.clear()
	ceiling_panels.clear()
	canopy.begin()
	canopy.large_hall="kitchen_extension" in layout.unlocked_plots
	for paint in [canopy.coverage,canopy.rim_paint]:paint.set_shader_parameter("mature",canopy.large_hall)
	for line in rooms.get_meta("outline"):
		canopy.add_run(line.owner,line.path)
	lanterns.clear()
	room_shadow_lamp = null
	for wing in rooms.get_children():
		var id:=str(wing.name)
		wings[id]={"floor":wing.get_node("floor"),"frame":wing.get_node("frame"),"roof":wing.get_node("roof"),"anchor":wing.get_meta("joint"),"across":wing.get_meta("across")}
		for lamp in wing.find_children("*","OmniLight3D",true,false):lanterns.append(lamp)
		var soffit=wing.get_node("roof/Soffit")
		ceiling_panels.append(soffit)
		soffit.visible=exterior_amount>.001
		for part in wing.get_node("roof").get_children():
			if not part is MeshInstance3D:continue
			var key:String=part.get_meta("canopy_paint","")
			if canopy.rear_materials.has(key):part.material_override=canopy.rear_materials[key]
			elif not key.is_empty():part.material_override=canopy.get(key)
			if part.name=="JoinedRoof":
				roof_panels.append(part)
				part.visible=exterior_amount>.001
			if part.name in ["FrontEaveTiles","FrontFascia"]:canopy.front_pieces.append(part)
	canopy.set_cover(exterior_amount)
	_keep_roof_shadows()
	weather_field.shelter_rooms(rooms.get_meta("plots"),DEPTH)
	atmosphere.shelter_rooms(rooms.get_meta("plots"))
	_set_window_patches(layout,rooms.get_meta("plots"))
	house_bounds=Rect2(Grid.occupied_bounds(layout)).grow_individual(2.8,5.,2.4,1.8)
	_ensure_frontage(Grid.vec(layout.entrance))
	lanterns.append_array(porch_lamps)
	_select_room_shadow_lamp()
	last_light=Vector4.INF
	for id in construction.keys():
		if wings.has(id):_pose_construction(id,construction[id])
		else:construction.erase(id)

func _set_window_patches(layout: Dictionary, footprints: Dictionary) -> void:
	var at: Array[Vector3]=[]
	for area:Rect2i in footprints.values():
		for x in range(area.position.x+1,area.end.x,3):
			if Grid.has_room(layout,Vector2i(x,area.position.y-1)):continue
			at.append(Vector3(x+.45,.086,(area.position.y+1.38)*DEPTH))
	window_light.multimesh.instance_count=at.size()
	for i in at.size():
		window_light.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,at[i]))

func _select_room_shadow_lamp() -> void:
	var dining_center := Vector3(8.4, 2.1, 12.5 * DEPTH)
	var closest := INF
	for lamp in lanterns:
		if lamp in porch_lamps: continue
		var distance := lamp.global_position.distance_squared_to(dining_center)
		if distance < closest:
			closest = distance
			room_shadow_lamp = lamp
	if is_instance_valid(room_shadow_lamp):
		room_shadow_lamp.shadow_bias = .055
		room_shadow_lamp.shadow_normal_bias = .22

func _build_rooms(layout: Dictionary) -> void:
	if not bake_shells:
		var path:=shell_path(layout)
		if ResourceLoader.exists(path):
			var packed:PackedScene=warmed_shell if warmed_shell and warmed_shell.resource_path==path else load(path)
			if packed!=null:
				_restore_shell(layout,packed)
				return
	last_light = Vector4.INF
	_clear(rooms)
	wings.clear()
	roof_panels.clear()
	ceiling_panels.clear()
	canopy.begin()
	lanterns.clear()
	room_shadow_lamp = null
	var kitchen := Grid.kitchen_bounds(layout)
	var geometry_by_room := {}
	var boundaries := {}
	var footprints := {}
	for y in range(1, int(layout.height) - 1):
		for x in range(1, int(layout.width) - 1):
			var cell := Vector2i(x, y)
			var center := Vector2(cell) + Vector2.ONE * .5
			if not Grid.has_room(layout, cell): continue
			var plot := Grid.plot_at(layout, cell)
			var id := str(plot.get("id", "homestead"))
			if not geometry_by_room.has(id):
				geometry_by_room[id] = {"floor":Geometry.new(), "tile":Geometry.new(), "frame":Geometry.new(), "roof":Geometry.new()}
			var square := Rect2i(cell, Vector2i.ONE)
			footprints[id] = square if not footprints.has(id) else footprints[id].merge(square)
			var parts: Dictionary = geometry_by_room[id]
			var floor_mesh: Geometry = parts.floor
			if y <= int(kitchen.bottom):
				var jade := Color("809d96") if x >= int(kitchen.left) and x <= int(kitchen.right) else Color("9d9a79")
				for row in range(2):
					for column in range(2):
						var tile := Rect2(Vector2(cell) + Vector2(column, row) * .5 + Vector2.ONE * .014, Vector2.ONE * .472)
						parts.tile.slab(tile, .022, .07, jade.lightened(float((x * 3 + y + row + column) % 4) * .035))
			else:
				for plank in range(3):
					var wood := Color("d9d9d9").lerp(Color.WHITE, float((x * 3 + y * 5 + plank * 7) % 11) / 11)
					floor_mesh.slab(Rect2(x+.009, y+plank/3.0+.01, .982, .312), .022, .07, wood)
			if Grid.structural_blocked(layout, cell):
				parts.frame.block(center, .32, Vector3(.98, .62, .58), STONE)
				parts.roof.block(center, .65, Vector3(1.0, .10, .65), TIMBER)
			for side in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
				var neighbor: Vector2i = cell + side
				if Grid.has_room(layout, neighbor): continue
				if neighbor == Vector2i(Grid.vec(layout.entrance)) or neighbor == Vector2i(Grid.vec(layout.exit)):
					# The guests pass underneath this continuous piece of the west eave.
					canopy.add_run(id,PackedVector2Array([Vector2(x,y+1),Vector2(x,y)]))
					continue
				if not boundaries.has(id): boundaries[id] = {}
				_record_exterior_edge(boundaries[id], cell, side)
	for id in geometry_by_room:
		var wing := Node3D.new()
		wing.name = id
		rooms.add_child(wing)
		var parts: Dictionary = geometry_by_room[id]
		var layers := {}
		for key in ["floor", "frame", "roof"]:
			var layer := Node3D.new()
			layer.name = key
			wing.add_child(layer)
			parts[key].finish(layer, preload("res://assets/materials/dining_floor.tres") if key == "floor" else _material("stone" if key == "frame" else "plain"))
			if key == "floor": parts.tile.finish(layer, _material("stone"))
			layers[key] = layer
		var area: Rect2i = footprints[id]
		var attachment := _building_joint(layout,str(id),area)
		_build_bays(id,layers,boundaries.get(id,{}))
		layers.anchor=attachment.anchor
		layers.across=attachment.across
		var ceiling:=Node3D.new()
		ceiling.name="Soffit"
		layers.roof.add_child(ceiling)
		var boards:=Geometry.new()
		var beams:=Geometry.new()
		boards.slab(Rect2(area),3.96,.07,Color("b99774"))
		for x in range(area.position.x+1,area.end.x,3):
			beams.slab(Rect2(x,area.position.y,.16,area.size.y),3.82,.19,Color("715242"))
		boards.finish(ceiling,canopy.ridge_material)
		beams.finish(ceiling,canopy.ridge_material)
		ceiling.visible=exterior_amount>.001
		ceiling_panels.append(ceiling)
		wings[id] = layers
	rooms.set_meta("plots",footprints)
	weather_field.shelter_rooms(footprints,DEPTH)
	atmosphere.shelter_rooms(footprints)
	_set_window_patches(layout,footprints)
	roof_panels = canopy.build(wings, footprints, _material("wood"))
	canopy.set_cover(exterior_amount)
	_keep_roof_shadows()
	for panel in roof_panels: panel.visible = exterior_amount > .001
	house_bounds = Rect2(Grid.occupied_bounds(layout)).grow_individual(2.8,5.,2.4,1.8)
	var entrance := Grid.vec(layout.entrance)
	_ensure_frontage(entrance)
	lanterns.append_array(porch_lamps)
	for point in [entrance + Vector2(.68, -.43), Vector2(7.2, 4.5), Vector2(8.4, 12.5), Vector2(14.9, 10.3), Vector2(18.3, 12.7)]:
		if point.x > 1.0 and not Grid.has_room(layout, Vector2i(point)): continue
		var lamp := OmniLight3D.new()
		lamp.set_meta("wing_id", str(Grid.plot_at(layout, Vector2i(point)).get("id", "")))
		lamp.position = Vector3(point.x, 2.1, point.y * DEPTH)
		lamp.light_color = Color("ffc484")
		lamp.omni_range = 7.6
		lamp.omni_attenuation = .80
		var owner_id:=str(Grid.plot_at(layout,Vector2i(point)).get("id","homestead"))
		wings[owner_id].frame.add_child(lamp)
		var glass := MeshInstance3D.new()
		var shade := CylinderMesh.new()
		shade.top_radius = .077
		shade.bottom_radius = .095
		shade.height = .175
		shade.radial_segments = 8
		shade.rings = 1
		var amber := StandardMaterial3D.new()
		amber.albedo_color = Color("e8b777")
		amber.emission_enabled = true
		amber.emission = Color("fcca86")
		amber.emission_energy_multiplier = .6
		shade.material = amber
		glass.mesh = shade
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.add_child(glass)
		var chain := Geometry.new()
		chain.block(point,3.01,Vector3(.034,1.65,.034),Color("5f4b39"))
		chain.finish(wings[owner_id].frame,_material())
		lanterns.append(lamp)
	_select_room_shadow_lamp()
	# Restores and restarts can remove a wing while its reveal is in progress.
	for id in construction.keys():
		if not wings.has(id): construction.erase(id)
		else: _pose_construction(id, construction[id])

# A later adjacent purchase must not change a wing's construction direction.
# Measure only the seam available when that plot was bought.
func _building_joint(layout: Dictionary,id: String,area: Rect2i) -> Dictionary:
	var earlier: Dictionary={"homestead":true}
	for plot_id in layout.unlocked_plots:
		if plot_id==id:break
		earlier[plot_id]=true
	var winner:=Vector2i.UP
	var longest:=-1
	for side: Vector2i in [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]:
		var count:=0
		var horizontal:=side.y!=0
		for n in range(area.size.x if horizontal else area.size.y):
			var neighbor:=Vector2i(area.position.x+n,area.position.y-1 if side.y<0 else area.end.y) if horizontal else Vector2i(area.position.x-1 if side.x<0 else area.end.x,area.position.y+n)
			if Grid.has_room(layout,neighbor) and earlier.has(Grid.plot_at(layout,neighbor).get("id","homestead")):count+=1
		if count>longest:
			longest=count
			winner=side
	return {"across":winner.x!=0,"anchor":Vector2(area.position.x if winner.x<0 else area.end.x,area.position.y if winner.y<0 else area.end.y)}

func _ensure_frontage(entrance: Vector2) -> void:
	if frontage_gate==entrance and is_instance_valid(doorway): return
	frontage_gate=entrance
	court.position.z=(entrance.y-12.)*DEPTH
	_clear(frontage)
	porch_lamps.clear()
	doorway = preload("res://assets/tavern/hinged_door.glb").instantiate() as Node3D
	doorway.position = Vector3(.855,.02,(entrance.y+1.)*DEPTH)
	doorway.rotation.y = -PI*.5
	frontage.add_child(doorway)
	_bind_entrance_glass(doorway)
	_place_register()
	left_hinge = doorway.find_child("LeftHinge",true,false)
	right_hinge = doorway.find_child("RightHinge",true,false)
	open_door(door_open)
	var vestibule_lamp := OmniLight3D.new()
	vestibule_lamp.position = doorway.position+Vector3(3.2,2.35,-.6)
	vestibule_lamp.light_color = Color("ffd295")
	vestibule_lamp.light_energy = 1.4
	vestibule_lamp.omni_range = 8.
	frontage.add_child(vestibule_lamp)
	var chimney_model := preload("res://assets/tavern/stone_chimney.glb").instantiate() as Node3D
	chimney_model.position = Vector3(2.72,0,1.83*DEPTH)
	frontage.add_child(chimney_model)
	var porch := preload("res://assets/tavern/entrance_porch.glb").instantiate() as Node3D
	porch.rotation.y = float(Plan.porch.yaw)
	porch.position = Vector3(Plan.porch.porch_x,0,(entrance.y+float(Plan.porch.porch_gate_offset))*DEPTH)
	frontage.add_child(porch)
	porch_canopy=porch.find_child("PorchCanopy",true,false)
	if porch_canopy:porch_canopy.visible=exterior_amount>.04 or gate_preview or door_camera>.04
	_menu_frontage(entrance)
	_bind_entrance_glass(porch)
	# Broad, unshadowed sky bounce from the open side of the porch. The small
	# radius and cut-off keep the cool return local to the frame and brass.
	porch_sky = SpotLight3D.new()
	porch_sky.name = "PorchSkyBounce"
	porch_sky.position = doorway.position + Vector3(-3.8,3.55,1.55)
	porch_sky.spot_range = 5.9
	porch_sky.spot_angle = 39.
	porch_sky.spot_attenuation = .83
	porch_sky.light_specular = .77
	frontage.add_child(porch_sky)
	porch_sky.look_at(doorway.global_position+Vector3(0,1.55,0))
	for side in [-1.25,1.25]:
		var lantern := OmniLight3D.new()
		lantern.position = Vector3(side,2.1,1.8)
		lantern.light_color = Color("ffd39a") if side < 0 else Color("ffdaac")
		lantern.omni_range = 3.85 if side < 0 else 3.25
		lantern.omni_attenuation = .82
		lantern.light_specular = .96
		lantern.shadow_enabled = side < 0
		lantern.shadow_caster_mask = 0xffffd
		lantern.shadow_bias = .055
		lantern.shadow_normal_bias = .20
		lantern.set_meta("flame_gain",1.18 if side < 0 else .72)
		lantern.set_meta("wing_id","homestead")
		porch.add_child(lantern)
		porch_lamps.append(lantern)

func _record_exterior_edge(edges: Dictionary, cell: Vector2i, side: Vector2i) -> void:
	var horizontal := side.y != 0
	var line := cell.y if horizontal else cell.x
	if side == Vector2i.RIGHT or side == Vector2i.DOWN: line += 1
	var edge := Vector3i(side.x, side.y, line)
	if not edges.has(edge): edges[edge] = []
	edges[edge].append(cell.x if horizontal else cell.y)

func preview_expansion(plot: Dictionary, show_preview: bool, eligible: bool, focused: bool) -> void:
	# A camera move or a change in cash must never rebuild the model.
	if plot.is_empty() or site_layout.is_empty():
		if not projection.plot_id.is_empty(): projection.clear()
		return
	var b: Dictionary = plot.bounds
	var area := Rect2i(int(b.left), int(b.top), int(b.right-b.left+1), int(b.bottom-b.top+1))
	var rebuild := projection.plot_id != str(plot.id) or projection.bounds != area
	if not show_preview:
		if rebuild and not projection.plot_id.is_empty(): projection.clear()
		projection.hide()
		return
	if rebuild:
		projection.configure(str(plot.id), area, DEPTH)
		var edges := {}
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var cell := Vector2i(x,y)
				for side: Vector2i in Grid.DIRECTIONS:
					var neighbor := cell + side
					if area.has_point(neighbor) or Grid.has_room(site_layout, neighbor): continue
					if neighbor == Vector2i(Grid.vec(site_layout.entrance)) or neighbor == Vector2i(Grid.vec(site_layout.exit)): continue
					_record_exterior_edge(edges, cell, side)
		_build_bays(str(plot.id), {"floor":projection, "frame":projection}, edges, true)
		projection.coat_walls()
	projection.set_appearance(eligible, focused, rebuild)
	projection.show()

func _build_bays(id: String, layers: Dictionary, edges: Dictionary, preview := false) -> void:
	for key: Vector3i in edges:
		var cells: Array = edges[key]
		cells.sort()
		var start: int = cells[0]
		var last := start
		for n in range(1, cells.size() + 1):
			if n < cells.size() and cells[n] == last + 1:
				last += 1
				continue
			var length := last + 1 - start
			var sections := 2 if length > 8 else 1
			for i in range(sections):
				var split := 7 if length >= 11 else ceili(length*.58)
				var begin := start if i == 0 else start + split
				var end := start + length if i == sections - 1 else start + split
				_attach_bay(id,layers, key, begin, end, preview)
			if n < cells.size():
				start = int(cells[n])
				last = start

func _attach_bay(id: String,layers: Dictionary, edge: Vector3i, begin: int, end: int, preview: bool) -> void:
	var horizontal := edge.y != 0
	var middle := (begin + end) * .5
	var center := Vector2(middle, edge.z) if horizontal else Vector2(edge.z, middle)
	var source := STRAIGHT_SILL
	if edge.y < 0:
		source = HEARTH_BAY if begin == 1 else STRAIGHT_WALL
	elif edge.x < 0 and end <= 12:
		source = WINDOW_BAY if begin == 1 else STRAIGHT_WALL
	elif edge.x > 0:
		source = WINDOW_BAY if begin == 1 and end <= 7 else STRAIGHT_WALL
	elif edge.y > 0 and begin == 1:
		source = VERANDA
	var rotation_y := atan2(-float(edge.x), -float(edge.y))
	var module := source.instantiate() as Node3D
	var span := float(end - begin)
	var depth_scale := minf(1.0, span / 3.0)
	if edge.x > 0 and begin >= 7: depth_scale *= .76
	if not preview:
		var key := source.resource_path.get_file().get_basename()
		var line := PackedVector2Array()
		var along := Vector2(-edge.y,edge.x)
		var outward := Vector2(edge.x,edge.y)
		for p in facade_profiles[key].line:
			line.append(center + along * (float(p[0])*span/6.) + outward*float(p[1])*depth_scale)
		canopy.add_run(id,line)
	for layer_name in BAY_LAYERS:
		var piece := module.find_child(layer_name, true, false) as Node3D
		if piece == null: continue
		var target: Node3D = layers[BAY_LAYERS[layer_name]]
		var authored := piece.transform
		piece.owner = null
		piece.get_parent().remove_child(piece)
		target.add_child(piece)
		# Incorporate DEPTH after rotation so every join lands on the same grid edge.
		var basis := Basis(Vector3.UP, rotation_y) * Basis.from_scale(Vector3(span / 6.0, 1, depth_scale))
		basis = Basis.from_scale(Vector3(1,1,DEPTH)) * basis
		piece.transform = Transform3D(basis, Vector3(center.x,0,center.y * DEPTH)) * authored
	module.free()

func start_construction(id: String) -> void:
	if not wings.has(id): return
	if projection.plot_id == id: projection.clear()
	construction[id] = 0.0
	_pose_construction(id, 0.0)
	_set_new_furniture(id, 0.0)

func finish_construction() -> void:
	advance_construction(BUILD_SECONDS)

func advance_construction(delta: float) -> void:
	for id in construction.keys():
		var elapsed := minf(BUILD_SECONDS, float(construction[id]) + delta)
		construction[id] = elapsed
		_pose_construction(id, elapsed)
		_set_new_furniture(id, elapsed)
		if elapsed >= BUILD_SECONDS: construction.erase(id)

func _pose_construction(id: String, elapsed: float) -> void:
	var parts: Dictionary = wings[id]
	var anchor: Vector2 = parts.anchor
	var across: bool = parts.across
	var floor_ratio := smoothstep(0.0, .64, elapsed)
	var ratio := maxf(.001, floor_ratio)
	parts.floor.scale = Vector3(ratio if across else 1.0, 1.0, 1.0 if across else ratio)
	parts.floor.position = Vector3(anchor.x * (1.0-ratio), 0, 0) if across else Vector3(0, 0, anchor.y * DEPTH * (1.0-ratio))
	parts.frame.visible = elapsed > .27
	parts.frame.scale.y = maxf(.001, smoothstep(.27, 1.10, elapsed))
	parts.roof.visible = elapsed > .98
	var span := maxf(.001,smoothstep(.98,1.43,elapsed))
	parts.roof.scale = Vector3(span if across else 1.,1.,1. if across else span)
	parts.roof.position = Vector3(anchor.x*(1.-span) if across else 0.,(1.-smoothstep(.98,1.49,elapsed))*.36,0. if across else anchor.y*DEPTH*(1.-span))

func furniture_revealed(fixture_id: String) -> bool:
	var wing_id: String = fixture_plots.get(fixture_id, "")
	return float(construction.get(wing_id, BUILD_SECONDS)) >= 1.1

func _set_new_furniture(id: String, elapsed: float) -> void:
	if elapsed>0. and elapsed<1.1:return
	var ratio := maxf(.001, smoothstep(1.1, BUILD_SECONDS, elapsed))
	for fixture in fixture_plots:
		if fixture_plots[fixture] == id:
			fixture_models[fixture].visible = elapsed>=1.1 and fixture!=dragged_fixture
			fixture_models[fixture].scale.y = ratio
	if furniture_batches.has(id):
		for batch in furniture_batches[id].values(): batch.refresh()

const RecipeArt = preload("res://scripts/visuals/recipe_art.gd")
var recipe_case: Node3D
var menu_caption: Label3D
var menu_samples := Node3D.new()
var menu_key := ""
var prop_materials := {}
var prop_scenes := {}

func _prop_surface(base: StandardMaterial3D) -> StandardMaterial3D:
	var key := base.resource_name
	if prop_materials.has(key): return prop_materials[key]
	var mat := base.duplicate() as StandardMaterial3D
	mat.normal_enabled = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	match key:
		"Inn oak":
			mat.albedo_texture=OAK_ALBEDO
			mat.normal_texture=OAK_NORMAL
			mat.albedo_color=Color.WHITE
		"Dressed stone":
			mat.albedo_texture=STONE_ALBEDO
			mat.normal_texture=STONE_NORMAL
			mat.albedo_color=Color("d7d1bd")
		_:
			mat.albedo_texture=preload("res://assets/materials/prop-grain.webp")
			mat.normal_texture=preload("res://assets/materials/prop-grain-normal.png")
			mat.normal_scale=.28 if mat.metallic>.4 else .48
	prop_materials[key]=mat
	return mat

func _service_model(key: String) -> PackedScene:
	if not prop_scenes.has(key):prop_scenes[key]=load("res://assets/tavern/service/%s.glb"%key)
	return prop_scenes[key]

func _menu_frontage(entrance: Vector2) -> void:
	recipe_case = _service_model("menu_case").instantiate()
	recipe_case.name = "MenuDisplay"
	recipe_case.position = Vector3(-2.9,-.45,(entrance.y-1.9)*DEPTH)
	recipe_case.scale=Vector3.ONE*1.5
	frontage.add_child(recipe_case)
	if menu_samples.get_parent():menu_samples.get_parent().remove_child(menu_samples)
	recipe_case.add_child(menu_samples)
	var glass:=StandardMaterial3D.new()
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color=Color(.56,.84,.87,.17)
	glass.roughness=.19
	for side in [0,1,2]:
		var pane:=MeshInstance3D.new()
		var plate:=BoxMesh.new()
		plate.size=Vector3(.78,.36,.012) if side==0 else Vector3(.012,.36,.5)
		pane.mesh=plate
		pane.material_override=glass
		pane.position=Vector3(0,.92,.25) if side==0 else Vector3(-.39 if side==1 else .39,.92,0.)
		pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		recipe_case.add_child(pane)
	var sign:Node3D=_service_model("menu_sign").instantiate()
	sign.name="TodaysMenu"
	sign.position=recipe_case.position+Vector3(-.82,0.,.54)
	sign.scale=Vector3.ONE*1.5
	frontage.add_child(sign)
	menu_caption=Label3D.new()
	menu_caption.text=tr("今日菜谱")
	menu_caption.font=preload("res://assets/fonts/body.tres")
	menu_caption.font_size=28
	menu_caption.pixel_size=.0027
	menu_caption.outline_size=3
	menu_caption.modulate=Color("ffe5aa")
	menu_caption.position=Vector3(0,.65,.055)
	sign.add_child(menu_caption)
	for root_node in [recipe_case,sign]:
		for piece:MeshInstance3D in root_node.find_children("*","MeshInstance3D",true,false):
			for i in piece.mesh.get_surface_count():
				var source:=piece.mesh.surface_get_material(i) as StandardMaterial3D
				if source:piece.set_surface_override_material(i,_prop_surface(source))
	menu_key=""

func set_menu(items: Array, recipes: Dictionary) -> void:
	if not is_instance_valid(menu_caption):return
	var signature:=TranslationServer.get_locale()+str(items)
	if menu_key==signature:return
	menu_key=signature
	_clear(menu_samples)
	var names:=PackedStringArray()
	for i in items.size():
		var id:String=items[i]
		names.append(tr(str(recipes[id].name)))
		var sample:=Sprite3D.new()
		sample.texture=RecipeArt.image(id)
		sample.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sample.shaded=true
		sample.double_sided=true
		sample.rotation.x=-PI*.39
		var span:=.76/maxi(1,items.size())
		sample.pixel_size=minf(.27,span)/sample.texture.get_width()
		sample.position=Vector3(-.38+span*(i+.5),.80,.08)
		menu_samples.add_child(sample)
	menu_caption.text=tr("今日菜谱")+"\n"+"\n".join(names)

func _display_trophy(model: Node3D, id: String) -> void:
	if relics.is_empty():
		var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/relics.json"))
		for item: Dictionary in entries: relics[item.id] = item
	if not relics.has(id): return
	var item: Dictionary = relics[id]
	var sculpture: PackedScene = load("res://assets/tavern/trophies/%s.glb" % item.art)
	var display := sculpture.instantiate() as Node3D
	display.name = "GalleryTrophy"
	display.position.y = .34
	display.scale = Vector3.ONE * 1.35
	model.add_child(display)
	for piece: MeshInstance3D in display.find_children("*","MeshInstance3D",true,false):
		for i in piece.mesh.get_surface_count():
			var base := piece.mesh.surface_get_material(i) as StandardMaterial3D
			if base == null: continue
			base=_prop_surface(base)
			piece.set_surface_override_material(i,base)
			if not piece.mesh.surface_get_material(i).resource_name.begins_with("Enamel"):continue
			if not trophy_paints.has(id):
				var enamel := base.duplicate() as StandardMaterial3D
				enamel.albedo_color = Color(item.color)
				trophy_paints[id] = enamel
			piece.set_surface_override_material(i, trophy_paints[id])

func set_table_reveal(enabled: bool) -> void:
	if reveal_tables == enabled: return
	reveal_tables = enabled
	for finish: Dictionary in table_finishes.values():
		finish.surface.next_pass = finish.reveal if enabled else null

func _table_mesh(source: Mesh) -> Mesh:
	# Each GLB has separate wood, enamel, metal and ceramic surfaces. Share
	# both passes across every instance, including the table being carried.
	var mesh := source.duplicate() as Mesh
	for i in mesh.get_surface_count():
		var original := source.surface_get_material(i) as StandardMaterial3D
		if original == null: continue
		if not table_finishes.has(original):
			var base := original.duplicate() as StandardMaterial3D
			var through := ShaderMaterial.new()
			through.shader = TABLE_REVEAL
			through.render_priority = 1
			through.set_shader_parameter("pigment",base.albedo_color)
			if base.albedo_texture != null: through.set_shader_parameter("grain",base.albedo_texture)
			base.next_pass = through if reveal_tables else null
			table_finishes[original] = {"surface":base,"reveal":through}
		mesh.surface_set_material(i,table_finishes[original].surface)
	return mesh

func _fixture_pose(f: Dictionary) -> Transform3D:
	var area := Grid.footprint(f)
	var center := Vector2(area.position) + Vector2(area.size) * .5
	var angle := -Grid.rotation(f) * PI * .5 if area.size == Vector2i.ONE else 0.
	return Transform3D(Basis(Vector3.UP,angle), Vector3(center.x,0.,center.y*DEPTH))

func _table_art(f: Dictionary, model: Node3D, wing: String, moving := false) -> void:
	var area := Grid.footprint(f)
	var scale_factor := Vector3(area.size.x*.97,1.05,area.size.y*DEPTH*.97)
	_add_furniture_art(DINING_TABLE,model,wing,Transform3D(Basis.from_scale(scale_factor),Vector3.ZERO),moving)
	for cell: Vector2i in Grid.interaction_cells(f):
		var seat := Grid.chair_position(f,cell)
		var outward := Vector2(cell)-seat
		var position_3d := Vector3(seat.x+.5,.065,(seat.y+.5)*DEPTH)
		var pose := Transform3D(Basis(Vector3.UP,atan2(outward.x,outward.y)),position_3d)
		_add_furniture_art(DINING_CHAIR,model,wing,model.transform.affine_inverse()*pose,moving)

func move_fixture_preview(fixture: Dictionary, cell: Vector2i, rotation_override := -1) -> void:
	if fixture.is_empty():
		table_preview.hide()
		return
	var rotation := rotation_override if fixture.type=="decoration" and rotation_override>=0 else Grid.rotation(fixture)
	var shape := [fixture.id,fixture.type,fixture.get("capacity",1),rotation]
	if table_preview.visible and shape == preview_shape and cell == preview_cell: return
	preview_cell = cell
	var ghost := fixture.duplicate()
	ghost.rotation=rotation
	ghost.pos = [cell.x,cell.y]
	table_preview.transform = _fixture_pose(ghost)
	if shape != preview_shape:
		preview_shape = shape
		_clear(table_preview)
		_populate_fixture(ghost,table_preview,"",true)
	table_preview.position.y = .13
	table_preview.show()

func _add_furniture_art(scene: PackedScene, anchor: Node3D, wing: String, local_pose: Transform3D, moving := false) -> void:
	if not furniture_parts.has(scene):
		var original := scene.instantiate() as Node3D
		var parts: Array = []
		var pieces := original.find_children("*", "MeshInstance3D", true, false)
		if original is MeshInstance3D: pieces.append(original)
		for piece: MeshInstance3D in pieces:
			var relative := Transform3D.IDENTITY
			var current: Node3D = piece
			while current != original:
				relative = current.transform * relative
				current = current.get_parent_node_3d()
			var mesh := _table_mesh(piece.mesh) if scene in [DINING_TABLE,DINING_CHAIR] else piece.mesh
			if scene.resource_path.begins_with("res://assets/tavern/service/"):
				mesh=piece.mesh.duplicate()
				for slot in mesh.get_surface_count():
					var base:=mesh.surface_get_material(slot) as StandardMaterial3D
					if base:mesh.surface_set_material(slot,_prop_surface(base))
			parts.append({"mesh":mesh, "pose":original.transform * relative})
		original.free()
		furniture_parts[scene] = parts
	if moving:
		for part in furniture_parts[scene]:
			var piece := MeshInstance3D.new()
			piece.mesh = part.mesh
			piece.transform = local_pose * part.pose
			anchor.add_child(piece)
		return
	if not furniture_batches.has(wing): furniture_batches[wing] = {}
	var room: Dictionary = furniture_batches[wing]
	for part in furniture_parts[scene]:
		if not room.has(part.mesh):
			var batch := FurnitureBatch.new(part.mesh)
			fixtures.add_child(batch)
			room[part.mesh] = batch
		room[part.mesh].add_fixture(anchor, local_pose * part.pose)

func _build_fixtures(layout: Dictionary) -> void:
	_clear(fixtures)
	furniture_batches.clear()
	fixture_models.clear()
	stove_embers.clear()
	ember_tick = -2
	fixture_plots.clear()
	for f in layout.facilities:
		if not Grid.placed(f): continue
		var model := Node3D.new()
		fixtures.add_child(model)
		fixture_models[f.id] = model
		fixture_plots[f.id] = str(Grid.plot_at(layout, Vector2i(Grid.vec(f.pos))).get("id", ""))
		model.transform = _fixture_pose(f)
		_populate_fixture(f,model,fixture_plots[f.id])

func _add_stove(anchor: Node3D, id: String, moving: bool) -> void:
	var instance := STOVE.instantiate() as Node3D
	anchor.add_child(instance)
	var stove := instance as MeshInstance3D
	if stove == null: stove = instance.find_child("Cauldron", true, false) as MeshInstance3D
	if stove == null: return
	for slot in stove.mesh.get_surface_count():
		var surface := stove.mesh.surface_get_material(slot) as StandardMaterial3D
		if surface == null or surface.resource_name != "Stove_embers": continue
		var embers := surface.duplicate() as StandardMaterial3D
		embers.albedo_color = Color("49372c")
		embers.emission_energy_multiplier = .06
		stove.set_surface_override_material(slot, embers)
		if not moving: stove_embers[id] = embers
		break

func sync_stove_embers(sim) -> void:
	var tick := int(sim.tick) if sim.phase == "DAY" else -1
	if tick == ember_tick: return
	ember_tick = tick
	var active := {}
	if tick >= 0:
		for member: Dictionary in sim.staff:
			var job: Dictionary = member.task
			if job.get("kind") == "COOK" and job.get("stage") == "ACTION":
				active[job.stove_id] = clampf(float(tick - job.started_tick) / maxi(1, job.done_tick - job.started_tick), 0., 1.)
	for id in stove_embers:
		var surface: StandardMaterial3D = stove_embers[id]
		var heat := float(active.get(id, -1.))
		surface.albedo_color = Color("49372c") if heat < 0. else Color("a14419").lerp(Color("ffd278"), heat)
		surface.emission_energy_multiplier = .06 if heat < 0. else lerpf(.48, 1.55, heat)

func _populate_fixture(f: Dictionary,model: Node3D,wing: String,moving := false) -> void:
	var area: Rect2i = Grid.footprint(f)
	var mesh := Geometry.new()
	var glow := Geometry.new()
	match f.type:
		"table":
			_table_art(f,model,wing,moving)
		"trophy_shop":
			mesh.block(Vector2.ZERO,.22,Vector3(.91,.42,.76),STONE)
			var coffer:=preload("res://assets/tavern/hextech_coffer.glb").instantiate() as Node3D
			coffer.name="HextechCoffer"
			coffer.position.y=.44
			model.add_child(coffer)
		"stove":
			_add_stove(model, str(f.id), moving)
		"wall":
			mesh.block(Vector2.ZERO, .36, Vector3(.94, .70, .22), TIMBER)
			mesh.block(Vector2.ZERO, .73, Vector3(.98, .095, .28), BRASS.darkened(.31))
		"trophy":
			mesh.block(Vector2.ZERO, .16, Vector3(.65, .32, .60), STONE)
			_display_trophy(model, str(f.relic_id))
		"decoration":
			var shape:=Vector3(area.size.x*.88,1.07,area.size.y*DEPTH*.88)
			_add_furniture_art(_service_model(f.decoration_id),model,wing,Transform3D(Basis.from_scale(shape),Vector3.ZERO),moving)
		"order","pass","slot","cashier","decor_shop":
			_add_furniture_art(_service_model(f.type),model,wing,Transform3D.IDENTITY,moving)
	mesh.finish(model, _material("wood" if f.type in ["table", "wall", "slot", "cashier", "decor_shop"] else "plain"))
	glow.finish(model, _material("glow"))

func preview_wall_run(cells: Array, turns: int) -> void:
	if cells==wall_cells and turns==wall_turns: return
	wall_cells=cells.duplicate()
	wall_turns=turns
	if cells.is_empty():
		wall_preview.hide()
		return
	if wall_preview.multimesh==null:
		var sample:=Node3D.new()
		_populate_fixture({"id":"wall_preview","type":"wall","pos":[0,0],"rotation":0},sample,"",true)
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=(sample.get_child(0) as MeshInstance3D).mesh
		wall_preview.multimesh=batch
		sample.free()
	wall_preview.multimesh.instance_count=cells.size()
	for i in cells.size():
		var at:=Vector2i(cells[i])
		wall_preview.multimesh.set_instance_transform(i,Transform3D(Basis(Vector3.UP,-PI*.5*turns),Vector3(at.x+.5,.10,(at.y+.5)*DEPTH)))
	wall_preview.show()

func charge_gallery_coffer(tier: int) -> void:
	var fixture: Node3D = fixture_models.get("trophy_shop")
	if not is_instance_valid(fixture): return
	var shade := preload("res://scripts/core/trophies.gd").grade_color(tier)
	var core := fixture.get_meta("charged_core",null) as StandardMaterial3D if fixture.has_meta("charged_core") else null
	if core == null:
		for piece: MeshInstance3D in fixture.find_children("*","MeshInstance3D",true,false):
			for i in piece.mesh.get_surface_count():
				var source := piece.mesh.surface_get_material(i) as StandardMaterial3D
				if source == null or source.resource_name != "Gate_glass": continue
				if core == null:
					core = source.duplicate() as StandardMaterial3D
					core.albedo_texture = null
					core.emission_texture = null
					fixture.set_meta("charged_core",core)
				piece.set_surface_override_material(i,core)
	if core != null:
		core.albedo_color = shade
		core.emission = shade
		core.emission_energy_multiplier = 1.1 + tier*.18

func open_gallery_coffer() -> void:
	var fixture: Node3D=fixture_models.get("trophy_shop")
	if not is_instance_valid(fixture):return
	var lid:=fixture.find_child("CofferHinge",true,false) as Node3D
	if lid==null:return
	var previous=lid.get_meta("opening",null) if lid.has_meta("opening") else null
	if previous is Tween:previous.kill()
	var motion:=lid.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	lid.set_meta("opening",motion)
	motion.tween_property(lid,"rotation:x",-1.69,.56)
	motion.tween_interval(.78)
	motion.tween_property(lid,"rotation:x",0.,.48)

func _tree(mesh: Geometry, point: Vector2, scale_factor: float) -> void:
	mesh.block(point, scale_factor * .50, Vector3(.14, scale_factor, .16), TIMBER)
	for i in range(4):
		var shift := Vector2.from_angle(i * TAU / 4.0) * scale_factor * .18
		mesh.crown(point + shift, scale_factor * (.67 + i * .03), scale_factor * .43, Color("426a53").lightened(float(i) * .063))

class Geometry:
	var surface := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	func slab(area: Rect2, height: float, thickness: float, color: Color) -> void:
		block(area.get_center(), height, Vector3(area.size.x, thickness, area.size.y), color)

	func block(at: Vector2, height: float, extent: Vector3, color: Color) -> void:
		var lo := Vector3(at.x - extent.x * .5, height - extent.y * .5, (at.y - extent.z * .5) * DEPTH)
		var hi := Vector3(at.x + extent.x * .5, height + extent.y * .5, (at.y + extent.z * .5) * DEPTH)
		var a := Vector3(lo.x, lo.y, lo.z)
		var b := Vector3(hi.x, lo.y, lo.z)
		var c := Vector3(hi.x, lo.y, hi.z)
		var d := Vector3(lo.x, lo.y, hi.z)
		var e := Vector3(lo.x, hi.y, lo.z)
		var f := Vector3(hi.x, hi.y, lo.z)
		var g := Vector3(hi.x, hi.y, hi.z)
		var h := Vector3(lo.x, hi.y, hi.z)
		_quad(e, f, g, h, Vector3.UP, color)
		_quad(a, d, c, b, Vector3.DOWN, color)
		_quad(a, b, f, e, Vector3.FORWARD, color.darkened(.08))
		_quad(b, c, g, f, Vector3.RIGHT, color.darkened(.10))
		_quad(c, d, h, g, Vector3.BACK, color.darkened(.04))
		_quad(d, a, e, h, Vector3.LEFT, color)

	func roof(area: Rect2, base: float, rise: float, color: Color) -> void:
		var a := Vector3(area.position.x, base, area.position.y * DEPTH)
		var b := Vector3(area.end.x, base, area.position.y * DEPTH)
		var c := Vector3(area.end.x, base, area.end.y * DEPTH)
		var d := Vector3(area.position.x, base, area.end.y * DEPTH)
		var r := Vector3(a.x, base + rise, area.get_center().y * DEPTH)
		var s := Vector3(b.x, base + rise, r.z)
		_quad(a, b, s, r, Vector3(0, area.size.y * DEPTH * .5, -rise).normalized(), color.lightened(.09))
		_quad(r, s, c, d, Vector3(0, area.size.y * DEPTH * .5, rise).normalized(), color)
		_tri(d, a, r, Vector3.LEFT, color.darkened(.21))
		_tri(b, c, s, Vector3.RIGHT, color.darkened(.27))
		for n in range(1, 7):
			var edge := float(n) / 7.0
			var front := lerpf(area.position.y, area.get_center().y, edge)
			var back := lerpf(area.end.y, area.get_center().y, edge)
			for z in [front, back]:
				block(Vector2(area.get_center().x, z), base + rise * edge, Vector3(area.size.x, .035, .032), color.lightened(.15))

	func crown(at: Vector2, height: float, radius: float, color: Color) -> void:
		for i in range(6):
			var a2 := at + Vector2.from_angle(i * TAU / 6.0) * radius
			var b2 := at + Vector2.from_angle((i + 1) * TAU / 6.0) * radius
			var a := Vector3(a2.x, height, a2.y * DEPTH)
			var b := Vector3(b2.x, height, b2.y * DEPTH)
			var top := Vector3(at.x, height + radius * 1.4, at.y * DEPTH)
			var bottom := Vector3(at.x, height - radius * .62, at.y * DEPTH)
			_tri(a, top, b, (b - a).cross(top - a).normalized(), color.lightened(float(i % 3) * .08))
			_tri(b, bottom, a, (a - b).cross(bottom - b).normalized(), color.darkened(.15))

	func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
		_face([a, b, c, d], normal, color)

	func _tri(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
		_face([a, b, c], normal, color)

	func _face(points: Array[Vector3], normal: Vector3, color: Color) -> void:
		var axis := Vector3.FORWARD if absf(normal.x) > .75 else Vector3.RIGHT
		var tangent := (axis - normal * axis.dot(normal)).normalized()
		var bitangent := normal.cross(tangent)
		surface.set_normal(normal)
		surface.set_tangent(Plane(tangent.x, tangent.y, tangent.z, 1.0))
		surface.set_color(color)
		for point in points:
			surface.set_uv(Vector2(point.dot(tangent), point.dot(bitangent)) * .29)
			surface.add_vertex(point)
		surface.add_index(count)
		surface.add_index(count + 1)
		surface.add_index(count + 2)
		if points.size() == 4:
			surface.add_index(count)
			surface.add_index(count + 2)
			surface.add_index(count + 3)
		count += points.size()

	func finish(parent: Node3D, material: Material) -> void:
		if count == 0: return
		var node := MeshInstance3D.new()
		node.mesh = surface.commit()
		node.material_override = material
		parent.add_child(node)
