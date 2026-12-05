import Foundation
import Testing
@testable import CheckCore

// 아잉 줄다리기 판 규칙 시험(tug/SPEC.md §1). 표 `Fixtures/tug/*.tsv` 는 tug/fixtures/gen_judge.py(세 번째 구현 — 기준)가 만들고,
// 서버 하네스 시험 t_00_rules.sql 이 **같은 표**를 서버 `tug__judge` · `tug__bound` 로 잰다. 앱과 서버가 판정을 다르게 하면 여기서 빨개진다.

private let trFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/tug")

private func trRows(_ name: String) throws -> [[String]] {
    try String(contentsOf: trFolder.appendingPathComponent(name), encoding: .utf8)
        .split(separator: "\n").map(String.init)
        .filter { !$0.hasPrefix("#") && !$0.isEmpty }
        .map { $0.components(separatedBy: "\t") }
}

private func trInts(_ field: String) -> [Int] { field == "-" ? [] : field.split(separator: ",").map { Int($0)! } }
private func trOptionals(_ field: String) -> [Int?] {
    field == "-" ? [] : field.split(separator: ",").map { $0 == "n" ? nil : Int($0)! }
}

@Suite("아잉 줄다리기 규칙 — 서버와 같은 표")
struct V03xxTugRulesTests {
    @Test("박자 시각 · 경계 41줄이 표와 같다(0.5초 · 12초 뒤 빨라짐 · 마지막 19250)")
    func scheduleMatchesTable() throws {
        let rows = try trRows("schedule.tsv")
        #expect(rows.count == TugRules.beats)
        for row in rows {
            let k = Int(row[0])!
            #expect(TugRules.beatAt(k) == Int(row[1])!, "t(\(k))")
            #expect(TugRules.bound(k) == Int(row[2])!, "m(\(k))")
        }
        #expect(TugRules.bound(-1) == 250 && TugRules.beatAt(40) == 19_250 && TugRules.bound(40) == 19_500)
        #expect(TugRules.durationMs == 20_000 && TugRules.line == 15 && TugRules.beats == 41)
    }

    @Test("판정 75줄이 표와 같다(pull · time · 결판 없음 · 경계 어긋남 · 미끄러짐 · 무작위)")
    func judgeMatchesTable() throws {
        let rows = try trRows("judge.tsv")
        #expect(rows.count >= 70)
        for row in rows {
            let verdict = TugRules.judge(challengerHits: trOptionals(row[2]), challengerExtras: trInts(row[3]),
                                         opponentHits: trOptionals(row[4]), opponentExtras: trInts(row[5]), final: row[1] == "1")
            #expect(verdict.result.rawValue == row[6] && verdict.reason.rawValue == row[7]
                    && verdict.beat == Int(row[8])! && verdict.pos == Int(row[9])!, "\(row[0]) → \(verdict)")
        }
    }

    @Test("누름 → 박자 32줄이 표와 같다(가까운 박자 · 경계 포함 · 범위 밖 버림 · 더 누른 수)")
    func pressAssignmentMatchesTable() throws {
        for row in try trRows("assign.tsv") {
            let resolved = TugRules.resolve(presses: trInts(row[0]))
            #expect(resolved.hits == trOptionals(row[1]) && resolved.extras == trInts(row[2]), "presses \(row[0].prefix(60))")
        }
    }

    @Test("힘 · 이름표: 60 · 120 · 200ms 문턱, 더 누르면 미끄러짐")
    func powerAndGrades() {
        #expect(TugRules.power(hit: 60, extra: 0) == 3 && TugRules.power(hit: -61, extra: 0) == 2)
        #expect(TugRules.power(hit: 120, extra: 0) == 2 && TugRules.power(hit: 121, extra: 0) == 1)
        #expect(TugRules.power(hit: 200, extra: 0) == 1 && TugRules.power(hit: 201, extra: 0) == 0 && TugRules.power(hit: nil, extra: 0) == 0)
        #expect(TugRules.power(hit: 0, extra: 2) == 1 && TugRules.power(hit: 0, extra: 5) == 0)
        #expect(TugRules.grade(hit: 10, extra: 0) == .great && TugRules.grade(hit: 100, extra: 0) == .good)
        #expect(TugRules.grade(hit: 180, extra: 0) == .ok && TugRules.grade(hit: nil, extra: 0) == .miss)
        #expect(TugRules.grade(hit: 0, extra: 1) == .slip)
    }

    @Test("누름 장부: 40ms 안 연타는 하나 · 범위 밖은 안 셈 · 닫힌 박자만 보고 · 열린 박자는 화면")
    func pressLog() {
        var log = TugPressLog()
        let taken = [log.press(atMs: 495), log.press(atMs: 520), log.press(atMs: 1_010), log.press(atMs: 100), log.press(atMs: 19_600)]
        // 25ms 뒤 = 자동 누르기로 보고 버림 · 첫 박자 창 앞 · 마지막 박자 창 뒤는 안 셈.
        #expect(taken == [true, false, true, false, false])
        #expect(log.presses == [495, 1_010])
        let early = log.closed(elapsedMs: 1_100)
        #expect(early.hits == [-5] && early.extras == [0], "박자 1(1000)의 창은 1250 까지 열려 있다")
        let open = log.open(elapsedMs: 1_100)
        #expect(open.hits == [-5, 10], "화면은 열린 박자의 누름도 곧바로 그린다")
        #expect(log.closed(elapsedMs: 1_250).hits == [-5, 10])
    }

    @Test("화면 줄 자리는 내 쪽이 + · 선 밖으로 안 나간다")
    func displayPosition() {
        let mine: [Int?] = Array(repeating: 0, count: 8)
        let none = Array(repeating: 0, count: 8)
        #expect(TugRules.displayPosition(myHits: mine, myExtras: none, opponentHits: [], opponentExtras: []) == 15)
        #expect(TugRules.displayPosition(myHits: [nil], myExtras: [0], opponentHits: [0, 0], opponentExtras: [0, 0]) == -6)
    }

    @Test("연습 컴퓨터: 같은 씨앗 = 같은 판 · 누름은 제 박자 창 안 · 어려움이 쉬움보다 세다")
    func botLevels() {
        #expect(TugBot.presses(level: .normal, seed: 42) == TugBot.presses(level: .normal, seed: 42))
        #expect(TugBot.presses(level: .normal, seed: 42) != TugBot.presses(level: .normal, seed: 43))
        func power(_ level: TugBotLevel, _ seed: UInt64) -> Int {
            let r = TugRules.resolve(presses: TugBot.presses(level: level, seed: seed))
            return zip(r.hits, r.extras).reduce(0) { $0 + TugRules.power(hit: $1.0, extra: $1.1) }
        }
        var easy = 0, normal = 0, hard = 0
        for seed in UInt64(1)...40 {
            easy += power(.easy, seed)
            normal += power(.normal, seed)
            hard += power(.hard, seed)
            for p in TugBot.presses(level: .hard, seed: seed) { #expect(TugRules.beatIndex(forPressAt: p) != nil) }
        }
        #expect(easy < normal && normal < hard, "쉬움 \(easy) · 보통 \(normal) · 어려움 \(hard)")
        #expect(hard / 40 < TugRules.beats * 3, "어려움도 41박자 모두 영차는 아니다")
    }

    @Test("방송 한 장: 보내는 본문을 받는 해석이 그대로 읽는다 · 범위 밖은 버린다")
    func frameRoundTrip() throws {
        let frame = TugFrame(sender: "u-1", seq: 3, hits: [0, nil, -40], extras: [0, 0, 1])
        let data = try JSONSerialization.data(withJSONObject: frame.payload)
        let back = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(TugFrame.decode(payload: back) == .success(frame))
        var bad = back
        bad["h"] = [300]
        bad["e"] = [0]
        #expect(TugFrame.decode(payload: bad) == .failure(.outOfRange))
        bad = back
        bad["v"] = 2
        #expect(TugFrame.decode(payload: bad) == .failure(.unknownVersion))
        #expect(TugFrameWire.isFrameTopic("tug:abc") && !TugFrameWire.isFrameTopic("poke:abc") && !TugFrameWire.isFrameTopic("tug:"))
    }
}
