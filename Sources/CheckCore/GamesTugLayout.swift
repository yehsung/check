import CoreGraphics

// 아잉 줄다리기 새 판 배치(디자인 확정 #d_GyLV4nDDYMBE ⑦ · 시안 `yut/design-1211/web2/tug.py`) — 순수 계산(맥 `swift test` 가 잰다).
// 밧줄은 판 왼쪽 끝에서 오른쪽 끝까지, 두 아잉이는 양 끝. 줄 자리(내 쪽 +, −line … line)만큼 **밧줄 · 리본 · 두 아잉이가 함께** 내 쪽(왼쪽)으로 간다
// (옛 판은 리본만 움직였다). 바닥 세 선(내 선 · 가운데 · 상대 선)은 제자리. 위 막대 빨간 점도 같은 칸 수.
package struct GamesTugLayout: Equatable, Sendable {
    package let width: CGFloat
    package let height: CGFloat
    /// 아잉이 크기 = 판 높이 × 이 값(폰 0.30 · 맥 0.44 — 맥 판은 낮고 넓다). 폭의 21% 를 넘지 않는다.
    package let figureRatio: CGFloat

    package init(width: CGFloat, height: CGFloat, figureRatio: CGFloat = 0.30) {
        self.width = width
        self.height = height
        self.figureRatio = figureRatio
    }

    /// 한 칸(줄 자리 1)의 폭 — 내 선 · 상대 선이 판 가운데에서 폭의 18% 떨어지게(다 끌어도 이긴 쪽 아잉이가 판 안에 남는다).
    package var unit: CGFloat { width * 0.18 / CGFloat(TugRules.line) }
    package var centerX: CGFloat { width / 2 }
    /// 바닥 위끝(하늘 62% · 마루 38%).
    package var floorTop: CGFloat { height * 0.62 }
    /// 밧줄 높이(마루 위끝 조금 위).
    package var ropeY: CGFloat { height * 0.50 }
    package var myLineX: CGFloat { centerX - CGFloat(TugRules.line) * unit }
    package var opponentLineX: CGFloat { centerX + CGFloat(TugRules.line) * unit }
    /// 아잉이 한 마리 크기.
    package var figure: CGFloat { min(height * figureRatio, width * 0.21) }

    /// 줄 자리 → 왼쪽으로 옮길 거리(선 밖으로는 안 간다).
    package func shift(_ position: Int) -> CGFloat {
        CGFloat(max(-TugRules.line, min(TugRules.line, position))) * unit
    }

    package func ribbonX(_ position: Int) -> CGFloat { centerX - shift(position) }
    /// 아잉이는 제 선 조금 안쪽(폭의 29% · 71%)에서 시작한다 — 다 끌어도 이긴 쪽 몸이 판 안에 남고, 진 쪽은 가운데 너머로 끌려온다.
    package func myFigureX(_ position: Int) -> CGFloat { width * 0.29 - shift(position) }
    package func opponentFigureX(_ position: Int) -> CGFloat { width * 0.71 - shift(position) }
    /// 머리 위 힘 글 높이.
    package var labelY: CGFloat { ropeY - figure * 0.78 }
}

/// 위 막대(점수 아래 — 빨간 점 = 리본 자리). 막대 양 끝 띠 = 내 선 · 상대 선 너머.
package struct GamesTugBarLayout: Equatable, Sendable {
    package let width: CGFloat

    package init(width: CGFloat) { self.width = width }

    /// 가운데에서 선까지(막대 폭의 0.4).
    package var reach: CGFloat { width * 0.4 }
    package func dotX(_ position: Int) -> CGFloat {
        width / 2 - CGFloat(max(-TugRules.line, min(TugRules.line, position))) / CGFloat(TugRules.line) * reach
    }
    package var zoneWidth: CGFloat { width / 2 - reach }
}

/// 박자 점 줄 — 최근 `count` 박자(끝난 것 = 맞춤/빗나감, 안 온 것 = 빈 점).
package enum GamesTugBeatDots {
    package enum Dot: Equatable, Sendable { case hit, missed, upcoming }

    /// 앞으로 올 박자는 적어도 셋(남은 만큼) 보이고, 나머지 자리는 가장 최근에 끝난 박자들.
    package static func dots(_ grades: [TugRules.Grade], count: Int = 12) -> [Dot] {
        let remaining = max(0, TugRules.beats - grades.count)
        let upcoming = min(remaining, max(count - grades.count, min(3, count)))
        let closed = grades.suffix(max(0, count - upcoming)).map { $0 == .miss ? Dot.missed : Dot.hit }
        return closed + Array(repeating: .upcoming, count: count - closed.count)
    }

    /// '박자 맞춤 n/k' — 끝난 박자 가운데 빗나가지 않은 수.
    package static func hitCount(_ grades: [TugRules.Grade]) -> Int { grades.filter { $0 != .miss }.count }
}
