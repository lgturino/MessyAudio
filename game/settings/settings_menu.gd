extends Control
# Settings screen: write prompts, one per line.
# They're saved on this computer, so set them up on the one that hosts.

@onready var prompt_box: TextEdit = $Margins/VBoxContainer/PromptBox
@onready var status_label: Label = $Margins/VBoxContainer/StatusLabel


func _ready() -> void:
	prompt_box.text = "\n".join(GameSettings.prompts)


func _on_save_button_pressed() -> void:
	var new_prompts: Array[String] = []
	for line in prompt_box.text.split("\n"):
		if line.strip_edges() != "":
			new_prompts.append(line.strip_edges())

	GameSettings.save_prompts(new_prompts)
	status_label.text = "Saved %d prompts." % new_prompts.size()


func _on_defaults_button_pressed() -> void:
	prompt_box.text = "\n".join(GameSettings.DEFAULT_PROMPTS)
	status_label.text = "Defaults restored. Press Save to keep them."


func _on_back_button_pressed() -> void:
	get_tree().change_scene_to_file("res://StartMenu.tscn")
