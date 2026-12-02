extends CharacterBody2D

signal defeated

# Stats for Mothership; Max health increases as waves continue.
@export var mothership_max_health: int = 250
@export var mothership_move_speed: float = 50.0
@export var mothership_spawner_cld: float = 4.0
var mothership_current_health: int
var mothership_spawner_timer: float = 0.0

@export var experience_reward: int = 20

@onready var mothership_sprite: Sprite2D = $Sprite2D
@onready var mothership_normal_color: Color = mothership_sprite.self_modulate
var hit_flash_tween: Tween

var spawn_position: Vector2

# Packed Scene constants to allow for spawning other enemies. Player_node references player.
const BASHER_SCENE: PackedScene = preload("res://Scene_Folders/Main_Game/SS_Enemies_Types/Basher/SS_Enemy_Basher.tscn")
const GOOPY_SCENE: PackedScene = preload("res://Scene_Folders/Main_Game/SS_Enemies_Types/Goopy/ss_enemy_goopy.tscn")
const RANGER_SCENE: PackedScene = preload("res://Scene_Folders/Main_Game/SS_Enemies_Types/Ranger/SS_enemy_ranger.tscn")
var player_node: CharacterBody2D

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	add_to_group("enemies")
	add_to_group("motherships")
	mothership_current_health = GameSettings.get_enemy_max_health(mothership_max_health)
	mothership_spawner_timer = mothership_spawner_cld
	player_node = get_node("/root/Game_Scene/SS_Player_Node") as CharacterBody2D

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	if player_node == null or not is_instance_valid(player_node) or not player_node.is_alive:
		velocity = Vector2.ZERO
		return
	
	mothership_spawner_timer = maxf(mothership_spawner_timer - delta, 0.0)
	
	if mothership_spawner_timer <= 0.0:
		spawn_enemy()
		mothership_spawner_timer = mothership_spawner_cld
		
	# Flips sprite based on player x-axis position
	if player_node.global_position.x < global_position.x:
		mothership_sprite.flip_h = true
	elif player_node.global_position.x > global_position.x:
		mothership_sprite.flip_h = false
	
	# moves mothership to player
	var direction:= global_position.direction_to(player_node.global_position)
	velocity = direction * mothership_move_speed
	move_and_slide()
	
func spawn_enemy() -> void:
	# Prevents spawning if the max enemy limit is reached.
	var game:= get_parent()
	if not game.active_wave:
		return
	
	var alive_count: int = get_tree().get_nodes_in_group("enemies").size()
	if alive_count >= game.max_enemy_limit:
		return
	
	var selected_enemy: PackedScene
	var rand_enemy_picker: int = randi_range(0,9)
	
	# Chosen enemy to spawn based on rand_enemy_picker value
	if  rand_enemy_picker < 5:
		selected_enemy = BASHER_SCENE
	elif rand_enemy_picker >= 5 and rand_enemy_picker < 9:
		selected_enemy = RANGER_SCENE
	elif rand_enemy_picker >= 9:
		selected_enemy = GOOPY_SCENE
		
	var new_enemy:= selected_enemy.instantiate() as Node2D
	game.add_child(new_enemy)
	
	var offset := Vector2.RIGHT.rotated(randf_range(0.0, TAU)) * 75.0
	new_enemy.global_position = global_position + offset
	
func take_damage(amount: int) -> void:
	if amount <= 0 or mothership_current_health <= 0 or is_queued_for_deletion():
		return
	mothership_current_health = maxi(mothership_current_health - amount, 0)
	if mothership_current_health <= 0:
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

	mothership_sprite.self_modulate = Color.RED

	hit_flash_tween = create_tween()
	hit_flash_tween.tween_property(
		mothership_sprite,
		"self_modulate",
		mothership_normal_color,
		0.15
	)

# Only use to test take_damage()
#func _unhandled_input(event: InputEvent) -> void:
#	if event.is_action_pressed("test_enemy_damage") and not event.is_echo():
#		take_damage(10)
#		print("Mothership health: ", mothership_current_health)
	
