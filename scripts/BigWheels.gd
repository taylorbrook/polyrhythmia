extends Node3D

var wheel_sets = []
var spoke_step = 0.0
@onready var song_player:AnimationPlayer = get_tree().current_scene.get_node("SongPlayer")

# How early (song seconds) the next wheel swings in before its first note.
# Matches the original behaviour at the default tempo.
const SWITCH_LEAD := 0.125

var rcount = 0
var is_onewheel=false
func _process(_delta):
	if !song_player.is_playing():
		return
	var time_gap = 10.0
	if wheel_sets.size() > 0:
		time_gap = abs(Conductor.time() - wheel_sets.front().time)
	if time_gap <= 5.0 and !wheel_sets.front().node.tracking:
		wheel_sets.front().node.tracking=true
	if wheel_sets.size() > 0 and time_gap <= SWITCH_LEAD and wheel_sets.front().node.beat >= 0:
		var current_wheel = wheel_sets.pop_front()
		var small_wheel = current_wheel.node
		rcount+=1
		if (!is_onewheel and rcount > 2) or (is_onewheel and rcount>1):
			small_wheel.is_front=true
			small_wheel.get_parent().get_parent().get_child(0).queue_free()
			var stepper = spoke_step
			if small_wheel.direction == small_wheel.directions.CounterClockwise:
				stepper= -spoke_step
			var tween = get_tree().create_tween()
			var big_wheel = small_wheel.get_parent().get_parent()
			tween.tween_property(big_wheel,"rotation_degrees:z",big_wheel.rotation_degrees.z-stepper,0.15)

## Judge a button press at song time t against the active wheel(s) on that side.
func handle_press(right: bool, t: float):
	var side = $Right if right else $Left
	var best_wheel = null
	var best_idx = -1
	var best_gap = INF
	var any_front = false
	for pivot in side.get_children():
		if pivot.is_queued_for_deletion() or pivot.get_child_count() == 0:
			continue
		var w = pivot.get_child(0)
		if !w.is_front:
			continue
		any_front = true
		var res = w.nearest_open_note(t)
		if res[0] >= 0 and res[1] < best_gap:
			best_wheel = w
			best_idx = res[0]
			best_gap = res[1]
	if !any_front:
		return # nothing to play on this side (e.g. one-wheel levels)
	if best_wheel != null and best_gap <= Conductor.to_song(Globals.GOOD_WINDOW):
		best_wheel.consume_note(best_idx, best_gap, right)
	else:
		get_tree().current_scene._miss(right)

func _ready():
	read_animation(song_player.get_animation(get_tree().current_scene.SongName))
	var wheels = [$Left,$Right]
	var side = false
	spoke_step = clamp(360.0/wheel_sets.size(),10.0,20.0)
	var on_rot_l = 0.0
	var on_rot_r= 0.0
	var wi = 0
	for d in wheel_sets:
		var tnode = get_tree().current_scene.get_node(d.path)
		var beats = int(tnode.name.split("NotePlayer")[1].split("_")[0])
		if tnode.name.split("_")[1] == "R":
			side=true
		else:
			side=false
		var new_wheel = load("res://scenes/3d_wheel.tscn").instantiate()
		new_wheel.beats=beats
		new_wheel.bpm=Globals.bpm
		new_wheel.track=d.track
		var new_pivot = Node3D.new()
		if side:
			new_wheel.direction = new_wheel.directions.CounterClockwise
		new_pivot.add_child(new_wheel)
		wheels[int(side)].add_child(new_pivot)
		if side:
			new_wheel.direction = new_wheel.directions.CounterClockwise
			new_wheel.position=Vector3(-4.0,0.0,0.0)
			new_pivot.rotation_degrees = Vector3(0.0,0.0,-on_rot_r)
			on_rot_r+=spoke_step
		else:
			new_wheel.position=Vector3(4.0,0.0,0.0)
			new_pivot.rotation_degrees = Vector3(0.0,0.0,on_rot_l)
			on_rot_l+=spoke_step
		new_wheel.rotation_degrees = Vector3.ZERO
		new_wheel.show()
		new_wheel.spinning=true
		wheel_sets[wi].node=new_wheel
		wheel_sets[wi].beats=beats
		if wi < 2:
			new_wheel.is_front=true
		wi+=1
	is_onewheel = $Right.get_child_count() == 0

func read_animation(anim:Animation):
	var track_count = anim.get_track_count()
	var t = 0
	var cleft=null
	var cright=null
	for y in range(0,anim.length / 0.01):
		for x in range(0,track_count):
			var tpath:String = anim.track_get_path(x)
			if tpath.find("NotePlayer") == -1:
				t+=1
				continue
			t+=1
			var key = anim.track_find_key(x,y,Animation.FIND_MODE_APPROX)
			var side = false
			if key > -1:
				if tpath.split("_")[1] == "R":
					side=true
				if (side and cright != tpath) or (!side and cleft != tpath):
					wheel_sets.append({time=anim.track_get_key_time(x,key),track=x,path=tpath,node=null,beats=0})
					if side:
						cright=tpath
					else:
						cleft=tpath
	print("checked "+str(t))
