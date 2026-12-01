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

# Sets spawn constraints
const SPAWN_RANGE_MIN: Vector2 = Vector2(-5000, -5000)
const SPAWN_RANGE_MAX: Vector2 = Vector2(5000, 5000)
const PLAYER_SAFE_RADIUS: float = 750.0
const MAX_SPAWN_ATTEMPTS: int = 100
const SD_GROUP_RADIUS: float = 150.0

@export_range(0.1, 60.0, 0.1) var spawn_interval: float = 1.5
@export var max_enemy_limit: int = 40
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

# Spawns enemies. 6/15 for Basher, 4/15 for Speed Demon
# 2/15 for Ranger, 2/15 for Goopy, 1/15 for Mothership
func spawn_enemy() -> void:
	if not is_instance_valid(player):
		return
	
	var enemy_count: int = get_tree().get_nodes_in_group("enemies").size()
	if enemy_count >= max_enemy_limit:
		return
	
	var spawn_roll: int = randi_range(1, 15)
	var selected_scene: PackedScene
	
	if spawn_roll <= 6: 
		selected_scene = BASHER_SCENE
	elif spawn_roll <= 10:
		selected_scene = SPEED_DEMON_SCENE
	elif spawn_roll <= 12:
		selected_scene = BASHER_SCENE
	elif spawn_roll <= 14:
		selected_scene = GOOPY_SCENE
	else:
		selected_scene = MOTHERSHIP_SCENE
	
	var is_speed_demon: bool = selected_scene == SPEED_DEMON_SCENE
	
	var enemies_to_spawn: int = 3 if is_speed_demon else 1
	if enemy_count + enemies_to_spawn > max_enemy_limit:
		return
	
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
		
		var enemy_instance:= selected_scene.instantiate() as Node2D
		add_child(enemy_instance)
		
		enemy_instance.global_position = spawn_center
		if is_speed_demon:
			var demon_nodes: Array[Node2D] = [
				enemy_instance.get_node("Speed_Demon_Indv") as Node2D,
				enemy_instance.get_node("Speed_Demon_Indv2") as Node2D,
				enemy_instance.get_node("Speed_Demon_Indv3") as Node2D,
			]
			
			for i in range(demon_nodes.size()):
				demon_nodes[i].global_position = spawn_positions[i]
		else:
			enemy_instance.global_position = spawn_positions[0]
		return
		
	push_warning("Could not find a valid enemy spawn position this time.")

func _ready() -> void:
	var spawn_timer := Timer.new()
	spawn_timer.wait_time = spawn_interval
	spawn_timer.timeout.connect(spawn_enemy)
	add_child(spawn_timer)
	spawn_timer.start()
	
	spawn_enemy()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://Scene_Folders/Main_Menu/SS_Menu.tscn")
