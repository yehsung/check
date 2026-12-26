"""클라우드 맥 '껐다 다시 켜기'의 가짜 서버(시험용 이름 · 숫자만 · 이 기계 안에서만 · 비밀값 없음).
근무 줄(work_sessions)을 진짜 서버처럼 다룬다: 같은 번호는 한 번만, 열린 근무는 한 사람에 하나, 안 맞는 고치기는 0줄.
/qa/gate_on 이면 옛 판의 /rest/v1/ 요청을 426 으로 거절한다. 모르는 요청은 400 · 404 로 답하고 기록에 unknown 으로 남긴다.
사용: python3 -I fake_server.py <cert.pem> <key.pem> <기록 파일> [포트=443]   |   python3 -I fake_server.py --plain <포트> <기록 파일>(이 맥에서 시험)"""
import datetime as dt, http.server, json, os, socket, ssl, sys, threading, time, urllib.parse, uuid

HOST = "xfnhfjvubetkdnfkfljg.supabase.co"
KST = dt.timezone(dt.timedelta(hours=9))
ME = "00000000-0000-0000-0000-0000000000aa"
A, B, C = ("a0000000-0000-0000-0000-00000000000a", "b0000000-0000-0000-0000-00000000000b", "c0000000-0000-0000-0000-00000000000c")
H = 3600
PEOPLE = [(ME, "아잉이", "aing"), *[(f"00000000-0000-0000-0000-0000000000d{i}", n, c) for i, (n, c) in enumerate([
    ("여우", "fox"), ("강아지", "shiba"), ("노트북", "robot"), ("다람쥐", "squirrel"), ("유령", "ghost"), ("해파리", "jellyfish"), ("루비", "aing")], 1)]]
NAME = {p[0]: p[1] for p in PEOPLE}
CHARACTER = {p[0]: p[2] for p in PEOPLE}
START = time.time()
lock = threading.RLock()
S = {"session": None, "closed": 2.6 * H, "week": 15.9 * H, "goal": 40, "ruby": 1240, "ultra": 3, "claimed": set(), "ach": set(),
     "messages": {}, "chat": [], "todo": [], "prefs": {}, "names": {}, "feedback": [], "chat_read": False, "focus": False, "status": None,
     "rank": {"token": {"group": True, "global": True}, "minigame": {"group": True, "global": True}, "duel": {"group": True, "global": True}},
     "made": None, "files": {},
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
    return {"status": "ok", "team": {"team_id": team, "name": made["name"] if made else "시험 그룹" if team == A else "둘째 시험 그룹",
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
    rows = [row(A, "시험 그룹", "owner", 8, S["goal"], "QATEST"), row(B, "둘째 시험 그룹", "member", 3, 30, None)]
    if "removed" in S["qa"]: rows = rows[:1]
    if S["made"]: m = S["made"]; rows.append({**row(m["id"], m["name"], "owner", 1, m["goal"], "WALK77"), "photo_path": m["photo"]})
    return {"status": "ok", "mode": "group", "teams": rows, "requests_out": []}


def team_create(b):
    S["made"] = {"id": str(uuid.uuid4()), "name": b["p_name"], "goal": b.get("p_weekly_goal_hours") or 60, "photo": None}
    return {"status": "ok", "team_id": S["made"]["id"], "invite_code": "WALK77", "link": "https://aing-check.com/g/WALK77"}
def photo_begin(b):
    if not S["made"] or b["p_team_id"] != S["made"]["id"]: return {"status": "forbidden", "reason": "role"}
    return {"status": "ok", "path": str(uuid.uuid4()) + ".jpg", "expires_at": iso(time.time() + H)}
def set_photo(b):   # 진짜 서버처럼: 올라온 JPEG 이 없으면 거절
    if not S["files"].get(b["p_path"], b"").startswith(b"\xff\xd8"): return {"status": "invalid_photo", "reason": "missing"}
    S["made"]["photo"] = b["p_path"]; return {"status": "ok", "team": teams()["teams"][-1]}


def requests(_):
    if "requests" not in S["qa"]: return {"status": "ok", "items": []}
    return {"status": "ok", "items": [{"request_id": f"e0000000-0000-0000-0000-00000000000{i}", "person": {**person(PEOPLE[i][0]), "display_name": n}, "created_at": iso(time.time() - ago)}
                                      for i, (n, ago) in enumerate([("민지", 2 * H), ("준호", 300)], 6)]}


def notices(_):
    if "notice" not in S["qa"]: return {"status": "ok", "items": []}
    return {"status": "ok", "items": [{"v": 1, "id": "qa-group", "title": "시험 그룹 그룹 안내", "body": "이번 주 금요일은 센터가 저녁 8시에 닫아요.", "link_url": None, "link_label": None, "team_ids": [A]}]}


def opened():
    s = S["session"]; return {"id": s["id"], "started_at": iso(s["start"]), "source": "mac"} if s else None


def away():
    s = S["session"]
    return {"status": "ok", "server_now": iso(time.time()), "close_threshold_seconds": 3600, "backstop_seconds": 7200, "freeze_seconds": 600,
            "open_session": {"id": s["id"], "team_id": None, "started_at": iso(s["start"]), "last_input_at": iso(time.time()), "close_eligible": False,
                             "close_due_at": None} if s else None}


def tick(b):
    if b.get("p_heartbeat"): STATUS["seen"] = time.time()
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
    got = [m for m in rows if m["achieved"] and not m["claimed"] and k in (None, m["key"])]   # 키가 비면 받을 것 전부([모두 받기])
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


TOKENS = [5_000_000_000, 4_000_000_000, 3_000_000_000, 2_000_000_000, 1_000_000_000, 500_000_000, 100_000, 0]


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
               "read_by_peer": True, "can_send": True}
        if page: row |= {"caption": None, "is_megaphone": False, "created_epoch_ms": int(m["at"] * 1000), "created_epoch_us": int(m["at"] * 1e6), "unread_for_me": False}
        else: row |= {"created_at": iso(m["at"]), "created_epoch": int(m["at"]), "peer_user_id": peer, "peer_display_name": NAME.get(peer), "unread": False, "kind": "message"}
        out.append(row)
    return out[::-1]


def every_message():
    talk(PEOPLE[1][0]); rows = [r for p in list(S["messages"]) for r in message_rows(p, False)]
    return sorted(rows, key=lambda r: -r["created_epoch"])


def send(b, photo=False):
    same = next((m for m in talk(b["p_to"]) if m["id"] == b.get("p_client_message_id")), None)   # 같은 번호는 한 번만 넣는다(운영 서버와 같다)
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
    return {"status": "ok", "items": rows[::-1] if not b.get("p_before") else [], "next": None}


def chat_send(b):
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
    rows = [(B, "둘째 시험 그룹", 12, 30), (A, "시험 그룹", 8, 24.75), (C, "시험 모임", 4, 15.25)]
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
    return {"status": "ok", "user_id": ME, "display_name": NAME[ME], "display_name_pending": False, "providers": ["email"], "created_at": "2026-09-01T00:00:00+00:00",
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


SKINS = [("classic", "일반 돌", 0), ("dice", "주사위", 30), ("cat", "고양이", 50), ("pixel", "픽셀", 40)]
RPC = {
    "client_release": lambda b: {"status": "ok", "platform": "macos", "min_build": 1, "mode": "group", "gate": "off", "features": {"groups_ui": True, "social_login": False}},
    "app_bootstrap": lambda b: {"status": "ok", "contract": 1, "mode": "group", "gate": "off", "server_bundle": 9, "release": {"min_build": 1, "terms_version": "2026-12-19"},
                                "features": {"groups_ui": True, "person_work": True, "team_chat": True, "global_rank": True, "chat_group_format": True, "chat_reactions": True, "team_photo": True},
                                "me": {"can_create_team": True, "age_confirmed": True, "display_name_pending": False, "token_consent_needed": False, "terms_version": "2026-12-19"},
                                "limits": {"teams_max": 5, "team_member_cap_default": 50}},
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
    "team_set_my_prefs": prefs, "team_public_list": lambda b: {"status": "ok", "items": [{"team_id": C, "name": "시험 모임", "member_count": 4, "join_policy": "open",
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
    "poke_user": lambda b: {"status": "ok"}, "take_pokes": lambda b: [], "list_blocks": lambda b: [], "todo_sync": todo, "set_display_name": set_name, "set_status_message": set_status,
    "register_device": ok, "device_describe": ok, "my_devices": lambda b: {"status": "ok", "devices": [
        {"device_id": "qa-mac", "platform": "macos", "device_name": "시험용 맥", "device_model": "Mac", "os_version": "26", "app_version": "0", "app_build": 1,
         "last_seen_at": iso(time.time()), "registered_at": iso(START - 86400), "is_current": True, "push_on": False, "login": "active"}]},
    "scanner_devices": lambda b: {"status": "ok", "devices": []}, "feedback_threads": lambda b: {"status": "ok", "followup_on": True, "body_max": 1000, "threads": []},
    "feedback_list": lambda b: S["feedback"], "feedback_open_count": lambda b: 0, "feedback_reply_latest": lambda b: [], "feedback_shots": lambda b: [],
    "submit_feedback": lambda b: {"status": "ok", "id": str(uuid.uuid4()), "feedback_id": str(uuid.uuid4())},
    "megaphone_info": lambda b: {"status": "ok", "enabled": True, "price": 50, "cooldown_seconds": 60, "cooldown_remaining_seconds": 0, "recipients": 7, "max_length": 60,
                                 "ruby_balance": S["ruby"]}, "megaphone_inbox": lambda b: [], "megaphone_feed": lambda b: {"status": "ok", "items": []},
    "my_weekly_goal": lambda b: {"status": "ok", "hours": None}, "character_gift_pending": lambda b: {"status": "ok", "gifts": []}, "minigame_board": lambda b: [],
    "minigame_alltime_board": lambda b: [], "minigame_yesterday_winner": lambda b: [], "close_abandoned_work_sessions": lambda b: abandon(), "app_latest_release": lambda b: {"v": 1, "version": "0.4.12", "build": 156, "notes": ["시험용 안내 한 줄"], "published_at": None}, "app_current_notice": lambda b: {}, "region_gift_ensure": ok,
    "message_reactions": lambda b: {"status": "ok", "items": []}, "gomoku_inbox": lambda b: [],
    "event_boss_state": lambda b: {"status": "off"}, "report_open_count": lambda b: 0,
}


ROWS, STATUS, GATE = {}, {"status": "off_work", "active_session_id": None, "seen": time.time(), "team_id": A}, {"on": False}
FAIL = set()   # 503 으로 답할 함수 이름(/qa/fail-<이름> · /qa/fail_none)
NEW_BUILD = 142   # 이보다 낮은 맥 판은 문이 닫히면 426
OPEN_PATHS = {"client_release", "app_latest_release", "app_current_notice", "app_current_notice_for", "delete_my_account", "team_preview", "check_display_name", "unregister_device"}


def at(text): return dt.datetime.fromisoformat(text.replace("Z", "+00:00")).timestamp()
def refresh():
    """첫 화면이 쓰는 '지금 근무 · 오늘 · 이번 주'를 근무 줄에서 다시 센다."""
    live = [x for x in ROWS.values() if x["end"] is None]
    S["session"] = {"id": live[0]["id"], "start": live[0]["start"]} if live else None
    week = dt.datetime.fromisoformat(monday()).replace(tzinfo=KST).timestamp()
    done = [(x["start"], x["end"]) for x in ROWS.values() if x["end"] is not None]
    S["closed"], S["week"] = (sum(max(0, e - max(b, since)) for b, e in done) for since in (midnight(), week))
def shown(x): return {"id": x["id"], "user_id": ME, "team_id": A, "started_at": iso(x["start"]), "ended_at": iso(x["end"]) if x["end"] is not None else None,
                      "duration_seconds": int(x["end"] - x["start"]) if x["end"] is not None else None, "auto_closed_reason": x["why"]}
def abandon():
    """신호가 10분 끊긴 열린 근무는 마지막 신호 시각으로 닫는다."""
    n = 0
    for x in ROWS.values():
        if x["end"] is None and STATUS["seen"] < time.time() - 600 and x["start"] <= STATUS["seen"]:
            x["end"], x["why"], n = max(STATUS["seen"], x["start"]), "abandoned", n + 1
    if n: STATUS.update(status="off_work", active_session_id=None); refresh()
    return n


def keep(x, query):
    for key, values in query.items():
        for v in values:
            if key == "id" and v.startswith("eq.") and x["id"] != v[3:].lower(): return False
            if key == "user_id" and v.startswith("eq.") and v[3:].lower() != ME: return False
            if key == "ended_at" and (v == "is.null") != (x["end"] is None): return False
            if key == "or" and x["end"] is not None:
                since = [p.split(".gte.", 1)[1] for p in v.strip("()").split(",") if p.startswith("ended_at.gte.")]
                if since and x["end"] < at(since[0]): return False
            if key == "started_at" and v.startswith("gte.") and x["start"] < at(v[4:]): return False
    return True


def table(method, name, query, body):
    if name == "work_sessions":
        if method == "POST":
            b = body[0] if isinstance(body, list) else body; key = b["id"].lower()
            if key in ROWS: return 201, []   # 같은 번호는 조용히 넘긴다(ignore-duplicates)
            end = at(b["ended_at"]) if b.get("ended_at") else None; age = time.time() - at(b["started_at"])
            if end is None and age > 48 * 3600: return 201, []
            if end is None and any(x["end"] is None for x in ROWS.values()):
                return 409, {"code": "23505", "message": 'duplicate key value violates unique constraint "work_sessions_one_open_per_user"', "details": None, "hint": None}
            ROWS[key] = {"id": key, "start": at(b["started_at"]), "end": end, "why": b.get("auto_closed_reason")}; refresh()
            return 201, [shown(ROWS[key])]
        if method == "PATCH":
            hit = [x for x in ROWS.values() if keep(x, query)]
            for x in hit:
                if "ended_at" in body: x["end"] = at(body["ended_at"]) if body["ended_at"] else None
                if "auto_closed_reason" in body: x["why"] = body["auto_closed_reason"]
            refresh(); return 200, [shown(x) for x in hit]
        return 200, [shown(x) for x in sorted(ROWS.values(), key=lambda x: x["start"]) if keep(x, query)]
    if name == "work_statuses":
        if method in ("POST", "PATCH"):
            b = body[0] if isinstance(body, list) else body
            STATUS.update({k: b[k] for k in ("status", "active_session_id") if k in b}, seen=time.time())
            if not any(x["end"] is None for x in ROWS.values()): STATUS.update(status="off_work", active_session_id=None)
            return 201 if method == "POST" else 200, []
        return 200, [{"user_id": ME, "status": STATUS["status"], "updated_at": iso(STATUS["seen"]), "last_seen_at": iso(STATUS["seen"]), "active_session_id": STATUS["active_session_id"],
                      "profiles": {"display_name": NAME[ME], "avatar_url": None}}] + [
                     {"user_id": u, "status": "off_work", "updated_at": iso(START), "last_seen_at": iso(START), "active_session_id": None,
                      "profiles": {"display_name": n, "avatar_url": None}} for u, n, _ in PEOPLE[1:4]]
    if name == "profiles":
        if method == "PATCH": return 204, None
        return 200, [{"id": ME, "display_name": NAME[ME], "avatar_url": None, "token_usage_public": True, "token_usage_collect": False, "minigame_public": True, "focus_mode": False,
                      "center": None, "status_message": None, "character": S["char"], "display_name_changed_at": None}]
    if name == "memberships" and method == "GET":
        return 200, [{"team_id": A, "role": "owner", "teams": {"name": "시험 그룹", "weekly_goal_hours": S["goal"]}}]
    if method == "GET": return 200, []
    return (201, []) if method == "POST" else (204, None)


def blocked(path, headers):
    if not GATE["on"] or not path.startswith("/rest/v1/") or path[13:] in OPEN_PATHS and path.startswith("/rest/v1/rpc/"): return False
    client = headers.get("x-aing-client") or ""
    return not (client.startswith("macos/") and client[6:].isdigit() and int(client[6:]) >= NEW_BUILD)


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
            return 200, {"access_token": "fake-access", "refresh_token": "fake-refresh", "token_type": "bearer", "expires_in": 3600, "user": user}
        return (200, user) if path == "/auth/v1/user" else (204, None)
    if path.startswith("/qa/"):   # 시험이 부른다: 문 닫기 · 열기 · 근무 줄 비우기 · 근무 줄 보기
        what = path[4:]
        if what in ("gate_on", "gate_off"): GATE["on"] = what == "gate_on"
        if what.startswith("fail-"): FAIL.add(what[5:])
        if what == "fail_none": FAIL.clear()
        if what == "seed":   # 오늘 끝난 근무 하나(2시간 30분). 자정 바로 뒤면 어제로 넘어가지 않게 줄인다
            end = time.time() - 1200; key = str(uuid.uuid4()); ROWS[key] = {"id": key, "start": min(max(end - 2.5 * H, midnight() + 1), end - 60), "end": end, "why": None}; refresh()
        if what == "reset": ROWS.clear(); STATUS.update(status="off_work", active_session_id=None, seen=time.time()); refresh()
        return 200, {"rows": [shown(x) for x in sorted(ROWS.values(), key=lambda x: x["start"])], "status": STATUS["status"], "gate": GATE["on"]}
    if path.startswith("/rest/v1/rpc/"):
        if path[13:] in FAIL: return 503, {"message": "fake server is busy"}
        f = RPC.get(path[13:])
        return (200, f(body)) if f else (404, {"code": "PGRST202", "message": "Could not find the function", "details": None, "hint": None})
    if path.startswith("/rest/v1/"): return table(method, path[9:], q, body)
    return 400, {"error": "fake_server", "msg": "fake server"}


log_path = None
def note(**f):
    with lock, open(log_path, "a", encoding="utf-8") as log: log.write(json.dumps({"t": round(time.time(), 2), **f}, ensure_ascii=False) + "\n")


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def any(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0)); path = self.path.split("?")[0]
        try:
            shut = blocked(path, self.headers)
            with lock: status, out = (426, {"code": "AING_UPDATE_REQUIRED", "message": "메뉴에서 새 버전으로 업데이트해 주세요", "details": None, "hint": None}) if shut else answer(self.command, self.path, raw)
            work = path == "/rest/v1/work_sessions" and self.command != "GET"
            made = len(out) if work and isinstance(out, list) else None
            note(method=self.command, path=path, status=status, client=(self.headers.get("x-aing-client") or self.headers.get("User-Agent") or "")[:40],
                 **({"body": json.loads(raw), "query": self.path.partition("?")[2][:300], "changed": made} if work else {}),
                 **({"unknown": True} if status in (400, 404) and path != "/auth/v1/token" else {}))
        except Exception as error:  # 답을 못 지은 것도 남긴다 — 화면이 빈 까닭을 가른다.
            status, out = 500, {"message": "fake server"}; note(method=self.command, path=path, status=500, error=repr(error)[:200], body=raw[:300].decode("utf-8", "replace"))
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
        if target not in (HOST + ":443",):
            note(refused=target[:120]); return request.sendall(b"HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        request.sendall(b"HTTP/1.1 200 Connection established\r\n\r\n"); super().finish_request(request, client)


if sys.argv[1] == "--plain":
    log_path = sys.argv[3]; Server(("127.0.0.1", int(sys.argv[2])), Handler).serve_forever()
else:
    log_path = sys.argv[3]
    def cron():
        while True:
            time.sleep(30)
            with lock: abandon()
    threading.Thread(target=cron, daemon=True).start()
    port = int(sys.argv[4]) if len(sys.argv) > 4 else 443
    Server.context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); Server.context.load_cert_chain(sys.argv[1], sys.argv[2])
    threading.Thread(target=ProxyServer(("127.0.0.1", port + 1), Handler).serve_forever, daemon=True).start()
    threading.Thread(target=Server6(("::1", port), Handler).serve_forever, daemon=True).start()
    class Plain(Server):
        def finish_request(self, request, client): request.settimeout(20); http.server.ThreadingHTTPServer.finish_request(self, request, client)
    threading.Thread(target=Plain(("127.0.0.1", 8099), Handler).serve_forever, daemon=True).start()   # 시험이 부르는 문
    Server(("127.0.0.1", port), Handler).serve_forever()
