#!/usr/bin/env bash
# 게임 손가락 시험 묶음 — 출시마다 돌리고 영상을 출시 확인표에 붙인다(상시 규칙 r_xUCeHcKLSfgO · r_xstqW2MNqxbG · r_WSoxYn9xDdtx).
# 창 없는 시뮬레이터(헤드리스)에서 XCUITest 가 화면을 실제로 누르고 끈다. 대표님 아이폰 · 화면 · 소리를 쓰지 않는다.
# 게임 손가락 시험 클래스를 새로 만들면 아래 표에 더한다 — `GameTouchTestsRegistryTests` 가 빠진 클래스를 잡는다.
#
# 사용: ios/scripts/run-game-touch-tests.sh <시뮬레이터 UDID> <결과 폴더> [dark|light]
#   DERIVED_DATA=<빌드 폴더>(기본 <결과 폴더>/dd) · SKIP_BUILD=1 이면 build-for-testing 을 건너뛴다.
# 결과: <결과 폴더>/<클래스>-<모드>.mp4 · .xcresult · .log · summary.txt(돌린 커밋 · 작업 트리 · 클래스마다 passed/failed)
# 출시 관문: 아카이브 전에 ios/scripts/require-game-touch-pass.sh <summary.txt> — 같은 커밋 · 깨끗한 트리에서 전부 통과가 아니면 멈춘다.
set -uo pipefail

GAME_TOUCH_TESTS=(
  SantaBossPlayUITests
  AingCheckTankDuelTouchTests
  AingCheckGamesControlsTouchTests
  AingCheckGroupPhotoCropTouchTests
  AingCheckGroupPhotoServerTouchTests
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
# 그룹 사진 시험(AingCheckGroupPhotoServerTouchTests) 준비 — 이 컴퓨터 안의 가짜 서버와, 사진첩에 넣을 시험 사진 세 장(마지막에 넣은 것이 고르개 맨 앞).
PHOTO_PORT="${AING_PHOTO_PORT:-18941}"
python3 -I ios/scripts/group-photo-test-server.py "$PHOTO_PORT" "$OUT/photo-server.log" > "$OUT/photo-server.err" 2>&1 &
photo_server=$!
trap 'kill "$photo_server" 2>/dev/null' EXIT
python3 -I ios/scripts/group-photo-test-server.py --samples "$OUT/samples" > "$OUT/samples.log" 2>&1 || { echo "시험 사진을 못 만들었다 — $OUT/samples.log"; exit 2; }
for photo in tall-red wide-blue huge-green; do xcrun simctl addmedia "$U" "$OUT/samples/$photo.jpg" || exit 2; sleep 2; done
kill -0 "$photo_server" 2>/dev/null || { echo "가짜 서버가 안 떴다 — $OUT/photo-server.err"; exit 2; }
failed=0
{
  echo "head $(git rev-parse HEAD)"
  if [[ -z "$(git status --porcelain)" ]]; then echo "tree clean"; else echo "tree dirty"; fi
  echo "mode $MODE"
  if [[ "${SKIP_BUILD:-0}" != 1 ]]; then echo "build fresh"; else echo "build skipped"; fi
} > "$OUT/summary.txt"
for test in "${GAME_TOUCH_TESTS[@]}"; do
  name="$test-$MODE"
  xcrun simctl io "$U" recordVideo --codec=h264 "$OUT/$name.mp4" > "$OUT/$name.rec.log" 2>&1 &
  recorder=$!
  sleep 3
  TEST_RUNNER_AING_PHOTO_PORT="$PHOTO_PORT" TEST_RUNNER_SANTA_APPEARANCE="$MODE" xcodebuild test-without-building -project ios/AingCheck.xcodeproj -scheme AingCheck \
    -destination "platform=iOS Simulator,id=$U" -derivedDataPath "$DD" -only-testing:"AingCheckUITests/$test" \
    -resultBundlePath "$OUT/$name.xcresult" > "$OUT/$name.log" 2>&1
  status=$?
  kill -INT "$recorder" 2>/dev/null; wait "$recorder" 2>/dev/null
  if [[ $status == 0 ]]; then echo "$test passed" | tee -a "$OUT/summary.txt"; else echo "$test FAILED ($OUT/$name.log)" | tee -a "$OUT/summary.txt"; failed=1; fi
done
[[ $failed == 0 ]] && echo "all passed" >> "$OUT/summary.txt"
exit $failed
