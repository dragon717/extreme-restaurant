extends SubViewport
## The tavern displays this transparent render as a 2D illustration. Only the
## inspected hero uses a skeleton and a full-resolution render target.
var camera := Camera3D.new()
var figure: Node3D
var animation: AnimationPlayer
var appearance := ""

func _init() -> void:
	size = Vector2i(1080,1080)
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE

func _ready() -> void:
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color.WHITE
	sky.ambient_light_energy = 1.
	camera.environment = sky

func display(asset: String, bytes: PackedByteArray, framing: Dictionary) -> bool:
	if bytes.is_empty(): return false
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	state.handle_binary_image = GLTFState.HANDLE_BINARY_EMBED_AS_UNCOMPRESSED
	if document.append_from_buffer(bytes, "", state) != OK: return false
	var next := document.generate_scene(state) as Node3D
	if next == null: return false
	var players := next.find_children("*","AnimationPlayer",true,false)
	if players.is_empty() or players[0].get_animation_list().is_empty():
		next.free()
		return false
	if figure:
		remove_child(figure)
		figure.free()
	figure = next
	add_child(figure)
	appearance = asset
	var at := Vector3(framing.target[0],framing.target[1],framing.target[2])
	var axis := Vector3(framing.direction[0],framing.direction[1],framing.direction[2])
	camera.size = framing.size
	camera.far = framing.distance * 3.
	camera.near = framing.distance * .01
	camera.position = at + axis * float(framing.distance)
	camera.look_at(at)
	animation = players[0]
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	var clip := animation.get_animation_list()[0]
	var motion := animation.get_animation(clip)
	motion.loop_mode = Animation.LOOP_LINEAR
	animation.play(clip)
	animation.advance(motion.length*.15/4.)
	return true
