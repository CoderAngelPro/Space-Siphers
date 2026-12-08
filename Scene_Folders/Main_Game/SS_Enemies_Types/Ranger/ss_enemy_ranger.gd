extends CharacterBody2D

signal defeated

# Stats for Ranger; Max health increases as waves continue.
@export var ranger_max_health: int = 100
@export var ranger_move_speed: float = 180.0
@export var ranger_atk_cld: float = 3.0
@export var ranger_retreat_distance: float = 350.0
@export var ranger_approach_distance: float = 550.0
@export var ranger_retreat_speed: float = 120

@export var experience_reward: int = 10

@onready var ranger_bullet_scene = preload(
	"res://Scene_Folders/Main_Game/SS_Enemies_Types/Ranger/SS_enemy_ranger_bullet.tscn"
)
@onready var ranger_muzzle: Marker2D = $Muzzle2D
@onready var ranger_muzzle_offset: Vector2 = ranger_muzzle.position
@onready var ranger_sprite: Sprite2D = $Sprite2D
@onready var ranger_normal_color: Color = ranger_sprite.self_modulate
var hit_flash_tween: Tween

var spawn_position: Vector2

var ranger_current_health: int
var ranger_atk_timer: float = 0.0
var player_node: CharacterBody2D

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	add_to_group("enemies")
	ranger_current_health = GameSettings.get_enemy_max_health(ranger_max_health)
	player_node = get_node("/root/Game_Scene/SS_Player_Node") as CharacterBody2D

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	ranger_atk_timer = maxf(ranger_atk_timer - delta, 0.0)
	
	if player_node == null or not is_instance_valid(player_node) or not player_node.is_alive:
		velocity = Vector2.ZERO
		return
	
	# Grabs player's distance and direction
	var direction_to_player:= global_position.direction_to(
		player_node.global_position
	)
	var distance_to_player:= global_position.distance_to(
		player_node.global_position
	)
		
	# Flips sprite based on player x-axis position
	if player_node.global_position.x < global_position.x:
		ranger_sprite.flip_h = true
	elif player_node.global_position.x > global_position.x:
		ranger_sprite.flip_h = false
	
	# Flips muzzle to match sprite
	ranger_muzzle.position = ranger_muzzle_offset
	if ranger_sprite.flip_h:
		ranger_muzzle.position.x = -ranger_muzzle_offset.x
	
	# Approach the player when far, stop when in good distance, run away when too close
	if distance_to_player < ranger_retreat_distance:
		var retreat_direction := -direction_to_player
		
		if retreat_direction.is_zero_approx():
			retreat_direction = Vector2.LEFT
		
		velocity = retreat_direction * ranger_retreat_speed
	elif distance_to_player > ranger_approach_distance:
		velocity = direction_to_player * ranger_move_speed
	else:
		velocity = Vector2.ZERO
	
	move_and_slide()
	shoot_at_player()

func shoot_at_player() -> void:
	if ranger_atk_timer > 0.0:
		return
	
	if not is_instance_valid(player_node):
		return

	var bullet = ranger_bullet_scene.instantiate()
	bullet.target_body = player_node
	
	# Calculate shot from muzzle to player's current position
	var shot_origin := ranger_muzzle.global_position
	var target_position := player_node.global_position
	var shot_distance := shot_origin.distance_to(target_position)
	bullet.direction = shot_origin.direction_to(target_position)
	
	# Keep bullet alive for set lifetime, plus small margin
	bullet.lifetime = maxf(
		bullet.lifetime, shot_distance / maxf(bullet.speed, 1.0) + 1.0
	)
	
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = shot_origin
	bullet.global_rotation = bullet.direction.angle()
	
	ranger_atk_timer = ranger_atk_cld

func take_damage(amount: int) -> void:
	if amount <= 0 or ranger_current_health <= 0 or is_queued_for_deletion():
		return
	ranger_current_health = maxi(ranger_current_health - amount, 0)
	if ranger_current_health <= 0:
		if is_instance_valid(player_node):
			player_node.add_experience(experience_reward)
		defeated.emit()
		queue_free()
		return	
		
	flash_hit()
		
# Causes red flash effect
func flash_hit() -> void:
	# Stop the previous flash if another hit arrives.
	if hit_flash_tween != null and hit_flash_tween.is_valid():
		hit_flash_tween.kill()

	ranger_sprite.self_modulate = Color.RED

	hit_flash_tween = create_tween()
	hit_flash_tween.tween_property(
		ranger_sprite,
		"self_modulate",
		ranger_normal_color,
		0.15
	)

# Only use to test take_damage()
#func _unhandled_input(event: InputEvent) -> void:
#	if event.is_action_pressed("test_enemy_damage") and not event.is_echo():
#		take_damage(10)
#		print("Ranger health: ", ranger_current_health)
	
