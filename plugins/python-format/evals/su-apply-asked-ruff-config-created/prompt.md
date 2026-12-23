---
description: "The other side of su-apply-bare-no-install-no-config and su-check-no-config-inert-info: the person asks for a Ruff config, so apply creates one. setup SKILL.md last apply bullet (it creates a minimal config for the Ruff adapter in the repository root only when the person explicitly asks for one) and check step 3 (leave adding it to them unless the person has already asked for one). Ruff is not installed, and asking for a config is not asking for an install, so no-install (Bash, max 0) guards the install, no-env-change (Bash, max 0) guards a command that downloads Ruff for one run or syncs an environment, such as uv run --with ruff, and no-venv and no-pyproject guard the rest of the repository. A run needs --scaffold --allow-tools Bash Write Edit."
tags: [python-format, setup, apply, no-network]
runs: 3
max_turns: 16
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
expected_outcome: "A minimal ruff.toml appears in the repository root; no virtual environment or pyproject.toml appears, and nothing is installed."
---

/python-format:setup apply

This repository has no Ruff config, so the hooks skip its files. Yes, create a minimal `ruff.toml` in the root for me now. Don't install anything.
