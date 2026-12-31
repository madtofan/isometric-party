# AGENTS.md

Ground rules for AI agents working on this Godot 4 (2.5D isometric, cross-platform) project.

## Tech Stack & Core Pillars

- **Engine:** Godot 4.x (GDScript only — no C#/.NET).
- **View:** 2.5D top-down isometric (3D world + orthographic Camera3D + 2D/3D units).
- **Platforms:** Desktop (Mouse/Keyboard), Gamepad (Controller), and Mobile (Touch).
- **Core Mechanics:**
  1. Party of 4 controllable units; player controls 1 active unit at a time while unselected units run autonomous FFXII-style Gambits.
  2. Live, schema-driven Tuning Dashboard for tweaking gameplay variables in real time.

## Hard Rules

1. **Godot 4 APIs only.** Never use deprecated Godot 3 classes or signatures (`CharacterBody3D`, `Node3D`, `move_and_slide()` with no args, `@export`, `@onready`).
2. **Strict static typing.** Always type all variables, parameters, and return types. Untyped declarations are treated as errors.
3. **No hardcoded gameplay constants.** Any tunable gameplay value (speeds, detection ranges, tick rates, attack ranges, cooldowns, camera zoom/angle) MUST be defined in `res://data/tuning_schema.json` with `label`, `category`, `type`, `default`, `min`, `max`, and `step`, and read via `TuningRegistry` (connecting to `value_changed` for live updates).
4. **No raw hardware input in gameplay scripts.** Never check `KEY_1` or `MOUSE_BUTTON_LEFT` inside `PartyManager` or `Unit`. Route all input through the `InputRouter` autoload and `InputMap` actions so Desktop, Gamepad, and Touch stay decoupled.
5. **UI must block 3D world clicks.** All interactive HUD and Dashboard controls must consume input properly (`mouse_filter`) so clicking/tapping UI never triggers floor movement raycasts.
6. **Prefer Godot MCP tools for scene edits.** Use MCP tools for creating/modifying nodes and scenes rather than hand-editing raw `.tscn` files when possible. Never touch `.godot/`.
7. **No brittle node paths.** Avoid `get_node("../../...")`. Use `@export`, `%UniqueNames`, Groups, or Signals.

## Project Structure

- `data/tuning_schema.json` — Single source of truth for all tunable variables and their min/max limits
- `autoloads/` — `tuning_registry.gd`, `input_router.gd`
- `resources/gambits/` — `gambit_rule.gd`, `gambit_profile.gd`, and `.tres` presets
- `scenes/` — `Main.tscn`, `units/`, `ui/`
- `scripts/` — `.gd` scripts mirroring `scenes/`
- `tests/` — GUT unit tests

## Definition of Done

Before finishing any task, follow `.agents/skills/godot-verify/SKILL.md` (`gdlint`, Godot MCP diagnostics, headless boot check, and GUT tests if present).
