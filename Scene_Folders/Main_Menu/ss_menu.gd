extends Control

@export_file("*.tscn") var game_scene_path: String = "res://Scene_Folders/Main_Game/SS_Game.tscn"

@onready var play_button: Button = %PlayButton
@onready var settings_button: Button = %SettingsButton
@onready var quit_button: Button = %QuitButton
@onready var settings_window: Control = %SettingsWindow
@onready var fullscreen_toggle: CheckButton = %FullscreenToggle
@onready var difficulty_option: OptionButton = %DifficultyOption
@onready var content: VBoxContainer = %Content
@onready var title_art: TextureRect = %TitleArt
@onready var actions: VBoxContainer = %Actions
@onready var settings_panel: PanelContainer = %SettingsPanel
@onready var done_button: Button = %DoneButton


func _ready() -> void:
	get_viewport().size_changed.connect(_update_layout)
	GameSettings.settings_changed.connect(_sync_settings)
	_update_layout()
	_sync_settings()
	play_button.grab_focus()
	# Keep keyboard and controller focus inside the active screen.
	_set_focus_loop([play_button, settings_button, quit_button])
	_set_focus_loop([fullscreen_toggle, difficulty_option, done_button])


func _update_layout() -> void:
	var viewport_size := get_viewport_rect().size
	var available_width := maxf(viewport_size.x - 48.0, 1.0)
	content.custom_minimum_size.x = minf(620.0, available_width)
	title_art.custom_minimum_size.y = clampf(viewport_size.y * 0.29, 108.0, 240.0)
	actions.custom_minimum_size.x = minf(320.0, available_width)
	var panel_size := Vector2(
		minf(520.0, available_width), minf(552.0, maxf(viewport_size.y - 48.0, 1.0))
	)
	settings_panel.offset_left = -panel_size.x * 0.5
	settings_panel.offset_top = -panel_size.y * 0.5
	settings_panel.offset_right = panel_size.x * 0.5
	settings_panel.offset_bottom = panel_size.y * 0.5
	%MenuScroll.offset_top = 60.0 if viewport_size.y >= 600.0 else 16.0
	%MenuScroll.offset_bottom = -56.0 if viewport_size.y >= 600.0 else -16.0


func _set_focus_loop(controls: Array[Control]) -> void:
	for index in controls.size():
		var control: Control = controls[index]
		var previous: Control = controls[(index - 1 + controls.size()) % controls.size()]
		var next: Control = controls[(index + 1) % controls.size()]
		control.focus_previous = control.get_path_to(previous)
		control.focus_next = control.get_path_to(next)
		control.focus_neighbor_top = control.get_path_to(previous)
		control.focus_neighbor_bottom = control.get_path_to(next)


func _sync_settings() -> void:
	fullscreen_toggle.set_pressed_no_signal(GameSettings.fullscreen)
	difficulty_option.select(GameSettings.difficulty)
	difficulty_option.tooltip_text = "Enemy health x%s\nBasher / Goopy: %d HP\nSpeed Demon: %d HP" % [
		GameSettings.ENEMY_HEALTH_MULTIPLIERS[GameSettings.difficulty],
		GameSettings.get_enemy_max_health(100), GameSettings.get_enemy_max_health(50)
	]


func _on_play_pressed() -> void:
	var error := get_tree().change_scene_to_file(game_scene_path)
	if error != OK:
		push_error("Unable to launch game: %s" % error_string(error))


func _on_settings_pressed() -> void:
	_sync_settings()
	settings_window.show()
	for button: Button in [play_button, settings_button, quit_button]:
		button.focus_mode = Control.FOCUS_NONE
	fullscreen_toggle.grab_focus()


func _on_fullscreen_toggled(enabled: bool) -> void:
	GameSettings.set_fullscreen(enabled)


func _on_difficulty_selected(index: int) -> void:
	GameSettings.set_difficulty(index)


func _on_settings_closed() -> void:
	settings_window.hide()
	for button: Button in [play_button, settings_button, quit_button]:
		button.focus_mode = Control.FOCUS_ALL
	settings_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if settings_window.visible and event.is_action_pressed("ui_cancel"):
		_on_settings_closed()
		get_viewport().set_input_as_handled()


func _on_quit_pressed() -> void:
	get_tree().quit()
