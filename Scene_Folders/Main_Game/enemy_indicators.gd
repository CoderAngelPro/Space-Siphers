extends Control

const ICON_SIZE := Vector2(40, 40)
const EDGE_MARGIN: float = 48.0
const PACKING_STEP: float = 8.0
const FRAME_TEXTURE: Texture2D = preload("res://ImageLibrary/Asset_Packs/Nebulatch_Lite/png/1x/panel_hud.png")

@onready var player: CharacterBody2D = get_node("/root/Game_Scene/SS_Player_Node")
@onready var status: Control = get_node("../Status")
@onready var warning: AnimatedSprite2D = get_node("../LowHealthWarning")
var templates: Dictionary[String, TextureRect] = {}
var textures: Dictionary[String, Texture2D] = {}
var indicators: Dictionary[int, TextureRect] = {}
var marker_positions: Dictionary[int, Vector2] = {}
var marker_directions: Dictionary[int, Vector2] = {}
var frame_style := StyleBoxTexture.new()
var arrow_shape := PackedVector2Array([
	Vector2(11, 0), Vector2(-3, -8), Vector2(-3, -4), Vector2(-11, -4),
	Vector2(-11, 4), Vector2(-3, 4), Vector2(-3, 8)
])


func _ready() -> void:
	frame_style.texture = FRAME_TEXTURE
	frame_style.set_texture_margin_all(12.0)
	for child in get_children():
		if child is TextureRect and child.has_meta("enemy_script"):
			var path: String = child.get_meta("enemy_script")
			templates[path] = child
			child.hide()
			var crop := AtlasTexture.new()
			crop.atlas = child.texture
			crop.region = child.texture.get_image().get_used_rect()
			crop.filter_clip = true
			textures[path] = crop

func _process(_delta: float) -> void:
	refresh_indicators()

func refresh_indicators() -> void:
	marker_positions.clear()
	marker_directions.clear()
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var view: Rect2 = inverse * get_viewport_rect()
	var edge := view.grow(-EDGE_MARGIN)
	var seen: Dictionary[int, bool] = {}
	var occupied: Array[Rect2] = []
	var blockers := _hud_bounds(inverse)
	var enemies := get_tree().get_nodes_in_group("enemies")
	# Stable ordering keeps crowded indicators from trading places between frames.
	enemies.sort_custom(func(a: Node, b: Node) -> bool: return a.get_instance_id() < b.get_instance_id())
	for enemy in enemies:
		if not is_instance_valid(enemy) or not enemy is Node2D or enemy.is_queued_for_deletion():
			continue
		var id := enemy.get_instance_id()
		seen[id] = true
		var sprite := enemy.get_node_or_null("Sprite2D") as Sprite2D
		var script := enemy.get_script() as Script
		if sprite == null or script == null or not templates.has(script.resource_path):
			if indicators.has(id):
				indicators[id].hide()
			continue
		var bounds: Rect2 = (inverse * sprite.get_global_transform_with_canvas()) * sprite.get_rect()
		if not is_instance_valid(player) or not player.is_alive or not edge.has_area() or not enemy.is_visible_in_tree() or view.intersects(bounds):
			if indicators.has(id):
				indicators[id].hide()
			continue
		var target := bounds.get_center()
		var direction := target - view.get_center()
		var half := edge.size * 0.5
		var factor := maxf(absf(direction.x) / half.x, absf(direction.y) / half.y)
		var ideal := edge.get_center() + direction / maxf(factor, 0.001)
		var center := _free_position(ideal, target, edge, view, occupied, blockers)
		if not center.is_finite():
			if indicators.has(id):
				indicators[id].hide()
			continue
		if not indicators.has(id):
			var created_icon := templates[script.resource_path].duplicate(0) as TextureRect
			created_icon.remove_meta("enemy_script")
			created_icon.name = "EnemyIndicator_%d" % id
			created_icon.set_anchors_preset(Control.PRESET_TOP_LEFT)
			created_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			created_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			created_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			created_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			created_icon.texture = textures[script.resource_path]
			add_child(created_icon)
			indicators[id] = created_icon
		var icon: TextureRect = indicators[id]
		icon.size = ICON_SIZE
		icon.position = center - ICON_SIZE * 0.5
		icon.show()
		marker_positions[id] = center
		marker_directions[id] = (target - center).normalized()
		occupied.append(_marker_bounds(center, target).grow(4.0))
	for id: int in indicators.keys():
		if not seen.has(id):
			indicators[id].hide()
			indicators[id].queue_free()
			indicators.erase(id)
	queue_redraw()


func _hud_bounds(inverse: Transform2D) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if status.is_visible_in_tree():
		result.append((inverse * status.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, status.size))
	if warning.is_visible_in_tree() and warning.sprite_frames != null:
		var texture := warning.sprite_frames.get_frame_texture(warning.animation, warning.frame)
		if texture != null:
			result.append((inverse * warning.get_global_transform_with_canvas()) * Rect2(-texture.get_size() * 0.5, texture.get_size()))
	return result


func _free_position(ideal: Vector2, target: Vector2, edge: Rect2, view: Rect2, occupied: Array[Rect2], blockers: Array[Rect2]) -> Vector2:
	var start := _border_offset(ideal, edge)
	var steps := ceili(2.0 * (edge.size.x + edge.size.y) / PACKING_STEP)
	# Slide along the border only when the direct position is occupied or covers HUD.
	for step in steps:
		for sign_value: float in [-1.0, 1.0]:
			var center := _border_point(start + step * PACKING_STEP * sign_value, edge)
			var bounds := _marker_bounds(center, target).grow(4.0)
			if not view.encloses(bounds):
				continue
			var blocked := false
			for obstacle in blockers:
				if bounds.intersects(obstacle):
					blocked = true
					break
			if blocked:
				continue
			for other in occupied:
				if bounds.intersects(other):
					blocked = true
					break
			if not blocked:
				return center
	return Vector2(INF, INF)


func _border_offset(point: Vector2, rect: Rect2) -> float:
	if absf(point.y - rect.position.y) < 0.1:
		return point.x - rect.position.x
	if absf(point.x - rect.end.x) < 0.1:
		return rect.size.x + point.y - rect.position.y
	if absf(point.y - rect.end.y) < 0.1:
		return rect.size.x + rect.size.y + rect.end.x - point.x
	return 2.0 * rect.size.x + rect.size.y + rect.end.y - point.y


func _border_point(offset: float, rect: Rect2) -> Vector2:
	var distance := fposmod(offset, 2.0 * (rect.size.x + rect.size.y))
	if distance < rect.size.x:
		return rect.position + Vector2(distance, 0)
	distance -= rect.size.x
	if distance < rect.size.y:
		return Vector2(rect.end.x, rect.position.y + distance)
	distance -= rect.size.y
	if distance < rect.size.x:
		return rect.end - Vector2(distance, 0)
	return Vector2(rect.position.x, rect.end.y - (distance - rect.size.x))


func _arrow_vertices(center: Vector2, direction: Vector2) -> PackedVector2Array:
	return Transform2D(direction.angle(), center + direction * 32.0) * arrow_shape


func _marker_bounds(center: Vector2, target: Vector2) -> Rect2:
	var bounds := Rect2(center - Vector2(26, 26), Vector2(52, 52))
	for point in _arrow_vertices(center, (target - center).normalized()):
		bounds = bounds.expand(point)
	return bounds.grow(2.0)


func _draw() -> void:
	for id: int in marker_positions:
		var center: Vector2 = marker_positions[id]
		var panel := Rect2(center - Vector2(24, 24), Vector2(48, 48))
		draw_rect(panel, Color(0.025, 0.045, 0.10, 0.95))
		draw_style_box(frame_style, panel.grow(2.0))
		var arrow := _arrow_vertices(center, marker_directions[id])
		draw_colored_polygon(arrow, Color("ffce58"))
		arrow.append(arrow[0])
		draw_polyline(arrow, Color("112b3e"), 2.0, true)
