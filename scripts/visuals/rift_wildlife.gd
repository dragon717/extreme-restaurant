extends RefCounted
const Plan=preload("res://scripts/visuals/canyon_plan.gd")
const Actor=preload("res://scripts/visuals/actor_view.gd")
const DRAGONS=["CloudDrake","MountainDrake","InfernalDrake","OceanDrake","HextechDrake","ChemtechDrake"]
# Authored clearings and water habitats in the same painted map coordinates
# as the bridges. A dragon visits the terrace across the water from the door.
const CAMPS={
	"BlueSentinel":[Vector2(446,417),Vector2(467,422)],
	"RedBrambleback":[Vector2(1302,410),Vector2(1323,397)],
	"RiftHerald":[Vector2(1036,480),Vector2(1008,512)],
	"BaronNashor":[Vector2(791,304),Vector2(793,307)],
	"Gromp":[Vector2(545,359),Vector2(531,371)],
	"Scuttler":[Vector2(782,569),Vector2(842,536)]
}
var actors:={}
var clock:=0.
var seen_day:=-1
var locations:={}
func update(stage,day: int,delta: float,frozen: bool) -> void:
	if not frozen:clock+=delta
	if seen_day!=day:
		seen_day=day
		locations=CAMPS.duplicate()
		var drake:String="ElderDrake" if day%7==0 else DRAGONS[posmod(day-1,DRAGONS.size())]
		locations[drake]=[Vector2(944,777),Vector2(480,581)]
		for key in actors.keys():
			if not locations.has(key):
				stage.remove_actor("wild_"+key)
				actors[key].queue_free()
				actors.erase(key)
	for key in locations:
		var route:Array=locations[key]
		var flight:bool=key.ends_with("Drake")
		var phase:=.5-.5*cos(clock*(.075 if flight else .17)+float(str(key).hash()%12))
		var at:=Plan.from_art(Vector2(route[0]).lerp(route[1],phase))
		var visible_now:bool=stage.door_camera<.03 and stage.ground_view.grow(9.).has_point(at)
		var id:String="wild_"+key
		if not visible_now:
			if stage.actor_planes.has(id):stage.actor_planes[id].hide()
			stage.crew_shadows.remove_actor(id)
			continue
		if not actors.has(key):
			var actor:=Actor.new()
			stage.view.add_child(actor)
			actor.hide()
			actor.set_visual(id)
			actors[key]=actor
		var body=actors[key]
		body.flight_height=1. + .24 * float(Actor.Roster.FAUNA[key].scale) + sin(clock*.9)*.22 if flight else 0.
		if flight:
			var seconds: float = Actor.HeroArt.performances[key].walk_seconds
			body.wing_phase = fposmod(clock / seconds + float(str(key).hash() % 17) / 17., 1.)
		body.present("idle" if key=="BaronNashor" else "walk")
		stage.sync_actor(id,body,at,false)
