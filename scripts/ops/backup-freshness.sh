#!/bin/bash
# 운영 DB 백업 끊김 확인 — 읽기만 한다(아무 데도 글을 올리지 않고, 파일을 쓰지 않는다).
#
# 마지막 완료 백업(~/aing-check-backups/<UTC 시각>/ 폴더 이름의 시각)이 기준 일수(기본 8일)보다 오래됐으면 STALE.
# 주간 작업(weekly-backup.sh)은 6.5일마다 받으므로 8일이 넘었다는 것은 한 주를 통째로 놓쳤다는 뜻이다(맥 꺼짐 · Docker · 실패).
# 사진도 같은 기준이다: 최신 완료본이 사진을 받으려 했으면(manifest storage_download 가 null 이 아님) 사진 대조를 통과한
# 마지막 완료본도 기준 안이어야 한다. 아니면(없으면 포함) DB 완료본이 새것이어도 'STALE 사진'(종료 1) — 사진만 몇 주째 실패하는데
# 종료 코드가 0 인 일이 없게(codex 리뷰 O02 셋째 판). 최신 완료본이 사진 없이 받은 것이면(지금 도는 주간 작업) 사진은 보지 않는다.
#
# 사용: scripts/ops/backup-freshness.sh [--max-days N] [--root 폴더] [--ops 폴더]
# 출력: 첫 줄 'backup-freshness: OK|STALE|STALE 사진|MISSING …', 그 아래 최신 완료본의 요약(체크섬 · 명세 · 사진 포함 여부 · 개수).
# 종료 코드: 0 OK · 1 STALE(DB 또는 사진) · 2 MISSING(완료본 없음) · 3 인자 오류
# 출력에는 시각 · 개수만 나온다(경로는 백업 폴더 이름 = UTC 시각뿐, 개인정보 없음).
set -uo pipefail

ROOT="${CHECK_BACKUP_ROOT:-$HOME/aing-check-backups}"
OPS="${CHECK_OPS_DIR:-$HOME/aing-check-ops}"
MAX_DAYS=8
while [ $# -gt 0 ]; do
  case "$1" in
    --max-days) MAX_DAYS="${2:-}"; shift 2 || { echo "backup-freshness: --max-days 값이 없다" >&2; exit 3; };;
    --root) ROOT="${2:-}"; shift 2 || exit 3;;
    --ops) OPS="${2:-}"; shift 2 || exit 3;;
    -h|--help) sed -n '2,13p' "$0"; exit 0;;
    *) echo "backup-freshness: 모르는 인자 $1" >&2; exit 3;;
  esac
done
case "$MAX_DAYS" in ''|*[!0-9]*) echo "backup-freshness: --max-days 는 양의 정수" >&2; exit 3;; esac
[ "$MAX_DAYS" -ge 1 ] || { echo "backup-freshness: --max-days 는 1 이상" >&2; exit 3; }

/usr/bin/python3 -I - "$ROOT" "$OPS" "$MAX_DAYS" <<'PY'
import calendar, json, os, re, sys, time
root, ops, max_days = sys.argv[1], sys.argv[2], int(sys.argv[3])
now = time.time()
done = sorted(n for n in (os.listdir(root) if os.path.isdir(root) else [])
              if re.fullmatch(r"\d{8}T\d{6}Z", n) and os.path.isdir(os.path.join(root, n)))
def age_days(sec):
    return "%.1f일" % (sec / 86400.0)
mark = os.path.join(ops, "backup-last-ok")
mark_line = ""
if os.path.exists(mark):
    mark_line = "성공 표시(backup-last-ok) %s 전" % age_days(now - os.path.getmtime(mark))
if not done:
    print("backup-freshness: MISSING 완료 백업이 없다(%s)%s" % (root, (" · " + mark_line) if mark_line else ""))
    sys.exit(2)
latest = done[-1]
def age_of(n):
    return now - calendar.timegm(time.strptime(n, "%Y%m%dT%H%M%SZ"))
def storage_download_of(n):
    """manifest 의 storage_download. manifest 가 없거나 깨졌으면 None(사진을 받으려 하지 않은 것으로 본다)."""
    try:
        return json.load(open(os.path.join(root, n, "manifest.json"), encoding="utf-8")).get("storage_download")
    except (OSError, ValueError, AttributeError):
        return None
def last_photo_ok():
    for n in reversed(done):
        x = storage_download_of(n)
        if isinstance(x, dict) and x.get("verified") is True:
            return n
    return None
age = age_of(latest)
status = "OK" if age <= max_days * 86400 else "STALE"
# 사진: 최신 완료본이 사진을 받으려 했을 때만 본다. 사진 대조를 통과한 마지막 완료본이 기준보다 오래됐거나 없으면 STALE 사진.
latest_sd = storage_download_of(latest)
photo_last = last_photo_ok() if isinstance(latest_sd, dict) else None
photo_stale = isinstance(latest_sd, dict) and (photo_last is None or age_of(photo_last) > max_days * 86400)
if status == "OK" and photo_stale:
    print("backup-freshness: STALE 사진 — 마지막 사진 포함 완료본 %s (%s기준 %d일) · 마지막 완료 %s (%s 전, DB 는 기준 안) · 완료본 %d개%s" % (
        photo_last or "없음", ("%s 전, " % age_days(age_of(photo_last))) if photo_last else "",
        max_days, latest, age_days(age), len(done), (" · " + mark_line) if mark_line else ""))
else:
    print("backup-freshness: %s 마지막 완료 %s (%s 전, 기준 %d일) · 완료본 %d개%s" % (
        status, latest, age_days(age), max_days, len(done), (" · " + mark_line) if mark_line else ""))
d = os.path.join(root, latest)
has = lambda f: os.path.exists(os.path.join(d, f))
info = ["SHA256SUMS %s" % ("있음" if has("SHA256SUMS") else "없음"),
        "manifest %s" % ("있음" if has("manifest.json") else "없음")]
try:
    m = json.load(open(os.path.join(d, "manifest.json"), encoding="utf-8"))
    info.append("행 %s · 표 %s" % (m.get("prod_rows"), m.get("prod_tables")))
    sd = m.get("storage_download")
    listed = m.get("storage") or []
    listed_objects = sum(int(b.get("objects") or 0) for b in listed)
    if sd and sd.get("verified"):
        info.append("사진 포함(%s개 · %s바이트, 운영 집계와 같음)" % (sd.get("objects"), sd.get("bytes")))
    elif sd:
        # 사진 부분만 실패한 완료본(DB 덤프는 유효) — 마지막으로 사진 대조를 통과한 완료본을 함께 알린다.
        info.append("사진 실패(%s · 문제 %d건, DB 는 완료) · 마지막 사진 포함 완료본 %s" % (
            {"download": "내려받기", "verify": "개수·바이트 대조", "sums": "체크섬"}.get(sd.get("failed_step"), "대조"),
            len(sd.get("problems") or []), photo_last or "없음"))
    else:
        info.append("사진 미포함(운영 목록 %d개 — 본체는 백업 밖)" % listed_objects)
except (OSError, ValueError, TypeError, AttributeError):
    info.append("manifest 를 읽지 못했다")
print("  " + " · ".join(info))
sys.exit(0 if status == "OK" and not photo_stale else 1)
PY
