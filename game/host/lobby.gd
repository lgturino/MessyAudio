extends Control

signal start_requested

const MIN_PLAYERS := 2

@onready var start_button: Button = $VBoxContainer/StartButton

var code_label: Label


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	start_button.pressed.connect(_on_start_pressed)

	# Big join code under the title.
	code_label = CenteredLabel.new()
	code_label.add_theme_font_size_override("font_size", 64)
	code_label.text = "Connecting to server..."
	$VBoxContainer.add_child(code_label)
	$VBoxContainer.move_child(code_label, 1)


func _on_start_pressed() -> void:
	start_requested.emit()


func show_room_code(code: int) -> void:
	code_label.text = "Join code: %d" % code


func show_error(message: String) -> void:
	code_label.add_theme_font_size_override("font_size", 32)
	code_label.text = message


func update_players(players: Dictionary) -> void:
	var count = 0
	for child in $VBoxContainer/PlayerList.get_children():
		$VBoxContainer/PlayerList.remove_child(child)
		child.queue_free()

	for player in players.values():
		if player["connected"]:
			count += 1
			var text_label := CenteredLabel.new()
			text_label.text = player["name"]
			$VBoxContainer/PlayerList.add_child(text_label)

	$VBoxContainer/PlayerCountLabel.text = "Players connected: %d" % count

	start_button.disabled = count < MIN_PLAYERS
	start_button.text = "Start Game" if count >= MIN_PLAYERS else "Waiting for %d+ players..." % MIN_PLAYERS
