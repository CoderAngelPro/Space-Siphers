extends Area2D

const IMPACT_EFFECT: PackedScene = preload("res://Scene_Folders/Main_Game/FX/blue_impact.tscn")

@export var speed: float = 700.0
@export var lifetime: float = 2.0

# Set by the firing weapon before this projectile enters the scene.
var damage: int = 0
var age: float = 0.0
var has_hit: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if has_hit:
		return

	var direction := Vector2.RIGHT.rotated(global_rotation)
	global_position += direction * speed * delta

	age += delta

	if age >= lifetime:
		queue_free()
	
func _on_body_entered(body: Node2D) -> void:
	if has_hit or not body.is_in_group("enemies"):
		return

	has_hit = true

	if body.has_method("take_damage"):
		body.take_damage(damage)

	var effect := IMPACT_EFFECT.instantiate() as AnimatedSprite2D
	get_parent().add_child(effect)
	effect.global_position = global_position
	queue_free()
