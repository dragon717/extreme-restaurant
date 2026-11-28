extends SceneTree
const Game = preload("res://scenes/main.tscn")
const Sim = preload("res://scripts/core/simulation.gd")
const Store = preload("res://scripts/core/save_store.gd")
const Grid = preload("res://scripts/core/layout.gd")
var errors := 0
func check(ok: bool,note: String) -> void:
	if not ok:
		errors += 1
		push_error(note)
func _initialize():run.call_deferred()
func capture() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
func run():
	if not "--ui-test" in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":
		quit(1)
		return
	root.size = Vector2i(1440,900)
	var game=Game.instantiate()
	game.save_path=Store.default_path("roof_drag_check",true)
	var sim=Sim.new()
	Store.write_checkpoint(sim.export_state(),game.save_path)
	root.add_child(game)
	await process_frame
	game.guide.skip()
	game.set_process(false)
	var board=game.world
	board.set_process(false)
	var stage=board.district_3d
	var chosen=Grid.find(game.sim.layout,"table_1")
	check(game.sim.move_facility(chosen.id,Vector2i(1,12)).ok,"门廊下是可合法摆放的桌位")
	chosen = Grid.find(game.sim.layout,chosen.id)
	board._process(.1)
	for i in 4: await process_frame
	stage.set_table_reveal(false)
	var before=await capture()
	stage.set_table_reveal(true)
	var after=await capture()
	var loc: Vector2=root.get_final_transform()*board.screen_point(Vector2(1,12))
	var area:=Rect2i(Vector2i(loc)-Vector2i(75,90),Vector2i(150,165)).intersection(Rect2i(Vector2i.ZERO,before.get_size()))
	var changed:=0
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var a:Color=after.get_pixel(x,y)
			var b:Color=before.get_pixel(x,y)
			if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>.12: changed+=1
	print("Roof difference pixels ",changed," area ",area)
	check(stage.canopy.front_pieces.all(func(piece):return not piece.visible) and (stage.porch_canopy==null or not stage.porch_canopy.visible),"营业近景的前檐和门廊顶让出餐桌视线")
	board.hovered=Vector2i(5,9)
	board.selected_id=chosen.id
	board.pressed_entity=chosen.id
	board.drag_active=true
	board._process(.02)
	check(stage.table_preview.visible and stage.table_preview.get_child_count()>=2 and not stage.fixture_models[chosen.id].visible,"拖动实际桌椅，原位置腾空")
	check(stage.table_preview.position.distance_to(Vector3(5.5,.13,9.5*stage.DEPTH))<.02,"随落点平移并提起")
	board.cancel_drag()
	board._process(.02)
	check(not stage.table_preview.visible and stage.fixture_models[chosen.id].visible and chosen.pos==[1,12],"取消恢复原位")
	var rotated=chosen.duplicate()
	rotated.capacity=4
	rotated.rotation=1
	stage.move_fixture_preview(rotated,Vector2i(4,9))
	check(stage.table_preview.get_child_count()>=5,"四人桌旋转后连同全部座椅预览")
	var stove: Dictionary = Grid.facilities(game.sim.layout, "stove")[0]
	stage.move_fixture_preview(stove, Vector2i(3, 3))
	check(not stage.table_preview.find_children("*", "MeshInstance3D", true, false).is_empty(), "移动灶台使用立体炉体")
	check(stage.stove_embers.has(stove.id), "炉火挂在每口实际灶台的余烬材质上")
	var decor := {"id":"decor_preview", "type":"decoration", "decoration_id":"breeze_fan", "pos":[3,9], "size":[1,1]}
	stage.move_fixture_preview(decor, Vector2i(4, 9), 1)
	check(not stage.table_preview.find_children("*", "MeshInstance3D", true, false).is_empty(), "移动装饰使用立体模型")
	stage.move_fixture_preview({},Vector2i.ZERO)
	stage.set_table_reveal(false)
	check(stage.table_finishes.values().all(func(finish):return finish.surface.next_pass==null),"完整屋顶关闭穿透效果")
	print("Table drag and cutaway failures: ",errors)
	game.queue_free()
	await create_timer(.65).timeout
	quit(1 if errors else 0)
