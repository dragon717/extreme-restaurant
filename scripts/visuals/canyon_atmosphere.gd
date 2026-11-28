extends Node3D
## The water and air live in the restaurant's 3D viewport, under the HUD.
const Plan = preload("res://scripts/visuals/canyon_plan.gd")
const WATER_LEVEL := -7.09
const WORLD_LAYER := 1 << 19
const REFLECTION_INTERVAL := 1. / 12.
const REFLECTION_SIZE := 400
# Camera-ground rectangles covering the reflective lower reaches in map pixels.
const REFLECTIVE_REACHES := [Rect2(686,330,252,133), Rect2(721,463,330,112),
	Rect2(745,575,295,90), Rect2(779,665,806,105), Rect2(834,770,751,222)]
const RIVER := [ # Map row, left and right of the traced wet silhouette at 740 px.
	Vector3(0, 250, 359), Vector3(90, 247, 395), Vector3(250, 320, 436),
	Vector3(330, 282, 450), Vector3(430, 285, 494), Vector3(525, 332, 535),
	Vector3(575, 292, 693), Vector3(625, 286, 740), Vector3(650, 283, 740),
	Vector3(735, 345, 740), Vector3(850, 392, 740), Vector3(992, 480, 740),
]

var water := MeshInstance3D.new()
var air := MeshInstance3D.new()
var river_paint := ShaderMaterial.new()
var cloud_paint := ShaderMaterial.new()
var reflection: SubViewport
var mirror: Camera3D
var reflection_seconds := 0.
var enabled := false
var mirror_visible := false
var mirror_dirty := true

func _ready() -> void:
	water.name = "RiverSurface"
	water.mesh = _river_mesh()
	water.layers = WORLD_LAYER
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	river_paint.shader = preload("res://scripts/visuals/canyon_river.gdshader")
	river_paint.render_priority = -6
	river_paint.set_shader_parameter("shore", preload("res://assets/canyon_world/river-shore.png"))
	river_paint.set_shader_parameter("painted_river", preload("res://assets/canyon_world/valley_valley_color.jpg"))
	# WebGL requires a valid sampler even before the first mirror draw.
	river_paint.set_shader_parameter("mirror_image", preload("res://assets/canyon_world/river-shore.png"))
	water.material_override = river_paint
	add_child(water)
	air.name = "CloudAndGroundMist"
	var quad := QuadMesh.new()
	quad.size = Vector2(2,2)
	air.mesh = quad
	air.layers = WORLD_LAYER
	air.custom_aabb = AABB(Vector3(-800,-800,-800),Vector3(1600,1600,1600))
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud_paint.shader = preload("res://scripts/visuals/canyon_volume.gdshader")
	cloud_paint.render_priority = 24
	cloud_paint.set_shader_parameter("shelter", PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO]))
	air.material_override = cloud_paint
	add_child(air)
	water.hide()
	air.hide()

func _river_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1,RIVER.size()):
		var a: Vector3 = RIVER[i-1]
		var b: Vector3 = RIVER[i]
		for p in [Vector2(a.y,a.x),Vector2(b.y,b.x),Vector2(b.z,b.x),
			Vector2(a.y,a.x),Vector2(b.z,b.x),Vector2(a.z,a.x)]:
			var art := Vector2(clampf(p.x * 1585. / 740.,0.,1585.), p.y)
			var y := WATER_LEVEL + 9.2 * clampf((330. - art.y) / 240., 0., 1.)
			var world := (art - Plan.MAP_ORIGIN) / Plan.PIXELS
			surface.set_uv(art / Plan.ART_SIZE)
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(world.x, y, (world.y + y * .5547) * Plan.DEPTH))
	return surface.commit()

func shelter_rooms(footprints: Dictionary) -> void:
	var rooms := PackedVector4Array()
	for rect: Rect2i in footprints.values():
		rooms.append(Vector4(rect.position.x,rect.position.y*Plan.DEPTH,rect.end.x,rect.end.y*Plan.DEPTH))
	cloud_paint.set_shader_parameter("shelter_count", mini(8,rooms.size()))
	rooms.resize(8)
	cloud_paint.set_shader_parameter("shelter", rooms)

func set_light(active: bool, daylight: float, night: float, cover: float, dust: float, hour: float, season: int) -> void:
	enabled = active
	mirror_dirty = true
	water.visible = active
	air.visible = active
	if not active:
		_stop_mirror()
		return
	var fog_tints := [Color("a2b9be"), Color("94afb5"), Color("bfb9aa"), Color("a5c1d1")]
	var silver: Color = fog_tints[clampi(season,0,3)].lerp(Color("6884a9"), night*.60)
	var tint := Color("e7e7dc").lerp(Color("718bad"),night*.80)
	if hour > 14.:
		tint = tint.lerp(Color("fbc493"), smoothstep(15.,18.,hour)*(1. - night))
	var morning := 1. - smoothstep(7.,11.,hour)
	cloud_paint.set_shader_parameter("cloud_amount", (.43 + cover*.48) * (1. - night*.42) * (1. - dust*.7))
	cloud_paint.set_shader_parameter("mist_amount", .15 + .25*cover + .28*morning + (.13 if season == 3 else 0.))
	cloud_paint.set_shader_parameter("dust_amount", dust)
	cloud_paint.set_shader_parameter("overcast", cover)
	cloud_paint.set_shader_parameter("cloud_color", tint)
	cloud_paint.set_shader_parameter("mist_color", silver)
	river_paint.set_shader_parameter("daylight",daylight)
	river_paint.set_shader_parameter("night",night)
	river_paint.set_shader_parameter("overcast",cover)
	river_paint.set_shader_parameter("water_sky",Color("5d9cba").lerp(Color("234264"),night).lerp(Color("777e88"),cover*.58))

func advance(camera: Camera3D, tiles: Rect2, elapsed: float, delta: float, frozen: bool) -> void:
	if not enabled: return
	river_paint.set_shader_parameter("air_time",elapsed)
	cloud_paint.set_shader_parameter("air_time",elapsed)
	cloud_paint.set_shader_parameter("cloud_samples", 5 if tiles.size.x > 74. else 3)
	# Skip the second camera until the river occupies a meaningful part of the view.
	var art_view := Rect2(tiles.position * Plan.PIXELS + Plan.MAP_ORIGIN, tiles.size * Plan.PIXELS)
	var water_area := 0.
	for reach: Rect2 in REFLECTIVE_REACHES: water_area += art_view.intersection(reach).get_area()
	var visible_threshold := .035 if mirror_visible else .055
	if tiles.size.x > 175. or water_area < art_view.get_area() * visible_threshold:
		if mirror_visible: _stop_mirror()
		return
	reflection_seconds += delta
	if reflection_seconds < REFLECTION_INTERVAL: return
	reflection_seconds = 0.
	if reflection == null: _make_mirror(camera)
	var source := camera.get_viewport().get_visible_rect().size
	reflection.size = Vector2i(REFLECTION_SIZE,maxi(2,roundi(REFLECTION_SIZE * source.y / maxf(1.,source.x))))
	mirror.projection = camera.projection
	mirror.size = camera.size
	mirror.fov = camera.fov
	mirror.near = camera.near
	mirror.far = camera.far
	var position := camera.global_position
	position.y = WATER_LEVEL * 2. - position.y
	var forward := -camera.global_basis.z
	forward.y = -forward.y
	var up := camera.global_basis.y
	up.y = -up.y
	var mirrored_pose := Transform3D(Basis.looking_at(forward,up),position)
	if frozen and not mirror_dirty and mirror_visible and mirror.global_transform.is_equal_approx(mirrored_pose): return
	mirror.global_transform = mirrored_pose
	river_paint.set_shader_parameter("mirror_projection", mirror.get_camera_projection() * Projection(mirror.global_transform.affine_inverse()))
	river_paint.set_shader_parameter("mirror_strength",.78)
	reflection.render_target_update_mode = SubViewport.UPDATE_ONCE
	mirror_visible = true
	mirror_dirty = false

func _stop_mirror() -> void:
	if reflection: reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
	mirror_visible = false
	reflection_seconds = REFLECTION_INTERVAL
	river_paint.set_shader_parameter("mirror_strength",0.)

func _make_mirror(camera: Camera3D) -> void:
	reflection = SubViewport.new()
	reflection.name = "RiverMirror"
	reflection.world_3d = camera.get_viewport().find_world_3d()
	reflection.transparent_bg = true
	reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(reflection)
	mirror = Camera3D.new()
	# Exclude the valley's underside, the river itself and the depth composite.
	mirror.cull_mask = camera.cull_mask & ~WORLD_LAYER
	var world := camera.get_viewport().find_world_3d()
	mirror.environment = world.environment.duplicate()
	mirror.environment.glow_enabled = false
	reflection.add_child(mirror)
	mirror.make_current()
	river_paint.set_shader_parameter("mirror_image", reflection.get_texture())
