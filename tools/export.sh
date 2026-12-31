#!/bin/bash
# Builds dist/TreesAndTrolls-mac.zip and dist/TreesAndTrolls-windows.zip.
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; mkdir -p dist/win; touch dist/.gdignore
"$G" --headless --path . --export-release macOS dist/TreesAndTrolls-mac.zip || exit 1
"$G" --headless --path . --export-release Windows dist/win/TreesAndTrolls.exe || exit 1
(cd dist/win && zip -q9 ../TreesAndTrolls-windows.zip TreesAndTrolls.exe) && ls -lh dist/*.zip
