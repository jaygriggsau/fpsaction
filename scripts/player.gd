extends CharacterBody3D
## First-person player controller: movement, mouse-look, and a hitscan weapon.

signal health_changed(current: int, maximum: int)
signal ammo_changed(current: int, reserve: int)
signal died

@export_group("Movement")
@export var walk_speed: float = 5.0
@export var sprint_speed: float = 8.5
@export var jump_velocity: float = 5.0
@export var mouse_sensitivity: float = 0.0025
@export var acceleration: float = 12.0

@export_group("Health")
@export var max_health: int = 100

@export_group("Weapon")
@export var magazine_size: int = 12
@export var max_reserve_ammo: int = 120
@export var damage: int = 25
@export var fire_rate: float = 0.14          ## seconds between shots
@export var reload_time: float = 1.2
@export var weapon_range: float = 200.0

var health: int
var current_ammo: int
var reserve_ammo: int

var _fire_cooldown: float = 0.0
var _reloading: bool = false
var _gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var ray: RayCast3D = $Head/Camera3D/RayCast3D
@onready var muzzle_flash: MeshInstance3D = $Head/Camera3D/Weapon/Muzzle/Flash


func _ready() -> void:
	add_to_group("player")
	health = max_health
	current_ammo = magazine_size
	reserve_ammo = max_reserve_ammo
	muzzle_flash.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Emit once so the HUD initialises with correct values.
	health_changed.emit(health, max_health)
	ammo_changed.emit(current_ammo, reserve_ammo)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	elif event.is_action_pressed("ui_cancel"):
		# Toggle mouse capture so the player can free the cursor.
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	if Input.is_physical_key_pressed(KEY_SPACE) and is_on_floor():
		velocity.y = jump_velocity

	var input_dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		input_dir.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		input_dir.y += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		input_dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		input_dir.x += 1.0
	input_dir = input_dir.normalized()

	var speed := sprint_speed if Input.is_physical_key_pressed(KEY_SHIFT) else walk_speed
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var target_vel := direction * speed
	velocity.x = move_toward(velocity.x, target_vel.x, acceleration * speed * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, acceleration * speed * delta)

	move_and_slide()
	_handle_weapon(delta)


func _handle_weapon(delta: float) -> void:
	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta

	if Input.is_physical_key_pressed(KEY_R):
		_start_reload()

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not _reloading:
		_try_fire()


func _try_fire() -> void:
	if _fire_cooldown > 0.0:
		return
	if current_ammo <= 0:
		_start_reload()
		return

	current_ammo -= 1
	_fire_cooldown = fire_rate
	ammo_changed.emit(current_ammo, reserve_ammo)
	_show_muzzle_flash()

	# Hitscan: the RayCast3D points straight out of the camera.
	ray.force_raycast_update()
	if ray.is_colliding():
		var collider := ray.get_collider()
		if collider and collider.is_in_group("enemies") and collider.has_method("take_damage"):
			collider.take_damage(damage)


func _start_reload() -> void:
	if _reloading or current_ammo >= magazine_size or reserve_ammo <= 0:
		return
	_reloading = true
	await get_tree().create_timer(reload_time).timeout
	if not is_instance_valid(self):
		return
	var needed: int = magazine_size - current_ammo
	var to_load: int = mini(needed, reserve_ammo)
	current_ammo += to_load
	reserve_ammo -= to_load
	_reloading = false
	ammo_changed.emit(current_ammo, reserve_ammo)


func _show_muzzle_flash() -> void:
	muzzle_flash.visible = true
	await get_tree().create_timer(0.04).timeout
	if is_instance_valid(muzzle_flash):
		muzzle_flash.visible = false


func take_damage(amount: int) -> void:
	if health <= 0:
		return
	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	if health <= 0:
		_die()


func _die() -> void:
	died.emit()
	set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
