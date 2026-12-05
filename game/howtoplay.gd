extends Control
# Credits screen. To change the names, click a label in Credits.tscn and edit its Text.


func _on_back_button_pressed() -> void:
	get_tree().change_scene_to_file("res://StartMenu.tscn")
