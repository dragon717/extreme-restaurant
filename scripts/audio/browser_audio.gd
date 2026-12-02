extends RefCounted

static var registered := false

static func channel(kind: String) -> JavaScriptObject:
	if not registered:
		# Direct editor and single-file exports may register the audio classes from their pack.
		if JavaScriptBridge.get_interface(kind) == null:
			JavaScriptBridge.eval(FileAccess.get_file_as_string("res://scripts/audio/web_audio.js"), true)
		registered = true
	return JavaScriptBridge.create_object(kind)
