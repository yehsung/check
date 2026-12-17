#!/usr/bin/env python3
"""stability-snapshot.py 자기 시험 — cron 지연 조회(public.cron_minutely_lag()) 부분. 네트워크·운영·비밀값 없이 돈다.

urllib.request.urlopen 과 read_service_key 를 가짜로 바꿔 끼우고(가짜 키만 쓴다) 조회 · 요약 · 기록 · --report 를 잰다.
사용: python3 scripts/ops/selftest-stability-snapshot.py   (끝에 '통과 N · 실패 M', 실패가 있으면 종료 코드 1)
작업 파일은 $TMPDIR 아래 새 폴더에만 쓰고 지우지 않는다(경로를 찍는다).
"""
import contextlib
import importlib.util
import io
import json
import os
import sys
import tempfile
import urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("stability_snapshot", os.path.join(HERE, "stability-snapshot.py"))
snap = importlib.util.module_from_spec(spec)
spec.loader.exec_module(snap)

WORK = tempfile.mkdtemp(prefix="aing-snapshot-selftest.")
print("작업 폴더: %s" % WORK)
PASS = FAIL = 0
FAKE_JWT = "eyJfake.selftest.sig"
FAKE_SECRET = "sb_secret_selftest_fake"


def check(name, cond):
    global PASS, FAIL
    if cond:
        PASS += 1
        print("  통과: " + name)
    else:
        FAIL += 1
        print("  실패: " + name)


class FakeResp(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


CALLS = []
MODE = {"kind": "ok", "doc": None}


def fake_urlopen(req, timeout=None, context=None):
    url = req.full_url
    CALLS.append({"url": url, "method": req.get_method(), "headers": dict(req.header_items()), "timeout": timeout})
    if not url.startswith(snap.REST_URL + "/rpc/"):
        raise AssertionError("시험이 모르는 주소로 나가려 했다")
    k = MODE["kind"]
    if k == "ok":
        return FakeResp(json.dumps(MODE["doc"]).encode())
    if k in (404, 401, 503):
        raise urllib.error.HTTPError(url, k, "fake", {}, io.BytesIO(b'{"code":"PGRST202","message":"fake"}'))
    if k == "timeout":
        raise urllib.error.URLError(TimeoutError("fake"))
    if k == "garbage":
        return FakeResp(b"not json")
    raise AssertionError(k)


snap.urllib.request.urlopen = fake_urlopen
KEY = {"v": FAKE_JWT}
snap.read_service_key = lambda: KEY["v"]
snap.fetch_metrics = lambda: {"ok": True, "fingerprint": "x"}   # 메트릭은 이 시험 범위 밖 — 네트워크에 닿지 않게

DOC_OK = {
    "checked_at": "2026-12-18T00:00:00Z", "last_started_at": "2026-12-18T00:00:00Z", "lag_seconds": 12.5,
    "inflight": [], "poisoned": [],
    "slow_recent": [{"step": "phone_work_tick", "last_duration_ms": 1500}],
    "failures_15m": {}, "failures_recent": [{"step": "x", "message": "user 1234-abcd 의 무언가가 실패"}],
    "alert": False,
}
DOC_ALERT = dict(DOC_OK, lag_seconds=240.0, alert=True, failures_15m={"KILL": 1, "57014": 2},
                 poisoned=[{"step": "s", "kill_streak": 2}],
                 shrunk=[{"step": "chess", "batch_shift": 1, "batch_fraction": 0.5}])

print("[1] 조회 · 요약")
MODE.update(kind="ok", doc=DOC_OK)
c = snap.fetch_cron_lag()
check("평상시: ok · alert=false · lag 12.5 · 느린 단계 1 · 실패 0 · shrunk 키 없는 옛 판은 None", c == {
    "ok": True, "alert": False, "lag_seconds": 12.5, "inflight": 0, "poisoned": 0, "slow_recent": 1, "shrunk": None,
    "failures_15m": {}})
r = CALLS[-1]
check("GET(읽기 전용 트랜잭션) · /rest/v1/rpc/cron_minutely_lag · 10초 상한",
      r["method"] == "GET" and r["url"] == snap.REST_URL + "/rpc/cron_minutely_lag" and r["timeout"] == 10)
hdr = {k.lower(): v for k, v in r["headers"].items()}
check("옛 JWT 키: apikey + Bearer", hdr.get("apikey") == FAKE_JWT and hdr.get("authorization") == "Bearer " + FAKE_JWT)
check("요약에 실패 메시지 본문 · 단계 이름이 없다", "message" not in json.dumps(c) and "phone_work_tick" not in json.dumps(c))
MODE.update(kind="ok", doc=DOC_ALERT)
c = snap.fetch_cron_lag()
check("경보: alert=true · lag 240 · 독 1 · 줄인 묶음 1 · 15분 실패 KILL 1 · 57014 2",
      c["alert"] is True and c["lag_seconds"] == 240.0 and c["poisoned"] == 1 and c["shrunk"] == 1
      and c["failures_15m"] == {"KILL": 1, "57014": 2})
MODE.update(kind="ok", doc=dict(DOC_OK, alert="true", lag_seconds=None))
c = snap.fetch_cron_lag()
check("alert 가 진짜 true 가 아니면 false · lag 없음은 None", c["alert"] is False and c["lag_seconds"] is None)
KEY["v"] = FAKE_SECRET
MODE.update(kind="ok", doc=DOC_OK)
snap.fetch_cron_lag()
hdr = {k.lower(): v for k, v in CALLS[-1]["headers"].items()}
check("새 sb_secret_ 키: apikey 만(Bearer 없음)", hdr.get("apikey") == FAKE_SECRET and "authorization" not in hdr)
KEY["v"] = FAKE_JWT
MODE.update(kind=404)
check("함수 없음(404 PGRST202) → None(조용히 건너뜀)", snap.fetch_cron_lag() is None)
MODE.update(kind=401)
check("권한 없음(401) → ok=false · 'HTTP 401' 만", snap.fetch_cron_lag() == {"ok": False, "error": "HTTP 401"})
MODE.update(kind=503)
check("서버 오류(503) → ok=false", snap.fetch_cron_lag() == {"ok": False, "error": "HTTP 503"})
MODE.update(kind="timeout")
check("시간 초과 → ok=false · URLError 종류만", snap.fetch_cron_lag() == {"ok": False, "error": "URLError TimeoutError"})
MODE.update(kind="garbage")
c = snap.fetch_cron_lag()
check("JSON 이 아니면 ok=false", c.get("ok") is False)
MODE.update(kind="ok", doc=["not", "a", "dict"])
check("모양이 다르면 ok=false", snap.fetch_cron_lag() == {"ok": False, "error": "unexpected shape"})
KEY["v"] = None
n = len(CALLS)
check("service key 가 없으면 None · 요청하지 않는다", snap.fetch_cron_lag() is None and len(CALLS) == n)
KEY["v"] = FAKE_JWT


def run(argv):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        rc = snap.main(argv)
    return rc, out.getvalue()


print("[2] 기록(take_snapshot) · 출력")
MODE.update(kind="ok", doc=DOC_ALERT)
rc, out = run(["--stdout", "--no-logs"])
rec = json.loads(out.strip().splitlines()[-1])
check("--stdout 줄에 cron_lag(alert=true) · 종료 코드는 메트릭 기준 0", rc == 0 and rec.get("cron_lag", {}).get("alert") is True)
MODE.update(kind=404)
rc, out = run(["--stdout", "--no-logs"])
rec = json.loads(out.strip().splitlines()[-1])
check("함수 없음이면 줄에 cron_lag 키가 없다(조용히 — 출력 어디에도 cron 이 없다)", rc == 0 and "cron_lag" not in rec and "cron" not in out)
n = len(CALLS)
rc, out = run(["--stdout", "--no-logs", "--no-cron-lag"])
check("--no-cron-lag 면 조회하지 않는다", len(CALLS) == n and "cron_lag" not in json.loads(out.strip().splitlines()[-1]))
path = os.path.join(WORK, "snapshots.jsonl")
MODE.update(kind="ok", doc=DOC_ALERT)
rc, out = run(["--no-logs", "--out", path])
check("파일 기록 모드: 요약 줄 다음에 'cron_lag alert=true lag=240s …' 한 줄",
      rc == 0 and out.splitlines()[-1].startswith("cron_lag alert=true lag=240s inflight=0 poisoned=1 failures_15m=3"))
MODE.update(kind=503)
rc, out = run(["--no-logs", "--out", path])
check("조회 실패도 기록 · 출력(error HTTP 503) · 종료 코드는 그대로 0", rc == 0 and out.splitlines()[-1] == "cron_lag error HTTP 503")
MODE.update(kind="ok", doc=DOC_OK)
rc, out = run(["--no-logs", "--out", path])
check("기록 파일에 세 줄 · 모두 cron_lag", [("cron_lag" in json.loads(l)) for l in open(path)] == [True, True, True])

print("[3] --report")
rc, out = run(["--report", "1", "--out", path])
check("요약에 'cron_minutely 지연: 잰 줄 2 · 경보(alert) 1 · 최대 지연 240초 · 조회 실패 1'",
      rc == 0 and "cron_minutely 지연: 잰 줄 2 · 경보(alert) 1 · 최대 지연 240초 · 조회 실패 1" in out)
old = os.path.join(WORK, "old.jsonl")
with open(old, "w") as f:
    f.write(json.dumps({"v": 1, "ts": snap.iso(snap.utcnow()), "metrics": {"ok": True}, "logs": {"ok": False}}) + "\n")
rc, out = run(["--report", "1", "--out", old])
check("cron_lag 없는 옛 줄뿐이면 지연 줄을 찍지 않는다(옛 기록과 같다)", rc == 0 and "cron_minutely" not in out)

print("[4] 비밀값")
everything = open(path).read() + out
check("기록 · 출력 어디에도 가짜 키가 없다", FAKE_JWT not in everything and FAKE_SECRET not in everything
      and "selftest.sig" not in open(path).read())

print()
print("통과 %d · 실패 %d  (작업 폴더 %s)" % (PASS, FAIL, WORK))
sys.exit(1 if FAIL else 0)
