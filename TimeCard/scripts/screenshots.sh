#!/bin/bash
# Launches the app from the built DMG with sample data and captures each page.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/dist/screenshots"
mkdir -p "$OUT"
hdiutil attach dist/TimeCard.dmg -nobrowse -mountpoint "$PWD/dist/mnt"
trap 'hdiutil detach "$PWD/dist/mnt" -force || true' EXIT

python3 - "$OUT/sample.json" <<'PY'
import json, sys, uuid
from datetime import datetime, timedelta, timezone
now = datetime.now(timezone.utc).replace(second=0, microsecond=0)
f = lambda d: d.strftime("%Y-%m-%dT%H:%M:%SZ")
u = lambda: str(uuid.uuid4()).upper()
staff = [dict(id=u(), name=n, hourlyWage=w, transportPerDay=t, archived=False)
         for n, w, t in [("サンプル 一郎", 1200, 500), ("サンプル 花子", 1350, 0), ("サンプル 次郎", 1150, 320)]]
shifts = []
def add(s, start, hours, brk, **kw):
    b = [dict(id=u(), start=f(start + timedelta(hours=1)), end=f(start + timedelta(hours=1, minutes=brk)))] if brk else []
    d = dict(id=u(), staffID=s["id"], start=f(start), breaks=b, hourlyWage=s["hourlyWage"], transportPerDay=s["transportPerDay"])
    if hours: d["end"] = f(start + timedelta(hours=hours))
    d.update(kw); shifts.append(d)
for day in (2, 3, 4):
    add(staff[0], now - timedelta(days=day), 10, 60)
    add(staff[1], now - timedelta(days=day), 7, 30, paidAt=f(now), paidAmount=8775)
add(staff[0], now - timedelta(hours=3), None, 30)
add(staff[1], now - timedelta(hours=2), None, 0)
shifts[-1]["breaks"] = [dict(id=u(), start=f(now - timedelta(minutes=10)))]
json.dump(dict(staff=staff, shifts=shifts, settings=dict(overtimeEnabled=True, nightEnabled=True, closingDay=31)),
          open(sys.argv[1], "w"), ensure_ascii=False)
PY

# Click through a real day: add staff, clock in, break, clock out, fix the record, pay.
FLOW="$OUT/flow.json"
start_app() {
  TIMECARD_DATA="$FLOW" "$PWD/dist/mnt/TimeCard.app/Contents/MacOS/TimeCard" -page "$1" -ApplePersistenceIgnoreState YES &
  APP_PID=$!
  sleep 5
}
stop_app() { kill "$APP_PID"; wait "$APP_PID" || true; }
click() { osascript scripts/click.applescript "$APP_PID" "$1"; sleep 1; }
check() { python3 -c "import json,sys; d=json.load(open('$FLOW')); s=d['shifts']; assert $1, d"; }

start_app staff
click staff-add
osascript -e 'tell application "System Events" to keystroke "Test"'
sleep 1
screencapture -x "$OUT/flow-staff.png"
click staff-save
check "d['staff'][0]['name'] == 'Test' and d['staff'][0]['hourlyWage'] == 1200"
stop_app

start_app punch
click clock-in
check "len(s) == 1 and 'end' not in s[0]"
click break-start
check "len(s[0]['breaks']) == 1"
click break-end
click clock-out
check "'end' in s[0]"
stop_app

# Backdate the shift so there is something to edit and pay.
python3 - "$FLOW" <<'PY'
import json, sys
from datetime import datetime, timedelta
d = json.load(open(sys.argv[1])); s = d["shifts"][0]
f = "%Y-%m-%dT%H:%M:%SZ"
end = datetime.strptime(s["end"], f)
s["start"] = (end - timedelta(hours=2)).strftime(f); s["breaks"] = []
json.dump(d, open(sys.argv[1], "w"))
PY
start_app records
click shift-edit
click break-add
screencapture -x "$OUT/flow-edit.png"
click shift-save
check "len(s[0]['breaks']) == 1 and s[0]['breaks'][0]['end'] > s[0]['breaks'][0]['start']"
stop_app

start_app pay
click pay-mark
screencapture -x "$OUT/flow-pay.png"
click "支払い済みにする"
check "s[0]['paidAmount'] >= 1200 and 'paidAt' in s[0]"
screencapture -x "$OUT/flow-paid.png"
stop_app
echo "Flow passed"

shoot() { # name, page, data file
  TIMECARD_DATA="$3" "$PWD/dist/mnt/TimeCard.app/Contents/MacOS/TimeCard" -page "$2" -ApplePersistenceIgnoreState YES &
  local pid=$!
  sleep 6
  kill -0 "$pid"
  osascript -e "tell application \"System Events\" to set frontmost of (first process whose unix id is $pid) to true" || true
  sleep 1
  screencapture -x "$OUT/$1.png"
  kill "$pid"
  wait "$pid" || true
}
for page in punch records pay staff; do shoot "empty-$page" "$page" "$OUT/none.json"; done
for page in punch records pay staff settings; do shoot "$page" "$page" "$OUT/sample.json"; done
