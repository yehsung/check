#!/usr/bin/env bash
# 출시 관문 — 게임 손가락 시험 묶음(run-game-touch-tests.sh)이 **지금 커밋 · 깨끗한 트리**에서 **모든 클래스 통과**했는가.
# 아카이브 전에 부른다(어두운 · 밝은 summary 를 여럿 줄 수 있다). 하나라도 아니면 1 로 멈춘다(상시 규칙 r_xUCeHcKLSfgO · 입력 연결 검토 12-22 ③).
# 사용: ios/scripts/require-game-touch-pass.sh <summary.txt> [<summary.txt> …]
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 9
[[ $# -ge 1 ]] || { echo "summary.txt 를 주세요"; exit 2; }
HEAD_NOW="$(git rev-parse HEAD)"
# 클래스 목록은 run-game-touch-tests.sh 한 곳에서 읽는다.
CLASSES=()
while IFS= read -r c; do CLASSES+=("$c"); done < <(awk '/^GAME_TOUCH_TESTS=\(/{f=1;next} f&&/^\)/{f=0} f{gsub(/[[:space:]]/,""); if($0!="") print}' ios/scripts/run-game-touch-tests.sh)
[[ ${#CLASSES[@]} -ge 1 ]] || { echo "GAME_TOUCH_TESTS 를 못 읽었다"; exit 2; }
bad=0
for summary in "$@"; do
  [[ -f "$summary" ]] || { echo "없음: $summary"; bad=1; continue; }
  grep -qx "head $HEAD_NOW" "$summary" || { echo "다른 커밋에서 돈 결과: $summary ($(grep -m1 '^head ' "$summary") · 지금 $HEAD_NOW)"; bad=1; }
  grep -qx "tree clean" "$summary" || { echo "고친 채(깨끗하지 않은 트리)에서 돈 결과: $summary"; bad=1; }
  grep -qx "build fresh" "$summary" || { echo "빌드를 건너뛰고(SKIP_BUILD) 돈 결과 — 옛 빌드일 수 있다: $summary"; bad=1; }
  for c in "${CLASSES[@]}"; do
    grep -qx "$c passed" "$summary" || { echo "통과 안 함: $c ($summary)"; bad=1; }
    # 실제로 돈 수 — '하나도 안 돌고 통과'와 수를 안 적던 옛 결과를 막는다.
    want=$(LC_ALL=C grep -hE '^[[:space:]]*func test[A-Za-z0-9_]*\(' "ios/UITests/$c.swift" | wc -l | tr -d ' ')
    [[ $want -ge 1 ]] && grep -qx "$c ran $want/$want" "$summary" || { echo "시험이 다 돌지 않음(소스 ${want}개): $c · $(grep -m1 "^$c ran " "$summary" || echo '수 기록 없음') ($summary)"; bad=1; }
  done
  grep -qx "all passed" "$summary" || { echo "끝까지 다 돈 표시(all passed)가 없음: $summary"; bad=1; }
done
[[ $bad == 0 ]] && echo "게임 손가락 시험 통과 확인: ${CLASSES[*]} · $(printf '%s ' "$@")"
exit $bad
