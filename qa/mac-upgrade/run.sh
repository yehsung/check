#!/bin/bash
# 공개된 옛 판을 깔고 앱 안의 [지금 업데이트]를 눌러 새 판으로 바뀌는지 본다. 사용: run.sh <dmg|brew|untrusted|fresh|move|fixed|overlay|hold|install|login|cask|oldapp-판> <옛 판> <새 판> <새 빌드>   (결과: $OUT)
# 앱은 누구나 받는 공개 릴리스 그대로다. 앱의 서버 길을 셋으로 막고(가짜 서버 주소 · 프록시 · pf) 막힌 것을 확인한 뒤에만 켠다. 내려받기(GitHub)는 열어 둔다.
set -uo pipefail
MODE="$1"; UNTRUST=; [ "$MODE" = untrusted ] && { MODE=brew; UNTRUST=1; }; OLD="$2"; NEW="$3"; BUILD="$4"; HOST=xfnhfjvubetkdnfkfljg.supabase.co; APP=/Applications/aing-check.app; BUNDLE=kingcheck; REPO=yehsung/check
case "$MODE" in *-ko) KO=1; MODE="${MODE%-ko}";; *) KO=;; esac   # 예: over-0.3.71-ko = 한국어 화면
case "$MODE" in oldapp-*) OLD="${MODE#oldapp-}"; MODE=oldapp;; over-*) OLD="${MODE#over-}"; MODE=over;; esac   # 예: oldapp-0.3.71
HERE="$(cd "$(dirname "$0")" && pwd)"; T="$RUNNER_TEMP/up"; mkdir -p "$T/old" "$OUT/shots"; : > "$OUT/result.txt"
info() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist" 2>/dev/null; }
xcodebuild build-for-testing -project "$HERE/MacUpgrade.xcodeproj" -scheme UITests -destination 'platform=macOS' -derivedDataPath "$T/dd" > "$OUT/build.log" 2>&1 || { tail -n 40 "$OUT/build.log"; exit 1; }
cd "$T"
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
defaults write com.apple.dock autohide -bool true; killall Dock 2>/dev/null
defaults write "$BUNDLE" check.work.autoStartEnabled -bool false
screencapture -v -k -V "$(case "$MODE" in oldapp|over) echo 1700;; *) echo 900;; esac)" "$OUT/screen.mov" > "$OUT/screencapture.log" 2>&1 < /dev/null & REC=$!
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
  TEST_RUNNER_UP_BOOT="${BOOT:-}" TEST_RUNNER_UP_APP="${BOOT_APP:-$APP}" TEST_RUNNER_UP_BUNDLE="$BUNDLE" TEST_RUNNER_UP_SERVER_LOG="$LOG" TEST_RUNNER_UP_ACTIONS="$1" perl -e 'alarm shift; exec @ARGV' 480 xcodebuild test-without-building -project "$HERE/MacUpgrade.xcodeproj" -scheme UITests \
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
  spctl --assess --type execute -v "$APP" 2>&1 | tee -a "$OUT/gatekeeper.txt"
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

# ── 5. 고친 앱 · 믿음이 없는 맥 ── 거절되면 곧바로 안내가 뜨는가, [명령 복사]의 글을 그대로 치면 올라가는가
brew_at() {   # 홈페이지 명령으로 <판> 을 깐다
  unset HOMEBREW_CASK_OPTS HOMEBREW_NO_INSTALL_FROM_API; brew analytics off; brew tap "$REPO"; TAP="$(brew --repository "$REPO")"
  git -C "$TAP" reset -q --hard "$(git -C "$TAP" log --format=%H --fixed-strings --grep "aing-check $1" -1)"; HOMEBREW_NO_AUTO_UPDATE=1 brew install yehsung/check/aing-check; sleep 5; [ -z "$(pid)" ] || kill -KILL "$(pid)"
}
if [ "$MODE" = fixed ]; then
  { brew_at "$OLD"; brew untrust --cask yehsung/check/aing-check; brew untrust yehsung/check; } > "$OUT/brew.txt" 2>&1 < /dev/null
  mv "$APP" "$T/old/brew.app"; ditto "$APPS/on.app" "$APP"; /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $OLD" -c "Set :CFBundleVersion 155" "$APP/Contents/Info.plist"; codesign -s - --force --deep "$APP"
  mkdir -p ~/Library/Caches/kingcheck; echo "error=download code=1" > ~/Library/Caches/kingcheck/update.state   # 지난 시도의 표식이 남은 맥
  say "고친 앱을 옛 판 번호로 깔림 $(ver)"; open -a "$APP" & sleep 3
  act "gatekeeper;login;start 업데이트 전;look 누르기 전" || result "고친 앱 로그인|안 됨"; P0="$(pid)"
  ( for _ in $(seq 1 1200); do grep -q '^error=brew' ~/Library/Caches/kingcheck/update.state 2>/dev/null && { date +%s > "$T/refused"; break; }; sleep 0.5; done ) &
  S0=$(date +%s); act "tap 지금 업데이트;wait 3;look 누른 직후" || true
  for _ in $(seq 1 240); do [ -e "$T/refused" ] && break; sleep 0.5; done; sleep 2; act "look 거절된 뒤"
  result "거절 뒤 안내|$(grep -a '화면 글' "$OUT/act$N.log" | grep -q '진행되지 않았어요' && echo 보임 || echo '안 보임')|누르기 시작부터 거절 표식까지 $(( $(cat "$T/refused" 2>/dev/null || echo 0) - S0 ))초(시험 도구 시간 포함)|pid $P0 → $(pid)"
  brew trust > "$OUT/trust-before.txt" 2>&1 < /dev/null; grep -q yehsung "$OUT/trust-before.txt" && result "앱이 믿음을 등록함|예" || result "앱이 믿음을 등록함|아니오"
  act "tap 명령 복사;wait 1;look 복사한 뒤"; pbpaste > "$OUT/copied.txt"; say "복사된 글: $(cat "$OUT/copied.txt")"
  zsh -c "$(cat "$OUT/copied.txt")" > "$OUT/copied-run.txt" 2>&1 < /dev/null; rc=$?; sleep 8
  result "복사한 명령 치기|rc $rc|$(ver)|프로세스 $([ -n "$(pid)" ] && echo 있음 || echo 없음)|홈브루 기록 $(brew list --cask --versions aing-check)"
  brew trust > "$OUT/trust-after.txt" 2>&1 < /dev/null; cp ~/Library/Logs/aing-check-update.log "$OUT/update.log"
  [ -n "$(pid)" ] || { open -a "$APP" & sleep 3; }; act "gatekeeper;look 올라간 뒤"
fi

# ── 6. 홈브루로 깐 맥에 설치 파일로 덮어 깔기 ── 0.4.10(홈브루) → 0.4.11(dmg) → [지금 업데이트]로 0.4.12
if [ "$MODE" = overlay ]; then
  brew_at 0.4.10 > "$OUT/brew.txt" 2>&1 < /dev/null; say "홈브루로 깔림 $(ver)"; open -a "$APP" & sleep 3
  act "gatekeeper;login;start 덮기 전;wait 5;look 덮기 전" || result "덮기 전 로그인·근무|안 됨"; act "quit" && result "근무 중 앱 종료|됨" || result "근무 중 앱 종료|안 됨"; qa rows > "$OUT/rows-quit.json"; gone 10 || kill -KILL "$(pid)"
  from_dmg "$OLD" "https://github.com/$REPO/releases/download/v$OLD/aing-check.dmg" mark; say "덮어 깔림 $(ver) · 홈브루 기록 $(brew list --cask --versions aing-check)"
  open -a "$APP" & sleep 3; act "gatekeeper;wait 5;look 덮은 뒤"
  result "덮은 뒤|$(ver)|로그인 $(grep -a '화면 글' "$OUT/act$N.log" | grep -q '로그아웃' && echo 이어짐 || echo 끊김)|앱 $(mdfind "kMDItemCFBundleIdentifier == '$BUNDLE'" 2>/dev/null | grep -vc "$T")개로 찾아짐 · 응용 프로그램 폴더 $(ls -d /Applications/aing-check*.app | wc -l | tr -d ' ')개 · 프로세스 $(pgrep -f 'aing-check.app/Contents/MacOS/' | wc -l | tr -d ' ')개"
  qa rows > "$OUT/rows-overlay.json"; act "start 덮은 뒤;wait 6;look 덮은 뒤 근무" && result "덮은 뒤 근무 시작|됨" || result "덮은 뒤 근무 시작|안 됨"; qa rows > "$OUT/rows-resume.json"; act "stop 덮은 뒤" || result "덮은 뒤 근무 종료|안 됨"
  P0="$(pid)"; S0=$(date +%s); act "tap 지금 업데이트"; while [ $(( $(date +%s) - S0 )) -lt 300 ]; do [ "$(info "$APP" CFBundleVersion)" = "$BUILD" ] && [ -n "$(pid)" ] && [ "$(pid)" != "$P0" ] && break; sleep 1; done
  sleep 5; result "덮은 맥의 다음 업데이트|$(ver)|$(( $(date +%s) - S0 ))초|pid $P0 → $(pid)|홈브루 기록 $(brew list --cask --versions aing-check)"; cp ~/Library/Logs/aing-check-update.log "$OUT/update.log"
  act "gatekeeper;start 새 판;wait 4;stop 새 판;look 새 판" && result "새 판에서 근무|됨" || result "새 판에서 근무|안 됨"
  act "quit" || true; gone 10 || kill -KILL "$(pid)"; brew uninstall --cask yehsung/check/aing-check >> "$OUT/brew.txt" 2>&1 < /dev/null; result "홈브루로 지우기|rc $?|남은 앱 $(ls -d /Applications/aing-check*.app 2>/dev/null | wc -l | tr -d ' ')개"
fi

# ── 7. 창을 둔 채 폴더에서 새 앱 열기(hold) · 근무 중 옮기기(work) · 표시가 남은 설치본(quarantine) ── 0.4.13 바탕의 고침 없음(off) · 있음(on)
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }   # limit <초> <명령…> — 창을 기다리며 끝없이 서 있지 않게
ours() { at /Applications; at /Volumes; }
clear_all() { for a in $(ours); do kill -KILL "$a"; done; sleep 1; [ -e "$APP" ] && mv "$APP" "$T/old/$(date +%s)-h.app"; defaults delete "$BUNDLE" 2>/dev/null; defaults write "$BUNDLE" check.work.autoStartEnabled -bool false; qa reset > /dev/null; }
image() {   # image <off|on> <이름> → 디스크 이미지를 붙인다. 자리는 $VOL
  local img="$T/i-$1-$2"; VOL="/Volumes/i-$1-$2"; mkdir -p "$img"; place "$APPS/$1.app" "$img/aing-check.app" 156
  hdiutil create -quiet -srcfolder "$img" -volname "i-$1-$2" "$img.dmg"; hdiutil attach -noautoopen "$img.dmg" > /dev/null
}
counts() { echo "폴더의 앱 $(at /Applications | wc -l | tr -d ' ')개 · dmg 자리 앱 $(at "$VOL" | wc -l | tr -d ' ')개"; }
hold_case() {   # hold_case <off|on> <ask|fail>
  local k="$1" w="$2" how=그냥 mid; say "━━ 창 두기 · $k · $w"; clear_all; image "$k" "hold-$w"
  # fail = 폴더에 켜지지 않는 앱을 두고 [설치된 앱 열기] → 실패 안내 창
  [ "$w" = fail ] && { place "$APPS/$k.app" "$APP" 156; echo x > "$APP/Contents/MacOS/check"; }
  open "$VOL/aing-check.app"; sleep 6
  [ "$w" = fail ] && { act "moveprompt;wait 14"; [ -e "$APP" ] && mv "$APP" "$T/old/$(date +%s)-b.app"; }
  act "read $k $w 떠 있는 창"; say "창이 뜬 뒤 $(counts)"
  [ -n "$(at "$VOL")" ] || { result "창 두기|$k|$w|창이 뜬 채로 남지 못함 — 견줄 수 없음"; hdiutil detach "$VOL" -force > /dev/null; return; }
  place "$APPS/$k.app" "$APP" 156; open "$APP"; sleep 3      # 사용자가 직접 끌어다 놓고 폴더에서 연다
  [ -n "$(at /Applications)" ] || [ -z "$(at "$VOL")" ] || { how="새로 띄우라고 해서"; open -n "$APP"; }
  sleep 15; mid="$(counts)"; act "read $k $w 15초 뒤;press 나중에|확인|OK;wait 8;read $k $w 창을 닫은 뒤"
  result "창 두기|$k|$w|새 앱 열기 $how|15초 뒤 $mid|창 닫은 뒤 $(counts)|남은 앱 $(ours | wc -l | tr -d ' ')개"
  hdiutil detach "$VOL" -force > /dev/null
}
work_case() {   # 근무 중에 끄고 5분 안에 다시 켜 근무가 이어진 채로 [옮기기]
  local k="$1"; say "━━ 근무 중 옮기기 · $k"; clear_all; image "$k" work; open "$VOL/aing-check.app"; sleep 6
  act "press 나중에;login;start 옮기기 전;wait 5;quit" || { result "근무 중 옮기기|$k|준비 안 됨"; hdiutil detach "$VOL" -force > /dev/null; return; }
  qa rows > "$OUT/work-$k-1.json"; open "$VOL/aing-check.app"; sleep 12; qa rows > "$OUT/work-$k-2.json"
  local s; s=$(date +%s); act "moveprompt;wait 16;read 옮긴 뒤"; qa rows > "$OUT/work-$k-3.json"
  result "근무 중 옮기기|$k|$(/usr/bin/python3 -I "$HERE/work.py" "$LOG" "$s" "$OUT/work-$k-2.json" "$OUT/work-$k-3.json")|$(counts)"
  act "look $k 옮긴 뒤 화면" || true; hdiutil detach "$VOL" -force > /dev/null
}
quarantine_case() {   # quarantine_case <off|on> <표시> — 폴더에는 공증된 공개 0.4.12, dmg 에는 시험 앱(같은 빌드라 [설치된 앱 열기])
  local k="$1" flag="$2"; say "━━ 표시 $flag 남은 설치본 · $k"; clear_all
  from_dmg "$NEW" "https://github.com/$REPO/releases/download/v$NEW/aing-check.dmg" mark; xattr -w com.apple.quarantine "$flag;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$APP"
  image "$k" "q$flag"; open "$VOL/aing-check.app"; sleep 6
  act "moveprompt;gatekeeper;wait 14;read $k $flag 누른 뒤"
  result "표시 남은 설치본|$k|$flag|$(counts)|켜진 자리 $(ps -ax -o comm= | grep 'aing-check.app/Contents/MacOS' | sed 's#/private/var/folders/.*AppTranslocation#임시 자리#' | cut -c1-60 | paste -sd, -)|실패 창 $(grep -a '화면에서 읽음' "$OUT/act$N.log" | grep -q '켜지 못했어요\|옮기지 못했어요' && echo 뜸 || echo 없음)"
  act "press 확인|OK|나중에" || true; hdiutil detach "$VOL" -force > /dev/null
}
seen() { grep -a '화면에서 읽음' "$OUT/act$N.log" | tail -1 | tr -d ' ' | grep -q "$1" && echo 보임 || echo '안 보임'; }
order() {   # order <자리> <파일> — 0.2초마다 두 자리의 앱이 떠 있는지 적는다(새 앱이 켜진 뒤 옛 앱이 꺼지는 차례를 보려고)
  while :; do echo "$(perl -MTime::HiRes=time -e 'printf "%.1f", time') $([ -n "$(at "$1")" ] && echo 1 || echo 0) $([ -n "$(at /Applications)" ] && echo 1 || echo 0)"; sleep 0.2; done > "$2"
}
firstrun_case() {   # firstrun_case <off|on> <later|move|swap|apps> — 로그인한 적 없는 맥. 창과 첫 안내(팝오버 맨 위 한 줄)가 겹치는가, 답한 뒤 한 번 뜨는가
  local k="$1" w="$2" win over after again; say "━━ 처음 켬 · $k · $w"; clear_all; image "$k" "first-$w"
  [ "$w" = apps ] && { place "$APPS/$k.app" "$APP" 156; open "$APP"; } || open "$VOL/aing-check.app"; sleep 7; act "read $k 창이 떠 있을 때"; win="$(seen 옮길까요)"; over="$(seen 메뉴막대에있어요)"
  case "$w" in
    later) act "press 나중에;wait 4;read $k 나중에 뒤";;
    move)  order "$VOL" "$OUT/order-$k.txt" & act "moveprompt;wait 16;read $k 옮긴 뒤"; kill $!; wait $! 2>/dev/null
           result "옮기는 차례|$k|$(awk '$3&&!n{n=$1} !$2&&!o{o=$1} $2+$3==0&&!z{z=$1} END{print (n?"새 앱 켜짐":"새 앱 안 켜짐") (!o?" · 옛 앱 남음":n?sprintf(" · 옛 앱은 새 앱이 켜지고 %.1f초 뒤 꺼짐",o-n):" · 옛 앱 꺼짐") (z?" · 둘 다 꺼진 순간 있음":" · 둘 다 꺼진 순간 없음")}' "$OUT/order-$k.txt")";;
    apps)  ;;   # 응용 프로그램 폴더에서 처음 켜기 — 묻는 창 없이 첫 안내만
    swap)  place "$APPS/$k.app" "$APP" 156; open "$APP"; sleep 3; [ -n "$(at /Applications)" ] || open -n "$APP"; sleep 15; act "read $k 창을 둔 채 새 앱을 켠 뒤";;   # 답하지 않은 채 이 실행이 꺼지는 경우
  esac
  after="$(seen 메뉴막대에있어요)"; win="$win → $(seen 옮길까요)"; local left; left="$(counts)"
  for a in $(ours); do kill -TERM "$a"; done; sleep 4   # 다시 켜면 첫 안내가 또 뜨지 않는가
  if [ -e "$APP" ]; then open "$APP"; sleep 8; act "read $k 다시 켬"; else open "$VOL/aing-check.app"; sleep 7; act "press 나중에;wait 4;read $k 다시 켬"; fi; again="$(seen 메뉴막대에있어요)"
  result "처음 켬|$k|$w|창(처음 → 답한 뒤) $win|떠 있을 때 첫 안내 $over|답한 뒤 첫 안내 $after|다시 켜면 $again|$left"; hdiutil detach "$VOL" -force > /dev/null
}
if [ "$MODE" = hold ]; then for w in later move swap apps; do for k in off on; do firstrun_case "$k" "$w"; done; done; for w in ask fail; do for k in off on; do hold_case "$k" "$w"; done; done; for k in off on; do work_case "$k"; done; for f in 0183 0083; do for k in off on; do quarantine_case "$k" "$f"; done; done; clear_all; fi

# ── 8. 새 맥에서 처음 설치(install) ── 출시된 앱만 쓴다. 짧은 이름 → 온전한 이름, 그리고 켜 둔 옛 앱에 [명령 복사] 글을 그대로 친다
new_mac() { brew uninstall --cask yehsung/check/aing-check; brew untrust --cask yehsung/check/aing-check; brew untrust yehsung/check; brew untap yehsung/check; [ -z "$(pid)" ] || kill -KILL "$(pid)"; [ -e "$APP" ] && mv "$APP" "$T/old/$(date +%s)-n.app"; brew trust; }
if [ "$MODE" = install ]; then
  unset HOMEBREW_CASK_OPTS HOMEBREW_NO_INSTALL_FROM_API; brew analytics off; brew --version | head -1 | tee "$OUT/install.txt"
  for way in "brew tap yehsung/check && brew install --cask aing-check" "brew install yehsung/check/aing-check"; do
    new_mac >> "$OUT/install.txt" 2>&1 < /dev/null; echo "── \$ $way" >> "$OUT/install.txt"
    /usr/bin/python3 -I "$HERE/tty.py" 400 "$way" > "$OUT/tty.txt" 2>&1; rc=$?; cat "$OUT/tty.txt" >> "$OUT/install.txt"; sleep 5
    result "처음 설치|$way|rc $rc|깔린 판 $(ver)|켜진 앱 $([ -n "$(pid)" ] && echo 있음 || echo 없음)|$(grep -a '^ASKED' "$OUT/tty.txt")"
  done
  { new_mac; brew_at "$OLD"; brew untrust --cask yehsung/check/aing-check; brew untrust yehsung/check; } >> "$OUT/install.txt" 2>&1 < /dev/null
  open -a "$APP" & sleep 3; act "gatekeeper;login;start 명령 치기 전" || result "명령 치기 전 준비|안 됨"; P0="$(pid)"
  /usr/bin/python3 -I "$HERE/tty.py" 400 "brew update && brew upgrade --cask yehsung/check/aing-check" > "$OUT/copied-run.txt" 2>&1; rc=$?; sleep 8
  result "켜 둔 앱에 복사한 명령|rc $rc|$(ver)|pid $P0 → $(pid)|서명 바뀜 경고 $(grep -c 'signer changed' "$OUT/copied-run.txt")|$(grep -a '^ASKED' "$OUT/copied-run.txt")"; act "gatekeeper;look 올라간 뒤"
fi

# ── 8-2. 다음 설치 파일(cask-next.rb)로 새로 깔기 · 올리기(cask) ── 공개된 설치 파일은 안 건드린다. 이 기계 안의 저장소 사본에만 커밋한다
if [ "$MODE" = cask ]; then
  unset HOMEBREW_CASK_OPTS HOMEBREW_NO_INSTALL_FROM_API; brew analytics off; brew --version | head -1 | tee "$OUT/cask.txt"
  LT="$T/homebrew-check"; git clone -q https://github.com/yehsung/homebrew-check "$LT"; git -C "$LT" config user.name qa; git -C "$LT" config user.email qa@example.com; FIRST="$(git -C "$LT" rev-parse HEAD)"
  SHA="$(sed -n 's/^  sha256 "\(.*\)"/\1/p' "$LT/Casks/aing-check.rb")"
  next() {   # next <판 번호> — 새 설치 파일. 받는 앱은 공개된 새 판 그대로다(번호만 올려 적는다)
    sed -e "s|__VERSION__|$1|g" -e "s|__SHA256__|$SHA|g" -e "s|__GH_OWNER__|yehsung|g" -e "s|/v#{version}/|/v$NEW/|" "$HERE/cask-next.rb" > "$LT/Casks/aing-check.rb"; git -C "$LT" commit -qam "aing-check $1"; }
  shown() { echo "안내 $(grep -c '앱이 안 보이면 응용 프로그램에서 aing-check를 열어 주세요' "$1")번 · 못 연다는 오류 $(grep -c 'cannot be opened' "$1")번 · 다시 켬 $(grep -c 'Reopening' "$1")번 · 낡음 경고 $(grep -ciE 'deprecated|unreadable' "$1")번|$(grep -a '^ASKED' "$1")"; }
  tty() { /usr/bin/python3 -I "$HERE/tty.py" 400 "$2" > "$OUT/$1.txt" 2>&1; echo $? > rc; sleep 8; }
  { new_mac; } >> "$OUT/cask.txt" 2>&1 < /dev/null; next "$NEW"; brew tap yehsung/check "$LT" >> "$OUT/cask.txt" 2>&1
  tty cask-fresh "brew install yehsung/check/aing-check"; result "새 설치|rc $(cat rc)|$(ver)|켜진 앱 $([ -n "$(pid)" ] && echo 있음 || echo 없음)|$(shown "$OUT/cask-fresh.txt")"
  for was in on off; do
    { new_mac; git -C "$LT" reset -q --hard "$FIRST"; brew tap yehsung/check "$LT"; HOMEBREW_NO_AUTO_UPDATE=1 brew install yehsung/check/aing-check; } >> "$OUT/cask.txt" 2>&1 < /dev/null
    [ -z "$(pid)" ] || kill -KILL "$(pid)"; sleep 2; [ "$was" = off ] || { open -a "$APP" & sleep 3; act "gatekeeper;login" || result "올리기 전 준비|안 됨"; }
    P0="$(pid)"; next "$NEW.1"; tty "cask-up-$was" "brew update && brew upgrade --cask yehsung/check/aing-check"
    result "올리기 전 앱 $([ $was = on ] && echo 켜짐 || echo 꺼짐)|rc $(cat rc)|적힌 판 $(brew list --cask --versions aing-check 2>/dev/null)|pid ${P0:-없음} → $(pid)|$(shown "$OUT/cask-up-$was.txt")"; [ "$was" = off ] || act "gatekeeper;look 올라간 뒤"
  done
fi

# ── 8-3. 오래된 판에서 새 판으로(oldapp) ── 홈브루로 깐 맥 · 홈페이지 설치 파일로 깐 맥에서 각각 [지금 업데이트], 안 되면 새로 받아 덮어 깔기
if [ "$MODE" = oldapp ]; then
  qa gate_on > /dev/null
  watch() {   # watch <옛 pid> <파일> — 옛 앱이 꺼진 때와 새 앱이 저절로 켜진 때를 0.5초마다 적는다(이 스크립트는 앱을 켜지 않는다)
    local p off=; for _ in $(seq 1 1200); do p="$(pid)"; [ -n "$off" ] || [ "$p" = "$1" ] || { off=1; echo "$(date +%H:%M:%S) 옛 앱 꺼짐"; }
      [ -z "$p" ] || [ "$p" = "$1" ] || { echo "$(date +%H:%M:%S) 새 앱 켜짐 $(ver)"; return; }; sleep 0.5; done > "$2"; }
  press() {   # press <이름> <기다릴 초> — 누르고 바뀔 때까지 본다. 중간 화면을 남긴다
    P0="$(pid)"; S0=$(date +%s); watch "$P0" "$OUT/when-$3.txt" & act "tap 지금 업데이트;wait 8;look $1 누른 뒤" || result "$1|[지금 업데이트] 누르기 안 됨"; local seen=
    while [ $(( $(date +%s) - S0 )) -lt "$2" ]; do P1="$(pid)"; [ "$(info "$APP" CFBundleVersion)" = "$BUILD" ] && [ -n "$P1" ] && [ "$P1" != "$P0" ] && break
      [ -n "$seen" ] || [ $(( $(date +%s) - S0 )) -lt 120 ] || { seen=1; act "look $1 2분 뒤"; }; sleep 2; done
    P1="$(pid)"; result "$1|[지금 업데이트]|$(ver)|pid ${P0:-없음} → ${P1:-없음}|$(( $(date +%s) - S0 ))초|서명 $(codesign --verify --deep --strict "$APP" 2>/dev/null && echo 맞음 || echo 틀림)"
    cp ~/Library/Logs/aing-check-update.log "$OUT/update-$3.log" 2>/dev/null; cp ~/Library/Caches/kingcheck/update.state "$OUT/state-$3.txt" 2>/dev/null; act "gatekeeper;look $1 끝난 화면" || true; }
  now() { act "gatekeeper;see 근무 시작;look $1" && result "$1|$(ver)|로그인 남음"  || result "$1|$(ver)|로그인된 첫 화면이 안 보임"; }
  for way in ${WAYS:-dmg brew}; do
    { new_mac; } > "$OUT/old-$way.txt" 2>&1 < /dev/null; defaults delete "$BUNDLE" 2>/dev/null; defaults write "$BUNDLE" check.work.autoStartEnabled -bool false
    if [ "$way" = brew ]; then name="홈브루로 깐 $OLD"; { brew_at "$OLD"; brew untrust --cask yehsung/check/aing-check; brew untrust yehsung/check; } >> "$OUT/old-$way.txt" 2>&1 < /dev/null
    else name="설치 파일로 깐 $OLD"; from_dmg "$OLD" "https://github.com/$REPO/releases/download/v$OLD/aing-check.dmg" plain; fi
    say "━━ $name: $(ver)"; case "$(ver)" in "$OLD("*) ;; *) result "$name|깔기 안 됨"; continue;; esac
    open -a "$APP" & sleep 4; act "gatekeeper;oldlogin;look $name 첫 화면" || result "$name|로그인 안 됨"
    press "$name" "$([ $way = brew ] && echo 720 || echo 480)" "$way"
    if [ "$(info "$APP" CFBundleVersion)" = "$BUILD" ]; then now "$name 올라간 뒤"; elif [ "${WAYS:-}" = dmg ]; then result "$name|단추로 안 바뀜|$(ver)"; else
      /usr/bin/python3 -I "$HERE/tty.py" 400 "brew update && brew upgrade --cask aing-check" > "$OUT/short.txt" 2>&1; result "$name|앱이 주는 명령을 터미널에서|rc $?|$(ver)|$(grep -a '^ASKED' "$OUT/short.txt")"
      act "quit" || true; gone 25 || { say "안 꺼져 끔"; kill -KILL "$(pid)"; }
      from_dmg "$NEW" "https://github.com/$REPO/releases/latest/download/aing-check.dmg" mark; open -a "$APP" & sleep 4; now "$name · 새로 받아 덮어 깐 뒤"
      /usr/bin/python3 -I "$HERE/tty.py" 400 "brew update && brew upgrade --cask yehsung/check/aing-check" > "$OUT/after.txt" 2>&1; result "$name · 덮어 깐 뒤 홈브루 온전한 이름|rc $?|$(ver)|홈브루 기록 $(brew list --cask --versions aing-check 2>/dev/null)|$(grep -a '^ASKED' "$OUT/after.txt")"; sleep 8; now "$name · 그 뒤"
    fi
  done
  qa gate_off > /dev/null
fi

# ── 사람이 하는 길: 받은 dmg 를 열고 Finder 로 끌어다 놓아 옛 앱을 덮기(over) ── 깐 방법(dmg · brew) × 옛 앱(켜 둔 채 · 끈 뒤)
if [ "$MODE" = over ]; then
  qa gate_on > /dev/null; f="$T/latest.dmg"; curl -fsSL --retry 3 -o "$f" "https://github.com/$REPO/releases/latest/download/aing-check.dmg" || exit 1
  xattr -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$f"
  mark() { xattr -p com.apple.quarantine "$1" 2>/dev/null | cut -d';' -f1,3 || true; }
  defaults write com.apple.WindowManager EnableStandardClickToShowDesktop -bool false   # 바탕을 눌러도 창이 밀려나지 않게
  if [ -n "$KO" ]; then defaults write -g AppleLanguages -array ko-KR en-US; defaults write -g AppleLocale ko_KR; killall cfprefsd SystemUIServer; sleep 3; fi
  case "$OLD$KO" in 0.3.71*) set -- 'dmg on' 'dmg off';; *) set -- 'dmg on' 'dmg off' 'brew off';; esac
  for pair in "$@"; do way="${pair% *}"; st="${pair#* }"
    killall Finder CoreServicesUIAgent; sleep 4   # 앞 경우의 창을 남기지 않는다
    [ -z "$(pid)" ] || kill -KILL "$(pid)"; sleep 1; new_mac > "$OUT/over-$way-$st.txt" 2>&1 < /dev/null; for _ in 1 2 3 4 5 6; do security delete-generic-password -s "$BUNDLE" > /dev/null 2>&1 || break; done
    defaults delete "$BUNDLE" 2>/dev/null; defaults write "$BUNDLE" check.work.autoStartEnabled -bool false
    if [ "$way" = brew ]; then name="홈브루로 깐 $OLD"; brew_at "$OLD" >> "$OUT/over-$way-$st.txt" 2>&1 < /dev/null; else name="설치 파일로 깐 $OLD"; from_dmg "$OLD" "https://github.com/$REPO/releases/download/v$OLD/aing-check.dmg" plain; fi
    name="$name · $([ $st = on ] && echo 켜 둔 채 || echo 끈 뒤)"; say "━━ $name: $(ver)"; case "$(ver)" in "$OLD("*) ;; *) result "$name|깔기 안 됨"; continue;; esac
    open -a "$APP" & sleep 4; act "gatekeeper;oldlogin" || { result "$name|로그인 안 됨"; continue; }
    if [ $st = off ]; then act "quit" || true; gone 15 || { result "$name|앱 끄기 안 됨 — 견줄 수 없음"; kill -KILL "$(pid)"; continue; }; fi
    P0="$(pid)"; open "$f"; sleep 9; act "dragapp;dialog"; grep -aE '^PLAY.*(FINDER|끌어다)' "$OUT/act$N.log" | sed -E 's/^PLAY [0-9.]+ *//' | while IFS= read -r l; do result "$name|$l"; done
    result "$name|끌어다 놓은 뒤|$(ver)|서명 $(codesign --verify --deep --strict "$APP" 2>/dev/null && echo 맞음 || echo 틀림)|표시 $(mark "$APP")|앱 pid ${P0:-없음} → $(pid)"
    for v in /Volumes/aing-check*; do [ -d "$v" ] && hdiutil detach "$v" > /dev/null 2>&1; done
    open "$APP" & sleep 3; act "gatekeeper;see 근무 시작;look $name 새로 연 뒤" && l=남음 || l="첫 화면 안 보임"; result "$name|새로 연 뒤|$(ver)|앱 pid $(pid)|로그인 $l|켜진 자리 $(ps -ax -o comm= | grep 'aing-check.app/Contents/MacOS' | sed 's#^/private/var/folders/.*AppTranslocation/[^/]*#임시 자리#' | paste -sd, -)"
    if [ $st = on ] && [ "$l" != 남음 ]; then act "quit" || true; gone 15 || { result "$name|앱 종료 단추로 안 꺼짐"; kill -KILL "$(pid)"; }; open "$APP" & sleep 3; act "gatekeeper;see 근무 시작;look $name 껐다 연 뒤" && l=남음 || l="첫 화면 안 보임"; result "$name|껐다 연 뒤|$(ver)|로그인 $l"; fi
  done; qa gate_off > /dev/null
fi

# ── 9. 로그인 칸을 여러 방법으로(login) ── 출시된 앱과 빈 앱. 한 번에 하나씩만 바꾼다. 경우마다 앱을 새로 켠다
if [ "$MODE" = login ]; then
  xcrun swiftc -O -o keys "$HERE/keys.swift" && xcrun swiftc -O -parse-as-library -swift-version 5 -o Bare "$HERE/bare.swift" || exit 1
  mkdir -p Bare.app/Contents/MacOS; mv Bare Bare.app/Contents/MacOS/Bare
  printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.aingcheck.qa.bare</string><key>CFBundleExecutable</key><string>Bare</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string></dict></plist>' > Bare.app/Contents/Info.plist; codesign -s - --force Bare.app 2>/dev/null
  defaults write com.aingcheck.qa.bare log "$LOG"
  ( while sleep 0.2; do grep -ahoE 'KEY [0-9A-F]{8} [0-9]+' "$OUT"/act*.log 2>/dev/null | while read -r _ id code; do [ -e "k-$id" ] || { touch "k-$id"; ./keys "$code" >> "$OUT/keys.txt" 2>&1; }; done; done ) & KEYS=$!
  cat > ime.swift <<'I'
import Carbon
let want = CommandLine.arguments[1], all = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
func name(_ s: TISInputSource) -> String { TISGetInputSourceProperty(s, kTISPropertyInputSourceID).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? "" }
for id in ["com.apple.inputmethod.Korean", want] { if want.contains("Korean"), let s = all.first(where: { name($0) == id }) { TISEnableInputSource(s) } }
if let s = all.first(where: { name($0) == want }) { TISSelectInputSource(s) }
print("입력기", name(TISCopyCurrentKeyboardInputSource().takeRetainedValue()))
I
  xcrun swiftc -o ime ime.swift; IME=com.apple.keylayout.ABC; WHO=; REAL_BUNDLE="$BUNDLE"
  BASE=go=tab,gap=2,into=app,join=0,esc=0,by=enter; IME=com.apple.inputmethod.Korean.2SetKorean; ./ime "$IME" >> "$OUT/ime.txt"
  osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true' > /dev/null 2>&1
  told() { grep -aE '^PLAY.*(SIGNIN|SIGNUP|FIX)' "$OUT/act$N.log" | sed -E 's/^PLAY [0-9.]+ *//' | while IFS= read -r l; do result "$1|$l"; done; }
  E="$BASE"; K="${BASE/by=enter/by=key}"; M="${BASE/go=tab/go=mouse}"; X="${BASE/esc=0/esc=1}"; B="${BASE/by=enter/by=button}"; D="$BASE,down=1"
  # ① 출시된 앱을 켜 둔 채 이어서
  from_dmg "$NEW" "https://github.com/$REPO/releases/download/v$NEW/aing-check.dmg" plain; open -a "$APP"; sleep 4
  act "gatekeeper;signin $E;signin $E;signin $M;signin $X;signin $K;signin $B;signin $E" || true; told "출시 앱(켜 둔 채)"
  [ -z "$(pid)" ] || kill -TERM "$(pid)"; sleep 3; open -a "$APP"; sleep 4; act "signup" || true; told "출시 앱 가입"; [ -z "$(pid)" ] || kill -TERM "$(pid)"
  # ② 빈 앱을 켜 둔 채 화면만 바꿔 가며
  BUNDLE=com.aingcheck.qa.bare; defaults write $BUNDLE fix none; open Bare.app; sleep 4
  act "signin $E;signin $M;signin $X;fix default;signin $E;signin $M;fix watch;signin $E;signin $M;fix newpw;signin $E;fix named;signin $E;signin $M;fix none;signin $E;signin $B" || true; told "빈 앱(켜 둔 채)"
  # ③ 새로 켤 때마다 되돌리는 법을 바꿔 상자가 다시 뜨는지
  for how in kill term helper name; do for k in 1 2; do
    case $how in kill) pkill -KILL -x Bare;; term) pkill -TERM -x Bare;; helper) pkill -x Bare; pkill -KILL -f 'com.apple.SafariPlatformSupport.Helper'; pkill -KILL -i autofill;; name) pkill -x Bare; /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.aingcheck.qa.bare$k" Bare.app/Contents/Info.plist; codesign -s - --force Bare.app 2>/dev/null; BUNDLE=com.aingcheck.qa.bare$k; defaults write $BUNDLE log "$LOG";; esac
    sleep 2; open Bare.app; sleep 4; act "signin $E" || true; told "빈 앱 새로($how $k)"; done; done
  # ④ 출시된 앱을 새로 켜서(돕는 프로세스도 새로) · 상자를 못 뜨게 하는 설정 · 아래 화살표로 고르기는 맨 끝
  BUNDLE="$REAL_BUNDLE"; for how in helper off down; do
    [ -z "$(pid)" ] || kill -TERM "$(pid)"; sleep 2; pkill -KILL -f 'com.apple.SafariPlatformSupport.Helper'; [ $how != off ] || defaults write "$BUNDLE" NSAutoFillHeuristicControllerEnabled -bool false; [ $how != down ] || defaults delete "$BUNDLE" NSAutoFillHeuristicControllerEnabled
    open -a "$APP"; sleep 4; if [ $how = down ]; then act "signin $D" || true; else act "signin $E;signin $M" || true; fi; told "출시 앱 새로($how)"; done
  grep -aE '"key"|"from"' "$LOG" | cut -c1-400 > "$OUT/bare-keys.txt"
  pkill -x Bare; BUNDLE="$REAL_BUNDLE"; kill "$KEYS"
fi

if sealed; then say "끝난 뒤 막기 확인: 운영 서버의 진짜 주소로 못 나감"; else result "막기|풀려 있음"; fi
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
