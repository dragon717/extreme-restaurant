extends SceneTree
const Roster=preload("res://scripts/core/crew_roster.gd")
const Sim=preload("res://scripts/core/simulation.gd")
const Store=preload("res://scripts/core/save_store.gd")
const Art=preload("res://scripts/visuals/hero_art.gd")
var successes:=0
var failures:=0
func check(ok:bool,why:String)->void:
	if ok:successes+=1
	else:
		failures+=1
		push_error(why)
func _initialize():run.call_deferred()
func run():
	var sim=Sim.new()
	var names:={}
	var casts:=0
	for id in Roster.PROFILES:
		var hero:Dictionary=Roster.PROFILES[id]
		if not hero.has("ability"):continue
		names[id]=hero.name
		var asset:String=hero.asset
		var art_ok: bool =Art.poses.has(asset) and Art.poses[asset].size()==48 and Art.performances.has(asset)
		for part in ["atlas","normal","portrait","figure"]:
			art_ok=art_ok and FileAccess.file_exists("res://champion_art/%s/%s.webp"%[asset,part])
		check(art_ok and FileAccess.file_exists("res://champion_art/%s/stage.glb"%asset) and ResourceLoader.exists(hero.badge) and ResourceLoader.exists(hero.portrait_icon),"英雄原画、四向动作与技能图标 "+asset)
		check(not str(hero.reference_skill).is_empty() and not str(hero.short).is_empty() and hero.skill==hero.reference_skill,"官方大招名及岗位功能 "+asset)
		check(hero.has("vfx") and ResourceLoader.exists("res://assets/audio/abilities/%s.wav" % hero.vfx), "大招视觉与对应音色 " + asset)
		if id in ["kilnkeeper","ferrier","ovenhand"]:continue
		sim.phase="DAY"
		sim.tick=20
		sim.crew_lineup=[{"id":id,"role":hero.roles[0]}]
		sim.staff=[{"task":{"kind":"COOK","stage":"ACTION","started_tick":5,"done_tick":50}}]
		sim.active_customers={1:{"id":1,"state":"READY","state_tick":4,"deadline":55},2:{"id":2,"state":"EATING","state_tick":5,"deadline":80}}
		check(sim.cast_ultimate(id) and sim.ultimate_cooldown(id)>0 and not sim.cast_ultimate(id),"当班英雄施放并进入独立冷却 "+asset)
		casts+=1
	check(names.size()==173 and casts==170,"冻结版本完整 173 位 PC 英雄")
	for asset: String in Roster.FAUNA:
		if not asset.ends_with("Drake"):continue
		var meta: Dictionary = Art.performances[asset]
		check(PackedInt32Array(meta.map_frames) == PackedInt32Array([12,72,72,72]) and Art.poses[asset].size()==228 and 72./meta.walk_seconds>=30.,"三个飞行方向独立采样，振翅每秒至少三十帧 "+asset)
	var kitchen := Sim.new()
	kitchen.crew_lineup = [{"id":"ovenhand","role":"chef"}]
	kitchen.start_day()
	var pantheon = kitchen.staff.filter(func(person):return person.crew_id=="ovenhand")[0]
	check(not kitchen.cast_ultimate("ovenhand"), "没有成菜时不消耗大荒星陨")
	var fired := false
	var landed := false
	var returned := false
	for i in 7000:
		kitchen.step()
		if not fired and not pantheon.carry_food.is_empty():
			fired = kitchen.cast_ultimate("ovenhand")
			if fired: check(pantheon.task.kind=="STARFALL" and not kitchen.cast_ultimate("ovenhand"), "潘森携真实菜品起跳，仅结算一次冷却")
		if fired and pantheon.task.get("kind") == "RETURN_TO_POST": landed=true
		if landed and pantheon.pos.is_equal_approx(Vector2(pantheon.home_cell)):
			returned = true
			break
	check(fired and landed and returned and kitchen.invariant_errors().is_empty(), "大荒星陨送餐落地再跑回厨房")
	var profile=Roster.new(true)
	profile.file_path="user://tavern-qa-"+str(Time.get_ticks_usec())+".json"
	check(profile.recruit("pc_locke").is_empty() and "pc_locke" in Store.read_checkpoint(profile.file_path).unlocked,"酒馆招募新英雄并持久化")
	check(profile.choose_skin("ferrier",Roster.PIZZA).is_empty() and Roster.artwork("ferrier")==Roster.PIZZA and Store.read_checkpoint(profile.file_path).skins.ferrier==Roster.PIZZA,"披萨皮肤可选择和保存")
	var hero=preload("res://scripts/visuals/actor_view.gd").new()
	hero.set_visual("ferrier")
	check(hero.sprite.sprite_frames.get_meta("hero_asset","")==Roster.PIZZA and hero.sprite.sprite_frames.get_frame_texture("walk",0).get_width()>=256,"希维尔实际换装，高清步态图集已接入")
	profile.choose_skin("ferrier","Sivir")
	hero.set_visual("ferrier")
	check(hero.sprite.sprite_frames.get_meta("hero_asset","")=="Sivir","同一英雄可换回经典造型")
	hero.free()
	for suffix in ["",".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(profile.file_path+suffix))
	print("CHAMPIONS ",successes," passed / ",failures," failed")
	quit(1 if failures else 0)
