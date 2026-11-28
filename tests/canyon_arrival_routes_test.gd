extends SceneTree

const Paths = preload("res://scripts/visuals/canyon_paths.gd")
const Plan = preload("res://scripts/visuals/canyon_plan.gd")
const Sim = preload("res://scripts/core/simulation.gd")

func _initialize() -> void:
	var street := Paths.new()
	street.configure(Vector2i(32,22),12.)
	var starts := []
	for i in street.inlets.size():
		starts.append(street.gate_route(0.,Vector2(0,12),i))
		if not street.gate_route(1.,Vector2(0,12),i).is_equal_approx(Vector2(0,12)):
			push_error("客人来路没有接上经营入口")
			quit(1)
			return
	var distinct: bool = starts[0].distance_to(starts[1]) > 10. and starts[1].distance_to(starts[2]) > 10.
	var party_lane := street.lane_for({"id":4,"party_id":4,"party_size":4})
	var same_lane := true
	for member in range(4,8):
		same_lane = same_lane and street.lane_for({"id":member,"party_id":4,"party_size":4}) == party_lane
	var sim := Sim.new()
	var cannon := sim.guest_skin("normal",4,{"party_id":4,"party_size":4}) == "minion_siege"
	var outgoing := Plan.entry_lane(12., true)
	var incoming := Plan.entry_lane(12.)
	var separated := true
	for i in range(incoming.size()-6): separated = separated and incoming[i].distance_to(outgoing[i]) > .75
	var bridges := [false,false]
	for i in 501:
		var progress := i / 500.
		if Plan.walk_height(street.gate_route(progress,Vector2(0,12),0)) > .05: bridges[0] = true
		if Plan.walk_height(street.gate_route(progress,Vector2(0,12),2)) > .05: bridges[1] = true
	var ok: bool = distinct and same_lane and cannon and separated and bridges.all(func(x):return x)
	print("峡谷来路 ", starts.size(), "，两桥 ", bridges, "，四人组领队炮车 ", cannon, "，出入分道 ", separated)
	if not ok: push_error("峡谷来路或兵线回归")
	quit(0 if ok else 1)
