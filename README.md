# FPS Action

A first-person **wave-survival arena shooter** built with **Godot 4.6**.

Survive escalating waves of enemies that chase you down. Each wave spawns more
foes than the last. Rack up score, stay alive.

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

## Running the game

1. Install [Godot 4.6](https://godotengine.org/download) (standard, GDScript build).
2. Open Godot, click **Import**, and select the `project.godot` file in this folder.
3. Press **F5** (or the ▶ Play button) to run.

The main scene is `scenes/world.tscn`.

## Project structure

```
project.godot          # Project configuration & main scene
icon.svg               # App icon
scenes/
  world.tscn           # Arena, lighting, HUD, game manager (entry point)
  player.tscn          # First-person player + camera + weapon
  enemy.tscn           # Chaser enemy
scripts/
  world.gd             # Wave spawning, scoring, HUD, restart
  player.gd            # Movement, mouse-look, hitscan weapon, health
  enemy.gd             # Pathing toward player, melee attack, damage
```

## How it works

- **Player** (`CharacterBody3D`): standard FPS movement with gravity and jump.
  Mouse-look yaws the body and pitches the head. Firing does a `RayCast3D`
  hitscan from the camera; enemies in the `enemies` group take damage. The
  weapon has a magazine, reserve ammo, and timed reload.
- **Enemy** (`CharacterBody3D`): finds the player via the `player` group, walks
  toward it, and melee-attacks on a cooldown once in range. Takes hitscan
  damage and awards points on death.
- **World** (`Node3D`): spawns enemies in a ring around the player each wave,
  scaling the count up over time, tracks score, drives the HUD, and reloads the
  scene on game over.

## Tuning

Most gameplay values are exported on the scripts, so you can tweak them in the
Godot Inspector without touching code — player speed, damage, fire rate,
enemy health/speed, wave size, spawn radius, and time between waves.

## Next ideas

- Multiple enemy types (ranged, fast, tank)
- Pickups (health, ammo, weapons)
- Sound effects and music
- A main menu and pause screen
- Navigation mesh pathing so enemies route around obstacles
