extends Node

signal settings_changed

enum Difficulty { EASY, MEDIUM, HARD }

const ENEMY_HEALTH_MULTIPLIERS: Array[float] = [1.0, 1.5, 2.0]
const DIFFICULTY_NAMES: Array[String] = ["Easy", "Medium", "Hard"]

var difficulty: int = Difficulty.EASY
var fullscreen: bool = false


func _ready() -> void:
	_apply_display_mode()


func get_enemy_max_health(base_health: int) -> int:
	return ceili(base_health * ENEMY_HEALTH_MULTIPLIERS[difficulty])


func set_difficulty(index: int) -> void:
	if index < Difficulty.EASY or index > Difficulty.HARD:
		return
	difficulty = index
	settings_changed.emit()


func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	_apply_display_mode()
	settings_changed.emit()


func _apply_display_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)
