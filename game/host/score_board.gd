
extends Control

signal continue_requested

@onready var game_manager = get_tree().root.get_node("HostMain/GameManager")

@onready var title_label: Label = $VBoxContainer/TitleLabel
@onready var players_container: VBoxContainer = $VBoxContainer/PlayersContainer
@onready var continue_button: Button = $VBoxContainer/ContinueButton


func _ready() -> void:
	continue_button.pressed.connect(_on_continue_pressed)


func setup(final_scoreboard: bool = false) -> void:
	if final_scoreboard:
		title_label.text = "Final Results"
		continue_button.text = "Finish"
	else:
		title_label.text = "Round %d Complete!" % game_manager.game_round["round_number"]
		continue_button.text = "Next Round"

	display_players()


func display_players() -> void:
	for child in players_container.get_children():
		child.queue_free()

	var sorted_players = game_manager.get_scoreboard()

	for i in range(sorted_players.size()):
		var player_id = sorted_players[i]
		var player = game_manager.players[player_id]

		var entry := HBoxContainer.new()
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var rank_label := CenteredLabel.new()
		rank_label.text = "%d." % (i + 1)
		entry.add_child(rank_label)

		var name_label := CenteredLabel.new()
		name_label.text = player["name"]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.add_child(name_label)

		var score_label := CenteredLabel.new()
		score_label.text = "%d pts" % player["score"]
		entry.add_child(score_label)

		players_container.add_child(entry)


func _on_continue_pressed() -> void:
	continue_requested.emit()
