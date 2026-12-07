extends Control


func _ready() -> void:
	%MainMenuButton.grab_focus()


func _on_main_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://Scene_Folders/Main_Menu/SS_Menu.tscn")
