#!/bin/bash
# 운영 스키마 스냅숏 — **읽기 전용**. 함수 전체 본문 · md5 · secdef · 실행권, 정책, 표·칸 권한, 트리거, cron 일정, RLS, 역할 설정, 칸 목록.
#
# 왜: 12월부터 운영 변경이 `db query -f` 로 이력 표(schema_migrations) 밖에서 들어가, 저장소의 마이그레이션 체인으로는 운영을
#     다시 만들 수 없다. 운영의 최종 모습을 운영 적용 앞뒤로 떠 두면 diff 가 곧 변경 기록이다(codex 리뷰 Q02).
#     규칙은 docs/ops/stability-runbook.md 7절: 적용 전후 스냅숏 · 함수는 전체 CREATE OR REPLACE + 옛 본문 md5 전제 조건.
#
# 사용: scripts/ops/schema-snapshot.sh [--label 이름] [--root 폴더] [--from-raw 폴더]
#   --label 이름     폴더 이름 뒤에 붙인다(예: before-<카드>, after-<카드>). 영문·숫자·-_. 만.
#   --root 폴더      스냅숏을 둘 곳(기본 ~/aing-check-ops/schema-snapshots). 저장소 안은 거절한다(서버 로직은 공개 저장소 밖).
#   --from-raw 폴더  운영에 붙지 않고, 이미 받아 둔 out_fn.json · out_pol.json · out_grants.json 으로 스냅숏만 만든다(재가공·시험).
# 비교: python3 scripts/ops/schema-snapshot.py diff <앞 폴더> <뒤 폴더> [--body]
# 결과: <root>/<UTC 시각>[-이름]/ (폴더 700, 파일 600) — raw/(보낸 SQL · 받은 JSON) 와 schema-snapshot.py build 산출물.
#
# 운영 연결 규칙(backup-db.sh 와 같다)
# - 질의 셋을 하나씩, 잠금 래퍼(CHECK_DB_LOCK, 'with-db-lock.sh supabase db query --linked --agent=no -o json -f <파일>')로 보낸다.
#   CLI 의 DB 명령은 임시 로그인 역할을 만들어 동시에 돌리면 pooler 가 끊긴다(실측).
# - 질의마다 첫 줄이 'set transaction read only;' 다(db query -f 는 한 트랜잭션). 쓰기는 없다.
# - 링크된 프로젝트가 운영 ref 가 아니면 멈춘다. 비밀값을 인자로 넘기지 않는다.
set -euo pipefail
umask 077

REPO="${CHECK_REPO:-/Users/yesung/check}"
LOCK_WRAP="${CHECK_DB_LOCK:-/Users/yesung/.claude/projects/-Users-yesung-check/stab-1030/bin/with-db-lock.sh}"
OUT_ROOT="${CHECK_SCHEMA_SNAPSHOT_ROOT:-$HOME/aing-check-ops/schema-snapshots}"
PROJECT_REF="xfnhfjvubetkdnfkfljg"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LABEL=""
FROM_RAW=""

while [ $# -gt 0 ]; do
  case "$1" in
    --label) LABEL="${2:-}"; shift 2 || exit 2;;
    --root) OUT_ROOT="${2:-}"; shift 2 || exit 2;;
    --from-raw) FROM_RAW="${2:-}"; shift 2 || exit 2;;
    -h|--help) sed -n '2,22p' "$0"; exit 0;;
    *) echo "schema-snapshot: 모르는 인자 $1" >&2; exit 2;;
  esac
done
case "$LABEL" in *[!A-Za-z0-9._-]*) echo "schema-snapshot: --label 은 영문·숫자·-_. 만" >&2; exit 2;; esac
[ -n "$OUT_ROOT" ] || { echo "schema-snapshot: --root 가 비었다" >&2; exit 2; }
# 서버 로직(함수 본문)은 공개 저장소에 두지 않는다 — supabase/ 가 gitignore 인 이유와 같다. 폴더를 만들기 **전에**,
# 이미 있는 가장 가까운 조상 폴더로 판정한다(저장소 안에 빈 폴더를 만들거나 권한을 바꾸지 않게).
PROBE="$OUT_ROOT"
while [ ! -d "$PROBE" ]; do PROBE="$(dirname "$PROBE")"; done
if TOP="$(git -C "$PROBE" rev-parse --show-toplevel 2>/dev/null)"; then
  if git -C "$TOP" remote get-url origin 2>/dev/null | grep -E '[:/]yehsung/check(\.git)?$' >/dev/null; then
    echo "schema-snapshot: $OUT_ROOT 는 공개 저장소(check) 안이다 — 함수 본문을 거기 두지 않는다" >&2
    exit 2
  fi
fi
mkdir -p "$OUT_ROOT"; chmod 700 "$OUT_ROOT"
OUT_ROOT="$(cd "$OUT_ROOT" && pwd -P)"

TS="$(date -u +%Y%m%dT%H%M%SZ)"
NAME="$TS${LABEL:+-$LABEL}"
DEST="$OUT_ROOT/$NAME"
PARTIAL="$OUT_ROOT/.partial-$NAME"
[ ! -e "$DEST" ] && [ ! -e "$PARTIAL" ] || { echo "schema-snapshot: $NAME 가 이미 있다" >&2; exit 2; }
mkdir -m 700 "$PARTIAL" "$PARTIAL/raw"
RAW="$PARTIAL/raw"

write_queries() {  # <폴더> — 2026-12-18 리뷰 스냅숏(q_fn · q_pol · q_grants)과 같은 질의 + 함수 md5
  cat > "$1/q_fn.sql" <<'SQL'
set transaction read only;
select json_agg(json_build_object('schema', n.nspname, 'name', p.proname, 'args', pg_get_function_identity_arguments(p.oid), 'secdef', p.prosecdef, 'acl', coalesce(p.proacl::text,''), 'md5', md5(pg_get_functiondef(p.oid)), 'def', pg_get_functiondef(p.oid)) order by n.nspname, p.proname, pg_get_function_identity_arguments(p.oid)) as fns from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in ('public','private','ops') and p.prokind in ('f','p');
SQL
  cat > "$1/q_pol.sql" <<'SQL'
set transaction read only;
select json_agg(row_to_json(x)) as pols from (select schemaname, tablename, policyname, permissive, roles::text as roles, cmd, qual, with_check from pg_policies where schemaname in ('public','storage') order by 1,2,3) x;
SQL
  cat > "$1/q_grants.sql" <<'SQL'
set transaction read only;
select json_build_object(
 'table_grants', (select json_agg(row_to_json(g)) from (select table_schema, table_name, grantee, string_agg(privilege_type, ',' order by privilege_type) privs from information_schema.role_table_grants where table_schema in ('public','storage') and grantee in ('anon','authenticated','public','PUBLIC') group by 1,2,3 order by 1,2,3) g),
 'column_grants', (select json_agg(row_to_json(c)) from (select table_name, column_name, grantee, string_agg(privilege_type, ',' order by privilege_type) privs from information_schema.column_privileges where table_schema='public' and grantee in ('anon','authenticated') group by 1,2,3 order by 1,2,3) c),
 'triggers', (select json_agg(row_to_json(t)) from (select c.relname as tbl, n.nspname as sch, tg.tgname, pg_get_triggerdef(tg.oid) as def, tg.tgenabled from pg_trigger tg join pg_class c on c.oid=tg.tgrelid join pg_namespace n on n.oid=c.relnamespace where not tg.tgisinternal and n.nspname in ('public','storage') order by 2,1,3) t),
 'cron', (select json_agg(row_to_json(j)) from (select jobid, jobname, schedule, command, active from cron.job order by jobid) j),
 'rls', (select json_agg(row_to_json(r)) from (select c.relname, c.relrowsecurity, c.relforcerowsecurity from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' order by 1) r),
 'settings', (select json_agg(row_to_json(s)) from (select rolname, rolconfig::text from pg_roles where rolname in ('authenticated','anon','postgres','authenticator','service_role')) s),
 'tables', (select json_agg(row_to_json(tb)) from (select table_name, string_agg(column_name||':'||data_type, ', ' order by ordinal_position) cols from information_schema.columns where table_schema='public' group by table_name order by table_name) tb)
) as j;
SQL
}

db() {  # 운영에 붙는 CLI 명령은 한 번에 하나만.
  if [ -x "$LOCK_WRAP" ]; then "$LOCK_WRAP" "$@"; else (cd "$REPO" && "$@"); fi
}

if [ -n "$FROM_RAW" ]; then
  for f in out_fn.json out_pol.json out_grants.json; do
    [ -f "$FROM_RAW/$f" ] || { echo "schema-snapshot: $FROM_RAW/$f 가 없다" >&2; exit 2; }
    cp "$FROM_RAW/$f" "$RAW/$f"
  done
  echo "from-raw $(cd "$FROM_RAW" && pwd)" > "$RAW/SOURCE"
else
  linked="$(cat "$REPO/supabase/.temp/project-ref" 2>/dev/null || true)"
  if [ "$linked" != "$PROJECT_REF" ]; then
    echo "schema-snapshot: $REPO 가 $PROJECT_REF 에 링크되어 있지 않다(현재: ${linked:-없음}) — 다른 프로젝트를 읽지 않게 멈춘다." >&2
    exit 3
  fi
  command -v supabase >/dev/null || { echo "schema-snapshot: supabase CLI 없음" >&2; exit 3; }
  write_queries "$RAW"
  for q in fn pol grants; do
    echo "schema-snapshot: 읽기 $q" >&2
    if ! db supabase db query --linked --agent=no -o json -f "$RAW/q_$q.sql" > "$RAW/out_$q.json" 2> "$RAW/err_$q.txt"; then
      echo "schema-snapshot: 질의 $q 실패 — $RAW/err_$q.txt" >&2
      exit 4
    fi
  done
  echo "linked $PROJECT_REF $(supabase --version 2>/dev/null || echo cli?)" > "$RAW/SOURCE"
fi

/usr/bin/python3 -I "$SCRIPT_DIR/schema-snapshot.py" build "$RAW" "$PARTIAL" >&2
find "$PARTIAL" -type d -exec chmod 700 {} +
find "$PARTIAL" -type f -exec chmod 600 {} +
mv "$PARTIAL" "$DEST"
echo "$DEST"
