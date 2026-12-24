"""옮기는 동안 근무가 서버에 몇 번 · 언제 닫혔는가. 사용: work.py <서버 기록> <누르기 시작 시각> <누르기 전 줄> <옮긴 뒤 줄>"""
import datetime, json, sys
log, since = sys.argv[1], float(sys.argv[2]); before, after = (json.load(open(p))["rows"] for p in sys.argv[3:5])
at = lambda s: datetime.datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()
closes = []
for line in open(log, encoding="utf-8"):
    r = json.loads(line) if line.strip() else {}
    b = r.get("body")
    if r.get("t", 0) >= since and r.get("method") == "PATCH" and r.get("path") == "/rest/v1/work_sessions" and isinstance(b, dict) and b.get("ended_at"):
        closes.append((r["t"], at(b["ended_at"])))
opened = [x for x in before if not x["ended_at"]]
print(f"누르기 전 열린 근무 {len(opened)}개 · 닫기 요청 {len(closes)}번 · 뒤에 열린 근무 {sum(1 for x in after if not x['ended_at'])}개 · 근무 줄 {len(before)}→{len(after)} · 닫힌 시각과 요청 시각 차이 "
      + (", ".join(f"{abs(t - e):.0f}초" for t, e in closes) or "없음"))
