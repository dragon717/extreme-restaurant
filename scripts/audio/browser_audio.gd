extends RefCounted

static var registered := false

static func channel(kind: String) -> JavaScriptObject:
	if not registered:
		JavaScriptBridge.eval(FileAccess.get_file_as_string("res://scripts/audio/web_audio.js"), true)
		registered = true
	return JavaScriptBridge.create_object(kind)
