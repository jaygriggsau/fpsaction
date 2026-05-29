extends Node3D
## Game manager: spawns escalating waves of enemies, tracks score, drives the HUD.

@export var enemy_scene: PackedScene
@export var spawn_radius: float = 18.0
@export var base_enemies_per_wave: int = 3
@export var enemies_added_per_wave: int = 2
@export var time_between_waves: float = 4.0

var score: int = 0
var wave: int = 0
var _alive_enemies: int = 0
var _game_over: bool = false

@onready var player: CharacterBody3D = $Player
@onready var enemies_root: Node3D = $Enemies

@onready var score_label: Label = $HUD/ScoreLabel
@onready var wave_label: Label = $HUD/WaveLabel
@onready var health_label: Label = $HUD/HealthLabel
@onready var ammo_label: Label = $HUD/AmmoLabel
@onready var gameover_label: Label = $HUD/GameOverLabel


func _ready() -> void:
	randomize()
	if enemy_scene == null:
		enemy_scene = preload("res://scenes/enemy.tscn")

	player.health_changed.connect(_on_player_health_changed)
	player.ammo_changed.connect(_on_player_ammo_changed)
	player.died.connect(_on_player_died)

	# Player._ready() (child) runs before this, so its initial signal emits are
	# missed — sync the HUD from the player's current state here.
	_on_player_health_changed(player.health, player.max_health)
	_on_player_ammo_changed(player.current_ammo, player.reserve_ammo)

	gameover_label.visible = false
	_update_score()
	_start_next_wave()


func _process(_delta: float) -> void:
	if _game_over and Input.is_action_just_pressed("ui_accept"):
		get_tree().reload_current_scene()


func _start_next_wave() -> void:
	if _game_over:
		return
	wave += 1
	var count: int = base_enemies_per_wave + (wave - 1) * enemies_added_per_wave
	_alive_enemies = count
	for i in count:
		_spawn_enemy()
	wave_label.text = "WAVE %d" % wave


func _spawn_enemy() -> void:
	var enemy := enemy_scene.instantiate()
	enemies_root.add_child(enemy)
	var angle: float = randf() * TAU
	var offset := Vector3(cos(angle), 0.0, sin(angle)) * spawn_radius
	enemy.global_position = player.global_position + offset + Vector3(0.0, 0.5, 0.0)
	enemy.died.connect(_on_enemy_died)


func _on_enemy_died(pts: int) -> void:
	score += pts
	_alive_enemies -= 1
	_update_score()
	if _alive_enemies <= 0 and not _game_over:
		await get_tree().create_timer(time_between_waves).timeout
		_start_next_wave()


func _on_player_health_changed(current: int, maximum: int) -> void:
	health_label.text = "HP  %d / %d" % [current, maximum]


func _on_player_ammo_changed(current: int, reserve: int) -> void:
	ammo_label.text = "AMMO  %d / %d" % [current, reserve]


func _on_player_died() -> void:
	_game_over = true
	gameover_label.text = "GAME OVER\nScore: %d   Wave: %d\n\nPress ENTER to restart" % [score, wave]
	gameover_label.visible = true


func _update_score() -> void:
	score_label.text = "SCORE  %d" % score
