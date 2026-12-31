#!/bin/bash
# Builds dist/TreesAndTrolls-mac.zip and dist/TreesAndTrolls-windows.zip.
# The Mac game is signed when this Mac has a "Developer ID Application" certificate, and approved by Apple when a login
# is saved under the name in $NOTARY:  xcrun notarytool store-credentials trees-and-trolls
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; NOTARY=${NOTARY:-trees-and-trolls}; ZIP=dist/TreesAndTrolls-mac.zip; APP="dist/mac/Trees and Trolls.app"
mkdir -p dist/win dist/mac; touch dist/.gdignore
"$G" --headless --path . --export-release macOS $ZIP || exit 1
"$G" --headless --path . --export-release Windows dist/win/TreesAndTrolls.exe || exit 1
ID=$(security find-identity -v -p codesigning | grep "Developer ID Application" | grep -v REVOKED | head -1 | awk '{print $2}')
if [ -n "$ID" ]; then
  rm -rf "$APP"; ditto -x -k $ZIP dist/mac || exit 1
  codesign --force --options runtime --timestamp --sign "$ID" "$APP" && codesign --verify --deep --strict "$APP" || { echo "ERROR: signing failed"; exit 1; }
  ditto -c -k --keepParent "$APP" $ZIP || exit 1
  if xcrun notarytool history --keychain-profile "$NOTARY" >/dev/null 2>&1; then
    xcrun notarytool submit $ZIP --keychain-profile "$NOTARY" --wait --timeout 30m | tee dist/notary.txt
    grep -q "status: Accepted" dist/notary.txt && xcrun stapler staple "$APP" || { echo "ERROR: Apple did not approve the game"; exit 1; }
    ditto -c -k --keepParent "$APP" $ZIP || exit 1
    echo "Mac: signed and approved by Apple"
  else echo "Mac: signed, NOT approved by Apple (no login saved as $NOTARY)"; fi
else echo "Mac: NOT signed (no Developer ID certificate)"; fi
(cd dist/win && zip -q9 ../TreesAndTrolls-windows.zip TreesAndTrolls.exe) && ls -lh dist/*.zip
