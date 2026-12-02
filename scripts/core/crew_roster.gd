extends RefCounted

const Store = preload("res://scripts/core/save_store.gd")
const LIMIT := 5
const STARTERS := ["kilnkeeper", "ovenhand", "ferrier", "riverclaw", "mosskeeper"]
const TEN_HERO_STARTERS := ["kilnkeeper", "ovenhand", "ferrier", "pc_ahri", "pc_ashe"]
const ORIGINAL := {
	"kilnkeeper": {"name":"布兰德", "title":"复仇焰魂", "reference_skill":"烈焰风暴", "badge":"res://assets/crew/Brand-R.png", "roles":["chef"], "skill":"烈焰风暴", "copy":"手动点燃附近已经备锅的灶。", "icon":"stove"},
	"ovenhand": {"name":"潘森", "title":"不屈之枪", "reference_skill":"大荒星陨", "badge":"res://assets/crew/Pantheon-R.png", "roles":["chef","waiter"], "skill":"熟锅", "copy":"在后厨加快家常饭的烹饪。", "icon":"recipe"},
	"ferrier": {"name":"希维尔", "title":"战争女神", "reference_skill":"狩猎", "badge":"res://assets/crew/Sivir-R.png", "roles":["waiter"], "skill":"狩猎", "copy":"手动开启出餐口旁的短时配送加速。", "icon":"move"},
	"riverclaw": {"name":"峡谷迅捷蟹", "title":"", "reference_skill":"", "badge":"res://assets/crew/Scuttler-icon.png", "roles":["waiter"], "skill":"顺水", "copy":"受狩猎影响时多维持片刻。", "icon":"district"},
	"mosskeeper": {"name":"魔沼蛙", "title":"", "reference_skill":"", "badge":"res://assets/crew/Gromp-icon.png", "roles":["waiter"], "skill":"熟客一眼", "copy":"为已选好菜的客人更快点单。", "icon":"crowd"},
	"hearthling": {"name":"安妮", "title":"黑暗之女", "reference_skill":"提伯斯之怒", "badge":"res://assets/crew/Annie-R.png", "roles":["chef"], "skill":"隔灶助火", "copy":"和布兰德相邻备锅时，更早准备好烈焰风暴。", "icon":"stove"},
}

# Both ten-hero editions share one catalog. The full-size edition keeps tavern recruitment.
static var edition_ids: Array = _edition_ids()
static var PROFILES: Dictionary = _profiles()

static func _edition_ids() -> Array:
	if OS.get_cmdline_user_args().has("--ten-heroes") or (OS.has_feature("web") and JavaScriptBridge.get_interface("window").CANYON_TEN == true):
		return JSON.parse_string(FileAccess.get_file_as_string("res://data/ten_heroes.json"))
	return []
static var cosmetic_choices := {}
const PIZZA := "SivirPizza"

static func _profiles() -> Dictionary:
	var result: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/pc_heroes.json"))
	for id in ORIGINAL:
		if result.has(id):
			result[id].passive = ORIGINAL[id].get("copy","") if id in ["ovenhand","hearthling"] else ""
		else:
			result[id] = ORIGINAL[id].duplicate(true)
			result[id].passive = ORIGINAL[id].copy
	if not edition_ids.is_empty():
		for id in result.keys():
			if id not in edition_ids: result.erase(id)
	return result

static var FAUNA: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/rift_fauna.json"))
const MAP_UNITS={"riverclaw":"Scuttler","mosskeeper":"Gromp","minion_melee":"MeleeMinion","minion_caster":"CasterMinion","minion_siege":"SiegeMinion","waiter":"MeleeMinion","chef":"MeleeMinion","normal":"MeleeMinion"}
static func artwork(id: String) -> String:
	if id.begins_with("wild_") and FAUNA.has(id.trim_prefix("wild_")):return id.trim_prefix("wild_")
	if MAP_UNITS.has(id):return MAP_UNITS[id]
	return PIZZA if id == "ferrier" and cosmetic_choices.get(id) == PIZZA else str(PROFILES.get(id,{}).get("asset",""))

var unlocked: Array = []
var groups: Array = []
var file_path := ""

func _init(testing := false) -> void:
	file_path = Store.default_path("crew_profile", testing)
	var profile := Store.read_checkpoint(file_path)
	cosmetic_choices = profile.get("skins",{}).duplicate() if profile.get("skins",{}) is Dictionary else {}
	var starters := edition_ids if not edition_ids.is_empty() else STARTERS
	if OS.get_cmdline_user_args().has("--ten-heroes"):
		starters = TEN_HERO_STARTERS
	var pool = profile.get("unlocked", starters)
	if pool is Array:
		for id in pool:
			if id is String and PROFILES.has(id) and id not in unlocked: unlocked.append(id)
	for id in starters:
		if id not in unlocked: unlocked.append(id)
	var saved_groups = profile.get("groups", [])
	if saved_groups is Array:
		for group in saved_groups:
			if group is Dictionary and group.get("name") is String and valid(group.get("crew"), unlocked):
				groups.append({"name": str(group.name), "crew": group.crew.duplicate(true)})

static func valid(lineup: Variant, pool: Array = []) -> bool:
	if not lineup is Array or lineup.size() != LIMIT: return false
	var used := {}
	var chefs := 0
	for entry in lineup:
		if not entry is Dictionary or not entry.get("id") is String or not entry.get("role") is String:
			return false
		var id: String = entry.id
		if used.has(id) or not PROFILES.has(id) or (not pool.is_empty() and id not in pool):
			return false
		if entry.role not in PROFILES[id].roles: return false
		used[id] = true
		if entry.role == "chef": chefs += 1
	return chefs in [1, 2]

static func by_role(lineup: Array, role: String) -> Array:
	return lineup.filter(func(entry): return entry.role == role).map(func(entry): return entry.id)

func save_group(index: int, label: String, lineup: Array) -> String:
	var clean := label.strip_edges()
	if clean.is_empty() or clean.length() > 36: return tr("组名需要 1 至 36 个字符。")
	if not valid(lineup, unlocked): return tr("先选好五位并分配岗位。")
	for i in range(groups.size()):
		if i != index and groups[i].name == clean: return tr("这个组名已被使用。")
	var next := groups.duplicate(true)
	var group := {"name": clean, "crew": lineup.duplicate(true)}
	if index >= 0 and index < next.size():
		next[index] = group
	else:
		next.append(group)
	var error := Store.write_checkpoint({"unlocked": unlocked, "groups": next, "skins":cosmetic_choices}, file_path)
	if error.is_empty(): groups = next
	return error

func recruit(id: String) -> String:
	if not PROFILES.has(id): return tr("英雄不存在")
	var next := unlocked.duplicate()
	if id not in next: next.append(id)
	var error := Store.write_checkpoint({"unlocked":next,"groups":groups,"skins":cosmetic_choices},file_path)
	if error.is_empty(): unlocked = next
	return error

func choose_skin(id: String, appearance: String) -> String:
	if id != "ferrier" or appearance not in ["Sivir", PIZZA]: return tr("皮肤不可用")
	var next := cosmetic_choices.duplicate()
	next[id] = appearance
	var error := Store.write_checkpoint({"unlocked":unlocked,"groups":groups,"skins":next},file_path)
	if error.is_empty(): cosmetic_choices = next
	return error
