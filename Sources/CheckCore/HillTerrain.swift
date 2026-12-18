// MARK: - 아잉 언덕 드라이브 — 지형(마디 높이 H · 땅 높이 G · 어려움 D · 가장 가까운 점)
//
// 설계서 §3.5 · §3.8 그대로(시제품 `hillsim.py` 의 `height_raw` · `Terrain.ground_at` · `Terrain.closest`).
// 땅은 0.5 m 마디 높이를 잇는 꺾은선이다. 마디 높이는 씨앗만의 **순수 함수**라 들고 다니는 상태가 없다 — 그래서 이 값은
// 씨앗 하나뿐이고, 같은 씨앗이면 어느 기기 · 어느 순서로 물어도 같은 값이 나온다.
//
// ⚠️ 표(옥타브 · D 꺾은선) 를 바꾸면 `hillTerrainVersion` 을 2 로 올리고 1:1 문(서버 판 행의 terrain_version) 을 다시 맞춘다
// (설계서 §3.5 · §9.2). 기기마다 다른 지형이 되면 하루 코스 순위와 1:1 유령이 말없이 갈린다.

package struct HillTerrain: Equatable, Sendable {
    /// 지형 생성기 판 번호. 표 · 옥타브 · D 를 바꾸면 올린다.
    package static let hillTerrainVersion = 1

    /// 마디 간격 0.5 m.
    package static let node: Int64 = 8_388_608
    /// 0 ~ 12 m 는 완전 평지.
    package static let flatEnd: Int64 = 201_326_592
    /// 12 ~ 40 m 에서 서서히 솟는다.
    package static let rampEnd: Int64 = 671_088_640

    /// 옥타브 넷: 간격 L · 최소 진폭 · 최대 진폭(원시 Q24). 160 m · 40 m · 13 m · 5 m.
    package static let octaveSpan: [Int64] = [2_684_354_560, 671_088_640, 218_103_808, 83_886_080]
    package static let octaveMinAmp: [Int64] = [33_554_432, 13_421_773, 4_194_304, 671_089]
    package static let octaveMaxAmp: [Int64] = [369_098_752, 150_994_944, 36_909_875, 5_033_165]

    /// 어려움 D(x) 꺾은선의 점(거리 x, D) — (0 m, 0) · (60 m, 0) · (200 m, 0.15) · (600 m, 0.45) · (1,500 m, 0.8) · (3,000 m, 1.0).
    package static let difficultyX: [Int64] = [0, 1_006_632_960, 3_355_443_200, 10_066_329_600, 25_165_824_000, 50_331_648_000]
    package static let difficultyD: [Int64] = [0, 0, 2_516_582, 7_549_747, 13_421_773, 16_777_216]

    /// 땅에 닿은 원의 법선(땅 밖을 향한 단위 벡터, Q24) 과 파고든 깊이.
    package struct Contact: Equatable, Sendable {
        package var nx: Int64
        package var ny: Int64
        package var depth: Int64

        package init(nx: Int64, ny: Int64, depth: Int64) {
            self.nx = nx
            self.ny = ny
            self.depth = depth
        }
    }

    /// 지형 씨앗(혼자 판 = 서울 날짜 yyyymmdd · 1:1 = 서버가 판 행에 굳힌 값).
    package let seed: UInt64
    /// 묘기 코스(12-18): 조각 여덟을 얹은 마디 높이. nil 이면 맥 0.4.6 지형 그대로.
    package let stunt: HillStuntCourse?
    /// 무너진 다리 널(조각 번호 × 1000 + 널 번호). 떨어진 차례대로.
    package var fallenPlanks: [Int] = []

    package init(seed: UInt64, stunt: HillStuntCourse? = nil) {
        self.seed = seed
        self.stunt = stunt
    }

    // MARK: 어려움 D(x)

    /// 꺾은선(넘으면 끝 값). 0 m 이하는 0.
    package static func difficulty(at x: Int64) -> Int64 {
        if x <= difficultyX[0] { return difficultyD[0] }
        for i in 1..<difficultyX.count where x <= difficultyX[i] {
            let x0 = difficultyX[i - 1]
            let d0 = difficultyD[i - 1]
            return d0 + HillFixed.tdiv((difficultyD[i] - d0) * (x - x0), difficultyX[i] - x0)
        }
        return difficultyD[difficultyD.count - 1]
    }

    // MARK: 마디 높이 H

    /// 마디 `i`(x = i · 0.5 m) 의 높이.
    package func nodeHeight(_ i: Int64) -> Int64 {
        if let stunt { return stunt.nodeHeight(i, terrain: self) }
        return height(atRaw: i * Self.node)
    }

    /// 조각을 얹기 전 맥 지형 마디 높이.
    package func baseNodeHeight(_ i: Int64) -> Int64 {
        height(atRaw: i * Self.node)
    }

    /// 아무 x 의 '마디 식' 높이(옥타브 넷의 부드러운 보간 합). 땅은 마디 사이를 직선으로 잇는다 — 땅 높이는 `ground(at:)`.
    package func height(atRaw x: Int64) -> Int64 {
        // 시제품은 합을 먼저 구한 뒤 12 m 이하에서 0 을 돌려준다. 합은 다른 데 안 쓰이므로 먼저 돌려줘도 값이 같다.
        if x <= Self.flatEnd { return 0 }
        var total: Int64 = 0
        for o in 0..<Self.octaveSpan.count {
            let span = Self.octaveSpan[o]
            let k = HillFixed.floorDiv(x, span)
            let t = HillFixed.fdivq(x - k * span, span)
            let c0 = control(octave: o, index: k)
            let c1 = control(octave: o, index: k + 1)
            total += c0 + HillFixed.fmul(c1 - c0, Self.smooth(t))
        }
        if x < Self.rampEnd {
            total = HillFixed.tdiv(total * (x - Self.flatEnd), Self.rampEnd - Self.flatEnd)
        }
        return total
    }

    /// 옥타브 `octave` 의 조절점 `index` 높이 = 무작위[-1,1) × (최소 + (최대 − 최소) · D(index · L)).
    package func control(octave: Int, index: Int64) -> Int64 {
        let minAmp = Self.octaveMinAmp[octave]
        let amp = minAmp + HillFixed.fmul(Self.octaveMaxAmp[octave] - minAmp, Self.difficulty(at: index * Self.octaveSpan[octave]))
        return HillFixed.fmul(HillFixed.rndSigned(seed: seed, octave: octave, index: index), amp)
    }

    /// t²(3 − 2t), Q24.
    package static func smooth(_ t: Int64) -> Int64 {
        HillFixed.fmul(HillFixed.fmul(t, t), 50_331_648 - 2 * t)
    }

    // MARK: 땅 높이 G

    /// x 의 땅 높이(마디 둘을 잇는 직선).
    package func ground(at x: Int64) -> Int64 {
        let i = HillFixed.floorDiv(x, Self.node)
        let y0 = nodeHeight(i)
        let y1 = nodeHeight(i + 1)
        return y0 + HillFixed.tdiv((y1 - y0) * (x - i * Self.node), Self.node)
    }

    /// 카메라가 보는 앞 땅(12-18 #d_xIpOdmqn7Ikb): 묘기 코스 점프대 골 · 다리 칸은 밑 선 — 끝없는 골(−40 m)을 보고 화면이 어둠으로
    /// 가라앉지 않게. 물리는 `ground(at:)` 그대로. JS `rules.cameraGround` · Kotlin `cameraGround` 와 같은 식(골든 지문에 카메라가 든다).
    package func cameraGround(at x: Int64) -> Int64 {
        let n = HillFixed.floorDiv(x, Self.node)
        if let stunt, let z = stunt.zone(atNode: n),
           (z.piece == .kicker && n >= Int64(z.lipN) && n < Int64(z.landN))
            || (z.piece == .bridge && n >= Int64(z.anchorN) && n <= Int64(z.anchorN + z.spanN)) {
            return stunt.lineAt(z, node: n)
        }
        return ground(at: x)
    }

    // MARK: 가장 가까운 점

    /// 중심 (cx, cy) · 반지름 r 인 원이 땅에 닿았으면 법선과 깊이, 아니면 nil. 시제품 `closest` 그대로 —
    /// 같은 거리면 **앞(왼쪽) 마디**가 이긴다(`<` 일 때만 바꾼다).
    package func closest(cx: Int64, cy: Int64, radius r: Int64) -> Contact? {
        let i = HillFixed.floorDiv(cx, Self.node)
        let gy = ground(at: cx)
        if cy <= gy {
            // 중심이 땅 속: 그 x 의 선분 법선, 깊이 = r + 세로 차.
            let dx = Self.node
            let dy = nodeHeight(i + 1) - nodeHeight(i)
            let segment = HillFixed.intRoot(dx * dx + dy * dy)
            return Contact(nx: HillFixed.fdivq(-dy, segment), ny: HillFixed.fdivq(dx, segment), depth: r + (gy - cy))
        }
        var found = false
        var bestD2: Int64 = 0
        var bestQx: Int64 = 0
        var bestQy: Int64 = 0
        let first = HillFixed.floorDiv(cx - r, Self.node)
        let last = HillFixed.floorDiv(cx + r, Self.node)
        var k = first
        while k <= last {
            let x0 = k * Self.node
            let y0 = nodeHeight(k)
            let dx = Self.node
            let dy = nodeHeight(k + 1) - y0
            let ex = cx - x0
            let ey = cy - y0
            let dd = HillFixed.fmul(dx, dx) + HillFixed.fmul(dy, dy)
            let t = min(HillFixed.one, max(0, HillFixed.fdivq(HillFixed.fmul(ex, dx) + HillFixed.fmul(ey, dy), dd)))
            let qx = cx - (x0 + HillFixed.fmul(dx, t))
            let qy = cy - (y0 + HillFixed.fmul(dy, t))
            let d2 = qx * qx + qy * qy
            if !found || d2 < bestD2 {
                found = true
                bestD2 = d2
                bestQx = qx
                bestQy = qy
            }
            k += 1
        }
        if bestD2 >= r * r { return nil }
        let dist = HillFixed.intRoot(bestD2)
        if dist == 0 { return Contact(nx: 0, ny: HillFixed.one, depth: r) }
        return Contact(nx: HillFixed.fdivq(bestQx, dist), ny: HillFixed.fdivq(bestQy, dist), depth: r - dist)
    }
}
