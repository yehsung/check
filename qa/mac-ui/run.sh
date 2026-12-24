#!/bin/bash
# 클라우드 맥에서 맥 화면을 처음부터 끝까지 써 보기. 사용: run.sh <aing-check.app> <Light|Dark>   (결과: $OUT)
# 바깥 길을 셋으로 막고(가짜 서버 주소 · 시스템 프록시 · pf) 운영 서버의 진짜 주소로 못 나가는 것을 확인한 뒤에만 앱을 켠다(qa/mac-login/run.sh 와 같은 장치).
set -uo pipefail
APP_SRC="$1"; STYLE="$2"; PART="${3:-all}"; HOST=xfnhfjvubetkdnfkfljg.supabase.co
HERE="$(cd "$(dirname "$0")" && pwd)"; T="$RUNNER_TEMP/ui"; mkdir -p "$T" "$OUT"
{ sw_vers; xcodebuild -version; system_profiler SPDisplaysDataType | grep -E 'Resolution|Main Display'; } > "$OUT/tools.txt" 2>&1
xcodebuild build-for-testing -project "$HERE/MacUI.xcodeproj" -scheme CheckUITests -destination 'platform=macOS' -derivedDataPath "$T/dd" > "$OUT/build-uitest.log" 2>&1 \
  || { tail -n 40 "$OUT/build-uitest.log"; exit 1; }
cd "$T"
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -keyout key.pem -out cert.pem -subj "/CN=$HOST" \
  -addext "subjectAltName=DNS:$HOST,DNS:api.anthropic.com" -addext "extendedKeyUsage=serverAuth" 2>/dev/null || exit 1
sudo security authorizationdb write com.apple.trust-settings.admin allow
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain cert.pem || exit 1
printf '127.0.0.1 %s\n::1 %s\n' "$HOST" "$HOST" api.anthropic.com api.anthropic.com | sudo tee -a /etc/hosts > /dev/null
sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder || true
: > "$OUT/server.jsonl"; chmod 666 "$OUT/server.jsonl"
sudo /usr/bin/python3 -I "$HERE/fake_server.py" "$T/cert.pem" "$T/key.pem" "$OUT/server.jsonl" > "$OUT/server.log" 2>&1 &
# 느린 클라우드 맥에서는 서버가 켜지는 데 4초가 넘기도 한다(24일 윷 시험) — 답할 때까지 1분쯤 다시 본다.
for _ in $(seq 1 30); do sleep 2; curl -sS -m 5 "https://$HOST/anything" 2>/dev/null | grep -q fake_server && UP=1 && break; done
[ -n "${UP:-}" ] || { echo "::error::가짜 서버가 답하지 않음"; cat "$OUT/server.log"; exit 1; }
printf 'block return out quick proto { tcp udp } from any to { 104.16.0.0/13, 104.24.0.0/14, 172.64.0.0/13, 162.158.0.0/15, 188.114.96.0/20, 2606:4700::/32, 2a06:98c0::/29, 160.79.104.0/21, 2607:6bc0::/48 }\n' > pf.conf
sudo pfctl -q -f pf.conf; sudo pfctl -q -e 2>/dev/null
sudo pfctl -s info 2>/dev/null | grep -q 'Status: Enabled' || { echo "::error::pf 가 안 켜졌다"; exit 1; }
for ip in $(dig +short A "$HOST" @1.1.1.1; dig +short A "$HOST" @8.8.8.8); do
  case "$ip" in [0-9]*.[0-9]*.[0-9]*.[0-9]*) REAL=1
    if curl -sSk -m 5 -o /dev/null --noproxy '*' --connect-to "$HOST:443:$ip:443" "https://$HOST/" 2>/dev/null; then echo "::error::막기가 샜다 — 앱을 켜지 않는다"; exit 1; fi;;
  esac
done
[ -n "${REAL:-}" ] || { echo "::error::운영 주소를 못 풀어 막혔는지 확인 못 함"; exit 1; }
echo "막기 확인: 운영 서버의 진짜 주소로 못 나감" | tee "$OUT/seal.txt"
networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' | while read -r service; do
  sudo networksetup -setsecurewebproxy "$service" 127.0.0.1 444 < /dev/null; sudo networksetup -setwebproxy "$service" 127.0.0.1 444 < /dev/null
done
sleep 2; scutil --proxy >> "$OUT/seal.txt"
UP=; for _ in $(seq 1 10); do curl -sS -m 5 -x http://127.0.0.1:444 "https://$HOST/through-proxy" 2>/dev/null | grep -q fake_server && UP=1 && break; sleep 2; done
[ -n "$UP" ] || { echo "::error::프록시가 답하지 않음"; exit 1; }

ditto "$APP_SRC" /Applications/aing-check.app
for key in CFBundleShortVersionString CFBundleVersion AingSourceCommit; do
  echo "$key=$(/usr/libexec/PlistBuddy -c "Print :$key" /Applications/aing-check.app/Contents/Info.plist 2>/dev/null)"
done | tee "$OUT/app.txt"
# 첫 화면의 내 토큰은 이 맥의 사용 기록에서 읽는다 — 시험용 기록 한 줄(숫자가 줄임 없이 다 보이는지).
mkdir -p ~/.claude/projects/-qa
if [ "$PART" = three ]; then   # AI 로그인 정보 흉내(가짜 글자) — 앱이 읽어 물어보면 가짜 서버 기록에 /api/oauth/usage 가 남는다.
  curl -sS -m 5 "https://api.anthropic.com/api/oauth/usage" | grep -q five_hour || { echo "::error::AI 회사 흉내가 답하지 않음"; exit 1; }
  security add-generic-password -U -a "$(id -un)" -s "Claude Code-credentials" -T /usr/bin/security \
    -w '{"claudeAiOauth":{"accessToken":"fake-qa-token","expiresAt":4102444800000,"subscriptionType":"max"}}' > "$OUT/keychain.txt" 2>&1
  security find-generic-password -s "Claude Code-credentials" -a "$(id -un)" -w 2>> "$OUT/keychain.txt" | grep -q fake-qa-token && echo "키체인 가짜 값 읽힘" | tee -a "$OUT/keychain.txt"
fi
NOW="$(date -u +%Y-%m-%dT%H:%M:%S.000Z)"
printf '{"type":"assistant","timestamp":"%s","requestId":"qa1","message":{"id":"msg_qa1","model":"claude-opus-5-6","role":"assistant","usage":{"input_tokens":42000000000,"output_tokens":0}}}\n' "$NOW" > ~/.claude/projects/-qa/00000000-0000-0000-0000-000000000001.jsonl
# 밝은 · 어두운 시스템. 적기만 하면 이미 켜진 화면에는 안 먹는다(첫 실행) — 시스템에 바꾸라고 시키고, 되었는지 적는다.
[ "$STYLE" = Dark ] && WANT=true || WANT=false
osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $WANT" > "$OUT/style.txt" 2>&1
sleep 2; osascript -e 'tell application "System Events" to tell appearance preferences to get dark mode' >> "$OUT/style.txt" 2>&1
echo "want=$WANT got=$(tail -1 "$OUT/style.txt") key=$(defaults read -g AppleInterfaceStyle 2>/dev/null)" | tee -a "$OUT/style.txt"
sudo automationmodetool enable-automationmode-without-authentication > "$OUT/perm.txt" 2>&1 || true
# 클라우드 맥은 '동작 줄이기'가 켜져 있다 — 끈다(움직임이 건너뛴 화면이 찍힌다).
defaults write com.apple.universalaccess reduceMotion -bool false >> "$OUT/tools.txt" 2>&1; echo "reduceMotion=$(defaults read com.apple.universalaccess reduceMotion 2>&1)" | tee -a "$OUT/tools.txt"
# 그룹 사진으로 고를 그림: 네 색 네모(가운데서 만난다) — 자르고 올린 그림이 화면에 정말 보이는지 자홍색으로 가린다.
python3 -I - "$T/quad.bmp" <<'PY'
import struct, sys
w, h = 1200, 800; bgr = lambda x, y: ((255, 0, 255) if x < 600 else (0, 200, 0)) if y >= 400 else ((0, 220, 255) if x < 600 else (255, 80, 0))
rows = b"".join(b"".join(bytes(bgr(x, y)) for x in (0, 1199) for _ in range(600)) for y in range(h))
open(sys.argv[1], "wb").write(b"BM" + struct.pack("<IHHI", 54 + len(rows), 0, 0, 54) + struct.pack("<IiiHHIIiiII", 40, w, h, 1, 24, 0, len(rows), 2835, 2835, 0, 0) + rows)
PY
mkdir -p ~/Pictures; sips -s format jpeg "$T/quad.bmp" --out ~/Pictures/qa-group.jpg >> "$OUT/tools.txt" 2>&1 || echo "::warning::고를 사진을 못 만듦"
defaults write com.apple.dock autohide -bool true; killall Dock 2>/dev/null; sleep 2   # 화면이 1024×768 이라 독이 창 아래를 가린다
# 중간에 INT 로 멈추면 파일이 안 남는다(윷놀이 첫 실행) — 한도에서 저절로 끝나게 둔다.
screencapture -v -k -V "$([ "$PART" = yut ] && echo 840 || echo 1700)" "$OUT/screen.mov" > "$OUT/screencapture.log" 2>&1 < /dev/null & REC=$!
sleep 3
# 두벌식 입력기를 켜고 고른다 — 못 켜면 시험이 글자로 치고 그 사실을 적는다.
cat > ime.swift <<'IME'
import Carbon
import Foundation
let id = "com.apple.inputmethod.Korean.2SetKorean"
let all = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
func name(_ s: TISInputSource) -> String { TISGetInputSourceProperty(s, kTISPropertyInputSourceID).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? "" }
for wanted in ["com.apple.inputmethod.Korean", id] { if let s = all.first(where: { name($0) == wanted }) { print("enable", wanted, TISEnableInputSource(s)) } }
if let s = all.first(where: { name($0) == id }) { print("select", TISSelectInputSource(s)) }
Thread.sleep(forTimeInterval: 1)
print("now", name(TISCopyCurrentKeyboardInputSource().takeRetainedValue()))
IME
xcrun swiftc -o ime ime.swift > "$OUT/ime.txt" 2>&1 && ./ime >> "$OUT/ime.txt" 2>&1; cat "$OUT/ime.txt" | tail -4
grep -q 'now com.apple.inputmethod.Korean.2SetKorean' "$OUT/ime.txt" && IME=1 || IME=0
( while sleep 1; do grep -ao 'SERVER-FAIL [a-z0-9-]*' "$OUT/uitest.log" 2>/dev/null | awk '{print $2}' | sort -u | while read -r c; do
    [ -e "$T/qa-$c" ] || { touch "$T/qa-$c"; curl -sS -m 5 -X POST "https://$HOST/qa/$c" >> "$OUT/qa-fallback.txt" 2>&1; }; done; done ) & QA=$!
# 시험이 'HID <번호> <할 일>'을 적으면 진짜 휠 · 키보드 신호를 차례대로 한 번씩 보내고 hid.txt 에 'done <번호>'를 적는다.
xcrun swiftc -o hid "$HERE/hid.swift" > "$OUT/hid.txt" 2>&1 || cat "$OUT/hid.txt"; chmod 666 "$OUT/hid.txt"
( n=1; while sleep 0.3; do L=$(LC_ALL=C grep -aoE "HID $n (wheel [0-9]+ [0-9]+ -?[0-9]+|keys [a-z_+]+|toggle|selectall)" "$OUT/uitest.log" 2>/dev/null | head -1)
    [ -z "$L" ] && continue; ./hid ${L#HID $n } >> "$OUT/hid.txt" 2>&1; echo "done $n" >> "$OUT/hid.txt"; n=$((n+1)); done ) & HID=$!
# 시험이 부르면 바깥 인터넷 장치를 20초 끊었다 잇는다(가짜 서버는 이 기계 안이라 그대로다).
( for _ in $(seq 1 1200); do if grep -aq 'OFFLINE please' "$OUT/uitest.log" 2>/dev/null; then
    IF=$(route -n get default 2>/dev/null | awk '/interface:/{print $2}'); echo "끊음 $IF $(date +%T)" >> "$OUT/offline.txt"
    sudo ifconfig "$IF" down; sleep 20; sudo ifconfig "$IF" up; sleep 5; route -n get default > /dev/null 2>&1 || sudo ipconfig set "$IF" DHCP; echo "이음 $(date +%T)" >> "$OUT/offline.txt"; break; fi; sleep 1; done ) &
TEST_RUNNER_CHECK_PHOTO="$HOME/Pictures/qa-group.jpg" TEST_RUNNER_CHECK_KOREAN_IME="$IME" TEST_RUNNER_CHECK_APP_PATH=/Applications/aing-check.app TEST_RUNNER_CHECK_UI_PART="$PART" TEST_RUNNER_CHECK_UI_STYLE="$STYLE" TEST_RUNNER_CHECK_SERVER_LOG="$OUT/server.jsonl" \
  xcodebuild test-without-building -project "$HERE/MacUI.xcodeproj" -scheme CheckUITests -destination 'platform=macOS' -derivedDataPath "$T/dd" \
  -resultBundlePath "$OUT/ui.xcresult" > "$OUT/uitest.log" 2>&1
RC=$?
kill "$QA" "$HID" 2>/dev/null
wait "$REC"
sudo pfctl -v -s rules >> "$OUT/seal.txt" 2>/dev/null
for service in $(networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' | tr ' ' '~'); do
  sudo networksetup -setsecurewebproxystate "${service//\~/ }" off; sudo networksetup -setwebproxystate "${service//\~/ }" off
done; sudo pfctl -q -d 2>/dev/null
xcrun xcresulttool export attachments --path "$OUT/ui.xcresult" --output-path "$OUT/shots" > /dev/null 2>&1
mkdir -p "$OUT/crash"; cp ~/Library/Logs/DiagnosticReports/check-*.ips "$OUT/crash/" 2>/dev/null
grep -E '^PLAY|error:|Executed' "$OUT/uitest.log" | tail -n 200
exit $RC
