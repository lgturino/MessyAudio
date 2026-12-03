
extends Control


# ============================================================
# GAME CONFIGURATION
# ============================================================

const MAX_ROUNDS: int = 2
const SOUNDS_PER_ROUND: int = 5

enum Phase {
	LOBBY,
	ROUND_INTRO,
	WRITING,
	PLAYBACK,
	VOTING,
	RESULTS,
	SCOREBOARD,
	GAME_OVER
}

var current_phase: Phase = Phase.LOBBY


# ============================================================
# SIGNALS
# ============================================================

signal players_changed(players: Dictionary)

signal round_sounds_selected(round_number: int, sounds: Array)

signal submission_received(player_id)
signal writing_complete

signal vote_received
signal voting_complete

# ============================================================
# NODE REFERENCES
# ============================================================

@onready var writing_timer: Timer = $WritingTimer
@onready var voting_timer: Timer = $VotingTimer


# ============================================================
# GAME DATA
# ============================================================

var players: Dictionary = {} # player_id: String -> {"name": player_name, "score": 0, "connected": true}

var game_round: Dictionary = {
	"round_number": 0,
	"matchup_index": 0,
	"sound_ids": [],
	"matchups": []
}


# ============================================================
# SOUND LIBRARY
# ============================================================

var sound_library := SoundLibrary.new()
var unused_sound_ids: Array[String] = []


func select_round_sounds() -> void:
	if unused_sound_ids.size() < SOUNDS_PER_ROUND:
		unused_sound_ids.assign(sound_library.sounds.keys())
		unused_sound_ids.shuffle()

	for i in range(SOUNDS_PER_ROUND):
		game_round["sound_ids"].append(unused_sound_ids.pop_front())


# ============================================================
# INITIALIZATION
# ============================================================

func _ready() -> void:
	sound_library.load_library()

	writing_timer.timeout.connect(end_writing_phase)
	voting_timer.timeout.connect(end_voting)


# ============================================================
# GAME STATE / PHASE MANAGEMENT
# ============================================================

func set_phase(new_phase: Phase) -> void:
	current_phase = new_phase

func start_game() -> void:
	pass

func end_game() -> void:
	set_phase(Phase.GAME_OVER)

# ============================================================
# PLAYER MANAGEMENT
# ============================================================

func add_player(player_id: String, player_name: String) -> void:
	if current_phase != Phase.LOBBY:
		return

	if players.has(player_id):
		return

	players[player_id] = {
		"name": player_name,
		"score": 0,
		"connected": true
	}

	players_changed.emit(players)


func remove_player(player_id) -> void:
	if players.has(player_id):
		players.erase(player_id)
		players_changed.emit(players)


# ============================================================
# ROUND MANAGEMENT
# ============================================================

func start_round() -> void:
	set_phase(Phase.ROUND_INTRO)

	game_round["round_number"] += 1

	reset_round()
	generate_matchups()
	select_round_sounds()

	var sounds: Array = []
	for sound_id in game_round["sound_ids"]:
		sounds.append({"id": sound_id, "name": sound_library.get_sound_name(sound_id)})
	round_sounds_selected.emit(game_round["round_number"], sounds)


func reset_round() -> void:
	game_round["sound_ids"].clear()
	game_round["matchups"].clear()
	game_round["matchup_index"] = 0


# ============================================================
# MATCHMAKING / PROMPTS
# ============================================================

func generate_matchups() -> void:
	var player_ids = []

	for player_id in players:
		if players[player_id]["connected"]:
			player_ids.append(player_id)

	player_ids.shuffle()

	for i in range(0, player_ids.size(), 2):
		var player1_id = player_ids[i]
		var player2_id = player_ids[i + 1] if i + 1 < player_ids.size() else null

		var matchup = {
			"matchup_id": "matchup_%d" % (i / 2),
			"prompt": select_random_prompt(),
			"players": [player1_id, player2_id],
			"submissions": {},
			"votes": {},
			"scored": false,
			"round_scores": {}
		}

		game_round["matchups"].append(matchup)


func select_random_prompt() -> String:
	# Placeholder: replace with prompt library.
	return "Random Prompt"


func matchup_has_submissions(matchup: Dictionary) -> bool:
	for player_id in matchup["players"]:
		if player_id != null and matchup["submissions"].has(player_id):
			return true

	return false


# ============================================================
# WRITING PHASE
# ============================================================

func start_writing_phase() -> void:
	set_phase(Phase.WRITING)
	writing_timer.start()


func submit_answer(player_id: String, submission: Dictionary) -> void:
	if current_phase != Phase.WRITING:
		return

	for matchup in game_round["matchups"]:
		if player_id in matchup["players"]:
			matchup["submissions"][player_id] = submission
			submission_received.emit(player_id)

			if all_players_submitted():
				end_writing_phase()

			return


func all_players_submitted() -> bool:
	for matchup in game_round["matchups"]:
		for player_id in matchup["players"]:
			if player_id == null:
				continue

			if not matchup["submissions"].has(player_id):
				return false

	return true


func end_writing_phase() -> void:
	if current_phase != Phase.WRITING:
		return

	writing_timer.stop()

	# TODO: Grace period for final client submissions.
	set_phase(Phase.PLAYBACK)
	writing_complete.emit()


# ============================================================
# VOTING PHASE
# ============================================================

func start_voting() -> void:
	set_phase(Phase.VOTING)

	if all_votes_received() or game_round["matchups"][game_round["matchup_index"]]["submissions"].size() < 2:
		end_voting()
		return

	voting_timer.start()


func submit_vote(player_id, choice) -> void:
	if current_phase != Phase.VOTING:
		return

	var matchup = game_round["matchups"][game_round["matchup_index"]]

	if not players.has(player_id):
		return

	if player_id in matchup["players"] or not players[player_id]["connected"] or matchup["votes"].has(player_id):
		return

	if choice == null or choice not in matchup["players"] or not matchup["submissions"].has(choice):
		return

	matchup["votes"][player_id] = choice
	vote_received.emit()

	if all_votes_received():
		end_voting()


func get_eligible_voters() -> Array[String]:
	var matchup = game_round["matchups"][game_round["matchup_index"]]
	var eligible_voters: Array[String] = []

	for player_id in players:
		if player_id in matchup["players"] or not players[player_id]["connected"]:
			continue

		eligible_voters.append(player_id)

	return eligible_voters


func all_votes_received() -> bool:
	var matchup = game_round["matchups"][game_round["matchup_index"]]

	for player_id in get_eligible_voters():
		if not matchup["votes"].has(player_id):
			return false

	return true


func end_voting() -> void:
	if current_phase != Phase.VOTING:
		return
	voting_timer.stop()
	score_matchup(1000, 250)
	set_phase(Phase.RESULTS)
	voting_complete.emit()


# ============================================================
# VOTE RESULTS
# ============================================================

func get_vote_results() -> Dictionary:
	var matchup = game_round["matchups"][game_round["matchup_index"]]
	var votes: Dictionary = matchup["votes"]
	var results: Dictionary = {}

	var total_votes: int = votes.size()

	for author_id in matchup["players"]:
		if author_id == null or not matchup["submissions"].has(author_id):
			continue

		results[author_id] = {
			"voters": [],
			"count": 0,
			"percentage": 0.0
		}

	for voter_id in votes:
		var choice = votes[voter_id]

		if not results.has(choice):
			continue

		results[choice]["voters"].append(voter_id)
		results[choice]["count"] += 1

	for author_id in results:
		if total_votes > 0:
			results[author_id]["percentage"] = (
				float(results[author_id]["count"]) / total_votes * 100.0
			)

	return results


# ============================================================
# SCORING
# ============================================================

func score_matchup(round_value: int, unanimous_bonus: int) -> void:
	var matchup = game_round["matchups"][game_round["matchup_index"]]
	
	if matchup["scored"]:
		return

	var results = get_vote_results()
	
	if results.size() == 1:
		var author_id = results.keys()[0]
		var points = int(.5 * round_value)
		matchup["round_scores"][author_id] = points
		players[author_id]["score"] += points
	else:
		for author_id in results:
			var points = int(round_value * (results[author_id]["percentage"] / 100.0))
			if results[author_id]["percentage"] == 100.0:
				points += unanimous_bonus
			matchup["round_scores"][author_id] = points
			players[author_id]["score"] += points
		

	matchup["scored"] = true


func get_matchup_scores() -> Dictionary:
	var matchup = game_round["matchups"][game_round["matchup_index"]]
	return matchup["round_scores"]


# ============================================================
# SCOREBOARD
# ============================================================

func get_scoreboard() -> Array:
	# Return players list sorted by score

	var sorted_players = players.keys()

	sorted_players.sort_custom(func(a, b):
		return players[a]["score"] > players[b]["score"]
	)

	return sorted_players



func get_winner_ids() -> Array:
	var winners = []
	var sorted_players = get_scoreboard()

	if sorted_players.is_empty():
		return winners

	var highest_score = players[sorted_players[0]]["score"]

	for player_id in sorted_players:
		if players[player_id]["score"] == highest_score:
			winners.append(player_id)
		else:
			break

	return winners



# func reset_scores() -> void:
# 	# Reset all player scores to zero for a new game.
# 	pass
