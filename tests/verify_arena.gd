extends SceneTree
## Run: godot --headless --path . --script tests/verify_arena.gd

var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	var packed: PackedScene = load("res://Scene_Folders/Main_Game/SS_Game.tscn")
	var game: Node2D = packed.instantiate()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(game)
	var arena: StaticBody2D = game.get_node("Arena")
	# Keep the walls registered while gameplay scripts are disabled by the harness.
	arena.process_mode = Node.PROCESS_MODE_ALWAYS
	var background: TextureRect = arena.get_node("Background")
	var background2: TextureRect = arena.get_node("Background2")
	var bounds := Rect2(-4000, -4000, 8000, 8000)
	var artwork_bounds := background.get_global_rect().merge(background2.get_global_rect())
	_check(background.get_global_rect().has_area(), "The lower background has valid geometry")
	_check(background2.get_global_rect().has_area(), "The upper background has valid geometry")
	_check(is_equal_approx(background.position.x, background2.position.x) and is_equal_approx(background.size.x, background2.size.x) and is_equal_approx(background.position.y, background2.get_rect().end.y), "Both background rectangles meet without a gap at their shared edge")
	_check(background.flip_v and not background2.flip_v, "The mirrored background artwork remains unchanged")
	_check(background.texture.resource_path == "res://Scene_Folders/Main_Game/main_background.png", "Uses the supplied texture")
	_check(background2.texture == background.texture, "Both rectangles share the supplied texture")
	_check(background.mouse_filter == Control.MOUSE_FILTER_IGNORE, "World background ignores UI input")
	_check(arena.find_children("*", "TextureRect", true, false).size() == 2, "Both world background rectangles remain present independently of HUD icons")
	_check(game.find_children("*", "StaticBody2D", true, false).size() == 1, "All four walls share one static body")
	_check(arena.get_shape_owners().size() == 4, "Four wall shapes enclose the arena")
	_check(arena.get_script() == null, "Static walls need no runtime construction script")

	var probe := CharacterBody2D.new()
	probe.collision_layer = 0
	var collision := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 8.0
	collision.shape = shape
	probe.add_child(collision)
	root.add_child(probe)
	await physics_frame
	await physics_frame
	for mask: int in [1, 4, 8]:
		probe.collision_mask = mask
		for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			probe.position = direction * 3968.0
			var hit := probe.move_and_collide(direction * 128.0)
			_check(hit != null and hit.get_collider() == arena, "Mask %d hits the %s wall" % [mask, direction])
			_check(bounds.has_point(probe.position), "The wall keeps mask %d inside" % mask)
		probe.position = Vector2.ZERO
		_check(probe.move_and_collide(Vector2(100, 100)) == null, "The arena interior remains clear for mask %d" % mask)
	probe.free()

	var camera: Camera2D = game.get_node("SS_Player_Node/Camera2D")
	var player: CharacterBody2D = game.get_node("SS_Player_Node")
	_check(camera.enabled and camera.limit_enabled, "The player's camera and limits are enabled")
	_check(root.get_camera_2d() == camera, "The player's camera controls the viewport")
	_check(camera.limit_left == -4000 and camera.limit_right == 4000, "Camera horizontal limits match the map")
	_check(camera.limit_top == -4000 and camera.limit_bottom == 4000, "Camera vertical limits match the map")
	var camera_bounds := Rect2(camera.limit_left, camera.limit_top, camera.limit_right - camera.limit_left, camera.limit_bottom - camera.limit_top)
	_check(camera_bounds.encloses(artwork_bounds), "Camera limits include the union of both background rectangles")
	for target: Vector2 in [Vector2(0, -2800), Vector2(0, 2800), Vector2(2400, 0)]:
		player.global_position = target
		camera.force_update_scroll()
		await process_frame
		var viewport_center := root.get_visible_rect().size * 0.5
		var player_on_screen := root.get_canvas_transform() * player.global_position
		_check(camera.get_screen_center_position().is_equal_approx(target), "Camera follows the player at %s, including beyond the artwork" % target)
		_check(player_on_screen.is_equal_approx(viewport_center), "Viewport tracks the player's movement at %s" % target)
	for corner: Vector2 in [Vector2(-4000, -4000), Vector2(4000, -4000), Vector2(-4000, 4000), Vector2(4000, 4000)]:
		player.global_position = corner
		camera.force_update_scroll()
		var view_size := root.get_visible_rect().size / camera.zoom
		var view := Rect2(camera.get_screen_center_position() - view_size * 0.5, view_size)
		_check(bounds.encloses(view), "Camera view stays within the 8K arena at %s" % corner)
	game.free()
	print("Arena verification: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
