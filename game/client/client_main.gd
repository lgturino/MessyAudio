extends Control
# The player's screen. Join the host with the code, then show whatever
# screen the host tells us to (write, vote, or "watch the big screen").
# The messages are listed in host_main.gd under NETWORK.

const NO_SOUND := 999  # dropdown id for "no sound picked yet"
const CLOSE_AFTER := 6  # seconds the game over screen stays up

# Join screen
@onready var join_screen: VBoxContainer = $Scroll/Margins/JoinScreen
@onready var name_edit: LineEdit = $Scroll/Margins/JoinScreen/NameEdit
@onready var code_edit: LineEdit = $Scroll/Margins/JoinScreen/CodeEdit
@onready var status_label: Label = $Scroll/Margins/JoinScreen/StatusLabel

# Info screen ("watch the big screen", "submitted!", etc.)
@onready var info_screen: VBoxContainer = $Scroll/Margins/InfoScreen
@onready var info_title: Label = $Scroll/Margins/InfoScreen/InfoTitle
@onready var info_text: Label = $Scroll/Margins/InfoScreen/InfoText

# Write screen
@onready var write_screen: VBoxContainer = $Scroll/Margins/WriteScreen
@onready var round_label: Label = $Scroll/Margins/WriteScreen/RoundLabel
@onready var prompt_label: Label = $Scroll/Margins/WriteScreen/PromptLabel
@onready var timer_label: Label = $Scroll/Margins/WriteScreen/TimerLabel
@onready var sound_1: Button = $Scroll/Margins/WriteScreen/SoundGrid/Sound1
@onready var sound_2: Button = $Scroll/Margins/WriteScreen/SoundGrid/Sound2
@onready var sound_3: Button = $Scroll/Margins/WriteScreen/SoundGrid/Sound3
@onready var sound_4: Button = $Scroll/Margins/WriteScreen/SoundGrid/Sound4
@onready var sound_5: Button = $Scroll/Margins/WriteScreen/SoundGrid/Sound5
@onready var text_1: LineEdit = $Scroll/Margins/WriteScreen/Text1
@onready var text_2: LineEdit = $Scroll/Margins/WriteScreen/Text2
@onready var text_3: LineEdit = $Scroll/Margins/WriteScreen/Text3
@onready var sound_pick_1: OptionButton = $Scroll/Margins/WriteScreen/SoundPick1
@onready var sound_pick_2: OptionButton = $Scroll/Margins/WriteScreen/SoundPick2
@onready var sound_pick_3: OptionButton = $Scroll/Margins/WriteScreen/SoundPick3
@onready var write_status: Label = $Scroll/Margins/WriteScreen/WriteStatus

# Vote screen
@onready var vote_screen: VBoxContainer = $Scroll/Margins/VoteScreen
@onready var vote_timer: Label = $Scroll/Margins/VoteScreen/VoteTimer

# Game over screen
@onready var game_over_screen: VBoxContainer = $Scroll/Margins/GameOverScreen
@onready var winner_label: Label = $Scroll/Margins/GameOverScreen/WinnerLabel
@onready var countdown_label: Label = $Scroll/Margins/GameOverScreen/CountdownLabel

@onready var audio_player: AudioStreamPlayer = $AudioStreamPlayer

var sound_library := SoundLibrary.new()
var player_name: String = ""
var in_room := false
var game_finished := false
var submitted := false

var round_sounds: Array = []   # this round's 5 sounds: [{id, name}, ...]
var vote_options: Array = []   # the 2 stories: [{id}, {id}]
var deadline: int = 0          # when the timer runs out (in msec), 0 = no timer


func _ready() -> void:
	sound_library.load_library()
	fit_to_screen()

	Network.room_joined.connect(_on_room_joined)
	Network.host_left.connect(_on_host_left)
	Network.connection_failed.connect(_on_connection_failed)
	Network.message.connect(_on_message)

	show_screen(join_screen)


func _exit_tree() -> void:
	get_window().content_scale_factor = 1.0


# Normal size on a laptop, bigger on a phone so it's easy to tap
func fit_to_screen() -> void:
	var size := DisplayServer.window_get_size()
	get_window().content_scale_factor = clampf(minf(size.x / 540.0, size.y / 960.0), 1.0, 3.0)


func _process(_delta: float) -> void:
	if deadline == 0:
		return

	var seconds_left: int = maxi(0, ceili((deadline - Time.get_ticks_msec()) / 1000.0))
	timer_label.text = "Time left: %d s" % seconds_left
	vote_timer.text = "Time left: %d s" % seconds_left

	# out of time: send what they have before the host stops taking answers
	if seconds_left <= 2 and write_screen.visible and not submitted:
		submit_answer(true)


# Only show one screen at a time
func show_screen(screen: Control) -> void:
	audio_player.stop()
	deadline = 0
	join_screen.visible = screen == join_screen
	info_screen.visible = screen == info_screen
	write_screen.visible = screen == write_screen
	vote_screen.visible = screen == vote_screen
	game_over_screen.visible = screen == game_over_screen


func show_info(title: String, text: String) -> void:
	info_title.text = title
	info_text.text = text
	show_screen(info_screen)


# ============================================================
# NETWORK
# ============================================================

func _on_room_joined(_code: int, _id: int) -> void:
	in_room = true
	Network.send_to_host("join", {"name": player_name})


func _on_host_left() -> void:
	in_room = false
	if game_finished:
		return  # the host closing at the end is normal
	status_label.text = "The host left the game."
	show_screen(join_screen)


func _on_connection_failed(reason: String) -> void:
	if not in_room:
		status_label.text = "Couldn't join: " + reason
		show_screen(join_screen)


func _on_message(data: Dictionary, _sender_id: int) -> void:
	var type: String = data["type"]

	if type == "welcome":
		player_name = data["name"]
		show_info("You're in, %s!" % player_name, "Waiting for the host to start the game.")
	elif type == "rejected":
		in_room = false
		Network.leave()
		status_label.text = data["reason"]
		show_screen(join_screen)
	elif type == "write":
		show_write_screen(data)
	elif type == "answer_received":
		show_info("Submitted!", "Waiting for everyone else. Watch the big screen.")
	elif type == "watch":
		show_info("Heads up!", data["text"])
	elif type == "vote":
		show_vote_screen(data)
	elif type == "vote_received":
		show_info("Vote sent!", "Watch the big screen for the results.")
	elif type == "game_over":
		show_game_over(data["winners"])


# ============================================================
# JOIN SCREEN
# ============================================================

func _on_join_button_pressed() -> void:
	player_name = name_edit.text.strip_edges()
	var code_text: String = code_edit.text.strip_edges()

	if player_name == "":
		status_label.text = "Type your name first."
		return
	if not code_text.is_valid_int() or code_text.length() != 4:
		status_label.text = "The join code is 4 digits."
		return

	var error := Network.join(code_text.to_int())
	if error != OK:
		status_label.text = "Couldn't connect, try again."
		return
	status_label.text = "Joining..."


func _on_back_button_pressed() -> void:
	get_tree().change_scene_to_file("res://StartMenu.tscn")


# ============================================================
# WRITE SCREEN
# ============================================================

func show_write_screen(data: Dictionary) -> void:
	round_sounds = data["sounds"]
	submitted = false

	round_label.text = "Round %d" % int(data["round"])
	prompt_label.text = "Prompt: %s" % data["prompt"]
	write_status.text = ""

	var buttons := [sound_1, sound_2, sound_3, sound_4, sound_5]
	for i in 5:
		buttons[i].text = "▶ " + round_sounds[i]["name"]

	for dropdown in [sound_pick_1, sound_pick_2, sound_pick_3]:
		dropdown.clear()
		dropdown.add_item("Pick a sound...", NO_SOUND)
		for i in 5:
			dropdown.add_item("🔊 " + round_sounds[i]["name"], i)

	text_1.clear()
	text_2.clear()
	text_3.clear()

	show_screen(write_screen)
	deadline = Time.get_ticks_msec() + int(data["seconds"]) * 1000


func play_sound(index: int) -> void:
	audio_player.stop()
	audio_player.stream = sound_library.get_sound_stream(round_sounds[index]["id"])
	audio_player.play()


func _on_sound_1_pressed() -> void:
	play_sound(0)


func _on_sound_2_pressed() -> void:
	play_sound(1)


func _on_sound_3_pressed() -> void:
	play_sound(2)


func _on_sound_4_pressed() -> void:
	play_sound(3)


func _on_sound_5_pressed() -> void:
	play_sound(4)


# picking a sound in a dropdown also plays it
func _on_sound_pick_1_item_selected(index: int) -> void:
	if sound_pick_1.get_item_id(index) != NO_SOUND:
		play_sound(sound_pick_1.get_item_id(index))


func _on_sound_pick_2_item_selected(index: int) -> void:
	if sound_pick_2.get_item_id(index) != NO_SOUND:
		play_sound(sound_pick_2.get_item_id(index))


func _on_sound_pick_3_item_selected(index: int) -> void:
	if sound_pick_3.get_item_id(index) != NO_SOUND:
		play_sound(sound_pick_3.get_item_id(index))


func _on_submit_button_pressed() -> void:
	submit_answer(false)


func submit_answer(out_of_time: bool) -> void:
	if submitted:
		return

	var picks: Array = [sound_pick_1.get_selected_id(), sound_pick_2.get_selected_id(), sound_pick_3.get_selected_id()]

	if out_of_time:
		# fill empty or repeated slots with sounds nobody picked
		var unused: Array = []
		for i in 5:
			if not i in picks:
				unused.append(i)
		for i in 3:
			if picks[i] == NO_SOUND or picks.find(picks[i]) < i:
				picks[i] = unused.pop_front()
	else:
		if NO_SOUND in picks:
			write_status.text = "Pick a sound for each of the 3 slots."
			return
		if picks[0] == picks[1] or picks[0] == picks[2] or picks[1] == picks[2]:
			write_status.text = "Use 3 different sounds."
			return

	var sounds: Array = []
	for i in picks:
		sounds.append(round_sounds[i]["id"])

	submitted = true
	Network.send_to_host("answer", {
		"texts": [text_1.text.strip_edges(), text_2.text.strip_edges(), text_3.text.strip_edges()],
		"sounds": sounds,
	})
	show_info("Sending...", "")


# ============================================================
# VOTE SCREEN
# ============================================================

# Story A is the one shown first on the big screen
func show_vote_screen(data: Dictionary) -> void:
	vote_options = data["options"]
	show_screen(vote_screen)
	deadline = Time.get_ticks_msec() + int(data["seconds"]) * 1000


func _on_story_a_pressed() -> void:
	Network.send_to_host("vote", {"choice": vote_options[0]["id"]})
	show_info("Sending vote...", "")


func _on_story_b_pressed() -> void:
	Network.send_to_host("vote", {"choice": vote_options[1]["id"]})
	show_info("Sending vote...", "")


# ============================================================
# GAME OVER SCREEN
# ============================================================

func show_game_over(winners: Array) -> void:
	game_finished = true

	if winners.size() == 1:
		winner_label.text = "Winner: " + winners[0]
	else:
		winner_label.text = "Winners: " + ", ".join(PackedStringArray(winners))

	show_screen(game_over_screen)

	# count down, then close the game
	for seconds_left in range(CLOSE_AFTER, 0, -1):
		countdown_label.text = "Closing in %d..." % seconds_left
		await get_tree().create_timer(1.0).timeout

	Network.close_game()
