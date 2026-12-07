extends SceneTree
## Run: godot --headless --path . --script tests/verify_pixel_ui.gd --fixed-fps 60 --quit-after 1800

const NEBULATCH := "res://ImageLibrary/Asset_Packs/Nebulatch_Lite/png/"
const SHMUP_UI := "res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/"
var failures: Array[String] = []
var checks: int = 0
var finished: bool = false


func _initialize() -> void:
	create_timer(15.0).timeout.connect(_on_timeout)
	_run.call_deferred()


func _on_timeout() -> void:
	if not finished:
		push_error("Pixel UI verification timed out")
		quit(1)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)


func _settle() -> void:
	await create_timer(0.3).timeout


func _check_bar(bar: TextureProgressBar, fill_name: String) -> void:
	_check(bar.texture_progress.resource_path == SHMUP_UI + fill_name, "Bar uses the correct Shmup fill")
	_check(bar.texture_under.resource_path == SHMUP_UI + "bar_frame_medium.png", "Bar uses the Shmup frame")
	_check(bar.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Pixel bar uses nearest filtering")
	_check(bar.min_value == 0.0 and bar.max_value == 100.0, "Bar uses percentage values")
	if bar.texture_over != null:
		var overlay: Image = bar.texture_over.get_image()
		var center: Color = overlay.get_pixel(floori(overlay.get_width() * 0.5), floori(overlay.get_height() * 0.5))
		_check(center.a < 0.01, "Bar overlay leaves progress visible through its center")
	var frame: NinePatchRect = bar.get_node_or_null("Frame") as NinePatchRect
	_check(frame != null and not frame.draw_center and frame.texture.resource_path == SHMUP_UI + "bar_frame_medium.png", "Bar frame preserves its border without covering the progress fill")


func _run() -> void:
	var menu_scene: PackedScene = load("res://Scene_Folders/Main_Menu/SS_Menu.tscn")
	var menu_viewport := SubViewport.new()
	menu_viewport.size = Vector2i(320, 568)
	root.add_child(menu_viewport)
	var menu: Control = menu_scene.instantiate()
	menu_viewport.add_child(menu)
	await process_frame
	var controls: Array[Control] = [
		menu.get_node("%PlayButton"), menu.get_node("%SettingsButton"),
		menu.get_node("%QuitButton"), menu.get_node("%DoneButton"),
		menu.get_node("%DifficultyOption")
	]
	var states: Array[String] = ["normal", "hover", "pressed", "disabled"]
	for control: Control in controls:
		for state: String in states:
			var style: StyleBox = control.get_theme_stylebox(state)
			_check(style is StyleBoxTexture and style.texture.resource_path == NEBULATCH + "2x/button_medium_" + state + ".png", "Menu control %s uses pixel %s state" % [control.name, state])
	var panel_style: StyleBox = menu.get_node("%SettingsPanel").get_theme_stylebox("panel")
	_check(panel_style is StyleBoxTexture and panel_style.texture.resource_path == NEBULATCH + "4x/panel_window.png", "Settings use the Nebulatch window")
	_check(menu.get_node("%DifficultyOption").get_popup().get_theme_stylebox("panel") is StyleBoxTexture, "Difficulty popup uses a textured panel")
	_check(menu.get_node("%PlayButton").get_theme_stylebox("focus") is StyleBoxFlat, "Keyboard focus outline remains available")
	_check(menu.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Menu pixel textures use nearest filtering")
	for dimensions: Vector2i in [Vector2i(320, 568), Vector2i(640, 360)]:
		menu_viewport.size = dimensions
		await process_frame
		await process_frame
		menu._on_settings_pressed()
		await process_frame
		var bounds := Rect2(Vector2.ZERO, Vector2(dimensions))
		_check(bounds.encloses(menu.get_node("%SettingsPanel").get_global_rect()), "Pixel settings fit %s" % dimensions)
		_check(bounds.encloses(menu.get_node("%DoneButton").get_global_rect()), "Done remains accessible at %s" % dimensions)
		menu._on_settings_closed()
	menu_viewport.free()

	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1152, 720)
	var game_scene: PackedScene = load("res://Scene_Folders/Main_Game/SS_Game.tscn")
	var game: Node2D = game_scene.instantiate()
	root.add_child(game)
	current_scene = game
	var player: CharacterBody2D = game.get_node("SS_Player_Node")
	var hud: Control = game.get_node("HUD/Status")
	var hp_bar: TextureProgressBar = hud.get_node("HealthBar")
	var exp_bar: TextureProgressBar = hud.get_node("ExperienceBar")
	var warning: AnimatedSprite2D = game.get_node("HUD/LowHealthWarning")
	var reticle: Sprite2D = game.get_node("TargetReticle")
	game.spawn_timer.stop()
	game.grace_timer.stop()
	game.active_wave = false
	game.set_process(false)
	for enemy: Node in get_nodes_in_group("enemies"):
		enemy.free()
	for packed: PackedScene in [game.BASHER_SCENE, game.GOOPY_SCENE]:
		var instance := packed.instantiate() as Node2D
		instance.process_mode = Node.PROCESS_MODE_DISABLED
		game.add_child(instance)
	player.set_physics_process(false)
	for weapon: Node in player.weapons.get_children():
		weapon.set_physics_process(false)
	var enemies: Array[Node] = get_nodes_in_group("enemies")
	for index in enemies.size():
		var enemy: Node2D = enemies[index]
		enemy.set_physics_process(false)
		enemy.global_position = player.global_position + Vector2(3000 + index * 100, 0)
	await _settle()
	_check_bar(hp_bar, "bar_fill_health.png")
	_check_bar(exp_bar, "bar_fill_energy.png")
	_check(is_equal_approx(hp_bar.value, 100.0) and is_zero_approx(exp_bar.value), "HP starts full and EXP empty")
	_check(not warning.visible and not reticle.visible, "Healthy player with no target has no warning or reticle")
	_check(warning.sprite_frames.get_frame_count("default") == 4, "Warning uses all four supplied frames")

	player.take_damage(80)
	player.add_experience(35)
	await _settle()
	_check(is_equal_approx(hp_bar.value, 20.0), "Native HP bar follows actual damage")
	_check(is_equal_approx(exp_bar.value, 35.0), "Native EXP bar follows earned progress")
	_check(warning.visible and warning.is_playing(), "Low-health warning appears and animates at 20 HP")
	player.heal(30)
	await _settle()
	_check(is_equal_approx(hp_bar.value, 50.0), "Native HP bar follows healing")
	_check(not warning.visible and not warning.is_playing(), "Healing hides and stops the warning")

	var target: Node2D = enemies[0]
	target.global_position = player.global_position + Vector2(150, 30)
	await _settle()
	_check(player.get_active_weapon().find_nearest_enemy() == target, "Test target is selected by the actual weapon")
	_check(reticle.visible and reticle.global_position.is_equal_approx(target.global_position), "Reticle marks the actual auto-aim target")
	target.global_position += Vector2(70, 40)
	await _settle()
	_check(reticle.global_position.is_equal_approx(target.global_position), "Reticle follows a moving target")
	target.global_position = player.global_position + Vector2(2000, 0)
	await _settle()
	_check(not reticle.visible, "Reticle hides when targets leave weapon range")
	target.global_position = player.global_position + Vector2(100, 0)
	await _settle()
	target.queue_free()
	await _settle()
	_check(not reticle.visible, "Queued or freed targets do not leave a stale reticle")

	root.size = Vector2i(320, 568)
	await process_frame
	await process_frame
	var screen_size: Vector2 = root.get_visible_rect().size
	_check(screen_size.is_equal_approx(Vector2(320, 568)), "Small viewport is tested at its actual logical dimensions")
	_check(Rect2(Vector2.ZERO, screen_size).encloses(hud.get_rect()), "Pixel HUD fits a 320-pixel viewport")
	_check(hud.get_global_rect().encloses(hp_bar.get_global_rect()) and hud.get_global_rect().encloses(exp_bar.get_global_rect()), "Both textured bars fit inside the HUD")
	_check(is_equal_approx(hud.position.x, 16.0) and is_equal_approx(screen_size.y - hud.get_rect().end.y, 16.0), "HUD remains anchored at bottom left")
	var final_target: Node2D = enemies[1]
	final_target.global_position = player.global_position + Vector2(100, 0)
	await _settle()
	_check(reticle.visible, "Reticle can reacquire another valid enemy")
	player.take_damage(1000)
	_check(player.player_current_health == 0 and not player.is_alive, "Lethal damage reaches zero HP before leaving gameplay")
	await scene_changed
	_check(current_scene.scene_file_path == "res://Scene_Folders/Main_Game/GameOver.tscn", "Death opens the standalone Game Over scene")
	_check(not is_instance_valid(hp_bar) and not is_instance_valid(warning) and not is_instance_valid(reticle), "Game Over removes the previous HUD, warning and reticle")
	var game_over: Node = current_scene
	current_scene = null
	game_over.free()
	finished = true
	print("Pixel UI verification: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
