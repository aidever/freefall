#!/bin/bash
set -euo pipefail
uv python install cpython-3.12-macos-aarch64-none --install-dir "$RUNNER_TEMP/cpython" --no-bin
py=$(find "$RUNNER_TEMP/cpython" -type f -name python3.12 | head -1)
root=$(dirname "$(dirname "$py")")
test -x "$py"
MACOSX_DEPLOYMENT_TARGET=14.0 uv pip install --python-version 3.12 --python-platform aarch64-apple-darwin --link-mode copy --target "$root/lib/python3.12/site-packages" .
cp LICENSE "$root/Freefall-LICENSE.txt"
cd app
MACOSX_DEPLOYMENT_TARGET=14.0 swift build --arch arm64 -c release --product FreefallApp
bin=$(MACOSX_DEPLOYMENT_TARGET=14.0 swift build --arch arm64 -c release --show-bin-path)
mkdir -p build/Freefall.app/Contents/{Resources,MacOS}
cp "$bin/FreefallApp" build/Freefall.app/Contents/MacOS/Freefall
cp Resources/Freefall-Info.plist build/Freefall.app/Contents/Info.plist
cp Resources/AppIcon.icns build/Freefall.app/Contents/Resources/
cd ..
app="$RUNNER_TEMP/Freefall.app"
mv app/build/Freefall.app "$app"
mv "$root" "$app/Contents/Resources/python"
codesign --force --options runtime --entitlements app/Resources/Freefall.entitlements --sign - "$app"
codesign --verify --strict "$app"
out="$PWD/Freefall-arm64.zip"
ditto -c -k --keepParent "$app" "$out"
cd "$RUNNER_TEMP"
mkdir "Test folder"
ditto -x -k "$out" "Test folder"
cd "Test folder"
codesign --verify --strict Freefall.app
py=Freefall.app/Contents/Resources/python/bin/python3.12
lipo Freefall.app/Contents/MacOS/Freefall -verify_arch arm64
lipo "$py" -verify_arch arm64
site=Freefall.app/Contents/Resources/python/lib/python3.12/site-packages
test -f "$site/freefall/cli.py"
test -d "$site/Quartz"
test -d "$site/ScreenCaptureKit"
find Freefall.app -type f \( -name '*.so' -o -name '*.dylib' \) -print0 | while IFS= read -r -d '' lib; do
  lipo "$lib" -verify_arch arm64
done
if [[ $(uname -m) != arm64 ]]; then exit 0; fi
"$py" -I -B -c 'import Quartz, ScreenCaptureKit, freefall.cli'
"$py" -I -B -m freefall.cli serve --host 127.0.0.1 --port 18997 --provider fake:demo < <(sleep 45) &
pid=$!
trap 'kill "$pid" || true' EXIT
for i in {1..30}; do
  if nc -z 127.0.0.1 18997; then echo 'Brain ready'; exit 0; fi
  kill -0 "$pid"
  sleep 1
done
exit 1
