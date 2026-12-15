#!/bin/bash
set -euo pipefail
test "$(uname -m)" = arm64
uv python install 3.12 --install-dir "$RUNNER_TEMP/cpython" --no-bin
py=$(find "$RUNNER_TEMP/cpython" -type f -name python3.12 | head -1)
root=$(dirname "$(dirname "$py")")
test -x "$py"
uv pip install --python "$py" --target "$root/lib/python3.12/site-packages" .
"$py" -I -B -m freefall.cli --version
app/scripts/bundle.sh
app="$RUNNER_TEMP/Freefall.app"
mv app/build/Freefall.app "$app"
mv "$root" "$app/Contents/Resources/python"
codesign --force --options runtime --entitlements app/Resources/Freefall.entitlements --sign - "$app"
codesign --verify --strict "$app"
out="$PWD/Freefall-$(uname -m).zip"
ditto -c -k --keepParent "$app" "$out"
cd "$RUNNER_TEMP"
mkdir "Test folder"
ditto -x -k "$out" "Test folder"
cd "Test folder"
codesign --verify --strict Freefall.app
py=Freefall.app/Contents/Resources/python/bin/python3.12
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
