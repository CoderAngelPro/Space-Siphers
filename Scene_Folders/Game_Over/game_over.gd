extends Control

const GAME_SCENE := "res://Scene_Folders/Main_Game/SS_Game.tscn"
const MENU_SCENE := "res://Scene_Folders/Main_Menu/SS_Menu.tscn"

@onready var play_again_button: Button = $PlayAgainButton
@onready var main_menu_button: Button = $MainMenuButton


func _ready() -> void:
	play_again_button.pressed.connect(_on_play_again_pressed)
	main_menu_button.pressed.connect(_on_main_menu_pressed)
	play_again_button.grab_focus()


func _on_play_again_pressed() -> void:
	change_scene(GAME_SCENE)


func _on_main_menu_pressed() -> void:
	change_scene(MENU_SCENE)


func change_scene(scene_path: String) -> void:
	get_tree().paused = false

	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("Unable to load scene: %s" % error_string(error))
