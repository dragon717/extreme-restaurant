extends "res://scripts/visuals/commercial_street.gd"
const Walk = preload("res://scripts/visuals/walking_route.gd")
const Grid = preload("res://scripts/core/layout.gd")
var inlet
var inlets: Array = []
var longest_approach := 0.
var departure_lane
var site := {}
var solids := {}
var outward := {}
const Plan = preload("res://scripts/visuals/canyon_plan.gd")

func configure(map_dimensions: Vector2i, gate := 12.0) -> void:
	dimensions = map_dimensions
	entrance_y = gate
	bounds = Plan.bounds()
	var lane := Plan.entry_lane(gate)
	var common := lane.slice(0, lane.size() - 2)
	common.append(Vector2(0,gate))
	inlets.clear()
	longest_approach = 0.
	for path: Array in [Plan.GUEST_PATH, Plan.NORTH_ROAD, Plan.stone_road()]:
		var nodes := []
		for point in path: nodes.append(Plan.from_art(point))
		nodes.append_array(common)
		var route := Walk.new(nodes)
		inlets.append(route)
		longest_approach = maxf(longest_approach,route.length)
	inlet = inlets[0]
	outward.clear()
	var exit_nodes := Plan.entry_lane(gate, true)
	exit_nodes.reverse()
	departure_lane = Walk.new(exit_nodes.slice(2))

func rain_paving() -> Array[Rect2]:
	return [Rect2(Plan.from_art(Vector2(432,660)), Vector2(27,14)),Rect2(Plan.from_art(Vector2(1005,373)),Vector2(15,6))]

func use_layout(layout: Dictionary) -> void:
	site=layout
	solids=Grid.solid_cells(layout)

func lane_for(visit: Dictionary) -> int:
	var party := int(visit.get("party_id",0))
	if party == 0: party = int(visit.id)
	if int(visit.get("party_size",1)) == 4: return 1
	return posmod(party, inlets.size())

func approach_seconds(speed: float, lane := -1) -> float:
	var length: float = longest_approach if lane < 0 else inlets[lane].length
	return length / maxf(.2,speed)

func gate_route(progress: float, target: Vector2, lane := 0) -> Vector2:
	if progress >= 1.: return target
	var route = inlets[lane]
	var distance: float = route.length * clampf(progress,0.,1.)
	return route.sample(distance) + (target-Vector2(0,entrance_y)).limit_length(.44)*smoothstep(route.length-1.4,route.length,distance)

func exit_route(progress: float,start: Vector2) -> Vector2:
	if progress<=0.: return start
	# The service clock owns the walking speed and exit lifetime. Queue
	# abandonments cross to the nearest outgoing slab, then head downriver.
	if outward.size() > 96: outward.clear()
	if not outward.has(start):
		var nearest: float = departure_lane.distance_of(start)
		var nodes := [start]
		nodes.append_array(departure_lane.tail(nearest))
		outward[start] = Walk.new(nodes)
	return outward[start].sample(4.5 * clampf(progress, 0, 1))

func from_queue(distance: float,seat: Vector2):
	var nodes: Array=inlet.tail(distance)
	nodes.append_array(Grid.path(site,Vector2(0,entrance_y),seat,solids))
	return Walk.new(nodes)

func threshold_alpha(cell: Vector2) -> float:
	var closest := INF
	for route in inlets: closest = minf(closest,cell.distance_to(route.points[0]))
	return smoothstep(0.,1.6,closest)

func paint_activity(board: Control, origin: Vector2, unit: float, evening: float, flat_scenery := true) -> void:
	if dimensions == Vector2i.ZERO: return
	var view = Rect2(-origin / unit, board.size / unit).grow(2.1)
	if not view.intersects(bounds.grow(1.0)): return
	board.draw_set_transform(origin, 0, Vector2.ONE * unit)
	if flat_scenery: _draw_water(board)
	for index in range(21):
		var point = pedestrian_position(index)
		if bounds.grow(-.35).has_point(point) and view.has_point(point):
			_draw_pedestrian(board, point, index)
	board.draw_set_transform(Vector2.ZERO)
