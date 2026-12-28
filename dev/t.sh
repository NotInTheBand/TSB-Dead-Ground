#!/bin/sh
exec "${GODOT:-godot}" --headless --no-header --path "$(dirname "$0")/.." --script "$@"
