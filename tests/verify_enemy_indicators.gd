extends SceneTree
## Run: godot --headless --path . --script tests/verify_enemy_indicators.gd --fixed-fps 60 --quit-after 3600

const FIXTURE_ENEMY_COUNT: int = 7
const FIXTURE_TYPE_COUNT: int = 5
const GAME_OVER_SCENE: String = "res://Scene_Folders/Main_Game/GameOver.tscn"
const INDICATOR_IMAGES: Dictionary[String, String] = {
	"ss_enemy_basher.gd": "Basher_Indicator.png",
	"ss_enemy_goopy.gd": "Goopy_Indicator.png",
	"ss_enemy_speed_demon.gd": "SpeedDemon_Indicator.png",
	"ss_enemy_ranger.gd": "Ranger_Indicator.png",
	"ss_enemy_mothership.gd": "SpaceCarrier_Indicator.png"
}

var checks: int = 0
var failures: int = 0
var finished: bool = false
var game: Node2D
var player: CharacterBody2D
var camera: Camera2D
var controller: Control


func _initialize() -> void:
	create_timer(30.0).timeout.connect(_on_timeout)
	_run.call_deferred()


func _on_timeout() -> void:
	if not finished:
		push_error("Enemy indicator verification timed out")
		quit(1)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _enemies() -> Array[Node2D]:
	var result: Array[Node2D] = []
	for enemy: Node in get_nodes_in_group("enemies"):
		if enemy is Node2D and not enemy.is_queued_for_deletion():
			result.append(enemy)
	return result


func _freeze_combat() -> void:
	# Keep this indicator fixture independent of live wave timing and random spawns.
	game.spawn_timer.stop()
	game.grace_timer.stop()
	game.active_wave = false
	game.set_process(false)
	for enemy in _enemies():
		enemy.free()
	for packed: PackedScene in game.ENEMY_SCENES:
		var instance := packed.instantiate() as Node2D
		instance.process_mode = Node.PROCESS_MODE_DISABLED
		game.add_child(instance)
	player.set_physics_process(false)
	for weapon: Node in player.weapons.get_children():
		weapon.set_physics_process(false)
	for enemy in _enemies():
		enemy.set_physics_process(false)
	controller.set_process(false)


func _sprite_bounds(enemy: Node2D) -> Rect2:
	var sprite: Sprite2D = enemy.get_node("Sprite2D")
	return sprite.get_global_transform_with_canvas() * sprite.get_rect()


func _place(enemy: Node2D, screen_position: Vector2) -> void:
	var inverse := root.get_canvas_transform().affine_inverse()
	enemy.global_position += inverse * screen_position - inverse * _sprite_bounds(enemy).get_center()


func _all_visible() -> void:
	var center := root.get_visible_rect().get_center()
	for enemy in _enemies():
		_place(enemy, center)
	controller.refresh_indicators()


func _all_offscreen() -> void:
	var view := root.get_visible_rect()
	var enemies := _enemies()
	for index in enemies.size():
		_place(enemies[index], Vector2(view.end.x + 500.0 + index * 200.0, view.get_center().y))
	controller.refresh_indicators()


func _check_layout(context: String) -> void:
	var inverse := controller.get_global_transform_with_canvas().affine_inverse()
	var view: Rect2 = inverse * root.get_visible_rect()
	var status: Control = game.get_node("HUD/Status")
	var status_bounds: Rect2 = (inverse * status.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, status.size)
	var occupied: Array[Rect2] = []
	for enemy in _enemies():
		var id := enemy.get_instance_id()
		var onscreen := root.get_visible_rect().intersects(_sprite_bounds(enemy))
		if onscreen or not enemy.is_visible_in_tree():
			_check(not controller.markers.has(id), context + ": visible or hidden enemies have no marker")
			continue
		_check(controller.markers.has(id), context + ": every offscreen enemy has a marker")
		if not controller.markers.has(id):
			continue
		var center: Vector2 = controller.markers[id].center
		var target: Vector2 = inverse * _sprite_bounds(enemy).get_center()
		var bounds: Rect2 = controller._marker_bounds(center, target)
		var marker = controller.markers[id]
		_check(controller.mouse_filter == Control.MOUSE_FILTER_IGNORE, context + ": drawn markers do not block input")
		_check(controller.get_child_count() == 0, context + ": markers use drawing without child controls")
		_check(view.encloses(bounds), context + ": complete panel and arrow fit the viewport")
		_check(not bounds.intersects(status_bounds), context + ": marker avoids the status HUD")
		_check(controller.markers[id].direction.is_equal_approx((target - center).normalized()), context + ": shifted arrow points toward its actual enemy")
		for previous in occupied:
			_check(not bounds.intersects(previous), context + ": marker panels and arrows do not overlap")
		occupied.append(bounds)
		var texture: Texture2D = controller.indicator_textures[enemy.get_script()]
		_check(marker.texture == texture and texture.resource_path.begins_with("res://ImageLibrary/Enemy_Indicators/"), context + ": marker uses its assigned dedicated indicator image")


func _settle() -> void:
	for frame in 4:
		await process_frame
	camera.force_update_scroll()
	controller.refresh_indicators()


func _run() -> void:
	root.content_scale_size = Vector2i.ZERO
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1152, 720)
	change_scene_to_file("res://Scene_Folders/Main_Game/SS_Game.tscn")
	await scene_changed
	game = current_scene
	player = game.get_node("SS_Player_Node")
	camera = player.get_node("Camera2D")
	controller = game.get_node("HUD/EnemyIndicators")
	_freeze_combat()
	player.global_position = Vector2.ZERO
	camera.force_update_scroll()
	await _settle()
	_check(_enemies().size() == FIXTURE_ENEMY_COUNT, "Every enemy type and all three Speed Demons participate")
	_check(controller.indicator_textures.size() == FIXTURE_TYPE_COUNT, "All five enemy types have Inspector texture assignments")
	for script: Script in controller.indicator_textures:
		var texture: Texture2D = controller.indicator_textures[script]
		_check(texture.resource_path == "res://ImageLibrary/Enemy_Indicators/" + INDICATOR_IMAGES.get(script.resource_path.get_file(), "missing"), "Each enemy type uses its matching supplied badge")
	_check(controller.get_child_count() == 0, "The indicator controller needs no child nodes")
	_all_visible()
	_check(controller.markers.is_empty(), "Onscreen enemies have no offscreen indicators")

	var enemy: Node2D = _enemies()[0]
	var view := root.get_visible_rect()
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_all_visible()
		_place(enemy, view.get_center() + direction * view.size * 3.0)
		controller.refresh_indicators()
		_check(controller.markers.size() == 1, "One marker appears toward %s" % direction)
		_check_layout("Direction %s" % direction)

	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_all_visible()
		var extent := _sprite_bounds(enemy).size * 0.25
		var position := view.get_center()
		if direction.x != 0.0:
			position.x = -extent.x if direction.x < 0.0 else view.end.x + extent.x
		else:
			position.y = -extent.y if direction.y < 0.0 else view.end.y + extent.y
		_place(enemy, position)
		controller.refresh_indicators()
		_check(view.intersects(_sprite_bounds(enemy)), "Partial visibility setup intersects the screen")
		_check(not controller.markers.has(enemy.get_instance_id()), "A partially visible enemy has no redundant marker")

	_all_offscreen()
	_check(controller.markers.size() == FIXTURE_ENEMY_COUNT, "All seven collinear offscreen enemies receive separate markers")
	var speed_demons := 0
	for candidate in _enemies():
		if candidate.get_script().resource_path.ends_with("ss_enemy_speed_demon.gd") and controller.markers.has(candidate.get_instance_id()):
			speed_demons += 1
	_check(speed_demons == 3, "Every Speed Demon instance has its own marker")
	_check_layout("Collinear enemies")
	var previous_positions: Dictionary[int, Vector2] = {}
	for id: int in controller.markers:
		previous_positions[id] = controller.markers[id].center
	controller.refresh_indicators()
	var stable: bool = controller.markers.size() == previous_positions.size()
	for id: int in previous_positions:
		stable = stable and controller.markers.has(id) and controller.markers[id].center.is_equal_approx(previous_positions[id])
	_check(stable, "Repeated refresh keeps crowded markers stable")

	player.take_damage(80)
	await create_timer(0.3).timeout
	_all_visible()
	_place(enemy, Vector2(view.get_center().x, -1000))
	controller.refresh_indicators()
	var warning: AnimatedSprite2D = game.get_node("HUD/LowHealthWarning")
	_check(warning.visible, "Low-health warning is visible for avoidance verification")
	var warning_texture: Texture2D = warning.sprite_frames.get_frame_texture(warning.animation, warning.frame)
	var warning_bounds: Rect2 = warning.get_global_transform_with_canvas() * Rect2(-warning_texture.get_size() * 0.5, warning_texture.get_size())
	var marker_center: Vector2 = controller.markers[enemy.get_instance_id()].center
	var marker_bounds: Rect2 = controller._marker_bounds(marker_center, _sprite_bounds(enemy).get_center())
	_check(not marker_bounds.intersects(warning_bounds), "Indicators avoid the visible low-health warning")
	player.heal(100)
	await create_timer(0.3).timeout

	_all_offscreen()
	player.global_position = Vector2(1700, 900)
	camera.force_update_scroll()
	controller.refresh_indicators()
	_check_layout("Camera pan")
	player.global_position = Vector2(3900, 3900)
	for zoom_value: float in [0.25, 0.5, 1.0, 1.5]:
		camera.zoom = Vector2.ONE * zoom_value
		camera.force_update_scroll()
		controller.refresh_indicators()
		_check_layout("Camera clamp and zoom %s" % zoom_value)
	camera.zoom = Vector2(0.5, 0.5)
	player.global_position = Vector2.ZERO
	for dimensions: Vector2i in [Vector2i(320, 568), Vector2i(640, 360), Vector2i(3840, 2160)]:
		root.size = dimensions
		await _settle()
		_check(root.get_visible_rect().size.is_equal_approx(Vector2(dimensions)), "Resize uses actual logical dimensions")
		_all_offscreen()
		_check(controller.markers.size() == FIXTURE_ENEMY_COUNT, "All seven markers fit viewport %s" % dimensions)
		_check_layout("Viewport %s" % dimensions)
	root.size = Vector2i(1152, 720)
	await _settle()
	_all_offscreen()

	enemy.hide()
	controller.refresh_indicators()
	_check(not controller.markers.has(enemy.get_instance_id()), "Hidden enemies have no marker")
	enemy.show()
	controller.refresh_indicators()
	_check(controller.markers.has(enemy.get_instance_id()), "Visible offscreen enemies regain their marker")
	_place(enemy, root.get_visible_rect().get_center())
	controller.refresh_indicators()
	_check(not controller.markers.has(enemy.get_instance_id()), "Screen reentry removes its marker")

	var packed_enemy: PackedScene = game.BASHER_SCENE
	var spawned: CharacterBody2D = packed_enemy.instantiate()
	game.add_child(spawned)
	spawned.set_physics_process(false)
	_place(spawned, Vector2(-1000, -1000))
	controller.refresh_indicators()
	var spawned_id := spawned.get_instance_id()
	_check(controller.markers.has(spawned_id), "A dynamically spawned enemy receives a marker")
	var spawned_marker: WeakRef = weakref(controller.markers[spawned_id])
	spawned.queue_free()
	controller.refresh_indicators()
	_check(not controller.markers.has(spawned_id), "Queued enemies are removed immediately")
	await process_frame
	_check(spawned_marker.get_ref() == null, "Removed marker data is released")
	controller.refresh_indicators()
	_check_layout("After enemy removal")

	var settings: Node = root.get_node("GameSettings")
	var original_difficulty: int = settings.difficulty
	settings.set_difficulty(2)
	player.add_experience(135)
	player.cycle_weapons(1)
	var death_transitions: Array[int] = [0]
	var record_transition := func() -> void: death_transitions[0] += 1
	scene_changed.connect(record_transition)
	player.take_damage(1000)
	player.take_damage(1000)
	player.heal(100)
	controller.refresh_indicators()
	_check(controller.markers.is_empty(), "Player death removes all indicator badges and arrows")
	_check(controller.get_child_count() == 0, "Player death leaves no marker nodes to clean up")
	var old_controller: Control = controller
	var old_player: CharacterBody2D = player
	await scene_changed
	scene_changed.disconnect(record_transition)
	_check(death_transitions[0] == 1, "Repeated lethal damage triggers one scene transition")
	_check(current_scene.scene_file_path == GAME_OVER_SCENE, "Lethal damage opens the dedicated Game Over scene")
	_check(not is_instance_valid(old_controller) and not is_instance_valid(old_player), "Game Over frees the previous player and HUD")
	_check(get_nodes_in_group("enemies").is_empty(), "No enemies remain active behind Game Over")
	var main_menu_button := _game_over_button()
	for dimensions: Vector2i in [Vector2i(320, 568), Vector2i(640, 360), Vector2i(1920, 1080), Vector2i(3840, 2160)]:
		root.size = dimensions
		await process_frame
		await process_frame
		var screen: Control = current_scene
		var viewport := root.get_visible_rect()
		var screen_rect: Rect2 = screen.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, screen.size)
		var button_rect: Rect2 = main_menu_button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, main_menu_button.size)
		_check(screen_rect.is_equal_approx(viewport), "Game Over fills the viewport independently of the old camera at %s" % dimensions)
		_check(viewport.encloses(button_rect), "The sole Main Menu button fits %s" % dimensions)
	main_menu_button.pressed.emit()
	await scene_changed
	_check(current_scene.scene_file_path == "res://Scene_Folders/Main_Menu/SS_Menu.tscn", "Main Menu button returns to the actual menu")
	_check(settings.difficulty == 2, "Returning from Game Over preserves session settings")
	root.size = Vector2i(1152, 720)
	current_scene.get_node("%PlayButton").pressed.emit()
	await scene_changed
	game = current_scene
	player = game.get_node("SS_Player_Node")
	camera = player.get_node("Camera2D")
	controller = game.get_node("HUD/EnemyIndicators")
	_check(player.is_alive and player.player_current_health == player.player_max_health, "Replay starts with a new player at full health")
	_check(player.player_experience == 0 and player.player_level == 1, "Replay resets experience and level")
	_check(player.active_weapon_index == 0, "Replay starts with the default weapon")
	_check(game.current_wave == 1 and game.active_wave, "Replay starts a fresh first wave")
	_freeze_combat()
	await _settle()
	_check(controller.indicator_textures.size() == FIXTURE_TYPE_COUNT and _enemies().size() == FIXTURE_ENEMY_COUNT, "Scene reentry creates a fresh controller and enemy set")
	_all_offscreen()
	_check(controller.markers.size() == FIXTURE_ENEMY_COUNT, "Indicators work after returning to gameplay")
	_check_layout("Scene reentry")
	change_scene_to_file(GAME_OVER_SCENE)
	await scene_changed
	_check(current_scene.scene_file_path == GAME_OVER_SCENE and get_nodes_in_group("enemies").is_empty(), "Game Over also loads directly as a standalone scene")
	_game_over_button().pressed.emit()
	await scene_changed
	_check(current_scene.scene_file_path == "res://Scene_Folders/Main_Menu/SS_Menu.tscn", "Standalone Game Over also returns to Main Menu")
	settings.set_difficulty(original_difficulty)
	var final_menu: Node = current_scene
	current_scene = null
	final_menu.free()
	finished = true
	print("Enemy indicators verification: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _game_over_button() -> Button:
	var button: Button = current_scene.get_node("%MainMenuButton")
	_check(current_scene.find_children("*", "BaseButton", true, false).size() == 1, "Game Over has exactly one button")
	_check(button.text.strip_edges().to_lower() == "main menu" and not button.disabled, "Game Over exposes the enabled Main Menu action")
	_check(root.gui_get_focus_owner() == button, "Main Menu receives keyboard focus")
	return button
