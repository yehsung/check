#!/usr/bin/env python3
"""그룹 사진 손가락 시험용 가짜 서버(127.0.0.1 만 듣는다) — 로그인 → 그룹 만들기 → 사진 올리기 → 그 사진 다시 받기까지. 운영으로 나가는 길은 없다.

사용: group-photo-test-server.py <포트> <기록 파일> · group-photo-test-server.py --samples <폴더>(시험 사진 세 장 만들기)
시험(`AingCheckGroupPhotoServerTouchTests`)이 부른다: /control/reset · /control/set?upload=ok|error|drop|limit · /control/photo(마지막으로 적힌 사진 바이트) · /control/state
"""
import base64, json, os, struct, subprocess, sys, threading, time, uuid, zlib
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

# 이름 · 가로 · 세로 · 바탕색 · 잔무늬 폭(클수록 파일이 크다)
SAMPLES = [("tall-red", 1200, 4800, (200, 40, 40), 8), ("wide-blue", 6000, 1200, (40, 70, 200), 8), ("huge-green", 8064, 6048, (40, 160, 70), 70)]


def make_samples(folder):
    """세로로 긴 것(빨강) · 가로로 긴 것(파랑) · 4,800만 화소 원본(초록). 색으로 어느 사진이 올라갔는지 가린다."""
    os.makedirs(folder, exist_ok=True)
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    for name, width, height, color, spread in SAMPLES:
        tables = [bytes(max(0, min(255, c - spread // 2 + v * spread // 256)) for v in range(256)) for c in color]
        pack, body = zlib.compressobj(1), []
        for _ in range(height):
            noise, row = os.urandom(width), bytearray(width * 3)
            for i in range(3):
                row[i::3] = noise.translate(tables[i])
            body.append(pack.compress(b"\0" + bytes(row)))
        body.append(pack.flush())
        png, jpg = os.path.join(folder, name + ".png"), os.path.join(folder, name + ".jpg")
        with open(png, "wb") as f:
            f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)) + chunk(b"IDAT", b"".join(body)) + chunk(b"IEND", b""))
        subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "92", png, "--out", jpg], check=True, capture_output=True)
        print(jpg, width, height, os.path.getsize(jpg))


if sys.argv[1] == "--samples":
    make_samples(sys.argv[2])
    sys.exit(0)

PORT, LOG = int(sys.argv[1]), sys.argv[2]
ME = "a1111111-2222-4333-8444-000000000001"
lock = threading.Lock()
state = {}


def reset():
    state.update(upload="ok", teams=[], files={}, issued={}, uploads=0, creates=0, begins=0)


def iso():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def jwt():
    part = lambda d: base64.urlsafe_b64encode(json.dumps(d).encode()).decode().rstrip("=")
    return ".".join([part({"alg": "none"}), part({"sub": ME, "email": "dana@example.invalid", "exp": int(time.time()) + 3600, "n": time.time_ns()}), "sig"])


def rpc(name, body):
    team = next((t for t in state["teams"] if t["team_id"] == body.get("p_team_id")), None)
    if name == "client_release":
        return {"status": "ok", "platform": "ios", "min_build": 1, "latest_build": 1, "mode": "group", "features": {"groups_ui": True}}
    if name == "app_bootstrap":
        return {"status": "ok", "contract": 1, "mode": "group", "gate": "off", "features": {"groups_ui": True, "team_photo": True},
                "release": {"terms_version": "2026-12-01"}, "limits": {"teams_max": 5},
                "me": {"display_name_pending": False, "age_confirmed": True, "terms_version": "2026-12-01", "can_create_team": True}}
    if name == "register_device":
        return {"status": "ok", "device_id": "dev-1", "push_prefs": {}}
    if name == "team_mine":
        return {"status": "ok", "mode": "group", "teams": state["teams"], "requests_out": []}
    if name == "team_create":   # 같은 요청 번호는 한 그룹(운영과 같은 규칙)
        old = next((t for t in state["teams"] if t["_request"] == body.get("p_request_id")), None)
        if not old:
            state["creates"] += 1
            old = {"team_id": str(uuid.uuid4()), "name": body["p_name"], "role": "owner", "visibility": body.get("p_visibility") or "private",
                   "join_policy": body.get("p_join_policy") or "open", "admin_managed": False, "member_count": 1, "member_cap": 100, "weekly_goal_hours": 20,
                   "prefs": {"show_work": True, "chat_muted": False}, "photo_path": None, "photo_mine": False, "invite": {"code": "K7Q2M9XA", "link": "https://example.invalid/g/K7Q2M9XA"}, "_request": body.get("p_request_id")}
            state["teams"].append(old)
        return {"status": "ok", "team_id": old["team_id"], "invite_code": "K7Q2M9XA"}
    if name == "team_photo_begin":
        state["begins"] += 1
        if state["upload"] == "limit":
            return {"status": "rate_limited", "retry_after_seconds": 3600}
        path = f"{uuid.uuid4()}.jpg"
        state["issued"][path] = body.get("p_team_id")
        return {"status": "ok", "path": path}
    if name == "team_set_photo":
        path = body.get("p_path")
        if not team or state["issued"].get(path) != team["team_id"]:
            return {"status": "invalid_photo", "reason": "bad_path"}
        if path not in state["files"]:
            return {"status": "invalid_photo", "reason": "missing"}
        team.update(photo_path=path, photo_mine=True)
        return {"status": "ok", "team": team}
    if name == "team_status_board":
        return {"status": "ok", "now": iso(), "team": {"team_id": body.get("p_team_id"), "name": team["name"] if team else "", "weekly_goal_hours": 20, "member_count": 1, "my_role": "owner"},
                "members": [{"user_id": ME, "display_name": "다나", "role": "owner", "work": {"visible": True, "is_working": False, "today_seconds": 600, "week_seconds": 7200}}]}
    if name == "my_work_state":
        return {"status": "ok", "open_session": None, "today_seconds": 600, "week_seconds": 7200, "presence": "off_work", "stale": False}
    if name == "message_unread_summary":
        return {"status": "ok", "total": 0, "peers": []}
    if name in ("message_threads", "app_user_directory"):
        return []
    return None


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def reply(self, value, status=200, content="application/json; charset=utf-8"):
        data = value if isinstance(value, bytes) else json.dumps(value, ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header("Content-Type", content)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def handle_any(self):
        url = urlparse(self.path)
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        path, query = url.path, {k: v[-1] for k, v in parse_qs(url.query).items()}
        with lock:
            return self.route(path, query, raw)

    def route(self, path, query, raw):
        if path.startswith("/control/"):
            verb = path[9:]
            if verb == "reset":
                reset()
            elif verb == "set":
                state["upload"] = query["upload"]
            elif verb == "photo":
                shown = [t["photo_path"] for t in state["teams"] if t["photo_path"]]
                return self.reply(state["files"][shown[-1]] if shown else b"", content="image/jpeg")
            return self.reply({"teams": len(state["teams"]), "creates": state["creates"], "uploads": state["uploads"], "begins": state["begins"], "with_photo": sum(1 for t in state["teams"] if t["photo_path"])})
        with open(LOG, "a") as log:
            log.write(f"{datetime.now():%H:%M:%S} {self.command} {path} {len(raw)}\n")
        if path == "/auth/v1/token":
            return self.reply({"access_token": jwt(), "refresh_token": f"r-{time.time_ns()}", "user": {"id": ME}})
        if path == "/auth/v1/logout":
            return self.reply({})
        public, private = "/storage/v1/object/public/team-photos/", "/storage/v1/object/team-photos/"
        if path.startswith(public):
            data = state["files"].get(path[len(public):])
            return self.reply(data, content="image/jpeg") if data else self.reply({"error": "not_found"}, 404)
        if path.startswith(private) and self.command == "POST":
            state["uploads"] += 1
            if state["upload"] == "drop":
                self.close_connection = True
                return self.connection.close()
            name = path[len(private):]
            if state["upload"] == "error" or name not in state["issued"] or raw[:2] != b"\xff\xd8" or len(raw) > 524288:
                return self.reply({"statusCode": "500", "error": "internal", "message": "upload failed"}, 500)
            state["files"][name] = raw
            return self.reply({"Key": name})
        if path == "/rest/v1/profiles":
            return self.reply([{"minigame_public": True, "center": None, "status_message": None, "token_usage_public": True, "token_usage_collect": True,
                                "focus_mode": False, "display_name_changed_at": None, "display_name": "다나"}])
        if path in ("/rest/v1/work_sessions", "/rest/v1/token_usage_device_daily"):
            return self.reply([])
        name = path.rsplit("/", 1)[-1]
        if path.startswith("/rest/v1/rpc/"):
            answer = rpc(name, json.loads(raw or b"{}"))
            if answer is not None:
                return self.reply(answer)
        return self.reply({"code": "PGRST202", "message": f"Could not find the function public.{name}"}, 404)

    do_GET = do_POST = do_PATCH = do_PUT = do_DELETE = do_HEAD = handle_any


reset()
ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
