@tool
extends EditorPlugin

class ChampionArtExport extends EditorExportPlugin:
	func _get_name() -> String: return "CanyonChampionArt"

	func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		if "web" in features: return
		# The source folder is deliberately excluded from texture import. These
		# are WebP bytes consumed by Image.load_webp_from_buffer in the game.
		for asset in DirAccess.get_directories_at("res://champion_art"):
			for part in ["atlas", "normal", "portrait"]:
				var source := "res://champion_art/%s/%s.webp" % [asset,part]
				add_file(source,FileAccess.get_file_as_bytes(source),false)

var exporter := ChampionArtExport.new()

func _enter_tree() -> void: add_export_plugin(exporter)
func _exit_tree() -> void: remove_export_plugin(exporter)
