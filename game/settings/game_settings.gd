extends Node
# Autoload "GameSettings": the list of prompts, saved on this computer.
# The host calls next_prompt() to get each matchup's prompt.

const SAVE_PATH := "user://settings.cfg"
const DEFAULT_PROMPTS: Array[String] = [
	"The world's worst job interview",
	"A terrible first date",
	"An emergency at a fast-food restaurant",
]

var prompts: Array[String] = []
var unused_prompts: Array[String] = []


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) == OK:
		prompts.assign(config.get_value("game", "prompts", DEFAULT_PROMPTS))
	else:
		prompts.assign(DEFAULT_PROMPTS)


func save_prompts(new_prompts: Array[String]) -> void:
	prompts = new_prompts
	unused_prompts.clear()

	var config := ConfigFile.new()
	config.set_value("game", "prompts", prompts)
	config.save(SAVE_PATH)


# Goes through every prompt once (shuffled) before repeating any
func next_prompt() -> String:
	if prompts.is_empty():
		return "Make the funniest story you can!"

	if unused_prompts.is_empty():
		unused_prompts = prompts.duplicate()
		unused_prompts.shuffle()

	return unused_prompts.pop_back()
