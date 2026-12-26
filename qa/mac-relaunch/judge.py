"""줄(앱 설정에 저장된 못 보낸 근무)과 가짜 서버에 들어간 근무를 견준다.
judge.py queue <설정.plist>                                   줄을 사람이 읽게
judge.py shift <설정.plist> <새 설정.plist> <일수,일수,…>      근무마다 며칠 앞으로 옮긴다(오래 밀린 줄 흉내)
judge.py age <설정.plist> <새 설정.plist> <일수>                근무 줄과 설정에 든 날짜를 함께 며칠 앞으로 옮긴다
judge.py show <근무 줄.json> <기록.jsonl> <이 때부터(초)> <이름>   서버에 남은 근무와 오간 요청을 그대로 적는다
judge.py kept <누르기 전.plist> <옛 앱이 꺼진 뒤.plist> <근무 줄.json> <기록.jsonl> <이 때부터(초)> <이름>   누르기 전후의 줄과 서버의 근무
judge.py compare <설정.plist> <근무 줄.json> <기록.jsonl> <이 때부터(초)> <이름>"""
import datetime as dt, json, plistlib, sys

KEY, BASE = "check.workQueue.pending", 978307200   # 저장된 시각은 2001-01-01 부터의 초
KST = dt.timezone(dt.timedelta(hours=9))


def load(path):
    with open(path, "rb") as f: return plistlib.load(f)
def items(path): return json.loads(load(path).get(KEY, b"[]"))
def clock(t): return dt.datetime.fromtimestamp(t, KST).strftime("%m-%d %H:%M:%S") if t is not None else "없음"
def parse(s): return dt.datetime.fromisoformat(s).timestamp() if s else None


def sessions(path):
    out = {}
    for i in items(path):
        s = out.setdefault(i["sessionID"].lower(), {"start": None, "end": None, "kinds": []})
        s["kinds"].append(i["operation"]["kind"])
        if i.get("sessionStartedAt") is not None: s["start"] = i["sessionStartedAt"] + BASE
        if i.get("endedAt") is not None: s["end"] = i["endedAt"] + BASE
    return out


mode = sys.argv[1]
if mode == "queue":
    q = sessions(sys.argv[2]); print(f"줄 {len(items(sys.argv[2]))}개 · 근무 {len(q)}개")
    for k, s in q.items(): print(f"  {k[:8]} {'+'.join(s['kinds'])} 시작 {clock(s['start'])} 종료 {clock(s['end'])}")
elif mode == "shift":
    whole, rows = load(sys.argv[2]), items(sys.argv[2]); days = [int(d) for d in sys.argv[4].split(",")]
    order = list(dict.fromkeys(i["sessionID"] for i in rows))
    for i in rows:
        back = days[min(order.index(i["sessionID"]), len(days) - 1)] * 86400
        for k in ("sessionStartedAt", "endedAt"):
            if i.get(k) is not None: i[k] -= back
    whole[KEY] = json.dumps(rows).encode()
    with open(sys.argv[3], "wb") as f: plistlib.dump(whole, f)
elif mode == "age":
    whole, rows, back = load(sys.argv[2]), items(sys.argv[2]), int(sys.argv[4]) * 86400
    for i in rows:
        for k in ("sessionStartedAt", "endedAt"):
            if i.get(k) is not None: i[k] -= back
    moved = [k for k, v in whole.items() if isinstance(v, dt.datetime)]
    for k in moved: whole[k] -= dt.timedelta(seconds=back)
    whole[KEY] = json.dumps(rows).encode(); print("함께 옮긴 날짜", moved)
    with open(sys.argv[3], "wb") as f: plistlib.dump(whole, f)
elif mode == "show":
    with open(sys.argv[2], encoding="utf-8") as f: now = json.load(f)
    with open(sys.argv[3], encoding="utf-8") as f: log = [json.loads(l) for l in f if l.strip()]
    for r in now["rows"]:
        a, b = parse(r["started_at"]), parse(r["ended_at"]); print(f"RESULT|{sys.argv[5]}|서버 근무 {r['id'][:8]}|{clock(a)}~{clock(b)}|{'열림' if b is None else str(round(b - a)) + '초'}")
    sent = [l for l in log if l["t"] >= float(sys.argv[4]) and l.get("path") == "/rest/v1/work_sessions" and l.get("method") in ("POST", "PATCH")]
    for l in sent: print(f"  요청 {l['method']} {l['body'].get('id', l.get('query', '')[6:14])[:8]} 시작 {l['body'].get('started_at')} 끝 {l['body'].get('ended_at')} → {l['status']} 바뀐 줄 {l.get('changed')}")
    print(f"RESULT|{sys.argv[5]}|서버 근무 {len(now['rows'])}개|상태 {now['status']}|요청 {len(sent)}번")
elif mode == "compare":
    q, name, since = sessions(sys.argv[2]), sys.argv[6], float(sys.argv[5])
    with open(sys.argv[3], encoding="utf-8") as f: rows = {r["id"]: r for r in json.load(f)["rows"]}
    with open(sys.argv[4], encoding="utf-8") as f: log = [json.loads(l) for l in f if l.strip()]
    sent = [l for l in log if l["t"] >= since and l.get("path") == "/rest/v1/work_sessions" and l.get("method") in ("POST", "PATCH")]
    if not q: print(f"RESULT|{name}|무효|시험이 근무를 만들지 못했다"); sys.exit()
    bad = 0
    for k, s in q.items():
        r = rows.get(k); start, end = (parse(r["started_at"]), parse(r["ended_at"])) if r else (None, None)
        made = sum(1 for l in sent if l["method"] == "POST" and l.get("changed") and l["body"]["id"].lower() == k)
        same = r is not None and abs(start - s["start"]) < 1 and ((end is None) == (s["end"] is None)) and (end is None or abs(end - s["end"]) < 1)
        good = same and made == 1; bad += not good
        print(f"RESULT|{name}|{k[:8]}|{'올라감' if good else '안 올라감' if r is None else '다름'}|만든 횟수 {made}|줄 {clock(s['start'])}~{clock(s['end'])}|서버 {clock(start)}~{clock(end)}")
    extra = [k for k in rows if k not in q]
    print(f"RESULT|{name}|합계|줄 근무 {len(q)}개 중 {len(q) - bad}개 제대로|줄에 없던 서버 근무 {len(extra)}개|426 {sum(1 for l in sent if l['status'] == 426)}번 · 409 {sum(1 for l in sent if l['status'] == 409)}번")
elif mode == "kept":
    before, gone, name, since = sessions(sys.argv[2]), sessions(sys.argv[3]), sys.argv[7], float(sys.argv[6])
    with open(sys.argv[4], encoding="utf-8") as f: rows = {r["id"].lower(): r for r in json.load(f)["rows"]}
    with open(sys.argv[5], encoding="utf-8") as f: log = [json.loads(l) for l in f if l.strip()]
    sent = [l for l in log if l["t"] >= since and l.get("path") == "/rest/v1/work_sessions" and l.get("method") in ("POST", "PATCH")]
    if not before: print(f"RESULT|{name}|무효|누르기 전에 밀린 근무가 없었다"); sys.exit()
    bad = 0
    for k in dict.fromkeys([*before, *gone]):
        b, g, r = before.get(k, {}), gone.get(k, {}), rows.get(k); start, end = (parse(r["started_at"]), parse(r["ended_at"])) if r else (None, None)
        s, e = b.get("start") or g.get("start"), b.get("end") or g.get("end")
        ok = r is not None and s is not None and abs(start - s) < 1 and (e is None or end is not None and abs(end - e) < 1); bad += not ok
        long = lambda x, y: "열림" if y is None else f"{round(y - x)}초"
        print(f"RESULT|{name}|{k[:8]}|{'남음' if ok else '사라짐' if r is None else '다름'}|누르기 전 {clock(s)}~{clock(b.get('end'))}|꺼진 뒤 줄 {clock(g.get('start'))}~{clock(g.get('end'))}|서버 {clock(start)}~{clock(end)} {long(start, end) if r else ''}")
    for l in sent: print(f"  요청 {l['method']} {l['body'].get('id', l.get('query', '')[6:14])[:8]} 시작 {l['body'].get('started_at')} 끝 {l['body'].get('ended_at')} → {l['status']} 바뀐 줄 {l.get('changed')}")
    extra = [k for k in rows if k not in before and k not in gone]
    print(f"RESULT|{name}|합계|근무 {len(before)}개 중 어긋난 것 {bad}개|줄에 없던 서버 근무 {len(extra)}개")
