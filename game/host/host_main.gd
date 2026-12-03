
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

# Set to true to test with fake players and the 1-8 debug keys instead of phones.
const USE_FAKE_PLAYERS := false
const MAX_NAME_LENGTH := 16
const MAX_LINE_LENGTH := 120

var lobby: Control
var room_code: int = 0


func _ready() -> void:
	game_manager.writing_complete.connect(_on_writing_complete)
	game_manager.phase_changed.connect(_on_phase_changed)

	if USE_FAKE_PLAYERS:
		game_manager.add_player("player_1", "Joseph")
		game_manager.add_player("player_2", "Maia")
		game_manager.add_player("player_3", "Meedo")
		game_manager.add_player("player_4", "Luis")
		game_manager.add_player("player_5", "Rik")

	Network.room_created.connect(_on_room_created)
	Network.player_left.connect(_on_player_left)
	Network.connection_failed.connect(_on_connection_failed)
	Network.message.connect(_on_network_message)
	Network.host()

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

	lobby = LOBBY_SCENE.instantiate()
	add_screen(lobby)

	lobby.start_requested.connect(_on_start_requested)
	lobby.update_players(game_manager.players)
	if room_code != 0:
		lobby.show_room_code(room_code)

	game_manager.players_changed.connect(lobby.update_players)


func _on_start_requested() -> void:
	if game_manager.current_phase != game_manager.Phase.LOBBY:
		return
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

const CLOSE_DELAY := 2.0  # seconds, so the "game over" message reaches every player first

func end_game() -> void:
	clear_screen()
	game_manager.end_game()  # tells every player the game is over (see _on_phase_changed)
	print("Game finished!")
	await get_tree().create_timer(CLOSE_DELAY).timeout
	Network.close_game()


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


# ============================================================
# NETWORK (phones talk to this screen through the relay)
# ============================================================
# Messages from phones:   join {name} | answer {texts, sounds} | vote {choice}
# Messages to phones:     welcome | rejected {reason} | write {...} | vote {...}
#                         watch {text} | answer_received | vote_received | game_over {winners}

func _on_room_created(code: int) -> void:
	room_code = code
	if is_instance_valid(lobby):
		lobby.show_room_code(code)


func _on_connection_failed(reason: String) -> void:
	push_warning("Relay: " + reason)
	if room_code == 0 and is_instance_valid(lobby):
		lobby.show_error("Couldn't reach the game server.\n" + reason)


func _on_network_message(data: Dictionary, sender_id: int) -> void:
	var player_id := str(sender_id)

	match data["type"]:
		"join":
			_handle_join(player_id, sender_id, data)
		"answer":
			_handle_answer(player_id, sender_id, data)
		"vote":
			if game_manager.current_phase == game_manager.Phase.VOTING:
				game_manager.submit_vote(player_id, str(data.get("choice", "")))
				Network.send_to_player(sender_id, "vote_received")


func _handle_join(player_id: String, sender_id: int, data: Dictionary) -> void:
	if game_manager.current_phase != game_manager.Phase.LOBBY:
		Network.send_to_player(sender_id, "rejected", {"reason": "This game already started."})
		return

	var player_name := str(data.get("name", "")).strip_edges().left(MAX_NAME_LENGTH)
	if player_name.is_empty():
		player_name = "Player %d" % (game_manager.players.size() + 1)

	game_manager.add_player(player_id, player_name)
	Network.send_to_player(sender_id, "welcome", {"name": player_name})


func _handle_answer(player_id: String, sender_id: int, data: Dictionary) -> void:
	if game_manager.current_phase != game_manager.Phase.WRITING:
		return

	var texts = data.get("texts")
	var sounds = data.get("sounds")
	if not texts is Array or not sounds is Array or texts.size() != 3 or sounds.size() != 3:
		return

	var clean_texts: Array = []
	for text in texts:
		clean_texts.append(str(text).strip_edges().left(MAX_LINE_LENGTH))

	var clean_sounds: Array = []
	for sound_id in sounds:
		if not str(sound_id) in game_manager.game_round["sound_ids"]:
			return
		clean_sounds.append(str(sound_id))

	game_manager.submit_answer(player_id, {"texts": clean_texts, "sounds": clean_sounds})
	Network.send_to_player(sender_id, "answer_received")


func _on_player_left(sender_id: int) -> void:
	var player_id := str(sender_id)
	if not game_manager.players.has(player_id):
		return

	if game_manager.current_phase == game_manager.Phase.LOBBY:
		game_manager.remove_player(player_id)
		return

	game_manager.players[player_id]["connected"] = false
	game_manager.players_changed.emit(game_manager.players)

	# Don't keep everyone waiting on someone who left.
	if game_manager.current_phase == game_manager.Phase.WRITING and game_manager.all_players_submitted():
		game_manager.end_writing_phase()
	elif game_manager.current_phase == game_manager.Phase.VOTING and game_manager.all_votes_received():
		game_manager.end_voting()


# Tell every phone what to show whenever the game moves to a new phase.
func _on_phase_changed(phase) -> void:
	match phase:
		game_manager.Phase.ROUND_INTRO:
			_broadcast_watch("New round! Listen to the sounds on the big screen.")
		game_manager.Phase.WRITING:
			_send_writing_prompts()
		game_manager.Phase.PLAYBACK:
			_broadcast_watch("Watch the big screen!")
		game_manager.Phase.VOTING:
			_send_vote_requests()
		game_manager.Phase.RESULTS:
			_broadcast_watch("Votes are in! Check the big screen.")
		game_manager.Phase.SCOREBOARD:
			_broadcast_watch("Scores are on the big screen.")
		game_manager.Phase.GAME_OVER:
			var winners: Array = []
			for winner_id in game_manager.get_winner_ids():
				winners.append(game_manager.players[winner_id]["name"])
			Network.broadcast("game_over", {"winners": winners})


func _broadcast_watch(text: String) -> void:
	Network.broadcast("watch", {"text": text})


func _send_writing_prompts() -> void:
	var sounds: Array = []
	for sound_id in game_manager.game_round["sound_ids"]:
		sounds.append({"id": sound_id, "name": game_manager.sound_library.get_sound_name(sound_id)})

	for matchup in game_manager.game_round["matchups"]:
		for player_id in matchup["players"]:
			if player_id == null or not str(player_id).is_valid_int():
				continue  # empty slot or a fake test player
			Network.send_to_player(int(player_id), "write", {
				"round": game_manager.game_round["round_number"],
				"prompt": matchup["prompt"],
				"sounds": sounds,
				"seconds": int(game_manager.writing_timer.wait_time),
			})


func _send_vote_requests() -> void:
	var matchup = game_manager.game_round["matchups"][game_manager.game_round["matchup_index"]]

	var options: Array = []
	for author_id in matchup["players"]:
		if author_id != null and matchup["submissions"].has(author_id):
			options.append({"id": author_id})  # no names: voting is anonymous

	var voters: Array = game_manager.get_eligible_voters()

	for player_id in game_manager.players:
		if not player_id.is_valid_int() or not game_manager.players[player_id]["connected"]:
			continue
		if player_id in voters and options.size() >= 2:
			Network.send_to_player(int(player_id), "vote", {
				"options": options,
				"seconds": int(game_manager.voting_timer.wait_time),
			})
		elif player_id in matchup["players"]:
			Network.send_to_player(int(player_id), "watch", {"text": "Your story is up! Everyone else is voting."})
		else:
			Network.send_to_player(int(player_id), "watch", {"text": "Watch the big screen!"})
