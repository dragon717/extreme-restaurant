@tool
extends EditorPlugin

class ChampionArtExport extends EditorExportPlugin:
	func _get_name() -> String: return "CanyonChampionArt"

	func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		if "web" in features:
			for season in ["spring", "summer", "autumn", "winter"]:
				var bytes := FileAccess.get_file_as_bytes("res://art_source/web_music/%s.mp3" % season)
				add_file("res://assets/music/%s.web-mp3" % season, bytes, false)
			var script_path := "res://scripts/audio/web_audio.js"
			add_file(script_path, FileAccess.get_file_as_bytes(script_path), false)
			return
		# The source folder is deliberately excluded from texture import. These
		# are WebP bytes consumed by Image.load_webp_from_buffer in the game.
		for asset in DirAccess.get_directories_at("res://champion_art"):
			for part in ["atlas.webp","normal.webp","portrait.webp","figure.webp","stage.glb","cast.webp","cast-normal.webp"]:
				var source := "res://champion_art/%s/%s" % [asset,part]
				if FileAccess.file_exists(source): add_file(source,FileAccess.get_file_as_bytes(source),false)

	func _export_file(path: String, _type: String, features: PackedStringArray) -> void:
		if "web" in features and path.begins_with("res://assets/music/") and path.ends_with(".ogg"):
			skip()

var exporter := ChampionArtExport.new()

func _enter_tree() -> void: add_export_plugin(exporter)
func _exit_tree() -> void: remove_export_plugin(exporter)
