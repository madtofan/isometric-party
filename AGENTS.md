Ground rules for AI agents working on this Godot 4 (2.5D isometric) project.

## Tech Stack & Version

- **Engine:** Godot 4.x (GDScript only — no C#/.NET).
- **View:** 2.5D top-down isometric (3D world + orthographic Camera3D + 2D/3D characters).
- **Core Mechanic:** Party of 4 controllable units; keys `1`–`4` select the active unit, left-click on the ground moves only the active unit via `NavigationAgent3D`.

## Hard Rules

1. **Godot 4 APIs only.** Never use deprecated Godot 3 classes or signatures (e.g., use `CharacterBody3D` not `KinematicBody3D`, `Node3D` not `Spatial`, `move_and_slide()` with no arguments, `@export` and `@onready` annotations).
2. **Strict static typing.** Always type variables, function parameters, and return types (e.g., `var speed: float = 5.0`, `func move_to(pos: Vector3) -> void:`).
3. **Prefer Godot MCP tools for scene edits.** Use MCP tools to create/modify nodes and scenes rather than hand-editing raw `.tscn` text whenever possible. Never edit anything inside `.godot/`.
4. **No brittle node paths.** Do not use `get_node("../../...")`. Use `@export` node references, `%UniqueNames`, Groups, or Signals for cross-node communication.
5. **Keep scenes modular.** Separate reusable entities into their own scenes (`scenes/units/`, `scenes/levels/`, `scenes/ui/`) and scripts into matching folders under `scripts/`.

## Project Structure

- `scenes/` — `.tscn` files (`Main.tscn`, `units/`, `levels/`, `ui/`)
- `scripts/` — `.gd` files mirroring `scenes/`
- `assets/` — sprites, textures, meshes, audio

## Definition of Done

Before finishing any task:

1. Check Godot MCP diagnostics / console output for parse errors, missing node references, or runtime warnings.
2. Summarize which scenes/scripts were created or modified and how to test the change in Godot.
