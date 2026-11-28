extends SceneTree
const Stage=preload("res://scripts/visuals/district_3d.gd")
const Sim=preload("res://scripts/core/simulation.gd")
const Catalog=preload("res://scripts/core/catalog.gd")
func _initialize():run.call_deferred()
func run():
	var saved:={}
	for chapter in ["street_corner","market_lane"]:
		var stage:=Stage.new()
		stage.bake_shells=true
		root.add_child(stage)
		var sim:=Sim.new(Catalog.load_all(chapter))
		sim.day=28
		sim.stars=1000
		for i in sim.chapter.land_plots.size()+1:
			stage.sync_layout(sim.layout,null,"")
			var path:=stage.shell_path(sim.layout)
			if not saved.has(path):
				var room:=stage.rooms
				room.set_meta("outline",stage.canopy.runs.values())
				for id in stage.wings:
					var node:=room.get_node(str(id))
					node.set_meta("joint",stage.wings[id].anchor)
					node.set_meta("across",stage.wings[id].across)
					for part in node.get_node("roof").get_children():
						if not part is MeshInstance3D:continue
						for key in ["coverage","rim_paint","window_material","gable_material","ridge_material"]:
							if part.material_override==stage.canopy.get(key):part.set_meta("canopy_paint",key)
						for key in stage.canopy.rear_materials:
							if part.material_override==stage.canopy.rear_materials[key]:part.set_meta("canopy_paint",key)
				for node in room.find_children("*","",true,false):node.owner=room
				var scene:=PackedScene.new()
				if scene.pack(room)!=OK or ResourceSaver.save(scene,path,ResourceSaver.FLAG_COMPRESS)!=OK:quit(1);return
				saved[path]=true
			var next:=sim.next_land_plot()
			if next.is_empty():break
			if not sim.unlock_land_plot(next.id).ok:quit(1);return
		stage.queue_free();await process_frame
	print("Saved ",saved.size()," room shells")
	quit()
