"""클라우드 맥 '맥 화면 써 보기'의 가짜 서버(시험용 이름 · 숫자만 · 이 기계 안에서만 · 비밀값 없음).
앱(출시와 같은 빌드)이 로그인하고 화면마다 묻는 것에 답한다. 누른 결과(근무 시작 · 종료 · 미션 받기 · 글 보내기 · 목표)가 다음 답에 남는다.
연결을 받는 법(TLS · 프록시 · 두 주소)은 qa/mac-login/fake_auth.py 와 같다. 모르는 요청은 400 으로 답하고 기록에 unknown 으로 남긴다.
사용: python3 -I fake_server.py <cert.pem> <key.pem> <기록 파일> [포트=443]   |   python3 -I fake_server.py --plain <포트> <기록 파일>(로컬 시험)"""
import base64, datetime as dt, http.server, json, os, socket, ssl, sys, threading, time, urllib.parse, uuid

HOST = "xfnhfjvubetkdnfkfljg.supabase.co"
KST = dt.timezone(dt.timedelta(hours=9))
ME = "00000000-0000-0000-0000-0000000000aa"
A, B, C = ("a0000000-0000-0000-0000-00000000000a", "b0000000-0000-0000-0000-00000000000b", "c0000000-0000-0000-0000-00000000000c")
H = 3600
PEOPLE = [(ME, "아잉이", "aing"), *[(f"00000000-0000-0000-0000-0000000000d{i}", n, c) for i, (n, c) in enumerate([
    ("여우", "fox"), ("강아지", "shiba"), ("지어낸이름아홉글자", "robot"), ("다람쥐", "squirrel"), ("유령", "ghost"), ("해파리", "jellyfish"), ("루비", "aing")], 1)]]
NAME = {p[0]: p[1] for p in PEOPLE}
CHARACTER = {p[0]: p[2] for p in PEOPLE}
START = time.time()
lock = threading.RLock()
S = {"session": None, "closed": 2.6 * H, "week": 15.9 * H, "goal": 40, "ruby": 1240, "ultra": 3, "claimed": set(), "ach": set(),
     "messages": {}, "chat": [], "todo": [], "prefs": {}, "names": {}, "feedback": [], "chat_read": False, "focus": False, "status": None,
     "rank": {"token": {"group": True, "global": True}, "minigame": {"group": True, "global": True}, "duel": {"group": True, "global": True}},
     "made": None, "files": {}, "you": set(), "avatar": None, "work_log": [],
     "char": "aing", "owned": {"squirrel", "fox"}, "skins": {"classic"}, "qa": set(), "keys": {}}


def iso(t): return dt.datetime.fromtimestamp(t, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f+00:00")
def day(t=None): return dt.datetime.fromtimestamp(t or time.time(), KST).strftime("%Y-%m-%d")
def midnight(): return dt.datetime.now(KST).replace(hour=0, minute=0, second=0, microsecond=0).timestamp()
def monday(back=0):
    d = dt.datetime.now(KST).date(); return (d - dt.timedelta(days=d.weekday() + 7 * back)).isoformat()
def open_seconds(): return time.time() - S["session"]["start"] if S["session"] else 0
def person(uid): return {"user_id": uid, "display_name": NAME.get(uid, "아잉"), "avatar_url": None, "character": CHARACTER.get(uid, "aing"),
                         "status_message": None, "focus_mode": False, "center": None, "badge": None}


ON = {1: (2.75, 31), 2: (4.33, 22.5), 3: (0.97, 18.4), 4: (1.2, 12), 5: (0.6, 36)}


def board(team):
    rows = []; made = S["made"] if S["made"] and S["made"]["id"] == team else None
    for i, (uid, name, _) in enumerate(PEOPLE):
        if made and i: continue
        if team == B and i not in (0, 3, 5): continue
        role = ("owner" if team == A or made else "member") if i == 0 else ("owner" if team == B and i == 3 else "member")
        if i == 0:
            work = {"visible": True, "is_working": bool(S["session"]), "working_since": iso(S["session"]["start"]) if S["session"] else None,
                    "today_seconds": int(S["closed"] + open_seconds()), "week_seconds": int(S["week"] + open_seconds()), "stale": False}
        elif i in ON:
            cur, week = ON[i]
            work = {"visible": True, "is_working": True, "working_since": iso(START - cur * H), "today_seconds": int(cur * H + time.time() - START),
                    "week_seconds": int(week * H + time.time() - START), "stale": False}
        elif i == 6:
            work = {"visible": True, "is_working": False, "working_since": None, "today_seconds": 0, "week_seconds": 26 * H, "stale": False}
        else:
            work = {"visible": False, "is_working": None, "working_since": None, "today_seconds": None, "week_seconds": None, "stale": None}
        rows.append({**person(uid), "role": role, "work": work})
    return {"status": "ok", "team": {"team_id": team, "name": made["name"] if made else "시험모임" if team == A else "새벽 러너스",
                                     "weekly_goal_hours": made["goal"] if made else S["goal"] if team == A else 30, "photo_path": made["photo"] if made else None,
                                     "member_count": len(rows), "my_role": "owner" if team == A or made else "member"},
            "week_start": monday(), "now": iso(time.time()), "members": rows}


def teams():
    def row(tid, name, role, count, goal, code):
        prefs = {"show_work": True, "notify_muted": False, "chat_muted": False, "celebrate": True, **S["prefs"].get(tid, {})}
        return {"team_id": tid, "name": name, "role": role, "visibility": "public", "join_policy": "open", "admin_managed": False, "member_count": count,
                "member_cap": 50, "weekly_goal_hours": goal, "joined_at": "2026-11-20T00:00:00+00:00", "prefs": prefs,
                "invite": {"code": code, "expires_at": None, "max_uses": None, "uses": 0, "link": f"https://aing-check.com/g/{code}"} if code else None,
                "pending_requests": 2 if tid == A and "requests" in S["qa"] else 0, "chat_unread": 0, "invite_by_members": False,
                "name_hidden": tid == A and "hidden" in S["qa"]}
    rows = [row(A, "시험모임", "owner", 8, S["goal"], "TEST42"), row(B, "새벽 러너스", "member", 3, 30, None)]
    if "removed" in S["qa"]: rows = rows[:1]
    if S["made"]: m = S["made"]; rows.append({**row(m["id"], m["name"], "owner", 1, m["goal"], "WALK77"), "photo_path": m["photo"]})
    return {"status": "ok", "mode": "group", "teams": rows, "requests_out": []}


def team_create(b):
    S["made"] = {"id": str(uuid.uuid4()), "name": b["p_name"], "goal": b.get("p_weekly_goal_hours") or 60, "photo": None}
    return {"status": "ok", "team_id": S["made"]["id"], "invite_code": "WALK77", "link": "https://aing-check.com/g/WALK77"}
def photo_begin(b):
    if not S["made"] or b["p_team_id"] != S["made"]["id"]: return {"status": "forbidden", "reason": "role"}
    return {"status": "ok", "path": str(uuid.uuid4()) + ".jpg", "expires_at": iso(time.time() + H)}
def set_photo(b):
    if not S["files"].get(b["p_path"], b"").startswith(b"\xff\xd8"): return {"status": "invalid_photo", "reason": "missing"}
    S["made"]["photo"] = b["p_path"]; return {"status": "ok", "team": teams()["teams"][-1]}


def requests(_):
    if "requests" not in S["qa"]: return {"status": "ok", "items": []}
    return {"status": "ok", "items": [{"request_id": f"e0000000-0000-0000-0000-00000000000{i}", "person": {**person(PEOPLE[i][0]), "display_name": n}, "created_at": iso(time.time() - ago)}
                                      for i, (n, ago) in enumerate([("민지", 2 * H), ("준호", 300)], 6)]}


def notices(_):
    if "notice" not in S["qa"]: return {"status": "ok", "items": []}
    return {"status": "ok", "items": [{"v": 1, "id": "qa-group", "title": "시험모임 그룹 안내", "body": "이번 주 금요일은 센터가 저녁 8시에 닫아요.", "link_url": None, "link_label": None, "team_ids": [A]}]}


def opened():
    s = S["session"]; return {"id": s["id"], "started_at": iso(s["start"]), "source": "mac"} if s else None


def away():
    s = S["session"]
    return {"status": "ok", "server_now": iso(time.time()), "close_threshold_seconds": 3600, "backstop_seconds": 7200, "freeze_seconds": 600,
            "open_session": {"id": s["id"], "team_id": None, "started_at": iso(s["start"]), "last_input_at": iso(time.time()), "close_eligible": False,
                             "close_due_at": None} if s else None}


def tick(b):
    s = S["session"]
    out = {"v": 2, "status": "ok", "now": iso(time.time()), "heartbeat": {"mode": "written" if b.get("p_heartbeat") else "none"},
           "me": {"status": "working" if s else "off_work", "active_session_id": s["id"] if s else None, "last_seen_at": iso(time.time()),
                  "open_session": opened(), "devices": [], "today_seconds": int(S["closed"] + open_seconds()),
                  "week_seconds": int(S["week"] + open_seconds()), "week_start": monday()},
           "board": board(b["p_view_team_id"]) if b.get("p_view_team_id") else None, "away": away()}
    if b.get("p_include_meta"): out["teams"] = teams()
    return out


DAILY = [("daily_timing_bar", "timing_bar", "타이밍 바 한 판 하기", True), ("daily_flappy", "flappy", "플래피 아잉 한 판 하기", True),
         ("daily_tetris", "tetris", "테트리스 한 판 하기", False), ("daily_gomoku", "gomoku", "1:1 오목 한 판 두기", True),
         ("daily_chess", "chess", "1:1 체스 한 판 두기", False)]
ACH = [("todo3", "todo", 1, "할 일 3개 이상 등록하기", 20, 3, 3), ("minigame3", "minigame", 1, "미니게임 3종 한 판씩 해보기", 10, 3, 2),
       ("poke50", "poke", 2, "콕 찌르기 50회", 20, 50, 23), ("streak14", "streak", 1, "14일 연속 근무", 30, 14, 9)]


def achievements(now_claimed=()):
    ms = int(time.time() * 1000)
    if "daily_flappy" not in S["claimed"]: S["claimed"].add("daily_flappy")
    daily = [{"key": k, "game": g, "title": t, "detail": "", "reward": 5, "target": 1, "progress": int(a), "achieved": a, "claimed": k in S["claimed"],
              "claimed_at_ms": ms if k in S["claimed"] else None, "sort": 10 * i} for i, (k, g, t, a) in enumerate(DAILY, 1)]
    ach = [{"key": k, "series": s, "tier": n, "title": t, "detail": "", "reward": r, "target": g, "progress": p, "achieved": p >= g, "claimed": k in S["ach"],
            "achieved_at_ms": ms - 60000 if p >= g else None, "claimed_at_ms": ms if k in S["ach"] else None, "sort": 10 * i}
           for i, (k, s, n, t, r, g, p) in enumerate(ACH, 1)]
    def ready(rows): return [m for m in rows if m["achieved"] and not m["claimed"]]
    out = {"status": "ok", "launch_at_ms": ms - 3600000, "missions": ach, "claimable_count": len(ready(ach)), "claimable_ruby": sum(m["reward"] for m in ready(ach)),
           "server_now_ms": ms, "ruby_balance": S["ruby"],
           "daily": {"kst_day": day(), "reset_at_ms": int((midnight() + 86400) * 1000), "missions": daily, "claimable_count": len(ready(daily)),
                     "claimable_ruby": sum(m["reward"] for m in ready(daily))}}
    if now_claimed: out["claimed_now"] = [{"key": m["key"], "title": m["title"], "reward": m["reward"]} for m in daily + ach if m["key"] in now_claimed]
    return out


def claim(b, key="claimed"):
    k = b.get("p_key"); now = achievements(); rows = now["daily"]["missions"] if key == "claimed" else now["missions"]
    got = [m for m in rows if m["achieved"] and not m["claimed"] and k in (None, m["key"])]
    for m in got: S[key].add(m["key"]); S["ruby"] += m["reward"]
    return achievements([m["key"] for m in got])


def weekly(claimed=()):
    return {"week_start": monday(), "next_week_start": monday(-1), "worked_seconds": int(S["week"] + open_seconds()),
            "tiers": [{"hours": h, "ruby": r, "claimed": False} for h, r in ((20, 20), (40, 50), (60, 200))], "granted_now": [],
            "ruby_balance": S["ruby"], "server_now_ms": int(time.time() * 1000)}


def wallet():
    w = int(S["closed"])
    return {"status": "ok", "balance": S["ultra"], "balance_cap": 99, "daily_floor": 1, "day": day(), "floor_applied": False, "ruby_balance": S["ruby"],
            "missions": [{"key": "work3h", "kst_day": day(), "target_seconds": 10800, "progress_seconds": int(w % 10800), "claimed": False, "granted_now": False,
                          "capped": False, "laps_settled": 0, "laps_granted": 0, "worked_seconds": w}],
            **({"unlimited": True} if "admin" in S["qa"] else {}), "worked_seconds_closed": w, "worked_seconds_open": int(open_seconds()), "streak_days": 9, "streak_includes_today": True, "measured_at": int(time.time())}


SHOP = [("fox", 60), ("squirrel", 60), ("shiba", 100), ("ghost", 100), ("jellyfish", 140), ("robot", 200)]


def shop():
    return {"ruby_balance": S["ruby"], "ultra_balance": S["ultra"], "ultra_price": 5, "ultra_buy_max": 20,
            "characters": [{"id": i, "price": p, "owned": i in S["owned"], "gacha_only": False} for i, p in SHOP]
            + [{"id": "aing_gold", "price": 1000, "owned": False, "gacha_only": True}],
            "gacha": {"price": 50, "shards": 3, "odds": [{"character_id": c, "percent": p} for c, p in
                      (("aing_gold", 5), ("fox", 24), ("squirrel", 24), ("shiba", 14), ("ghost", 14), ("jellyfish", 11), ("robot", 8))],
                      "shard_costs": {"aing_gold": 20, "fox": 2, "squirrel": 2, "shiba": 4, "ghost": 4, "jellyfish": 5, "robot": 8}}}


TOKENS = [42_000_000_000, 52_000_000_000, 18_000_000_000, 9_000_000_000, 4_000_000_000, 640_000_000, 89_000, 0]


def token_board(b):
    return [{"user_id": u, "display_name": S["names"].get(u, n), "avatar_url": None, "claude_input": t * 9 // 10, "claude_output": 0, "claude_cache_read": 0,
             "claude_cache_creation": 0, "codex_input": t - t * 9 // 10, "codex_output": 0, "total": t, "today_total": t // 31, "today_date": day(),
             "codex_cache_read": 0, "codex_account_month": None, "codex_effective": t - t * 9 // 10, "center": None} for (u, n, _), t in zip(PEOPLE, TOKENS)]


def talk(peer):
    if peer not in S["messages"]:
        base = START - 1800
        lines = [("오늘 센터 와요?", False), ("네 두 시쯤 가요", True), ("그럼 저녁 같이 먹어요", False)] if peer == PEOPLE[1][0] else []
        S["messages"][peer] = [{"id": str(uuid.uuid4()), "body": t, "mine": m, "at": base + 240 * i} for i, (t, m) in enumerate(lines)]
    return S["messages"][peer]


def message_rows(peer, page):
    out = []
    for m in talk(peer):
        row = {"id": m["id"], "from_user": ME if m["mine"] else peer, "to_user": peer if m["mine"] else ME, "body": m["body"], "is_mine": m["mine"],
               "read_by_peer": True, "can_send": True, **photo_row(m)}
        if page: row |= {"caption": None, "is_megaphone": False, "created_epoch_ms": int(m["at"] * 1000), "created_epoch_us": int(m["at"] * 1e6), "unread_for_me": False}
        else: row |= {"created_at": iso(m["at"]), "created_epoch": int(m["at"]), "peer_user_id": peer, "peer_display_name": NAME.get(peer), "unread": False, "kind": "message"}
        out.append(row)
    return out[::-1]


def every_message():
    talk(PEOPLE[1][0]); rows = [r for p in list(S["messages"]) for r in message_rows(p, False)]
    return sorted(rows, key=lambda r: -r["created_epoch"])


def send(b, photo=False):
    same = next((m for m in talk(b["p_to"]) if m["id"] == b.get("p_client_message_id")), None)
    if same: return {"status": "ok", "duplicate": True, "message_id": same["id"], "id": same["id"], "created_at": iso(same["at"]), "created_epoch_ms": int(same["at"] * 1000)}
    m = {"id": b.get("p_client_message_id") or str(uuid.uuid4()), "body": b.get("p_body") or "", "mine": True, "at": time.time()}
    talk(b["p_to"]).append(m)
    return {"status": "ok", "message_id": m["id"], "id": m["id"], "created_at": iso(m["at"]), "created_epoch_ms": int(m["at"] * 1000)}


def chat_page(b):
    if not S["chat"]:
        base = START - 3600
        for i, (w, t) in enumerate([(1, "오늘 다들 몇 시에 시작해요?"), (1, "저는 10시부터 하려고요"), (0, "저도 지금 시작해요!"), (4, "점심 같이 드실 분 있어요?"),
                                    (3, "저요! 열두 시 반에 일 층에서 봐요"), (5, "저는 오늘 집에서 해요"), (2, "내일은 회의가 있어서 조금 늦어요"), (1, "네 알겠어요")]):
            S["chat"].append({"message_id": 101 + i, "from": person(PEOPLE[w][0]), "from_deleted": False, "body": t, "photo": None,
                              "created_at": iso(base + 300 * i), "hidden": False})
    rows = S["chat"] if b.get("p_team_id", A) == A else []
    if b.get("p_team_id") == B and "removed" in S["qa"]: return {"status": "not_member"}
    return {"status": "ok", "items": rows[::-1] if not b.get("p_before") else [], "next": None}


def chat_send(b):
    if b.get("p_team_id") == B and "removed" in S["qa"]: return {"status": "not_member"}
    chat_page({}); key = b.get("p_client_message_id"); same = S["keys"].get(key)
    if same: return {"status": "ok", "duplicate": True, "message_id": same["message_id"], "created_at": same["created_at"], "created_epoch_ms": int(time.time() * 1000)}
    m = {"message_id": S["chat"][-1]["message_id"] + 1, "from": person(ME), "from_deleted": False, "body": b.get("p_body") or b.get("p_text"),
                        "photo": None, "created_at": iso(time.time()), "hidden": False}
    S["chat"].append(m); S["keys"][key] = m
    return {"status": "ok", "message_id": m["message_id"], "created_at": m["created_at"], "created_epoch_ms": int(time.time() * 1000)}


def chat_unread(_):
    return {"status": "ok", "quiet_hours": False, "items": [{"team_id": A, "unread": 0 if S["chat_read"] else 3, "muted": False, "mentions_unread": 0, "last": {
        "message_id": 108, "from_display_name": "여우", "preview": "네 알겠어요", "created_at": iso(START - 1500), "from_user_id": PEOPLE[1][0], "mine": False}},
        {"team_id": B, "unread": 0, "muted": False, "mentions_unread": 0, "last": None}]}


def league(b):
    rows = [(B, "새벽 러너스", 12, 30), (A, "시험모임", 8, 24.75), (C, "지어낸 모임", 4, 15.25)]
    return {"status": "ok", "week_start": monday(b.get("p_week_offset") or 0), "min_visible": 1, "rows": [
        {"team_id": t, "name": n, "visible_members": c, "avg_seconds": int(a * H), "total_seconds": int(a * H * c), "working_count": 3, "weekly_goal_hours": 40,
         "is_mine": t != C, "rank": i, "photo_path": None, "name_hidden": False} for i, (t, n, c, a) in enumerate(rows, 1)]}


def ledger(b):
    kinds = [(5, "daily_mission", "타이밍 바 한 판 하기"), (-50, "gacha", "캐릭터 뽑기"), (3, "work3h", "근무 3시간"), (20, "weekly", "이번 주 20시간")] * 4
    bal, out = S["ruby"], []
    for i, (d, k, l) in enumerate(kinds):
        at = time.time() - 7000 * (i + 1); out.append({"id": 900 - i, "at": iso(at), "kst_day": day(at), "delta": d, "balance_after": bal, "kind": k, "label": l}); bal -= d
    return {"status": "ok", "balance": S["ruby"], "items": out if not b.get("p_before_id") else [], "next_before_id": None}


def account(_=None):
    return {"status": "ok", "user_id": ME, "display_name": NAME[ME], "display_name_pending": False, "providers": ["google"] if "social" in S["qa"] else ["email"], "created_at": "2026-09-01T00:00:00+00:00",
            "age_confirmed": True, "can_create_team": True, "suspended": None, "is_admin": False, "rank": S["rank"], "terms_version": "2026-12-19"}


def set_rank(b):
    S["rank"][b["p_board"]] = {**S["rank"][b["p_board"]], b.get("p_scope", "global"): b.get("p_on", b.get("p_visible", True))}
    return {"status": "ok", "rank": S["rank"]}


def goal(b): S["goal"] = b.get("p_hours") or b.get("p_weekly_goal_hours") or S["goal"]; return [{"weekly_goal_hours": S["goal"]}]
def update_team(b):
    g = (b.get("p_patch") or {}).get("weekly_goal_hours")
    if g: S["goal"] = g
    return {"status": "ok", "team": teams()["teams"][0]}
def prefs(b): S["prefs"].setdefault(b.get("p_team_id"), {}).update({k: v for k, v in (b.get("p_patch") or b.get("p_prefs") or {}).items()}); return {
    "status": "ok", "prefs": {"show_work": True, "notify_muted": False, "chat_muted": False, "celebrate": True, **S["prefs"][b.get("p_team_id")]}}
def buy(b):
    price = dict(SHOP).get(b.get("p_id"), 0); S["owned"].add(b.get("p_id")); S["ruby"] -= price; return {"status": "ok", "ruby_balance": S["ruby"], "owned": True}
def buy_ultra(b): n = b.get("p_count") or b.get("p_qty") or 1; S["ultra"] += n; S["ruby"] -= 5 * n; return {"status": "ok", "ruby_balance": S["ruby"], "ultra_balance": S["ultra"], "bought": n}
def set_name(b): NAME[ME] = b.get("p_name") or b.get("p_display_name") or NAME[ME]; return {"status": "ok", "display_name": NAME[ME]}
def set_status(b): S["status"] = b.get("p_message") or b.get("p_status") or b.get("p_text"); return {"status": "ok", "status_message": S["status"]}
def set_char(b): S["char"] = b.get("p_id") or b.get("p_character"); CHARACTER[ME] = S["char"]; return {"status": "ok", "character": S["char"]}
def ok(_=None): return {"status": "ok"}
def todo(b): return {"status": "ok", "items": b.get("p_items") or [], "watermark_ms": int(time.time() * 1000), "rejected": [], "full": False, "max": 200}


FOX, SHIBA = PEOPLE[1][0], PEOPLE[2][0]
ROOM, MATCH = "7a000000-0000-4000-8000-000000000071", "7b000000-0000-4000-8000-000000000072"
S |= {"collect": True, "inbox": [], "blocked": [], "chess_at": 0}
SECRET = "비밀이야기"


def arrive(n):
    for i in range(n):
        m = {"id": str(uuid.uuid4()), "body": f"{SECRET} {len(talk(FOX))}", "mine": False, "at": time.time() + i * 0.01}
        talk(FOX).append(m)
        S["inbox"].append({"id": m["id"], "from_user": FOX, "from_display_name": "여우", "from_avatar_url": None, "created_epoch": int(m["at"]),
                           "kind": "message", "body": m["body"], "from_character": "fox"})


def take(_): rows, S["inbox"] = S["inbox"], []; return rows
def collect(b): S["collect"] = bool(b.get("p_on")); return {"status": "ok"}
def report(b): return {"status": "invalid"} if b.get("p_kind") == "duel_room" and "roomgone" in S["qa"] else {"status": "ok", "report_id": str(uuid.uuid4())}
def block(b): S["blocked"].append(b["p_user"]); return {"status": "ok"}
def blocks(_): return [{"user_id": u, "display_name": NAME.get(u), "avatar_url": None, "created_at": iso(time.time()), "created_epoch": int(time.time())} for u in S["blocked"]]


def rooms(b):
    now = int(time.time() * 1000)
    mine = [{"id": ROOM, "game": "chess", "stake": 5, "status": "open", "created_ms": now - 120000, "seen_ms": now, "expires_ms": now + 1500000, "match_id": None, "close_reason": None,
             "host": {"user_id": SHIBA, "display_name": NAME[SHIBA], "avatar_url": None, "character": "shiba"}}] if b.get("p_game") in (None, "chess") and SHIBA not in S["blocked"] else []
    return {"status": "ok", "server_now_ms": now, "stakes": [3, 5, 10], "rooms": mine, "my_room": None}


def chess_user(i): return {"center": None, "capable": True, "user_id": PEOPLE[i][0], "in_match": i == 1 and "chess" in S["qa"], "character": PEOPLE[i][2], "avatar_url": None,
                           "is_working": True, "display_name": PEOPLE[i][1]}
def chess_lobby(_):
    return {"status": "ok", "server_now_ms": int(time.time() * 1000), "stakes": [3, 5, 10], "initial_ms": 600000, "increment_ms": 3000, "grace_ms": 2000, "invite_ttl_seconds": 60,
            "ruby_balance": S["ruby"], "me": {"wins": 2, "losses": 1, "draws": 0, "ruby_balance": S["ruby"], "active_match_id": MATCH if "chess" in S["qa"] else None,
                                              "incoming_match_id": None, "outgoing_match_id": None}, "users": [chess_user(1), chess_user(4)], "matches": []}


def chess_state(_):
    """운영 서버가 낸 답을 녹화해 둔 것(chess_state.json)에서 사람 · 판 번호 · 시각만 바꾼다."""
    S["chess_at"] = S["chess_at"] or int(time.time() * 1000); at = S["chess_at"]
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "chess_state.json"), encoding="utf-8") as f: d = json.load(f)
    d.pop("state", None)
    d["match"] |= {"id": MATCH, "white": ME, "challenger": ME, "black": FOX, "opponent": FOX, "started_ms": at, "turn_started_ms": at, "deadline_ms": at + 600000, "invite_expires_ms": at}
    d["opponent"] |= {"user_id": FOX, "display_name": NAME[FOX], "character": "fox"}
    return d | {"ruby_balance": S["ruby"], "server_now_ms": int(time.time() * 1000)}


FIXTURES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Tests", "checkTests", "Fixtures")
GAMES = {
    "reversi": ("81", 4, "reversi-rpc/reversi_state__my_turn.json", "b0000000-0000-4000-8000-000000000002", "b0000000-0000-4000-8000-000000000001"),
    "alkkagi": ("82", 5, "alkkagi-rpc/alkkagi_state__aiming.json", "8b97c765-141d-4681-bb7f-2121db2356d8", "c34d2886-0936-4721-9845-44d49e993a7c"),
    "yut": ("83", 6, "yut-rpc/state_move_mine.json", "26111111-0000-4000-8000-0000000000a1", "3e111111-0000-4000-8000-0000000000b2"),
    "crossy_duel": ("84", 3, "crossy-duel-rpc/crossy_duel_state__finished_resign_win.json", "cc967f15-daa3-4f82-9285-5cd422a78aa0", "dfa8b1d4-02df-44ef-b40d-3d1d86f14fd1"),
    "tug": ("85", 5, "tug-rpc/report_finished.json", "00000000-0000-4000-8000-000000000001", "00000000-0000-4000-8000-000000000002"),
    "tetris": ("86", 7, None, None, None), "hill_duel": ("87", 6, None, None, None),
}
PLAYS = {}


def game_match(game): return "7c000000-0000-4000-8000-0000000000" + GAMES[game][0]
def game_on(game): return game_match(game) if "game-" + game in S["qa"] else None
def game_person(i): return {"id": PEOPLE[i][0], "display_name": PEOPLE[i][1], "avatar_url": None, "character": PEOPLE[i][2]}


def built(game, foe):
    """녹화가 없는 두 게임의 끝난 판(내가 이김)."""
    now = 1800000000000
    if game == "tetris":
        def side(who, **more): return {**who, "ready": True, "seq": 9, "board": None, "lines": 12, "garbage_sent": 4, "garbage_applied": 0, "pending": 0, "last_seen_ms": now, "topped_out": False, **more}
        return {"status": "ok", "state": {"match_id": "M", "status": "finished", "stake": 3, "seed": 4242, "server_now_ms": now, "accepted_at_ms": now - 65000, "start_at_ms": now - 60000,
                "ready_deadline_ms": now - 35000, "max_end_ms": now + 420000, "finished_at_ms": now, "me": side(game_person(0)), "opponent": side(foe, lines=5, topped_out=True),
                "result": "challenger_win", "winner": ME, "end_reason": "topout", "ruby_balance": 1240, "my_device": "this"}}
    def run(who, dist, goal): return {**who, "ready": True, "seq": 40, "dist_m": dist, "goal_at_ms": goal, "out_at_ms": None, "last_seen_ms": now}
    return {"status": "ok", "state": {"match_id": "M", "status": "finished", "stake": 3, "seed": 20261206, "terrain_version": 2, "physics_version": 2, "goal_m": 1000, "limit_s": 180,
            "server_now_ms": now, "accepted_at_ms": now - 95000, "ready_deadline_ms": now - 65000, "start_at_ms": now - 90000, "end_at_ms": now + 90000, "grace_end_ms": now + 93000,
            "finished_at_ms": now, "report_ms": 1000, "checkpoint_ms": 3000, "silence_ms": 15000, "countdown_ms": 3000, "frame_ms": 200, "me": run(game_person(0), 1000, now),
            "opponent": run(foe, 640, None), "result": "challenger_win", "winner": ME, "end_reason": "goal", "final": {"me_m": 1000, "opponent_m": 640},
            "my_device": "this", "frames": None, "ruby_balance": 1240}}


def recorded(game):
    if game in PLAYS: return PLAYS[game]
    _, i, path, me, foe = GAMES[game]
    if path:
        with open(os.path.join(FIXTURES, path), encoding="utf-8") as f: d = json.loads(f.read().replace(me, ME).replace(foe, PEOPLE[i][0]))
    else: d = built(game, game_person(i))
    state = d["state"]; old = [state.get("match_id"), state.get("id"), (state.get("match") or {}).get("id")]
    was = d.get("server_now_ms") or state["server_now_ms"]; shift = int(time.time() * 1000) - was

    def walk(v, key=""):
        if isinstance(v, dict):
            v = {k: walk(x, k) for k, x in v.items()}
            who = v.get("user_id") or (v.get("id") if "display_name" in v else None)
            if who in NAME and "display_name" in v:
                v["display_name"] = NAME[who]; v["avatar_url"] = None
                v["character_id" if "character_id" in v else "character"] = CHARACTER[who]
            return v
        if isinstance(v, list): return [walk(x) for x in v]
        if key.endswith("_ms") and isinstance(v, (int, float)) and v > 1e12: return int(v + shift) + (600000 if key in ("deadline_ms", "due_at_ms") else 0)
        if isinstance(v, str) and v in old: return game_match(game)
        return v
    PLAYS[game] = walk(d); return PLAYS[game]


def game_state(game):
    def answer(b):
        if not game_on(game): return {"status": "not_found"}
        d = json.loads(json.dumps(recorded(game))); now = int(time.time() * 1000)
        if "server_now_ms" in d: d["server_now_ms"] = now
        if "server_now_ms" in d["state"]: d["state"]["server_now_ms"] = now
        if "ruby_balance" in d["state"]: d["state"]["ruby_balance"] = S["ruby"]
        return d
    return answer


def game_lobby(game):
    def answer(b):
        now = int(time.time() * 1000); on = game_on(game); foes = [] if b.get("p_users") is False else [GAMES[game][1]]
        d = {"status": "ok", "server_now_ms": now, "stakes": [3, 5, 10], "matches": [], "ruby_balance": S["ruby"],
             "users": [{**game_person(i), "is_working": True, "in_match": bool(on), "capable": True, "focus_mode": False} for i in foes]}
        if game == "alkkagi":
            who = lambda i: {"id": PEOPLE[i][0], "display_name": PEOPLE[i][1], "avatar_url": None, "character_id": PEOPLE[i][2], "busy": bool(on)}
            return d | {"protocol": 2, "door_open": True, "me": who(0), "incoming": [], "outgoing": None, "record": {"wins": 2, "losses": 1, "draws": 0}, "state": game_state(game)(b)["state"] if on else None,
                        "users": [{k: v for k, v in who(i).items() if k != "busy"} | {"is_working": True, "in_match": bool(on), "capable": True, "focus_mode": False} for i in foes]}
        if game == "yut":
            return {"status": "ok", "server_now_ms": now, "decision_ms": 15000, "max_invites": 6, "pieces_per_side": 4, "room_ttl_seconds": 600, "invites": [], "public_rooms": [],
                    "me": {"room": None, "record": {"wins": 2, "games": 3}, "active_match_id": on},
                    "users": [{"user_id": PEOPLE[i][0], "display_name": PEOPLE[i][1], "avatar_url": None, "character": PEOPLE[i][2], "badge": None, "center": None, "status_message": None, "capable": True,
                               "in_match": bool(on), "team_ids": [], "focus_mode": False, "is_working": True} for i in foes]}
        more = {"reversi": {"turn_seconds": 30, "invite_ttl_seconds": 60, "turn_grace_seconds": 2, "auto_abandon_streak": 3}, "crossy_duel": {"goal": 100, "max_duration_seconds": 180},
                "tug": {"beats": 41, "duration_ms": 20000, "line": 15}, "hill_duel": {"goal_m": 1000, "limit_s": 180, "terrain_version": 2, "physics_version": 2}}.get(game, {})
        return d | more | {"me": {"ruby_balance": S["ruby"], "wins": 2, "losses": 1, "draws": 0, "active_match_id": on, "incoming": [], "outgoing": None}}
    return answer


GAME_RPC = {f"{g}_{kind}": make(g) for g in GAMES for kind, make in (("lobby", game_lobby), ("state", game_state))}
GAME_RPC |= {f"{g}_ranking": lambda b: {"status": "ok", "rows": []} for g in GAMES} | {"hill_duel_min_build": lambda b: 1}

# ── 상대와 두는 윷놀이 한 판(처음부터 끝까지) ── 규칙은 앱의 YutRules 와 같다. 연습판은 서버로 보내는 길을 안 지나서, [돌아왔어요] 고침은 이 판으로만 잰다.
# 내 던지기는 늘 모 · 윷 · 걸(한 차례에 말 하나가 난다 — 네 차례면 이김), 상대는 늘 도. /qa/yut-new 로 새 판, /qa/yut-<흉내> 로 아래 일을 한 번 일으킨다.
#   yut-away 내 자리를 비움으로 · yut-stale 다음 [돌아왔어요] 하나에 '지금은 못 했음' · yut-backslow 그 답을 2초 늦춤 · yut-throwslow 다음 던지기를 3초 늦춤 · yut-leaveslow 나가기의 답을 3초 늦춤
def yut_step(pos, came):
    if pos == -1: return 1
    if pos == 0: return 99
    if pos == 22: return 27 if came == 26 else 23
    return {19: 0, 20: 21, 21: 22, 23: 24, 24: 15, 25: 26, 26: 22, 27: 28, 28: 0}.get(pos, pos + 1)


def yut_go(pos, n):
    """(갈 자리, 그 자리의 prev). 모서리 · 방에서 떠날 때만 꺾는다."""
    came = None
    for i in range(n):
        to = {5: 20, 10: 25, 22: 27}.get(pos, yut_step(pos, came)) if i == 0 else yut_step(pos, came)
        if to == 99: return 99, -1
        came, pos = pos, to
    return pos, came if pos in (0, 15, 22) else -1


class YutMatch:
    MINE = [5, 4, 3]
    ROLL = {5: 15, 4: 14, 3: 10, 1: 2}

    def __init__(self):
        self.pieces = [[[-1, -1] for _ in range(4)] for _ in range(2)]
        self.turn = self.index = self.seq = self.thrown = 0; self.left = 1; self.pending = []; self.phase = "throw"; self.winner = None; self.last = None
        self.away = False; self.events = []; self.start = int(time.time() * 1000); self.end = None; self.next = 0; self.decided = self.start
        self.stats = {"throws": 0, "dropped": 0, "backs": 0, "stale_backs": 0, "leaves": 0, "backs_after_leave": 0}
        self.event("start", 0, {"sides": 2, "players": 2, "team_play": False})

    def event(self, kind, seat, pub):
        self.seq += 1; self.events.append({"pub": pub, "seq": self.seq, "kind": kind, "at_ms": int(time.time() * 1000), "seat_no": seat})

    def moves(self):
        out = []; mine = self.pieces[self.turn]
        for n in dict.fromkeys(self.pending):
            seen = set()
            for i, (pos, _) in enumerate(mine):
                if pos == 99 or pos in seen: continue
                seen.add(pos); to, prev = yut_go(pos, n)
                group = [i] if pos == -1 else [j for j, q in enumerate(mine) if q[0] == pos]
                on = to != 99
                out.append({"to": to, "from": pos, "group": group, "piece": i, "result": n, "to_prev": prev,
                            "stacks": [j for j, q in enumerate(mine) if on and q[0] == to and j not in group],
                            "captures": [{"side": 1 - self.turn, "piece": j} for j, q in enumerate(self.pieces[1 - self.turn]) if on and q[0] == to]})
        return out

    def settle(self):
        self.decided = int(time.time() * 1000)
        if self.left > 0: self.phase = "throw"; return
        if self.moves(): self.phase = "move"; return
        self.turn = 1 - self.turn; self.index += 1; self.pending = []; self.left = 1; self.thrown = 0; self.phase = "throw"; self.next = time.time() + 1.5
        self.event("turn", self.turn, {"turn_index": self.index})

    def throw(self):
        n = self.MINE[min(self.thrown, 2)] if self.turn == 0 else 1
        self.thrown += 1; self.left += (1 if n in (4, 5) else 0) - 1; self.pending.append(n); self.last = n
        self.event("throw", self.turn, {"auto": False, "roll": self.ROLL[n], "result": n}); self.settle(); return n

    def move(self, result, piece):
        m = next((m for m in self.moves() if m["result"] == result and piece in m["group"]), None)
        if not m or self.phase != "move": return None
        self.pending.remove(result); side = self.turn
        for j in m["group"]: self.pieces[side][j] = [m["to"], m["to_prev"]]
        for c in m["captures"]: self.pieces[c["side"]][c["piece"]] = [-1, -1]
        if m["captures"]: self.left += 1
        self.event("move", side, {**m, "auto": False, "side": side})
        if all(q[0] == 99 for q in self.pieces[side]):
            self.winner = side; self.phase = None; self.pending = []; self.left = 0; self.end = int(time.time() * 1000); self.event("end", side, {"reason": "finished", "winner_side": side})
        else: self.settle()
        return m

    def foe(self):
        while self.winner is None and self.turn == 1 and time.time() >= self.next:
            if self.phase == "throw": self.throw()
            else: m = max(self.moves(), key=lambda m: m["from"]); self.move(m["result"], m["piece"])
            if self.turn == 1: self.next = time.time() + 1.5

    def state(self, since=0):
        now = int(time.time() * 1000); done = self.winner is not None
        def who(i): return {"badge": None, "center": None, "user_id": PEOPLE[i][0], "character": PEOPLE[i][2], "avatar_url": None, "focus_mode": False, "display_name": PEOPLE[i][1], "status_message": None}
        def seat(n, i): return {"away": n == 0 and self.away, "side": n, "user": who(i), "seat_no": n, "is_winner": self.winner == n, "final_rank": (1 if self.winner == n else 2) if done else None,
                                "away_reason": "timeout" if n == 0 and self.away else None, "timeout_streak": 0}
        return {"id": game_match("yut"), "seq": self.seq, "host": who(0), "legal": self.moves() if self.phase == "move" and self.turn == 0 else [], "phase": self.phase, "seats": [seat(0, 0), seat(1, GAMES["yut"][1])],
                "sides": 2, "teams": False, "events": [e for e in self.events if e["seq"] > since][-60:], "pieces": [[{"pos": a, "prev": b} for a, b in side] for side in self.pieces],
                "status": "finished" if done else "active", "members": [], "my_seat": 0, "my_side": 0, "pending": self.pending, "players": 2, "due_at_ms": None if done else self.decided + 600000, "is_public": False,
                "reactions": [], "seats_max": 2, "team_play": False, "turn_seat": self.turn, "end_reason": "finished" if done else None, "last_throw": self.last, "turn_index": self.index, "decision_ms": 600000,
                "throws_left": self.left, "winner_side": self.winner, "created_at_ms": self.start, "expires_at_ms": self.start + 600000, "started_at_ms": self.start, "finished_at_ms": self.end, "pieces_per_side": 4,
                "decision_started_at_ms": self.decided}


YUT = {"match": None, "once": set()}
def yut_live(): return YUT["match"]
def yut_say(status="ok", since=0, **more): return {"status": status, "server_now_ms": int(time.time() * 1000), "state": YUT["match"].state(since), **more}
def yut_wait(name):   # 자물쇠 밖에서 부른다 — 늦는 동안 다른 요청은 그대로 받는다
    m = yut_live()
    if not m: return
    if name == "yut_throw" and "throwslow" in YUT["once"]:
        YUT["once"].discard("throwslow"); m.mark = m.stats["backs"]; time.sleep(3)
    if name == "yut_back" and m.stats["leaves"]: m.stats["backs_after_leave"] += 1   # 닿은 때로 센다 — 나가기 뒤에 온 것만
    if name == "yut_back" and "backslow" in YUT["once"]: YUT["once"].discard("backslow"); time.sleep(2)


def yut_late(name):   # 처리한 뒤 답만 늦춘다
    if yut_live() and name == "yut_leave" and "leaveslow" in YUT["once"]: YUT["once"].discard("leaveslow"); time.sleep(3)


def yut_online(name, old):
    def answer(b):
        m = yut_live()
        if not m: return old(b) if old else {"status": "not_found"}
        m.foe()
        if name == "yut_state": return yut_say(since=b.get("p_since_seq") or 0)
        if name == "yut_lobby":
            d = old(b); on = game_match("yut") if m.winner is None else None
            d["me"]["active_match_id"] = on; d["users"] = [{**u, "in_match": bool(on)} for u in d["users"]]; return d
        if name == "yut_react": return yut_say()
        if m.winner is not None: return yut_say("stale")
        if name == "yut_leave": m.stats["leaves"] += 1; m.away = True; return yut_say()
        if name == "yut_back":
            if "stale" in YUT["once"]: YUT["once"].discard("stale"); m.stats["stale_backs"] += 1; return yut_say("stale")
            m.stats["backs"] += 1; m.away = False; return yut_say()
        # 던지기가 늦는 사이 [돌아왔어요]가 먼저 판을 잡았으면 진짜 서버처럼 던지기를 버린다.
        mark = m.__dict__.pop("mark", None) if name == "yut_throw" else None
        if name == "yut_throw" and mark is not None and m.stats["backs"] > mark: m.stats["dropped"] += 1; return yut_say("stale")
        if m.turn != 0 or b.get("p_seq") != m.seq or m.phase != ("throw" if name == "yut_throw" else "move"): return yut_say("stale")
        if name == "yut_throw": m.away = False; m.stats["throws"] += 1; return yut_say(result=m.throw())
        did = m.move(b.get("p_result"), b.get("p_piece"))
        if did: m.away = False
        return yut_say(move=did) if did else yut_say("not_allowed")
    return answer


def yut_control(command):
    """시험이 부르는 /qa/yut-… — 판의 지금을 돌려준다(다음에 누를 수도)."""
    if command == "new": YUT["match"] = YutMatch(); YUT["once"] = set()
    elif command == "off": YUT["match"] = None
    elif command == "clear": YUT["once"] = set()
    elif command == "away" and yut_live(): yut_live().away = True; yut_live().stats["leaves"] = 0
    elif command != "look": YUT["once"].add(command)
    m = yut_live()
    if not m: return {"status": "ok"}
    m.foe(); legal = m.moves() if m.phase == "move" and m.turn == 0 else []
    best = sorted(legal, key=lambda x: (-x["from"] if x["from"] >= 0 else 1, {5: 0, 3: 1, 4: 2}[x["result"]]))[:1]
    return {"status": "ok", "turn": m.turn, "phase": m.phase or "", "seq": m.seq, "away": m.away, "winner": -1 if m.winner is None else m.winner, "from": best[0]["from"] if best else -9, "to": best[0]["to"] if best else -9,
            "sources": len({x["from"] for x in legal}), "out": sum(q[0] == 99 for q in m.pieces[0]), **m.stats}


GAME_RPC |= {n: yut_online(n, GAME_RPC.get(n)) for n in ("yut_lobby", "yut_state", "yut_throw", "yut_move", "yut_back", "yut_leave", "yut_react")}



YOU, YOU_NAME = "00000000-0000-0000-0000-0000000000bb", "도토리"
WHO = 1
PULLS = {}


def fresh(b=None): return WHO == 2 and "agreed" not in S["you"]
def boot(b):
    me = {"can_create_team": True, "age_confirmed": True, "display_name_pending": False, "token_consent_needed": False, "terms_version": "2026-12-19"}
    if WHO == 2: me |= {"age_confirmed": "agreed" in S["you"], "terms_version": "2026-12-19" if "agreed" in S["you"] else None, "token_consent_needed": "asked" not in S["you"]}
    return {"status": "ok", "contract": 1, "mode": "group", "gate": "off", "server_bundle": 9, "release": {"min_build": 1, "terms_version": "2026-12-19"},
            "features": {"groups_ui": True, "person_work": True, "team_chat": True, "global_rank": True, "chat_group_format": True, "chat_reactions": True, "team_photo": True},
            "me": me, "limits": {"teams_max": 5, "team_member_cap_default": 50}}
def confirm(b): S["you"].add("agreed"); return {"status": "ok"}
def consent(b):
    S["you"].add("asked"); return collect(b)
def pull(b):
    key = b.get("p_request_id"); again = key in PULLS
    if not again: S["ruby"] -= 50; S["owned"].add("robot"); PULLS[key] = 1
    return {"status": "ok", "character_id": "robot", "duplicate": False, "shards_gained": 0, "shards": 3, "ruby_balance": S["ruby"], "price": 50, "request_id": key, "replayed": again}
def photo_row(m): return {"photo_path": m["photo"][0], "photo_width": m["photo"][1], "photo_height": m["photo"][2]} if m.get("photo") else {}
def send_photo(b):
    m = {"id": b["p_client_message_id"], "body": b.get("p_caption") or "사진", "mine": True, "at": time.time(), "photo": (b["p_path"], b["p_width"], b["p_height"])}
    if all(x["id"] != m["id"] for x in talk(b["p_to"])): talk(b["p_to"]).append(m)
    return {"status": "ok", "message_id": m["id"], "id": m["id"], "created_at": iso(m["at"]), "created_epoch_ms": int(m["at"] * 1000), "door_open": True, **photo_row(m)}
def chat_photo(b):
    out = chat_send(b); m = S["keys"][b["p_client_message_id"]]; m["photo"] = {"path": b["p_photo_path"], "width": b["p_width"], "height": b["p_height"]}; m["body"] = b.get("p_body") or ""; return out
def album():
    """올린 사진 한 장으로 사진 마흔 장짜리 대화를 만든다 — 위로 갔다 와도 사진이 서는지."""
    last = next((m for m in reversed(talk(FOX)) if m.get("photo")), None)
    if not last: return
    raw = S["files"].get(last["photo"][0].rsplit("/", 1)[1])
    for i in range(40):
        n = str(uuid.uuid4()); S["files"][n + ".jpg"] = raw
        talk(FOX).append({"id": n, "body": f"사진 {i + 1}", "mine": i % 2 == 0, "at": time.time() + i * 0.01, "photo": (f"{ME if i % 2 == 0 else FOX}/{n}.jpg", *last["photo"][1:])})
def attach(b): return {"status": "ok", "attachment_id": str(uuid.uuid4()), "duplicate": False, "door_open": True, "max": 3}
def preview(b):
    names = {"SLOW11": "느린 모임", "WALK99": "저녁 산책"}
    if b.get("p_code") not in names: return {"status": "not_found"}
    return {"status": "ok", "team": {"id": C, "name": names[b["p_code"]], "member_count": 4, "weekly_goal_hours": 30, "join_policy": "open", "visibility": "public", "is_member": False, "photo_path": None}}
def santa(b):
    if "santa" not in S["qa"]: return {"status": "off"}
    now = time.time(); return {"status": "ok", "state": "open", "off": False, "character_id": "aing_santa", "starts_at": iso(now - 86400)[:19] + "+00:00", "ends_at": iso(now + 86400 * 5)[:19] + "+00:00",
                               "owned": False, "tries": 0, "needs_update": False, "server_now": iso(now)[:19] + "+00:00", "claimed_now": []}


SKINS = [("classic", "일반 돌", 0), ("dice", "주사위", 30), ("cat", "고양이", 50), ("pixel", "픽셀", 40)]
RPC = {
    "client_release": lambda b: {"status": "ok", "platform": "macos", "min_build": 1, "mode": "group", "gate": "off", "features": {"groups_ui": True, "social_login": False}},
    "app_bootstrap": boot, "confirm_age": confirm, "complete_profile": confirm,
    "game_switches": lambda b: {"status": "ok", "off": []}, "team_mine": lambda b: teams(), "team_status_board": lambda b: board(b["p_team_id"]), "work_tick_v2": tick,
    "my_work_state": lambda b: {"status": "ok", "server_now": iso(time.time()), "week_start": monday(), "open_session": opened(), "today_seconds": int(S["closed"] + open_seconds()),
                                "week_seconds": int(S["week"] + open_seconds()), "presence": "working" if S["session"] else "off_work", "stale": False, "last_auto_end": None},
    "away_sync": lambda b: away(), "my_account": account, "set_rank_visibility": set_rank, "achievements_status": lambda b: achievements(),
    "team_person_ranking": lambda b: {"status": "ok", "week_start": monday(), "rows": [
        {"person": {"user_id": u, "display_name": S["names"].get(u, n)}, "week_seconds": (36 - 4 * i) * 3600, "rank": i + 1} for i, (u, n, _) in enumerate(PEOPLE[:6])]},
    "daily_mission_claim": claim, "achievement_claim": lambda b: claim(b, "ach"), "weekly_work_status": lambda b: weekly(), "weekly_work_claim": lambda b: weekly(),
    "ultra_wallet_sync": lambda b: wallet(), "shop_state": lambda b: shop(), "buy_character": buy, "buy_ultra": buy_ultra, "set_character": set_char,
    "omok_skins_state": lambda b: {"status": "ok", "ruby_balance": S["ruby"], "equipped": None, "skins": [
        {"id": i, "name": n, "price": p, "owned": i in S["skins"], "equipped": False} for i, n, p in SKINS]},
    "token_usage_board": token_board, "team_league": league, "ruby_ledger_page": ledger, "team_set_weekly_goal": goal, "set_team_weekly_goal": goal, "team_update": update_team,
    "team_set_my_prefs": prefs, "team_public_list": lambda b: {"status": "ok", "items": [{"team_id": C, "name": "지어낸 모임", "member_count": 4, "join_policy": "open",
                                                                                         "weekly_goal_hours": 30, "created_at": "2026-11-01T00:00:00+00:00"}], "next": None},
    "team_create": team_create, "team_photo_begin": photo_begin, "team_set_photo": set_photo,
    "team_requests": requests, "app_notice_feed": notices, "team_chat_unread": chat_unread, "team_chat_page": chat_page, "team_chat_send": chat_send,
    "team_chat_items": lambda b: {"status": "ok", "items": []}, "team_chat_mark_read": lambda b: (S.__setitem__("chat_read", True), ok())[1],
    "app_user_directory": lambda b: [{"user_id": u, "display_name": n, "avatar_url": None, "is_working": i in ON, "can_receive_message": True, "center": None}
                                     for i, (u, n, _) in enumerate(PEOPLE) if i],
    "app_user_characters": lambda b: [{"user_id": u, "character": CHARACTER[u]} for u, _, _ in PEOPLE],
    "message_history_with_pokes": lambda b: every_message(), "message_history_with_reads": lambda b: every_message(), "message_history": lambda b: every_message(),
    "message_page": lambda b: message_rows(b["p_peer"], True) if not b.get("p_before_us") else [], "send_message": send,
    "message_unread_summary": lambda b: {"status": "ok", "total": 0, "peers": []}, "mark_messages_read": lambda b: {"status": "ok", "advanced": True, "unread": 0},
    "mark_conversation_read": lambda b: {"status": "ok", "advanced": True, "unread": 0}, "message_mutes_mine": lambda b: {"status": "ok", "peers": []},
    "poke_user": lambda b: {"status": "ok"}, "take_pokes": take, "list_blocks": blocks, "todo_sync": todo, "set_display_name": set_name, "set_status_message": set_status,
    "register_device": ok, "device_describe": ok, "my_devices": lambda b: {"status": "ok", "devices": [
        {"device_id": "qa-mac", "platform": "macos", "device_name": "시험용 맥", "device_model": "Mac", "os_version": "26", "app_version": "0.4.12", "app_build": 156,
         "last_seen_at": iso(time.time()), "registered_at": iso(START - 86400), "is_current": True, "push_on": False, "login": "active"}]},
    "scanner_devices": lambda b: {"status": "ok", "devices": []}, "feedback_threads": lambda b: {"status": "ok", "followup_on": True, "body_max": 1000, "threads": []},
    "feedback_list": lambda b: S["feedback"], "feedback_open_count": lambda b: 0, "feedback_reply_latest": lambda b: [], "feedback_shots": lambda b: [], "feedback_attach_shot": attach,
    "submit_feedback": lambda b: {"status": "ok", "id": str(uuid.uuid4()), "feedback_id": str(uuid.uuid4())},
    "megaphone_info": lambda b: {"status": "ok", "enabled": True, "price": 50, "cooldown_seconds": 60, "cooldown_remaining_seconds": 0, "recipients": 7, "max_length": 60,
                                 "ruby_balance": S["ruby"]}, "megaphone_inbox": lambda b: [], "megaphone_feed": lambda b: {"status": "ok", "items": []},
    "my_weekly_goal": lambda b: {"status": "ok", "hours": None}, "character_gift_pending": lambda b: {"status": "ok", "gifts": []}, "minigame_board": lambda b: [],
    "minigame_alltime_board": lambda b: [], "minigame_yesterday_winner": lambda b: [], "close_abandoned_work_sessions": lambda b: 0, "region_gift_ensure": ok,
    "message_reactions": lambda b: {"status": "ok", "items": []}, "gomoku_inbox": lambda b: [],
    "event_boss_state": santa, "report_open_count": lambda b: 0,
    "set_token_collection": consent, "report_target": report, "block_user": block, "duel_rooms_list": rooms, "duel_room_ping": lambda b: rooms({"p_game": "none"}),
    **GAME_RPC,
    "chess_lobby": chess_lobby, "chess_state": chess_state, "chess_ranking": lambda b: {"status": "ok", "rows": []},
    "gacha_pull": pull, "send_photo_message": send_photo, "team_chat_send_photo": chat_photo, "team_preview": preview, "delete_my_account": lambda b: S["you"].add("deleted"),
}


def history():
    """지난 열두 주 근무(월~금) — 내 기록 화면이 읽는다."""
    out, base = [], midnight()
    for d in range(1, 85):
        t = base - d * 86400
        if dt.datetime.fromtimestamp(t, KST).weekday() < 5:
            hours = 4 + (d * 7) % 5
            out.append({"id": str(uuid.UUID(int=d)), "user_id": ME, "started_at": iso(t + 9.5 * H), "ended_at": iso(t + (9.5 + hours) * H),
                        "duration_seconds": hours * H, "auto_closed_reason": None})
    return out


def table(method, name, query, body):
    if name == "work_sessions":
        if method in ("POST", "PATCH") and "workcut" in S["qa"]: return 504, {"message": "fake timeout"}
        if method == "POST" and "tooold" in S["qa"]:
            return 400, {"code": "23514", "message": "work_sessions: started_at 이 30일보다 과거입니다", "details": None, "hint": None}
        if method == "POST":
            row = body[0] if isinstance(body, list) else body
            if row.get("ended_at"):
                return 201, [{"id": row["id"].lower(), "user_id": ME, "started_at": row["started_at"], "ended_at": row["ended_at"], "duration_seconds": row.get("duration_seconds")}]
            S["session"] = {"id": row["id"].lower(), "start": dt.datetime.fromisoformat(row["started_at"].replace("Z", "+00:00")).timestamp()}
            return 201, [{"id": S["session"]["id"], "user_id": ME, "started_at": row["started_at"], "ended_at": None, "duration_seconds": None}]
        if method == "PATCH":
            s = S["session"]
            if s and body.get("ended_at"):
                S["closed"] += open_seconds(); S["week"] += open_seconds(); S["session"] = None
                return 200, [{"id": s["id"], "user_id": ME, "started_at": iso(s["start"]), "ended_at": body["ended_at"], "duration_seconds": body.get("duration_seconds")}]
            return 200, []
        s = S["session"]
        live = [{"id": s["id"], "user_id": ME, "started_at": iso(s["start"]), "ended_at": None, "duration_seconds": None}] if s else []
        return 200, live if query.get("ended_at") == ["is.null"] else history() + live
    if name == "profiles":
        if method == "PATCH":
            if "avatar_url" in body: S["avatar"] = body["avatar_url"]
            for k in ("focus_mode",):
                if k in body: S["focus"] = body[k]
            return 204, None
        return 200, [{"id": ME, "display_name": NAME[ME], "avatar_url": S["avatar"], "token_usage_public": True, "token_usage_collect": S["collect"], "minigame_public": True, "focus_mode": S["focus"],
                      "center": None, "status_message": S["status"], "character": S["char"], "display_name_changed_at": None}]
    if name == "memberships" and method == "GET":
        return 200, [{"team_id": A, "role": "owner", "teams": {"name": "시험모임", "weekly_goal_hours": S["goal"]}}]
    if name == "token_usage_device_daily" and method == "GET":
        return 200, [{"device_id": "qa", "day": day(midnight() - d * 86400 + 60), "total": (d % 5) * 300_000_000} for d in range(1, 84)]
    if method == "GET": return 200, []
    return (201, []) if method == "POST" else (204, None)


def answer(method, url, raw):
    u = urllib.parse.urlparse(url); q = urllib.parse.parse_qs(u.query)
    try: body = json.loads(raw) if raw else {}
    except ValueError: body = {}
    path = u.path
    if path.startswith("/auth/v1/"):
        user = {"id": ME, "email": "qa@example.com"}
        if path == "/auth/v1/token":
            if q.get("grant_type") == ["password"] and body.get("password") != "aing-test-1234":
                return 400, {"error": "invalid_grant", "error_code": "invalid_credentials", "msg": "Invalid login credentials"}
            two = str(body.get("email", "")).startswith("qa2") or body.get("refresh_token") == "fake-refresh-2"
            if two: user = {"id": YOU, "email": "qa2@example.com"}
            t = "-2" if two else ""
            return 200, {"access_token": "fake-access" + t, "refresh_token": "fake-refresh" + t, "token_type": "bearer", "expires_in": 3600, "user": user}
        if path == "/auth/v1/recover": return 200, {}
        if path == "/auth/v1/verify": return 200, {"access_token": "fake-access", "refresh_token": "fake-refresh", "token_type": "bearer", "expires_in": 3600, "user": user}
        return (200, user) if path == "/auth/v1/user" else (204, None)
    if path.startswith("/qa/"):
        if path[4:].startswith("yut-"): return 200, yut_control(path[8:])
        if path[4:].startswith("no-"): S["qa"].discard(path[7:]); return 200, {"status": "ok"}
        S["qa"].add(path[4:])
        if path[4:] == "heal": S["qa"] -= {"slow", "cut", "reject", "swallow", "heal"}
        if path[4:] == "chat": S["chat_read"] = False
        if path[4:] in ("msg1", "msg3"): arrive(int(path[-1]))
        if path[4:] == "roomback": S["qa"].discard("roomgone")
        if path[4:] == "album": album()
        return 200, {"status": "ok"}
    if path.startswith("/rest/v1/rpc/"):
        f = RPC.get(path[13:])
        if path[13:] in SENDS:
            if "swallow" in S["qa"]: f(body); return 504, {"message": "fake timeout"}
            if "cut" in S["qa"]: return 504, {"message": "fake timeout"}
            if "reject" in S["qa"]: return 200, {"status": "flood"}
        return (200, f(body)) if f else (404, {"code": "PGRST202", "message": "fake server"})
    if path.startswith("/storage/v1/object/sign/"):
        got = S["files"].get(path.rsplit("/", 1)[1])
        if method == "POST": return (200, {"signedURL": path[11:] + "?token=qa"}) if got else (404, {"message": "not found"})
        return (200, got) if got else (404, {"message": "not found"})
    for bucket in ("message-photos", "team-chat-photos", "feedback-shots", "avatars"):
        if path.startswith(f"/storage/v1/object/{bucket}/") and method in ("POST", "PUT"): S["files"][path.rsplit("/", 1)[1]] = raw; return 200, {"Key": path[19:]}
    if path.startswith("/storage/v1/object/public/avatars/"):
        got = S["files"].get(path.rsplit("/", 1)[1]); return (200, got) if got else (404, {"message": "not found"})
    if path.startswith("/storage/v1/object/public/team-photos/"):
        got = S["files"].get(path.rsplit("/", 1)[1]); return (200, got) if got else (404, {"message": "not found"})
    if path.startswith("/storage/v1/object/team-photos/") and method == "POST":
        S["files"][path.rsplit("/", 1)[1]] = raw; return 200, {"Key": path[19:]}
    if path.startswith("/rest/v1/"): return table(method, path[9:], q, body)
    return 400, {"error": "fake_server", "msg": "fake server"}


def answer_as(who, method, url, raw):
    global WHO
    WHO = who
    if who == 1: return answer(method, url, raw)
    keep = {k: S[k] for k in ("session", "closed", "week", "avatar", "messages")}
    S.update(S.setdefault("second", {"session": None, "closed": 0.0, "week": 0.0, "avatar": None, "messages": {}}))
    try: status, out = answer(method, url, raw.replace(YOU.encode(), ME.encode()))
    finally:
        S["second"] = {k: S[k] for k in keep}; S.update(keep); WHO = 1
    if out is None or isinstance(out, bytes): return status, out
    return status, json.loads(json.dumps(out, ensure_ascii=False).replace(ME, YOU).replace(json.dumps(NAME[ME], ensure_ascii=False), json.dumps(YOU_NAME, ensure_ascii=False)))


SENDS = ("send_message", "team_chat_send")
log_path = None
def note(**f):
    with lock, open(log_path, "a", encoding="utf-8") as log: log.write(json.dumps({"t": round(time.time(), 2), **f}, ensure_ascii=False) + "\n")


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def any(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0)); path = self.path.split("?")[0]
        if "slow" in S["qa"] and path.endswith(SENDS): time.sleep(2)
        who = 2 if (self.headers.get("Authorization") or "").endswith("fake-access-2") else 1
        yut_wait(path.rsplit("/", 1)[1])
        try:
            if path == "/api/oauth/usage": status, out = 200, {"five_hour": {"utilization": 27.0, "resets_at": iso(time.time() + 2 * H)}, "seven_day": {"utilization": 41.0, "resets_at": iso(time.time() + 90 * H)}}
            else:
                with lock: status, out = answer_as(who, self.command, self.path, raw)
            shown = path.endswith(("/report_target", "/block_user", "/set_token_collection", "/work_sessions", "/confirm_age", "/team_chat_send")) and raw
            note(method=self.command, path=path, status=status, **({"who": 2} if who == 2 else {}), **({"body": json.loads(raw)} if shown else {}), **({"unknown": True} if status in (400, 404) and path != "/auth/v1/token" else {}))
        except Exception as error:
            status, out = 500, {"message": "fake server"}; note(method=self.command, path=path, status=500, error=repr(error)[:200], body=raw[:300].decode("utf-8", "replace"))
        yut_late(path.rsplit("/", 1)[1])
        data = b"" if out is None else out if isinstance(out, bytes) else json.dumps(out, ensure_ascii=False).encode()
        self.send_response(status); self.send_header("Content-Type", "image/jpeg" if isinstance(out, bytes) else "application/json"); self.send_header("Content-Length", str(len(data))); self.end_headers()
        self.wfile.write(data)

    do_GET = do_POST = do_PATCH = do_PUT = do_DELETE = do_HEAD = any
    def log_message(self, *_): pass


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True; context = None

    def finish_request(self, request, client):
        request.settimeout(60)
        if self.context:
            try: request = self.context.wrap_socket(request, server_side=True)
            except OSError as error: return note(tls_failed=str(error)[:200])
        try: super().finish_request(request, client)
        finally:
            if self.context: request.close()

    def handle_error(self, request, client): note(connection_error=repr(sys.exc_info()[1])[:200])


class Server6(Server): address_family = socket.AF_INET6


class ProxyServer(Server):
    """HTTPS 프록시: 우리 주소로 가는 CONNECT 만 받아 그 자리에서 가짜 서버로 답한다. 다른 곳은 403."""
    def finish_request(self, request, client):
        request.settimeout(20); head = b""
        while not head.endswith(b"\r\n\r\n") and len(head) < 8192:
            byte = request.recv(1)
            if not byte: return
            head += byte
        target = head.split(b" ")[1].decode("latin1") if head.startswith(b"CONNECT ") else ""
        if target not in (HOST + ":443", "api.anthropic.com:443"):
            note(refused=target[:120]); return request.sendall(b"HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        request.sendall(b"HTTP/1.1 200 Connection established\r\n\r\n"); super().finish_request(request, client)


if sys.argv[1] == "--plain":
    log_path = sys.argv[3]; Server(("127.0.0.1", int(sys.argv[2])), Handler).serve_forever()
else:
    log_path = sys.argv[3]; port = int(sys.argv[4]) if len(sys.argv) > 4 else 443
    Server.context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); Server.context.load_cert_chain(sys.argv[1], sys.argv[2])
    threading.Thread(target=ProxyServer(("127.0.0.1", port + 1), Handler).serve_forever, daemon=True).start()
    threading.Thread(target=Server6(("::1", port), Handler).serve_forever, daemon=True).start()
    Server(("127.0.0.1", port), Handler).serve_forever()
