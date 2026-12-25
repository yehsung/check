"""frames.bin 을 읽어 장 간격 · 화면 박자마다의 새 그림 · 움직인 거리의 고르기 · 누른 뒤 그려질 때까지를 적는다. 쓰는 법: analyze.py <실행 폴더>..."""
import bisect, math, os, statistics as st, struct, sys


def rows(path):
    data = open(path, "rb").read(); n = len(data) // 32
    return [struct.unpack_from("<4d", data, i * 32) for i in range(n)]


def q(v, p):
    s = sorted(v); return s[min(len(s) - 1, int(len(s) * p))] if s else float("nan")


def one(d):
    r = rows(d + "/frames.bin"); draws = [x for x in r if x[0] == 2]; ticks = [x for x in r if x[0] == 1]; vs = [x for x in r if x[0] == 3]; press = [x for x in r if x[0] == 4]
    print("==", os.path.basename(d), open(d + "/meta.txt").read().strip() if os.path.exists(d + "/meta.txt") else "meta 없음")
    vg = [(b[1] - a[1]) * 1000 for a, b in zip(vs, vs[1:])]; period = st.median(vg) if vg else 16.667
    print("  화면 박자 %d번 · 가운데 %.2fms · 늦은 5%% %.2f · 1%% %.2f" % (len(vs), period, q(vg, .95), q(vg, .99)))
    changed, seen = [], None   # 판 값이 바뀐 그림만 '새 그림'이다(누르면 같은 값으로 한 번 더 그린다)
    for x in draws:
        if x[2] != seen: changed.append(x[1]); seen = x[2]
    # 쉬지 않고 움직인 토막: 새 판이면 끊고, 0.2초 넘게 멈추면 멈춤으로 센 뒤 끊는다. 값이 그대로인 틱(부딪힌 뒤)은 뺀다.
    runs, cur, stops = [], [], []
    for x in ticks:
        if cur and x[3] == cur[-1][3]: continue
        if cur and (x[1] - cur[-1][1] > .2 or x[3] < cur[-1][3]):
            if x[3] >= cur[-1][3]: stops.append((x[1] - cur[-1][1]) * 1000)
            runs.append(cur); cur = []
        cur.append(x)
    runs = [c for c in runs + [cur] if len(c) > 30]
    at = [(b[1] - a[1]) * 1000 for c in runs for a, b in zip(c, c[1:])]
    date = [(b[2] - a[2]) * 1000 for c in runs for a, b in zip(c, c[1:])]
    if not at: print("  움직인 토막 없음"); return
    print("  0.2초 넘게 멈춘 일 %d번 %s%s" % (len(stops), [round(x) for x in stops[:6]], " (멈춤 시험이 들어 있음)" if "full" in d else ""))
    m = st.median(at)
    print("  장 %d · 받은 간격 가운데 %.2f · 늦은 5%% %.2f · 1%% %.2f · 최대 %.1f · 1.5배 넘게 늘어짐 %.2f%% · 절반보다 짧음 %.2f%%" % (len(at), m, q(at, .95), q(at, .99), max(at), 100 * sum(x > 1.5 * m for x in at) / len(at), 100 * sum(x < .5 * m for x in at) / len(at)))
    dm = st.median(date)
    print("  그 장의 시각 간격 가운데 %.2f · 늦은 1%% %.2f · 1.5배 넘음 %.2f%% · 절반보다 짧음 %.2f%%" % (dm, q(date, .99), 100 * sum(x > 1.5 * dm for x in date) / len(date), 100 * sum(x < .5 * dm for x in date) / len(date)))
    long = [i for i, x in enumerate(at) if x > 1.5 * m]; gaps = [b - a for a, b in zip(long, long[1:])]
    if gaps: print("  늘어진 장 사이의 장 수: 가운데 %d · 처음 열둘 %s" % (st.median(gaps), gaps[:12]))
    # 화면 박자 하나마다 새 그림이 몇 장이었나
    times = [x[2] for x in vs]; zero = many = one_ = 0; P0 = period / 1000
    # 칸의 가장자리가 그리는 때와 겹치면 조금만 떨려도 0/2 로 갈린다 — 그리는 때가 칸 한가운데 오게 민다(위상은 둥글게 평균).
    ph = []
    for y in changed:
        i = bisect.bisect_right(times, y) - 1
        if 0 <= i < len(times) - 1 and y - times[i] < 1.5 * P0: ph.append((y - times[i]) / P0 * 2 * math.pi)
    turn = math.atan2(sum(map(math.sin, ph)), sum(map(math.cos, ph))) / (2 * math.pi) * P0 if ph else 0
    times = [x + turn + P0 / 2 for x in times]
    for c in runs:
        a, b = c[2][1], c[-2][1]
        for s, e in zip(times, times[1:]):
            if s < a or e > b or e - s > 1.5 * P0: continue
            k = bisect.bisect_left(changed, e) - bisect.bisect_left(changed, s)
            zero += k == 0; one_ += k == 1; many += k > 1
    total = zero + one_ + many
    if total: print("  화면 박자마다 새 그림: 없음 %.2f%% · 한 장 %.2f%% · 두 장 넘게 %.2f%% (박자 %d)" % (100 * zero / total, 100 * one_ / total, 100 * many / total, total))
    # 누른 때 → 게임이 들은 때 → 그 뒤 첫 그림
    # '움직인 그림'은 판 값이 바뀐 첫 그림이다. 화면에 실제로 보이는 것은 여기서 한두 박자 더 뒤다(그 시간은 못 잰다).
    hear = [(x[1] - x[2]) * 1000 for x in press if x[2] > 0]; show = []
    for x in press:
        i = bisect.bisect_right(changed, x[1])
        if x[2] > 0 and i < len(changed) and changed[i] - x[1] < .3: show.append((changed[i] - x[2]) * 1000)
    if hear and show: print("  누름 %d번(때를 아는 것 %d) · 들을 때까지 가운데 %.1f · 늦은 5%% %.1f · 움직인 그림까지 가운데 %.1f · 늦은 5%% %.1f · 최대 %.1f ms" % (len(press), len(hear), st.median(hear), q(hear, .95), st.median(show), q(show, .95), max(show)))
    # 누른 바로 뒤(0.05초)의 장과 나머지
    P = [x[1] for x in press]; near, far, k = [], [], 0
    for c in runs:
        for a, b in zip(c, c[1:]):
            while k < len(P) and P[k] < a[1] - .05: k += 1
            (near if k < len(P) and P[k] <= b[1] else far).append((b[1] - a[1]) * 1000)
        k = 0
    if near and far: print("  누른 바로 뒤 장 %d: 늦은 5%% %.2f · 1.5배 넘음 %.2f%% / 나머지 %d: %.2f · %.2f%%" % (len(near), q(near, .95), 100 * sum(x > 1.5 * m for x in near) / len(near), len(far), q(far, .95), 100 * sum(x > 1.5 * m for x in far) / len(far)))


for d in sys.argv[1:]:
    try: one(d)
    except Exception as e: print("==", os.path.basename(d), "못 읽음:", repr(e))
