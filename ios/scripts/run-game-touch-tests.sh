#!/usr/bin/env bash
# 게임 손가락 시험 묶음 — 출시마다 돌리고 영상을 출시 확인표에 붙인다(상시 규칙 r_xUCeHcKLSfgO · r_xstqW2MNqxbG · r_WSoxYn9xDdtx).
# 창 없는 시뮬레이터(헤드리스)에서 XCUITest 가 화면을 실제로 누르고 끈다. 대표님 아이폰 · 화면 · 소리를 쓰지 않는다.
# 게임 손가락 시험 클래스를 새로 만들면 아래 표에 더한다 — `GameTouchTestsRegistryTests` 가 빠진 클래스를 잡는다.
#
# 사용: ios/scripts/run-game-touch-tests.sh <시뮬레이터 UDID> <결과 폴더> [dark|light]
#   DERIVED_DATA=<빌드 폴더>(기본 <결과 폴더>/dd) · SKIP_BUILD=1 이면 build-for-testing 을 건너뛴다.
# 결과: <결과 폴더>/<클래스>-<모드>.mp4 · .xcresult · .log · summary.txt(클래스마다 passed/failed)
set -uo pipefail

GAME_TOUCH_TESTS=(
  SantaBossPlayUITests
  AingCheckTankDuelTouchTests
  AingCheckGamesControlsTouchTests
)

U="${1:?시뮬레이터 UDID}"
OUT="${2:?결과 폴더}"
MODE="${3:-dark}"
DD="${DERIVED_DATA:-$OUT/dd}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
mkdir -p "$OUT"
cd "$ROOT" || exit 9

if [[ "${SKIP_BUILD:-0}" != 1 ]]; then
  xcodebuild build-for-testing -project ios/AingCheck.xcodeproj -scheme AingCheck \
    -destination "platform=iOS Simulator,id=$U" -derivedDataPath "$DD" > "$OUT/build-for-testing.log" 2>&1 \
    || { echo "build-for-testing 실패 — $OUT/build-for-testing.log"; exit 2; }
fi

xcrun simctl ui "$U" appearance "$MODE"
failed=0
: > "$OUT/summary.txt"
for test in "${GAME_TOUCH_TESTS[@]}"; do
  name="$test-$MODE"
  xcrun simctl io "$U" recordVideo --codec=h264 "$OUT/$name.mp4" > "$OUT/$name.rec.log" 2>&1 &
  recorder=$!
  sleep 3
  TEST_RUNNER_SANTA_APPEARANCE="$MODE" xcodebuild test-without-building -project ios/AingCheck.xcodeproj -scheme AingCheck \
    -destination "platform=iOS Simulator,id=$U" -derivedDataPath "$DD" -only-testing:"AingCheckUITests/$test" \
    -resultBundlePath "$OUT/$name.xcresult" > "$OUT/$name.log" 2>&1
  status=$?
  kill -INT "$recorder" 2>/dev/null; wait "$recorder" 2>/dev/null
  if [[ $status == 0 ]]; then echo "$test passed" | tee -a "$OUT/summary.txt"; else echo "$test FAILED ($OUT/$name.log)" | tee -a "$OUT/summary.txt"; failed=1; fi
done
exit $failed
