#!/usr/bin/env bash
# 폰 게임 손가락 시험 관문(출시 전 전체 시험의 한 칸) — 진짜 터치(XCUITest)로 게임 조작이 엔진에 닿는지 잰다.
#
# 까닭: 12-21 폰 탱크 1:1 이 안 움직인 고장(이동 막대 누름이 코어에 닿지 않음)은 맥 `swift test`(스토어 함수부터 시작)와 화면 캡처로는 안 잡혔다.
#   손가락 시험(`ios/UITests/AingCheckTankDuelTouchTests.swift` · `AingCheckGamesControlsTouchTests.swift`)은 그 길을 지나지만 어떤 스크립트에도
#   없어 손으로 돌릴 때만 돌았다(12-22 입력 연결 검토 ③ · 상시 규칙 #r_xstqW2MNqxbG · #r_xUCeHcKLSfgO).
#   이 관문은 그 시험을 한 줄로 돌리고, 하나라도 빨가면(또는 시험이 0개 돌면) 0 이 아닌 값으로 끝난다 — 0 이 아니면 내지 않는다.
#
# 사용(헤드리스 — Simulator.app 창을 띄우지 않는다 · 꺼진 기기면 simctl 로 켠다):
#   ios/scripts/touch-play-gate.sh <시뮬레이터 UDID> [derivedDataPath] [결과 폴더]
#   예) ios/scripts/touch-play-gate.sh 65746FDA-6F0D-44FF-B96D-CFBFACEC7692 /tmp/dd-touch /tmp/touch-gate
# 환경 값(선택):
#   AING_TOUCH_APPEARANCE=light|dark  앱 화면 모드(시험이 -AingCheckDemoAppearance 로 넘긴다 · 없으면 앱 기본 다크)
#   AING_TOUCH_SKIP_BUILD=1           build-for-testing 을 건너뛴다(같은 derivedDataPath 로 이미 빌드했을 때)
#   AING_TOUCH_TESTS="클래스/메서드 …"  돌릴 시험을 바꾼다(기본은 아래 GATE_TESTS)
#
# 기본으로 도는 시험(모두 DEBUG 데모 장면 — 가짜 서버 · 진짜 화면 · 진짜 스토어):
#   · 탱크 1:1 한 판(이동 막대 · 겨눔 · 발사 · 지뢰 · 쥔 채 판 끝 · [다시 신청] 판 두 번 · 준비 기다림에 쥔 엄지)
#   · 윷 잡기 · 업기 · '나는'(참먹이) 도착 고리 · 윷 연습 한 판 · 언덕 혼자 페달 · 줄다리기 연습 · 두 손가락 · 탱크 겨눔 막대
# 걸리는 시간: 약 12~15분(윷 연습 한 판이 가장 길다).
# 빌드 잠금이 있는 맥이면 부르는 쪽이 감싼다: lockf -k <잠금 파일> ios/scripts/touch-play-gate.sh …
set -uo pipefail

UDID="${1:?시뮬레이터 UDID 를 주세요(xcrun simctl list devices)}"
DD="${2:-$(mktemp -d /tmp/aing-touch-dd.XXXXXX)}"
OUT="${3:-$(mktemp -d /tmp/aing-touch-gate.XXXXXX)}"
HERE="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$HERE/../AingCheck.xcodeproj"
mkdir -p "$OUT"

GATE_TESTS=(
  AingCheckTankDuelTouchTests
  AingCheckGamesControlsTouchTests
)
if [[ -n "${AING_TOUCH_TESTS:-}" ]]; then read -r -a GATE_TESTS <<< "$AING_TOUCH_TESTS"; fi
ONLY=()
for t in "${GATE_TESTS[@]}"; do ONLY+=("-only-testing:AingCheckUITests/$t"); done

if [[ -n "${AING_TOUCH_APPEARANCE:-}" ]]; then export TEST_RUNNER_AING_TOUCH_APPEARANCE="$AING_TOUCH_APPEARANCE"; fi

# 기기 켜기(창 없음). 이미 켜져 있으면 그대로.
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || { echo "FAIL: 시뮬레이터 $UDID 가 안 켜졌다"; exit 3; }

if [[ "${AING_TOUCH_SKIP_BUILD:-0}" != 1 ]]; then
  ( cd "$HERE/.." && xcodegen generate --quiet ) || { echo "FAIL: xcodegen"; exit 4; }
  xcodebuild build-for-testing -project "$PROJECT" -scheme AingCheck \
    -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DD" \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= \
    > "$OUT/build-for-testing.log" 2>&1 || { echo "FAIL: build-for-testing — $OUT/build-for-testing.log"; tail -20 "$OUT/build-for-testing.log"; exit 5; }
fi

BUNDLE="$OUT/touch-gate-$(date +%m%d-%H%M%S).xcresult"
LOG="${BUNDLE%.xcresult}.log"
xcodebuild test-without-building -project "$PROJECT" -scheme AingCheck \
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DD" \
  -resultBundlePath "$BUNDLE" -parallel-testing-enabled NO "${ONLY[@]}" > "$LOG" 2>&1
RC=$?

# 숫자로 판정: 돈 시험 수 · 실패 수(xcodebuild 끝 줄 'Executed N tests, with F failures').
SUMMARY="$(grep -E "Executed [0-9]+ tests?, with [0-9]+ failures?" "$LOG" | tail -1)"
RAN="$(sed -E 's/.*Executed ([0-9]+) tests?.*/\1/' <<< "$SUMMARY")"
FAILED="$(sed -E 's/.*with ([0-9]+) failures?.*/\1/' <<< "$SUMMARY")"
grep -E "Test Case '.*' (passed|failed)" "$LOG" | sed -E "s/.*-\[AingCheckUITests\.//; s/\]'//"
echo "관문: 돈 시험 ${RAN:-0} · 실패 ${FAILED:-?} · xcodebuild ${RC} · 기록 $LOG"
if [[ $RC -ne 0 || -z "$SUMMARY" || "${RAN:-0}" -eq 0 || "${FAILED:-1}" -ne 0 ]]; then
  echo "FAIL: 손가락 시험 관문 — 내지 않는다"
  grep -E "error: |XCTAssert|failed \(" "$LOG" | head -20
  exit 1
fi
echo "OK: 손가락 시험 관문 통과"
