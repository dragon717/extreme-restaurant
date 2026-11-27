extends MultiMeshInstance3D
## Static copies of a furnishing in the same room share a mesh and its materials.
## Their gameplay anchors stay independent for dragging and construction.
var anchors: Array[Node3D] = []
var offsets: Array[Transform3D] = []

func _init(source: Mesh) -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = source

func add_fixture(anchor: Node3D, offset: Transform3D) -> void:
	anchors.append(anchor)
	offsets.append(offset)

func refresh() -> void:
	if multimesh.instance_count != anchors.size():
		multimesh.instance_count = anchors.size()
	var visible_count := 0
	for i in anchors.size():
		if anchors[i].visible:
			multimesh.set_instance_transform(visible_count, anchors[i].transform * offsets[i])
			visible_count += 1
	multimesh.visible_instance_count = visible_count
