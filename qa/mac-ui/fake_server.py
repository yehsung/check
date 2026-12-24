"""클라우드 맥 '윷놀이 상대와 한 판'의 가짜 서버(시험용 이름 · 숫자만 · 이 기계 안에서만 · 비밀값 없음).
앱(출시와 같은 빌드)의 로그인과 첫 화면, 그리고 윷 한 판만 답한다. 모르는 요청은 400 · 404 로 답하고 기록에 unknown 으로 남긴다.
사용: python3 -I fake_server.py <cert.pem> <key.pem> <기록 파일> [포트=443]   |   python3 -I fake_server.py --plain <포트> <기록 파일>(로컬 시험)"""
import datetime as dt, http.server, json, socket, ssl, sys, threading, time, urllib.parse

HOST = "xfnhfjvubetkdnfkfljg.supabase.co"
KST = dt.timezone(dt.timedelta(hours=9))
ME = "00000000-0000-0000-0000-0000000000aa"
A = "a0000000-0000-0000-0000-00000000000a"
H = 3600
PEOPLE = [(ME, "아잉이", "aing"), *[(f"00000000-0000-0000-0000-0000000000d{i}", n, c) for i, (n, c) in enumerate([
    ("여우", "fox"), ("강아지", "shiba"), ("지어낸이름아홉글자", "robot"), ("다람쥐", "squirrel"), ("유령", "ghost"), ("해파리", "jellyfish"), ("루비", "aing")], 1)]]
NAME = {p[0]: p[1] for p in PEOPLE}
CHARACTER = {p[0]: p[2] for p in PEOPLE}
START = time.time()
lock = threading.RLock()
S = {"session": None, "closed": 2.6 * H, "week": 15.9 * H, "goal": 40, "ruby": 1240, "ultra": 3, "claimed": set(), "ach": set(), "owned": {"squirrel", "fox"}}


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
    rows = []
    for i, (uid, name, _) in enumerate(PEOPLE):
        role = "member" if i else "owner"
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
    return {"status": "ok", "team": {"team_id": team, "name": "시험모임",
                                     "weekly_goal_hours": S["goal"], "photo_path": None,
                                     "member_count": len(rows), "my_role": "owner"},
            "week_start": monday(), "now": iso(time.time()), "members": rows}

def teams():
    prefs = {"show_work": True, "notify_muted": False, "chat_muted": False, "celebrate": True}
    return {"status": "ok", "mode": "group", "requests_out": [], "teams": [
        {"team_id": A, "name": "시험모임", "role": "owner", "visibility": "public", "join_policy": "open", "admin_managed": False, "member_count": 8, "member_cap": 50,
         "weekly_goal_hours": S["goal"], "joined_at": "2026-11-20T00:00:00+00:00", "prefs": prefs, "invite": None, "pending_requests": 0, "chat_unread": 0,
         "invite_by_members": False, "name_hidden": False}]}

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
def achievements():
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
    return out

def weekly():
    return {"week_start": monday(), "next_week_start": monday(-1), "worked_seconds": int(S["week"] + open_seconds()),
            "tiers": [{"hours": h, "ruby": r, "claimed": False} for h, r in ((20, 20), (40, 50), (60, 200))], "granted_now": [],
            "ruby_balance": S["ruby"], "server_now_ms": int(time.time() * 1000)}

def wallet():
    w = int(S["closed"])
    return {"status": "ok", "balance": S["ultra"], "balance_cap": 99, "daily_floor": 1, "day": day(), "floor_applied": False, "ruby_balance": S["ruby"],
            "missions": [{"key": "work3h", "kst_day": day(), "target_seconds": 10800, "progress_seconds": int(w % 10800), "claimed": False, "granted_now": False,
                          "capped": False, "laps_settled": 0, "laps_granted": 0, "worked_seconds": w}],
            "worked_seconds_closed": w, "worked_seconds_open": int(open_seconds()), "streak_days": 9, "streak_includes_today": True, "measured_at": int(time.time())}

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
    return [{"user_id": u, "display_name": n, "avatar_url": None, "claude_input": t * 9 // 10, "claude_output": 0, "claude_cache_read": 0,
             "claude_cache_creation": 0, "codex_input": t - t * 9 // 10, "codex_output": 0, "total": t, "today_total": t // 31, "today_date": day(),
             "codex_cache_read": 0, "codex_account_month": None, "codex_effective": t - t * 9 // 10, "center": None} for (u, n, _), t in zip(PEOPLE, TOKENS)]

def account(_=None):
    shown = {"group": True, "global": True}
    return {"status": "ok", "user_id": ME, "display_name": NAME[ME], "display_name_pending": False, "providers": ["email"], "created_at": "2026-09-01T00:00:00+00:00", "age_confirmed": True,
            "can_create_team": True, "suspended": None, "is_admin": False, "rank": {"token": shown, "minigame": shown, "duel": shown}, "terms_version": "2026-12-19"}

def boot(_):
    return {"status": "ok", "contract": 1, "mode": "group", "gate": "off", "server_bundle": 9, "release": {"min_build": 1, "terms_version": "2026-12-19"},
            "features": {"groups_ui": True, "person_work": True, "team_chat": True, "global_rank": True, "chat_group_format": True, "chat_reactions": True, "team_photo": True},
            "me": {"can_create_team": True, "age_confirmed": True, "display_name_pending": False, "token_consent_needed": False, "terms_version": "2026-12-19"},
            "limits": {"teams_max": 5, "team_member_cap_default": 50}}

FOE = 6
MATCH = "7c000000-0000-4000-8000-000000000083"
def yut_empty(_):
    """판이 없을 때의 로비."""
    i = FOE
    return {"status": "ok", "server_now_ms": int(time.time() * 1000), "decision_ms": 15000, "max_invites": 6, "pieces_per_side": 4, "room_ttl_seconds": 600, "invites": [], "public_rooms": [],
            "me": {"room": None, "record": {"wins": 2, "games": 3}, "active_match_id": None},
            "users": [{"user_id": PEOPLE[i][0], "display_name": PEOPLE[i][1], "avatar_url": None, "character": PEOPLE[i][2], "badge": None, "center": None, "status_message": None, "capable": True,
                       "in_match": False, "team_ids": [], "focus_mode": False, "is_working": True}]}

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
        return {"id": MATCH, "seq": self.seq, "host": who(0), "legal": self.moves() if self.phase == "move" and self.turn == 0 else [], "phase": self.phase, "seats": [seat(0, 0), seat(1, FOE)],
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
            d = old(b); on = MATCH if m.winner is None else None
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

EMPTY = {"status": "ok", "items": []}
RPC = {
    "client_release": lambda b: {"status": "ok", "platform": "macos", "min_build": 1, "mode": "group", "gate": "off", "features": {"groups_ui": True, "social_login": False}},
    "app_bootstrap": boot, "game_switches": lambda b: {"status": "ok", "off": []}, "team_mine": lambda b: teams(), "team_status_board": lambda b: board(b["p_team_id"]), "work_tick_v2": tick,
    "my_work_state": lambda b: {"status": "ok", "server_now": iso(time.time()), "week_start": monday(), "open_session": opened(), "today_seconds": int(S["closed"]),
                                "week_seconds": int(S["week"]), "presence": "off_work", "stale": False, "last_auto_end": None},
    "away_sync": lambda b: away(), "my_account": account, "achievements_status": lambda b: achievements(), "weekly_work_status": lambda b: weekly(), "ultra_wallet_sync": lambda b: wallet(),
    "shop_state": lambda b: shop(), "token_usage_board": token_board, "app_notice_feed": lambda b: EMPTY, "team_chat_unread": lambda b: {**EMPTY, "quiet_hours": False},
    "app_user_directory": lambda b: [{"user_id": u, "display_name": n, "avatar_url": None, "is_working": i in ON, "can_receive_message": True, "center": None}
                                     for i, (u, n, _) in enumerate(PEOPLE) if i],
    "app_user_characters": lambda b: [{"user_id": u, "character": CHARACTER[u]} for u, _, _ in PEOPLE],
    "message_history_with_pokes": lambda b: [], "message_unread_summary": lambda b: {"status": "ok", "total": 0, "peers": []}, "message_reactions": lambda b: EMPTY,
    "take_pokes": lambda b: [], "list_blocks": lambda b: [], "todo_sync": lambda b: {**EMPTY, "watermark_ms": int(time.time() * 1000), "rejected": [], "full": False, "max": 200},
    "register_device": lambda b: {"status": "ok"}, "device_describe": lambda b: {"status": "ok"}, "region_gift_ensure": lambda b: {"status": "ok"},
    "feedback_list": lambda b: [], "feedback_reply_latest": lambda b: [], "megaphone_inbox": lambda b: [], "my_weekly_goal": lambda b: {"status": "ok", "hours": None},
    "character_gift_pending": lambda b: {"status": "ok", "gifts": []}, "minigame_board": lambda b: [], "minigame_yesterday_winner": lambda b: [], "gomoku_inbox": lambda b: [],
    "event_boss_state": lambda b: {"status": "off"}, "yut_ranking": lambda b: {"status": "ok", "rows": []},
}
RPC |= {n: yut_online(n, yut_empty if n == "yut_lobby" else None) for n in ("yut_lobby", "yut_state", "yut_throw", "yut_move", "yut_back", "yut_leave", "yut_react")}

def table(method, name):
    if method != "GET": return (201, []) if method == "POST" else (204, None)
    if name == "profiles":
        return 200, [{"id": ME, "display_name": NAME[ME], "avatar_url": None, "token_usage_public": True, "token_usage_collect": True, "minigame_public": True, "focus_mode": False,
                      "center": None, "status_message": None, "character": "aing", "display_name_changed_at": None}]
    if name == "memberships": return 200, [{"team_id": A, "role": "owner", "teams": {"name": "시험모임", "weekly_goal_hours": S["goal"]}}]
    return 200, []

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
    if path.startswith("/qa/yut-"): return 200, yut_control(path[8:])
    if path.startswith("/rest/v1/rpc/"):
        f = RPC.get(path[13:]); return (200, f(body)) if f else (404, {"code": "PGRST202", "message": "fake server"})
    if path.startswith("/rest/v1/"): return table(method, path[9:])
    return 400, {"error": "fake_server", "msg": "fake server"}

log_path = None
def note(**f):
    with lock, open(log_path, "a", encoding="utf-8") as log: log.write(json.dumps({"t": round(time.time(), 2), **f}, ensure_ascii=False) + "\n")

class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def any(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0)); path = self.path.split("?")[0]
        yut_wait(path.rsplit("/", 1)[1])
        try:
            if path == "/api/oauth/usage": status, out = 200, {"five_hour": {"utilization": 27.0, "resets_at": iso(time.time() + 2 * H)}, "seven_day": {"utilization": 41.0, "resets_at": iso(time.time() + 90 * H)}}
            else:
                with lock: status, out = answer(self.command, self.path, raw)
            note(method=self.command, path=path, status=status, **({"unknown": True} if status in (400, 404) and path != "/auth/v1/token" else {}))
        except Exception as error:
            status, out = 500, {"message": "fake server"}; note(method=self.command, path=path, status=500, error=repr(error)[:200])
        yut_late(path.rsplit("/", 1)[1])
        data = b"" if out is None else json.dumps(out, ensure_ascii=False).encode()
        self.send_response(status); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(data))); self.end_headers()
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
