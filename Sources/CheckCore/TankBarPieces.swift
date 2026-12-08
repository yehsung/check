// MARK: - 아잉 탱크 — 막대 벽(K) 칸마다 그릴 조각 · 방향(맥 · 아이폰 · 안드로이드가 같은 규칙)
//
// 그림 두 장(12-08 제미나이, `.claude/minigames-1206/tank/art-v6/design/tools/cut_pieces.py`):
//   · bar_solid_end — 둥근 끝이 왼쪽(서쪽)인 막대 끝 한 칸. 오른쪽 면은 잘린 면이라 옆 칸과 이어진다.
//   · bar_solid_mid — 왼쪽 · 오른쪽 모두 잘린 면인 막대 가운데 한 칸(가로).
// 그림의 그늘(아래쪽 테가 조금 더 짙다)이 뒤집히면 이음매가 보여서, 반대쪽 끝은 180° 돌리지 않고 거울로 뒤집는다.
//   가로: 왼쪽 끝 = 그대로 · 오른쪽 끝 = 좌우 거울 · 가운데 = 그대로.
//   세로: 그림을 시계 방향 90° 돌린다(둥근 끝이 위). 위쪽 끝 = 돌린 그대로 · 아래쪽 끝 = 돌린 뒤 상하 거울 · 가운데 = 돌린 그대로.
// 이웃 K 가 없는 외톨이 칸은 한 칸 블록 그림(block_solid)으로 그린다(지금 20판에는 없다 — 시험이 센다).
// 가로 · 세로 이웃이 함께 있는 칸(꺾인 막대)은 가로로 본다(지금 20판에는 없다).
// 골든: contract/golden/tank/bars.json — 20판 막대 칸마다 조각을 적어 두고 세 기기가 같은지 잰다.

package struct TankBarPiece: Equatable, Sendable {
    package enum Shape: String, Sendable { case single, end, mid }

    package let shape: Shape
    /// 세로 막대(그림을 시계 방향 90° 돌려 그린다).
    package let vertical: Bool
    /// 끝 조각만: 가로면 오른쪽 끝(좌우 거울), 세로면 아래쪽 끝(돌린 뒤 상하 거울).
    package let flip: Bool
    /// 왼쪽(가로) · 위쪽(세로) 이웃 K 와 이어진다.
    package let joinLow: Bool
    /// 오른쪽(가로) · 아래쪽(세로) 이웃 K 와 이어진다.
    package let joinHigh: Bool

    package init(shape: Shape, vertical: Bool, flip: Bool, joinLow: Bool, joinHigh: Bool) {
        self.shape = shape
        self.vertical = vertical
        self.flip = flip
        self.joinLow = joinLow
        self.joinHigh = joinHigh
    }

    /// 그림 자리(돌리기 · 거울 전, 가로 그림 기준)의 왼쪽 면이 이웃과 이어지는가 — 이음매를 덮으려 그쪽으로 조금 넓혀 그린다.
    package var joinsImageLeft: Bool { flip ? joinHigh : joinLow }
    /// 그림 자리의 오른쪽 면이 이웃과 이어지는가.
    package var joinsImageRight: Bool { flip ? joinLow : joinHigh }

    /// 골든 · 시험 글자: "single" · "end-h" · "end-h-flip" · "mid-v" 꼴.
    package var code: String {
        if shape == .single { return "single" }
        return shape.rawValue + (vertical ? "-v" : "-h") + (flip ? "-flip" : "")
    }
}

package enum TankBarRule {
    /// 이음매를 덮으려 이어지는 쪽으로 더 그리는 폭(화면 pt). 가운데 그림은 고른 면이라 보이지 않는다.
    package static let seamOverlap = 0.5

    /// 칸 c(값 2 = K)를 그릴 조각. K 가 아니면 nil.
    package static func piece(cells: [Int], at c: Int) -> TankBarPiece? {
        guard c >= 0, c < cells.count, cells[c] == 2 else { return nil }
        let x = c % TankConst.cols, y = c / TankConst.cols
        func isBar(_ dx: Int, _ dy: Int) -> Bool {
            let nx = x + dx, ny = y + dy
            guard nx >= 0, nx < TankConst.cols, ny >= 0, ny < TankConst.rows else { return false }
            let n = ny * TankConst.cols + nx
            return n < cells.count && cells[n] == 2
        }
        let left = isBar(-1, 0), right = isBar(1, 0), up = isBar(0, -1), down = isBar(0, 1)
        if left || right {
            return make(low: left, high: right, vertical: false)
        }
        if up || down {
            return make(low: up, high: down, vertical: true)
        }
        return TankBarPiece(shape: .single, vertical: false, flip: false, joinLow: false, joinHigh: false)
    }

    private static func make(low: Bool, high: Bool, vertical: Bool) -> TankBarPiece {
        if low && high {
            return TankBarPiece(shape: .mid, vertical: vertical, flip: false, joinLow: true, joinHigh: true)
        }
        // 한쪽만 이어짐 = 끝. 왼쪽(위쪽) 끝은 그림 그대로(둥근 끝이 바깥), 오른쪽(아래쪽) 끝은 거울.
        return TankBarPiece(shape: .end, vertical: vertical, flip: low, joinLow: low, joinHigh: high)
    }
}
