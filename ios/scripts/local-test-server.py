#!/usr/bin/env python3
"""손가락 시험용 가짜 서버(127.0.0.1 만 듣는다) — 앱이 묻는 것에 정해진 답만 준다. 운영 서버로 나가는 길은 없다.

사용: local-test-server.py <포트> <시뮬레이터 UDID> <기록 파일>
시험(`ios/UITests/LocalServerUITestCase.swift`)이 /control/… 로 상태를 바꾼다:
  /control/set?boot_delay=3&down=1&social=open|closed&revoked=1&joined=1  · /control/reset  · /control/push  · /control/count?name=<함수>
  /control/set?send=ok|drop|lost|flood&send_delay=1 (drop = 안 넣고 끊음 · lost = 넣고 끊음 · flood = 거절) · owner=1(그룹장) · login=ok|wrong|unconfirmed(이메일 로그인의 답) · ranks=ok|down|empty|slow|many
  /control/stored(서버에 실제로 들어간 글) · /control/ui?appearance=light|dark&content_size=…(시뮬레이터 모양)
"""
import base64, json, os, subprocess, sys, threading, time, uuid
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

PORT, UDID, LOG = int(sys.argv[1]), sys.argv[2], sys.argv[3]
PEER = "b2222222-2222-4333-8444-000000000002"
ME, TEAM, CODE = "a1111111-2222-4333-8444-000000000001", "d1111111-2222-4333-8444-000000000009", "K7Q2M9XA"
TEAM_B, CODE_B = "d1111111-2222-4333-8444-000000000008", "B7Q2M9XB"   # 둘째 초대 링크의 그룹(아침 운동)
DEFAULTS = {"boot_delay": 0.0, "down": 0, "social": "open", "revoked": 0, "joined": 0, "new_user": 0, "working": 0,
            "send": "ok", "send_delay": 0.0, "ranks": "ok", "owner": 0, "login": "ok", "providers": "email", "email": "dana@example.invalid",
            "joined_b": 0, "preview_delay": 0.0, "deleted": 0, "checked": "", "extras": 0, "work_id": 0, "work_from": "phone", "work_stops": ""}   # extras=1: 그룹 만들기(사진까지) · 산타 보스전 · 탱크 1:1 입구
lock = threading.Lock()
state, counts = dict(DEFAULTS), {}
made, files = [], {}   # 만든 그룹 · 올린 그룹 사진
FIXTURES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../Sources/CheckMobileKit/Demo/Fixtures")
direct, room = [], []   # 서버에 들어간 1:1 글 · 그룹 글(앞이 오래된 것)


def epoch(minutes=0):
    return int(time.time() + minutes * 60)


def seed():
    made.clear(); files.clear()
    direct[:] = [{"id": "d-1", "mine": False, "body": "오늘 회의 몇 시야?", "at": epoch(-3), "key": None}]
    room[:] = [{"id": 9, "mine": False, "body": "오늘 일곱 시에 봐요", "at": epoch(-1), "key": None, "mentions": [], "reply": None}]


def stamp(seconds):
    return datetime.fromtimestamp(seconds, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def store(kind, body):
    """보내기 하나. None = 답 없이 끊는다. 같은 번호는 한 번만 넣는다(운영 서버와 같은 규칙)."""
    time.sleep(float(state["send_delay"]))
    mode, box, key = state["send"], direct if kind == "direct" else room, body.get("p_client_message_id")
    if mode == "drop":
        return None
    if mode == "flood":
        return {"status": "flood"}
    with lock:
        found = next((m for m in box if key and m["key"] == key), None)
        if not found:
            found = {"id": f"d-{len(box) + 1}" if kind == "direct" else 9 + len(box), "mine": True, "body": body["p_body"], "at": epoch(), "key": key,
                     "mentions": body.get("p_mentions") or [], "reply": body.get("p_reply_to")}
            box.append(found)
    if mode == "lost":
        return None
    answer = {"status": "ok", "message_id": found["id"], "created_at": stamp(found["at"])}
    return {**answer, "body": found["body"], "ring": "sent"} if kind == "direct" else answer


def direct_row(m):
    return {"id": m["id"], "from_user": ME if m["mine"] else PEER, "to_user": PEER if m["mine"] else ME, "body": m["body"], "created_at": None,
            "is_mine": m["mine"], "peer_user_id": PEER, "peer_display_name": "민준", "peer_avatar_url": None, "created_epoch": m["at"],
            "created_epoch_ms": m["at"] * 1000, "created_epoch_us": m["at"] * 1_000_000, "is_megaphone": False,
            "read_by_peer": False if m["mine"] else None, "unread": None if m["mine"] else False, "unread_for_me": False, "can_send": True}


def room_row(m):
    return {"message_id": m["id"], "from": {"user_id": ME, "display_name": "다나"} if m["mine"] else {"user_id": PEER, "display_name": "민준"},
            "body": m["body"], "created_at": stamp(m["at"])}


seed()


def iso(minutes=0):
    return (datetime.now(timezone.utc) + timedelta(minutes=minutes)).strftime("%Y-%m-%dT%H:%M:%SZ")


def jwt():
    part = lambda d: base64.urlsafe_b64encode(json.dumps(d).encode()).decode().rstrip("=")
    return ".".join([part({"alg": "none"}), part({"sub": ME, "email": state["email"], "app_metadata": {"providers": state["providers"].split(",")}, "exp": int(time.time()) + 3600, "n": time.time_ns()}), "sig"])


def invited(body):
    return (TEAM_B, "아침 운동") if body.get("p_code") == CODE_B else (TEAM, "주말 스터디")


def team():
    if int(state["joined_b"]):
        return {**team_a(), "team_id": TEAM_B, "name": "아침 운동"}
    return team_a()


def extra(name, body):
    """extras=1 일 때만: 그룹 만들기 · 그룹 사진 · 산타 · 탱크. 모르는 이름이면 None."""
    if name == "team_create":
        found = next((t for t in made if t["_request"] == body.get("p_request_id")), None)
        if not found:
            found = {**team_a(), "team_id": str(uuid.uuid4()), "name": body["p_name"], "role": "owner", "member_count": 1, "chat_unread": 0, "photo_path": None, "photo_mine": False,
                     "invite": {"code": CODE, "link": f"https://example.invalid/g/{CODE}"}, "_request": body.get("p_request_id")}
            made.append(found)
        return {"status": "ok", "team_id": found["team_id"], "invite_code": CODE}
    if name == "team_photo_begin":
        return {"status": "ok", "path": f"{uuid.uuid4()}.jpg"}
    if name == "team_set_photo":
        target = next((t for t in made if t["team_id"] == body.get("p_team_id")), None)
        if not target or body.get("p_path") not in files:
            return {"status": "invalid_photo", "reason": "missing"}
        target.update(photo_path=body["p_path"], photo_mine=True)
        return {"status": "ok", "team": target}
    if name == "team_status_board" and made:
        target = next((t for t in made if t["team_id"] == body.get("p_team_id")), made[-1])
        me = {"visible": True, "is_working": bool(state["working"]), "today_seconds": 600, "week_seconds": 7200, **({"working_since": state["working"]} if state["working"] else {})}
        return {"status": "ok", "now": iso(), "team": {"team_id": target["team_id"], "name": target["name"], "weekly_goal_hours": 20, "member_count": 1, "my_role": "owner"},
                "members": [{"user_id": ME, "display_name": "다나", "role": "owner", "work": me}]}
    if name == "tank_duel_ios_min_build":
        return 1
    files_of = {"event_boss_state": "me/_me/rpc.event_boss_state.json", "event_boss_start": "me/_me/rpc.event_boss_start.json",
                "tank_duel_lobby": "games/_games-tank-duel/rpc.tank_duel_lobby.json"}
    if name in files_of:
        with open(os.path.join(FIXTURES, files_of[name]), encoding="utf-8") as fixture:
            return json.load(fixture)
    return None


def team_a():
    return {"team_id": TEAM, "name": "주말 스터디", "role": "owner" if int(state["owner"]) else "member", "invite": {"code": CODE, "link": f"https://example.invalid/g/{CODE}"} if int(state["owner"]) else None,
            "pending_requests": 2 if int(state["owner"]) else 0, "visibility": "private", "join_policy": "open", "admin_managed": False,
            "member_count": 4, "weekly_goal_hours": 20, "prefs": {"show_work": True, "chat_muted": False}, "chat_unread": 1}


def open_work(source):
    state.update(working=iso(), work_id=int(state["work_id"]) + 1, work_from=source)


def session():
    return {"id": f"s{state['work_id']}", "started_at": state["working"], "ended_at": None, "origin": state["work_from"]}


def rpc(name, body):
    s = state
    if name == "client_release":
        return {"status": "ok", "platform": "ios", "min_build": 1, "latest_build": 1, "mode": "group",
                "features": {"social_login": s["social"] == "open", "groups_ui": True}}
    if name == "app_bootstrap":
        time.sleep(float(s["boot_delay"]))
        return {"status": "ok", "contract": 1, "mode": "group", "gate": "off",
                "features": {"groups_ui": True, "team_chat": True, "chat_reply": True, "chat_unsend": True, "global_rank": True, **({"team_photo": True} if int(s["extras"]) else {}), "social_login": s["social"] == "open"},
                "release": {"terms_version": "2026-12-01"},
                "me": {"display_name_pending": bool(int(s["new_user"])), "age_confirmed": True, "terms_version": "2026-12-01", **({"can_create_team": True} if int(s["extras"]) else {})},
                "limits": {"teams_max": 5}}
    if name == "register_device":
        return {"status": "ok", "device_id": "dev-1", "push_prefs": {}}
    if name == "team_mine":
        return {"status": "ok", "mode": "group", "teams": ([team()] if int(s["joined"]) or int(s["joined_b"]) else []) + made, "requests_out": []}
    if name == "team_preview":
        group, title = invited(body)
        if group == TEAM:   # 앞 링크의 답만 늦게 — 새 링크의 화면을 덮는지 본다
            time.sleep(float(s["preview_delay"]))
        return {"status": "ok", "team": {"id": group, "name": title, "member_count": 4, "weekly_goal_hours": 20, "join_policy": "open",
                                         "visibility": "private", "is_member": bool(int(s["joined"]))}}
    if name == "team_join":
        group, _ = invited(body)
        s["joined" if group == TEAM else "joined_b"] = 1
        return {"status": "ok", "team_id": group}
    if name == "my_account":
        return {"status": "ok", "user_id": ME, "providers": s["providers"].split(",")}
    if name == "delete_my_account":
        s["deleted"] = 1
        return {"status": "ok"}
    if name == "team_status_board":
        me = {"visible": True, "is_working": bool(s["working"]), "today_seconds": 600, "week_seconds": 7200}
        if s["working"]:
            me["working_since"] = s["working"]
        return {"status": "ok", "now": iso(), "team": {"team_id": team()["team_id"], "name": team()["name"], "weekly_goal_hours": 20, "member_count": 4, "my_role": "member"},
                "members": [{"user_id": ME, "display_name": "다나", "role": "member", "work": me},
                            {"user_id": PEER, "display_name": "민준", "role": "owner", "work": {"visible": True, "is_working": True, "working_since": iso(-45), "today_seconds": 2700}}]}
    if name == "team_chat_unread":
        items = [{"team_id": TEAM, "unread": 1, "last": {"message_id": 9, "from_display_name": "민준", "preview": "오늘 일곱 시에 봐요", "created_at": iso(-1)}}]
        return {"status": "ok", "items": items if int(s["joined"]) else []}
    if name == "team_chat_page":
        return {"status": "ok", "items": [room_row(m) for m in room]}
    if name in ("message_history_with_reads", "message_history", "message_history_with_pokes"):
        return [direct_row(m) for m in direct]
    if name == "message_page":
        return [direct_row(m) for m in reversed(direct)] if not body.get("p_before_id") else []
    if name == "message_threads":
        last = direct[-1]
        return [{"peer_user_id": PEER, "peer_display_name": "민준", "peer_avatar_url": None, "last_message_id": last["id"], "last_body": last["body"],
                 "last_has_photo": False, "last_is_mine": last["mine"], "last_epoch_ms": last["at"] * 1000, "unread": 0, "can_send": True,
                 "from_deleted": False, "peer_deleted": False}]
    if name == "message_unread_summary":
        return {"status": "ok", "total": 0, "peers": []}
    if name in ("mark_messages_read", "mark_conversation_read"):
        return {"status": "ok", "advanced": True, "unread": 0}
    if name == "team_chat_mark_read":
        return {"status": "ok"}
    if name == "app_user_directory":
        return [{"user_id": PEER, "display_name": "민준", "avatar_url": None, "is_working": True, "can_receive_message": True, "center": None}]
    if name == "team_person_ranking":
        rows = [{"person": {"user_id": PEER, "display_name": "민준"}, "week_seconds": 93600, "rank": 1},
                {"person": {"user_id": ME, "display_name": "다나"}, "week_seconds": 7200, "rank": 2}]
        if s["ranks"] == "many":   # 100위가 넘는 그룹
            rows = [{"person": {"user_id": f"u-{i}", "display_name": f"사람{i}"}, "week_seconds": 400000 - i * 1800, "rank": i} for i in range(1, 121)]
        return {"status": "ok", "rows": [] if s["ranks"] == "empty" else rows}
    if name == "team_league":
        rows = [{"team_id": TEAM, "name": "주말 스터디", "visible_members": 4, "avg_seconds": 25200, "is_mine": True, "rank": 1}]
        return {"status": "ok", "min_visible": 3, "rows": [] if s["ranks"] == "empty" else rows}
    if name == "minigame_board":
        return [{"user_id": PEER, "display_name": "민준", "avatar_url": None, "best_score": 48, "best_at": iso(-30), "plays": 3},
                {"user_id": ME, "display_name": "다나", "avatar_url": None, "best_score": 31, "best_at": iso(-20), "plays": 2}]
    if name == "minigame_yesterday_winner":
        return []
    if name == "check_display_name":
        return {"status": "ok"}
    if name == "complete_profile":
        s["new_user"] = 0
        return {"status": "ok", "display_name": body.get("p_display_name", "다나")}
    if name == "my_work_state":
        opened = {**session(), "source": s["work_from"]} if s["working"] else None
        return {"status": "ok", "open_session": opened, "today_seconds": 600, "week_seconds": 7200,
                "presence": "working" if s["working"] else "off_work", "stale": False}
    if name == "work_phone_start":
        if s["working"]:
            return {"status": "already_working", "session": session(), "server_now": iso()}
        open_work("phone")
        return {"status": "ok", "session": session(), "server_now": iso(), "check_after_seconds": 9000, "grace_seconds": 600}
    if name == "work_phone_touch":
        if not s["working"]:
            return {"status": "not_working", "last": None, "server_now": iso()}
        return {"status": "ok", "session": session(), "server_now": iso(), "check_after_seconds": 9000, "grace_seconds": 600}
    if name == "work_phone_stop":   # 운영 `work_phone_stop` 과 같은 순서: 근무 없음 → 번호가 다르면 닫지 않음 → 닫음
        asked = body.get("p_session_id")
        s["work_stops"] = f"{s['work_stops']},{asked}".strip(",")
        if not s["working"]:
            return {"status": "not_working", "server_now": iso()}
        current = session()
        if asked is not None and asked != current["id"]:
            return {"status": "mismatch", "session": current, "server_now": iso()}
        s["working"] = 0
        return {"status": "ok", "session": {**current, "ended_at": iso()}, "server_now": iso(), "wallet": None}
    return None


INVITE_PAGE = """<!doctype html><html lang=ko><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<body style="font:17px -apple-system;padding:80px 24px;text-align:center"><h2>주말 스터디</h2><p>그룹 초대가 왔어요</p>
<p style="margin-top:48px"><a href="aingcheck://g/%s" style="background:#6A4FC8;color:#fff;padding:18px 32px;border-radius:14px;text-decoration:none">앱에서 열기</a></p></body></html>""" % CODE


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def reply(self, value, status=200, content="application/json", headers=()):
        data = value if isinstance(value, bytes) else json.dumps(value, ensure_ascii=False).encode()
        self.send_response(status)
        for key, val in [("Content-Type", content + "; charset=utf-8"), ("Content-Length", str(len(data))), *headers]:
            self.send_header(key, val)
        self.end_headers()
        self.wfile.write(data)

    def handle_any(self):
        url = urlparse(self.path)
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length) if length else b""
        path, query = url.path, {k: v[-1] for k, v in parse_qs(url.query).items()}
        if path.startswith("/control/"):
            return self.control(path[9:], query)
        if path in (f"/g/{CODE}", f"/g/{CODE_B}"):
            return self.reply(INVITE_PAGE.replace(CODE, path[3:]).replace("주말 스터디", "주말 스터디" if path[3:] == CODE else "아침 운동").encode(), content="text/html")
        name = path.rsplit("/", 1)[-1]
        with lock:
            counts[name] = counts.get(name, 0) + 1
            with open(LOG, "a") as log:
                log.write(f"{datetime.now():%H:%M:%S} {self.command} {path}{' (끊김)' if int(state['down']) else ''}\n")
        if int(state["down"]):   # 인터넷 없음 흉내 — 답 없이 끊는다
            self.close_connection = True
            self.connection.close()
            return None
        if path == "/auth/v1/authorize":
            return self.reply(b"", 302, "text/html", [("Location", query["redirect_to"] + "?code=local-code")])
        if path == "/auth/v1/token":
            if int(state["revoked"]) and query.get("grant_type") == "refresh_token":
                return self.reply({"error": "invalid_grant", "error_description": "Invalid Refresh Token: Already Used"}, 400)
            if query.get("grant_type") == "password" and state["login"] != "ok":
                return self.reply({"code": 400, "error_code": "invalid_credentials", "msg": "Invalid login credentials"} if state["login"] == "wrong"
                                  else {"code": 400, "error_code": "email_not_confirmed", "msg": "Email not confirmed"}, 400)
            if query.get("grant_type") == "password":   # 이메일로 들어온 사람 · 계정 삭제의 본인 확인
                try:
                    state["checked"] = json.loads(raw or b"{}").get("email", "")
                except ValueError:
                    pass
            return self.reply({"access_token": jwt(), "refresh_token": f"r-{time.time_ns()}", "user": {"id": ME}})
        if path == "/auth/v1/logout":
            return self.reply({})
        if int(state["revoked"]) and name != "client_release" and self.headers.get("Authorization", "") != "Bearer local-test":
            return self.reply({"code": "PGRST301", "message": "JWT expired"}, 401)
        if path.startswith("/storage/v1/object/"):   # 그룹 사진 올리기 · 받기
            key = path.rsplit("/", 1)[-1]
            if self.command == "POST" and raw[:2] == b"\xff\xd8":
                files[key] = raw
                return self.reply({"Key": key})
            return self.reply(files[key], content="image/jpeg") if key in files else self.reply({"error": "not_found"}, 404)
        if path == "/rest/v1/memberships":   # 켠 뒤 서버는 옛 소속 읽기를 늘 거절한다
            return self.reply({"code": "42501", "message": "permission denied for table teams"}, 403)
        if path == "/rest/v1/work_sessions":   # 끝난 근무 며칠(기록 잔디) — 지금 근무는 my_work_state 가 따로 말한다
            days = [] if "is.null" in query.get("ended_at", "") else [(1, 180), (2, 300), (3, 90), (6, 240), (9, 420), (15, 200)]
            return self.reply([{"id": f"s-{d}", "user_id": ME, "started_at": iso(-d * 1440 - m), "ended_at": iso(-d * 1440), "duration_seconds": m * 60} for d, m in days])
        if path == "/rest/v1/token_usage_device_daily":
            return self.reply([])
        if path == "/rest/v1/profiles":
            return self.reply([{"minigame_public": True, "center": None, "status_message": None, "token_usage_public": True, "token_usage_collect": True,
                                "focus_mode": False, "display_name_changed_at": None, "display_name": "다나"}])
        if path.startswith("/rest/v1/rpc/"):
            try:
                body = json.loads(raw or b"{}")
            except ValueError:
                body = {}
            if name in ("send_message", "team_chat_send"):
                answer = store("direct" if name == "send_message" else "room", body)
                if answer is None:
                    self.close_connection = True
                    self.connection.close()
                    return None
                return self.reply(answer)
            if name in ("team_person_ranking", "team_league"):
                if state["ranks"] == "slow":
                    time.sleep(6)
                if state["ranks"] == "down":
                    return self.reply({"message": "down"}, 500)
            answer = (extra(name, body) if int(state["extras"]) else None)
            if answer is None:
                answer = rpc(name, body)
            if answer is not None:
                return self.reply(answer)
        return self.reply({"code": "PGRST202", "message": f"Could not find the function public.{name}"}, 404)

    def control(self, verb, query):
        if verb == "reset":
            state.update(DEFAULTS)
            counts.clear()
            seed()
        elif verb == "set":
            state.update({k: v for k, v in query.items() if k in DEFAULTS})
        elif verb == "mac_work":   # 맥에서 (지금 근무를 끝내고) 새 근무를 연다
            open_work("mac")
        elif verb == "count":
            return self.reply({"count": counts.get(query["name"], 0)})
        elif verb == "stored":
            pick = lambda box: [m for m in box if m["mine"]]
            return self.reply({"groups": [t["name"] for t in made], "photos": sum(1 for t in made if t["photo_path"]), "direct": [m["body"] for m in pick(direct)], "room": [m["body"] for m in pick(room)],
                               "mentions": [m["mentions"] for m in pick(room)], "replies": [m["reply"] for m in pick(room)]})
        elif verb == "ui":
            for option, value in query.items():
                if option in ("appearance", "content_size") and value.replace("-", "").isalpha():
                    subprocess.run(["xcrun", "simctl", "ui", UDID, option, value], capture_output=True, timeout=30)
        elif verb == "push":
            payload = {"aps": {"alert": {"title": "주말 스터디", "body": "민준: 오늘 일곱 시에 봐요"}, "category": "TEAM_CHAT", "thread-id": f"team_chat:{TEAM}"},
                       "type": "team_chat", "team_id": TEAM, "team_name": "주말 스터디", "message_id": 9, "from_display_name": "민준", "preview": "오늘 일곱 시에 봐요"}
            done = subprocess.run(["xcrun", "simctl", "push", UDID, "com.yehsung.aingcheck", "-"], input=json.dumps(payload).encode(), capture_output=True, timeout=30)
            return self.reply({"ok": done.returncode == 0, "error": done.stderr.decode()[-200:]})
        return self.reply({k: str(v) for k, v in state.items()})

    do_GET = do_POST = do_PATCH = do_PUT = do_DELETE = do_HEAD = handle_any


ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
