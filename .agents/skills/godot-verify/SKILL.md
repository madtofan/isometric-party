---
name: godot-verify
description: Deterministic verification loop for Godot 4 scenes and GDScript using gdlint, Godot MCP diagnostics, and headless checks.
---

# Godot Verification Skill

Before marking any task complete, run this exact verification loop:

1. **Lint GDScript:** Run `gdlint scripts/` (fix any style or static issues reported).
2. **Check Live Editor Diagnostics (MCP):** Use the Godot MCP tools to inspect the Output log and GDScript LSP diagnostics for parse errors, missing node paths, or runtime warnings.
3. **Headless Boot Check:** Run `godot --headless --quit --path .` and confirm it exits cleanly with zero script errors.
4. **Unit Tests (if `tests/` exists):** Run `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests -gexit` and confirm all tests pass.

If any step fails, fix the root cause and re-run the loop before handing control back to the user.
