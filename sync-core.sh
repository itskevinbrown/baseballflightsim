#!/usr/bin/env bash
# Copies the shared C++ core into each language package's src/core/ tree.
# Run this whenever core/ changes. Output directories are gitignored (derived).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")" && pwd)"
CORE_SRC="$REPO_ROOT/core/src"
CORE_INC="$REPO_ROOT/core/include"

copy_to() {
  local dest_core="$1/src/core"
  mkdir -p "$dest_core"
  cp "$CORE_SRC"/*.cpp "$dest_core/"
  cp "$CORE_INC"/*.h   "$dest_core/"
}

copy_to "$REPO_ROOT/r-pkg"
# copy_to "$REPO_ROOT/py-pkg"   # uncomment when a Python binding is added

echo "Core synced."
