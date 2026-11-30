extends RefCounted
## Derived entirely from the calendar and settlement report; no save migration.
const ART := "res://assets/story_covers/"
const RENT := [
	["第一盏灯", "房东收好租金，柜台上留下一张还带着墨香的收据。今夜，门廊的灯可以亮得晚一点。"],
	["熟客有座", "第二张收据夹进营业簿。隔壁摊主来添茶，熟客已经知道该坐哪一桌。"],
	["雨后不打烊", "第三笔房租结清了。檐下的人捧着热茶，一起看石阶上的水光。"],
	["河港天亮了", "最后一笔房租结清，大家在天亮前站到门口。河面上的灯一盏盏熄去，厨房却先亮了起来。"],
]
const EVENT := {
	"food_festival": ["长桌的最后一席", "最后一碗菜上桌了。街坊慢慢散去，长桌边还留着一点笑声。"],
	"thug_visit": ["檐下的热汤", "那几天过去了。店里把门又推开一扇，给还在屋檐下等雨停的人留了热汤。"],
	"food_inspection": ["合上的检查簿", "安全员合上检查簿离开。伙计擦了一遍出餐台，把下一餐的碗重新排好。"],
	"group_booking": ["散席以后", "长桌终于空下来。临走的街坊朝门里摆摆手，下次聚餐还想坐原来的位置。"],
	"bad_weather": ["最后一场雷雨", "雨声渐远。伙计拎起滴水的伞，把门廊的灯重新挂回檐下。"],
	"river_lantern_run": ["河灯远去", "最后一簇灯灵绕过桥洞。访客们放低了声音，谁也没急着先离开。"],
	"food_review": ["留在舌尖的味道", "评审收起本子，沿河走远了。主厨把最后那碟菜留在手边，想了想下一次该怎么做。"],
}

static func keys_for_day(chapter: Dictionary, date: int, events: Array) -> Array[String]:
	var keys: Array[String] = []
	for index in mini(chapter.rent_schedule.size(), RENT.size()):
		if int(chapter.rent_schedule[index].day) == date:
			keys.append("rent_%d" % (index + 1))
			break
	for event in events:
		var id := str(event.get("id", ""))
		if int(event.get("to_day", -1)) == date and EVENT.has(id) and id not in keys:
			keys.append(id)
	return keys

static func keys_for_report(chapter: Dictionary, report: Dictionary) -> Array[String]:
	var keys := keys_for_day(chapter, int(report.get("day", 0)), report.get("events", []))
	if not report.get("rent_ok", false) or int(report.get("rent_amount", 0)) <= 0:
		if not keys.is_empty() and keys[0].begins_with("rent_"): keys.pop_front()
	return keys

static func copy_for(key: String) -> Array:
	if key.begins_with("rent_"): return RENT[int(key.trim_prefix("rent_")) - 1]
	return EVENT[key]

static func asset_path(key: String) -> String:
	return ART + key + ".webp"

# Decode against a short whitelist while playing, and do not wait on the main
# thread at settlement. At most the current day's plates stay resident.
class ArtCache extends RefCounted:
	var pending := {}
	var ready := {}
	var wanted: Array[String] = []

	func request(key: String) -> void:
		if key not in wanted: wanted.append(key)
		if pending.has(key) or ready.has(key): return
		var path := "res://assets/story_covers/" + key + ".webp"
		var error := ResourceLoader.load_threaded_request(path, "Texture2D")
		if error == OK:
			pending[key] = path
		else:
			ready[key] = null

	func poll() -> void:
		if pending.is_empty(): return
		for key in pending.keys():
			var path: String = pending[key]
			match ResourceLoader.load_threaded_get_status(path):
				ResourceLoader.THREAD_LOAD_LOADED:
					var texture := ResourceLoader.load_threaded_get(path) as Texture2D
					if key in wanted: ready[key] = texture
				ResourceLoader.THREAD_LOAD_FAILED:
					ResourceLoader.load_threaded_get(path)
					if key in wanted: ready[key] = null
				ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
					if key in wanted: ready[key] = null
				_:
					continue
			pending.erase(key)

	func retain(keys: Array[String]) -> void:
		wanted.assign(keys)
		for key in ready.keys():
			if key not in keys: ready.erase(key)
		for key in keys: request(key)
