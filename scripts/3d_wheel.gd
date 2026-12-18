extends Node3D
enum directions {Clockwise,CounterClockwise}
@export var beats = 4
@export var bpm = Globals.bpm : set = _bpm_setter
@export var spinning = false
@export var direction:directions = directions.Clockwise
@export var track = 0
@export var tracking = false
@onready var time = 0.0
@onready var bps = (bpm/60.0)*beats
@onready var beat_length = ((bpm/60.0)/beats)*bps
@onready var beat_steps = (360.0/beats * bps)
@onready var song_player:AnimationPlayer = get_tree().current_scene.get_node("SongPlayer")
@onready var animation:Animation

# One wheel revolution = one measure = 2 song seconds (chart authored at 30 BPM).
const MEASURE := 2.0
# Markers appear this many song seconds before their note reaches the trigger.
const LOOKAHEAD := 1.5

# Chart notes for this wheel (song seconds), read from the SongPlayer track.
var note_times := PackedFloat64Array()
var _note_done := []        # hit or missed
var _next_show := 0         # next note whose marker is not shown yet
var _next_open := 0         # earliest note not yet resolved
var _base_rot_x := 0.0
var is_front = false
var last_played_degrees = 0  # variable to keep track of the last played beat
var beat = 0
var ready_notes = []
var ready_color = Color(0.169, 0.388, 0.314)
#@onready var audio_streams = $samples.get_children()  # Array containing all AudioStreamPlayer nodes
@onready var tlabel = find_child("Label3D")
@onready var wheel = $Wheel


func _ready():
	var nbeats = 1
	#var mat:StandardMaterial3D = $Wheel/Polymark0/MeshInstance3D.get_surface_override_material(0)
	#mat.albedo_color= Color(randf_range(0.3,0.8),randf_range(0.3,0.8),randf_range(0.3,0.8),1.0)
	#var nc = mat.albedo_color
	#nc.a=0.5
	wheel.get_surface_override_material(0).albedo_color=Color(randf_range(0.3,0.8),randf_range(0.3,0.8),randf_range(0.3,0.8),1.0)
	if FileAccess.file_exists("res://mesh/"+str(beats)+"beats.tres"):
		$Wheel/Polymark0/MeshInstance3D.mesh=load("res://mesh/"+str(beats)+"beats.tres")
	#$Wheel/Polymark0/MeshInstance3D.hide()
	#add beats to the wheel
	while nbeats < beats:
		var new_mark = $Wheel/Polymark0.duplicate()
		new_mark.name="Polymark"+str(nbeats)
		#nmesh.set_surface_override_material(0,nmesh.get_surface_override_material(0).duplicate())
		wheel.add_child(new_mark)
		#change the direction depending on which way this wheel spins
		if direction == directions.CounterClockwise:
			new_mark.rotation_degrees.y -= (360.0/beats) * nbeats
		else:
			new_mark.rotation_degrees.y += (360.0/beats) * nbeats
		#Debug markers show the beat numbers on them .. hidden by default in the wheel scene.
		new_mark.get_node("MeshInstance3D/DebugMarker").text=str(nbeats+1)
		nbeats+=1
	tlabel.text=str(beats)
	if direction == directions.CounterClockwise:
		$TriggerArea.position.x=-0.4
		wheel.rotation_degrees = Vector3(90.0,-90.0,-90.0)
	else:
		$TriggerArea.position.x=0.4
		wheel.rotation_degrees = Vector3(-90.0,-90.0,-90.0)
	_base_rot_x = wheel.rotation_degrees.x

var last_beat=-1
var measure = 0
func _process(_delta):
	if is_instance_valid(song_player) and animation == null:
		if !song_player.is_playing():
			return
		animation = song_player.get_animation(get_tree().current_scene.SongName)
		if track > animation.get_track_count()-1:
			spinning=false
			return
		_load_notes()
	if !spinning or !Conductor.has_started():
		return
	var t := Conductor.time()
	# Angle comes straight from song time, so it can never drift from the music.
	var angle := 360.0 * t / MEASURE
	if direction==directions.Clockwise:
		wheel.rotation_degrees.x = _base_rot_x - angle
	else:
		wheel.rotation_degrees.x = _base_rot_x + angle
	beat = posmod(int(floor(t * beats / MEASURE)), beats)
	if last_beat!=beat:
		if beat == 0:
			measure+=1
		last_beat=beat
	# Show markers for notes coming up within LOOKAHEAD.
	if tracking:
		while _next_show < note_times.size() and note_times[_next_show] <= t + LOOKAHEAD:
			# Notes already passed before this wheel started tracking stay hidden.
			if _next_show < _next_open or _note_done[_next_show]:
				_next_show += 1
				continue
			var marker = wheel.get_node("Polymark"+str(_marker_index(note_times[_next_show]))+"/MeshInstance3D")
			if !marker.visible:
				marker.show()
			_next_show += 1
	# Notes that slipped past the good window are misses (only on the active wheel).
	var late := t - Conductor.to_song(Globals.GOOD_WINDOW)
	while _next_open < note_times.size() and note_times[_next_open] < late:
		if !_note_done[_next_open]:
			_note_done[_next_open] = true
			if is_front and _next_open < _next_show:
				miss($"../..".name=="Right")
		_next_open += 1

func _load_notes():
	note_times.clear()
	for k in animation.track_get_key_count(track):
		note_times.append(animation.track_get_key_time(track, k))
	_note_done.resize(note_times.size())
	_note_done.fill(false)
	_next_show = 0
	_next_open = 0
	# Skip notes that are already in the past when this wheel starts tracking.
	var t := Conductor.time()
	while _next_show < note_times.size() and note_times[_next_show] < t:
		_next_show += 1

func _marker_index(note_time: float) -> int:
	return posmod(roundi(note_time * beats / MEASURE), beats)

## Nearest unresolved, visible note to song time t. Returns [index, gap_song_seconds]
## or [-1, INF] if none.
func nearest_open_note(t: float) -> Array:
	var best := -1
	var best_gap := INF
	var i := _next_open
	while i < _next_show:
		var gap: float = abs(note_times[i] - t)
		if !_note_done[i] and gap < best_gap:
			best = i
			best_gap = gap
		elif note_times[i] > t:
			break
		i += 1
	return [best, best_gap]

## Marks a note as hit and scores it. gap is in song seconds.
func consume_note(idx: int, gap: float, lr: bool):
	_note_done[idx] = true
	register_score(gap / Conductor.speed, lr)

func register_score(gap_real,lr):
	if gap_real <= Globals.PERFECT_WINDOW:
		get_tree().current_scene._perfect(lr)
	else:
		get_tree().current_scene._good(lr)

func miss(lr):
	get_tree().current_scene._miss(lr)

func _bpm_setter(val):
	bpm=val
	bps = (Globals.bpm/60.0)*beats
	beat_steps = (360.0/beats * bps)

# Visual only now: flash the trigger and hide the marker as it passes.
# Hits and misses are judged by time in _process / BigWheels.handle_press.
func _on_trigger_shape_area_exited(area):
	if area.get_node("..").visible:
		$AnimationPlayer.play("flash_trigger",0.0)
		var current_marker = area.get_parent()
		if current_marker.visible:
			current_marker.hide()
			current_marker.get_surface_override_material(0).next_pass=null
