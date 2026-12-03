extends Node


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	$"Host".pressed.connect(host)
	$"Join".pressed.connect(_on_joined_pressed)

func host() -> void:
	get_tree().change_scene_to_file("res://host/HostMain.tscn")

func join(code: int) -> void:
	# TO DO:
	# change scene to player scene
	# the player scene would create a player network client
	# if cannot connect to room, the kick back to StartMenu
	pass

	
func _on_joined_pressed() -> void:
	var code_text: String = $"../CodeField".text.strip_edges()
	if not code_text.is_valid_int():
		push_warning("not valid room code")
		return
	join(code_text.to_int())
