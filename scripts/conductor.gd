extends Node
## Single source of truth for song time.
##
## All times here are "song seconds": positions on the SongPlayer animation
## timeline (chart time, authored at 30 BPM). Real seconds = song seconds / speed.
##
## The SongPlayer's audio tracks trigger the music, so the animation position is
## the music's clock. We sample it once per frame (after the SongPlayer has
## advanced), subtract output latency so visuals line up with what is *heard*,
## and extrapolate with the wall clock for input events that arrive between
## frames.

var song_player: AnimationPlayer
var speed: float = 1.0

var _started := false
var _playing := false
var _pos := 0.0            # animation position sampled this frame
var _sample_usec := 0      # wall-clock time of that sample

func _ready() -> void:
	# Run after the SongPlayer (-10) but before gameplay nodes (0).
	process_priority = -5

func attach(player: AnimationPlayer, song_speed: float) -> void:
	song_player = player
	speed = song_speed
	# Make the SongPlayer advance before anything reads it this frame,
	# otherwise readers see last frame's position (one frame of lag).
	song_player.process_priority = -10
	_started = false
	_playing = false
	_pos = 0.0
	_sample_usec = Time.get_ticks_usec()

func detach() -> void:
	song_player = null
	_started = false
	_playing = false

func _process(_delta: float) -> void:
	if song_player == null or !is_instance_valid(song_player):
		return
	var now := Time.get_ticks_usec()
	if song_player.is_playing():
		_pos = song_player.current_animation_position
		_sample_usec = now
		_started = true
		_playing = true
	elif _started:
		# Song finished: keep time flowing so wheels keep turning on the end screen.
		_pos += (now - _sample_usec) / 1000000.0 * speed
		_sample_usec = now
		_playing = false

## True once the song has started playing.
func has_started() -> bool:
	return _started

func is_playing() -> bool:
	return _playing

## Total latency (real seconds) between the animation clock and the speakers,
## including the player's calibration offset.
func latency() -> float:
	return AudioServer.get_output_latency() + Globals.audio_offset_ms / 1000.0

## Song time as currently heard, constant within a frame. Use for visuals.
func time() -> float:
	if !_started:
		return 0.0
	return _pos - latency() * speed

## Song time right now, extrapolated past this frame's sample. Use for input.
func time_now() -> float:
	if !_started:
		return 0.0
	return time() + (Time.get_ticks_usec() - _sample_usec) / 1000000.0 * speed

## Converts a real-time window (seconds) to song seconds.
func to_song(real_seconds: float) -> float:
	return real_seconds * speed
