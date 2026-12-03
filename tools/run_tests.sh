#!/usr/bin/env bash
# Runs the gdUnit4 suite headless. Usage: tools/run_tests.sh [res://tests/path]
# Needs GODOT_BIN pointing at a Godot 4.6 binary.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GODOT_BIN:?Set GODOT_BIN to your Godot 4.6 binary}"
"$GODOT_BIN" --headless --import --path . >/dev/null 2>&1 || true
# -c: run every test even after a failure (the command line runner otherwise
# stops a suite at its first failing test and hides the rest).
addons/gdUnit4/runtest.sh --godot_binary "$GODOT_BIN" --headless --ignoreHeadlessMode -c -a "${1:-res://tests}"
