#!/usr/bin/env bash
# 처음 켜진 앱 손가락 시험(초대 링크 · 그룹 알림 · 인터넷 없이 켠 뒤 — `AingCheckColdStartUITests`). 창 없는 시뮬레이터 · 가짜 서버만.
#
# 사용: ios/scripts/run-cold-start-touch.sh <시뮬레이터 UDID> <결과 폴더> [시험 이름 …]
#   UITEST_CLASS=<시험 묶음>(기본 AingCheckColdStartUITests · AingCheckChatTypingUITests · AingCheckRecordsRankUITests)
#   DERIVED_DATA=<빌드 폴더>(기본 <결과 폴더>/dd) · SKIP_BUILD=1 이면 빌드를 건너뛴다. 이름을 안 주면 소스의 시험 전부.
# 봉인: ① 앱 · 위젯에 서버 키가 없는 빌드인지 확인한 뒤에만 켠다 ② 도는 동안 앱이 맺은 연결을 1초마다 적어, 127.0.0.1 밖이 하나라도 있으면 실패.
# 결과: <결과 폴더>/<시험>.mp4 · .log · .xcresult · server.log · connections.txt · summary.txt(ran 통과/부탁한 수)
set -uo pipefail
U="${1:?시뮬레이터 UDID}"; OUT="${2:?결과 폴더}"; shift 2
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
DD="${DERIVED_DATA:-$OUT/dd}"
PORT="${AING_LOCAL_PORT:-18930}"
CLASS="${UITEST_CLASS:-AingCheckColdStartUITests}"
cd "$ROOT" || exit 9
TESTS=("$@")
if [[ ${#TESTS[@]} == 0 ]]; then
  while IFS= read -r t; do TESTS+=("$t"); done < <(LC_ALL=C grep -oE '^    func test[A-Za-z0-9_]+' "ios/UITests/$CLASS.swift" | sed 's/.*func //')
fi
[[ ${#TESTS[@]} -ge 1 ]] || { echo "시험이 없다"; exit 2; }

if [[ "${SKIP_BUILD:-0}" != 1 ]]; then
  (cd ios && xcodegen generate) > "$OUT/xcodegen.log" 2>&1 || { echo "xcodegen 실패"; exit 2; }
  xcodebuild build-for-testing -project ios/AingCheck.xcodeproj -scheme AingCheck -destination "platform=iOS Simulator,id=$U" \
    -derivedDataPath "$DD" CHECK_SUPABASE_ANON_KEY= CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= \
    > "$OUT/build.log" 2>&1 || { echo "빌드 실패 — $OUT/build.log"; LC_ALL=C grep -a "error:" "$OUT/build.log" | sort -u | cut -c1-300 | head; exit 2; }
fi
APP="$DD/Build/Products/Debug-iphonesimulator/AingCheck.app"
if [[ ! -d "$APP" || -e "$APP/CheckConfig.plist" || -e "$APP/PlugIns/AingCheckWidgets.appex/CheckConfig.plist" ]]; then
  echo "봉인 실패: 서버 키가 든 빌드다 — 켜지 않는다"; exit 3
fi

python3 -I ios/scripts/local-test-server.py "$PORT" "$U" "$OUT/server.log" > "$OUT/server.err" 2>&1 &
server=$!
( while kill -0 "$server" 2>/dev/null; do lsof -nP -iTCP -iUDP -a -c AingCheck -F n 2>/dev/null | sed -n 's/^n.*->//p'; sleep 1; done ) > "$OUT/connections.raw" &
watcher=$!
recorder=
cleanup() { [[ -n "$recorder" ]] && kill -INT "$recorder" 2>/dev/null; kill "$server" "$watcher" 2>/dev/null; }
trap cleanup EXIT
sleep 1; kill -0 "$server" 2>/dev/null || { echo "가짜 서버가 안 떴다"; cat "$OUT/server.err"; exit 2; }

xcrun simctl uninstall "$U" com.yehsung.aingcheck 2>/dev/null
passed=0
echo "head $(git rev-parse HEAD) $([[ -z "$(git status --porcelain)" ]] && echo clean || echo dirty)" > "$OUT/summary.txt"
for t in "${TESTS[@]}"; do
  xcrun simctl io "$U" recordVideo --codec=h264 --force "$OUT/$t.mp4" > /dev/null 2>&1 &
  recorder=$!
  TEST_RUNNER_AING_LOCAL_PORT="$PORT" xcodebuild test-without-building -project ios/AingCheck.xcodeproj -scheme AingCheck \
    -destination "platform=iOS Simulator,id=$U" -derivedDataPath "$DD" -only-testing:"AingCheckUITests/$CLASS/$t" \
    -collect-test-diagnostics never -resultBundlePath "$OUT/$t-$(date +%H%M%S).xcresult" > "$OUT/$t.log" 2>&1
  kill -INT "$recorder" 2>/dev/null; wait "$recorder" 2>/dev/null; recorder=
  if LC_ALL=C grep -aq "Test Case '-\[AingCheckUITests\.$CLASS $t\]' passed" "$OUT/$t.log"; then
    passed=$((passed + 1)); echo "$t passed" | tee -a "$OUT/summary.txt"
  else
    echo "$t FAILED: $(LC_ALL=C grep -aoE "error: -\[.*" "$OUT/$t.log" | head -1 | cut -c1-260)" | tee -a "$OUT/summary.txt"
  fi
done
sort "$OUT/connections.raw" | uniq -c > "$OUT/connections.txt"
leaks=$(grep -vcE ' (127\.0\.0\.1|\[::1\]):' "$OUT/connections.txt")
seen=$(wc -l < "$OUT/connections.txt" | tr -d ' ')
echo "ran $passed/${#TESTS[@]} · 연결 ${seen}곳 중 127.0.0.1 밖 ${leaks}곳" | tee -a "$OUT/summary.txt"
[[ $passed == "${#TESTS[@]}" && $leaks == 0 && $seen -ge 1 ]]
