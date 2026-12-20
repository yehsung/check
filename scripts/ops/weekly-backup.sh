#!/bin/bash
# 운영 DB 주 1회 백업 — 대표 결정(11-03) "주 1회 자동 백업(4벌 보관)". **사진(Storage 본체)까지** 받는다.
#
# 이 파일은 저장소 정본(버전 관리)이다. 지금 돌고 있는 것은 ~/aing-check-ops/weekly-backup.sh(LaunchAgent
# com.aingcheck.weekly-backup)이고, 그 사본은 --download-storage 없이 DB 만 받는다. 이 정본으로 바꾸는 것(사진 포함 켜기 —
# 운영 Storage 를 service_role 로 읽는다)은 운영 결정이다: docs/ops/stability-runbook.md 3절 "켜는 법".
#
# launchd 가 매일 04:30 에 깨운다. 아래 두 조건이 모두 맞을 때만 저장소의 scripts/ops/backup-db.sh --keep 4 --download-storage 를 돈다.
#   - KST 02~06시: 잠든 맥이 낮에 깨어 밀린 실행을 하면 건너뛴다.
#   - 마지막 성공이 6.5일 이상 지났거나 성공 기록이 없다: 한 주를 놓치면(실패 포함) 다음 새벽에 받는다.
# 결과는 ~/aing-check-backups/<UTC 시각>/ 에 쌓이고, 완료본은 최신 4개만 남는다. 개인정보가 들어 있으니 이 맥 밖으로 옮기지 마라
# (맥 밖 암호화 사본은 대표 결정 전이다). 끊김 확인: scripts/ops/backup-freshness.sh (8일 넘으면 STALE — 사진을 받는 동안은
# 사진 대조를 통과한 마지막 완료본도 8일 넘으면 'STALE 사진').
# 해제: launchctl bootout gui/$(id -u)/com.aingcheck.weekly-backup
#
# 시험용 덮어쓰기(운영 실행에서는 쓰지 않는다):
#   CHECK_OPS_DIR          기록 폴더(기본 ~/aing-check-ops — backup.log · backup-last-ok)
#   CHECK_BACKUP_DB        백업 스크립트(기본 /Users/yesung/check/scripts/ops/backup-db.sh)
#   CHECK_BACKUP_NOW_HOUR  지금 KST 시(0~23) 대신 쓸 값
#   CHECK_BACKUP_EXTRA_PATH PATH 앞에 붙일 폴더(가짜 docker · open · osascript 등)
#   CHECK_BACKUP_NOTIFY=0  실패 알림(osascript)을 띄우지 않는다
set -uo pipefail
export PATH="${CHECK_BACKUP_EXTRA_PATH:+$CHECK_BACKUP_EXTRA_PATH:}/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
OPS="${CHECK_OPS_DIR:-$HOME/aing-check-ops}"
BACKUP_DB="${CHECK_BACKUP_DB:-/Users/yesung/check/scripts/ops/backup-db.sh}"
LOG="$OPS/backup.log"
MARK="$OPS/backup-last-ok"
now() { TZ=Asia/Seoul date '+%F %T KST'; }
say() { echo "$(now) $*" >>"$LOG"; }
# 알림 제목은 무엇이 실패했는지 말한다 — 사진 부분만 실패(5·6)면 DB 백업은 완료본으로 남았으니 'DB 백업 실패' 라고 하지 않는다
# (codex 리뷰 O02 셋째 판). osascript 는 PATH 로 찾는다(위에서 /usr/bin 을 고정했다 — 시험은 EXTRA_PATH 의 가짜를 앞세운다).
FAIL_TITLE="aing-check DB 백업 실패"
fail() {
  say "실패[$FAIL_TITLE]: $*"
  if [ "${CHECK_BACKUP_NOTIFY:-1}" != 0 ]; then
    osascript -e "display notification \"$*\" with title \"$FAIL_TITLE\"" >/dev/null 2>&1 || true
  fi
  exit 1
}

h="${CHECK_BACKUP_NOW_HOUR:-$(TZ=Asia/Seoul date +%H)}"; h=$((10#$h))
if [ "$h" -lt 2 ] || [ "$h" -ge 6 ]; then say "건너뜀: 새벽 2~6시가 아님(${h}시)"; exit 0; fi
if [ -f "$MARK" ]; then
  age=$(( $(date +%s) - $(stat -f %m "$MARK") ))
  if [ "$age" -lt 561600 ]; then say "건너뜀: 마지막 성공 뒤 $((age / 3600))시간"; exit 0; fi
fi

if ! docker info >/dev/null 2>&1; then
  say "Docker 가 꺼져 있어 켠다"
  open -g -a Docker >/dev/null 2>&1 || true
  for _ in $(seq 1 36); do docker info >/dev/null 2>&1 && break; sleep 5; done
  docker info >/dev/null 2>&1 || fail "Docker 가 3분 안에 켜지지 않았다"
fi

say "시작(사진 포함)"
# --download-storage: 사진 본체까지 받고, 받기가 실패하거나 개수·바이트가 운영 집계와 다르면 backup-db.sh 가 5·6 으로 끝난다.
# 그때도 DB 덤프는 완료본으로 남는다(마지막 줄 = 그 경로, manifest storage_download.verified=false). 사진이 빠졌으니 성공 표시는
# 안 남긴다 → 다음 새벽에 다시 받는다. 그 밖의 실패는 완료본이 없다.
out=$("$BACKUP_DB" --keep 4 --download-storage 2>>"$LOG"); rc=$?
case "$rc" in
  0) ;;
  5|6)
    say "DB 백업은 완료본으로 남음: $(echo "$out" | tail -1)"
    FAIL_TITLE="aing-check 사진 백업 실패(DB 백업은 완료)"
    fail "사진(Storage) 백업 실패 — backup-db.sh 종료 코드 $rc(DB 백업은 완료, 다음 새벽에 다시)" ;;
  *) fail "backup-db.sh 종료 코드 $rc" ;;
esac
echo "$out" | tail -1 >"$MARK"
say "성공: $(tail -1 "$MARK")"
