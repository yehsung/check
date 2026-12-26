#!/bin/bash
# 옛 판에서 근무 중에 [지금 업데이트]를 누르고 바뀌기 전에 강제 종료했을 때 근무 줄이 그대로 올라가는지 실제 앱으로 본다. 사용: run.sh <옛 앱> <새 앱>   (결과: $OUT)
# 두 앱은 누구나 받는 공개 릴리스 그대로다. 바깥 길을 셋으로 막고(가짜 서버 주소 · 프록시 · pf) 막힌 것을 확인한 뒤에만 켠다.
set -uo pipefail
OLD="$1"; NEW="$2"; HOST=xfnhfjvubetkdnfkfljg.supabase.co; APP=/Applications/aing-check.app
HERE="$(cd "$(dirname "$0")" && pwd)"; T="$RUNNER_TEMP/up"; mkdir -p "$T/old" "$T/q" "$OUT/q" "$OUT/shots"
info() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null; }
BUNDLE="$(info "$OLD" CFBundleIdentifier)"; EXE="$(info "$OLD" CFBundleExecutable)"
for a in "$OLD" "$NEW"; do echo "$(info "$a" CFBundleShortVersionString) ($(info "$a" CFBundleVersion)) $(info "$a" CFBundleIdentifier) $(codesign -dv "$a" 2>&1 | grep TeamIdentifier)"; done | tee "$OUT/app.txt"
[ "$BUNDLE" = "$(info "$NEW" CFBundleIdentifier)" ] || { echo "::error::두 판의 앱 이름표가 다르다"; exit 1; }
xcodebuild build-for-testing -project "$HERE/MacUpgrade.xcodeproj" -scheme UITests -destination 'platform=macOS' -derivedDataPath "$T/dd" > "$OUT/build.log" 2>&1 || { tail -n 40 "$OUT/build.log"; exit 1; }
cd "$T"
cat > quit.swift <<'S'
import AppKit
let done = NSRunningApplication.runningApplications(withBundleIdentifier: CommandLine.arguments[1]).map { $0.terminate() }
print("보통 종료 부탁", done); RunLoop.main.run(until: Date().addingTimeInterval(0.5))
S
xcrun swiftc -o quit quit.swift || exit 1

unseal() {   # 앱을 먼저 끄고, 다 꺼진 것을 본 뒤에만 막은 것을 푼다. 안 꺼지면 막은 채로 둔다
  local n left=1; pkill -x xcodebuild; pkill -f UITests-Runner; for n in 1 2 3 4 5; do pkill -9 -x check; pkill -9 -f 'aing-check.app/Contents/MacOS/'; sleep 1; pgrep -x check > /dev/null || pgrep -f 'aing-check.app/Contents/MacOS/' > /dev/null || { left=; break; }; done
  [ -z "$left" ] || { echo "::error::앱이 안 꺼져 막은 채로 둔다" | tee -a "$OUT/unseal.txt"; return; }
  echo "$(date -u +%H:%M:%S) 앱 꺼짐 확인(남은 프로세스 $(pgrep -f 'aing-check.app/Contents/MacOS/' | wc -l | tr -d ' ')개) · 막기 $(sudo pfctl -s info 2>/dev/null | grep -o 'Status: [A-Za-z]*')" | tee -a "$OUT/unseal.txt"
  for service in $(networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' | tr ' ' '~'); do sudo networksetup -setsecurewebproxystate "${service//\~/ }" off; sudo networksetup -setwebproxystate "${service//\~/ }" off; done
  sudo pfctl -q -d 2>/dev/null
  echo "$(date -u +%H:%M:%S) 막기 풂 · 막기 $(sudo pfctl -s info 2>/dev/null | grep -o 'Status: [A-Za-z]*') · 앱 프로세스 $(pgrep -f 'aing-check.app/Contents/MacOS/' | wc -l | tr -d ' ')개" | tee -a "$OUT/unseal.txt"
}
trap unseal EXIT

# ── 바깥 길 막기 ──
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -keyout key.pem -out cert.pem -subj "/CN=$HOST" -addext "subjectAltName=DNS:$HOST" -addext "extendedKeyUsage=serverAuth" 2>/dev/null || exit 1
sudo security authorizationdb write com.apple.trust-settings.admin allow
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain cert.pem || exit 1
printf '127.0.0.1 %s\n::1 %s\n' "$HOST" "$HOST" | sudo tee -a /etc/hosts > /dev/null
sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder || true
LOG="$OUT/server.jsonl"; : > "$LOG"; chmod 666 "$LOG"
sudo /usr/bin/python3 -I "$HERE/fake_server.py" "$T/cert.pem" "$T/key.pem" "$LOG" > "$OUT/server.log" 2>&1 &
for _ in $(seq 1 30); do curl -s -m 2 "https://$HOST/anything" | grep -q fake_server && break; sleep 1; done
curl -sS -m 5 "https://$HOST/anything" | grep -q fake_server || { echo "::error::가짜 서버가 답하지 않음"; cat "$OUT/server.log"; exit 1; }
printf 'block return out quick proto { tcp udp } from any to { 104.16.0.0/13, 104.24.0.0/14, 172.64.0.0/13, 162.158.0.0/15, 188.114.96.0/20, 2606:4700::/32, 2a06:98c0::/29 }\n' > pf.conf
sudo pfctl -q -f pf.conf; sudo pfctl -q -e 2>/dev/null
sealed() {   # 운영 서버의 진짜 주소로 정말 못 나가는가. 확인하지 못해도 '샜다'로 친다.
  local ip seen=; sudo pfctl -s info 2>/dev/null | grep -q 'Status: Enabled' || { echo "pf 꺼짐"; return 1; }
  for ip in $(dig +short A "$HOST" @1.1.1.1; dig +short A "$HOST" @8.8.8.8); do
    case "$ip" in [0-9]*.[0-9]*.[0-9]*.[0-9]*) seen=1; curl -sSk -m 5 -o /dev/null --noproxy '*' --connect-to "$HOST:443:$ip:443" "https://$HOST/" 2>/dev/null && { echo "진짜 주소에 닿음"; return 1; };; esac
  done; [ -n "$seen" ] || { echo "운영 주소를 못 풂"; return 1; }
}
sealed || { echo "::error::막기를 확인 못 함 — 앱을 켜지 않는다"; exit 1; }
echo "켜기 전 막기 확인: 운영 서버의 진짜 주소로 못 나감" | tee "$OUT/seal.txt"
networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' | while read -r service; do
  sudo networksetup -setsecurewebproxy "$service" 127.0.0.1 444 < /dev/null; sudo networksetup -setwebproxy "$service" 127.0.0.1 444 < /dev/null
done
sleep 2; scutil --proxy >> "$OUT/seal.txt"
curl -sS -m 5 -x http://127.0.0.1:444 "https://$HOST/through-proxy" | grep -q fake_server || { echo "::error::프록시가 답하지 않음"; exit 1; }

sudo automationmodetool enable-automationmode-without-authentication > "$OUT/perm.txt" 2>&1 || true
defaults write com.apple.universalaccess reduceMotion -bool false 2>/dev/null
defaults write com.apple.dock autohide -bool true; killall Dock 2>/dev/null
defaults write "$BUNDLE" check.work.autoStartEnabled -bool false   # 저절로 시작하는 근무가 섞이지 않게
screencapture -v -k -V 1000 "$OUT/screen.mov" > "$OUT/screencapture.log" 2>&1 < /dev/null & REC=$!
T0=$(date +%s); say() { echo "[$(( $(date +%s) - T0 ))초] $*" | tee -a "$OUT/story.txt"; }

# ── 도구 ──
qa() { curl -sS -m 5 -X POST "https://$HOST/qa/$1"; }
pid() { pgrep -x "$EXE" | head -1; }
gone() { for _ in $(seq 1 $(( $1 * 5 ))); do [ -z "$(pid)" ] && return 0; sleep 0.2; done; return 1; }
launch() { open -a "$APP" --args -AppleLanguages "(ko)" -AppleLocale ko_KR; sleep 5; }
ver() { echo "$(info "$APP" CFBundleShortVersionString)($(info "$APP" CFBundleVersion))"; }
use() { local was="없음"; [ -e "$APP" ] && was="$(ver)"; [ -z "$(pid)" ] || { say "::error::앱이 아직 켜져 있다"; kill -KILL "$(pid)"; sleep 1; }; [ -e "$APP" ] && mv "$APP" "$T/old/$(date +%s%N).app"; ditto "$1" "$APP"; WANT="$(ver)"; say "앱 바꿈 $was → $WANT"; }
same() { [ "$(ver)" = "$WANT" ] && say "판 그대로 $WANT" || { say "::error::시험 중에 판이 바뀜 $WANT → $(ver)"; echo "RESULT|판 바뀜|$WANT|$(ver)" >> "$OUT/result.txt"; }; }
N=0
act() {   # 사람처럼 누르기 한 묶음
  N=$((N + 1)); local r="$OUT/r$N.xcresult"
  TEST_RUNNER_UP_BUNDLE="$BUNDLE" TEST_RUNNER_UP_SERVER_LOG="$LOG" TEST_RUNNER_UP_ACTIONS="$1" xcodebuild test-without-building -project "$HERE/MacUpgrade.xcodeproj" -scheme UITests \
    -destination 'platform=macOS' -derivedDataPath "$T/dd" -resultBundlePath "$r" > "$OUT/act$N.log" 2>&1
  grep -a '^PLAY' "$OUT/act$N.log" | sed "s/^/  $N /" | tee -a "$OUT/story.txt"
  xcrun xcresulttool export attachments --path "$r" --output-path "$OUT/shots/$N" > /dev/null 2>&1; mv "$r" "$T/old/"
}
dump() { same; defaults export "$BUNDLE" "$T/q/$1.plist"; python3 -I "$HERE/judge.py" queue "$T/q/$1.plist" | tee -a "$OUT/story.txt"; }   # 앱 설정 전체는 결과에 담지 않는다
drained() {   # 새 판이 줄을 다 보낼 때까지(두 분까지)
  local s; s=$(date +%s)
  while [ $(( $(date +%s) - s )) -lt 120 ]; do defaults read "$BUNDLE" check.workQueue.pending > /dev/null 2>&1 || { say "줄이 비었다 — 켠 뒤 $(( $(date +%s) - s ))초"; return 0; }; sleep 1; done
  say "두 분이 지나도 줄이 남았다"; dump "left-$1"
}
compare() { same; qa rows > "$OUT/q/$1.json"; python3 -I "$HERE/judge.py" compare "$T/q/$2.plist" "$OUT/q/$1.json" "$LOG" "$SINCE" "$1" | tee -a "$OUT/story.txt" "$OUT/result.txt"; }
ready() {   # 옛 판을 문이 열린 채 켜고 로그인된 첫 화면까지 간 다음 문을 닫는다
  say "━━ $1"; [ -z "$(pid)" ] || { kill -KILL "$(pid)"; gone 5; }
  use "$OLD"; [ -f "$T/base.plist" ] && { defaults delete "$BUNDLE"; defaults import "$BUNDLE" "$T/base.plist"; }
  qa gate_off > /dev/null; qa reset > /dev/null; launch; act "ensure"; qa gate_on > /dev/null; SINCE=$(date +%s); say "문 닫음"
}
upgrade() { use "$NEW"; SINCE=$(date +%s); launch; drained "$1"; }

ULOG=~/Library/Logs/aing-check-update.log; NEWV="$(info "$NEW" CFBundleShortVersionString)($(info "$NEW" CFBundleVersion))"
result() { echo "RESULT|$*" | tee -a "$OUT/result.txt" "$OUT/story.txt"; }
watch() {   # watch <옛 pid> <이름> — 끄라고 한 때 · 옛 앱이 꺼진 때 · 새 앱이 저절로 켜진 때. 옛 앱이 꺼진 바로 뒤의 줄도 뜬다. 앱은 켜지 않는다
  local p t0 asked= off=; t0=$(perl -MTime::HiRes=time -e 'print time'); since() { perl -MTime::HiRes=time -e 'printf "%.1f", time - $ARGV[0]' "$t0"; }
  for _ in $(seq 1 3000); do p="$(pid)"
    [ -n "$asked" ] || { grep -qs '앱 종료 요청' "$ULOG" && { asked=1; echo "$(since)초 끄라고 함"; }; }
    [ -n "$off" ] || [ "$p" = "$1" ] || { off=1; defaults export "$BUNDLE" "$T/q/$2-gone.plist"; echo "$(since)초 옛 앱 꺼짐"; }
    [ -z "$p" ] || [ "$p" = "$1" ] || { echo "$(since)초 새 앱 켜짐 $(ver)"; return; }; sleep 0.1; done
}
press() {   # press <이름> — 누르기 전의 줄을 뜨고 [지금 업데이트]를 누른 뒤 새 판이 켜질 때까지 본다
  local p0 w; dump "$1-before"; p0="$(pid)"; [ -e "$ULOG" ] && mv "$ULOG" "$T/old/$1-앞.log"; [ -e ~/Library/Caches/kingcheck/update.state ] && mv ~/Library/Caches/kingcheck/update.state "$T/old/$1-앞.state"; SINCE=$(date +%s); watch "$p0" "$1" > "$OUT/when-$1.txt" & w=$!
  act "tap 지금 업데이트;wait 4"; wait "$w"; WANT="$NEWV"; cp "$ULOG" "$OUT/update-$1.log"; cat "$OUT/when-$1.txt" | tee -a "$OUT/story.txt"
  result "$1|$(ver)|pid ${p0:-없음} → $(pid)|$(grep -q '강제 종료' "$OUT/update-$1.log" && echo '20초 기다린 뒤 강제로 끔' || echo '스스로 꺼짐')|$(tr '\n' ' ' < "$OUT/when-$1.txt")|서명 $(codesign --verify --deep --strict "$APP" 2>/dev/null && echo 맞음 || echo 틀림)"
  python3 -I "$HERE/judge.py" queue "$T/q/$1-gone.plist" | tee -a "$OUT/story.txt"; drained "$1"; sleep 4
}
check() { same; qa rows > "$OUT/q/$2.json"; python3 -I "$HERE/judge.py" kept "$T/q/$1-before.plist" "$T/q/$1-gone.plist" "$OUT/q/$2.json" "$LOG" "$SINCE" "$2" | tee -a "$OUT/story.txt" "$OUT/result.txt"; }

# ── 순서 ──
qa gate_off > /dev/null; use "$OLD"; launch; act "login;look 옛 판 첫 화면"; act "quit"; gone 5
defaults export "$BUNDLE" "$T/base.plist"

# 사람이 '강제 종료' 창에서 끄고 곧 다시 켜는 것. force <이름> <이 단계가 적히면> <몇 초 뒤> — 단계 이름은 영어 줄로 찾는다(한글은 풀어쓴 꼴로 적혀 안 잡힌다)
stage() { grep -qa "aing-check-update. $1" "$ULOG" 2>/dev/null; }
apps() { ps -axo pid=,lstart=,comm= | grep '/Contents/MacOS/check$' | sed 's/  */ /g'; }
force() {
  for _ in $(seq 1 1200); do stage "$2" && break; sleep 0.1; done
  sleep "$3"; say "강제 종료 누름($2 뒤 $3초) · 켜져 있던 것: $(apps)"; kill -KILL "$(pid)"; gone 5 && say "꺼짐" || { say "::error::안 꺼짐"; echo "RESULT|$1|무효|강제 종료가 안 먹음" >> "$OUT/result.txt"; }
  defaults export "$BUNDLE" "$T/q/$1-gone.plist"; sleep 2; say "사람이 다시 켬 · 이때 깔린 판 $(ver) · 새로 켜져 있던 것: $(apps)"; open -a "$APP"
}
fpress() {   # fpress <이름> <단계> <초>
  local w p0; dump "$1-before"; p0="$(pid)"; [ -e "$ULOG" ] && mv "$ULOG" "$T/old/$1-앞.log"; [ -e ~/Library/Caches/kingcheck/update.state ] && mv ~/Library/Caches/kingcheck/update.state "$T/old/$1-앞.state"
  SINCE=$(date +%s); force "$1" "$2" "$3" & w=$!
  act "tap 지금 업데이트"; wait "$w"
  for _ in $(seq 1 120); do stage done && break; sleep 1; done; sleep 12
  WANT="$NEWV"; cp "$ULOG" "$OUT/update-$1.log"; say "다 바뀐 뒤 켜져 있는 것: $(apps)"
  result "$1|깔린 판 $(ver)|처음 pid ${p0:-없음} → 지금 $(pgrep -x "$EXE" | tr '\n' ' ')|서명 $(codesign --verify --deep --strict "$APP" 2>/dev/null && echo 맞음 || echo 틀림)|$(stage done && echo '바꾸기 끝까지 감' || echo '바꾸기 안 끝남')"
}

ready "다. 끄기를 기다리는 동안 강제 종료하고 곧 다시 켜기"
act "start 첫 근무;wait 40;stop 첫 근무;wait 3;start 하던 근무;wait 90;look 누르기 전"
fpress da quit 6; act "look 바뀐 뒤"; drained da; sleep 4; check da da-first
act "look 조금 뒤;stopif 하던 근무;wait 6;look 끝"; check da da-last

ready "라. 내려받는 동안 강제 종료하고 곧 다시 켜기"
act "start 첫 근무;wait 30;stop 첫 근무;wait 3;start 하던 근무;wait 60;look 누르기 전"
fpress ra download 1; act "look 바뀐 뒤"
mv "$ULOG" "$T/old/ra-1.log"; act "tapif 지금 업데이트"   # 옛 앱이 다시 떠 있으면 단추가 그대로 있다 — 한 번 더 눌러 본다
if grep -q 'PLAY .*누름: 지금 업데이트' "$OUT/act$N.log"; then for _ in $(seq 1 120); do stage done && break; sleep 1; done; sleep 12; cp "$ULOG" "$OUT/update-ra-2.log"; say "한 번 더 누른 뒤 켜져 있는 것: $(apps)"; act "look 한 번 더 누른 뒤"; fi
say "사람이 보통으로 끄고 다시 켬"; ./quit "$BUNDLE"; gone 25 || { say "보통으로는 안 꺼져 강제로 끔"; pkill -KILL -x "$EXE"; gone 5; }
launch; say "다시 켠 것: $(apps)"; act "look 다시 켠 뒤"; drained ra; sleep 4; check ra ra-first
act "stopif 하던 근무;wait 6;look 끝"; check ra ra-last

same; [ -z "$(pid)" ] || kill -KILL "$(pid)"
if sealed; then say "끝난 뒤 막기 확인: 운영 서버의 진짜 주소로 못 나감"; else say "::error::끝난 뒤 막기가 풀려 있다"; echo "RESULT|막기|풀려 있음" >> "$OUT/result.txt"; fi
echo "막은 규칙과 센 수(States 0 = 이어진 연결 없음)" >> "$OUT/seal.txt"; sudo pfctl -v -s rules >> "$OUT/seal.txt" 2>/dev/null
python3 -I - "$LOG" <<'P' | tee -a "$OUT/seal.txt" "$OUT/story.txt"
import collections, json, sys
rows = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8") if l.strip()]
print("앱이 낸 요청 중 가짜 서버가 받은 것", sum(1 for r in rows if "path" in r and not r["path"].startswith("/qa/")), "· 프록시가 돌려보낸 다른 주소", dict(collections.Counter(r["refused"] for r in rows if "refused" in r)))
P
wait "$REC"
unseal; trap - EXIT
mkdir -p "$OUT/crash"; cp ~/Library/Logs/DiagnosticReports/*.ips "$OUT/crash/" 2>/dev/null
# 앱 안의 열쇠나 머리말이 결과에 섞였으면 그 파일을 뺀다
grep -rlaE 'eyJ[A-Za-z0-9_-]{16}|sb_(publishable|secret)_|[Aa]pikey[=:]|Bearer ' "$OUT" --exclude=screen.mov 2>/dev/null | while read -r f; do echo "::error::열쇠 꼴 글자가 있어 뺌: $(basename "$f")"; mv "$f" "$T/old/"; done
echo "열쇠 꼴 글자 훑기 끝" >> "$OUT/seal.txt"; echo "── 결과"; cat "$OUT/result.txt"
