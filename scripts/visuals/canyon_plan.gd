extends RefCounted
## Fixed-camera projection shared by the imported architectural set, signs, guest paths and camera.
const DEPTH := 1.2018504
static var porch: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/architecture/entrance_walk.json"))
static var valley: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/architecture/valley_walk.json"))
static var paving: Array[PackedVector2Array] = []
const PIXELS := 6.8
const MAP_ORIGIN := Vector2(511,479)
const ART_SIZE := Vector2(1585,992)
const LANDMARKS := {
	"tavern":Vector2(558,582), "freight":Vector2(328,257), "supply":Vector2(1040,377),
	"workshop":Vector2(1264,275), "gallery":Vector2(1400,420), "dock":Vector2(1420,777),
	"heroes":Vector2(310,461), "wood_bridge":Vector2(916,634), "stone_bridge":Vector2(807,183)
}
const GUEST_PATH := [Vector2(1280,580),Vector2(1170,575),Vector2(1132,603),Vector2(1090,651),Vector2(996,629),Vector2(937,628),Vector2(885,634),Vector2(826,649),Vector2(773,674),Vector2(725,694),Vector2(678,716),Vector2(623,679),Vector2(552,658),Vector2(512,646)]
# All three routes end on the same landing under the restaurant. The north
# road follows the painted ridge and stairs, clear of the freight building.
const NORTH_ROAD := [Vector2(343,247),Vector2(266,270),Vector2(197,296),Vector2(151,327),
	Vector2(143,353),Vector2(149,384),Vector2(175,420),Vector2(180,445),Vector2(163,482),
	Vector2(169,518),Vector2(200,553),Vector2(268,589),Vector2(348,612),Vector2(426,636),Vector2(512,646)]
const STONE_APPROACH := [Vector2(1370,291),Vector2(1240,311),Vector2(1181,307),Vector2(1130,279),
	Vector2(1114,245),Vector2(1055,212),Vector2(959,186)]
const LABELS := {"heroes":"英雄酒馆","tavern":"峡谷餐厅","freight":"货运驿站","supply":"采购处","workshop":"装饰工坊","gallery":"奖杯展廊","dock":"下游河埠"}

static func from_art(point: Vector2) -> Vector2:
	return (point - MAP_ORIGIN) / PIXELS - Vector2(.5,.5)

static func landmark(id: String) -> Vector2:
	return from_art(LANDMARKS[id])

static func bounds() -> Rect2:
	return Rect2(-MAP_ORIGIN / PIXELS, ART_SIZE / PIXELS)

static func route(points: Array, progress: float) -> Vector2:
	var length := 0.0
	for i in range(1, points.size()): length += points[i-1].distance_to(points[i])
	var left := clampf(progress,0,1)*length
	for i in range(1, points.size()):
		var distance: float = points[i-1].distance_to(points[i])
		if left <= distance: return points[i-1].move_toward(points[i], left)
		left -= distance
	return points[-1]

static var bridges: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/architecture/bridges.json"))

static func walk_height(cell: Vector2) -> float:
	var art := MAP_ORIGIN + (cell + Vector2(.5,.5)) * PIXELS
	for bridge in bridges.values():
		var p := art - Vector2(bridge.origin[0],bridge.origin[1])
		var rows: Array = bridge.sections
		if p.x < rows[0][0] or p.x > rows[-1][0]: continue
		for i in range(1,rows.size()):
			var b: Array = rows[i]
			if p.x > b[0]: continue
			var a: Array = rows[i-1]
			var t := inverse_lerp(float(a[0]),float(b[0]),p.x)
			if p.y >= lerpf(a[1],b[1],t) and p.y <= lerpf(a[2],b[2],t):
				return lerpf(a[4],b[4],t)
			break
	return 0.

static func from_world(x: float,z: float) -> Vector2:
	return Vector2(x-.5,z/DEPTH-.5)

static func porch_cell(local_x: float,out: float,gate_y := 12.) -> Vector2:
	var offset := Vector2(local_x,out).rotated(-float(porch.yaw))
	return from_world(float(porch.porch_x)+offset.x,(gate_y+float(porch.porch_gate_offset))*DEPTH+offset.y)

static func porch_height(cell: Vector2,gate_y := 12.) -> float:
	var offset := Vector2(cell.x+.5-float(porch.porch_x),(cell.y+.5-gate_y-float(porch.porch_gate_offset))*DEPTH)
	var local := offset.rotated(float(porch.yaw))
	var height := -INF
	for step in porch.treads:
		var nose := float(step[0])
		var half := float(step[1])*.5
		# Account for the clipped outside corners of the actual tread stones.
		var cut := maxf(0.,.23-(nose-local.y))
		if local.y >= float(porch.back)-.02 and local.y <= nose+.025 and absf(local.x) <= half-cut:
			height=maxf(height,float(step[2]))
	return height

static func terrain_height(cell: Vector2) -> float:
	var art := (MAP_ORIGIN + (cell + Vector2(.5,.5))*PIXELS) / ART_SIZE
	var rows: Array = valley.height_mm
	var extent := Vector2i(rows[0].size()-1,rows.size()-1)
	var sample := (art * Vector2(extent)).clamp(Vector2.ZERO, Vector2(extent))
	var tile := Vector2i(sample.floor()).min(extent-Vector2i.ONE)
	var u := sample.x-tile.x
	var v := sample.y-tile.y
	var a := float(rows[tile.y][tile.x])
	var b := float(rows[tile.y][tile.x+1])
	var c := float(rows[tile.y+1][tile.x])
	var d := float(rows[tile.y+1][tile.x+1])
	if valley.diagonal[tile.y][tile.x] == "1":
		return (a + (b-a)*u + (d-b)*v if u >= v else a + (d-c)*u + (c-a)*v) * .001
	return (a+(b-a)*u+(c-a)*v if u+v <= 1. else d+(c-d)*(1.-u)+(b-d)*(1.-v)) * .001

static func stone_road() -> Array:
	var path := STONE_APPROACH.duplicate()
	var deck: Dictionary = bridges.stone_bridge
	for i in range(deck.sections.size()-1,-1,-1):
		var row: Array = deck.sections[i]
		path.append(Vector2(deck.origin[0]+row[0],deck.origin[1]+(row[1]+row[2])*.5))
	path.append_array([Vector2(662,207),Vector2(563,221),Vector2(458,235)])
	return path + NORTH_ROAD

static func foot_point(cell: Vector2,gate_y := 12., indoors := false) -> Vector3:
	var z := (cell.y+.5)*DEPTH
	var stair := porch_height(cell,gate_y) if cell.x>-3.5 and cell.x<2.8 and absf(cell.y-gate_y)<4. else -INF
	if is_finite(stair): return Vector3(cell.x+.5,stair+.008,z)
	if indoors or (cell.x>=.25 and absf(cell.y-gate_y-.5)<.95):
		return Vector3(cell.x+.5,.076,z)
	var bridge := walk_height(cell)
	if bridge>0.: return Vector3(cell.x+.5,bridge+.012,(cell.y+.5+bridge*.5547)*DEPTH)
	var x:=cell.x+.5
	var paving_z := z - (gate_y-12.)*DEPTH
	if x>=-4.5 and x<=2.4 and paving_z>=15. and paving_z<=32.:
		if paving.is_empty():
			for outline in porch.path_stones + porch.exit_stones:
				var polygon:=PackedVector2Array()
				for vertex in outline:polygon.append(Vector2(vertex[0],vertex[1]))
				var support := Geometry2D.offset_polygon(polygon,.035)
				paving.append(support[0] if not support.is_empty() else polygon)
		for polygon in paving:
			if Geometry2D.is_point_in_polygon(Vector2(x,paving_z),polygon):
				return Vector3(x,float(porch.stone_height)+.008,z)
	var elevation := terrain_height(cell)
	return Vector3(x,elevation+.012,z+elevation*.5547*DEPTH)

static func entry_lane(gate_y := 12., exiting := false) -> Array:
	var shift := (gate_y-12.)*DEPTH
	var lane: Array = []
	for stone in (porch.exit_stones if exiting else porch.path_stones):
		var center := Vector2.ZERO
		for corner in stone: center += Vector2(corner[0],corner[1])
		center /= stone.size()
		lane.append(from_world(center.x,center.y+shift))
	var side := .52 if exiting else -.36
	lane.append_array([porch_cell(side,2.70,gate_y),porch_cell(side,1.66,gate_y),porch_cell(side*.7,.58,gate_y),
		from_world(.855,(gate_y+1.)*DEPTH),Vector2(1.,gate_y)])
	return lane

static func bounded_origin(wanted: Vector2, viewport: Vector2, unit: float) -> Vector2:
	var land := bounds()
	var lower := viewport - land.end*unit
	var upper := -land.position*unit
	return wanted.clamp(lower.min(upper),upper.max(lower))
