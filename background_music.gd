extends AudioStreamPlayer

const MAIN := preload("res://assets/audio/main.ogg")
const SIEGE := preload("res://assets/audio/siege.ogg")
const EFFECTS := {
	"click": [preload("res://assets/audio/sfx/click.ogg"), -16.0],
	"build": [preload("res://assets/audio/sfx/build.ogg"), -13.0],
	"weapon": [preload("res://assets/audio/sfx/weapon.ogg"), -18.0],
}

var main_position := 0.0
var quitting := false
var audio_enabled := true
var effects: Dictionary = {}

func _ready() -> void:
	audio_enabled = DisplayServer.get_name() != "headless"
	if not audio_enabled:
		return
	get_tree().auto_accept_quit = false
	for kind: String in EFFECTS:
		var player := AudioStreamPlayer.new()
		player.stream = EFFECTS[kind][0]
		player.volume_db = EFFECTS[kind][1]
		player.max_polyphony = 2
		add_child(player)
		effects[kind] = player
	volume_db = -10.0
	set_siege(false)

func play_effect(kind: String) -> void:
	if audio_enabled and not quitting:
		effects[kind].play()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()

func quit_game() -> void:
	if quitting:
		return
	quitting = true
	stop()
	for player: AudioStreamPlayer in effects.values():
		player.stop()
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
