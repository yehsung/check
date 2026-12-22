#!/bin/bash
# 클라우드 맥에서 로그인 창 열기 → 닫기 · 마치기. 사용: run.sh <aing-check.app> <이름> [회수=5]   (결과: $OUT/<이름>)
set -uo pipefail
APP_SRC="$1"; SIDE="$2"; ROUNDS="${3:-5}"
HOST=xfnhfjvubetkdnfkfljg.supabase.co
HERE="$(cd "$(dirname "$0")" && pwd)"; T="$RUNNER_TEMP/login"; mkdir -p "$T" "$OUT/$SIDE"
{ sw_vers; swift --version; } > "$OUT/$SIDE/tools.txt" 2>&1; cat "$OUT/$SIDE/tools.txt"
swiftc -O "$HERE/LoginPlayer.swift" -o "$T/loginplayer" || exit 1

# 운영 주소를 이 기계로 — 가짜 인증 서버가 답한다. 셋을 겹친다: /etc/hosts · 시스템 프록시 · 바깥 길 막기(pf).
# /etc/hosts 만 두었을 때 앱이 그것을 건너뛰고 운영 서버로 갔다(12-22).
cd "$T"
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -keyout key.pem -out cert.pem -subj "/CN=$HOST" \
  -addext "subjectAltName=DNS:$HOST" -addext "extendedKeyUsage=serverAuth" 2>/dev/null || exit 1
sudo security authorizationdb write com.apple.trust-settings.admin allow
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain cert.pem || exit 1
printf '127.0.0.1 %s\n::1 %s\n' "$HOST" "$HOST" | sudo tee -a /etc/hosts > /dev/null
sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder || true
echo close > mode.txt; : > "$OUT/$SIDE/server.jsonl"; chmod 666 "$OUT/$SIDE/server.jsonl"
sudo /usr/bin/python3 -I "$HERE/fake_auth.py" "$T/cert.pem" "$T/key.pem" "$T/mode.txt" "$OUT/$SIDE/server.jsonl" > "$OUT/$SIDE/server.log" 2>&1 &
sleep 4
/usr/bin/curl -sS -m 5 "https://$HOST/anything" | grep -q fake_server || { echo "::error::가짜 서버가 답하지 않음"; cat "$OUT/$SIDE/server.log"; exit 1; }

# 운영 서버 앞의 주소 덩이(Cloudflare) 전체를 막는다 — 프록시를 건너뛰어도 못 나간다. 안 막히면 앱을 켜지 않는다.
printf 'block return out quick proto { tcp udp } from any to { 104.16.0.0/13, 104.24.0.0/14, 172.64.0.0/13, 162.158.0.0/15, 188.114.96.0/20, 2606:4700::/32, 2a06:98c0::/29 }\n' > pf.conf
sudo pfctl -q -f pf.conf; sudo pfctl -q -e 2>/dev/null; sudo pfctl -s rules | tee "$OUT/$SIDE/seal.txt"
for ip in $(dig +short A "$HOST" @1.1.1.1; dig +short A "$HOST" @8.8.8.8); do
  case "$ip" in [0-9]*.[0-9]*.[0-9]*.[0-9]*) REAL=1
    if curl -sS -m 5 -o /dev/null --noproxy '*' --connect-to "$HOST:443:$ip:443" "https://$HOST/" -k 2>/dev/null; then echo "::error::막기가 샜다 — 앱을 켜지 않는다"; exit 1; fi;;
  esac
done
[ -n "${REAL:-}" ] || { echo "::error::운영 주소를 못 풀어 막혔는지 확인 못 함"; exit 1; }
echo "막기 확인: 운영 서버의 진짜 주소로 못 나감" | tee -a "$OUT/$SIDE/seal.txt"
networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' | while read -r service; do
  sudo networksetup -setsecurewebproxy "$service" 127.0.0.1 444 < /dev/null; sudo networksetup -setwebproxy "$service" 127.0.0.1 444 < /dev/null
done
sleep 2; scutil --proxy | tee -a "$OUT/$SIDE/seal.txt"
/usr/bin/curl -sS -m 5 -x http://127.0.0.1:444 "https://$HOST/through-proxy" | grep -q fake_server || { echo "::error::프록시가 답하지 않음"; exit 1; }

[ -d /Applications/aing-check.app ] && { mkdir -p "$T/previous"; sudo mv /Applications/aing-check.app "$T/previous/"; }
ditto "$APP_SRC" /Applications/aing-check.app
for key in CFBundleShortVersionString CFBundleVersion AingSourceCommit; do
  echo "$key=$(/usr/libexec/PlistBuddy -c "Print :$key" /Applications/aing-check.app/Contents/Info.plist 2>/dev/null)"
done | tee "$OUT/$SIDE/app.txt"
shasum -a 256 /Applications/aing-check.app/Contents/MacOS/check | tee -a "$OUT/$SIDE/app.txt"

for mode in cancel close finish; do
  echo "$mode" > mode.txt
  screencapture -v -k -V 240 "$OUT/$SIDE/$mode-screen.mov" > "$OUT/$SIDE/$mode-screencapture.log" 2>&1 < /dev/null & REC=$!
  sleep 2
  "$T/loginplayer" --app /Applications/aing-check.app --mode "$mode" --rounds "$ROUNDS" \
    --server-log "$OUT/$SIDE/server.jsonl" --out "$OUT/$SIDE/$mode" 2>&1 | tee "$OUT/$SIDE/$mode.log"
  wait "$REC"
done
# 앱이 서버에 못 물으면 단추가 안 뜬다 — 까닭을 남긴다(통신 기록 줄만).
log show --last 15m --style compact --predicate 'process == "check" AND subsystem == "com.apple.CFNetwork"' 2>/dev/null \
  | grep -iE "error|fail|trust|tls|finished" | tail -n 200 > "$OUT/$SIDE/network.log"
mkdir -p "$OUT/$SIDE/crash"; cp ~/Library/Logs/DiagnosticReports/check-*.ips "$OUT/$SIDE/crash/" 2>/dev/null
for service in $(networksetup -listallnetworkservices | tail -n +2 | grep -v '^\*' | tr ' ' '~'); do
  sudo networksetup -setsecurewebproxystate "${service//\~/ }" off; sudo networksetup -setwebproxystate "${service//\~/ }" off
done; sudo pfctl -q -d 2>/dev/null
grep -h RESULT "$OUT/$SIDE"/*.log
exit 0
