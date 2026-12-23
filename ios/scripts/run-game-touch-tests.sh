#!/usr/bin/env bash
# 게임 손가락 시험 묶음 — 출시마다 돌리고 영상을 출시 확인표에 붙인다(상시 규칙 r_xUCeHcKLSfgO · r_xstqW2MNqxbG · r_WSoxYn9xDdtx).
# 창 없는 시뮬레이터(헤드리스)에서 XCUITest 가 화면을 실제로 누르고 끈다. 대표님 아이폰 · 화면 · 소리를 쓰지 않는다.
# 게임 손가락 시험 클래스를 새로 만들면 아래 표에 더한다 — `GameTouchTestsRegistryTests` 가 빠진 클래스를 잡는다.
#
# 사용: ios/scripts/run-game-touch-tests.sh <시뮬레이터 UDID> <결과 폴더> [dark|light]
#   RECORD="<클래스 …>" 이면 그 묶음만 영상을 남긴다(기본: 전부 · 산타 하나가 660MB). 밝기는 영상 없이 3초마다 찍는 작은 화면 사진으로 잰다.
#   DERIVED_DATA=<빌드 폴더>(기본 <결과 폴더>/dd) · SKIP_BUILD=1 이면 build-for-testing 을 건너뛴다.
# 결과: <결과 폴더>/<클래스>-<모드>.mp4 · .xcresult · .log · summary.txt(돌린 커밋 · 작업 트리 · 클래스마다 ran 통과/소스 · passed/failed)
# 통과 = 종료 코드 0 **그리고** 소스의 `func test…` 수만큼 로그에 실제 통과 줄이 있음. xcodebuild 는 시험을 하나도 안 돌려도
# ("Executed 0 tests" — 생성물 AingCheck.xcodeproj 가 옛것일 때) 0 으로 끝난다(12-22 게임 추가 2 발견). 그래서 프로젝트도 매번 다시 만든다.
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
  (cd ios && xcodegen generate) > "$OUT/xcodegen.log" 2>&1 || { echo "xcodegen 실패 — $OUT/xcodegen.log"; exit 2; }
  xcodebuild build-for-testing -project ios/AingCheck.xcodeproj -scheme AingCheck \
    -destination "platform=iOS Simulator,id=$U" -derivedDataPath "$DD" CHECK_SUPABASE_ANON_KEY= > "$OUT/build-for-testing.log" 2>&1 \
    || { echo "build-for-testing 실패 — $OUT/build-for-testing.log"; exit 2; }
fi

# 봉인: 서버 키가 든 빌드는 켜지 않는다(시험이 운영 서버에 닿지 않게).
APP="$DD/Build/Products/Debug-iphonesimulator/AingCheck.app"
if [[ ! -d "$APP" || -e "$APP/CheckConfig.plist" || -e "$APP/PlugIns/AingCheckWidgets.appex/CheckConfig.plist" ]]; then echo "봉인 실패 — 켜지 않는다"; exit 3; fi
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
  recorder=
  if [[ " ${RECORD-${GAME_TOUCH_TESTS[*]}} " == *" $test "* ]]; then
    xcrun simctl io "$U" recordVideo --codec=h264 "$OUT/$name.mp4" > "$OUT/$name.rec.log" 2>&1 &
    recorder=$!
  fi
  mkdir -p "$OUT/$name.shots"
  ( n=1000; while :; do n=$((n + 1)); xcrun simctl io "$U" screenshot --type=jpeg "$OUT/$name.shots/$n.jpg"; sleep 3; done ) > /dev/null 2>&1 &
  camera=$!
  sleep 3
  TEST_RUNNER_AING_PHOTO_PORT="$PHOTO_PORT" TEST_RUNNER_SANTA_APPEARANCE="$MODE" TEST_RUNNER_AING_TOUCH_APPEARANCE="$MODE" \
    TEST_RUNNER_CROP_APPEARANCE="$MODE" xcodebuild test-without-building -project ios/AingCheck.xcodeproj -scheme AingCheck \
    -destination "platform=iOS Simulator,id=$U" -derivedDataPath "$DD" -only-testing:"AingCheckUITests/$test" \
    -resultBundlePath "$OUT/$name.xcresult" > "$OUT/$name.log" 2>&1
  status=$?
  kill "$camera" 2>/dev/null; wait "$camera" 2>/dev/null
  [[ -n "$recorder" ]] && { kill -INT "$recorder" 2>/dev/null; wait "$recorder" 2>/dev/null; }
  # 소스에 있는 시험 수 = 실제로 통과한 시험 수(건너뛴 것 · 안 돈 것은 통과 줄이 없다).
  expected=$(LC_ALL=C grep -hE '^[[:space:]]*func test[A-Za-z0-9_]*\(' "ios/UITests/$test.swift" | wc -l | tr -d ' ')
  ran=$(LC_ALL=C grep -aoE "Test Case '-\[AingCheckUITests\.$test [A-Za-z0-9_]+\]' passed" "$OUT/$name.log" | sort -u | wc -l | tr -d ' ')
  echo "$test ran $ran/$expected" | tee -a "$OUT/summary.txt"
  # 앱이 정말 그 모드였나 — 휴대폰만 바꾸면 앱은 어두운 채다. 산타는 판이 제 그림이라 빼고 잰다(진짜 밝음 39~100 · 가짜 7~11, 12-23).
  bright=$(python3 -I ios/scripts/app-brightness.py "$OUT/$name.shots" 2>/dev/null || echo -1)
  echo "$test bright $bright" | tee -a "$OUT/summary.txt"
  # 사진 두 묶음은 적기만 한다 — 이 판은 사진을 고르면 만들기 창이 닫을 때까지 어둡다(알려진 것 · 1.0.31 에서 고침).
  if [[ $test != SantaBossPlayUITests && $test != AingCheckGroupPhoto* ]] && { [[ $bright -lt 0 ]] || [[ $MODE == light && $bright -lt 25 ]] || [[ $MODE == dark && $bright -gt 5 ]]; }; then
    echo "$test 앱이 $MODE 모드가 아니었다(밝은 장면 $bright%)" | tee -a "$OUT/summary.txt"; status=70
  fi
  if [[ $status == 0 && $expected -ge 1 && $ran == "$expected" ]]; then echo "$test passed" | tee -a "$OUT/summary.txt"; else echo "$test FAILED ($OUT/$name.log)" | tee -a "$OUT/summary.txt"; failed=1; fi
done
[[ $failed == 0 ]] && echo "all passed" >> "$OUT/summary.txt"
exit $failed
