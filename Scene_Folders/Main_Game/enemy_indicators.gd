extends Control

const BADGE_SIZE := Vector2(64, 32)
# Includes the furthest reach of the rotating arrow and its packing clearance.
const EDGE_MARGIN := Vector2(66, 58)
const PACKING_STEP := 8.0

class Marker:
	var center: Vector2
	var direction: Vector2
	var texture: Texture2D

@export var indicator_textures: Dictionary[Script, Texture2D]
@onready var player: CharacterBody2D = $"../../SS_Player_Node"
@onready var status: Control = $"../Status"
@onready var warning: AnimatedSprite2D = $"../LowHealthWarning"
var markers: Dictionary[int, Marker] = {}
var arrow_shape := PackedVector2Array([
	Vector2(11, 0), Vector2(-3, -8), Vector2(-3, -4), Vector2(-11, -4),
	Vector2(-11, 4), Vector2(-3, 4), Vector2(-3, 8)
])


func _process(_delta: float) -> void:
	refresh_indicators()


func refresh_indicators() -> void:
	markers.clear()
	queue_redraw()
	if not is_instance_valid(player) or not player.is_alive:
		return
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var view: Rect2 = inverse * get_viewport_rect()
	var edge := Rect2(view.position + EDGE_MARGIN, view.size - 2.0 * EDGE_MARGIN)
	if not edge.has_area():
		return

	var occupied := _hud_bounds(inverse)
	var enemies := get_tree().get_nodes_in_group("enemies")
	# Stable ordering keeps crowded indicators from trading places between frames.
	enemies.sort_custom(func(a: Node, b: Node) -> bool: return a.get_instance_id() < b.get_instance_id())
	for enemy in enemies:
		if not enemy is Node2D or enemy.is_queued_for_deletion() or not enemy.is_visible_in_tree():
			continue
		var texture := indicator_textures.get(enemy.get_script()) as Texture2D
		var sprite := enemy.get_node_or_null("Sprite2D") as Sprite2D
		if texture == null or sprite == null:
			continue
		var bounds: Rect2 = (inverse * sprite.get_global_transform_with_canvas()) * sprite.get_rect()
		if view.intersects(bounds):
			continue

		var target := bounds.get_center()
		var direction := target - view.get_center()
		var ratios := direction.abs() / (edge.size * 0.5)
		var ideal := edge.get_center() + direction / maxf(ratios.x, ratios.y)
		var center := _free_position(ideal, target, edge, view, occupied)
		if center.is_finite():
			var marker := Marker.new()
			marker.center = center
			marker.direction = (target - center).normalized()
			marker.texture = texture
			markers[enemy.get_instance_id()] = marker
			occupied.append(_marker_bounds(center, target).grow(4.0))


func _hud_bounds(inverse: Transform2D) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if status.is_visible_in_tree():
		result.append((inverse * status.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, status.size))
	if warning.is_visible_in_tree() and warning.sprite_frames != null:
		var texture := warning.sprite_frames.get_frame_texture(warning.animation, warning.frame)
		if texture != null:
			result.append((inverse * warning.get_global_transform_with_canvas()) * Rect2(-texture.get_size() * 0.5, texture.get_size()))
	return result


func _free_position(ideal: Vector2, target: Vector2, edge: Rect2, view: Rect2, occupied: Array[Rect2]) -> Vector2:
	var start := _border_offset(ideal, edge)
	var steps := ceili(2.0 * (edge.size.x + edge.size.y) / PACKING_STEP)
	# Search outwards from the ideal point, alternating sides along the border.
	for step in range(steps + 1):
		var offset := ceilf(step * 0.5) * PACKING_STEP
		if step % 2 == 1:
			offset = -offset
		var center := _border_point(start + offset, edge)
		var bounds := _marker_bounds(center, target).grow(4.0)
		if not view.encloses(bounds):
			continue
		var blocked := false
		for obstacle in occupied:
			if bounds.intersects(obstacle):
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


func _arrow_transform(center: Vector2, direction: Vector2) -> Transform2D:
	# Leave a gap between the upright badge and the tail of the rotating arrow.
	var half_badge := BADGE_SIZE * 0.5
	var distance := direction.abs().dot(half_badge) + 13.0
	return Transform2D(direction.angle(), center + direction * distance)


func _marker_bounds(center: Vector2, target: Vector2) -> Rect2:
	var badge := Rect2(center - BADGE_SIZE * 0.5, BADGE_SIZE)
	var arrow := _arrow_transform(center, (target - center).normalized()) * Rect2(-11, -8, 22, 16)
	return badge.merge(arrow).grow(2.0)


func _draw() -> void:
	for id: int in markers:
		var marker: Marker = markers[id]
		draw_texture_rect(marker.texture, Rect2(marker.center - BADGE_SIZE * 0.5, BADGE_SIZE), false)
		var arrow := _arrow_transform(marker.center, marker.direction) * arrow_shape
		draw_colored_polygon(arrow, Color("ffce58"))
		arrow.append(arrow[0])
		draw_polyline(arrow, Color("112b3e"), 2.0, true)
