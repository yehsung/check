#!/usr/bin/env python3
"""운영 스키마 스냅숏 가공 · 비교 — scripts/ops/schema-snapshot.sh 가 build 를 부른다.

  python3 schema-snapshot.py build <raw 폴더> <스냅숏 폴더>
      raw 폴더의 out_fn.json · out_pol.json · out_grants.json(supabase db query -o json 출력)을 읽어 스냅숏 폴더를 만든다:
        functions/<schema>.<name>.sql   함수 전체 본문(오버로드는 한 파일에, 인자 순). 머리줄
                                        '-- ==== <schema>.<name>(<인자>) secdef=<True|False> md5=<32자> acl=<acl>'
        functions_all.sql               위 파일들을 이름 순으로 이은 것
        functions.tsv                   schema · name · args · secdef · md5 · acl (md5 = md5(pg_get_functiondef(oid)))
        policies.json · table_grants.json · column_grants.json · triggers.json · cron.json · rls.json · settings.json · tables.json
        SUMMARY.json                    개수 · 파일별 sha256 · 만든 시각
  python3 schema-snapshot.py diff <앞 스냅숏> <뒤 스냅숏> [--body]
      바뀐 것을 한 줄에 하나씩 찍는다(+ 생김 · - 없어짐 · ~ 바뀜). 같으면 0, 다르면 1, 읽기 실패면 2.
      --body 는 본문이 바뀐 함수 · cron 명령의 unified diff 도 찍는다.

md5 는 SQL 이 준 값(md5(pg_get_functiondef))을 쓰고, 없으면(옛 raw) 본문 UTF-8 바이트로 잰다 — 둘은 같은 값이다(UTF8 DB).
운영 적용 전제 조건 'md5(pg_get_functiondef(''<서명>''::regprocedure)) = ''<md5>''' 에 그대로 쓸 수 있다.
"""
import difflib
import hashlib
import json
import os
import re
import sys
import time

HEADER_RE = re.compile(r"^-- ==== (?P<schema>[^.\s]+)\.(?P<name>[^(\s]+)\((?P<args>.*)\) secdef=(?P<secdef>True|False) md5=(?P<md5>[0-9a-f]{32}) acl=(?P<acl>.*)$")
JSON_PARTS = ("policies", "table_grants", "column_grants", "triggers", "cron", "rls", "settings", "tables")


class SnapshotError(Exception):
    pass


def first_json(path):
    """supabase db query -o json 출력에서 첫 JSON 값(앞의 잡음 줄은 건너뛴다)."""
    raw = open(path, encoding="utf-8").read()
    dec = json.JSONDecoder()
    for i, ch in enumerate(raw):
        if ch in "[{":
            try:
                return dec.raw_decode(raw, i)[0]
            except ValueError:
                continue
    raise SnapshotError("%s: JSON 이 없다" % os.path.basename(path))


def single_value(path, keys):
    """[{<열>: 값}] 또는 {"rows": [...]} 의 첫 행에서 keys 중 있는 열의 값(문자열 JSON 이면 푼다)."""
    doc = first_json(path)
    rows = doc
    if isinstance(doc, dict):
        for k in ("rows", "result", "data"):
            if isinstance(doc.get(k), list):
                rows = doc[k]
                break
    if not isinstance(rows, list) or not rows or not isinstance(rows[0], dict):
        raise SnapshotError("%s: 행이 없다" % os.path.basename(path))
    row = rows[0]
    for k in keys:
        if k in row:
            v = row[k]
            return json.loads(v) if isinstance(v, str) else v
    if len(row) == 1:
        v = next(iter(row.values()))
        return json.loads(v) if isinstance(v, str) else v
    raise SnapshotError("%s: 열 %s 가 없다" % (os.path.basename(path), "/".join(keys)))


def md5_text(s):
    return hashlib.md5(s.encode("utf-8")).hexdigest()


def write(path, text):
    with open(path + ".tmp", "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(path + ".tmp", path)


def dump_json(path, value):
    write(path, json.dumps(value, ensure_ascii=False, indent=1, sort_keys=True) + "\n")


def sort_key(row, keys):
    return tuple("" if row.get(k) is None else str(row.get(k)) for k in keys)


ROW_KEYS = {
    "policies": ("schemaname", "tablename", "policyname"),
    "table_grants": ("table_schema", "table_name", "grantee"),
    "column_grants": ("table_name", "column_name", "grantee"),
    "triggers": ("sch", "tbl", "tgname"),
    "cron": ("jobname", "jobid"),
    "rls": ("relname",),
    "settings": ("rolname",),
    "tables": ("table_name",),
}


def build(raw, out):
    fns = single_value(os.path.join(raw, "out_fn.json"), ("fns",)) or []
    pols = single_value(os.path.join(raw, "out_pol.json"), ("pols", "json_agg")) or []
    grants = single_value(os.path.join(raw, "out_grants.json"), ("j",)) or {}
    if not isinstance(fns, list) or not fns:
        raise SnapshotError("함수 목록이 비었다 — 조회가 실패했거나 다른 DB 다")
    os.makedirs(os.path.join(out, "functions"), mode=0o700, exist_ok=True)

    md5_mismatch = 0
    rows = []
    for f in fns:
        body = f["def"]
        computed = md5_text(body)
        md5 = f.get("md5") or computed
        if md5 != computed:
            md5_mismatch += 1
        rows.append({"schema": f["schema"], "name": f["name"], "args": f["args"], "secdef": bool(f["secdef"]),
                     "acl": f.get("acl") or "", "md5": md5, "def": body})
    if md5_mismatch:
        raise SnapshotError("SQL md5 와 본문 md5 가 다른 함수 %d개 — 출력 인코딩이 바뀌었다" % md5_mismatch)
    rows.sort(key=lambda r: (r["schema"], r["name"], r["args"]))
    sigs = [(r["schema"], r["name"], r["args"]) for r in rows]
    if len(set(sigs)) != len(sigs):
        raise SnapshotError("같은 서명이 두 번 나왔다")

    by_file, all_parts, tsv = {}, [], ["schema\tname\targs\tsecdef\tmd5\tacl\n"]
    for r in rows:
        block = "-- ==== %s.%s(%s) secdef=%s md5=%s acl=%s\n%s" % (
            r["schema"], r["name"], r["args"], r["secdef"], r["md5"], r["acl"], r["def"])
        if not block.endswith("\n"):
            block += "\n"
        by_file.setdefault("%s.%s.sql" % (r["schema"], r["name"]), []).append(block)
        all_parts.append(block)
        tsv.append("\t".join([r["schema"], r["name"], r["args"], str(r["secdef"]), r["md5"], r["acl"]]) + "\n")
    for name, blocks in by_file.items():
        if "/" in name or name.startswith("."):
            raise SnapshotError("파일 이름으로 쓸 수 없는 함수 이름")
        write(os.path.join(out, "functions", name), "\n".join(blocks))
    write(os.path.join(out, "functions_all.sql"), "\n".join(all_parts))
    write(os.path.join(out, "functions.tsv"), "".join(tsv))

    parts = {"policies": pols}
    for k in JSON_PARTS[1:]:
        parts[k] = grants.get(k) or []
    for k, v in parts.items():
        dump_json(os.path.join(out, k + ".json"), sorted(v, key=lambda r: sort_key(r, ROW_KEYS[k])))

    files = sorted(["functions_all.sql", "functions.tsv"] + [k + ".json" for k in JSON_PARTS])
    summary = {
        "created_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "source": os.path.basename(os.path.abspath(raw)),
        "counts": dict({"functions": len(rows), "function_files": len(by_file),
                        "security_definer": sum(1 for r in rows if r["secdef"])},
                       **{k: len(v) for k, v in parts.items()}),
        "sha256": {f: hashlib.sha256(open(os.path.join(out, f), "rb").read()).hexdigest() for f in files},
    }
    dump_json(os.path.join(out, "SUMMARY.json"), summary)
    return summary


def load_snapshot(d):
    tsv = os.path.join(d, "functions.tsv")
    if not os.path.exists(tsv):
        raise SnapshotError("%s: functions.tsv 가 없다(스냅숏 폴더가 아니다)" % d)
    fns = {}
    with open(tsv, encoding="utf-8") as f:
        next(f)
        for line in f:
            schema, name, args, secdef, md5, acl = line.rstrip("\n").split("\t", 5)
            fns[(schema, name, args)] = {"secdef": secdef, "md5": md5, "acl": acl}
    parts = {k: json.load(open(os.path.join(d, k + ".json"), encoding="utf-8")) for k in JSON_PARTS}
    return fns, parts


def function_bodies(d):
    bodies, cur, buf = {}, None, []
    with open(os.path.join(d, "functions_all.sql"), encoding="utf-8") as f:
        for line in f:
            m = HEADER_RE.match(line.rstrip("\n"))
            if m:
                if cur:
                    bodies[cur] = "".join(buf)
                cur, buf = (m["schema"], m["name"], m["args"]), []
            else:
                buf.append(line)
    if cur:
        bodies[cur] = "".join(buf)
    return bodies


def sig(k):
    return "%s.%s(%s)" % k


def diff(a, b, body=False):
    fa, pa = load_snapshot(a)
    fb, pb = load_snapshot(b)
    lines, counts = [], {}

    def add(kind, mark, text):
        counts.setdefault(kind, [0, 0, 0])[{"+": 0, "-": 1, "~": 2}[mark]] += 1
        lines.append("%s %s %s" % (mark, kind, text))

    changed_bodies = []
    for k in sorted(set(fa) | set(fb)):
        x, y = fa.get(k), fb.get(k)
        if x is None:
            add("함수", "+", "%s md5=%s" % (sig(k), y["md5"]))
        elif y is None:
            add("함수", "-", "%s md5=%s" % (sig(k), x["md5"]))
        else:
            what = []
            if x["md5"] != y["md5"]:
                what.append("본문 md5 %s → %s" % (x["md5"], y["md5"]))
                changed_bodies.append(k)
            if x["acl"] != y["acl"]:
                what.append("acl %s → %s" % (x["acl"] or "(기본)", y["acl"] or "(기본)"))
            if x["secdef"] != y["secdef"]:
                what.append("secdef %s → %s" % (x["secdef"], y["secdef"]))
            if what:
                add("함수", "~", "%s %s" % (sig(k), " · ".join(what)))

    labels = {"policies": "정책", "table_grants": "표권한", "column_grants": "칸권한", "triggers": "트리거",
              "cron": "cron", "rls": "RLS", "settings": "역할설정", "tables": "칸목록"}
    cron_changed = []
    for part in JSON_PARTS:
        keys = ROW_KEYS[part][:1] if part == "cron" else ROW_KEYS[part]   # cron 은 이름으로 맞춘다(jobid 는 다시 걸면 바뀐다)
        ra = {sort_key(r, keys): r for r in pa[part]}
        rb = {sort_key(r, keys): r for r in pb[part]}
        for k in sorted(set(ra) | set(rb)):
            name = ".".join(k)
            x, y = ra.get(k), rb.get(k)
            if x is None:
                add(labels[part], "+", name)
            elif y is None:
                add(labels[part], "-", name)
            else:
                if part == "cron":
                    x = {kk: vv for kk, vv in x.items() if kk != "jobid"}
                    y = {kk: vv for kk, vv in y.items() if kk != "jobid"}
                if x != y:
                    fields = sorted(kk for kk in set(x) | set(y) if x.get(kk) != y.get(kk))
                    if part == "cron" and "command" in fields:
                        cron_changed.append((name, x.get("command") or "", y.get("command") or ""))
                    add(labels[part], "~", "%s (%s)" % (name, ", ".join(fields)))

    out = sys.stdout
    for line in lines:
        out.write(line + "\n")
    if body:
        ba, bb = function_bodies(a), function_bodies(b)
        for k in changed_bodies:
            out.writelines(difflib.unified_diff(ba.get(k, "").splitlines(True), bb.get(k, "").splitlines(True),
                                                fromfile="a/" + sig(k), tofile="b/" + sig(k)))
        for name, ca, cb in cron_changed:
            out.writelines(difflib.unified_diff((ca + "\n").splitlines(True), (cb + "\n").splitlines(True),
                                                fromfile="a/cron/" + name, tofile="b/cron/" + name))
    total = sum(sum(v) for v in counts.values())
    summary = " · ".join("%s +%d -%d ~%d" % (k, v[0], v[1], v[2]) for k, v in counts.items())
    out.write("schema-snapshot diff: %s\n" % ("같음" if total == 0 else "%d건 — %s" % (total, summary)))
    return 0 if total == 0 else 1


def main(argv):
    try:
        if len(argv) == 4 and argv[1] == "build":
            s = build(argv[2], argv[3])
            print(json.dumps(s["counts"], ensure_ascii=False, sort_keys=True))
            return 0
        if len(argv) in (4, 5) and argv[1] == "diff" and (len(argv) == 4 or argv[4] == "--body"):
            return diff(argv[2], argv[3], body=len(argv) == 5)
    except (SnapshotError, OSError, ValueError, KeyError) as e:
        print("schema-snapshot: %s" % e, file=sys.stderr)
        return 2
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
