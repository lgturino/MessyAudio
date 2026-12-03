
extends Control


# ============================================================
# SCENE REFERENCES
# ============================================================

@onready var screen_container: Control = $ScreenMargins/ScreenContainer
@onready var game_manager: Node = $GameManager

const LOBBY_SCENE = preload("res://host/Lobby.tscn")
const ROUND_INTRO_SCENE = preload("res://host/RoundIntro.tscn")
const ANSWER_PLAYBACK_SCENE = preload("res://host/AnswerPlayback.tscn")
const SCOREBOARD_SCENE = preload("res://host/ScoreBoard.tscn")


# ============================================================
# INITIALIZATION
# ============================================================

func _ready() -> void:
	game_manager.writing_complete.connect(_on_writing_complete)

	# Temporary mock players for testing.
	# game_manager.add_player("player_1", "Joseph")
	# game_manager.add_player("player_2", "Maia")
	# game_manager.add_player("player_3", "Meedo")
	# game_manager.add_player("player_4", "Luis")
	# game_manager.add_player("player_5", "Rik")

	show_lobby()


# ============================================================
# SCREEN MANAGEMENT
# ============================================================

func clear_screen() -> void:
	for child in screen_container.get_children():
		screen_container.remove_child(child)
		child.queue_free()


func add_screen(screen: Control) -> void:
	screen_container.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# ============================================================
# LOBBY / GAME START
# ============================================================

func show_lobby() -> void:
	clear_screen()

	var lobby = LOBBY_SCENE.instantiate()
	add_screen(lobby)

	lobby.start_requested.connect(_on_start_requested)
	lobby.update_players(game_manager.players)

	game_manager.players_changed.connect(lobby.update_players)


func _on_start_requested() -> void:
	begin_next_round()


# ============================================================
# ROUND SETUP / INTRO
# ============================================================

func begin_next_round() -> void:
	game_manager.start_round()
	show_round_intro()


func show_round_intro() -> void:
	clear_screen()

	var sound_names: Array[String] = []
	var sound_streams: Array[AudioStream] = []

	for sound_id in game_manager.game_round["sound_ids"]:
		sound_names.append(game_manager.sound_library.get_sound_name(sound_id))
		sound_streams.append(game_manager.sound_library.get_sound_stream(sound_id))

	var round_intro = ROUND_INTRO_SCENE.instantiate()
	add_screen(round_intro)

	round_intro.setup(game_manager.game_round["round_number"], sound_names)
	round_intro.continue_requested.connect(_on_continue_requested)

	game_manager.submission_received.connect(round_intro.mark_submitted)

	round_intro.start_sound_sequence(sound_streams)


# ============================================================
# WRITING PHASE
# ============================================================

func _on_continue_requested() -> void:
	game_manager.end_writing_phase()


func _on_writing_complete() -> void:
	show_next_valid_matchup()


# ============================================================
# ANSWER PLAYBACK / MATCHUP PROGRESSION
# ============================================================

func show_next_valid_matchup() -> void:
	var matchups = game_manager.game_round["matchups"]

	while game_manager.game_round["matchup_index"] < matchups.size():
		var matchup = matchups[game_manager.game_round["matchup_index"]]

		if game_manager.matchup_has_submissions(matchup):
			show_answer_playback()
			return

		game_manager.game_round["matchup_index"] += 1

	show_scoreboard()


func show_answer_playback() -> void:
	game_manager.set_phase(game_manager.Phase.PLAYBACK)
	clear_screen()

	var matchup = game_manager.game_round["matchups"][game_manager.game_round["matchup_index"]]

	var playback = ANSWER_PLAYBACK_SCENE.instantiate()
	add_screen(playback)

	playback.setup(
		matchup,
		game_manager.players,
		game_manager.sound_library
	)

	playback.continue_requested.connect(_on_playback_continue_requested)
	playback.play_matchup()


func _on_playback_continue_requested() -> void:
	game_manager.game_round["matchup_index"] += 1
	show_next_valid_matchup()


# ============================================================
# SCOREBOARD / ROUND COMPLETION
# ============================================================

func show_scoreboard() -> void:
	game_manager.set_phase(game_manager.Phase.SCOREBOARD)
	clear_screen()

	var scoreboard = SCOREBOARD_SCENE.instantiate()
	add_screen(scoreboard)

	var is_final = game_manager.game_round["round_number"] >= game_manager.MAX_ROUNDS

	scoreboard.setup(is_final)
	scoreboard.continue_requested.connect(_on_scoreboard_continue)


func _on_scoreboard_continue() -> void:
	if game_manager.game_round["round_number"] >= game_manager.MAX_ROUNDS:
		end_game()
	else:
		begin_next_round()


# ============================================================
# GAME END
# ============================================================

func end_game() -> void:
	clear_screen()
	game_manager.end_game()
	print("Game finished!")


# ============================================================
# DEBUG INPUT
# ============================================================

func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return

	if not event is InputEventKey or not event.pressed or event.echo:
		return

	if event.keycode >= KEY_1 and event.keycode <= KEY_8:
		var player_index = event.keycode - KEY_1
		var player_id = "player_%d" % (player_index + 1)

		if game_manager.current_phase == game_manager.Phase.VOTING:
			debug_submit_vote(player_id)
		elif game_manager.current_phase == game_manager.Phase.WRITING:
			debug_submit_answer(player_id)


# ============================================================
# DEBUG ANSWER SUBMISSION
# ============================================================

func debug_submit_answer(player_id: String) -> void:
	var submission = {
		"texts": [
			"Testing submission from " + player_id,
			"This is the second line.",
			"And this is the final line."
		],
		"sounds": game_manager.game_round["sound_ids"].slice(0, 3)
	}

	game_manager.submit_answer(player_id, submission)


# ============================================================
# DEBUG VOTING
# ============================================================

func debug_submit_vote(player_id: String) -> void:
	if not OS.is_debug_build():
		return

	var matchup = game_manager.game_round["matchups"][game_manager.game_round["matchup_index"]]

	# Only connected players who aren't authors can vote.
	if not game_manager.players.has(player_id):
		return

	if not game_manager.players[player_id]["connected"]:
		return

	if player_id in matchup["players"]:
		return

	if matchup["votes"].has(player_id):
		return

	# Randomly vote for one of the submitted answers.
	var choices = matchup["submissions"].keys()

	if choices.size() < 2:
		return

	var choice = choices.pick_random()

	game_manager.submit_vote(player_id, choice)
	print("Test vote: ", player_id, " voted for ", choice)
