
extends Control

signal continue_requested

@onready var game_manager = get_tree().root.get_node("HostMain/GameManager")

@onready var audio_player: AudioStreamPlayer = $AudioStreamPlayer
@onready var sounds_container: VBoxContainer = $VBoxContainer/SoundsContainer
@onready var continue_button: Button = $VBoxContainer/ContinueButton
@onready var player_container: VBoxContainer = $VBoxContainer/PlayerContainer
@onready var timer_label: Label = $VBoxContainer/TimerLabel

const SOUND_DELAY: float = 1.0

var sound_queue: Array[AudioStream] = []
var sound_buttons: Array[Button] = []
var sound_names: Array[String] = []
var sound_index: int = 0
var auto_playing: bool = false

var player_indicators: Dictionary = {}

func _ready() -> void:
	continue_button.pressed.connect(_on_continue_pressed)
	audio_player.finished.connect(_on_audio_finished)

# SETUP

func setup(round_number: int, names: Array[String]) -> void:
	$VBoxContainer/RoundLabel.text = "Round %d" % round_number
	sound_names = names

	for child in sounds_container.get_children():
		child.queue_free()

	sound_buttons.clear()

	for i in range(names.size()):
		var button := Button.new()
		button.text = "%d. ???" % (i + 1)
		sounds_container.add_child(button)
		sound_buttons.append(button)
		button.disabled = true
		button.pressed.connect(_on_sound_pressed.bind(i))

func _process(_delta: float) -> void:
	if game_manager.writing_timer.is_stopped():
		return

	var seconds_left = ceili(game_manager.writing_timer.time_left)
	var time_text = "%02d:%02d" % [seconds_left / 60, seconds_left % 60]
	timer_label.text = "Time Left: %s" % time_text

# AUTOMATIC PLAYBACK

func start_sound_sequence(sounds: Array[AudioStream]) -> void:
	sound_queue = sounds
	sound_index = 0
	auto_playing = true
	continue_button.disabled = true

	play_next_sound()


func play_next_sound() -> void:
	if not auto_playing:
		return

	if sound_index >= sound_queue.size():
		auto_playing = false
		continue_button.disabled = false
		for button in sound_buttons:
			button.disabled = false
		print("All sounds finished!")
		start_writing_screen()
		return
	
	sound_buttons[sound_index].text = "%d. %s" % [
		sound_index + 1,
		sound_names[sound_index]
	]
	sound_buttons[sound_index].modulate = Color.YELLOW
	audio_player.stream = sound_queue[sound_index]
	sound_index += 1
	audio_player.play()


func _on_audio_finished() -> void:
	for button in sound_buttons:
		button.modulate = Color.WHITE
	
	if not auto_playing:
		return

	await get_tree().create_timer(SOUND_DELAY).timeout

	if auto_playing:
		play_next_sound()


# MANUAL PLAYBACK

func _on_sound_pressed(index: int) -> void:
	if index >= sound_queue.size():
		return

	auto_playing = false

	for button in sound_buttons:
		button.modulate = Color.WHITE

	sound_buttons[index].modulate = Color.YELLOW
	
	audio_player.stop()
	audio_player.stream = sound_queue[index]
	audio_player.play()


# NAVIGATION

func _on_continue_pressed() -> void:
	continue_requested.emit()

# WRITING PHASE

func start_writing_screen() -> void:
	setup_player_names()
	game_manager.start_writing_phase()


func setup_player_names() -> void:
	for child in player_container.get_children():
		player_container.remove_child(child)
		child.queue_free()

	player_indicators.clear()

	for player_id in game_manager.players:
		var player = game_manager.players[player_id]

		if not player["connected"]:
			continue

		var label := CenteredLabel.new()
		label.text = player["name"] + " — Writing..."
		player_container.add_child(label)

		player_indicators[player_id] = label

func mark_submitted(player_id: String) -> void:
	if not player_indicators.has(player_id):
		return

	var label: Label = player_indicators[player_id]
	label.text = game_manager.players[player_id]["name"] + " — Submitted ✓"
	label.modulate = Color.GREEN
