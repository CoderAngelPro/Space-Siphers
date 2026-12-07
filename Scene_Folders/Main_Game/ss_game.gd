extends Node2D

# Loads enemy scenes and sets into accessible array
const BASHER_SCENE: PackedScene = preload("res://Scene_Folders/Main_Game/SS_Enemies_Types/Basher/SS_Enemy_Basher.tscn")
const GOOPY_SCENE: PackedScene = preload("res://Scene_Folders/Main_Game/SS_Enemies_Types/Goopy/ss_enemy_goopy.tscn")
const RANGER_SCENE: PackedScene = preload("res://Scene_Folders/Main_Game/SS_Enemies_Types/Ranger/SS_enemy_ranger.tscn")
const SPEED_DEMON_SCENE: PackedScene = preload("res://Scene_Folders/Main_Game/SS_Enemies_Types/Speed_Demon/SS_Enemy_SpeedDemon.tscn")
const MOTHERSHIP_SCENE: PackedScene = preload("res://Scene_Folders/Main_Game/SS_Enemies_Types/Mothership/SS_Enemy_Mothership.tscn")
const ENEMY_SCENES: Array[PackedScene] = [
	BASHER_SCENE, GOOPY_SCENE, RANGER_SCENE, SPEED_DEMON_SCENE, MOTHERSHIP_SCENE
]

# Sets spawn script constants and constraints
const SPAWN_RANGE_MIN: Vector2 = Vector2(-5000, -5000)
const SPAWN_RANGE_MAX: Vector2 = Vector2(5000, 5000)
const PLAYER_SAFE_RADIUS: float = 750.0
const MAX_SPAWN_ATTEMPTS: int = 100
const SD_GROUP_RADIUS: float = 150.0
@export_range(0.1, 60.0, 0.1) var spawn_interval: float = 1.5
@export var max_enemy_limit: int = 40

# Sets wave script variables
@export_range(1, 1000, 1) var first_wave_enemies: int = 20
@export_range(1, 1000, 1) var enemies_added_per_wave: int = 5
@export_range(0.1, 30.0, 0.1) var wave_grace_period: float = 5.0
var current_wave: int = 0
var wave_enemy_total: int = 0
var enemies_spawned_this_wave: int = 0
var enemies_defeated_this_wave: int = 0
var active_wave: bool = false
var spawn_timer: Timer
var grace_timer: Timer
var wave_enemies: Dictionary = {}

@onready var player : CharacterBody2D = $SS_Player_Node

# Checks if chosen spawn position is close to player
func _is_valid_spawn_pos(world_pos: Vector2) -> bool:
	if world_pos.x < SPAWN_RANGE_MIN.x or world_pos.x > SPAWN_RANGE_MAX.x:
		return false
	
	if world_pos.y < SPAWN_RANGE_MIN.y or world_pos.y > SPAWN_RANGE_MAX.y:
		return false
	
	return world_pos.distance_squared_to(player.global_position) >= (
		PLAYER_SAFE_RADIUS * PLAYER_SAFE_RADIUS
	)

# Checks if an enemy can be spawned in the current wave
func can_spawn_wave_enemies(amount: int = 1) -> bool:
	if not active_wave:
		return false
	
	if not is_instance_valid(player) or not player.is_alive:
		return false
	
	if enemies_spawned_this_wave + amount > wave_enemy_total:
		return false

	var alive_count: int = get_tree().get_nodes_in_group("enemies").size()
	var regular_spawn_limit: int = max_enemy_limit
	if not get_tree().get_nodes_in_group("motherships").is_empty():
		regular_spawn_limit -= 1
	
	if alive_count + amount > regular_spawn_limit:
		return false
	
	return true

# Registers newly spawned enemy or enemies into wave_enemies
func _register_wave_enemy(enemy: Node) -> void:
	var enemy_id: int = enemy.get_instance_id()

	if wave_enemies.has(enemy_id):
		return
	
	wave_enemies[enemy_id] = true
	enemies_spawned_this_wave += 1

	enemy.connect(&"defeated", _on_wave_enemy_defeated.bind(enemy_id), CONNECT_ONE_SHOT)
	
	if enemies_spawned_this_wave >= wave_enemy_total:
		spawn_timer.stop()

func _check_wave_complete() -> void:
	if not active_wave:
		return

	if enemies_spawned_this_wave < wave_enemy_total:
		return
	
	if enemies_defeated_this_wave < wave_enemy_total:
		return

	if not get_tree().get_nodes_in_group("enemies").is_empty():
		return

	_finish_wave()

# Activates grace period
func _on_wave_enemy_defeated(enemy_id: int) -> void:
	if not active_wave or not wave_enemies.has(enemy_id):
		return
	
	wave_enemies.erase(enemy_id)
	enemies_defeated_this_wave += 1

	print("Wave ", current_wave, ": ", enemies_defeated_this_wave, "/", wave_enemy_total, " defeated")

# Spawns enemies. 6/15 for Basher, 4/15 for Speed Demon
# 2/15 for Ranger, 2/15 for Goopy, 1/15 for Mothership
func spawn_enemy() -> void:
	if not can_spawn_wave_enemies():
		return
	
	var spawn_roll: int = randi_range(1, 15)
	var selected_scene: PackedScene
	
	if current_wave <= 1:
		if spawn_roll <= 10: 
			selected_scene = BASHER_SCENE
		elif spawn_roll <= 15:
			selected_scene = SPEED_DEMON_SCENE
	else:
		if spawn_roll <= 6:
			selected_scene = BASHER_SCENE
		elif spawn_roll <= 10:
			selected_scene = SPEED_DEMON_SCENE
		elif spawn_roll <= 12:
			selected_scene = RANGER_SCENE
		elif spawn_roll <= 14:
			selected_scene = GOOPY_SCENE
		elif spawn_roll == 15:
			selected_scene = MOTHERSHIP_SCENE
	
	var is_speed_demon: bool = selected_scene == SPEED_DEMON_SCENE
	
	if is_speed_demon and not can_spawn_wave_enemies(3):
		selected_scene = BASHER_SCENE
		is_speed_demon = false;
	
	var offsets: Array[Vector2] = [Vector2.ZERO]
	
	# Adjusts speed demons to spawn in small cluster
	if is_speed_demon:
		offsets.clear()
		
		var start_angle: float = randf_range(0.0, TAU)
		for i in range(3):
			var angle: float = start_angle + TAU * float(i) / 3.0
			offsets.append(Vector2.RIGHT.rotated(angle) * SD_GROUP_RADIUS)
	
	# Attempts to spawn an enemy
	for attempt in range(MAX_SPAWN_ATTEMPTS):
		var spawn_center:= Vector2(
			randf_range(SPAWN_RANGE_MIN.x, SPAWN_RANGE_MAX.x),
			randf_range(SPAWN_RANGE_MIN.y, SPAWN_RANGE_MAX.y)
		)
		var spawn_positions: Array[Vector2] = []
		var all_positions_valid: bool = true
		
		for offset in offsets:
			var candidate: Vector2 = spawn_center + offset
			if not _is_valid_spawn_pos(candidate):
				all_positions_valid = false
				break
			spawn_positions.append(candidate)
			
		if not all_positions_valid:
			continue
		
		# Instantiates chosen enemy scene and registers them
		var enemy_instance:= selected_scene.instantiate() as Node2D
		if is_speed_demon:
			var demon_nodes: Array[Node2D] = [
				enemy_instance.get_node("Speed_Demon_Indv") as Node2D,
				enemy_instance.get_node("Speed_Demon_Indv2") as Node2D,
				enemy_instance.get_node("Speed_Demon_Indv3") as Node2D,
			]
			
			for demon in demon_nodes:
				_register_wave_enemy(demon)
			
			add_child(enemy_instance)
			enemy_instance.global_position = spawn_center
			
			for i in range(demon_nodes.size()):
				demon_nodes[i].global_position = spawn_positions[i]
		else:
			_register_wave_enemy(enemy_instance)
			add_child(enemy_instance)
			enemy_instance.global_position = spawn_positions[0]
		return
		
	push_warning("Could not find a valid enemy spawn position this time.")

# Starts a new wave, beginning at wave 1.
func _start_new_wave() -> void:
	if not is_instance_valid(player) or not player.is_alive:
		return

	current_wave += 1
	wave_enemy_total = (first_wave_enemies + (current_wave - 1) * enemies_added_per_wave)

	enemies_spawned_this_wave = 0
	enemies_defeated_this_wave = 0
	wave_enemies.clear()
	active_wave = true

	print("Wave ", current_wave, " started. Total enemies: ", wave_enemy_total)

	spawn_timer.start()
	spawn_enemy()

# Deactivates spawn timer and allow for grace period
func _finish_wave() -> void:
	if not active_wave:
		return
	
	active_wave = false
	spawn_timer.stop()
	
	print("Wave ", current_wave, " cleared! Next wave in ", wave_grace_period, " seconds.")
	grace_timer.start()

func _ready() -> void:
	# Sets timers for spawn and wave scripts
	spawn_timer = Timer.new()
	spawn_timer.wait_time = spawn_interval
	spawn_timer.timeout.connect(spawn_enemy)
	add_child(spawn_timer)

	grace_timer = Timer.new()
	grace_timer.wait_time = wave_grace_period
	grace_timer.one_shot = true
	grace_timer.timeout.connect(_start_new_wave)
	add_child(grace_timer)

	_start_new_wave()

func _process(_delta: float) -> void:
	if active_wave:
		_check_wave_complete()

func _on_player_died() -> void:
	get_tree().change_scene_to_file("res://Scene_Folders/Main_Game/GameOver.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if player.is_alive and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://Scene_Folders/Main_Menu/SS_Menu.tscn")
