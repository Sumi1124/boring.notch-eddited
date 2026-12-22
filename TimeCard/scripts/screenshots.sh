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
shoot empty punch "$OUT/none.json"
for page in punch records pay staff settings; do shoot "$page" "$page" "$OUT/sample.json"; done
