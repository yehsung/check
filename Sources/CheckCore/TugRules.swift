import Foundation

// 아잉 줄다리기 판 규칙(tug/SPEC.md §1) — 서버 초안 `tug__beat_at` · `tug__bound` · `tug__power` · `tug__judge` 와 **글자 그대로 같은 식**.
// 같은 판정 표(Tests/checkTests/Fixtures/tug/judge.tsv — 서버 하네스 t_00_rules 가 같은 파일)를 앱 시험 TugRulesTests 가 잰다.
// 시각은 모두 판 시작(`start_at`) 기준 밀리초 정수. 박자 번호 k 는 0부터.

package nonisolated enum TugRules {
    /// 박자 수(k = 0 … 40).
    package static let beats = 41
    /// 줄 끝 선 — 처음 |pos| ≥ 15 인 박자에서 끝.
    package static let line = 15
    /// 판 길이(ms) — 마지막 박자 19250 + 750.
    package static let durationMs = 20_000
    package static let countdownMs = 3_000
    /// 첫 박자 시각.
    package static let firstBeatMs = 500
    /// 처음 · 마지막 박자 바깥 창(ms).
    package static let edgeMs = 250
    /// 서버가 받는 어긋남 범위(±250).
    package static let maxOffsetMs = 250
    package static let maxExtras = 30
    /// 이보다 가까운 두 누름은 하나로 본다(사람 손으로 못 내는 빠르기 — 자동 누르기 거르기).
    package static let debounceMs = 40

    /// 박자 k 앞 간격(k ≥ 1): k ≤ 23 은 500, 그 뒤 10ms 씩 줄어 400 에서 멈춘다.
    package static func interval(_ k: Int) -> Int { k <= 23 ? 500 : max(400, 500 - 10 * (k - 23)) }

    package static let beatTimes: [Int] = {
        var times = [firstBeatMs]
        for k in 1..<beats { times.append(times[k - 1] + interval(k)) }
        return times
    }()

    package static func beatAt(_ k: Int) -> Int {
        guard k >= 0 else { return firstBeatMs }
        return k < beats ? beatTimes[k] : beatTimes[beats - 1]
    }

    /// 박자 k 에 드는 누름의 윗경계(포함). k < 0 은 첫 박자 앞 경계.
    package static func bound(_ k: Int) -> Int {
        if k < 0 { return beatTimes[0] - edgeMs }
        if k >= beats - 1 { return beatTimes[beats - 1] + edgeMs }
        return beatTimes[k] + (beatTimes[k + 1] - beatTimes[k]) / 2
    }

    /// 시작 뒤 `elapsedMs` 까지 경계가 지난(더는 바뀌지 않는) 박자 수.
    package static func beatsClosed(elapsedMs: Int) -> Int {
        var n = 0
        while n < beats, bound(n) <= elapsedMs { n += 1 }
        return n
    }

    /// 누른 시각 → 박자 번호(범위 밖이면 nil).
    package static func beatIndex(forPressAt ms: Int) -> Int? {
        guard ms > bound(-1), ms <= bound(beats - 1) else { return nil }
        var k = 0
        while ms > bound(k) { k += 1 }
        return k
    }

    package static func base(_ hit: Int?) -> Int {
        guard let hit else { return 0 }
        let a = abs(hit)
        if a <= 60 { return 3 }
        if a <= 120 { return 2 }
        if a <= 200 { return 1 }
        return 0
    }

    package static func power(hit: Int?, extra: Int) -> Int { max(0, base(hit) - extra) }

    /// 누름 목록(판 시작 기준 ms) → 41칸 (hits, extras). 서버로 보내는 값의 정본.
    package static func resolve(presses: [Int]) -> (hits: [Int?], extras: [Int]) {
        var hits = [Int?](repeating: nil, count: beats)
        var counts = [Int](repeating: 0, count: beats)
        for p in presses {
            guard let k = beatIndex(forPressAt: p) else { continue }
            let off = p - beatTimes[k]
            counts[k] += 1
            if let current = hits[k] {
                if abs(off) < abs(current) { hits[k] = off }
            } else {
                hits[k] = off
            }
        }
        return (hits, counts.map { max(0, $0 - 1) })
    }

    package enum Result: String, Equatable, Sendable {
        case challengerWin = "challenger_win", opponentWin = "opponent_win", draw, none
    }

    package enum Reason: String, Equatable, Sendable { case pull, time, none }

    // MARK: 세 판 두 판(대표 #d_6SQBVdnxN5ur "한 판 20초 그대로, 세 판 중 두 판 이기기" · #d_kH9fVK4xqz7l "비긴 판도 한 판으로 치고, 세 판 끝나 같으면 비김")

    /// 한 대결의 판 수 — 서버 `tug_rounds` 와 같다. 먼저 두 판을 이기면 끝 · 세 판 뒤 이긴 판 수가 같으면 비김(판돈 환불).
    package static let rounds = 3
    /// 판 사이 쉼(ms) — 서버 `tug_round_break_ms` 와 같다. 서버가 판 끝을 안 순간부터 다음 판 시작까지(점수 · 3초 세기 포함).
    package static let roundBreakMs = 4_000

    /// 세 판 승부 — 서버 `tug__rounds_judge` · 기준 `gen_judge.rounds_result`(fixtures `rounds.tsv`)와 같다.
    /// results 는 끝난 판마다 challengerWin · opponentWin · draw(none 은 세지 않는다).
    package static func roundsResult(_ results: [Result], rounds: Int = TugRules.rounds) -> Result {
        let need = rounds / 2 + 1
        let played = results.filter { $0 != .none }
        let c = played.filter { $0 == .challengerWin }.count
        let o = played.filter { $0 == .opponentWin }.count
        if c >= need { return .challengerWin }
        if o >= need { return .opponentWin }
        if played.count >= rounds { return c > o ? .challengerWin : (o > c ? .opponentWin : .draw) }
        return .none
    }

    package struct Judgement: Equatable, Sendable {
        package var result: Result
        package var reason: Reason
        /// 결판 박자(pull) · 40(time) · −1(없음).
        package var beat: Int
        /// 그 시점 줄 자리(+ = 신청자 쪽).
        package var pos: Int
    }

    /// 판정 — 서버 `tug__judge` 와 같다. `final` 이 아니면 두 배열이 **둘 다 있는** 박자까지만 본다.
    package static func judge(challengerHits hc: [Int?], challengerExtras ec: [Int],
                              opponentHits ho: [Int?], opponentExtras eo: [Int], final: Bool) -> Judgement {
        let nc = min(hc.count, ec.count)
        let no = min(ho.count, eo.count)
        let upto = final ? beats : min(nc, no, beats)
        var pos = 0
        for k in 0..<upto {
            let pc = k < nc ? power(hit: hc[k], extra: ec[k]) : 0
            let po = k < no ? power(hit: ho[k], extra: eo[k]) : 0
            pos += pc - po
            if pos >= line { return Judgement(result: .challengerWin, reason: .pull, beat: k, pos: pos) }
            if pos <= -line { return Judgement(result: .opponentWin, reason: .pull, beat: k, pos: pos) }
        }
        if final || (nc >= beats && no >= beats) {
            if pos > 0 { return Judgement(result: .challengerWin, reason: .time, beat: beats - 1, pos: pos) }
            if pos < 0 { return Judgement(result: .opponentWin, reason: .time, beat: beats - 1, pos: pos) }
            return Judgement(result: .draw, reason: .time, beat: beats - 1, pos: 0)
        }
        return Judgement(result: .none, reason: .none, beat: -1, pos: pos)
    }

    /// 화면용 줄 자리(내 쪽 +) — 끝나지 않은 박자도 아는 만큼 더한다(내 것과 상대 것의 길이가 달라도 된다). 선 밖으로는 안 나간다.
    package static func displayPosition(myHits: [Int?], myExtras: [Int], opponentHits: [Int?], opponentExtras: [Int]) -> Int {
        var pos = 0
        for k in 0..<min(myHits.count, myExtras.count, beats) { pos += power(hit: myHits[k], extra: myExtras[k]) }
        for k in 0..<min(opponentHits.count, opponentExtras.count, beats) { pos -= power(hit: opponentHits[k], extra: opponentExtras[k]) }
        return max(-line, min(line, pos))
    }

    /// 박자 하나의 이름표(화면 '영차!' 글자 · 색).
    package enum Grade: Equatable, Sendable { case great, good, ok, miss, slip }

    package static func grade(hit: Int?, extra: Int) -> Grade {
        if extra > 0, base(hit) > 0 { return .slip }
        switch base(hit) {
        case 3: return .great
        case 2: return .good
        case 1: return .ok
        default: return .miss
        }
    }
}

/// 한 판 동안의 내 누름 장부(판 시작 기준 ms). 키 반복은 부르는 쪽(창)이 거르고, 40ms 안 연타는 여기서 거른다.
package nonisolated struct TugPressLog: Equatable, Sendable {
    package private(set) var presses: [Int] = []

    package init(presses: [Int] = []) { self.presses = presses }

    /// 한 번 누름. 받았으면 true(범위 밖 · 너무 빠른 연타는 false).
    @discardableResult
    package mutating func press(atMs ms: Int) -> Bool {
        guard TugRules.beatIndex(forPressAt: ms) != nil else { return false }
        if let last = presses.last, ms - last < TugRules.debounceMs { return false }
        presses.append(ms)
        return true
    }

    /// 경계가 지난 박자까지의 (hits, extras) — 서버 보고 · 방송에 싣는 값(앞부분은 바뀌지 않는다).
    package func closed(elapsedMs: Int) -> (hits: [Int?], extras: [Int]) {
        let n = TugRules.beatsClosed(elapsedMs: elapsedMs)
        let all = TugRules.resolve(presses: presses)
        return (Array(all.hits.prefix(n)), Array(all.extras.prefix(n)))
    }

    /// 지금 박자까지(아직 열려 있는 박자 포함) — 화면이 내 힘을 곧바로 그리는 값.
    package func open(elapsedMs: Int) -> (hits: [Int?], extras: [Int]) {
        let all = TugRules.resolve(presses: presses)
        var n = TugRules.beatsClosed(elapsedMs: elapsedMs)
        if n < TugRules.beats, let last = presses.last, TugRules.beatIndex(forPressAt: last) == n { n += 1 }
        return (Array(all.hits.prefix(n)), Array(all.extras.prefix(n)))
    }
}
