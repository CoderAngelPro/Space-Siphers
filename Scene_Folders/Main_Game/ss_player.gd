extends CharacterBody2D

signal health_changed(current: int, maximum: int)
signal experience_changed(current: int, maximum: int)
signal weapon_changed(active_weapon: Node2D)

@onready var weapons: Node2D = $Weapons2D

@onready var player_sprite: Sprite2D = $Sprite2D
@onready var player_collision_box: CollisionPolygon2D = $CollisionPolygon2D
@onready var player_normal_color: Color = player_sprite.self_modulate
var hit_flash_tween: Tween

var player_max_health: int = 100
@export var player_move_speed: float = 350.0
var player_atk_cld: float = 2.0
var player_dmg: int = 50

var spawn_location: Vector2
var player_current_health: int
var player_atk_timer: float
var goopy_slow_time_left: float = 0.0

var is_alive: bool = true
var player_experience: int = 0
var experience_to_next_level: int = 100
var player_level: int = 1
var active_weapon_index: int = 0

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	player_current_health = player_max_health
	health_changed.emit(player_current_health, player_max_health)
	experience_changed.emit(player_experience, experience_to_next_level)
	_select_weapon(active_weapon_index)


func _unhandled_input(event: InputEvent) -> void:
	if not is_alive or event.is_echo():
		return
	if event.is_action_pressed("player_weapon_previous"):
		cycle_weapons(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("player_weapon_next"):
		cycle_weapons(1)
		get_viewport().set_input_as_handled()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	var input_direction:= Vector2.ZERO
	
	input_direction.x = Input.get_axis("player_move_left", "player_move_right")
	input_direction.y = Input.get_axis("player_move_up", "player_move_down")
	input_direction = input_direction.normalized()
	
	# Repeated Goopy hits refresh the three-second slowdown.
	if goopy_slow_time_left > 0.0:
		player_move_speed = 100.0
	else:
		player_move_speed = 200.0
	goopy_slow_time_left = maxf(goopy_slow_time_left - delta, 0.0)
	velocity = input_direction * player_move_speed
	move_and_slide()
	
	if velocity.length_squared() > 0.0:
		rotation = velocity.angle()

func take_damage(amount: int) -> void:
	if not is_alive or amount <= 0:
		return

	player_current_health = maxi(player_current_health - amount, 0)
	is_alive = player_current_health > 0
	health_changed.emit(player_current_health, player_max_health)

	if not is_alive:
		player_sprite.hide()
		player_collision_box.set_deferred("disabled", true)
		velocity = Vector2.ZERO
		set_physics_process(false)
		set_process_unhandled_input(false)

		weapons.hide()
		weapons.process_mode = Node.PROCESS_MODE_DISABLED
		_show_game_over.call_deferred()
		return

	flash_hit()


func heal(amount: int) -> void:
	if not is_alive or amount <= 0:
		return
	player_current_health = mini(player_current_health + amount, player_max_health)
	health_changed.emit(player_current_health, player_max_health)


func add_experience(amount: int) -> void:
	if not is_alive or amount <= 0:
		return
	player_experience += amount
	while player_experience >= experience_to_next_level:
		player_experience -= experience_to_next_level
		player_level += 1
		heal(10)
	experience_changed.emit(player_experience, experience_to_next_level)
	
func goopy_slowdown_effect() -> void:
	if is_alive:
		goopy_slow_time_left = 3.0

func flash_hit() -> void:

	# Stops the previous flash if another hit arrives.
	if hit_flash_tween != null and hit_flash_tween.is_valid():
		hit_flash_tween.kill()

	player_sprite.self_modulate = Color.RED

	hit_flash_tween = create_tween()
	hit_flash_tween.tween_property(
		player_sprite,
		"self_modulate",
		player_normal_color,
		0.15
	)	
	
func add_weapon(weapon_scene: PackedScene) -> void:
	if weapon_scene == null:
		return

	var weapon: Node2D = weapon_scene.instantiate() as Node2D
	weapons.add_child(weapon)
	_select_weapon(active_weapon_index)


func get_active_weapon() -> Node2D:
	if weapons.get_child_count() == 0:
		return null
	return weapons.get_child(active_weapon_index) as Node2D


func cycle_weapons(direction: int) -> void:
	if not is_alive or weapons.get_child_count() == 0:
		return
	_select_weapon(wrapi(active_weapon_index + direction, 0, weapons.get_child_count()))


func _select_weapon(index: int) -> void:
	if weapons.get_child_count() == 0:
		return
	active_weapon_index = index
	for child_index in weapons.get_child_count():
		var weapon: Node2D = weapons.get_child(child_index) as Node2D
		var selected: bool = child_index == active_weapon_index
		weapon.visible = selected
		weapon.process_mode = Node.PROCESS_MODE_INHERIT if selected else Node.PROCESS_MODE_DISABLED
	weapon_changed.emit(get_active_weapon())

func _show_game_over() -> void:
	var error := get_tree().change_scene_to_file(
		"res://Scene_Folders/Game_Over/game_over.tscn"
	)

	if error != OK:
		push_error("Unable to open Game Over: %s" % error_string(error))
