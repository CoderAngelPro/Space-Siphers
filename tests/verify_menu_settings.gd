extends SceneTree
## Run: godot --headless --path . --script tests/verify_menu_settings.gd

var failures: Array[String] = []
var checks: int = 0
const EXPECTED_100_HP: Array[int] = [100, 150, 200]
const EXPECTED_50_HP: Array[int] = [50, 75, 100]


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)


func _settle() -> void:
	for _frame in 5:
		await process_frame


func _run() -> void:
	var settings: Node = root.get_node("GameSettings")
	var original_difficulty: int = settings.difficulty
	var original_fullscreen: bool = settings.fullscreen
	_check(settings.difficulty == 0, "Startup uses Easy without saved settings")
	_check(not settings.fullscreen, "Startup uses windowed mode without saved settings")
	var menu_scene: PackedScene = load("res://Scene_Folders/Main_Menu/SS_Menu.tscn")
	var game_scene: PackedScene = load("res://Scene_Folders/Main_Game/SS_Game.tscn")
	var settings_script: GDScript = load("res://Scene_Folders/Main_Menu/game_settings.gd")
	_check(not settings_script.source_code.contains("ConfigFile") and not settings_script.source_code.contains("user://"), "Settings do not read or write persistent preferences")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1152, 720)
	root.add_child(viewport)
	var menu: Control = menu_scene.instantiate()
	viewport.add_child(menu)
	await _settle()
	_check(not menu.get_node("%SettingsWindow").visible, "Settings start closed")
	_check(menu.get_node("%DifficultyOption").selected == 0, "Initial difficulty control matches the default")
	_check(not menu.get_node("%FullscreenToggle").button_pressed, "Initial fullscreen control matches the default")
	_check(menu.get_node("%DifficultyOption").tooltip_text.contains("Basher / Goopy: 100 HP"), "Initial health preview uses the default multiplier")

	for index in 3:
		menu.get_node("%DifficultyOption").item_selected.emit(index)
		_check(settings.difficulty == index, "Difficulty selection updates the singleton")
		_check(settings.get_enemy_max_health(100) == EXPECTED_100_HP[index], "100 HP enemy scaling")
		_check(settings.get_enemy_max_health(50) == EXPECTED_50_HP[index], "50 HP enemy scaling")
		_check(menu.get_node("%DifficultyOption").tooltip_text.contains("Basher / Goopy: %d HP" % EXPECTED_100_HP[index]), "Health preview uses current multiplier")
		var fresh_settings: Node = settings_script.new()
		root.add_child(fresh_settings)
		_check(fresh_settings.difficulty == 0, "Fresh settings start at Easy without loading previous selections")
		fresh_settings.free()
		var game: Node = game_scene.instantiate()
		game.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(game)
		var enemies: Node = game.get_node("SS_Enemies")
		_check(enemies.get_node("SS_Enemy_Basher").basher_current_health == EXPECTED_100_HP[index], "Spawned Basher HP")
		_check(enemies.get_node("SS_Enemy_Goopy").goopy_current_health == EXPECTED_100_HP[index], "Spawned Goopy HP")
		for speed_demon in enemies.get_node("SS_Enemy_SpeedDemon").get_children():
			_check(speed_demon.speed_demon_current_health == EXPECTED_50_HP[index], "Every spawned Speed Demon receives scaled HP")
		var goopy: Node = enemies.get_node("SS_Enemy_Goopy")
		goopy._try_attack()
		_check(goopy.is_queued_for_deletion(), "Goopy still sacrifices itself when applying slow")
		game.free()

	settings.set_difficulty(-1)
	settings.set_difficulty(3)
	_check(settings.difficulty == 2, "Invalid difficulties are rejected")
	menu.get_node("%FullscreenToggle").toggled.emit(true)
	_check(settings.fullscreen, "Fullscreen toggle updates global settings")
	var fresh_display_settings: Node = settings_script.new()
	root.add_child(fresh_display_settings)
	_check(not fresh_display_settings.fullscreen, "Fresh settings start windowed without loading fullscreen preference")
	fresh_display_settings.free()
	menu.get_node("%FullscreenToggle").toggled.emit(false)
	_check(not settings.fullscreen, "Fullscreen can be turned off")

	for dimensions in [Vector2i(320, 568), Vector2i(640, 360), Vector2i(800, 600), Vector2i(1152, 720), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3840, 2160)]:
		viewport.size = dimensions
		await _settle()
		var bounds := Rect2(Vector2.ZERO, Vector2(dimensions))
		_check(menu.size.is_equal_approx(Vector2(dimensions)), "Root matches viewport at %s" % dimensions)
		_check(menu.get_node("Background").size.is_equal_approx(Vector2(dimensions)), "Background fills viewport at %s" % dimensions)
		var actions: Control = menu.get_node("%Actions")
		_check(actions.global_position.x >= 0 and actions.get_global_rect().end.x <= dimensions.x, "Menu buttons fit horizontally at %s" % dimensions)
		menu.get_node("%SettingsButton").pressed.emit()
		await _settle()
		var panel: Control = menu.get_node("%SettingsPanel")
		_check(bounds.encloses(panel.get_global_rect()), "Settings panel fits %s: %s" % [dimensions, panel.get_global_rect()])
		_check(bounds.encloses(menu.get_node("%DoneButton").get_global_rect()), "Done button stays accessible at %s" % dimensions)
		_check(viewport.gui_get_focus_owner() == menu.get_node("%FullscreenToggle"), "Settings takes focus")
		var options_scroll: ScrollContainer = menu.get_node("%DifficultyOption").get_parent().get_parent()
		_check(options_scroll.get_h_scroll_bar().max_value <= options_scroll.size.x + 1.0, "Settings has no clipped horizontal content at %s" % dimensions)
		var cancel := InputEventAction.new()
		cancel.action = "ui_cancel"
		cancel.pressed = true
		menu._unhandled_input(cancel)
		_check(not menu.get_node("%SettingsWindow").visible, "Escape closes settings")
		_check(viewport.gui_get_focus_owner() == menu.get_node("%SettingsButton"), "Closing settings restores focus")

	menu.free()
	var returned_menu: Control = menu_scene.instantiate()
	viewport.add_child(returned_menu)
	_check(returned_menu.get_node("%DifficultyOption").selected == 2, "Returning to menu preserves difficulty")
	viewport.free()

	settings.set_difficulty(original_difficulty)
	settings.set_fullscreen(original_fullscreen)
	print("Menu/settings verification: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
