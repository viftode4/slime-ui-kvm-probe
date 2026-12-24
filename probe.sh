#!/usr/bin/env bash
# Idle revlog probe: boot-independent, one shell. Made by SLIME
set +e
DB=/data/data/com.ichi2.anki/databases
rv() {
  rm -rf /tmp/rv && mkdir -p /tmp/rv
  for f in collection.anki2 collection.anki2-wal; do
    adb pull "$DB/$f" /tmp/rv/ >/dev/null 2>&1
  done
  if [ -f /tmp/rv/collection.anki2 ]; then
    python3 -I -c "import sqlite3;print('revlog', sqlite3.connect('/tmp/rv/collection.anki2').execute('select count(*) from revlog').fetchone()[0])" 2>&1 || echo "revlog: query failed"
  else
    echo "revlog: no collection file"
  fi
}
# tap the first-run buttons by visible text until a collection exists
tapthrough() {
  for i in $(seq 1 15); do
    adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1
    adb pull /sdcard/u.xml /tmp/u.xml >/dev/null 2>&1
    xy=$(python3 -I - <<'PY'
import re,sys
try:
    s=open('/tmp/u.xml',encoding='utf8').read()
except Exception:
    sys.exit(0)
want=('get started','continue','ok','next','allow','done','skip','got it','start')
for m in re.finditer(r'<node[^>]*>', s):
    n=m.group(0)
    t=re.search(r'text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if t and b and t.group(1).strip().lower() in want:
        x1,y1,x2,y2=map(int,b.groups())
        print((x1+x2)//2,(y1+y2)//2); break
PY
)
    if [ -n "$xy" ]; then
      echo "tap $xy"; adb shell input tap $xy; sleep 3
    else
      sleep 3
    fi
    adb shell ls $DB/collection.anki2 >/dev/null 2>&1 && { echo "collection present after $i rounds"; return; }
  done
  echo "no collection after tap-through"
  echo "--- clickable/text nodes on last screen ---"
  python3 -I - <<'PY2'
import re
try:
    s=open('/tmp/u.xml',encoding='utf8').read()
except Exception as e:
    print('no xml', e); raise SystemExit
for m in re.finditer(r'<node[^>]*>', s):
    n=m.group(0)
    t=re.search(r'text="([^"]*)"',n); r=re.search(r'resource-id="([^"]*)"',n)
    c=re.search(r'clickable="(true|false)"',n); b=re.search(r'bounds="([^"]*)"',n)
    if (t and t.group(1)) or (c and c.group(1)=='true'):
        print('text=%r rid=%r click=%s bounds=%s' % (t.group(1) if t else '', r.group(1) if r else '', c.group(1) if c else '', b.group(1) if b else ''))
PY2
}
adb devices
adb shell getprop sys.boot_completed
adb root >/dev/null 2>&1; sleep 2; adb wait-for-device; adb shell id | cut -c1-40
curl -fsSL -o /tmp/ankidroid.apk https://github.com/ankidroid/Anki-Android/releases/download/v2.25.3/variant-abi-AnkiDroid-2.25.3-x86_64.apk
adb install -r /tmp/ankidroid.apk; echo "install rc=$?"
adb shell appops set com.ichi2.anki MANAGE_EXTERNAL_STORAGE allow; adb shell pm grant com.ichi2.anki android.permission.READ_EXTERNAL_STORAGE; adb shell pm grant com.ichi2.anki android.permission.WRITE_EXTERNAL_STORAGE; adb shell pm grant com.ichi2.anki android.permission.POST_NOTIFICATIONS; echo "appops/grant rc=$?"
adb shell monkey -p com.ichi2.anki -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 8
for i in 1 2 3; do adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb pull /sdcard/u.xml /tmp/u.xml >/dev/null 2>&1; if grep -q 'aerr_wait' /tmp/u.xml; then echo "dismiss launcher ANR (wait)"; adb shell input tap 540 1359; sleep 3; fi; done
adb shell am start -n com.ichi2.anki/.IntroductionActivity >/dev/null 2>&1; echo "am start rc=$?"; sleep 6
tapthrough
adb shell dumpsys activity activities | grep -o 'topResumedActivity=[^ ]*' | head -1
rv; echo "t0 $(date -u +%H:%M:%S)"
sleep 120
rv; echo "t1 $(date -u +%H:%M:%S)"
adb shell ls -l $DB 2>&1 | head -5
