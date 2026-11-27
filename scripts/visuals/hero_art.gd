extends RefCounted
## The browser loads full-body atlases and splashes on demand. Desktop exports
## read the same bytes from res://. Icons and gameplay data are always local.
static var poses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/hero_poses.json"))
static var frame_sets := {}
static var images := {}
static var pending := {}
static var frame_waiters := {}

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
	if OS.has_feature("web"):
		_request.call_deferred(key)
	else:
		var path := "res://champion_art/"+key
		_decode(key, FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray())

static func _request(key: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var job := HTTPRequest.new()
	tree.root.add_child(job)
	job.timeout = 25.
	job.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
		_decode(key,body if result==HTTPRequest.RESULT_SUCCESS and code==200 else PackedByteArray())
		job.queue_free()
	)
	var base: String = JavaScriptBridge.eval("new URL('champion-art/', document.baseURI).href")
	if job.request(base+key) != OK:
		_decode(key,PackedByteArray())
		job.queue_free()

static func _decode(key: String, bytes: PackedByteArray) -> void:
	var picture: Texture2D
	if not bytes.is_empty():
		var raster := Image.new()
		if raster.load_webp_from_buffer(bytes)==OK:
			raster.generate_mipmaps(key.ends_with("/normal.webp"))
			picture = ImageTexture.create_from_image(raster)
			picture.resource_name = key
			_remember(images,key,picture,18)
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
				_remember(frame_sets,asset,result,14)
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
	@warning_ignore("integer_division")
	var side := atlas.get_width()/4
	var row:=0
	for clip: StringName in [&"idle",&"walk",&"walk_side",&"walk_away"]:
		bank.add_animation(clip)
		bank.set_animation_speed(clip,3. if row==0 else 8.)
		for col in 4:
			var frame := AtlasTexture.new()
			frame.atlas=atlas
			frame.region=Rect2(col*side,row*side,side,side)
			frame.filter_clip=true
			var uv: Array=poses[asset][row*4+col]
			frame.set_meta("sole",Vector2(uv[0],uv[1]))
			bank.add_frame(clip,frame)
		row+=1
	return bank
