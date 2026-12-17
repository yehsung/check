// MARK: - 아잉 탱크 — 몰기(한 틱 이동 · 줄 맞춤 도움) · 1:1 엔진이 쓴다(12-18 조작 고침)
//
// 대표 제보(12-12 · 맥 0.4.6 혼자 판): "총을 발사하면 특정 조건에서 계속 양옆으로만 이동되고 위아래로 이동이 안되기도 하고
// 아무것도 안눌렀는데 막 위로 이동하기도 하고". 혼자 판 `TankEngine.moveMe` 의 모서리 도움에는 두 구멍이 있었다
// (시험 `TankDriveControlTests` 의 '기준선'이 옛 코드에서 빨간 것을 잰다):
//   ① 탱크 중심이 든 줄(칸 한 줄)이 앞으로 열려 있어도, 줄 가운데와 어긋남이 300u 를 넘으면 위를 눌러도 아무 일이 없었다
//      ("위아래로 이동이 안 된다" — 옆으로 손수 맞춰야 갔다).
//   ② 막은 것이 블록이 아니라 다른 탱크여도 옆으로 밀었다(앞으로는 끝내 못 가는데 옆으로만 미끄러짐).
// 남은 하나("아무것도 안 눌렀는데 위로 감")는 엔진이 아니라 키 뗌을 잃은 입력 층이다 — `TankMoveLatch`(나중 누름 우선 · 실제 눌림 맞추기).
//
// 여기 규칙(세 기기 같음 — 정수만, 실수 · 벽시계 · 난수 없음):
//   (가) 이동 비트가 0 이면 자리는 그대로다. 쏘기 · 맞기 · 지뢰는 자리를 안 바꾼다(이 함수는 이동 비트만 받는다).
//   (나) 누른 쪽으로 갈 수 있으면 그쪽으로만 간다. 벽 · 탱크 앞에서는 닿을 때까지 붙는다(틈 없이 — 이분 탐색).
//   (다) 한 쪽만 누르고 **벽에** 막혔을 때만 옆으로 민다: 탱크 중심이 든 줄이 누른 쪽으로 열려 있으면 그 줄에 들어맞을 때까지
//        (어긋남 152u 이하가 될 때까지) 틱마다 최대 30u. 옆으로 가는 길은 늘 360u 이하다(중심이 그 줄 안에 있으므로).
//        다른 탱크에 막혔을 때 · 판 끝 · 그 줄도 막혔을 때(상대가 그 줄에 서 있을 때 포함) · 옆으로 가는 길을 탱크가 막을 때는
//        아무 일도 없다.
//   (라) 대각(두 축)은 축마다 따로 간다(벽을 따라 미끄러짐). 도움 없음.
// 혼자 판 엔진(`TankRules.swift`)은 바꾸지 않았다 — 골든 · 파이썬 참조 · 안드로이드 이식이 걸려 있다(인계 파일).

/// 막힘 판정 한 장(칸 값 · 막는 탱크 하나). 칸 값 1…4 = 벽(깨지는 블록 포함), 5 = 놓는 중(안 막음).
package struct TankDriveField {
    package let cells: [Int]
    /// 막는 탱크 가운데(1:1 상대). 없으면 nil.
    package let otherX: Int?
    package let otherY: Int

    package init(cells: [Int], other: (x: Int, y: Int)?) {
        self.cells = cells
        otherX = other?.x
        otherY = other?.y ?? 0
    }

    /// 탱크 상자(반쪽 360)가 판 밖 · 벽 칸과 겹치나. 겹침은 '엄격히'(혼자 판 `boxCells` 와 같은 경계).
    package func wall(_ x: Int, _ y: Int) -> Bool {
        TankDrive.boxHitsWall(cells, x, y, TankDrive.half)
    }

    /// 다른 탱크 상자와 겹치나(|dx| < 720 · |dy| < 720).
    package func tank(_ x: Int, _ y: Int) -> Bool {
        guard let ox = otherX else { return false }
        let r = 2 * TankDrive.half
        return abs(x - ox) < r && abs(y - otherY) < r
    }

    package func blocked(_ x: Int, _ y: Int) -> Bool { wall(x, y) || tank(x, y) }

    /// (dx, dy) 쪽으로 0…n 걸음 가운데 막히지 않는 가장 먼 걸음. 지금 자리는 안 막혔다고 본다.
    /// 한 축으로 41u 안에서 막힘은 거리에 단조다(벽 칸 · 상대 상자 모두 720u 넘게 겹쳐 있어야 빠져나간다) — 이분 탐색.
    package func reach(_ x: Int, _ y: Int, dx: Int, dy: Int, upTo n: Int) -> Int {
        if n <= 0 { return 0 }
        if !blocked(x + dx * n, y + dy * n) { return n }
        var lo = 0, hi = n
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if blocked(x + dx * mid, y + dy * mid) { hi = mid } else { lo = mid }
        }
        return lo
    }
}

package enum TankDrive {
    /// 탱크 반쪽(혼자 판 '나'와 같은 크기).
    package static let half = TankConst.meRadius
    /// 칸 한 줄(1024) 안에서 탱크(720)가 들어맞는 어긋남 = 512 − 360.
    package static let laneSlack = TankConst.cell / 2 - TankConst.meRadius
    /// 옆으로 미는 길의 상한 = 512 − 152(중심이 든 줄이면 늘 이 안).
    package static let assistReach = TankConst.cell / 2 - laneSlack
    /// 옆으로 미는 한 틱 걸음.
    package static let assistStep = 30

    /// 반쪽 `h` 상자가 판 밖이거나 벽 칸(1…4)과 겹치나 — 배열을 만들지 않는다.
    package static func boxHitsWall(_ cells: [Int], _ x: Int, _ y: Int, _ h: Int) -> Bool {
        let lx = x - h, hx = x + h, ly = y - h, hy = y + h
        if lx < 0 || hx > TankConst.width || ly < 0 || hy > TankConst.height { return true }
        let x0 = lx / TankConst.cell, x1 = (hx - 1) / TankConst.cell
        let y0 = ly / TankConst.cell, y1 = (hy - 1) / TankConst.cell
        var cy = y0
        while cy <= y1 {
            var cx = x0
            while cx <= x1 {
                if TankEngine.isWall(cells[cy * TankConst.cols + cx]) { return true }
                cx += 1
            }
            cy += 1
        }
        return false
    }

    /// 이동 비트(1 위 · 2 아래 · 4 왼 · 8 오른) → 축 값(−1 · 0 · 1). 반대끼리는 그 축 0.
    package static func axes(_ move: Int) -> (mx: Int, my: Int) {
        let mv = move & 15
        let mx = (mv & TankInput.right != 0 ? 1 : 0) - (mv & TankInput.left != 0 ? 1 : 0)
        let my = (mv & TankInput.down != 0 ? 1 : 0) - (mv & TankInput.up != 0 ? 1 : 0)
        return (mx, my)
    }

    /// 한 틱 이동(위 규칙 (가)~(라)). 돌려준 자리는 늘 안 막혔다.
    package static func step(_ f: TankDriveField, x: Int, y: Int, move: Int,
                             speed: Int = TankConst.meSpeed, diagonalSpeed: Int = TankConst.meDiagonal) -> (x: Int, y: Int) {
        let (mx, my) = axes(move)
        if mx == 0 && my == 0 { return (x, y) }
        if mx != 0 && my != 0 {
            let nx = x + mx * f.reach(x, y, dx: mx, dy: 0, upTo: diagonalSpeed)
            let ny = y + my * f.reach(nx, y, dx: 0, dy: my, upTo: diagonalSpeed)
            return (nx, ny)
        }
        let d = f.reach(x, y, dx: mx, dy: my, upTo: speed)
        if d > 0 { return (x + mx * d, y + my * d) }
        return assist(f, x: x, y: y, mx: mx, my: my)
    }

    /// 누른 쪽이 한 걸음도 안 될 때의 줄 맞춤(규칙 (다)). 안 밀면 그 자리.
    static func assist(_ f: TankDriveField, x: Int, y: Int, mx: Int, my: Int) -> (x: Int, y: Int) {
        // 1u 앞이 벽이 아니면 막은 것은 탱크다 — 옆으로 밀지 않는다.
        guard f.wall(x + mx, y + my) else { return (x, y) }
        let center = TankConst.cell / 2
        if my != 0 {
            let lane = x / TankConst.cell
            let off = x - (lane * TankConst.cell + center)
            let need = abs(off) - laneSlack
            guard need > 0 else { return (x, y) }   // 이미 줄 안 — 그 줄이 막혔다
            let fitX = off > 0 ? x - need : x + need
            guard !f.blocked(fitX, y + my) else { return (x, y) }   // 들어맞아도 누른 쪽이 막혔다(벽 · 그 줄에 선 상대)
            let s = min(assistStep, need)
            let nx = off > 0 ? x - s : x + s
            return f.blocked(nx, y) ? (x, y) : (nx, y)
        }
        let lane = y / TankConst.cell
        let off = y - (lane * TankConst.cell + center)
        let need = abs(off) - laneSlack
        guard need > 0 else { return (x, y) }
        let fitY = off > 0 ? y - need : y + need
        guard !f.blocked(x + mx, fitY) else { return (x, y) }
        let s = min(assistStep, need)
        let ny = off > 0 ? y - s : y + s
        return f.blocked(x, ny) ? (x, y) : (x, ny)
    }
}
