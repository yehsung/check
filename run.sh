#!/bin/bash
# 공개된 앱으로만 돈다. 운영 서버로 못 나가게 막고, 진짜 주소로 확인한 뒤에만 앱을 켠다. 한 번 막으면 끝까지 풀지 않는다.
set -uo pipefail; [ -n "${GITHUB_ACTIONS:-}" ] || { echo "클라우드 맥에서만 돌린다"; exit 9; }
OUT="$1"; mkdir -p "$OUT"; T="$RUNNER_TEMP/btn"; mkdir -p "$T"; HOST=xfnhfjvubetkdnfkfljg.supabase.co
for v in 0.4.13 0.4.15; do curl -fsSL --retry 3 -o "$T/$v.zip" "https://github.com/yehsung/check/releases/download/v$v/aing-check.zip" || exit 2; done
sudo automationmodetool enable-automationmode-without-authentication > "$OUT/perm.txt" 2>&1 || true
XB=(-project InviteButton.xcodeproj -scheme InviteUI -destination platform=macOS -derivedDataPath "$T/dd")
xcodebuild build-for-testing "${XB[@]}" > "$OUT/build.log" 2>&1 || { tail -30 "$OUT/build.log"; exit 3; }
printf 'block return out quick proto { tcp udp } from any to { 104.16.0.0/13, 104.24.0.0/14, 172.64.0.0/13, 162.158.0.0/15, 188.114.96.0/20, 2606:4700::/32, 2a06:98c0::/29, 160.79.104.0/21, 2607:6bc0::/48 }\n' > "$T/pf.conf"
sudo pfctl -q -f "$T/pf.conf"; sudo pfctl -q -e 2>/dev/null; sudo pfctl -s info 2>/dev/null | grep -q 'Status: Enabled' || { echo "pf 안 켜짐"; exit 4; }
REAL=
for ip in $(dig +short A "$HOST" @1.1.1.1; dig +short A "$HOST" @8.8.8.8; dig +short A "$HOST"); do
  case "$ip" in [0-9]*.[0-9]*.[0-9]*.[0-9]*) REAL=1
    if curl -sSk -m 5 -o /dev/null --noproxy '*' --connect-to "$HOST:443:$ip:443" "https://$HOST/" 2>/dev/null; then echo "운영 서버가 안 막힘 — 그만둠"; exit 5; fi;;
  esac
done
[ -n "$REAL" ] || { echo "운영 주소를 못 풀어 막혔는지 확인 못 함 — 그만둠"; exit 5; }
if curl -s -m 8 -o /dev/null "https://$HOST/"; then echo "운영 서버가 안 막힘 — 그만둠"; exit 5; fi
curl -s -m 10 -o /dev/null https://github.com/ || { echo "인터넷이 통째로 끊겨 막힌 것을 가릴 수 없음"; exit 5; }
echo "운영 서버 막힘 확인"
python3 -m http.server 8123 --bind 127.0.0.1 -d page > /dev/null 2>&1 & WEBSRV=$!
LS=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
defaults write kingcheck check.firstRun.popoverShown -bool true
echo "macOS $(sw_vers -productVersion)"; defaults read /Applications/Safari.app/Contents/Info CFBundleShortVersionString; defaults read "/Applications/Google Chrome.app/Contents/Info" CFBundleShortVersionString
APP=/Applications/aing-check.app; bad=0; seen=0
stop() { pkill -f "$APP/Contents/MacOS" 2>/dev/null; sleep 3; if pgrep -f "$APP/Contents/MacOS" > /dev/null; then pkill -9 -f "$APP/Contents/MacOS"; sleep 1; fi; }
one() { # 브라우저 이름, 묶음 이름, 상황, 기대, 답, 시작(on = 켜 두고 누름)
  local tag="$3-$1"; echo "== $tag"
  if [ "$1" = chrome ]; then open -na "Google Chrome" --args --no-first-run --no-default-browser-check --use-mock-keychain --user-data-dir="$T/chrome-$3" --window-size=900,600 --window-position=20,60 http://127.0.0.1:8123/; else open -a Safari http://127.0.0.1:8123/; fi
  sleep 6; seen=$((seen+1))
  TEST_RUNNER_WEB="$2" TEST_RUNNER_TAG="$tag" TEST_RUNNER_EXPECT="$4" TEST_RUNNER_ANSWER="$5" TEST_RUNNER_START="$6" xcodebuild test-without-building "${XB[@]}" -resultBundlePath "$T/$tag.xcresult" > "$OUT/$tag.log" 2>&1 || { bad=$((bad+1)); echo "BTN $tag · 기대와 다름"; }
  grep -E '^BTN|error:' "$OUT/$tag.log" | cut -c1-900
  xcrun xcresulttool export attachments --path "$T/$tag.xcresult" --output-path "$OUT/$tag" > /dev/null 2>&1
  pkill -x Safari; pkill -x "Google Chrome"; sleep 2
}
put() { # 앱을 지우고(등록도 푼다) 고른 판을 넣는다. 압축은 넣을 때 풀어, 앱이 없는 상황에 등록이 남지 않게 한다.
  stop; if [ -d "$APP" ]; then "$LS" -u "$APP" 2>/dev/null; rm -r "$APP"; fi
  [ -n "$1" ] || return 0
  ditto -xk "$T/$1.zip" "$T/x-$1"; ditto "$T/x-$1/aing-check/aing-check.app" "$APP"; "$LS" -u "$T/x-$1/aing-check/aing-check.app" 2>/dev/null; rm -r "$T/x-$1"; "$LS" -f "$APP"
  echo "넣은 앱 $(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist") · $(codesign -dv "$APP" 2>&1 | grep -E '^TeamIdentifier')"
}
B=(safari:com.apple.Safari); [ -d "/Applications/Google Chrome.app" ] && B+=(chrome:com.google.Chrome) || { echo "크롬 없음"; bad=$((bad+1)); }
each() { for b in "${B[@]}"; do stop; if [ "$3" = on ]; then open -g "$APP"; sleep 8; fi; one "${b%%:*}" "${b#*:}" "$1" "$2" "$4" "$3"; done; }
put ""; each none closed off allow
put 0.4.13; each old0413 closed off allow
put 0.4.15; each new-deny closed off deny
each new-cold open off allow
each new-running open on allow
stop; kill $WEBSRV
echo "본 상황 $seen · 기대와 다른 것 $bad"; [ $bad = 0 ]
