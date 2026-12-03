extends RefCounted
## The browser loads full-body atlases and splashes on demand. Desktop exports
## read the same bytes from res://. Icons and gameplay data are always local.
static var poses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/hero_poses.json"))
static var casts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/hero_casts.json"))
static var gestures:={}
static var performances: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/hero_stage.json"))
static var frame_sets := {}
static var images := {}
static var pending := {}
static var frame_waiters := {}
static var received_images: Array[Dictionary] = []

static func _remember(cache: Dictionary, key: String, value, limit: int) -> void:
	if cache.size() >= limit and not cache.has(key): cache.erase(cache.keys()[0])
	cache[key] = value

static func image_for(asset: String, part: String, callback: Callable) -> void:
	var key := asset+"/"+part+".webp"
	if images.has(key):
		if callback.is_valid(): callback.call(images[key])
		return
	if pending.has(key):
		pending[key].append(callback)
		return
	pending[key] = [callback]
	read_file(key,_receive_image.bind(key))

static func _receive_image(bytes: PackedByteArray, key: String) -> void:
	if not OS.has_feature("web"):
		_decode(bytes,key)
		return
	# Several HTTP requests may finish together. Present a frame between
	# decodes to keep camera motion and input responsive on single-thread Web.
	received_images.append({"bytes":bytes,"key":key})
	if received_images.size() != 1: return
	while not received_images.is_empty():
		await RenderingServer.frame_post_draw
		var image: Dictionary = received_images.front()
		_decode(image.bytes,image.key)
		received_images.pop_front()

static func read_file(key: String, receiver: Callable) -> void:
	var path := "res://champion_art/" + key
	if OS.has_feature("web") and not FileAccess.file_exists(path):
		_request.call_deferred(key, receiver)
		return
	var bytes := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	if receiver.is_valid(): receiver.call(bytes)

static func _request(key: String, receiver: Callable) -> void:
	if not receiver.is_valid(): return
	var tree := Engine.get_main_loop() as SceneTree
	var job := HTTPRequest.new()
	tree.root.add_child(job)
	job.timeout = 25.
	job.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
		if receiver.is_valid():
			receiver.call(body if result==HTTPRequest.RESULT_SUCCESS and code==200 else PackedByteArray())
		job.queue_free()
	)
	var base: String = JavaScriptBridge.create_object("URL", "champion-art/", JavaScriptBridge.get_interface("document").baseURI).href
	if job.request(base+key) != OK:
		if receiver.is_valid(): receiver.call(PackedByteArray())
		job.queue_free()

static func _decode(bytes: PackedByteArray, key: String) -> void:
	var picture: Texture2D
	if not bytes.is_empty():
		var raster := Image.new()
		if raster.load_webp_from_buffer(bytes)==OK:
			raster.generate_mipmaps(key.ends_with("normal.webp"))
			picture = ImageTexture.create_from_image(raster)
			picture.resource_name = key
			if key.ends_with("/portrait.webp") or key.ends_with("/figure.webp"):
				_remember(images,key,picture,4)
	var listeners: Array = pending[key]
	pending.erase(key)
	for callback: Callable in listeners:
		if callback.is_valid(): callback.call(picture)

static func frames_for(asset: String, callback: Callable) -> void:
	if frame_sets.has(asset):
		if callback.is_valid(): callback.call(frame_sets[asset])
		return
	if frame_waiters.has(asset):
		frame_waiters[asset].append(callback)
		return
	frame_waiters[asset]=[callback]
	var parts := {}
	for part in ["atlas","normal"]:
		image_for(asset,part,func(texture):
			parts[part]=texture
			if parts.size()!=2:return
			var result: SpriteFrames
			if parts.atlas!=null and poses.has(asset):
				result=_frames(asset,parts.atlas,parts.normal)
				_remember(frame_sets,asset,result,6)
			var listeners: Array=frame_waiters[asset]
			frame_waiters.erase(asset)
			for listener: Callable in listeners:
				if listener.is_valid(): listener.call(result)
		)

static func _frames(asset: String, atlas: Texture2D, normal: Texture2D) -> SpriteFrames:
	var bank := SpriteFrames.new()
	bank.remove_animation(&"default")
	bank.set_meta("hero_asset",asset)
	if normal!=null: atlas.set_meta("normal_atlas",normal)
	var timing: Dictionary = performances[asset]
	var columns := int(timing.get("map_columns", 12))
	var side := roundi(atlas.get_width() / float(columns))
	var counts: Array = timing.get("map_frames", [12,12,12,12])
	atlas.set_meta("atlas_grid", Vector2(columns, roundi(atlas.get_height() / float(side))))
	var index := 0
	var row := 0
	for clip: StringName in [&"idle", &"walk", &"walk_side", &"walk_away"]:
		bank.add_animation(clip)
		var seconds := float(timing.idle_seconds if row == 0 else timing.walk_seconds)
		bank.set_animation_speed(clip, int(counts[row]) / maxf(.05, seconds))
		for col in int(counts[row]):
			bank.add_frame(clip, _atlas_frame(atlas, side, columns, index, poses[asset][index]))
			index += 1
		row += 1
	return bank

static func _atlas_frame(atlas: Texture2D, side: int, columns: int, index: int, uv: Array) -> AtlasTexture:
	var frame := AtlasTexture.new()
	frame.atlas = atlas
	frame.region = Rect2(index % columns * side, floori(index / float(columns)) * side, side, side)
	frame.filter_clip = true
	var sole := Vector2(uv[0], uv[1])
	frame.set_meta("sole", sole)
	frame.set_meta("pivot", Vector2(uv[2], uv[3]) if uv.size() >= 4 else sole)
	return frame

static func cast_frames_for(asset: String, ready: Callable) -> void:
	if not casts.has(asset):return
	if gestures.has(asset):
		if ready.is_valid():ready.call(gestures[asset])
		return
	var parts:={}
	for key in ["cast","cast-normal"]:
		image_for(asset,key,func(tex):
			parts[key]=tex
			if parts.size()!=2 or parts.cast==null:return
			if not gestures.has(asset):
				var atlas:Texture2D=parts.cast
				if parts["cast-normal"]!=null:atlas.set_meta("normal_atlas",parts["cast-normal"])
				var frames:=SpriteFrames.new()
				var side:=atlas.get_height()
				var count:=floori(atlas.get_width()/float(side))
				atlas.set_meta("atlas_grid", Vector2(count, 1))
				for i in count:
					frames.add_frame(&"default", _atlas_frame(atlas, side, count, i, casts[asset].soles[i]))
				_remember(gestures,asset,frames,6)
			if ready.is_valid():ready.call(gestures[asset])
		)
