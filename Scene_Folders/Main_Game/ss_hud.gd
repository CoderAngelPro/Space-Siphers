@tool
extends Control

const DESIGN_SIZE := Vector2(500, 300)
const OUTLINE := Color("164454")
const CIRCLE_COLOR := Color("216987")
const HP_COLOR := Color("91d76d")
const EXP_COLOR := Color("ffc900")
var exp_shape := PackedVector2Array([
	Vector2(240, 76), Vector2(360, 76), Vector2(478, 154), Vector2(240, 154)
])

@export_range(0.0, 1.0) var health_ratio: float = 1.0:
	set(value):
		health_ratio = clampf(value, 0.0, 1.0)
		queue_redraw()
@export_range(0.0, 1.0) var experience_ratio: float = 0.0:
	set(value):
		experience_ratio = clampf(value, 0.0, 1.0)
		queue_redraw()

@onready var weapon_icon: TextureRect = $WeaponIcon
var player: CharacterBody2D
var health_tween: Tween
var experience_tween: Tween
var design_scale: float = 0.8


func _ready() -> void:
	get_viewport().size_changed.connect(_update_layout)
	_update_layout()
	if Engine.is_editor_hint():
		return
	player = get_parent().get_parent().get_node("SS_Player_Node") as CharacterBody2D
	player.health_changed.connect(_on_health_changed)
	player.experience_changed.connect(_on_experience_changed)
	player.weapon_changed.connect(_on_weapon_changed)
	health_ratio = float(player.player_current_health) / player.player_max_health
	experience_ratio = float(player.player_experience) / player.experience_to_next_level
	_on_weapon_changed(player.get_active_weapon())


func _update_layout() -> void:
	var viewport_size := get_viewport_rect().size
	design_scale = minf(0.8, minf((viewport_size.x - 32.0) / DESIGN_SIZE.x, (viewport_size.y - 32.0) / DESIGN_SIZE.y))
	design_scale = maxf(design_scale, 0.1)
	size = DESIGN_SIZE * design_scale
	position = Vector2(16.0, viewport_size.y - size.y - 16.0)
	if is_instance_valid(weapon_icon):
		weapon_icon.position = Vector2(43, 59) * design_scale
		weapon_icon.size = Vector2(195, 166) * design_scale
	queue_redraw()


func _on_health_changed(current: int, maximum: int) -> void:
	if health_tween != null and health_tween.is_valid():
		health_tween.kill()
	health_tween = create_tween()
	health_tween.tween_property(self, "health_ratio", float(current) / maxi(maximum, 1), 0.18)


func _on_experience_changed(current: int, maximum: int) -> void:
	if experience_tween != null and experience_tween.is_valid():
		experience_tween.kill()
	experience_tween = create_tween()
	experience_tween.tween_property(self, "experience_ratio", float(current) / maxi(maximum, 1), 0.22)


func _on_weapon_changed(active_weapon: Node2D) -> void:
	if active_weapon == null:
		weapon_icon.texture = null
		return
	var texture: Texture2D = active_weapon.weapon_icon
	if texture != null:
		# Crop transparent padding at display time; preserve the original icon file.
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = texture.get_image().get_used_rect()
		atlas.filter_clip = true
		weapon_icon.texture = atlas
	else:
		weapon_icon.texture = null
	weapon_icon.tooltip_text = "%s  /  Q: previous  E: next" % active_weapon.weapon_name


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * design_scale)
	# Bars sit behind the circular badge, matching the supplied reference.
	draw_colored_polygon(exp_shape, Color("66510c"))
	var fill_end := 240.0 + 238.0 * experience_ratio
	if experience_ratio > 0.0:
		var fill := PackedVector2Array([Vector2(240, 76)])
		if fill_end > 360.0:
			fill.append(Vector2(360, 76))
			fill.append(Vector2(fill_end, 76.0 + (fill_end - 360.0) * 78.0 / 118.0))
		else:
			fill.append(Vector2(fill_end, 76))
		fill.append(Vector2(fill_end, 154))
		fill.append(Vector2(240, 154))
		draw_colored_polygon(fill, EXP_COLOR)
	var outline := exp_shape.duplicate()
	outline.append(exp_shape[0])
	draw_polyline(outline, OUTLINE, 4.0, true)
	var health_rect := Rect2(240, 154, 238, 68)
	draw_rect(health_rect, Color("263e30"))
	draw_rect(Rect2(240, 154, 238.0 * health_ratio, 68), HP_COLOR)
	draw_rect(health_rect, OUTLINE, false, 4.0)
	var font: Font = ThemeDB.fallback_font
	_draw_centered_text(font, "EXP", Vector2(343, 135), Color.BLACK if experience_ratio > 0.62 else EXP_COLOR)
	_draw_centered_text(font, "HP", Vector2(365, 207), Color.BLACK if health_ratio > 0.62 else HP_COLOR)
	draw_circle(Vector2(140, 140), 135.0, OUTLINE, true, -1.0, true)
	draw_circle(Vector2(140, 140), 131.0, CIRCLE_COLOR, true, -1.0, true)


func _draw_centered_text(font: Font, text: String, baseline: Vector2, color: Color) -> void:
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	draw_string(font, baseline - Vector2(text_width * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, color)
