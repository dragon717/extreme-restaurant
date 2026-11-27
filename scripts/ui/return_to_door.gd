extends Button

func _ready() -> void:
	# Packed scene instances can lose the root Control's anchors on Web export.
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -174
	offset_right = -20
	offset_top = 70
	offset_bottom = 126
