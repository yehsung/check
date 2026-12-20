#!/bin/bash
# 운영 DB 백업 — roles · schema · data 를 따로 떠서 gzip, SHA256SUMS, 보존 14개.
#
# 왜: 관리 API 백업 조회가 `backups: []`, `pitr_enabled: false` 였다(감사 문서 §6). 조회 가능한 복구본이 없고
#     복원도 검증된 적이 없다. 이 스크립트는 Supabase 공식 이전 절차(roles/schema/data 분리)대로 덤프를 뜬다.
#
# 사용: scripts/ops/backup-db.sh [--keep N] [--no-platform-schema] [--download-storage]
#   --keep N               완료된 백업을 최신 N개만 남긴다(기본 14).
#   --no-platform-schema   auth·storage 스키마 DDL(로컬 복원 훈련용) 덤프를 건너뛴다.
#   --download-storage     Storage 객체(사진 본체)도 내려받는다(scripts/ops/storage-download.py). 기본은 목록·용량만.
#                          내려받기 실패가 하나라도 있거나, 버킷별 개수·바이트가 prod-counts.json 의 운영 집계와 다르면
#                          (scripts/ops/storage-verify.py check) 사진 부분을 실패로 적고 종료 코드 5·6 으로 끝난다 — 사진 빠진 백업을
#                          성공으로 치지 않는다. 그래도 **DB 덤프는 버리지 않는다**: 덤프는 그대로 온전하므로 완료본으로 올리고
#                          manifest 의 storage_download.verified=false(이유 · 버킷별 숫자)로 남긴다(codex 리뷰 O02 둘째 판).
#                          사진 체크섬 줄을 못 쓸 때(storage-verify.py sums 실패 — 줄바꿈·역슬래시 이름 등)도 같다: 종료 6 ·
#                          failed_step=sums, SHA256SUMS 는 DB 덤프 · 요약 파일만 담는다(셋째 판).
# 결과: ~/aing-check-backups/<UTC 시각>/ (폴더 700, 파일 600)
#   prod-counts.json        덤프 직전 운영 표별 정확 행 수 + Storage 버킷별 객체 수·용량(식별자 없음)
#   roles.sql.gz            pg_dumpall --roles-only (예약 역할은 CLI 가 주석 처리)
#   schema.sql.gz           public 등 사용자 스키마 DDL (auth·storage·realtime 등 플랫폼 스키마 제외)
#   platform-schema.sql.gz  auth·storage DDL — 새 Supabase 프로젝트 복원엔 쓰지 않는다(플랫폼이 만든다). 로컬 훈련용.
#   data.sql.gz             --data-only --use-copy (auth·storage·cron 등 데이터 포함, 마이그레이션 이력 제외)
#   storage/<버킷>/…        (--download-storage) 사진 본체. storage-download.json · storage-verify.json 이 요약·대조 결과다.
#   manifest.json · SHA256SUMS(storage/** 포함) · dump.log
# 종료 코드: 0 완료 · 2 인자 · 3 사전 점검 · 4 Docker · 그 밖 덤프 실패(완료본 없음)
#   5 Storage 내려받기 실패 · 6 Storage 개수·바이트 불일치 또는 사진 체크섬 실패 — 이 둘은 DB 완료본을 만든 뒤의 부분 실패다
#   (마지막 줄 = 완료본 경로).
#   보존 정리에서 사진 대조를 통과한 가장 새 완료본 하나는 늘 남긴다(사진이 며칠 실패해도 온전한 사진 묶음이 밀려나지 않게).
# **개인정보가 들어 있다.** 저장소·작업 폴더 밖(기본 ~/aing-check-backups)에만 두고 절대 커밋하지 마라.
#
# 운영 연결 규칙
# - `supabase db dump --linked` 는 Docker 의 supabase/postgres 이미지 안에서 pg_dump 를 돈다(운영 17.6 과 같은 메이저).
#   Homebrew pg_dump 15 는 17 서버를 못 덤프한다. Docker 데몬이 꺼져 있으면 멈춘다.
# - CLI 의 DB 명령은 임시 로그인 역할을 만든다. 동시에 돌리면 역할 초기화가 경합해 pooler 가 끊긴다(실측) —
#   그래서 명령 하나씩, 잠금 래퍼(CHECK_DB_LOCK)가 있으면 그걸 거친다.
# - 비밀값을 인자로 넘기지 않는다(CLI 가 키체인 토큰으로 임시 역할을 받는다).
set -euo pipefail
umask 077

REPO="${CHECK_REPO:-/Users/yesung/check}"
ROOT="${CHECK_BACKUP_ROOT:-$HOME/aing-check-backups}"
KEEP="${CHECK_BACKUP_KEEP:-14}"
LOCK_WRAP="${CHECK_DB_LOCK:-/Users/yesung/.claude/projects/-Users-yesung-check/stab-1030/bin/with-db-lock.sh}"
PROJECT_REF="xfnhfjvubetkdnfkfljg"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLATFORM_SCHEMA=1
DOWNLOAD_STORAGE=0

while [ $# -gt 0 ]; do
  case "$1" in
    --keep) KEEP="$2"; shift 2;;
    --no-platform-schema) PLATFORM_SCHEMA=0; shift;;
    --download-storage) DOWNLOAD_STORAGE=1; shift;;
    -h|--help) sed -n '2,29p' "$0"; exit 0;;
    *) echo "backup-db: 모르는 인자 $1" >&2; exit 2;;
  esac
done
case "$KEEP" in ''|*[!0-9]*) echo "backup-db: --keep 은 양의 정수" >&2; exit 2;; esac
[ "$KEEP" -ge 1 ] || { echo "backup-db: --keep 은 1 이상" >&2; exit 2; }

now_ms() { /usr/bin/python3 -c 'import time; print(int(time.time()*1000))'; }
log() { printf '%s %s\n' "$(date -u +%H:%M:%SZ)" "$*" | tee -a "$WORK/dump.log" >&2; }

# 운영에 붙는 CLI 명령은 한 번에 하나만.
db() {
  if [ -x "$LOCK_WRAP" ]; then "$LOCK_WRAP" "$@"; else (cd "$REPO" && "$@"); fi
}

# ---- 사전 점검: 대상 프로젝트·도구
linked="$(cat "$REPO/supabase/.temp/project-ref" 2>/dev/null || true)"
if [ "$linked" != "$PROJECT_REF" ]; then
  echo "backup-db: $REPO 가 $PROJECT_REF 에 링크되어 있지 않다(현재: ${linked:-없음}). 같은 계정의 다른 프로젝트를 덤프하지 않게 멈춘다." >&2
  exit 3
fi
command -v supabase >/dev/null || { echo "backup-db: supabase CLI 없음" >&2; exit 3; }
if ! docker info >/dev/null 2>&1; then
  echo "backup-db: Docker 데몬이 꺼져 있다 — supabase db dump 는 supabase/postgres 이미지 안에서 pg_dump 를 돈다." >&2
  exit 4
fi

mkdir -p "$ROOT"; chmod 700 "$ROOT"
TS="$(date -u +%Y%m%dT%H%M%SZ)"
WORK="$ROOT/.partial-$TS"
FINAL="$ROOT/$TS"
mkdir -m 700 "$WORK"
# 하루 넘은 실패 잔재(.partial-*)는 지운다 — 완료본은 이름이 시각뿐이라 겹치지 않는다.
find "$ROOT" -maxdepth 1 -type d -name '.partial-*' -mtime +1 -exec rm -rf {} + 2>/dev/null || true

T0=$(now_ms)
STEPS=""
step_done() { STEPS="$STEPS$1=$(( $(now_ms) - $2 ));"; }

# ---- 운영 행 수(정확값)·Storage 목록·cron 일정·vault 이름. 복원 훈련의 비교 기준이라 **data 덤프 바로 앞**에서
# 읽는다(사이가 길면 근무 틱·메시지·세션 같은 뜨거운 표가 그만큼 어긋난다). 읽기 전용 한 번.
COUNT_SQL="select json_build_object(
  'taken_at', now(),
  'server_version', current_setting('server_version'),
  'db_bytes', pg_database_size(current_database()),
  'tables', (select coalesce(json_agg(json_build_object('table', s || '.' || t, 'rows', n) order by s, t), '[]'::json) from (
      select n.nspname as s, c.relname as t,
             (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', n.nspname, c.relname), false, true, '')))[1]::text::bigint as n
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
      where c.relkind in ('r', 'p') and n.nspname in ('public', 'auth', 'storage') and not c.relispartition
        and has_table_privilege(c.oid, 'select')) x),
  -- cron 일정과 vault 비밀 **이름**은 data 덤프에 없다(cron·vault 스키마 제외). 새 프로젝트 복원 때 다시 등록할 목록으로 남긴다.
  'cron_jobs', (case when has_table_privilege('cron.job', 'select') then (select coalesce(json_agg(json_build_object(
      'jobname', j.jobname, 'schedule', j.schedule, 'active', j.active, 'command', j.command) order by j.jobid), '[]'::json) from cron.job j) end),
  'vault_secret_names', (case when has_table_privilege('vault.secrets', 'select') then (select coalesce(json_agg(v.name order by v.name), '[]'::json) from vault.secrets v) end),
  'buckets', (select coalesce(json_agg(json_build_object('bucket', b.id, 'public', b.public, 'objects', x.objects, 'bytes', x.bytes) order by b.id), '[]'::json)
      from storage.buckets b
      left join lateral (select count(*) as objects, coalesce(sum((o.metadata->>'size')::bigint), 0) as bytes
                         from storage.objects o where o.bucket_id = b.id) x on true)
) as snapshot"
prod_counts() {
  local t; t=$(now_ms); log "운영 행 수·Storage 목록"
  db supabase db query --linked -o json "$COUNT_SQL" > "$WORK/prod-counts.raw.json" 2>>"$WORK/dump.log"
  /usr/bin/python3 - "$WORK/prod-counts.raw.json" "$WORK/prod-counts.json" <<'PY'
import json, sys
raw = json.load(open(sys.argv[1]))
def rows_of(x):
    if isinstance(x, list):
        return x
    if isinstance(x, dict):
        for k in ("rows", "result", "data"):
            if isinstance(x.get(k), list):
                return x[k]
    raise SystemExit("prod-counts: 알 수 없는 query 출력 모양")
snap = rows_of(raw)[0]["snapshot"]
if isinstance(snap, str):
    snap = json.loads(snap)
json.dump(snap, open(sys.argv[2], "w"), ensure_ascii=False, indent=1, sort_keys=True)
print("tables=%d rows=%d buckets=%d objects=%d bytes=%d" % (
    len(snap["tables"]), sum(t["rows"] for t in snap["tables"]), len(snap["buckets"]),
    sum(b["objects"] or 0 for b in snap["buckets"]), sum(b["bytes"] or 0 for b in snap["buckets"])), file=sys.stderr)
PY
  rm -f "$WORK/prod-counts.raw.json"
  step_done counts "$t"
}

# ---- 덤프. 순서: roles → schema → (platform) → 행 수 → data. 각 명령은 잠금 아래 하나씩.
dump() {  # dump <이름> <CLI 인자...>
  local name="$1"; shift
  local t; t=$(now_ms)
  log "덤프 $name"
  db supabase db dump --linked "$@" -f "$WORK/$name.sql" >>"$WORK/dump.log" 2>&1
  [ -s "$WORK/$name.sql" ] || { log "덤프 $name 이 비었다"; return 1; }
  gzip -9 "$WORK/$name.sql"
  step_done "$name" "$t"
}
dump roles --role-only
dump schema
if [ "$PLATFORM_SCHEMA" = 1 ]; then dump platform-schema -s auth,storage; fi
prod_counts
dump data --data-only --use-copy

# 행 수 조회와 data 덤프 시작 사이(임시 역할 준비 몇 초)의 쓰기만큼 뜨거운 표는 조금 다를 수 있다 — 훈련이 차이로 보고한다.
# 사진 부분이 실패해도 여기까지 뜬 DB 덤프는 온전하다 — 버리지 않고 완료본으로 올린 뒤 STORAGE_RC(5·6)로 끝낸다.
STORAGE_RC=0
STORAGE_STEP=""   # 사진 부분이 처음 실패한 단계: download | verify | sums
SUMS_FAILED=0
if [ "$DOWNLOAD_STORAGE" = 1 ]; then
  t=$(now_ms); log "Storage 객체 내려받기"
  # 요약 JSON(버킷별 개수·바이트·실패 수)은 파일로 받아 아래 대조에 쓴다. 실패 하나라도 있으면 storage-download.py 가 1 이다.
  if ! /usr/bin/python3 "$SCRIPT_DIR/storage-download.py" --dest "$WORK/storage" >"$WORK/storage-download.json" 2>>"$WORK/dump.log"; then
    log "Storage 내려받기 실패 — 사진 부분을 실패로 적는다. DB 덤프는 완료본으로 둔다(storage-download.json · dump.log)"
    STORAGE_RC=5; STORAGE_STEP=download
  fi
  # 내려받은 개수·바이트(목록 요약과 디스크 실물 둘 다)가 덤프 직전 운영 집계(prod-counts.json buckets)와 같아야 한다.
  # 사이(몇십 초)에 사진이 올라오거나 지워지면 여기서 어긋난다 — 주간 작업이 다음 새벽에 다시 받는다. 받기가 실패했어도
  # 대조는 돌린다: 무엇이 어긋났는지(버킷 이름·숫자만)가 storage-verify.json 에 남는다.
  if ! /usr/bin/python3 "$SCRIPT_DIR/storage-verify.py" check "$WORK" >"$WORK/storage-verify.json" 2>>"$WORK/dump.log"; then
    if [ "$STORAGE_RC" = 0 ]; then
      log "Storage 대조 실패 — 내려받은 개수·바이트가 prod-counts.json 버킷 합계와 다르다(dump.log). DB 덤프는 완료본으로 둔다"
      STORAGE_RC=6; STORAGE_STEP=verify
    fi
  fi
  step_done storage "$t"
fi

# ---- 체크섬·명세. 사진 본체(storage/**)와 그 요약도 SHA256SUMS 에 넣는다 — 복원 훈련의 shasum -c 가 사진까지 확인한다.
( cd "$WORK" && shasum -a 256 ./*.gz prod-counts.json > SHA256SUMS )
if [ "$DOWNLOAD_STORAGE" = 1 ]; then
  ( cd "$WORK" && shasum -a 256 ./storage-download.json ./storage-verify.json >> SHA256SUMS )
  # 사진 체크섬도 사진 부분이다: 실패(줄바꿈·역슬래시 이름 · 읽기 오류)해도 set -e 로 죽어 DB 덤프를 .partial-* 에 버리지 않는다
  # (codex 리뷰 O02 셋째 판). 출력은 성공했을 때만 통째로 붙인다 — 반쯤 쓴 줄이 SHA256SUMS 의 shasum -c 를 깨지 않게.
  if storage_sums="$(/usr/bin/python3 "$SCRIPT_DIR/storage-verify.py" sums "$WORK" 2>>"$WORK/dump.log")"; then
    [ -z "$storage_sums" ] || printf '%s\n' "$storage_sums" >> "$WORK/SHA256SUMS"
  else
    SUMS_FAILED=1
    log "Storage 체크섬 실패 — 사진 파일을 SHA256SUMS 에 넣지 못했다(dump.log). DB 덤프는 완료본으로 둔다"
    if [ "$STORAGE_RC" = 0 ]; then STORAGE_RC=6; STORAGE_STEP=sums; fi
  fi
fi
/usr/bin/python3 - "$WORK" "$TS" "$STEPS" "$(( $(now_ms) - T0 ))" "$REPO" "$STORAGE_RC" "$STORAGE_STEP" "$SUMS_FAILED" <<'PY'
import json, os, subprocess, sys
work, ts, steps, total_ms, repo, storage_rc, storage_step, sums_failed = sys.argv[1:9]
def cat(p):
    try:
        return open(p).read().strip()
    except OSError:
        return None
cli = subprocess.run(["supabase", "--version"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.decode().strip()
files = {f: os.path.getsize(os.path.join(work, f)) for f in sorted(os.listdir(work)) if f.endswith(".gz")}
counts = json.load(open(os.path.join(work, "prod-counts.json")))
# 사진 본체를 받았으면 대조 결과(버킷별 개수·바이트, verified). 받지 않았으면 null(목록만 셌다 — "storage" 가 그 숫자다).
# 사진 부분이 실패했으면 verified=false · failed_step(download|verify|sums) · problems(버킷 이름·숫자만) — DB 덤프는 그래도 유효하다.
sv_path = os.path.join(work, "storage-verify.json")
storage_download = None
if os.path.exists(sv_path):
    try:
        storage_download = json.load(open(sv_path))
    except ValueError:
        storage_download = None
    if not isinstance(storage_download, dict):
        storage_download = {"verified": False, "problems": ["storage-verify.json 을 읽지 못했다"]}
    if storage_rc != "0":
        storage_download["verified"] = False
        storage_download["failed_step"] = storage_step or ("download" if storage_rc == "5" else "verify")
        storage_download["exit_code"] = int(storage_rc)
    if sums_failed == "1":
        # 받기 · 대조가 먼저 실패했어도 적는다 — 이 완료본의 사진은 SHA256SUMS(shasum -c) 밖이다.
        storage_download["sha256sums_storage"] = False
        if not isinstance(storage_download.get("problems"), list):
            storage_download["problems"] = []
        storage_download["problems"].append("사진 체크섬 줄을 쓰지 못했다(줄바꿈·역슬래시 이름 등) — storage/ 는 SHA256SUMS 밖")
m = {
    "created_utc": ts, "project_ref": "xfnhfjvubetkdnfkfljg", "supabase_cli": cli,
    "dump_image_pg": cat(os.path.join(repo, "supabase/.temp/postgres-version")),
    "server_version": counts.get("server_version"), "db_bytes": counts.get("db_bytes"),
    "files": files, "step_ms": {k: int(v) for k, v in (s.split("=") for s in steps.split(";") if s)},
    "total_ms": int(total_ms),
    "prod_tables": len(counts["tables"]), "prod_rows": sum(t["rows"] for t in counts["tables"]),
    "storage": counts["buckets"],
    "cron_jobs": None if counts.get("cron_jobs") is None else len(counts["cron_jobs"]),
    "vault_secret_names": counts.get("vault_secret_names"),
    "storage_download": storage_download,
    "sha256sums_entries": sum(1 for _ in open(os.path.join(work, "SHA256SUMS"))),
}
json.dump(m, open(os.path.join(work, "manifest.json"), "w"), ensure_ascii=False, indent=1)
print(json.dumps({k: m[k] for k in ("created_utc", "files", "step_ms", "total_ms", "prod_tables", "prod_rows",
                                     "cron_jobs", "vault_secret_names", "storage_download")}, ensure_ascii=False))
PY
# 폴더는 700, 파일은 600. 예전 'chmod 600 "$WORK"/*' 는 storage/ 폴더까지 600 으로 만들어 들어갈 수 없게 했다(보존 삭제도 막힌다).
find "$WORK" -type d -exec chmod 700 {} +
find "$WORK" -type f -exec chmod 600 {} +
mv "$WORK" "$FINAL"
WORK="$FINAL"
if [ "$STORAGE_RC" = 0 ]; then
  log "완료 $FINAL"
else
  log "완료 $FINAL — DB 덤프는 유효, 사진 부분 실패(종료 코드 $STORAGE_RC · manifest storage_download.verified=false)"
fi

# ---- 보존: 완료본(이름이 UTC 시각인 폴더)만 세어 최신 KEEP 개를 남긴다. 사진 대조를 통과한(manifest storage_download.verified)
# 가장 새 완료본 하나는 세지 않고 늘 남긴다 — 사진 부분만 실패한 완료본이 며칠 쌓여도 온전한 사진 묶음이 밀려나지 않는다.
PHOTOS_KEEP="$(/usr/bin/python3 - "$ROOT" <<'PY'
import json, os, re, sys
root = sys.argv[1]
for n in sorted((n for n in os.listdir(root) if re.fullmatch(r"\d{8}T\d{6}Z", n)), reverse=True):
    try:
        sd = json.load(open(os.path.join(root, n, "manifest.json"))).get("storage_download")
    except (OSError, ValueError, AttributeError):
        continue
    if isinstance(sd, dict) and sd.get("verified") is True:
        print(n)
        break
PY
)" || PHOTOS_KEEP=""
{ ls -1 "$ROOT" | grep -E '^[0-9]{8}T[0-9]{6}Z$' || true; } | sort -r | tail -n +"$((KEEP + 1))" | while read -r old; do
  if [ -n "$PHOTOS_KEEP" ] && [ "$old" = "$PHOTOS_KEEP" ]; then
    log "보존: $old 는 사진 대조를 통과한 가장 새 완료본이라 남긴다"
    continue
  fi
  log "보존 초과 삭제 $old"
  rm -rf "${ROOT:?}/$old"
done
echo "$FINAL"
exit "$STORAGE_RC"
