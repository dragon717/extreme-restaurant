extends SceneTree
const Sim=preload("res://scripts/core/simulation.gd")
const Catalog=preload("res://scripts/core/catalog.gd")
const Crew=preload("res://scripts/core/crew_roster.gd")
func _initialize():run.call_deferred()
func run():
	var file:=FileAccess.open("res://.local/英雄技能同种子对照.csv",FileAccess.WRITE)
	file.store_csv_line(PackedStringArray(["英雄","大招","岗位","种子","施放次数","关闭营收","开启营收","关闭完餐","开启完餐","关闭拒客","开启拒客","地址与规则检查"]))
	var cfg:=Catalog.load_all("street_corner")
	var failed:=0
	var count:=0
	for id in Crew.PROFILES:
		var h:Dictionary=Crew.PROFILES[id]
		if not h.has("ability"):continue
		var cast:=[0]
		var valid:=[true]
		var a:=Sim.new(cfg)
		var b:=Sim.new(cfg)
		for sim in [a,b]:
			sim.new_run(781)
			sim.crew_lineup=[{"id":id,"role":h.roles[0]}]
			sim.start_day()
		b.ultimate_cast.connect(func(key,point,cells):
			cast[0]+=1
			valid[0]=valid[0] and key==id and point.is_finite() and not cells.is_empty()
			for cell in cells:valid[0]=valid[0] and Vector2(cell).is_finite()
		)
		while a.phase=="DAY":a.step()
		while b.phase=="DAY":
			b.step()
			b.try_auto_ultimates(id)
		var ok:bool=valid[0] and cast[0]>0 and b.invariant_errors().is_empty()
		if not ok:failed+=1
		file.store_csv_line(PackedStringArray([h.name,h.skill,h.roles[0],"781",str(cast[0]),str(a.last_report.income),str(b.last_report.income),str(a.last_report.completed),str(b.last_report.completed),str(a.last_report.refused),str(b.last_report.refused),"通过" if ok else "复核"]))
		count+=1
		if count%15==0:file.flush();print("GM audit ",count)
	file.close()
	print("GM full roster ",count," tested, ",failed," failed")
	quit(0 if failed==0 else 1)
