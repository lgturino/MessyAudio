extends Node

@onready var game_manager = get_tree().root.get_node("HostMain/GameManager")

signal continue_requested

@onready var timer_label: Label = $VBoxContainer/TimerLabel
@onready var voting_status_label: Label = $VBoxContainer/VotingStatusLabel

@onready var answer_labels: Array[Label] = [
	$VBoxContainer/HBoxContainer/Player1Panel/VBoxContainer/AnswerLabel,
	$VBoxContainer/HBoxContainer/Player2Panel/VBoxContainer/AnswerLabel
]

@onready var story_containers: Array[VBoxContainer] = [
	$VBoxContainer/HBoxContainer/Player1Panel/VBoxContainer/StoryContainer,
	$VBoxContainer/HBoxContainer/Player2Panel/VBoxContainer/StoryContainer
]

@onready var player_panels: Array[PanelContainer] = [
	$VBoxContainer/HBoxContainer/Player1Panel,
	$VBoxContainer/HBoxContainer/Player2Panel
]

@onready var vote_containers: Array[VBoxContainer] = [
	$VBoxContainer/HBoxContainer/Player1Panel/VBoxContainer/VotesContainer,
	$VBoxContainer/HBoxContainer/Player2Panel/VBoxContainer/VotesContainer
]

@onready var audio_player: AudioStreamPlayer = $AudioStreamPlayer
@onready var continue_button: Button = $VBoxContainer/ContinueButton

var submissions: Array[Dictionary] = []
var sound_library: SoundLibrary

const TEXT_DURATION: float = 3.0

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	$VBoxContainer/ContinueButton.pressed.connect(_on_continue_pressed)

func _on_continue_pressed() -> void:
	continue_requested.emit()

# SETUP

func setup(matchup: Dictionary, players: Dictionary, library: SoundLibrary) -> void:
	$VBoxContainer/PromptLabel.text = matchup["prompt"]
	sound_library = library
	
	submissions.clear()

	for player_id in matchup["players"]:
		if player_id == null or not matchup["submissions"].has(player_id):
			continue
	
		var submission = matchup["submissions"][player_id].duplicate()
		submission["player_id"] = player_id
		submission["player_name"] = players[player_id]["name"]
		submissions.append(submission)
	
	for i in range(submissions.size()):
		create_story_display(i)

	game_manager.voting_complete.connect(display_voting_results)
	game_manager.vote_received.connect(update_voting_status)

func _process(_delta: float) -> void:
	if game_manager.voting_timer.is_stopped():
		return

	var seconds_left = ceili(game_manager.voting_timer.time_left)
	var time_text = "%02d seconds" % [seconds_left]
	timer_label.text = "Time Left: %s" % time_text

func create_story_display(player_index: int) -> void:
	var submission = submissions[player_index]
	var container = story_containers[player_index]

	var texts: Array = submission["texts"]
	var sounds: Array = submission["sounds"]

	for i in range(3):
		var text_label := CenteredLabel.new()
		text_label.text = texts[i]
		text_label.visible = false
		text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		container.add_child(text_label)

		var sound_label := CenteredLabel.new()
		sound_label.text = "🔊 " + sound_library.get_sound_name(sounds[i])
		container.add_child(sound_label)
		sound_label.visible = false

# STORY PLAYBACK

func reveal_player(player_index: int) -> void:
	var container = story_containers[player_index]
	var submission = submissions[player_index]

	var elements = container.get_children()
	var sounds: Array = submission["sounds"]

	for i in range(3):
		# Reveal the text.
		elements[i * 2].show()

		# Leave the text visible for 3 seconds.
		await get_tree().create_timer(TEXT_DURATION).timeout

		# Reveal and play the sound.
		elements[i * 2 + 1].show()

		audio_player.stream = sound_library.get_sound_stream(sounds[i])
		audio_player.play()

		# Wait until the sound finishes before continuing.
		await audio_player.finished

func play_matchup() -> void:
	continue_button.disabled = true

	# Start with both panels hidden.
	for panel in player_panels:
		panel.hide()

	for i in range(submissions.size()):
		if submissions[i].is_empty():
			continue
		
		# Show only the player whose story is playing.
		player_panels[i].show()

		await reveal_player(i)

		# Hide the completed story before the next player.
		player_panels[i].hide()

	# Both stories have finished. Show them together.
	for i in range(submissions.size()):
		if not submissions[i].is_empty():
			player_panels[i].show()

	continue_button.disabled = false
	
	timer_label.show()
	voting_status_label.show()

	update_voting_status()
	game_manager.start_voting()


func display_voting_results() -> void:
	timer_label.hide()
	voting_status_label.text = "Voting Complete!"

	var results = game_manager.get_vote_results()

	for i in range(submissions.size()):
		var author_id = submissions[i]["player_id"]
		var author_name = submissions[i]["player_name"]
		var result = results[author_id]

		answer_labels[i].text = author_name

		for voter_id in result["voters"]:
			var voter_label := CenteredLabel.new()
			voter_label.text = game_manager.players[voter_id]["name"]
			vote_containers[i].add_child(voter_label)

		var count_label := CenteredLabel.new()
		count_label.text = "%d votes (%.1f%%)" % [
			result["count"],
			result["percentage"]
		]
		
		var score_label := CenteredLabel.new()
		score_label.text = str(game_manager.get_matchup_scores()[author_id])
		
		vote_containers[i].add_child(count_label)
		vote_containers[i].add_child(score_label)
		
		vote_containers[i].show()


func update_voting_status() -> void:
	var matchup = game_manager.game_round["matchups"][game_manager.game_round["matchup_index"]]

	var received = matchup["votes"].size()
	var total = game_manager.get_eligible_voters().size()

	voting_status_label.text = "Voting in progress \n Votes received: %d / %d" % [received, total]
