.PHONY: lint format check verify

lint:
	gdlint scripts/

format:
	gdformat scripts/

check:
	godot --headless --quit --path .

verify: lint check
