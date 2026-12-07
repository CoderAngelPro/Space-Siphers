extends SceneTree
## Run: godot --headless --path . --script tests/verify_hud.gd --fixed-fps 60 --quit-after 1800

var failures: Array[String] = []
var checks: int = 0
var finished: bool = false


func _initialize() -> void:
	create_timer(15.0).timeout.connect(_on_timeout)
	_run.call_deferred()


func _on_timeout() -> void:
	if not finished:
		push_error("HUD verification timed out before completion")
		quit(1)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)


func _settle() -> void:
	await create_timer(0.3).timeout


func _press_key(key: Key) -> void:
	var press := InputEventKey.new()
	press.keycode = key
	press.physical_keycode = key
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	var release := InputEventKey.new()
	release.keycode = key
	release.physical_keycode = key
	Input.parse_input_event(release)
	await process_frame


func _check_weapon(player: CharacterBody2D, hud: Control, expected_index: int) -> void:
	_check(player.active_weapon_index == expected_index, "Key selects weapon %d" % expected_index)
	var active: Node2D = player.get_active_weapon()
	for child_index in player.weapons.get_child_count():
		var weapon: Node2D = player.weapons.get_child(child_index)
		var selected: bool = child_index == expected_index
		_check(weapon.visible == selected, "Only the selected weapon is visible")
		_check(weapon.can_process() == selected, "Only the selected weapon can process")
	_check(active.weapon_icon != null, "Selected weapon has an assigned icon")
	var displayed: Texture2D = hud.weapon_icon.texture
	if displayed is AtlasTexture:
		_check(displayed.atlas == active.weapon_icon, "HUD displays the selected weapon icon")
	else:
		_check(displayed == active.weapon_icon, "HUD displays the selected weapon icon")
	_check(hud.weapon_icon.tooltip_text.begins_with(active.weapon_name), "HUD identifies the selected weapon")


func _check_screen_bounds(hud: Control) -> void:
	var viewport_size: Vector2 = root.get_visible_rect().size
	_check(is_equal_approx(hud.position.x, 16.0), "HUD stays 16 pixels from the left")
	_check(is_equal_approx(viewport_size.y - hud.get_rect().end.y, 16.0), "HUD stays 16 pixels above the bottom")
	_check(Rect2(Vector2.ZERO, viewport_size).encloses(hud.get_rect()), "HUD stays inside the viewport")


func _run() -> void:
	root.size = Vector2i(1152, 720)
	var game_scene: PackedScene = load("res://Scene_Folders/Main_Game/SS_Game.tscn")
	_check(game_scene != null, "Game scene loads")
	if game_scene == null:
		finished = true
		quit(1)
		return
	var game: Node2D = game_scene.instantiate()
	root.add_child(game)
	current_scene = game
	var player: CharacterBody2D = game.get_node("SS_Player_Node")
	var hud: Control = game.get_node("HUD/Status")
	var camera: Camera2D = player.get_node("Camera2D")
	game.spawn_timer.stop()
	game.grace_timer.stop()
	game.active_wave = false
	game.set_process(false)
	for enemy: Node in get_nodes_in_group("enemies"):
		enemy.free()
	var combat_enemies: Array[CharacterBody2D] = []
	for packed: PackedScene in [game.BASHER_SCENE, game.GOOPY_SCENE, game.SPEED_DEMON_SCENE]:
		var instance := packed.instantiate() as Node2D
		instance.process_mode = Node.PROCESS_MODE_DISABLED
		game.add_child(instance)
		combat_enemies.append(instance if instance is CharacterBody2D else instance.get_node("Speed_Demon_Indv"))
	# Freeze combat actors while leaving the HUD, tweens and input active.
	player.set_physics_process(false)
	for enemy: Node in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
	for weapon: Node in player.weapons.get_children():
		weapon.set_physics_process(false)
	await process_frame
	_check(player.weapons.get_child_count() == 3, "All three existing weapons are available")
	_check(hud.player == player, "HUD connects to the actual player")
	_check(is_equal_approx(hud.health_ratio, 1.0), "HP starts full")
	_check(is_zero_approx(hud.experience_ratio), "EXP starts empty")
	_check_weapon(player, hud, 0)

	# Route real Q/E key events through Godot's input pipeline.
	await _press_key(KEY_Q)
	_check_weapon(player, hud, 2)
	await _press_key(KEY_E)
	_check_weapon(player, hud, 0)
	await _press_key(KEY_E)
	_check_weapon(player, hud, 1)
	await _press_key(KEY_E)
	_check_weapon(player, hud, 2)
	await _press_key(KEY_E)
	_check_weapon(player, hud, 0)
	_check(InputMap.action_has_event("player_weapon_previous", _key_event(KEY_Q)), "Q is bound to previous weapon")
	_check(InputMap.action_has_event("player_weapon_next", _key_event(KEY_E)), "E is bound to next weapon")

	var weapon_scene: PackedScene = load("res://Scene_Folders/Main_Game/SS_Player_Weapon/turret_2d.tscn")
	var selected_before: Node2D = player.get_active_weapon()
	player.add_weapon(weapon_scene)
	_check(player.weapons.get_child_count() == 4, "Weapons can be added dynamically")
	_check(player.get_active_weapon() == selected_before, "Adding a weapon preserves selection")
	_check(not player.weapons.get_child(3).visible, "New inactive weapon starts hidden")
	_check(not player.weapons.get_child(3).can_process(), "New inactive weapon starts disabled")
	player.weapons.get_child(3).free()

	_check_screen_bounds(hud)
	var position_before: Vector2 = hud.get_global_transform_with_canvas().origin
	var camera_before: Vector2 = camera.get_screen_center_position()
	player.global_position += Vector2(1200.0, 800.0)
	camera.force_update_scroll()
	await process_frame
	_check(not camera.get_screen_center_position().is_equal_approx(camera_before), "Camera moves with the player")
	_check(hud.get_global_transform_with_canvas().origin.is_equal_approx(position_before), "Camera movement does not move the HUD")
	for dimensions: Vector2i in [Vector2i(640, 360), Vector2i(1920, 1080), Vector2i(3840, 2160)]:
		root.size = dimensions
		await process_frame
		await process_frame
		_check_screen_bounds(hud)

	player.take_damage(25)
	await _settle()
	_check(player.player_current_health == 75, "Damage changes actual player HP")
	_check(is_equal_approx(hud.health_ratio, 0.75), "HP bar follows damage")
	player.heal(10)
	await _settle()
	_check(player.player_current_health == 85, "Healing restores actual HP")
	_check(is_equal_approx(hud.health_ratio, 0.85), "HP bar follows healing")
	player.heal(1000)
	player.take_damage(-10)
	player.take_damage(0)
	player.heal(-10)
	await _settle()
	_check(player.player_current_health == 100, "Healing clamps and nonpositive damage or healing is ignored")
	_check(is_equal_approx(hud.health_ratio, 1.0), "HP bar remains bounded at full health")

	var goopy_scene_path: String = combat_enemies[1].scene_file_path
	for enemy: CharacterBody2D in combat_enemies:
		var experience_before: int = player.player_experience
		enemy.take_damage(100000)
		enemy.take_damage(100000)
		_check(player.player_experience == experience_before + 10, "Combat death awards 10 EXP exactly once for %s" % enemy.name)
	await _settle()
	_check(is_equal_approx(hud.experience_ratio, 0.3), "EXP bar follows combat rewards")

	var goopy_scene: PackedScene = load(goopy_scene_path)
	if goopy_scene == null:
		_check(false, "Goopy scene loads for sacrifice verification")
	else:
		var sacrificed_goopy: CharacterBody2D = goopy_scene.instantiate()
		game.add_child(sacrificed_goopy)
		sacrificed_goopy.set_physics_process(false)
		sacrificed_goopy._try_attack()
		_check(sacrificed_goopy.is_queued_for_deletion(), "Goopy still sacrifices itself on attack")
		_check(player.player_experience == 30, "Goopy self-sacrifice does not award EXP")
	player.add_experience(-10)
	player.add_experience(0)
	_check(player.player_experience == 30, "Nonpositive EXP is ignored")
	player.add_experience(85)
	await _settle()
	_check(player.player_level == 2 and player.player_experience == 15, "Level-up carries excess EXP")
	_check(is_equal_approx(hud.experience_ratio, 0.15), "EXP bar resets to carried progress after level-up")
	player.add_experience(235)
	await _settle()
	_check(player.player_level == 4 and player.player_experience == 50, "Large rewards can cross multiple levels")
	_check(is_equal_approx(hud.experience_ratio, 0.5), "EXP bar shows the current level's progress")

	var final_weapon: Node2D = player.get_active_weapon()
	player.take_damage(1000)
	_check(not player.is_alive and player.player_current_health == 0, "Lethal damage clamps HP to zero")
	_check(not player.weapons.can_process() and not player.weapons.visible, "Death disables and hides weapons")
	player.cycle_weapons(1)
	player.heal(100)
	player.add_experience(10)
	player.take_damage(10)
	_check(player.get_active_weapon() == final_weapon, "Weapons cannot cycle after death")
	_check(player.player_current_health == 0, "Dead player cannot be healed or take further damage")
	_check(player.player_experience == 50, "Dead player cannot gain EXP")
	await scene_changed
	_check(current_scene.scene_file_path == "res://Scene_Folders/Main_Game/GameOver.tscn", "Death transitions to the dedicated Game Over screen")
	_check(not is_instance_valid(game) and not is_instance_valid(hud), "Game Over frees the old world and HUD")
	var game_over: Node = current_scene
	current_scene = null
	game_over.free()
	finished = true
	print("HUD verification: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)


func _key_event(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	return event
