extends Node3D
## Mad Maze — generates a fresh random maze each level and fills it with groups
## of enemies of varying toughness. Reach the exit to descend into a new maze.

@export var enemy_scene: PackedScene

@export_group("Maze")
@export var base_maze_size: int = 7          ## maze cells per side at level 1
@export var max_maze_size: int = 14
@export var cell_size: float = 4.0
@export var wall_height: float = 3.5
## 0.0 = long winding corridors, few dead ends; 1.0 = lots of short offshoots
## and dead ends. The maze is always a perfect maze (exactly one path between
## any two cells), regardless of this value.
@export_range(0.0, 1.0) var branchiness: float = 0.7

@export_group("Enemies")
@export var base_group_count: int = 3        ## enemy groups at level 1
@export var min_group_size: int = 2
@export var max_group_size: int = 4
@export var min_spawn_distance_cells: int = 3

## Enemy tiers, ordered easy -> tough. Tougher tiers unlock as levels rise.
const TIERS := [
	{"hp": 30, "speed": 3.8, "damage": 8, "points": 50, "color": Color(0.95, 0.6, 0.25), "scale": 0.8},
	{"hp": 70, "speed": 3.0, "damage": 12, "points": 120, "color": Color(0.85, 0.2, 0.2), "scale": 1.0},
	{"hp": 150, "speed": 2.2, "damage": 18, "points": 320, "color": Color(0.6, 0.15, 0.55), "scale": 1.35},
]

var level: int = 0
var score: int = 0
var _enemies_remaining: int = 0
var _game_over: bool = false
var _exit_reached: bool = false

var _grid: Array = []          ## rows of bool; true = wall block
var _cols: int = 0
var _rows: int = 0
var _start_world: Vector3
var _exit_world: Vector3
var _maze_root: Node3D

@onready var player: CharacterBody3D = $Player
@onready var enemies_root: Node3D = $Enemies

@onready var score_label: Label = $HUD/ScoreLabel
@onready var status_label: Label = $HUD/StatusLabel
@onready var health_label: Label = $HUD/HealthLabel
@onready var ammo_label: Label = $HUD/AmmoLabel
@onready var message_label: Label = $HUD/MessageLabel


func _ready() -> void:
	randomize()
	if enemy_scene == null:
		enemy_scene = preload("res://scenes/enemy.tscn")

	player.health_changed.connect(_on_player_health_changed)
	player.ammo_changed.connect(_on_player_ammo_changed)
	player.died.connect(_on_player_died)
	# Player._ready() (child) runs first, so sync the HUD from its state here.
	_on_player_health_changed(player.health, player.max_health)
	_on_player_ammo_changed(player.current_ammo, player.reserve_ammo)

	message_label.visible = false
	_build_level()


func _process(_delta: float) -> void:
	if _game_over:
		if Input.is_action_just_pressed("ui_accept"):
			get_tree().reload_current_scene()
		return
	# Reaching the exit pad descends into a new maze.
	if not _exit_reached and player.global_position.distance_to(_exit_world) < cell_size * 0.6:
		_exit_reached = true
		_advance_level()


# --- Level lifecycle -------------------------------------------------------

func _build_level() -> void:
	level += 1
	_exit_reached = false

	if _maze_root and is_instance_valid(_maze_root):
		_maze_root.queue_free()
	for child in enemies_root.get_children():
		child.queue_free()

	var size: int = mini(base_maze_size + (level - 1), max_maze_size)
	_generate_grid(size, size)

	_maze_root = Node3D.new()
	_maze_root.name = "Maze"
	add_child(_maze_root)

	_build_geometry()
	_place_player()
	_place_exit()
	_spawn_enemy_groups()
	_update_hud()


func _advance_level() -> void:
	message_label.text = "LEVEL %d COMPLETE!" % level
	message_label.visible = true
	# Reward: top up reserve ammo for the next maze.
	player.reserve_ammo = player.max_reserve_ammo
	player.ammo_changed.emit(player.current_ammo, player.reserve_ammo)

	await get_tree().create_timer(1.2).timeout
	if _game_over:
		return
	message_label.visible = false
	_build_level()


# --- Maze generation (iterative recursive backtracker) ---------------------

func _generate_grid(w: int, h: int) -> void:
	# The grid is stored at double resolution: cell centres sit at odd indices,
	# the walls between them at even indices. true = solid wall block.
	_cols = 2 * w + 1
	_rows = 2 * h + 1
	_grid = []
	for r in _rows:
		var row := []
		row.resize(_cols)
		for c in _cols:
			row[c] = true
		_grid.append(row)

	# Growing-tree algorithm. Because every cell is visited exactly once and
	# connected by a single carved passage, the result is a "perfect" maze:
	# exactly one path between any two cells (so exactly one start->exit route),
	# full of dead ends and offshoots. Selecting the *newest* active cell yields
	# long corridors; selecting a *random* one yields many short branches/dead
	# ends. `branchiness` blends between the two.
	var visited := {}
	var active: Array[Vector2i] = []
	var start := Vector2i(0, 0)
	_grid[1][1] = false
	visited[start] = true
	active.append(start)

	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not active.is_empty():
		var index: int = randi() % active.size() if randf() < branchiness else active.size() - 1
		var cur: Vector2i = active[index]

		var neighbours: Array[Vector2i] = []
		for d in dirs:
			var n: Vector2i = cur + d
			if n.x >= 0 and n.x < w and n.y >= 0 and n.y < h and not visited.has(n):
				neighbours.append(n)

		if neighbours.is_empty():
			active.remove_at(index)  # fully explored -> becomes a dead end / junction
		else:
			var n: Vector2i = neighbours[randi() % neighbours.size()]
			# Knock out the wall between cur and n, and open n's cell.
			_grid[2 * cur.y + 1 + (n.y - cur.y)][2 * cur.x + 1 + (n.x - cur.x)] = false
			_grid[2 * n.y + 1][2 * n.x + 1] = false
			visited[n] = true
			active.append(n)


# --- Geometry --------------------------------------------------------------

func _build_geometry() -> void:
	var floor_w: float = _cols * cell_size
	var floor_d: float = _rows * cell_size
	var floor_center := Vector3((floor_w - cell_size) * 0.5, -0.5, (floor_d - cell_size) * 0.5)

	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	_maze_root.add_child(floor_body)

	var floor_shape := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(floor_w, 1.0, floor_d)
	floor_shape.shape = fbox
	floor_shape.position = floor_center
	floor_body.add_child(floor_shape)

	var floor_mesh := MeshInstance3D.new()
	var fmesh := BoxMesh.new()
	fmesh.size = Vector3(floor_w, 1.0, floor_d)
	floor_mesh.mesh = fmesh
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.16, 0.17, 0.2)
	fmat.roughness = 0.95
	floor_mesh.material_override = fmat
	floor_mesh.position = floor_center
	floor_body.add_child(floor_mesh)

	# Walls: one StaticBody for collision, one MultiMesh for efficient rendering.
	var wall_body := StaticBody3D.new()
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	_maze_root.add_child(wall_body)

	var wall_shape_res := BoxShape3D.new()
	wall_shape_res.size = Vector3(cell_size, wall_height, cell_size)

	var positions: Array[Vector3] = []
	for r in _rows:
		for c in _cols:
			if _grid[r][c]:
				var p := _grid_to_world(c, r, wall_height * 0.5)
				positions.append(p)
				var cs := CollisionShape3D.new()
				cs.shape = wall_shape_res
				cs.position = p
				wall_body.add_child(cs)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var wbox := BoxMesh.new()
	wbox.size = Vector3(cell_size, wall_height, cell_size)
	mm.mesh = wbox
	mm.instance_count = positions.size()
	for i in positions.size():
		mm.set_instance_transform(i, Transform3D(Basis(), positions[i]))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.3, 0.32, 0.42)
	wmat.roughness = 0.85
	mmi.material_override = wmat
	_maze_root.add_child(mmi)


func _place_player() -> void:
	_start_world = _cell_to_world(0, 0, 1.2)
	player.velocity = Vector3.ZERO
	player.global_position = _start_world


func _place_exit() -> void:
	var w: int = (_cols - 1) / 2
	var h: int = (_rows - 1) / 2
	_exit_world = _cell_to_world(w - 1, h - 1, 0.0)

	var beam := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(1.6, wall_height * 2.0, 1.6)
	beam.mesh = bmesh
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.2, 1.0, 0.45, 0.45)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.emission_enabled = true
	bmat.emission = Color(0.2, 1.0, 0.45)
	bmat.emission_energy_multiplier = 2.5
	beam.material_override = bmat
	beam.position = _exit_world + Vector3(0.0, wall_height, 0.0)
	_maze_root.add_child(beam)


# --- Enemies ---------------------------------------------------------------

func _spawn_enemy_groups() -> void:
	_enemies_remaining = 0
	var w: int = (_cols - 1) / 2
	var h: int = (_rows - 1) / 2

	var candidates: Array[Vector2i] = []
	for cy in h:
		for cx in w:
			var cell := Vector2i(cx, cy)
			if cell == Vector2i(0, 0) or cell == Vector2i(w - 1, h - 1):
				continue
			if absi(cx) + absi(cy) < min_spawn_distance_cells:
				continue  # keep the area around the start clear
			candidates.append(cell)
	candidates.shuffle()

	var groups: int = mini(base_group_count + (level - 1), candidates.size())
	var max_tier: int = clampi(level, 1, TIERS.size() - 1)

	for g in groups:
		var cell: Vector2i = candidates[g]
		var group_size: int = randi_range(min_group_size, max_group_size)
		for s in group_size:
			var tier: Dictionary = TIERS[randi_range(0, max_tier)]
			_spawn_enemy_at(cell, tier)


func _spawn_enemy_at(cell: Vector2i, tier: Dictionary) -> void:
	var enemy := enemy_scene.instantiate()
	enemies_root.add_child(enemy)
	var base := _cell_to_world(cell.x, cell.y, 1.0)
	enemy.global_position = base + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	enemy.died.connect(_on_enemy_died)
	if enemy.has_method("configure"):
		enemy.configure(tier["hp"], tier["speed"], tier["damage"], tier["points"], tier["color"], tier["scale"])
	_enemies_remaining += 1


func _on_enemy_died(pts: int) -> void:
	score += pts
	_enemies_remaining -= 1
	_update_hud()


# --- HUD / player signals --------------------------------------------------

func _on_player_health_changed(current: int, maximum: int) -> void:
	health_label.text = "HP  %d / %d" % [current, maximum]


func _on_player_ammo_changed(current: int, reserve: int) -> void:
	ammo_label.text = "AMMO  %d / %d" % [current, reserve]


func _on_player_died() -> void:
	_game_over = true
	message_label.text = "GAME OVER\nScore: %d   Level: %d\n\nPress ENTER to restart" % [score, level]
	message_label.visible = true


func _update_hud() -> void:
	score_label.text = "SCORE  %d" % score
	status_label.text = "LEVEL %d     ENEMIES %d" % [level, _enemies_remaining]


# --- Helpers ---------------------------------------------------------------

func _grid_to_world(col: int, row: int, y: float) -> Vector3:
	return Vector3(col * cell_size, y, row * cell_size)


func _cell_to_world(cx: int, cy: int, y: float) -> Vector3:
	return _grid_to_world(2 * cx + 1, 2 * cy + 1, y)
