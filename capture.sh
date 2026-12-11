#!/usr/bin/env bash
set -euo pipefail

cd "$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(pwd)"

: "${CAPTURE_URL:?Set CAPTURE_URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR}"

case "$CAPTURE_DIR" in
  "$PROJECT_DIR"/*) echo "CAPTURE_DIR must be outside the source project" >&2; exit 1 ;;
  *) ;;
esac

/usr/bin/time -p mkdir -p "$CAPTURE_DIR"

RUNTIME_DIR="${RUNTIME_DIR:-/home/runner/work/_temp/omgithub-runtime}"
RUNTIME="$HOME/.local/share/omgithub-playwright"

set +e
/usr/bin/time -p node <<'NODE'
(async () => {
const { createRequire } = require('node:module');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');

const runtime = process.env.HOME + '/.local/share/omgithub-playwright';
const load = createRequire(join(runtime, 'package.json'));
const { chromium } = load('playwright');
const config = JSON.parse(readFileSync(join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json'), 'utf8'));
if (process.platform === 'linux') process.env.DISPLAY ||= ':' + readFileSync(join(runtime, 'display'), 'utf8').trim();

const url = process.env.CAPTURE_URL;
const output = process.env.CAPTURE_DIR;
let browser;
let status = 0;

try {
  browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 });
  for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    const page = await browser.newPage({ viewport: { width, height } });
    page.setDefaultTimeout(30000);
    const defects = [];
    page.on('pageerror', error => defects.push(error.message));

    let response;
    try {
      response = await page.goto(url, { waitUntil: 'load', timeout: 45000 });
    } catch (error) {
      if (error.name === 'TimeoutError') { status = 75; throw error; }
      status = 75; throw error;
    }
    if (!response || !response.ok()) {
      const code = response ? response.status() : 0;
      throw Object.assign(new Error(`HTTP ${code} loading preview`), { exitCode: [408, 429, 500, 502, 503, 504].includes(code) ? 75 : 1 });
    }

    await page.locator('body').waitFor({ state: 'visible', timeout: 30000 });
    await page.evaluate(() => document.fonts.ready);
    await page.waitForTimeout(8000);

    await page.screenshot({ path: join(output, `final-${name}.png`), timeout: 30000 });
    await page.close();

    if (process.env.CAPTURE_STRICT === '1' && defects.length) {
      throw new Error(`Rendered page errors: ${defects.join('; ')}`);
    }
  }
} catch (error) {
  if (!status) status = error.exitCode || 1;
  console.error(error.message || error);
} finally {
  if (browser) await browser.close().catch(() => { status ||= 75; });
}

process.exitCode = status;
})();
NODE
status=$?
set -e

for name in desktop mobile; do
  file="$CAPTURE_DIR/final-$name.png"
  if [[ ! -s "$file" ]]; then
    echo "Missing or empty rendered screenshot: $file" >&2
    exit 1
  fi
done

exit "$status"
