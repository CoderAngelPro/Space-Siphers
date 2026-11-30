extends SceneTree
## Run: godot --headless --path . --script tests/verify_enemy_indicators.gd --fixed-fps 60 --quit-after 3600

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
			_check(not controller.marker_positions.has(id), context + ": visible or hidden enemies have no marker")
			continue
		_check(controller.marker_positions.has(id), context + ": every offscreen enemy has a marker")
		if not controller.marker_positions.has(id):
			continue
		var center: Vector2 = controller.marker_positions[id]
		var target: Vector2 = inverse * _sprite_bounds(enemy).get_center()
		var bounds: Rect2 = controller._marker_bounds(center, target)
		var icon: TextureRect = controller.indicators[id]
		_check(icon.visible and icon.mouse_filter == Control.MOUSE_FILTER_IGNORE, context + ": marker is visible and ignores input")
		_check(icon.get_rect().get_center().is_equal_approx(center), context + ": marker image follows its panel")
		_check(view.encloses(bounds), context + ": complete panel and arrow fit the viewport")
		_check(not bounds.intersects(status_bounds), context + ": marker avoids the status HUD")
		_check(controller.marker_directions[id].is_equal_approx((target - center).normalized()), context + ": shifted arrow points toward its actual enemy")
		for previous in occupied:
			_check(not bounds.intersects(previous), context + ": marker panels and arrows do not overlap")
		occupied.append(bounds)
		var template: TextureRect = controller.templates[enemy.get_script().resource_path]
		_check(icon.texture is AtlasTexture and icon.texture.atlas == template.texture, context + ": marker uses the correct supplied enemy image")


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
	_check(_enemies().size() == 5, "All five existing enemies participate")
	_check(controller.templates.size() == 3, "All three user-supplied templates are registered")
	for template: TextureRect in controller.templates.values():
		_check(not template.visible, "Source templates stay hidden")
	_all_visible()
	_check(controller.marker_positions.is_empty(), "Onscreen enemies have no offscreen indicators")

	var enemy: Node2D = _enemies()[0]
	var view := root.get_visible_rect()
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_all_visible()
		_place(enemy, view.get_center() + direction * view.size * 3.0)
		controller.refresh_indicators()
		_check(controller.marker_positions.size() == 1, "One marker appears toward %s" % direction)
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
		_check(not controller.marker_positions.has(enemy.get_instance_id()), "A partially visible enemy has no redundant marker")

	_all_offscreen()
	_check(controller.marker_positions.size() == 5, "All five collinear offscreen enemies receive separate markers")
	var speed_demons := 0
	for candidate in _enemies():
		if candidate.get_script().resource_path.ends_with("ss_enemy_speed_demon.gd") and controller.marker_positions.has(candidate.get_instance_id()):
			speed_demons += 1
	_check(speed_demons == 3, "Every Speed Demon instance has its own marker")
	_check_layout("Collinear enemies")
	var previous_positions: Dictionary = controller.marker_positions.duplicate()
	controller.refresh_indicators()
	_check(controller.marker_positions == previous_positions, "Repeated refresh keeps crowded markers stable")

	player.take_damage(80)
	await create_timer(0.3).timeout
	_all_visible()
	_place(enemy, Vector2(view.get_center().x, -1000))
	controller.refresh_indicators()
	var warning: AnimatedSprite2D = game.get_node("HUD/LowHealthWarning")
	_check(warning.visible, "Low-health warning is visible for avoidance verification")
	var warning_texture: Texture2D = warning.sprite_frames.get_frame_texture(warning.animation, warning.frame)
	var warning_bounds: Rect2 = warning.get_global_transform_with_canvas() * Rect2(-warning_texture.get_size() * 0.5, warning_texture.get_size())
	var marker_center: Vector2 = controller.marker_positions[enemy.get_instance_id()]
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
		_check(controller.marker_positions.size() == 5, "All five markers fit viewport %s" % dimensions)
		_check_layout("Viewport %s" % dimensions)
	root.size = Vector2i(1152, 720)
	await _settle()
	_all_offscreen()

	enemy.hide()
	controller.refresh_indicators()
	_check(not controller.marker_positions.has(enemy.get_instance_id()), "Hidden enemies have no marker")
	enemy.show()
	controller.refresh_indicators()
	_check(controller.marker_positions.has(enemy.get_instance_id()), "Visible offscreen enemies regain their marker")
	_place(enemy, root.get_visible_rect().get_center())
	controller.refresh_indicators()
	_check(not controller.marker_positions.has(enemy.get_instance_id()) and not controller.indicators[enemy.get_instance_id()].visible, "Screen reentry hides a cached marker")

	var packed_enemy: PackedScene = load("res://Scene_Folders/Main_Game/SS_Enemies_Types/SS_Enemy_Basher.tscn")
	var spawned: CharacterBody2D = packed_enemy.instantiate()
	game.get_node("SS_Enemies").add_child(spawned)
	spawned.set_physics_process(false)
	_place(spawned, Vector2(-1000, -1000))
	controller.refresh_indicators()
	var spawned_id := spawned.get_instance_id()
	_check(controller.marker_positions.has(spawned_id), "A dynamically spawned enemy receives a marker")
	var spawned_icon: TextureRect = controller.indicators[spawned_id]
	spawned.queue_free()
	controller.refresh_indicators()
	_check(not controller.indicators.has(spawned_id) and not controller.marker_positions.has(spawned_id), "Queued enemies are removed immediately")
	await process_frame
	_check(not is_instance_valid(spawned_icon), "Removed markers are freed")
	controller.refresh_indicators()
	_check_layout("After enemy removal")

	player.take_damage(1000)
	controller.refresh_indicators()
	_check(controller.marker_positions.is_empty() and controller.marker_directions.is_empty(), "Player death hides all indicator panels and arrows")
	for icon: TextureRect in controller.indicators.values():
		_check(not icon.visible, "Player death hides cached indicator images")
	var old_controller: Control = controller
	game._unhandled_input(_cancel_event())
	await scene_changed
	_check(not is_instance_valid(old_controller), "Returning to the menu frees the old indicator controller")
	current_scene._on_play_pressed()
	await scene_changed
	game = current_scene
	player = game.get_node("SS_Player_Node")
	camera = player.get_node("Camera2D")
	controller = game.get_node("HUD/EnemyIndicators")
	_freeze_combat()
	await _settle()
	_check(controller.templates.size() == 3 and _enemies().size() == 5, "Scene reentry creates a fresh controller and enemy set")
	_all_offscreen()
	_check(controller.marker_positions.size() == 5, "Indicators work after returning to gameplay")
	_check_layout("Scene reentry")
	current_scene = null
	game.free()
	finished = true
	print("Enemy indicators verification: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _cancel_event() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	return event
