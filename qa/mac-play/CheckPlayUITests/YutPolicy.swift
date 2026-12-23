import Foundation

/// 윷놀이 한 판의 수 고르기 — 상태 글의 `legal` 만 보고 정한다(판마다 같다). 조작 가짓수가 다 나오게 고른다:
/// 잡기 · 업기 → 나가기 → 나중에 나온 결과 먼저 → 새 말과 판 위 말을 번갈아.
struct YutPlayMove: Equatable {
    let source: Int, result: Int, to: Int, captures: Int, stacks: Int
    var exits: Bool { to == 99 }
}

enum YutPolicy {
    static let home = -1

    static func moves(_ text: String) -> [YutPlayMove] {
        text.split(separator: ";").compactMap { part in
            let n = part.split(separator: ",").compactMap { Int($0) }
            return n.count == 5 ? YutPlayMove(source: n[0], result: n[1], to: n[2], captures: n[3], stacks: n[4]) : nil
        }
    }

    /// `pending` = 쌓인 결과(나온 차례), `turn` = 내가 옮긴 횟수.
    static func choose(_ all: [YutPlayMove], pending: [Int], turn: Int) -> YutPlayMove? {
        // 나가는 결과가 여럿이면 화면은 가장 작은 결과 하나만 보여 준다.
        let shown = all.filter { m in !m.exits || !all.contains { $0.source == m.source && $0.exits && $0.result < m.result } }
        func best(_ ms: [YutPlayMove]) -> YutPlayMove? { ms.sorted { ($0.source, $0.result) > ($1.source, $1.result) }.first }
        if let m = best(shown.filter { $0.captures > 0 }) { return m }
        if let m = best(shown.filter { $0.stacks > 0 }) { return m }
        if let m = best(shown.filter(\.exits)) { return m }
        var pool = shown
        if let first = pending.first, pending.contains(where: { $0 != first }) {
            let later = shown.filter { $0.result != first }
            if !later.isEmpty { pool = later }
        }
        let new = pool.filter { $0.source == home }, onBoard = pool.filter { $0.source != home }
        return turn % 2 == 0 ? best(new) ?? best(onBoard) : best(onBoard) ?? best(new)
    }
}
