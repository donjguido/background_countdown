#!/bin/bash
# Runs the built app for a few seconds against a throwaway settings file and checks that it
# starts, writes the starter file, picks up an outside edit (as Claude would make), and survives a broken file.
set -euo pipefail
cd "$(dirname "$0")/.."

BIN="dist/Background Countdown.app/Contents/MacOS/BackgroundCountdown"
TMP="$(mktemp -d)"
SETTINGS="$TMP/clocks.json"

"$BIN" --settings "$SETTINGS" --no-welcome &
PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT

alive() { kill -0 "$PID" 2>/dev/null || { echo "FAIL: the app quit or crashed ($1)"; exit 1; }; }

sleep 8
alive "starting up"
test -f "$SETTINGS" || { echo "FAIL: no starter settings file"; exit 1; }
python3 - "$SETTINGS" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
clocks = doc["clocks"]
assert len(clocks) == 2, clocks
for c in clocks:
    for key in ("id", "title", "date", "x", "y", "countFrom"):
        assert key in c, (key, c)
print("Starter file OK:", [c["title"] for c in clocks])
PY

echo "== Editing the file from outside, as Claude would"
python3 - "$SETTINGS" <<'PY'
import json, sys
doc = json.load(open("examples/clocks.json"))
doc["clocks"].append({"title": "Added by Claude", "date": "2031-01-01", "color": "pink"})
json.dump(doc, open(sys.argv[1], "w"), indent=2, ensure_ascii=False)
PY
sleep 4
alive "reloading an edited file"
python3 - "$SETTINGS" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
new = [c for c in doc["clocks"] if c["title"] == "Added by Claude"][0]
assert "id" in new and "x" in new and "countFrom" in new, new
lisbon = [c for c in doc["clocks"] if c["id"] == "lisbon"][0]
assert lisbon["x"] == 60 and lisbon["y"] == 80, lisbon
assert lisbon["note"].startswith("Flight"), lisbon
print("Outside edit picked up; new clock was given an id and a place; existing clocks kept theirs")
PY

echo "== Breaking the file on purpose"
echo '{"clocks": [ {"title": "oops",, } ]' > "$SETTINGS"
sleep 3
alive "reading a broken file"
grep -q oops "$SETTINGS" || { echo "FAIL: the app overwrote a broken file"; exit 1; }
echo "Broken file left alone for the person to fix"

kill "$PID"
echo "Smoke test passed"
