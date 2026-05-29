extends CharacterBody3D
## Chaser enemy. Toughness (HP, speed, size, colour, ...) is set per-instance
## via configure(), so one scene serves every enemy tier.

signal died(points: int)

@export var max_health: int = 50
@export var speed: float = 3.2
@export var damage: int = 10
@export var attack_range: float = 2.2
@export var attack_cooldown: float = 1.0
@export var points: int = 100

var health: int
var _attack_timer: float = 0.0
var _dead: bool = false
var _base_scale: Vector3 = Vector3.ONE
var _gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
var _player: Node3D

@onready var mesh: MeshInstance3D = $MeshInstance3D


func _ready() -> void:
	add_to_group("enemies")
	health = max_health
	_player = get_tree().get_first_node_in_group("player")


## Apply a tier definition. Called by the maze manager right after spawning.
func configure(hp: int, move_speed: float, dmg: int, pts: int, color: Color, body_scale: float) -> void:
	max_health = hp
	health = hp
	speed = move_speed
	damage = dmg
	points = pts
	_base_scale = Vector3.ONE * body_scale
	if mesh:
		mesh.scale = _base_scale
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.7
		mat.emission_enabled = true
		mat.emission = color * 0.4
		mat.emission_energy_multiplier = 0.6
		mesh.material_override = mat


func _physics_process(delta: float) -> void:
	if _dead:
		return

	if not is_on_floor():
		velocity.y -= _gravity * delta

	if _attack_timer > 0.0:
		_attack_timer -= delta

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")

	if _player and is_instance_valid(_player):
		var to_player: Vector3 = _player.global_position - global_position
		to_player.y = 0.0
		var dist: float = to_player.length()

		if dist > 0.2:
			# Face the player (kept level on the horizontal plane).
			var look_target := Vector3(_player.global_position.x, global_position.y, _player.global_position.z)
			look_at(look_target, Vector3.UP)

		if dist > attack_range:
			var dir: Vector3 = to_player.normalized()
			velocity.x = dir.x * speed
			velocity.z = dir.z * speed
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			_try_attack()

	move_and_slide()


func _try_attack() -> void:
	if _attack_timer > 0.0:
		return
	_attack_timer = attack_cooldown
	if _player and _player.has_method("take_damage"):
		_player.take_damage(damage)


func take_damage(amount: int) -> void:
	if _dead:
		return
	health -= amount
	_hit_flash()
	if health <= 0:
		_die()


func _hit_flash() -> void:
	# Quick scale punch as damage feedback (relative to the tier's base size).
	var tween := create_tween()
	tween.tween_property(mesh, "scale", _base_scale * 1.2, 0.05)
	tween.tween_property(mesh, "scale", _base_scale, 0.05)


func _die() -> void:
	_dead = true
	died.emit(points)
	queue_free()
