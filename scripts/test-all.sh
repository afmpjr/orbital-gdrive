#!/usr/bin/env bash
# Runs the full validation suite for orbital.gdrive: syntax check, Node tests,
# QML smoke/manifest checks, and QtTest offscreen pointer interaction tests.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

node --check "$ROOT_DIR/GDriveModel.js"
node --check "$ROOT_DIR/I18n.js"
python3 -m py_compile "$ROOT_DIR/cli/gdrive-status"
node --test "$ROOT_DIR/test/"
bash "$ROOT_DIR/test/test-gdrive-status.sh"
bash "$ROOT_DIR/test/test-install.sh"
bash "$ROOT_DIR/scripts/smoke-qml.sh"
bash "$ROOT_DIR/scripts/test-pointer-qml.sh"
