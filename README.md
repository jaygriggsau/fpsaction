# Mad Maze

A first-person shooter built with **Godot 4.6**. Every level drops you into a
**freshly generated random maze** patrolled by **groups of enemies of varying
toughness**. Light up the dark corridors with your flashlight, fight through the
groups, and find the glowing exit to descend into the next maze.

## Controls

| Action            | Input                |
| ----------------- | -------------------- |
| Move              | `W` `A` `S` `D`      |
| Sprint            | `Shift` (hold)       |
| Jump              | `Space`              |
| Look              | Mouse                |
| Fire              | Left Mouse Button    |
| Reload            | `R`                  |
| Free / recapture mouse | `Esc`           |
| Restart (on death)| `Enter`              |

## Objective

- Each level generates a new maze. You start in one corner; a **glowing green
  exit beam** sits in the opposite corner.
- Reach the exit to complete the level — the maze regenerates larger and the
  enemies get tougher. Reserve ammo is refilled as a reward.
- Enemies come in **groups** scattered through the maze and vary in HP:

| Tier    | HP  | Speed | Damage | Points | Look                |
| ------- | --- | ----- | ------ | ------ | ------------------- |
| Grunt   | 30  | fast  | 8      | 50     | small, orange       |
| Soldier | 70  | med   | 12     | 120    | normal, red         |
| Brute   | 150 | slow  | 18     | 320    | large, purple       |

Tougher tiers unlock as you go deeper.

## Running the game

1. Install [Godot 4.6](https://godotengine.org/download) (standard, GDScript build).
2. Open Godot, click **Import**, and select `project.godot` in this folder.
3. Press **F5** (or ▶ Play) to run. Main scene: `scenes/world.tscn`.

## Project structure

```
project.godot          # Project configuration & main scene
icon.svg               # App icon
scenes/
  world.tscn           # Entry point: environment, lighting, player, HUD
  player.tscn          # First-person player + camera + weapon + flashlight
  enemy.tscn           # Enemy (toughness configured per-instance at spawn)
scripts/
  world.gd             # Maze generation, enemy-group spawning, scoring, HUD, level flow
  player.gd            # Movement, mouse-look, hitscan weapon, health
  enemy.gd             # Pathing toward player, melee attack, damage, tier config
```

## How it works

- **Maze generation** (`world.gd`): a growing-tree algorithm carves a *perfect*
  maze on a grid stored at double resolution (cells at odd indices, walls
  between them at even indices). "Perfect" means every cell is reached by
  exactly one passage, so there is **exactly one path from start to exit**, and
  the maze is full of **dead ends and offshoots**. The exported `branchiness`
  (0–1) tunes the feel — low = long winding corridors, high = many short
  branches/dead ends (default 0.7). Walls render with a single
  `MultiMeshInstance3D` and collide via one `StaticBody3D`, so even large mazes
  stay cheap. A new maze is built every level and on every restart.
- **Enemy groups**: random open cells (away from the start) each host a small
  group of enemies; group count grows per level. Each enemy's tier is applied
  via `Enemy.configure()`, which sets HP/speed/damage/points and tints/scales
  the mesh — so one scene covers every tier.
- **Player**: standard FPS movement; firing does a `RayCast3D` hitscan from the
  camera. A `SpotLight3D` flashlight lights the way through the dark maze.

## Tuning

Gameplay values are exported on the scripts and editable in the Inspector:
maze size and growth, cell size, wall height, enemy group counts and sizes,
spawn spacing, and the enemy tier table (`TIERS` in `world.gd`).

## Known limitations / next ideas

- Enemies home in on the player in a straight line (with wall-sliding), so they
  can bunch against walls — adding a **NavigationRegion3D** baked over the maze
  would give them proper pathfinding.
- Possible additions: ranged enemies, pickups (health/ammo), minimap, sound,
  and a main menu / pause screen.
