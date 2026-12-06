extends AudioStreamPlayer

const MAIN := preload("res://assets/audio/main.ogg")
const SIEGE := preload("res://assets/audio/siege.ogg")

var main_position := 0.0
var quitting := false
var audio_enabled := true

func _ready() -> void:
	audio_enabled = DisplayServer.get_name() != "headless"
	if not audio_enabled:
		return
	get_tree().auto_accept_quit = false
	volume_db = -10.0
	set_siege(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()

func quit_game() -> void:
	if quitting:
		return
	quitting = true
	stop()
	# Give the audio mixer time to release the stream before engine shutdown.
	await get_tree().create_timer(0.15).timeout
	get_tree().quit()

func set_siege(active: bool) -> void:
	if not audio_enabled or quitting:
		return
	var next_track := SIEGE if active else MAIN
	if stream == next_track and playing:
		return
	if active and stream == MAIN:
		main_position = get_playback_position()
	stream = next_track
	play(0.0 if active else main_position)
