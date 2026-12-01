@tool
extends Control

const DESIGN_SIZE := Vector2(375, 225)
const OUTLINE := Color("164454")
const CIRCLE_COLOR := Color("216987")
const PANEL_TEXTURE: Texture2D = preload("res://ImageLibrary/Asset_Packs/Nebulatch_Lite/png/2x/panel_hud.png")
const DIGITS: Array[Texture2D] = [
	preload("res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/digits/digit_0.png"),
	preload("res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/digits/digit_1.png"),
	preload("res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/digits/digit_2.png"),
	preload("res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/digits/digit_3.png"),
	preload("res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/digits/digit_4.png"),
	preload("res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/digits/digit_5.png"),
	preload("res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/digits/digit_6.png"),
	preload("res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/digits/digit_7.png"),
	preload("res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/digits/digit_8.png"),
	preload("res://ImageLibrary/Asset_Packs/Pixel_Shmup_Kit_Lite/willosuna_shmup/x1/ui/digits/digit_9.png")
]

@export_range(0.0, 1.0) var health_ratio: float = 1.0:
	set(value):
		health_ratio = clampf(value, 0.0, 1.0)
		_update_bars()
		queue_redraw()
@export_range(0.0, 1.0) var experience_ratio: float = 0.0:
	set(value):
		experience_ratio = clampf(value, 0.0, 1.0)
		_update_bars()
		queue_redraw()

@onready var weapon_icon: TextureRect = $WeaponIcon
@onready var health_bar: TextureProgressBar = $HealthBar
@onready var experience_bar: TextureProgressBar = $ExperienceBar
@onready var low_health_warning: AnimatedSprite2D = get_node("../LowHealthWarning")
@onready var target_reticle: Sprite2D = get_node("../../TargetReticle")
var player: CharacterBody2D
var health_tween: Tween
var experience_tween: Tween
var design_scale: float = 0.8
var health_maximum: int = 100
var experience_maximum: int = 100
var target: Node2D
var target_refresh_left: float = 0.0
var panel_style := StyleBoxTexture.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel_style.texture = PANEL_TEXTURE
	panel_style.set_texture_margin_all(24.0)
	get_viewport().size_changed.connect(_update_layout)
	_update_layout()
	_update_bars()
	if Engine.is_editor_hint():
		set_process(false)
		return
	player = get_parent().get_parent().get_node("SS_Player_Node") as CharacterBody2D
	player.health_changed.connect(_on_health_changed)
	player.experience_changed.connect(_on_experience_changed)
	player.weapon_changed.connect(_on_weapon_changed)
	health_maximum = player.player_max_health
	experience_maximum = player.experience_to_next_level
	health_ratio = float(player.player_current_health) / maxi(health_maximum, 1)
	experience_ratio = float(player.player_experience) / maxi(experience_maximum, 1)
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
	if is_instance_valid(health_bar):
		health_bar.position = Vector2(282, 190) * design_scale
		health_bar.size = Vector2(196, 30) * design_scale
		experience_bar.position = Vector2(282, 112) * design_scale
		experience_bar.size = Vector2(196, 30) * design_scale
	if is_instance_valid(low_health_warning):
		low_health_warning.position = Vector2(viewport_size.x * 0.5, 80)
	queue_redraw()


func _update_bars() -> void:
	if is_instance_valid(health_bar):
		health_bar.value = health_ratio * 100.0
		experience_bar.value = experience_ratio * 100.0
	if is_instance_valid(low_health_warning):
		low_health_warning.visible = health_ratio > 0.0 and health_ratio <= 0.25
		if low_health_warning.visible:
			low_health_warning.play()
		else:
			low_health_warning.stop()


func _on_health_changed(current: int, maximum: int) -> void:
	health_maximum = maximum
	if health_tween != null and health_tween.is_valid():
		health_tween.kill()
	health_tween = create_tween()
	health_tween.tween_property(self, "health_ratio", float(current) / maxi(maximum, 1), 0.18)


func _on_experience_changed(current: int, maximum: int) -> void:
	experience_maximum = maximum
	if experience_tween != null and experience_tween.is_valid():
		experience_tween.kill()
	experience_tween = create_tween()
	experience_tween.tween_property(self, "experience_ratio", float(current) / maxi(maximum, 1), 0.22)


func _on_weapon_changed(active_weapon: Node2D) -> void:
	target_refresh_left = 0.0
	if active_weapon == null:
		weapon_icon.texture = null
		return
	var texture: Texture2D = active_weapon.weapon_icon
	if texture != null:
		# Crop transparent padding only in the displayed resource.
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = texture.get_image().get_used_rect()
		atlas.filter_clip = true
		weapon_icon.texture = atlas
	else:
		weapon_icon.texture = null
	weapon_icon.tooltip_text = "%s  /  Q: previous  E: next" % active_weapon.weapon_name


func _process(delta: float) -> void:
	if not is_instance_valid(player) or not player.is_alive:
		target_reticle.hide()
		return
	# Read the existing auto-aim selection; targeting and firing rules stay in the weapon.
	target_refresh_left -= delta
	if target_refresh_left <= 0.0:
		var weapon: Node2D = player.get_active_weapon()
		target = weapon.find_nearest_enemy() if weapon != null else null
		if is_instance_valid(target):
			var sprite := target.get_node_or_null("Sprite2D") as Sprite2D
			if sprite != null:
				var extent := sprite.get_rect().size * sprite.global_scale.abs()
				target_reticle.scale = Vector2.ONE * (maxf(extent.x, extent.y) + 24.0) / target_reticle.texture.get_width()
		target_refresh_left = 0.1
	target_reticle.visible = is_instance_valid(target) and not target.is_queued_for_deletion()
	if target_reticle.visible:
		target_reticle.global_position = target.global_position


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * design_scale)
	if panel_style.texture != null:
		draw_style_box(panel_style, Rect2(0, 0, 496, 282))
	draw_circle(Vector2(140, 140), 135.0, OUTLINE, true, -1.0, true)
	draw_circle(Vector2(140, 140), 131.0, CIRCLE_COLOR, true, -1.0, true)
	var font: Font = ThemeDB.fallback_font
	var level: int = player.player_level if is_instance_valid(player) else 1
	draw_string(font, Vector2(288, 53), "LV", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("8de9ee"))
	draw_string(font, Vector2(288, 103), "EXP", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("f8dd78"))
	draw_string(font, Vector2(288, 181), "HP", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("ffffff"))
	_draw_pixel_number(level, Vector2(478, 53))
	_draw_pixel_number(roundi(experience_ratio * experience_maximum), Vector2(478, 103))
	_draw_pixel_number(roundi(health_ratio * health_maximum), Vector2(478, 181))


func _draw_pixel_number(value: int, baseline_right: Vector2) -> void:
	var digits := str(maxi(value, 0))
	var x := baseline_right.x - digits.length() * 18.0 + 3.0
	for digit in digits:
		draw_texture_rect(DIGITS[int(digit)], Rect2(x, baseline_right.y - 24.0, 15, 24), false)
		x += 18.0
