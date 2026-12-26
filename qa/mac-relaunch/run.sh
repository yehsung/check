#!/bin/bash
# 앱을 껐다 다시 켰을 때의 화면과 근무 줄을 실제 앱으로 본다. 사용: run.sh <앱> <pf|nic>   (결과: $OUT)
# pf = 서버로 가는 길만 막는다 · nic = 이 기계의 인터넷을 잠깐 내린다. 앱은 누구나 받는 공개 릴리스 그대로다. 바깥 길을 셋으로 막고(가짜 서버 주소 · 프록시 · pf) 막힌 것을 확인한 뒤에만 켠다.
set -uo pipefail
OLD="$1"; HOW="$2"; HOST=xfnhfjvubetkdnfkfljg.supabase.co; APP=/Applications/aing-check.app
HERE="$(cd "$(dirname "$0")" && pwd)"; T="$RUNNER_TEMP/up"; mkdir -p "$T/old" "$T/q" "$OUT/q" "$OUT/shots"
info() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null; }
BUNDLE="$(info "$OLD" CFBundleIdentifier)"; EXE="$(info "$OLD" CFBundleExecutable)"
for a in "$OLD"; do echo "$(info "$a" CFBundleShortVersionString) ($(info "$a" CFBundleVersion)) $(info "$a" CFBundleIdentifier) $(codesign -dv "$a" 2>&1 | grep TeamIdentifier)"; done | tee "$OUT/app.txt"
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
  [ -z "${NIC:-}" ] || sudo ifconfig "$NIC" up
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
{ echo 'block return quick on lo0 proto tcp from any to any port { 443, 444 }'; cat pf.conf; } > pf-off.conf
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
screencapture -v -k -V "$([ "$HOW" = nic ] && echo 1080 || echo 1860)" "$OUT/screen.mov" > "$OUT/screencapture.log" 2>&1 < /dev/null & REC=$!
T0=$(date +%s); say() { echo "[$(( $(date +%s) - T0 ))초] $*" | tee -a "$OUT/story.txt"; }

# ── 도구 ──
qa() { curl -sS -m 5 --noproxy '*' -X POST "http://127.0.0.1:8099/qa/$1"; }
pid() { pgrep -x "$EXE" | head -1; }
gone() { for _ in $(seq 1 $(( $1 * 5 ))); do [ -z "$(pid)" ] && return 0; sleep 0.2; done; return 1; }
launch() { open -a "$APP" --args -AppleLanguages "(ko)" -AppleLocale ko_KR; sleep 5; }
ver() { echo "$(info "$APP" CFBundleShortVersionString)($(info "$APP" CFBundleVersion))"; }
use() { local was="없음"; [ -e "$APP" ] && was="$(ver)"; [ -z "$(pid)" ] || { say "::error::앱이 아직 켜져 있다"; kill -KILL "$(pid)"; sleep 1; }; [ -e "$APP" ] && mv "$APP" "$T/old/$(date +%s%N).app"; ditto "$1" "$APP"; WANT="$(ver)"; say "앱 바꿈 $was → $WANT"; }
same() { [ "$(ver)" = "$WANT" ] && say "판 그대로 $WANT" || { say "::error::시험 중에 판이 바뀜 $WANT → $(ver)"; echo "RESULT|판 바뀜|$WANT|$(ver)" >> "$OUT/result.txt"; }; }
N=0
act() { N=$((N + 1)); play "$1"; }   # 사람처럼 누르기 한 묶음
play() {
  local r="$OUT/r$N.xcresult"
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
reach() { curl -s -m 3 --noproxy '*' "https://$HOST/anything" | grep -q fake_server; }
NIC=; [ "$HOW" = nic ] && NIC="$(route -n get default | awk '/interface:/{print $2}')"
offline() {
  sudo pfctl -q -f pf-off.conf
  if [ -n "$NIC" ]; then ( sleep 240; sudo ifconfig "$NIC" up ) > /dev/null 2>&1 & GUARD=$!; sudo ifconfig "$NIC" down; fi   # 못 되돌려도 4분 뒤 저절로 돌아온다
  sleep 1; if reach; then say "::error::끊기지 않음"; echo "RESULT|끊기|무효" >> "$OUT/result.txt"; else say "끊음($HOW)"; fi
}
online() {
  [ -z "$NIC" ] || { sudo ifconfig "$NIC" up; kill "$GUARD" 2>/dev/null; }
  sudo pfctl -q -f pf.conf; ON=$(date +%s); reach && say "이음 @$ON" || say "::error::이어지지 않음"
}
ready() {   # 이어진 채 로그인된 첫 화면까지 간다. 오늘 끝난 근무 하나가 이미 있다
  say "━━ $1"; [ -z "$(pid)" ] || { kill -KILL "$(pid)"; gone 5; }
  use "$OLD"; [ -f "$T/base.plist" ] && { defaults delete "$BUNDLE"; defaults import "$BUNDLE" "$T/base.plist"; }
  qa fail_none > /dev/null; qa reset > /dev/null; qa seed > /dev/null; launch; act "ensure;look 이어진 홈"; SINCE=$(date +%s)
}
bye() { ./quit "$BUNDLE"; gone 25 && say "보통으로 끔" || { say "::error::보통으로 안 꺼짐"; kill -KILL "$(pid)"; gone 5; }; }
cat > back.py <<'PY'
import re, sys
seen = [(int(m[1]), m[2]) for l in open(sys.argv[1], encoding="utf-8", errors="replace") if (m := re.match(r"PLAY @(\d+) \S+ 화면 바뀜 \d+: (.*)", l))]
on, name = int(sys.argv[2]), sys.argv[3]
before = [w for t, w in seen if t < on]; back = [t for t, w in seen if t >= on and "시험 그룹" in w]
print(f"RESULT|{name}|되돌리기 전 그룹 이름 {'보임' if before and '시험 그룹' in before[-1] else '안 보임'}|되돌린 뒤 {str(back[0] - on) + '초에 돌아옴' if back else '지켜본 동안 안 돌아옴'}|화면 바뀐 횟수 {len(seen)}")
PY
watchback() {   # watchback <이름> <되돌리는 일> — 팝오버를 연 채 화면을 지켜보며 1분 뒤 되돌린다. 그룹 이름이 다시 보인 때까지를 잰다
  local w; N=$((N + 1)); play "track 170" & w=$!; sleep 60; "$2"; wait "$w"
  python3 -I back.py "$OUT/act$N.log" "$ON" "$1" | tee -a "$OUT/result.txt" "$OUT/story.txt"
}
unfail() { qa fail_none > /dev/null; ON=$(date +%s); say "목록 다시 답함 @$ON"; }
rows() { same; qa rows > "$OUT/q/$1.json"; python3 -I "$HERE/judge.py" show "$OUT/q/$1.json" "$LOG" "$SINCE" "$1" | tee -a "$OUT/story.txt" "$OUT/result.txt"; }

# ── 순서 ──
use "$OLD"; launch; act "login;look 첫 화면"; act "quit"; gone 5
defaults export "$BUNDLE" "$T/base.plist"
defaults read "$BUNDLE" check.bootstrap.lastGates > /dev/null 2>&1 && say "지난 설정이 저장돼 있다" || say "지난 설정이 저장돼 있지 않다"

ready "가. 끊긴 채 다시 켜기"
bye; offline; launch; act "look 끊긴 채 켠 뒤"; watchback ga online; act "look 이어진 뒤"

ready "나. 끊긴 채 다시 켜서 근무하기"
bye; offline; launch; act "start 끊긴 채 시작;wait 40;look 근무 중;stop 끊긴 채 끝;wait 2;look 끝낸 뒤"; dump na; SINCE=$(date +%s)
online; drained na; sleep 4; compare na-back na; act "look 이어진 뒤"

if [ "$HOW" = pf ]; then
ready "다. 그룹 목록만 못 받기"
bye; qa fail-team_mine > /dev/null; launch; act "look 켠 뒤"; watchback da unfail; act "look 돌아온 뒤"

ready "라. 닫아 둔 채 이어지기"
bye; offline; launch; sleep 20; online; sleep 60; act "track 20;look 60초 뒤 처음 열기"

ready "마. 근무 중에 갑자기 꺼지고 끊긴 채 다시 켜기"
act "start 하던 근무;wait 45"; rows ma-before; offline; kill -KILL "$(pid)"; gone 5; sleep 2; launch
act "look 끊긴 채 켠 뒤"; watchback ma online; act "look 이어진 뒤"; sleep 4; rows ma-back

ready "바. 끊긴 채 근무 중에 끄고 다시 켜서 이어서 시작하기"
act "start 하던 근무;wait 40"; offline; bye; launch; act "look 끊긴 채 켠 뒤;start 다시 시작;wait 30;look 다시 시작한 뒤"; dump ba; SINCE=$(date +%s)
online; drained ba; sleep 4; act "look 이어진 뒤"; rows ba-back
fi

ready "사. 근무 중에 갑자기 꺼지고 끊긴 채 다시 켜서 또 시작하기"
act "start 하던 근무;wait 45"; rows sa-before; offline; kill -KILL "$(pid)"; gone 5; sleep 2; launch
act "look 끊긴 채 켠 뒤;start 또 시작;wait 20;look 또 시작한 뒤"; dump sa
online; drained sa; sleep 35; act "look 이어진 뒤"; rows sa-back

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
