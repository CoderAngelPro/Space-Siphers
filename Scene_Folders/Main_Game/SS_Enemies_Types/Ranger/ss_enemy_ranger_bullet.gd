extends Area2D

# Stats for bullet
@export var speed: float = 150.0
@export var lifetime: float = 2.0
@export var damage: int = 2

var direction: Vector2 = Vector2.ZERO
var target_body: Node2D
var age: float = 0.0
var has_hit: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if has_hit:
		return
		
	global_position += direction * speed * delta
	age += delta
	if age >= lifetime:
		queue_free()
	
func _on_body_entered(body: Node2D) -> void:
	if has_hit or body != target_body:
		return
	
	has_hit = true
	
	if body.has_method("take_damage"):
		body.take_damage(damage)
	queue_free()
	
# Appears as red circle
func _draw() -> void:
	draw_circle(Vector2.ZERO, 8.0, Color.RED)
