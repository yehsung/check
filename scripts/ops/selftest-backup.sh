#!/bin/bash
# 백업 도구 자기 시험 — 운영·네트워크·Docker 없이 돈다(가짜 supabase · docker · storage-download).
#   storage-verify.py(대조·체크섬) · backup-db.sh --download-storage 전체 흐름(사진 체크섬 실패 포함) ·
#   weekly-backup.sh(인자·성공 표시·알림 제목 — 가짜 osascript) · backup-freshness.sh(OK/STALE/STALE 사진/MISSING)를 잰다.
# 사용: bash scripts/ops/selftest-backup.sh   (끝에 '통과 N · 실패 M', 실패가 있으면 종료 코드 1)
# 작업 폴더는 ${TMPDIR:-/tmp} 아래 새로 만들고 지우지 않는다(경로를 찍는다). 백업 보존 삭제가 돌지 않게 --keep 50 으로 돌린다.
set -uo pipefail

OPS_DIR="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/aing-backup-selftest.XXXXXX")"
echo "작업 폴더: $WORK"
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "  통과: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  실패: $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
PY=/usr/bin/python3

# ---- 가짜 백업 작업 폴더 하나: 버킷 셋(avatars 2개 · message-photos 1개 · team-photos 0개)
mkwork() {  # <폴더>
  local w="$1"
  mkdir -p "$w/storage/avatars/u1" "$w/storage/message-photos/u2/r1"
  printf 'aaaa' > "$w/storage/avatars/u1.jpg"
  printf 'bbbbbb' > "$w/storage/avatars/u1/x.jpg"
  printf 'cc' > "$w/storage/message-photos/u2/r1/p.jpg"
  cat > "$w/prod-counts.json" <<'J'
{"buckets": [{"bucket": "avatars", "public": true, "objects": 2, "bytes": 10},
             {"bucket": "message-photos", "public": false, "objects": 1, "bytes": 2},
             {"bucket": "team-photos", "public": true, "objects": 0, "bytes": 0}],
 "tables": []}
J
  cat > "$w/storage-download.json" <<'J'
{"buckets": [{"bucket": "avatars", "public": true, "objects": 2, "bytes": 10},
             {"bucket": "message-photos", "public": false, "objects": 1, "bytes": 2},
             {"bucket": "team-photos", "public": true, "objects": 0, "bytes": 0}], "downloaded": true, "failed": 0}
J
}
verify() { "$PY" "$OPS_DIR/storage-verify.py" check "$1" >"$1.out" 2>"$1.err"; }

echo "[1] storage-verify.py check"
W="$WORK/v-ok"; mkwork "$W"
check "운영 집계 · 목록 · 디스크가 같으면 0" 'verify "$W"'
check "요약에 verified · 합계(3개 · 12바이트)" '[[ "$("$PY" -c "import json,sys; d=json.load(open(sys.argv[1])); print(d[\"verified\"], d[\"objects\"], d[\"bytes\"])" "$W.out")" == "True 3 12" ]]'
W="$WORK/v-missing"; mkwork "$W"; mv "$W/storage/avatars/u1.jpg" "$WORK/moved-u1.jpg"
check "디스크에 하나 모자라면 1" '! verify "$W" && grep -q "디스크" "$W.err"'
W="$WORK/v-failed"; mkwork "$W"; sed -i '' 's/"failed": 0/"failed": 1/' "$W/storage-download.json"
check "내려받기 실패 1건이면 1" '! verify "$W" && grep -q "실패 1건" "$W.err"'
W="$WORK/v-listonly"; mkwork "$W"; sed -i '' 's/"downloaded": true/"downloaded": false/' "$W/storage-download.json"
check "downloaded=false(목록만)면 1" '! verify "$W"'
W="$WORK/v-bytes"; mkwork "$W"; printf 'x' >> "$W/storage/message-photos/u2/r1/p.jpg"
check "바이트가 다르면 1" '! verify "$W" && grep -q "message-photos" "$W.err"'
W="$WORK/v-list"; mkwork "$W"; sed -i '' 's/"objects": 2, "bytes": 10}, *$/"objects": 1, "bytes": 4},/' "$W/storage-download.json"
"$PY" - "$W/storage-download.json" <<'P'
import json, sys
d = json.load(open(sys.argv[1])); d["buckets"][0]["objects"] = 1; json.dump(d, open(sys.argv[1], "w"))
P
check "목록 요약 개수가 운영 집계와 다르면 1" '! verify "$W" && grep -q "내려받기 목록" "$W.err"'
W="$WORK/v-extra"; mkwork "$W"; mkdir -p "$W/storage/unknown"; printf 'z' > "$W/storage/unknown/z"
check "운영 집계에 없는 버킷 폴더가 있으면 1" '! verify "$W" && grep -q "unknown" "$W.err"'
W="$WORK/v-part"; mkwork "$W"; printf 'p' > "$W/storage/avatars/u1/y.jpg.part"
check "남은 .part 가 있으면 1" '! verify "$W" && grep -q ".part" "$W.err"'
W="$WORK/v-nodl"; mkwork "$W"; mv "$W/storage-download.json" "$WORK/moved-dl.json"
check "내려받기 요약이 없으면 1" '! verify "$W"'
check "오류 출력에 객체 경로(u1 · u2)가 없다" '! grep -h -e "u1" -e "u2" "$WORK"/v-*.err'
W="$WORK/v-bytes"
check "어긋나도 stdout 에 요약 JSON(verified=false · 문제 · 디스크 숫자)" '[[ "$("$PY" -c "import json,sys; d=json.load(open(sys.argv[1])); print(d[\"verified\"], len(d[\"problems\"]) > 0, d[\"disk_parts\"], \",\".join(b[\"bucket\"] for b in d[\"disk_buckets\"]))" "$W.out")" == "False True 0 avatars,message-photos" ]]'
W="$WORK/v-nodl"
check "요약 파일이 없을 때도 verified=false JSON" '[[ "$("$PY" -c "import json,sys; print(json.load(open(sys.argv[1]))[\"verified\"])" "$W.out")" == False ]]'
check "요약 JSON 에도 객체 경로(u1 · u2)가 없다" '! grep -h -e "u1" -e "u2" "$WORK"/v-*.out'
W="$WORK/v-broken"; mkwork "$W"; printf '{not json' > "$W/storage-download.json"
check "요약이 깨졌으면 1 · stdout 에 verified=false(읽지 못함)" '! verify "$W" && [[ "$("$PY" -c "import json,sys; d=json.load(open(sys.argv[1])); print(d[\"verified\"], d[\"problems\"][0][:5])" "$W.out")" == "False 읽지 못했"* ]]'

echo "[2] storage-verify.py sums"
W="$WORK/v-ok"
"$PY" "$OPS_DIR/storage-verify.py" sums "$W" > "$W/SUMS.storage"
check "파일 셋 · shasum -c 통과 · ./storage/ 꼴" '[[ "$(wc -l < "$W/SUMS.storage" | tr -d " ")" == 3 ]] && ( cd "$W" && shasum -a 256 -c --quiet SUMS.storage ) && ! grep -v "  ./storage/" "$W/SUMS.storage"'

echo "[3] backup-db.sh 전체 흐름(가짜 supabase · docker · storage-download)"
FAKE="$WORK/fake"; mkdir -p "$FAKE/bin" "$FAKE/ops" "$FAKE/repo/supabase/.temp"
cp "$OPS_DIR/backup-db.sh" "$OPS_DIR/storage-verify.py" "$FAKE/ops/"
echo xfnhfjvubetkdnfkfljg > "$FAKE/repo/supabase/.temp/project-ref"
cat > "$FAKE/bin/docker" <<'S'
#!/bin/bash
exit 0
S
cat > "$FAKE/bin/supabase" <<'S'
#!/bin/bash
# 가짜 supabase — 운영에 닿지 않는다.
if [ "${1:-}" = "--version" ]; then echo "0.0.0-fake"; exit 0; fi
if [ "$1 $2" = "db dump" ]; then
  out=""; while [ $# -gt 0 ]; do [ "$1" = "-f" ] && out="$2"; shift; done
  echo "-- fake dump" > "$out"; exit 0
fi
if [ "$1 $2" = "db query" ]; then
  cat <<'J'
[{"snapshot": {"taken_at": "2026-12-18T00:00:00Z", "server_version": "17.6", "db_bytes": 1, "tables": [{"table": "public.t", "rows": 3}],
  "cron_jobs": [], "vault_secret_names": [],
  "buckets": [{"bucket": "avatars", "public": true, "objects": 2, "bytes": 10}, {"bucket": "team-photos", "public": true, "objects": 0, "bytes": 0}]}}]
J
  exit 0
fi
echo "fake supabase: 모르는 명령 $*" >&2; exit 2
S
cat > "$FAKE/ops/storage-download.py" <<'S'
#!/usr/bin/env python3
# 가짜 storage-download — FAKE_STORAGE_MODE = ok | fail | short | backslash | fail-backslash
#   backslash: 개수·바이트는 맞지만 이름에 역슬래시가 든 파일(storage-verify.py sums 가 1 — 체크섬 줄로 못 쓴다)
import json, os, sys
dest = sys.argv[sys.argv.index("--dest") + 1]
mode = os.environ.get("FAKE_STORAGE_MODE", "ok").split("-")
os.makedirs(os.path.join(dest, "avatars", "u9"), mode=0o700, exist_ok=True)
open(os.path.join(dest, "avatars", "u9.jpg"), "wb").write(b"1234")
if "short" not in mode:
    open(os.path.join(dest, "avatars", "u9", "a\\b.jpg" if "backslash" in mode else "a.jpg"), "wb").write(b"123456")
failed = 1 if "fail" in mode else 0
print(json.dumps({"buckets": [{"bucket": "avatars", "public": True, "objects": 2, "bytes": 10},
                              {"bucket": "team-photos", "public": True, "objects": 0, "bytes": 0}],
                  "downloaded": True, "failed": failed}))
sys.exit(1 if failed else 0)
S
chmod +x "$FAKE/bin/"* "$FAKE/ops/"*.sh
BROOT="$WORK/backups"
run_backup() {  # <로그> <인자...>
  local log="$1"; shift
  sleep 1   # 폴더 이름이 초 단위 UTC 시각이라 같은 초에 두 번 돌리지 않는다
  env PATH="$FAKE/bin:$PATH" CHECK_REPO="$FAKE/repo" CHECK_BACKUP_ROOT="$BROOT" CHECK_DB_LOCK="$WORK/no-lock-wrapper" \
    /bin/bash "$FAKE/ops/backup-db.sh" --keep 50 "$@" >"$log.out" 2>"$log.err"
}
completed() { ls -1 "$BROOT" 2>/dev/null | grep -E '^[0-9]{8}T[0-9]{6}Z$' | wc -l | tr -d ' '; }

FAKE_STORAGE_MODE=ok run_backup "$WORK/b-ok" --download-storage; RC=$?
check "사진 포함 백업이 0 으로 끝난다" '[[ "$RC" == 0 ]]'
B="$(tail -1 "$WORK/b-ok.out")"
check "완료본에 storage/ · 요약 두 파일이 있다" '[[ -d "$B/storage/avatars" && -f "$B/storage-download.json" && -f "$B/storage-verify.json" ]]'
check "SHA256SUMS 가 storage/** 까지 담고 shasum -c 통과" 'grep -q "  ./storage/avatars/u9/a.jpg$" "$B/SHA256SUMS" && grep -q "  ./storage-verify.json$" "$B/SHA256SUMS" && ( cd "$B" && shasum -a 256 -c --quiet SHA256SUMS )'
check "manifest 에 사진 대조(verified · 2개 · 10바이트)와 체크섬 줄 수(gz 4 · prod-counts · 요약 2 · 사진 2 = 9)" '[[ "$("$PY" -c "import json,sys; m=json.load(open(sys.argv[1])); s=m[\"storage_download\"]; print(s[\"verified\"], s[\"objects\"], s[\"bytes\"], m[\"sha256sums_entries\"])" "$B/manifest.json")" == "True 2 10 9" ]]'
check "폴더 700 · 파일 600(storage/ 폴더도 들어갈 수 있다)" '[[ "$(stat -f %Lp "$B/storage")" == 700 && "$(stat -f %Lp "$B/storage/avatars/u9")" == 700 && "$(stat -f %Lp "$B/storage/avatars/u9/a.jpg")" == 600 && "$(stat -f %Lp "$B/SHA256SUMS")" == 600 ]]'
N0="$(completed)"
sd_of() { "$PY" -c "import json,sys; s=json.load(open(sys.argv[1]))[\"storage_download\"]; print(s[\"verified\"], s.get(\"failed_step\"), s.get(\"exit_code\"), len(s.get(\"problems\") or []) > 0)" "$1/manifest.json"; }
# 사진 부분이 실패해도 온전한 DB 덤프는 버리지 않는다(codex 리뷰 O02 둘째 판) — 완료본 + 종료 코드 5·6 + manifest verified=false.
FAKE_STORAGE_MODE=fail run_backup "$WORK/b-fail" --download-storage; RC=$?
BF="$(tail -1 "$WORK/b-fail.out")"
check "내려받기 실패 → 종료 코드 5 · DB 완료본은 남는다(마지막 줄 = 경로)" '[[ "$RC" == 5 && "$(completed)" == "$((N0 + 1))" && -d "$BF" && "$(basename "$BF")" =~ ^[0-9]{8}T[0-9]{6}Z$ && -s "$BF/data.sql.gz" && -s "$BF/roles.sql.gz" ]]'
check "내려받기 실패 완료본: manifest storage_download verified=false · download · 5 · 문제 있음" '[[ "$(sd_of "$BF")" == "False download 5 True" ]]'
check "내려받기 실패 완료본도 SHA256SUMS 가 shasum -c 통과(DB 덤프 · 받은 사진)" '( cd "$BF" && shasum -a 256 -c --quiet SHA256SUMS ) && grep -q "  ./data.sql.gz$" "$BF/SHA256SUMS"'
FAKE_STORAGE_MODE=short run_backup "$WORK/b-short" --download-storage; RC=$?
BS="$(tail -1 "$WORK/b-short.out")"
check "개수가 운영 집계보다 적음 → 종료 코드 6 · DB 완료본은 남는다" '[[ "$RC" == 6 && "$(completed)" == "$((N0 + 2))" && -s "$BS/data.sql.gz" ]]'
check "개수 불일치 완료본: manifest verified=false · verify · 6 · 문제 있음" '[[ "$(sd_of "$BS")" == "False verify 6 True" ]]'
check "개수 불일치 완료본: 폴더 700 · 파일 600" '[[ "$(stat -f %Lp "$BS")" == 700 && "$(stat -f %Lp "$BS/manifest.json")" == 600 && "$(stat -f %Lp "$BS/storage-verify.json")" == 600 ]]'
check "부분 실패 로그에 'DB 덤프는 유효'" 'grep -q "DB 덤프는 유효" "$WORK/b-short.err" && grep -q "DB 덤프는 유효" "$WORK/b-fail.err"'
check "실패 로그 · manifest · 대조 요약에 객체 경로가 없다" '! grep -h "u9" "$WORK/b-fail.err" "$WORK/b-short.err" "$BF/manifest.json" "$BS/manifest.json" "$BS/storage-verify.json"'
run_backup "$WORK/b-db" ; RC=$?
B2="$(tail -1 "$WORK/b-db.out")"
check "사진 없이(기본) 0 · storage 없음 · manifest storage_download=null · 체크섬 5줄" '[[ "$RC" == 0 && ! -e "$B2/storage" && "$("$PY" -c "import json,sys; m=json.load(open(sys.argv[1])); print(m[\"storage_download\"], m[\"sha256sums_entries\"])" "$B2/manifest.json")" == "None 5" ]] && ( cd "$B2" && shasum -a 256 -c --quiet SHA256SUMS )'
# 보존 정리: 사진 대조를 통과한 가장 새 완료본(b-ok)은 --keep 1 이어도 남긴다. 실제로 지우지 않게 rm 을 기록만 하는 가짜로 바꾼다.
mkdir -p "$FAKE/rmlog"
printf '#!/bin/bash\necho "$*" >> "%s/rm.calls"\nexit 0\n' "$WORK" > "$FAKE/rmlog/rm"; chmod +x "$FAKE/rmlog/rm"
sleep 1
FAKE_STORAGE_MODE=short env PATH="$FAKE/rmlog:$FAKE/bin:$PATH" CHECK_REPO="$FAKE/repo" CHECK_BACKUP_ROOT="$BROOT" CHECK_DB_LOCK="$WORK/no-lock-wrapper" \
  /bin/bash "$FAKE/ops/backup-db.sh" --keep 1 --download-storage >"$WORK/b-keep.out" 2>"$WORK/b-keep.err"; RC=$?
BOK="$(basename "$B")"
check "보존(--keep 1 · 사진 실패 실행): 사진 포함 완료본 b-ok 는 지우지 않는다" '[[ "$RC" == 6 ]] && ! grep -q "$BROOT/$BOK" "$WORK/rm.calls" && grep -q "보존: $BOK 는 사진 대조를 통과한" "$WORK/b-keep.err"'
check "보존(--keep 1): 나머지 옛 완료본 셋(b-fail · b-short · b-db)은 정리 대상" '[[ "$(grep -c -e "$BROOT/$(basename "$BF")" -e "$BROOT/$(basename "$BS")" -e "$BROOT/$(basename "$B2")" "$WORK/rm.calls")" == 3 ]]'
# 사진 체크섬(storage-verify.py sums)이 실패해도 온전한 DB 덤프는 버리지 않는다(codex 리뷰 O02 셋째 판) — set -e 로 죽어
# .partial-* 에 남던 길. 받기 · 대조는 통과하고 이름에 역슬래시가 든 파일 하나가 체크섬 줄로 못 쓰이는 경우.
N1="$(completed)"
FAKE_STORAGE_MODE=backslash run_backup "$WORK/b-sums" --download-storage; RC=$?
BC="$(tail -1 "$WORK/b-sums.out")"
check "사진 체크섬 실패 → 종료 코드 6 · DB 완료본은 남는다 · .partial-* 없음" '[[ "$RC" == 6 && "$(completed)" == "$((N1 + 1))" && "$(basename "$BC")" =~ ^[0-9]{8}T[0-9]{6}Z$ && -s "$BC/data.sql.gz" && -s "$BC/roles.sql.gz" ]] && ! ls -d "$BROOT"/.partial-* >/dev/null 2>&1'
check "사진 체크섬 실패 완료본: manifest verified=false · sums · 6 · 문제 있음 · sha256sums_storage=false" '[[ "$(sd_of "$BC")" == "False sums 6 True" && "$("$PY" -c "import json,sys; s=json.load(open(sys.argv[1]))[\"storage_download\"]; print(s[\"sha256sums_storage\"], \"체크섬\" in s[\"problems\"][-1])" "$BC/manifest.json")" == "False True" ]]'
check "사진 체크섬 실패 완료본: SHA256SUMS 는 DB 덤프 · 요약만(사진 줄 0) · shasum -c 통과 · manifest 줄 수 = 7" '( cd "$BC" && shasum -a 256 -c --quiet SHA256SUMS ) && grep -q "  ./data.sql.gz$" "$BC/SHA256SUMS" && grep -q "  ./storage-verify.json$" "$BC/SHA256SUMS" && ! grep -q "  ./storage/" "$BC/SHA256SUMS" && [[ "$("$PY" -c "import json,sys; print(json.load(open(sys.argv[1]))[\"sha256sums_entries\"])" "$BC/manifest.json")" == 7 ]]'
check "사진 체크섬 실패 로그: 'Storage 체크섬 실패' · 'DB 덤프는 유효' · 객체 경로 없음" 'grep -q "Storage 체크섬 실패" "$WORK/b-sums.err" && grep -q "DB 덤프는 유효" "$WORK/b-sums.err" && ! grep -h -e "avatars/u9" -e "u9[.]jpg" "$WORK/b-sums.err" "$BC/manifest.json" "$BC/dump.log"'
FAKE_STORAGE_MODE=fail-backslash run_backup "$WORK/b-sums2" --download-storage; RC=$?
BD="$(tail -1 "$WORK/b-sums2.out")"
check "받기 실패 + 체크섬 실패 → 먼저 실패한 받기(5 · download)로 · 체크섬 실패도 manifest 에 남는다" '[[ "$RC" == 5 && "$(completed)" == "$((N1 + 2))" && -s "$BD/data.sql.gz" && "$(sd_of "$BD")" == "False download 5 True" && "$("$PY" -c "import json,sys; s=json.load(open(sys.argv[1]))[\"storage_download\"]; print(s[\"sha256sums_storage\"])" "$BD/manifest.json")" == False ]] && ( cd "$BD" && shasum -a 256 -c --quiet SHA256SUMS )'
check "사진 체크섬이 통과한 완료본(b-ok)엔 sha256sums_storage 키가 없다(예전 모양 그대로)" '[[ "$("$PY" -c "import json,sys; print(\"sha256sums_storage\" in json.load(open(sys.argv[1]))[\"storage_download\"])" "$B/manifest.json")" == False ]]'

echo "[4] weekly-backup.sh(정본) — 인자 · 성공 표시 · 건너뜀"
WB="$WORK/weekly"; mkdir -p "$WB/ops" "$WB/bin"
cat > "$WB/fake-backup-db.sh" <<'S'
#!/bin/bash
echo "$*" >> "$(dirname "$0")/args.log"
# 진짜 backup-db.sh 처럼 0 · 5 · 6(사진 부분 실패)은 완료본 경로를 마지막 줄로 찍는다.
case "${FAKE_BACKUP_RC:-0}" in 0|5|6) echo "/fake/backups/20261218T000000Z" ;; esac
[ "${FAKE_BACKUP_RC:-0}" = 0 ] || exit "$FAKE_BACKUP_RC"
S
printf '#!/bin/bash\nexit 0\n' > "$WB/bin/docker"
printf '#!/bin/bash\necho "open 이 불렸다" >> "%s/open.log"\nexit 1\n' "$WB" > "$WB/bin/open"
# 가짜 osascript — 알림을 띄우지 않고 인자만 적는다(weekly-backup.sh 는 osascript 를 PATH 로 찾고, EXTRA_PATH 가 앞선다).
printf '#!/bin/bash\nprintf "%%s\\n" "$*" >> "%s/osascript.log"\nexit 0\n' "$WB" > "$WB/bin/osascript"
chmod +x "$WB/fake-backup-db.sh" "$WB/bin/docker" "$WB/bin/open" "$WB/bin/osascript"
weekly() { env CHECK_OPS_DIR="$WB/ops" CHECK_BACKUP_DB="$WB/fake-backup-db.sh" CHECK_BACKUP_EXTRA_PATH="$WB/bin" CHECK_BACKUP_NOTIFY=0 "$@" /bin/bash "$OPS_DIR/weekly-backup.sh"; }
weekly CHECK_BACKUP_NOW_HOUR=12; RC=$?
check "낮 12시는 건너뛴다(백업 안 부름)" '[[ "$RC" == 0 && ! -e "$WB/args.log" ]] && grep -q "건너뜀: 새벽" "$WB/ops/backup.log"'
weekly CHECK_BACKUP_NOW_HOUR=4 FAKE_BACKUP_RC=6; RC=$?
check "사진 부분 실패(6) → 1 · 성공 표시 없음 · DB 완료본 경로를 남긴다" '[[ "$RC" == 1 && ! -e "$WB/ops/backup-last-ok" ]] && grep -q "종료 코드 6" "$WB/ops/backup.log" && grep -q "DB 백업은 완료본으로 남음: /fake/backups/" "$WB/ops/backup.log"'
weekly CHECK_BACKUP_NOW_HOUR=4 FAKE_BACKUP_RC=7; RC=$?
check "그 밖 실패(7) → 1 · 성공 표시 없음 · 완료본 문구 없음" '[[ "$RC" == 1 && ! -e "$WB/ops/backup-last-ok" ]] && tail -1 "$WB/ops/backup.log" | grep -q "backup-db.sh 종료 코드 7"'
check "CHECK_BACKUP_NOTIFY=0 이면 알림(osascript)을 부르지 않는다" '[[ ! -e "$WB/osascript.log" ]]'
# 알림 제목(codex 리뷰 O02 셋째 판): 사진만 실패(5·6)면 DB 백업은 완료본으로 남았다 — 'DB 백업 실패' 라고 하지 않는다.
weekly CHECK_BACKUP_NOW_HOUR=4 FAKE_BACKUP_RC=6 CHECK_BACKUP_NOTIFY=1; RC=$?
check "사진 부분 실패(6) 알림 제목 = '사진 백업 실패(DB 백업은 완료)' · 'DB 백업 실패' 아님" '[[ "$RC" == 1 && "$(wc -l < "$WB/osascript.log" | tr -d " ")" == 1 ]] && [[ "$(tail -1 "$WB/osascript.log")" == *"with title \"aing-check 사진 백업 실패(DB 백업은 완료)\""* && "$(tail -1 "$WB/ops/backup.log")" == *"실패[aing-check 사진 백업 실패(DB 백업은 완료)]: 사진(Storage) 백업 실패"* ]] && ! grep -qF "DB 백업 실패\"" "$WB/osascript.log"'
weekly CHECK_BACKUP_NOW_HOUR=4 FAKE_BACKUP_RC=5 CHECK_BACKUP_NOTIFY=1; RC=$?
check "받기 실패(5)도 같은 사진 제목" '[[ "$RC" == 1 && "$(tail -1 "$WB/osascript.log")" == *"with title \"aing-check 사진 백업 실패(DB 백업은 완료)\""* ]]'
weekly CHECK_BACKUP_NOW_HOUR=4 FAKE_BACKUP_RC=7 CHECK_BACKUP_NOTIFY=1; RC=$?
check "그 밖 실패(7) 알림 제목 = 'aing-check DB 백업 실패'" '[[ "$RC" == 1 && "$(wc -l < "$WB/osascript.log" | tr -d " ")" == 3 && "$(tail -1 "$WB/osascript.log")" == *"backup-db.sh 종료 코드 7"*"with title \"aing-check DB 백업 실패\""* ]]'
weekly CHECK_BACKUP_NOW_HOUR=04; RC=$?
check "새벽 4시 · 기록 없음 → --keep 4 --download-storage 로 부른다" '[[ "$RC" == 0 && "$(tail -1 "$WB/args.log")" == "--keep 4 --download-storage" ]]'
check "성공 표시에 완료본 경로" '[[ "$(cat "$WB/ops/backup-last-ok")" == "/fake/backups/20261218T000000Z" ]]'
weekly CHECK_BACKUP_NOW_HOUR=4; RC=$?
check "방금 성공했으면 건너뛴다" '[[ "$RC" == 0 && "$(wc -l < "$WB/args.log" | tr -d " ")" == 6 ]] && tail -1 "$WB/ops/backup.log" | grep -q "마지막 성공 뒤"'
check "성공 · 건너뜀에는 알림이 없다(알림은 실패 셋뿐)" '[[ "$(wc -l < "$WB/osascript.log" | tr -d " ")" == 3 ]]'
check "Docker 가 켜져 있으면 open 을 부르지 않는다" '[[ ! -e "$WB/open.log" ]]'

echo "[5] backup-freshness.sh"
FR="$WORK/fresh"; mkdir -p "$FR/root" "$FR/ops" "$FR/empty"
fresh() { /bin/bash "$OPS_DIR/backup-freshness.sh" --root "$FR/root" --ops "$FR/ops" "$@"; }
old="$(date -u -v-9d +%Y%m%dT%H%M%SZ)"; mkdir -p "$FR/root/$old"
OUT="$(fresh)"; RC=$?
check "9일 전 완료본뿐이면 STALE · 1" '[[ "$RC" == 1 && "$OUT" == *STALE* ]]'
OUT="$(fresh --max-days 10)"; RC=$?
check "--max-days 10 이면 OK" '[[ "$RC" == 0 && "$OUT" == *OK* ]]'
new="$(date -u -v-2d +%Y%m%dT%H%M%SZ)"; mkdir -p "$FR/root/$new"
printf '{"prod_rows": 5, "prod_tables": 2, "storage": [{"bucket":"avatars","objects":47}], "storage_download": null}' > "$FR/root/$new/manifest.json"
OUT="$(fresh)"; RC=$?
check "2일 전 완료본 → OK · 0 · 완료본 2개 · 사진 미포함 표시" '[[ "$RC" == 0 && "$OUT" == *OK* && "$OUT" == *"완료본 2개"* && "$OUT" == *"사진 미포함(운영 목록 47개"* ]]'
printf '{"prod_rows": 5, "prod_tables": 2, "storage": [], "storage_download": {"verified": true, "objects": 47, "bytes": 6174040}}' > "$FR/root/$new/manifest.json"
OUT="$(fresh)"
check "사진 포함 완료본이면 그렇게 표시" '[[ "$OUT" == *"사진 포함(47개"* ]]'
mkdir -p "$FR/root/.partial-20990101T000000Z"
OUT="$(fresh)"
check ".partial-* 는 완료본으로 세지 않는다" '[[ "$OUT" == *"완료본 2개"* ]]'
OUT="$(/bin/bash "$OPS_DIR/backup-freshness.sh" --root "$FR/empty" --ops "$FR/ops")"; RC=$?
check "완료본이 없으면 MISSING · 2" '[[ "$RC" == 2 && "$OUT" == *MISSING* ]]'
/bin/bash "$OPS_DIR/backup-freshness.sh" --max-days x >/dev/null 2>&1; RC=$?
check "잘못된 인자는 3" '[[ "$RC" == 3 ]]'
check "읽기만 — 확인 뒤 폴더에 새 파일이 없다(시험이 넣은 manifest 하나뿐)" '[[ "$(find "$FR" -type f | wc -l | tr -d " ")" == 1 ]]'

FR2="$WORK/fresh2"; mkdir -p "$FR2/root" "$FR2/ops"
d_ok="$(date -u -v-3d +%Y%m%dT%H%M%SZ)"; d_bad="$(date -u -v-1d +%Y%m%dT%H%M%SZ)"; mkdir -p "$FR2/root/$d_ok" "$FR2/root/$d_bad"
printf '{"prod_rows": 5, "prod_tables": 2, "storage": [], "storage_download": {"verified": true, "objects": 47, "bytes": 1}}' > "$FR2/root/$d_ok/manifest.json"
printf '{"prod_rows": 5, "prod_tables": 2, "storage": [], "storage_download": {"verified": false, "failed_step": "verify", "exit_code": 6, "problems": ["a", "b"]}}' > "$FR2/root/$d_bad/manifest.json"
OUT="$(/bin/bash "$OPS_DIR/backup-freshness.sh" --root "$FR2/root" --ops "$FR2/ops")"; RC=$?
check "최신 완료본이 사진 부분 실패여도 사진 포함 완료본이 기준 안(3일)이면 OK · '사진 실패(개수·바이트 대조 · 문제 2건' · 마지막 사진 포함 완료본" '[[ "$RC" == 0 && "$OUT" == *OK* && "$OUT" != *STALE* && "$OUT" == *"사진 실패(개수·바이트 대조 · 문제 2건, DB 는 완료)"* && "$OUT" == *"마지막 사진 포함 완료본 $d_ok"* ]]'

# 사진도 기준 일수를 넘으면 STALE(codex 리뷰 O02 셋째 판) — DB 완료본이 새것이어도 사진만 몇 주째 실패하면 종료 코드가 0 이 아니다.
FR3="$WORK/fresh3"; mkdir -p "$FR3/root" "$FR3/ops"
p_old="$(date -u -v-10d +%Y%m%dT%H%M%SZ)"; p_bad1="$(date -u -v-2d +%Y%m%dT%H%M%SZ)"; p_bad2="$(date -u -v-1d +%Y%m%dT%H%M%SZ)"
mkdir -p "$FR3/root/$p_old" "$FR3/root/$p_bad1" "$FR3/root/$p_bad2"
printf '{"prod_rows": 5, "prod_tables": 2, "storage": [], "storage_download": {"verified": true, "objects": 47, "bytes": 1}}' > "$FR3/root/$p_old/manifest.json"
for x in "$p_bad1" "$p_bad2"; do
  printf '{"prod_rows": 5, "prod_tables": 2, "storage": [], "storage_download": {"verified": false, "failed_step": "download", "exit_code": 5, "problems": ["a"]}}' > "$FR3/root/$x/manifest.json"
done
OUT="$(/bin/bash "$OPS_DIR/backup-freshness.sh" --root "$FR3/root" --ops "$FR3/ops")"; RC=$?
check "DB 완료본은 1일 전 · 사진 포함 완료본은 10일 전 → 'STALE 사진' · 1 · 두 시각" '[[ "$RC" == 1 && "$OUT" == "backup-freshness: STALE 사진 — 마지막 사진 포함 완료본 $p_old (10."*"일 전, 기준 8일)"* && "$OUT" == *"마지막 완료 $p_bad2"*"DB 는 기준 안"* && "$OUT" == *"사진 실패(내려받기 · 문제 1건, DB 는 완료) · 마지막 사진 포함 완료본 $p_old"* ]]'
OUT="$(/bin/bash "$OPS_DIR/backup-freshness.sh" --root "$FR3/root" --ops "$FR3/ops" --max-days 11)"; RC=$?
check "같은 폴더 --max-days 11 이면 사진도 기준 안 → OK · 0" '[[ "$RC" == 0 && "$OUT" == "backup-freshness: OK "* ]]'
FR4="$WORK/fresh4"; mkdir -p "$FR4/root" "$FR4/ops"; mkdir -p "$FR4/root/$p_bad2"
printf '{"prod_rows": 5, "prod_tables": 2, "storage": [], "storage_download": {"verified": false, "failed_step": "sums", "exit_code": 6, "problems": ["a"], "sha256sums_storage": false}}' > "$FR4/root/$p_bad2/manifest.json"
OUT="$(/bin/bash "$OPS_DIR/backup-freshness.sh" --root "$FR4/root" --ops "$FR4/ops")"; RC=$?
check "사진을 받으려 했는데 사진 포함 완료본이 하나도 없으면 'STALE 사진 … 없음' · 1 · 체크섬 실패 표시" '[[ "$RC" == 1 && "$OUT" == "backup-freshness: STALE 사진 — 마지막 사진 포함 완료본 없음 (기준 8일)"* && "$OUT" == *"사진 실패(체크섬 · 문제 1건"* ]]'
FR5="$WORK/fresh5"; mkdir -p "$FR5/root" "$FR5/ops"; mkdir -p "$FR5/root/$p_old" "$FR5/root/$p_bad2"
cp "$FR3/root/$p_old/manifest.json" "$FR5/root/$p_old/manifest.json"
printf '{"prod_rows": 5, "prod_tables": 2, "storage": [{"bucket":"avatars","objects":47}], "storage_download": null}' > "$FR5/root/$p_bad2/manifest.json"
OUT="$(/bin/bash "$OPS_DIR/backup-freshness.sh" --root "$FR5/root" --ops "$FR5/ops")"; RC=$?
check "최신 완료본이 사진 없이 받은 것(지금 도는 주간 작업 · 사진 끔)이면 옛 사진 포함 완료본이 10일 전이어도 OK · 0" '[[ "$RC" == 0 && "$OUT" == "backup-freshness: OK "* && "$OUT" == *"사진 미포함(운영 목록 47개"* ]]'
FR6="$WORK/fresh6"; mkdir -p "$FR6/root" "$FR6/ops"
p_older="$(date -u -v-12d +%Y%m%dT%H%M%SZ)"; mkdir -p "$FR6/root/$p_older" "$FR6/root/$p_old"
cp "$FR3/root/$p_old/manifest.json" "$FR6/root/$p_older/manifest.json"
cp "$FR3/root/$p_bad2/manifest.json" "$FR6/root/$p_old/manifest.json"
OUT="$(/bin/bash "$OPS_DIR/backup-freshness.sh" --root "$FR6/root" --ops "$FR6/ops")"; RC=$?
check "DB 도 기준 밖(10일)이면 첫 줄은 DB STALE(사진 줄 아님) · 1 · 사진 실패 줄에 12일 전 완료본" '[[ "$RC" == 1 && "$OUT" == "backup-freshness: STALE 마지막 완료 $p_old"* && "$OUT" == *"마지막 사진 포함 완료본 $p_older"* ]]'
check "사진 판정도 읽기만 — 확인 뒤 새 파일이 없다(시험이 넣은 manifest 3 · 1 · 2 · 2)" '[[ "$(find "$FR3" -type f | wc -l | tr -d " ")" == 3 && "$(find "$FR4" -type f | wc -l | tr -d " ")" == 1 && "$(find "$FR5" -type f | wc -l | tr -d " ")" == 2 && "$(find "$FR6" -type f | wc -l | tr -d " ")" == 2 ]]'

echo "[6] 문법(/bin/bash 3.2)"
for s in backup-db.sh weekly-backup.sh backup-freshness.sh selftest-backup.sh; do check "/bin/bash -n $s" '/bin/bash -n "$OPS_DIR/$s"'; done

echo
echo "통과 $PASS · 실패 $FAIL  (작업 폴더 $WORK)"
[ "$FAIL" -eq 0 ]
