extends Control
# First screen. The big screen presses Host, everyone else presses Join.
# (change_scene_to_file instead of preload, so scenes that point back here don't load in a loop)


func _on_host_pressed() -> void:
	get_tree().change_scene_to_file("res://host/HostMain.tscn")


func _on_join_pressed() -> void:
	get_tree().change_scene_to_file("res://client/ClientMain.tscn")


func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file("res://settings/SettingsMenu.tscn")


func _on_how_to_play_pressed() -> void:
	get_tree().change_scene_to_file("res://HowToPlay.tscn")
	

func _on_credits_pressed() -> void:
	get_tree().change_scene_to_file("res://Credits.tscn")
