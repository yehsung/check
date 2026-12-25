#!/bin/bash
# 클라우드 맥에서 플래피 · 타이밍 바를 재고 한 판씩 두기. 사용: run.sh <aing-check.app> <결과 폴더>
# 운영 서버의 진짜 주소로 못 나가는 것을 확인한 뒤에만 앱을 켠다. 열쇠 · 계정 없이 뜬다.
set -uo pipefail
APP="$1"; OUT="$2"; HOST=xfnhfjvubetkdnfkfljg.supabase.co; HERE="$(cd "$(dirname "$0")" && pwd)"; mkdir -p "$OUT"
{ sw_vers; sysctl -n machdep.cpu.brand_string hw.ncpu; system_profiler SPDisplaysDataType | grep -E 'Chipset|Resolution|Refresh|Main Display'; } > "$OUT/tools.txt" 2>&1; cat "$OUT/tools.txt"
xcrun swiftc -O "$HERE/player.swift" -o "$RUNNER_TEMP/player" || exit 1
printf '127.0.0.1 %s\n::1 %s\n' "$HOST" "$HOST" | sudo tee -a /etc/hosts > /dev/null; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder || true
printf 'block return out quick proto { tcp udp } from any to { 104.16.0.0/13, 104.24.0.0/14, 172.64.0.0/13, 162.158.0.0/15, 188.114.96.0/20, 2606:4700::/32, 2a06:98c0::/29, 160.79.104.0/21, 2607:6bc0::/48 }\n' > "$RUNNER_TEMP/pf.conf"
REALS="$(dig +short A "$HOST" @8.8.8.8; dig +short A "$HOST" @9.9.9.9)"
sudo pfctl -q -f "$RUNNER_TEMP/pf.conf"; sudo pfctl -q -e 2>/dev/null
sudo pfctl -s info 2>/dev/null | grep -q 'Status: Enabled' || { echo "::error::막는 장치가 안 켜졌다"; exit 1; }
SEEN=
for ip in $REALS; do case "$ip" in [0-9]*.[0-9]*.[0-9]*.[0-9]*) SEEN=1
  if curl -sSk -m 5 -o /dev/null --noproxy '*' --connect-to "$HOST:443:$ip:443" "https://$HOST/" 2>/dev/null; then echo "::error::막기가 샜다 — 앱을 켜지 않는다"; exit 1; fi;; esac; done
[ -n "$SEEN" ] || { echo "::error::운영 주소를 못 풀어 막혔는지 확인 못 함"; exit 1; }
echo "막기 확인: 운영 서버의 진짜 주소로 못 나감" | tee "$OUT/seal.txt"
defaults write com.apple.universalaccess reduceMotion -bool false
defaults write kingcheck check.firstRun.popoverShown -bool true   # 첫 실행 안내가 판을 가린다
defaults write com.apple.dock autohide -bool true; killall Dock 2>/dev/null; sleep 2
BIN="$APP/Contents/MacOS/check"; FAIL=0
play() {   # 이름 게임 박자 방식 초 [녹화 초]
  local d="$OUT/$1"; mkdir -p "$d"; local rec=
  if [ -n "${6:-}" ]; then screencapture -v -V "$6" "$d/screen.mov" > "$d/rec.log" 2>&1 < /dev/null & rec=$!; sleep 2; fi
  "$BIN" --smooth-probe "$2" --smooth-out "$d" --smooth-pace "$3" > "$d/app.log" 2>&1 & local app=$!
  "$RUNNER_TEMP/player" "$d/state.txt" "$2" "$4" "$5" "$d/journal.txt" > "$d/player.log" 2>&1; local rc=$?
  ps -o time=,%cpu= -p "$app" > "$d/cpu.txt"; [ -n "$rec" ] && wait "$rec"; sleep 1.5; kill "$app" 2>/dev/null; wait "$app" 2>/dev/null; sleep 2
  echo "$1 rc=$rc $(tail -1 "$d/journal.txt")"; return $rc
}
# 한 번 켜 두고 데운다(첫 켜기의 준비가 값에 안 섞이게). 그 뒤 차례를 돌려 가며 잰다. 재는 동안에는 녹화하지 않는다.
play warm flappy now measure 15
for r in 1 2 3; do
  case $r in 2) order="beat now";; *) order="now beat";; esac
  for pace in $order; do for g in flappy timing_bar; do play "m$r-$g-$pace" $g $pace measure 40; done; done
done
play idle-timing_bar-now timing_bar now idle 40; play idle-timing_bar-beat timing_bar beat idle 40
# 두다가 빨간 단추로 닫으면 화면 신호가 끊겨야 한다(배터리).
play close-flappy flappy beat close 20; play close-timing_bar timing_bar beat close 20; play close-switch flappy beat switch 20 25
for g in flappy timing_bar switch; do /usr/bin/python3 -I "$HERE/closed.py" "$OUT/close-$g" || FAIL=1; done
# 게임 창은 밝은 모드에서도 늘 어둡다(CheckMiniGameWindow) — 한 판씩이면 된다. 플래피가 3점 전에 죽으면 멈춤을 못 해 보니 세 번까지.
for try in 1 2 3; do play "full-flappy-$try" flappy beat full 110 60 && break; [ $try = 3 ] && FAIL=1; done
for try in 1 2; do play "full-timing_bar-$try" timing_bar beat full 90 50 && break; [ $try = 2 ] && FAIL=1; done
cat "$OUT"/close-*/closed.txt; sudo pfctl -v -s rules > "$OUT/seal-count.txt" 2>/dev/null; sudo pfctl -q -d 2>/dev/null
cp ~/Library/Logs/DiagnosticReports/check-*.ips "$OUT/" 2>/dev/null
/usr/bin/python3 -I "$HERE/analyze.py" "$OUT"/m?-* "$OUT"/idle-* "$OUT"/full-* | tee "$OUT/result.txt"
exit $FAIL
