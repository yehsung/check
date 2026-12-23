#!/bin/bash
# 공개된 옛 판을 깔고 앱 안의 [지금 업데이트]를 눌러 새 판으로 바뀌는지 본다. 사용: run.sh <dmg|brew|untrusted|fresh|move> <옛 판> <새 판> <새 빌드>   (결과: $OUT)
# 앱은 누구나 받는 공개 릴리스 그대로다. 앱의 서버 길을 셋으로 막고(가짜 서버 주소 · 프록시 · pf) 막힌 것을 확인한 뒤에만 켠다. 내려받기(GitHub)는 열어 둔다.
set -uo pipefail
MODE="$1"; UNTRUST=; [ "$MODE" = untrusted ] && { MODE=brew; UNTRUST=1; }; OLD="$2"; NEW="$3"; BUILD="$4"; HOST=xfnhfjvubetkdnfkfljg.supabase.co; APP=/Applications/aing-check.app; BUNDLE=kingcheck; REPO=yehsung/check
HERE="$(cd "$(dirname "$0")" && pwd)"; T="$RUNNER_TEMP/up"; mkdir -p "$T/old" "$OUT/shots"; : > "$OUT/result.txt"
info() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null; }
xcodebuild build-for-testing -project "$HERE/MacUpgrade.xcodeproj" -scheme UITests -destination 'platform=macOS' -derivedDataPath "$T/dd" > "$OUT/build.log" 2>&1 || { tail -n 40 "$OUT/build.log"; exit 1; }
cd "$T"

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
defaults write com.apple.dock autohide -bool true; killall Dock 2>/dev/null
defaults write "$BUNDLE" check.work.autoStartEnabled -bool false
screencapture -v -k -V 900 "$OUT/screen.mov" > "$OUT/screencapture.log" 2>&1 < /dev/null & REC=$!
T0=$(date +%s); say() { echo "[$(( $(date +%s) - T0 ))초] $*" | tee -a "$OUT/story.txt"; }
result() { echo "RESULT|$*" | tee -a "$OUT/result.txt" "$OUT/story.txt"; }

# ── 도구 ──
qa() { curl -sS -m 5 -X POST "https://$HOST/qa/$1"; }
pid() { pgrep -f "^$APP/Contents/MacOS/|/(AppTranslocation|Volumes)/.*/aing-check.app/Contents/MacOS/" | head -1; }
gone() { for _ in $(seq 1 $(( $1 * 5 ))); do [ -z "$(pid)" ] && return 0; sleep 0.2; done; return 1; }
ver() { [ -d "$APP" ] && echo "$(info "$APP" CFBundleShortVersionString)($(info "$APP" CFBundleVersion))"; }
N=0
act() {   # 사람처럼 누르기 한 묶음. 한 걸음이라도 안 되면 1
  N=$((N + 1)); local r="$OUT/r$N.xcresult" rc
  TEST_RUNNER_UP_BUNDLE="$BUNDLE" TEST_RUNNER_UP_SERVER_LOG="$LOG" TEST_RUNNER_UP_ACTIONS="$1" xcodebuild test-without-building -project "$HERE/MacUpgrade.xcodeproj" -scheme UITests \
    -destination 'platform=macOS' -derivedDataPath "$T/dd" -resultBundlePath "$r" > "$OUT/act$N.log" 2>&1; rc=$?
  grep -a '^PLAY' "$OUT/act$N.log" | sed "s/^/  $N /" | tee -a "$OUT/story.txt"
  xcrun xcresulttool export attachments --path "$r" --output-path "$OUT/shots/$N" > /dev/null 2>&1; mv "$r" "$T/old/"; return $rc
}
from_dmg() {   # 공개 dmg 를 받아 응용 프로그램 폴더에 넣는다(mark 면 브라우저로 받은 것처럼 표시)
  local f="$T/$1.dmg"
  curl -fsSL --retry 3 -o "$f" "$2" || return 1
  echo "$1 $(shasum -a 256 "$f" | cut -c1-64)" | tee -a "$OUT/sha256.txt"
  [ "$3" = mark ] && xattr -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$f"
  spctl -a -t open --context context:primary-signature -v "$f" 2>&1 | tee -a "$OUT/gatekeeper.txt"
  mkdir -p "$T/mnt-$1"; hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$T/mnt-$1" "$f" > /dev/null || return 1
  [ -e "$APP" ] && mv "$APP" "$T/old/$(date +%s).app"
  ditto "$T/mnt-$1/aing-check.app" "$APP" || return 1; hdiutil detach "$T/mnt-$1" > /dev/null
  # plain = 끌어다 놓고 이미 한 번 연 앱(표시 없음). mark = 방금 받아 Finder 로 끌어다 놓고 처음 여는 앱(0x100).
  if [ "$3" = mark ]; then xattr -w com.apple.quarantine "0183;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$APP"; else xattr -dr com.apple.quarantine "$APP" 2>/dev/null; fi
  spctl --assess --type execute -v "$APP" 2>&1 | tee -a "$OUT/gatekeeper.txt"; codesign -dv "$APP" 2>&1 | grep TeamIdentifier | tee -a "$OUT/gatekeeper.txt"
}

[ "$MODE" = move ] && { bash "$HERE/reopen.sh" "$T/reopen" 2>&1 | tee "$OUT/reopen.txt"; }

# ── 1. 옛 판 깔기 ── (fresh = 3번만)
if [ "$MODE" = brew ] || [ "$MODE" = dmg ]; then
if [ "$MODE" = brew ]; then
  unset HOMEBREW_CASK_OPTS HOMEBREW_NO_INSTALL_FROM_API; brew analytics off
  { brew --version | head -1; brew tap "$REPO"; } > "$OUT/brew.txt" 2>&1
  TAP="$(brew --repository "$REPO")"; at="$(git -C "$TAP" log --format=%H --fixed-strings --grep "aing-check $OLD" -1)"
  git -C "$TAP" reset -q --hard "$at"; git -C "$TAP" log --oneline -1 | tee -a "$OUT/brew.txt"
  HOMEBREW_NO_AUTO_UPDATE=1 brew install yehsung/check/aing-check >> "$OUT/brew.txt" 2>&1 < /dev/null   # 홈페이지가 안내하는 명령; tail -n 5 "$OUT/brew.txt"
else
  from_dmg "$OLD" "https://github.com/$REPO/releases/download/v$OLD/aing-check.dmg" plain
fi
[ -z "$UNTRUST" ] || { brew untrust --cask yehsung/check/aing-check; brew untrust yehsung/check; brew trust; } >> "$OUT/brew.txt" 2>&1 < /dev/null   # 저장소를 믿는다고 한 적 없는 맥
say "옛 판 깔림: $(ver)"; case "$(ver)" in "$OLD("*) ;; *) result "옛 판 깔기|안 됨|$(ver)"; echo "::error::옛 판을 못 깔았다";; esac
sleep 3; [ -n "$(pid)" ] || open -a "$APP" &
act "gatekeeper;login;look 옛 판 첫 화면" || result "옛 판 로그인|안 됨"
act "start 업데이트 전;wait 6;look 새 버전 안내가 보이는 근무 중 화면"

# ── 2. [지금 업데이트] ──
P0="$(pid)"; S0=$(date +%s); say "누르기 전 $(ver) pid $P0"
act "tap 지금 업데이트" || result "[지금 업데이트] 누르기|안 됨"
while [ $(( $(date +%s) - S0 )) -lt "$([ -n "$UNTRUST" ] && echo 660 || echo 480)" ]; do P1="$(pid)"; [ "$(info "$APP" CFBundleVersion)" = "$BUILD" ] && [ -n "$P1" ] && [ "$P1" != "$P0" ] && break; sleep 1; done
P1="$(pid)"; say "기다린 뒤 $(ver) pid ${P1:-없음}"
if [ "$(ver)" = "$NEW($BUILD)" ] && [ -n "$P1" ] && [ "$P1" != "$P0" ]; then result "$MODE 업데이트|됨|$OLD → $(ver)|누르고 $(( $(date +%s) - S0 ))초(시험 도구 시간 포함)"; else result "$MODE 업데이트|안 됨|$(ver)|pid $P0 → ${P1:-없음}"; fi
cp ~/Library/Logs/aing-check-update.log "$OUT/update.log" 2>/dev/null; cp ~/Library/Caches/kingcheck/update.state "$OUT/update.state" 2>/dev/null
codesign --verify --deep --strict "$APP" && result "바뀐 앱 서명|맞음" || result "바뀐 앱 서명|틀림"
sleep 6; act "gatekeeper;look 새 판 첫 화면"
grep -a '화면 글' "$OUT/act$N.log" | grep -q '지금 업데이트' && result "새 판에서 새 버전 안내|아직 보임" || result "새 판에서 새 버전 안내|없음"
qa rows > "$OUT/rows-after.json"; say "바뀐 뒤 서버의 근무 $(cut -c1-500 "$OUT/rows-after.json")"
act "stop 업데이트 전에 시작한 근무;start 새 판;wait 5;stop 새 판;look 새 판에서 끝낸 뒤" && result "새 판에서 근무 끝내기 · 새로 시작|됨" || result "새 판에서 근무 끝내기 · 새로 시작|안 됨"
act "quit" || result "새 판 종료 단추|안 됨"; gone 10 || kill -KILL "$(pid)"
[ "$MODE" = brew ] && { brew list --cask --versions aing-check | tee -a "$OUT/brew.txt"; result "홈브루 기록|$(brew list --cask --versions aing-check)"; }
if [ "$MODE" = brew ] && [ -z "$UNTRUST" ]; then   # 저장소를 믿는다고 한 적 없는 사람: 짧은 이름과 온전한 이름의 업데이트
  { echo "── 믿음 목록"; brew trust; brew untrust --cask yehsung/check/aing-check; brew untrust yehsung/check
    git -C "$TAP" reset -q --hard "$at"; export HOMEBREW_NO_AUTO_UPDATE=1; brew uninstall --cask yehsung/check/aing-check; brew install yehsung/check/aing-check; brew untrust --cask yehsung/check/aing-check; brew untrust yehsung/check
    git -C "$TAP" pull -q --ff-only; } >> "$OUT/trust.txt" 2>&1 < /dev/null
  sleep 3; [ -z "$(pid)" ] || kill -KILL "$(pid)"
  echo "── 짧은 이름" >> "$OUT/trust.txt"; brew upgrade --cask aing-check >> "$OUT/trust.txt" 2>&1 < /dev/null; result "믿은 적 없음 · 짧은 이름 업데이트|rc $?|$(ver)"
  echo "── 온전한 이름" >> "$OUT/trust.txt"; brew upgrade --cask yehsung/check/aing-check >> "$OUT/trust.txt" 2>&1 < /dev/null; result "믿은 적 없음 · 온전한 이름 업데이트|rc $?|$(ver)"
  sleep 3; [ -z "$(pid)" ] || kill -KILL "$(pid)"; unset HOMEBREW_NO_AUTO_UPDATE
fi
fi

# ── 3. 새로 받은 dmg 로 처음 켜기 ── 두 판 × 두 길(응용 프로그램 폴더로 옮겨서 · dmg 안에서 바로)을 같은 순서로 밟아 견준다
crashes() { find ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports -name '*aing-check*' 2>/dev/null | wc -l | tr -d ' '; }
fresh() {   # fresh <판> <주소> <app|dmg>
  local v="$1" way="$3" name c0 rc p; [ "$way" = app ] && name="$v · 응용 프로그램 폴더" || name="$v · dmg 안에서 바로"
  say "━━ $name"; c0=$(crashes); [ -e "$APP" ] && mv "$APP" "$T/old/$(date +%s)-f.app"
  defaults delete "$BUNDLE" 2>/dev/null; defaults write "$BUNDLE" check.work.autoStartEnabled -bool false; qa reset > /dev/null
  if [ "$way" = app ]; then from_dmg "$v" "$2" mark; say "깔림 $(ver)"; open -a "$APP" & else
    curl -fsSL --retry 3 -o "$T/v-$v.dmg" "$2"; xattr -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$T/v-$v.dmg"
    hdiutil attach -noautoopen -mountpoint "/Volumes/aing-check-$v" "$T/v-$v.dmg" > /dev/null; say "연 판 $(info "/Volumes/aing-check-$v/aing-check.app" CFBundleShortVersionString)"; open "/Volumes/aing-check-$v/aing-check.app" &
  fi
  sleep 2; act "gatekeeper;moveprompt"
  if [ "$way" = dmg ]; then for _ in $(seq 1 30); do pgrep -f "^$APP/Contents/MacOS/" > /dev/null && break; sleep 1; done; say "[옮기기] 뒤 응용 프로그램 폴더 $(ver) · 켜진 자리 $(ps -o comm= -p "$(pid)" 2>/dev/null)"; hdiutil detach "/Volumes/aing-check-$v" -force > /dev/null 2>&1; [ -n "$(pid)" ] || { say "꺼져 있어 응용 프로그램 폴더에서 한 번 더 연다"; open -a "$APP" & sleep 3; }; fi
  act "gatekeeper;menubar;login;start 처음 켠 판;wait 4;look 처음 켠 판;stop 처음 켠 판"; rc=$?; p="$(pid)"
  say "프로세스 ${p:-없음} · $(ps -o comm= -p "${p:-0}" 2>/dev/null) · 새 충돌 기록 $(( $(crashes) - c0 ))개"
  result "$name|$([ $rc = 0 ] && [ -n "$p" ] && echo 됨 || echo '안 됨')|프로세스 $([ -n "$p" ] && echo 있음 || echo 없음)|새 충돌 기록 $(( $(crashes) - c0 ))개"
  act "quit" || true; gone 10 || kill -KILL "$(pid)"; sleep 2
}
if [ "$MODE" = fresh ]; then
  for way in dmg; do
    fresh "$NEW" "https://github.com/$REPO/releases/latest/download/aing-check.dmg" "$way"
  done
fi

# ── 4. [옮기기] ── 고침 없음(off) · 있음(on)을 같은 순서로. 둘 다 이 실행에서 같은 소스로 지은 앱(다른 것은 MoveToApplications.swift 하나)
place() { mkdir -p "$T/mk"; ditto "$1" "$2"; /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $3" "$2/Contents/Info.plist"; codesign -s - --force --deep "$2" 2>/dev/null; }
at() { pgrep -f "^$1/.*aing-check.app/Contents/MacOS/" | head -1; }
move_case() {   # move_case <off|on> <이미 있는 것: none|old|same|running|broken>
  local k="$1" prior="$2" vol="/Volumes/move-$1-$2" img="$T/$1-$2" a v
  for a in $(at /Applications) $(at /Volumes); do kill -KILL "$a"; done; sleep 1; [ -e "$APP" ] && mv "$APP" "$T/old/$(date +%s)-m.app"
  defaults delete "$BUNDLE" 2>/dev/null; defaults write "$BUNDLE" check.work.autoStartEnabled -bool false; say "━━ $k · 응용 프로그램 폴더에 $prior"
  case "$prior" in old|running) place "$APPS/$k.app" "$APP" 150;; same) place "$APPS/$k.app" "$APP" 156;; broken) place "$APPS/$k.app" "$APP" 156; echo x > "$APP/Contents/MacOS/check";; esac
  mkdir -p "$img"; place "$APPS/$k.app" "$img/aing-check.app" 156; hdiutil create -quiet -srcfolder "$img" -volname "move-$k-$prior" "$img.dmg"; hdiutil attach -noautoopen "$img.dmg" > /dev/null
  [ "$prior" = running ] && { open "$APP"; sleep 6; }
  local r0; r0="$(at /Applications)"; open "$vol/aing-check.app"; sleep 5; say "켠 뒤: dmg 자리 pid $(at "$vol") · 폴더 자리 pid ${r0:-없음}"
  act "read 켠 뒤;moveprompt;wait 14;read 누른 뒤"; a="$(at /Applications)"; v="$(at "$vol")"
  result "$k|이미 있는 것 $prior|폴더의 앱 $([ -n "$a" ] && echo 켜짐 || echo 꺼짐)|dmg 자리 앱 $([ -n "$v" ] && echo 남음 || echo 꺼짐)|폴더의 판 $(info "$APP" CFBundleVersion)"
  for a in $a $v; do kill -KILL "$a"; done; sleep 1; hdiutil detach "$vol" -force > /dev/null
}
if [ "$MODE" = move ]; then for prior in none same old running broken; do for k in off on; do move_case "$k" "$prior"; done; done; fi

if sealed; then say "끝난 뒤 막기 확인: 운영 서버의 진짜 주소로 못 나감"; else result "막기|풀려 있음"; fi
echo "막은 규칙과 센 수(States 0 = 이어진 연결 없음)" >> "$OUT/seal.txt"; sudo pfctl -v -s rules >> "$OUT/seal.txt" 2>/dev/null
python3 -I - "$LOG" <<'P' | tee -a "$OUT/seal.txt" "$OUT/story.txt"
import collections, json, sys
rows = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8") if l.strip()]
print("앱이 낸 요청 중 가짜 서버가 받은 것", sum(1 for r in rows if "path" in r and not r["path"].startswith("/qa/")), "· 프록시가 돌려보낸 다른 주소", dict(collections.Counter(r["refused"] for r in rows if "refused" in r)))
P
wait "$REC"
for service in $(networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' | tr ' ' '~'); do sudo networksetup -setsecurewebproxystate "${service//\~/ }" off; sudo networksetup -setwebproxystate "${service//\~/ }" off; done; sudo pfctl -q -d 2>/dev/null
mkdir -p "$OUT/crash"; cp ~/Library/Logs/DiagnosticReports/*.ips "$OUT/crash/" 2>/dev/null
# 앱 안의 열쇠나 머리말이 결과에 섞였으면 그 파일을 뺀다
grep -rlaE 'eyJ[A-Za-z0-9_-]{16}|sb_(publishable|secret)_|[Aa]pikey[=:]|Bearer ' "$OUT" --exclude=screen.mov 2>/dev/null | while read -r f; do echo "::error::열쇠 꼴 글자가 있어 뺌: $(basename "$f")"; mv "$f" "$T/old/"; done
echo "열쇠 꼴 글자 훑기 끝" >> "$OUT/seal.txt"; echo "── 결과"; cat "$OUT/result.txt"
