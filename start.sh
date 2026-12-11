#!/usr/bin/env bash
set -euo pipefail

cd "$(cd "$(dirname "$0")" && pwd)"

PROJECT_DIR="$(pwd)"
DIST_DIR="$PROJECT_DIR/dist"
mkdir -p "$DIST_DIR"

# This is a static, prebuilt HTML application.
/usr/bin/time -p cp -f "$PROJECT_DIR/Ilha_Final_v95.html" "$DIST_DIR/index.html"

OPENCODE_WEB_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"
/usr/bin/time -p mkdir -p "$OPENCODE_WEB_DIR"
/usr/bin/time -p python3 - <<PY
import json
from pathlib import Path
metadata = {"project": "$PROJECT_DIR", "directory": "$DIST_DIR"}
Path("$OPENCODE_WEB_DIR/deployment-output.json").write_text(json.dumps(metadata), encoding="utf-8")
PY

PORT="${PORT:-3000}"
export PORT

# Serve in the foreground so the runtime controller can own the process lifecycle.
exec /usr/bin/time -p python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$DIST_DIR"
