#!/bin/bash
# schema-snapshot 자기 시험 — 운영에 붙지 않는다(--from-raw 만 쓴다).
# 사용: bash scripts/ops/selftest-schema-snapshot.sh [<raw 폴더>]
#   <raw 폴더>: 이미 받아 둔 out_fn.json · out_pol.json · out_grants.json(예: 리뷰 때 뜬 운영 카탈로그). 그 폴더에 functions/*.sql 이
#               있으면 만든 스냅숏의 함수 본문이 그것과 같은지도 본다. 없으면 작은 합성 raw 로 돈다.
# 확인: build(개수 · md5 · 파일) · diff(같음 0 / 바뀜 7종 1 / --body) · 저장소 안 --root 거절. 작업 폴더는 지우지 않는다.
set -uo pipefail

OPS_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$OPS_DIR/../.." && pwd)"
SRC_RAW="${1:-}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/aing-schema-selftest.XXXXXX")"
echo "작업 폴더: $WORK"
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); echo "  통과: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "  실패: $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
PY=/usr/bin/python3

RAW_A="$WORK/raw-a"; mkdir -p "$RAW_A"
if [ -n "$SRC_RAW" ]; then
  for f in out_fn.json out_pol.json out_grants.json; do cp "$SRC_RAW/$f" "$RAW_A/$f"; done
  echo "입력: $SRC_RAW"
else
  "$PY" -I - "$RAW_A" <<'P'
import json, os, sys
d = sys.argv[1]
def fn(schema, name, args, body, secdef=False, acl="{postgres=X/postgres}"):
    return {"schema": schema, "name": name, "args": args, "secdef": secdef, "acl": acl,
            "def": "CREATE OR REPLACE FUNCTION %s.%s(%s)\n RETURNS integer\n LANGUAGE sql\nAS $function$ %s $function$\n" % (schema, name, args, body)}
fns = [fn("public", "a", "", "select 1"), fn("public", "b", "p integer", "select p", True),
       fn("public", "b", "p text", "select 2"), fn("private", "c", "", "select 3"), fn("ops", "d", "", "select 4"),
       fn("public", "e", "x numeric(10,2)", "select 5"), fn("public", "f", "", "select 6"), fn("public", "g", "", "select 7")]
json.dump([{"fns": fns}], open(os.path.join(d, "out_fn.json"), "w"))
pols = [{"schemaname": "public", "tablename": "t", "policyname": "p1", "permissive": "PERMISSIVE", "roles": "{authenticated}",
         "cmd": "SELECT", "qual": "(user_id = auth.uid())", "with_check": None},
        {"schemaname": "public", "tablename": "t", "policyname": "p2", "permissive": "PERMISSIVE", "roles": "{authenticated}",
         "cmd": "INSERT", "qual": None, "with_check": "true"}]
json.dump([{"json_agg": pols}], open(os.path.join(d, "out_pol.json"), "w"))
j = {"table_grants": [{"table_schema": "public", "table_name": "t", "grantee": "authenticated", "privs": "SELECT"},
                      {"table_schema": "public", "table_name": "u", "grantee": "anon", "privs": "SELECT"}],
     "column_grants": [{"table_name": "t", "column_name": "c", "grantee": "authenticated", "privs": "UPDATE"}],
     "triggers": [{"sch": "public", "tbl": "t", "tgname": "tg", "def": "CREATE TRIGGER tg ...", "tgenabled": "O"}],
     "cron": [{"jobid": 1, "jobname": "j1", "schedule": "* * * * *", "command": "select 1", "active": True},
              {"jobid": 2, "jobname": "j2", "schedule": "0 0 * * *", "command": "select 2", "active": True}],
     "rls": [{"relname": "t", "relrowsecurity": True, "relforcerowsecurity": False}],
     "settings": [{"rolname": "anon", "rolconfig": "{statement_timeout=3s}"}],
     "tables": [{"table_name": "t", "cols": "c:text"}]}
open(os.path.join(d, "out_grants.json"), "w").write("Initialising login role...\n" + json.dumps([{"j": j}]))
P
  echo "입력: 합성 raw(함수 8 · 정책 2 · cron 2)"
fi

ROOT="$WORK/snapshots"
snap() { /bin/bash "$OPS_DIR/schema-snapshot.sh" --root "$ROOT" "$@" 2>"$WORK/snap.err"; }

echo "[1] build (--from-raw — 운영에 붙지 않는다)"
A="$(snap --from-raw "$RAW_A" --label a)"; RC=$?
check "스냅숏 A 를 만든다(종료 0 · 이름 끝 -a)" '[[ "$RC" == 0 && -d "$A" && "$A" == *-a ]]'
N_FN="$("$PY" -c 'import json,sys; print(len(json.load(open(sys.argv[1]))[0]["fns"]))' "$RAW_A/out_fn.json")"
check "functions.tsv 줄 수 = 함수 수($N_FN)" '[[ "$(($(wc -l < "$A/functions.tsv") - 1))" == "$N_FN" ]]'
check "SUMMARY 개수와 같다" '[[ "$("$PY" -c "import json,sys; print(json.load(open(sys.argv[1]))[\"counts\"][\"functions\"])" "$A/SUMMARY.json")" == "$N_FN" ]]'
check "md5 = md5(본문 UTF-8) — 함수 셋 표본" '"$PY" - "$A" <<"P"
import hashlib, re, sys
d = sys.argv[1]
rows = [l.rstrip("\n").split("\t") for l in open(d + "/functions.tsv", encoding="utf-8")][1:]
text = open(d + "/functions_all.sql", encoding="utf-8").read()
blocks = re.split(r"^-- ==== .*$\n", text, flags=re.M)[1:]
assert len(blocks) == len(rows), (len(blocks), len(rows))
for r, b in list(zip(rows, blocks))[:3] + list(zip(rows, blocks))[-3:]:
    body = b[:-1] if b.endswith("\n\n") else b
    assert hashlib.md5(body.encode("utf-8")).hexdigest() == r[4], r[:3]
P'
check "폴더 700 · 파일 600 · raw 사본" '[[ "$(stat -f %Lp "$A")" == 700 && "$(stat -f %Lp "$A/functions.tsv")" == 600 && -f "$A/raw/out_fn.json" && -f "$A/raw/SOURCE" ]]'
check ".partial 폴더가 남지 않는다" '[[ -z "$(ls -A "$ROOT" | grep "^\.partial" || true)" ]]'
if [ -n "$SRC_RAW" ] && [ -d "$SRC_RAW/functions" ]; then
  check "함수 파일 수가 기존 스냅숏(functions/)과 같다" '[[ "$(ls "$A/functions" | wc -l)" == "$(ls "$SRC_RAW/functions" | wc -l)" ]]'
  check "함수 본문이 기존 스냅숏과 글자까지 같다(머리줄 빼고)" '"$PY" - "$A/functions" "$SRC_RAW/functions" <<"P"
import os, sys
a, b = sys.argv[1], sys.argv[2]
import re
# 머리줄로 나눈 본문 목록(오버로드마다 하나) — 본문 사이 빈 줄 수는 가공 방식 차이라 앞뒤 줄바꿈만 걷고 견준다.
strip = lambda p: [x.strip("\n") for x in re.split(r"^-- ==== .*$", open(p, encoding="utf-8").read(), flags=re.M)[1:]]
bad = [f for f in sorted(os.listdir(b)) if strip(os.path.join(a, f)) != strip(os.path.join(b, f))]
print("  다른 파일 %d개 %s" % (len(bad), bad[:3]))
sys.exit(1 if bad else 0)
P'
fi

echo "[2] diff"
B_SAME="$(snap --from-raw "$RAW_A" --label same)"
"$PY" "$OPS_DIR/schema-snapshot.py" diff "$A" "$B_SAME" > "$WORK/diff-same.out"; RC=$?
check "같은 raw 두 번 → 같음 · 0" '[[ "$RC" == 0 ]] && grep -q "같음" "$WORK/diff-same.out"'

RAW_B="$WORK/raw-b"; mkdir -p "$RAW_B"
"$PY" -I - "$RAW_A" "$RAW_B" > "$WORK/mutations.txt" <<'P'
import json, os, sys
a, b = sys.argv[1], sys.argv[2]
def first(p):
    raw = open(p, encoding="utf-8").read()
    return json.loads(raw[raw.index("["):])
fn = first(os.path.join(a, "out_fn.json")); fns = fn[0]["fns"]
fns.sort(key=lambda f: (f["schema"], f["name"], f["args"]))
body, acl, gone = fns[0], fns[1], fns[2]
body["def"] = body["def"].replace("$function$", "$function$ -- 바뀜", 1)   # 본문 1
body.pop("md5", None)
acl["acl"] = (acl["acl"] or "") + ",anon=X/postgres"                          # 실행권 1
fns.remove(gone)                                                               # 없어짐 1
fns.append({"schema": "public", "name": "zz_new_fn", "args": "", "secdef": False, "acl": "",
            "def": "CREATE OR REPLACE FUNCTION public.zz_new_fn()\n RETURNS void\n LANGUAGE sql\nAS $function$ select $function$\n"})  # 생김 1
json.dump(fn, open(os.path.join(b, "out_fn.json"), "w"))
pol = first(os.path.join(a, "out_pol.json")); pols = pol[0].get("json_agg") or pol[0].get("pols")
pols.pop(0)                                                                    # 정책 없어짐 1
json.dump(pol, open(os.path.join(b, "out_pol.json"), "w"))
g = first(os.path.join(a, "out_grants.json"))
g[0]["j"]["cron"][0]["schedule"] = "*/7 * * * *"                              # cron 일정 1
g[0]["j"]["table_grants"][0]["privs"] += ",TRUNCATE"                          # 표권한 1
json.dump(g, open(os.path.join(b, "out_grants.json"), "w"))
print("\n".join(["%s.%s(%s)" % (body["schema"], body["name"], body["args"]),
                 "%s.%s(%s)" % (acl["schema"], acl["name"], acl["args"]),
                 "%s.%s(%s)" % (gone["schema"], gone["name"], gone["args"])]))
P
B="$(snap --from-raw "$RAW_B" --label b)"
"$PY" "$OPS_DIR/schema-snapshot.py" diff "$A" "$B" > "$WORK/diff-ab.out"; RC=$?
SIG_BODY="$(sed -n 1p "$WORK/mutations.txt")"; SIG_ACL="$(sed -n 2p "$WORK/mutations.txt")"; SIG_GONE="$(sed -n 3p "$WORK/mutations.txt")"
check "바뀜 있음 → 1 · 합계 7건" '[[ "$RC" == 1 ]] && grep -q "schema-snapshot diff: 7건" "$WORK/diff-ab.out"'
check "본문 바뀜(md5)" 'grep -F -- "~ 함수 $SIG_BODY 본문 md5" "$WORK/diff-ab.out" >/dev/null'
check "실행권 바뀜(acl)" 'grep -F -- "~ 함수 $SIG_ACL acl" "$WORK/diff-ab.out" >/dev/null'
check "함수 없어짐" 'grep -F -- "- 함수 $SIG_GONE" "$WORK/diff-ab.out" >/dev/null'
check "함수 생김" 'grep -F -- "+ 함수 public.zz_new_fn()" "$WORK/diff-ab.out" >/dev/null'
check "정책 없어짐 · cron 일정 · 표권한" 'grep -E -- "^- 정책 " "$WORK/diff-ab.out" >/dev/null && grep -E -- "^~ cron .*\(schedule\)" "$WORK/diff-ab.out" >/dev/null && grep -E -- "^~ 표권한 .*\(privs\)" "$WORK/diff-ab.out" >/dev/null'
"$PY" "$OPS_DIR/schema-snapshot.py" diff "$A" "$B" --body > "$WORK/diff-body.out"; RC=$?
check "--body 는 본문 unified diff 를 싣는다" '[[ "$RC" == 1 ]] && grep -F -- "+++ b/$SIG_BODY" "$WORK/diff-body.out" >/dev/null && grep -F -- "-- 바뀜" "$WORK/diff-body.out" >/dev/null'
"$PY" "$OPS_DIR/schema-snapshot.py" diff "$A" "$WORK/not-a-snapshot" > /dev/null 2>&1; RC=$?
check "스냅숏이 아닌 폴더 → 2" '[[ "$RC" == 2 ]]'

echo "[3] 지킴"
/bin/bash "$OPS_DIR/schema-snapshot.sh" --root "$REPO_ROOT/never-created-snapshot-dir" --from-raw "$RAW_A" >/dev/null 2>&1; RC=$?
check "저장소(check) 안 --root 는 거절하고 폴더를 만들지 않는다" '[[ "$RC" == 2 && ! -e "$REPO_ROOT/never-created-snapshot-dir" ]]'
/bin/bash "$OPS_DIR/schema-snapshot.sh" --root "$ROOT" --label "bad/label" --from-raw "$RAW_A" >/dev/null 2>&1; RC=$?
check "이상한 --label 거절" '[[ "$RC" == 2 ]]'
EMPTY="$WORK/raw-empty"; mkdir -p "$EMPTY"; echo '[{"fns": null}]' > "$EMPTY/out_fn.json"; cp "$RAW_A/out_pol.json" "$RAW_A/out_grants.json" "$EMPTY/"
/bin/bash "$OPS_DIR/schema-snapshot.sh" --root "$ROOT" --label empty --from-raw "$EMPTY" >/dev/null 2>&1; RC=$?
check "함수가 비면 실패 · 완료 폴더 없음" '[[ "$RC" != 0 && -z "$(ls "$ROOT" | grep -- "-empty$" || true)" ]]'
check "운영 질의는 첫 줄이 set transaction read only" '[[ "$(grep -c "^set transaction read only;$" "$OPS_DIR/schema-snapshot.sh")" == 3 ]]'
check "/bin/bash -n" '/bin/bash -n "$OPS_DIR/schema-snapshot.sh" && /bin/bash -n "$OPS_DIR/selftest-schema-snapshot.sh"'

echo
echo "통과 $PASS · 실패 $FAIL  (작업 폴더 $WORK)"
[ "$FAIL" -eq 0 ]
