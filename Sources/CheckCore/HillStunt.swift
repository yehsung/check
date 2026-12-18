import Foundation

// 언덕 드라이브 '묘기 코스'(12-18 · 대표 #d_xA83yPac0J5G 메모 → #d_PZX2vbgQZGea "이 방향으로 세 기기에 넓히기").
// JS 시험판 `.claude/games-fb-1212/hill/hill-rider-1218.js` 를 곱셈 순서 · 괄호 · 내림 · 0 쪽 자르기까지 그대로 옮겼다.
// 골든 `contract/golden/hill-stunt/hill-stunt.json`(코스 · 마디 높이 · 로봇 대본 65판 지문)으로 비트 대조한다.
//
// 조각 여덟: 낭떠러지 · 웅덩이 · 둔덕 + 점프대(끝없는 골짜기 건너기) · 무너지는 다리 · 울퉁불퉁 둔덕 줄 · U자 골 · 고리.
// 가속 판은 점프대 · 고리 앞에 붙는다. 공중에서 한 바퀴 돌고 바로 내리면 커피 +20% · 속도 +1.5 m/s.
// 처음 약 700 m 는 '익히기'(여덟 조각을 작게 한 번씩), 그 뒤 2.2 km 까지 커지고 촘촘해진다. 같은 씨앗이면 같은 코스.

/// 조각 종류(골든 `types` 차례 그대로).
package enum HillStuntPiece: Int, Equatable, Sendable, CaseIterable {
    case drop = 0
    case pit = 1
    case hump = 2
    case kicker = 3
    case bridge = 4
    case rollers = 5
    case valley = 6
    case loop = 7
}

/// 넘어진 · 빠진 까닭(골든 `causes` 차례 그대로). nil 은 머리 닿음.
package enum HillStuntCause: Int, Equatable, Sendable, CaseIterable {
    case landing = 0
    case short = 1
    case hard = 2
    case pit = 3
    case gap = 4
    case loop = 5
}

/// 조각 하나(마디 단위 — 마디 = 0.5 m). 시작 F · 모양 끝 E · 꼬리 끝 T. 쓰지 않는 칸은 0(가속 판은 −1).
package struct HillStuntZone: Equatable, Sendable {
    package var piece: HillStuntPiece
    package var index: Int
    package var startN: Int
    package var shapeEndN: Int
    package var endN: Int
    package var growth = 0
    package var lineY0: Int64 = 0
    package var lineY1: Int64 = 0
    // 낭떠러지(eN · bN · H) · 둔덕(sN · LN · H) · 둔덕 줄(sN · c · L · H)
    package var edgeN = 0
    package var bottomN = 0
    package var height: Int64 = 0
    package var riseN = 0
    package var lengthN = 0
    package var count = 0
    // 웅덩이(pN · wN · K · LD) · 점프대(rN · pN · lN · GN · K · LD · 가속 판)
    package var lipN = 0
    package var widthN = 0
    package var kick: Int64 = 0
    package var landDrop: Int64 = 0
    package var rampN = 0
    package var landN = 0
    package var gapN = 0
    package var boostFrom = -1
    package var boostTo = -1
    // 다리(aN · BN · 널 수)
    package var anchorN = 0
    package var spanN = 0
    package var planks = 0
    // U자 골(vN · Le · B · Lx · D · KK)
    package var valleyN = 0
    package var enterN = 0
    package var floorN = 0
    package var exitN = 0
    package var depth: Int64 = 0
    package var lipHeight: Int64 = 0
    // 고리(eN)
    package var entryN = 0

    package var hasBoost: Bool { boostFrom >= 0 }
    /// 출발에서 잰 미터(그리기 · 글용). 마디 → m: (n − 8) / 2.
    package static func meters(ofNode n: Int) -> Int { HillStunt.floorDivInt(n - HillStunt.x0N, 2) }
}

/// 고리 안을 도는 중(물리 대신 원을 따라 옮긴다).
package struct HillStuntLoop: Equatable, Sendable {
    package var zone: Int
    package var cx0: Int64
    package var cy0: Int64
    package var phi: Int64
    package var vel: Int64
}

/// 다리 널을 처음 밟은 때.
package struct HillStuntTouch: Equatable, Sendable {
    package var key: Int
    package var tick: Int
}

/// 한 판의 묘기 몫 상태(맥 0.4.6 지문 밖). JS 시험판의 `game.v` · `airTicks` · `crashCause`.
package struct HillStuntState: Equatable, Sendable {
    package var airTicks = 0
    package var airRot: Int64 = 0
    package var preA: Int64 = 0
    package var preVx: Int64 = 0
    package var preVy: Int64 = 0
    package var landed = false
    package var landAirTicks = 0
    package var pitFall = false
    package var pitHazard: Int?
    package var pitStill = 0
    package var bridgeReset: Int?
    package var loopReleaseTick: Int?
    package var loopReleaseZone = -1
    package var loop: HillStuntLoop?
    package var loopDone: Int?
    package var loopBounceTick: Int?
    package var boostTick: Int?
    package var kickW: Int64?
    package var kickZone: Int?
    package var preCx: Int64?
    package var touched: [HillStuntTouch] = []
    package var crashCause: HillStuntCause?

    package init() {}

    /// 골든 지문 덧칸(JS `stuntFields` 와 같은 차례).
    package func fingerprintFields(fallenCount: Int) -> [Int64] {
        [Int64(airTicks), airRot, Int64(pitStill), loop == nil ? 0 : 1, loop?.phi ?? 0, loop?.vel ?? 0,
         Int64(loopDone ?? -1), Int64(loopReleaseTick ?? -1), Int64(fallenCount), Int64(touched.count),
         Int64(crashCause?.rawValue ?? -1)]
    }
}

package enum HillStunt {
    static let one = HillFixed.one
    static let node = HillTerrain.node
    package static let x0N = 8
    static let tan35: Int64 = 11_747_533
    static let cos45: Int64 = 11_863_283
    static let hard: Int64 = 1_258_291
    static let minAir = 24
    static let pitStillTicks = 120
    static let pitDepth = cm(400)
    static let pitKickCm: Int64 = 90
    static let pitLandCm: Int64 = 120
    /// 골짜기 · 다리 밑: −40 m(끝없는 낭떠러지).
    package static let deep = cm(4_000)
    static let fallBelow = cm(300)
    /// 다리 널: 처음 밟고 0.35초 뒤 떨어진다.
    package static let plankDelay = 42
    static let boostAcc: Int64 = 10_486
    static let boostCap: Int64 = 2_516_582
    /// 고리 반지름 3.6 m(바퀴가 닿는 안쪽 면).
    package static let loopR = cm(360)
    static let bodyLift: Int64 = 18_790_482
    static let loopRC = loopR - bodyLift
    static let loopRW = loopR - HillCar.wheelRadius
    static let loopGas: Int64 = 4_000
    static let loopMinPermille: Int64 = 900
    package static let flipCoffee = 720
    static let flipSpeed: Int64 = 3_146
    /// 공중 돌기 7 rad/s · 가속 25.7 rad/s².
    package static let airTilt: (accel: Int64, max: Int64) = (25_600, 978_671)
    package static let courseEndN = x0N + 2 * 10_000
    static let rad2turn: Int64 = 2_670_177
    static let gravity = HillCar.gravityPerStep
    static let saltFirst: UInt64 = 0x5210
    static let saltGap: UInt64 = 0x5220
    static let saltKind: UInt64 = 0x5230
    static let saltSize: UInt64 = 0x5240
    static let saltSize2: UInt64 = 0x5250
    static let firstM = (60, 70)
    static let introGapM = (30, 40)
    static let ramp0M = 700
    static let ramp1M = 2_200
    static let inN = 60
    static let shiftN = 20
    /// 조각마다 놓일 수 있는 비탈(천분율) — 조각 안 · 조각 앞 60 마디. `HillStuntPiece` 차례.
    static let fit: [(Int, Int)] = [(-50, 40), (-150, 30), (-120, 100), (-100, 30), (-80, 40), (-100, 80), (-80, 60), (-60, 40)]
    static let fitIn: [(Int, Int)] = [(-80, 1_000), (-1_000, 60), (-1_000, 1_000), (-1_000, 60), (-1_000, 80), (-1_000, 1_000),
                                      (-1_000, 1_000), (-1_000, 60)]

    static func cm(_ v: Int64) -> Int64 { v * HillFixed.one / 100 }
    package static func floorDivInt(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
    }
    static func ceilDivInt(_ a: Int, _ b: Int) -> Int { -floorDivInt(-a, b) }
    static func u16(_ seed: UInt64, _ salt: UInt64, _ k: Int) -> Int {
        Int(HillFixed.stuntMix(seed: seed, salt: salt, index: k) >> 48)
    }
    static func byU(_ a: Int, _ b: Int, _ u: Int) -> Int { a + floorDivInt((b - a) * u, 65_536) }
    static func byG(_ a: Int, _ b: Int, _ g: Int) -> Int { a + floorDivInt((b - a) * g, 1_000) }

    /// 조각 크기(JS `sizeFor` · `INTRO` 칸).
    struct Size {
        var hcm = 0
        var ln = 0
        var kcm = 0
        var gn = 0
        var ldcm = 0
        var boost = false
        var bn = 0
        var c = 0
        var l = 0
        var dcm = 0
        var kkcm = 0
        var gentle = false
        var wn = 0
        var kickCm = HillStunt.pitKickCm
        var landCm = HillStunt.pitLandCm
    }

    /// 익히기 여덟(차례 · 크기 고정): 둔덕 → 점프대(낮음) → 둔덕 줄 → 낭떠러지 3 m → 다리 4 m → U자 골(얕음) → 웅덩이 → 고리.
    static let intro: [(HillStuntPiece, Size)] = [
        (.hump, Size(hcm: 150, ln: 44)),
        (.kicker, Size(kcm: 70, gn: 6, ldcm: 40, boost: false)),
        (.rollers, Size(hcm: 60, c: 3, l: 16)),
        (.drop, Size(hcm: 300)),
        (.bridge, Size(bn: 8)),
        (.valley, Size(dcm: 300, kkcm: 0, gentle: true)),
        (.pit, Size(wn: 5, kickCm: 40, landCm: 150)),
        (.loop, Size()),
    ]

    static func gOf(_ n: Int) -> Int {
        max(0, min(1_000, floorDivInt((floorDivInt(n - x0N, 2) - ramp0M) * 1_000, ramp1M - ramp0M)))
    }

    static func sizeFor(_ piece: HillStuntPiece, _ g: Int, _ u: Int, _ u2: Int) -> Size {
        switch piece {
        case .drop: return Size(hcm: byG(400, 650, g) + byU(0, 80, u))
        case .pit: return Size(wn: byG(6, 9, g) + byU(0, 2, u))
        case .hump: return Size(hcm: byG(150, 220, g) + byU(0, 30, u), ln: byU(32, 39, u2))
        case .kicker:
            return Size(kcm: byG(120, 170, g) + byU(0, 20, u), gn: byG(8, 16, g) + byU(0, 3, u2), ldcm: byG(60, 110, g),
                        boost: g < 500 || (u2 & 1) == 1)
        case .bridge: return Size(bn: 2 * (byG(5, 9, g) + byU(0, 2, u)))
        case .rollers: return Size(hcm: byG(70, 95, g) + byU(0, 10, u), c: byU(3, 6, u2), l: 16)
        case .valley: return Size(dcm: byG(400, 550, g) + byU(0, 50, u), kkcm: byG(50, 90, g))
        case .loop: return Size()
        }
    }

    static func build(_ piece: HillStuntPiece, _ f: Int, _ k: Int, _ s: Size) -> HillStuntZone {
        var z = HillStuntZone(piece: piece, index: k, startN: f, shapeEndN: f, endN: f)
        switch piece {
        case .drop:
            let h = cm(Int64(s.hcm))
            z.edgeN = f + 28
            z.bottomN = z.edgeN + 3 + Int((2 * h + tan35 - 1) / tan35)
            z.height = h
            z.shapeEndN = z.bottomN + 28
            z.endN = z.shapeEndN + 68
        case .pit:
            z.lipN = f + 32
            z.widthN = s.wn
            z.kick = cm(s.kickCm)
            z.landDrop = cm(s.landCm)
            z.shapeEndN = z.lipN + s.wn + 20
            z.endN = z.shapeEndN + 32
        case .hump:
            z.riseN = f + 20
            z.lengthN = s.ln
            z.height = cm(Int64(s.hcm))
            z.shapeEndN = z.riseN + s.ln
            z.endN = z.shapeEndN + 32
        case .kicker:
            z.rampN = f + 20
            z.lipN = z.rampN + 16
            z.landN = z.lipN + s.gn + 1
            z.gapN = s.gn
            z.kick = cm(Int64(s.kcm))
            z.landDrop = cm(Int64(s.ldcm))
            if s.boost {
                z.boostFrom = f + 2
                z.boostTo = f + 12
            }
            z.shapeEndN = z.landN + 24
            z.endN = z.shapeEndN + 16
        case .bridge:
            z.anchorN = f + 24
            z.spanN = s.bn
            z.planks = s.bn / 2
            z.shapeEndN = z.anchorN + s.bn + 1 + 8
            z.endN = z.shapeEndN + 8
        case .rollers:
            z.riseN = f + 16
            z.count = s.c
            z.lengthN = s.l
            z.height = cm(Int64(s.hcm))
            z.shapeEndN = z.riseN + s.c * s.l
            z.endN = z.shapeEndN + 16
        case .valley:
            // 들어가는 벽은 가파르게(최대 약 40°) · 바닥 3 m · 나오는 벽은 완만하게(최대 약 20°) · 끝에 작은 턱.
            z.enterN = ceilDivInt(s.dcm * (s.gentle ? 84 : 36), 1_000)
            z.floorN = 6
            z.exitN = ceilDivInt(s.dcm * 84, 1_000)
            z.valleyN = f + 16
            z.depth = cm(Int64(s.dcm))
            z.lipHeight = cm(Int64(s.kkcm))
            z.shapeEndN = z.valleyN + z.enterN + z.floorN + z.exitN + 10
            z.endN = z.shapeEndN + 16
        case .loop:
            z.entryN = f + 36
            z.boostFrom = f + 8
            z.boostTo = f + 18
            z.shapeEndN = z.entryN + 24
            z.endN = z.shapeEndN + 40
        }
        return z
    }

    static func slopeBetween(_ base: HillTerrain, _ a: Int, _ b: Int) -> Int {
        Int((base.baseNodeHeight(Int64(b)) - base.baseNodeHeight(Int64(a))) * 1_000 / (Int64(b - a) * node))
    }

    static func fits(_ base: HillTerrain, _ z: HillStuntZone) -> Bool {
        let sp = slopeBetween(base, z.startN, z.endN)
        let si = slopeBetween(base, z.startN - inN, z.startN)
        let f = fit[z.piece.rawValue]
        let fi = fitIn[z.piece.rawValue]
        return sp >= f.0 && sp <= f.1 && si >= fi.0 && si <= fi.1
    }

    /// 조각 놓기(JS `placeHazards`).
    static func place(seed: UInt64) -> [HillStuntZone] {
        let base = HillTerrain(seed: seed)
        var out: [HillStuntZone] = []
        var f = x0N + 2 * byU(firstM.0, firstM.1, u16(seed, saltFirst, 0))
        var prev: HillStuntPiece?
        var k = 0
        while true {
            var order: [HillStuntPiece]
            if k < intro.count {
                order = [intro[k].0]
            } else {
                let pool = HillStuntPiece.allCases.filter { $0 != prev }
                let s = u16(seed, saltKind, k) % pool.count
                order = Array(pool[s...]) + Array(pool[..<s])
            }
            let u = u16(seed, saltSize, k)
            let u2 = u16(seed, saltSize2, k)
            var found: HillStuntZone?
            var g = 0
            var f2 = f
            while f2 + 400 <= courseEndN && found == nil {
                g = k < intro.count ? 0 : gOf(f2)
                for piece in order {
                    let c = build(piece, f2, k, k < intro.count ? intro[k].1 : sizeFor(piece, g, u, u2))
                    if k < intro.count && f2 - f > 400 {
                        found = c
                        break
                    }
                    if fits(base, c) {
                        found = c
                        break
                    }
                }
                f2 += shiftN
            }
            guard var z = found, z.endN <= courseEndN else { break }
            z.growth = g
            out.append(z)
            prev = z.piece
            let ug = u16(seed, saltGap, k)
            let gapM: Int
            if k + 1 < intro.count {
                gapM = byU(introGapM.0, introGapM.1, ug)
            } else {
                let g2 = gOf(z.endN)
                gapM = byG(48, 28, g2) + byU(0, byG(24, 16, g2), ug)
            }
            f = z.endN + 2 * gapM
            k += 1
        }
        return out
    }

    // MARK: 모양

    static func bell(_ h: Int64, _ n: Int64, _ l: Int64) -> Int64 {
        (n <= 0 || n >= l) ? 0 : h * 16 * n * n * (l - n) * (l - n) / (l * l * l * l)
    }

    /// 조각 모양(선 위로 얹는 높이). `fallen` — 이 마디의 다리 널이 떨어졌는가.
    static func shape(_ z: HillStuntZone, _ i: Int64, fallen: Bool) -> Int64 {
        switch z.piece {
        case .hump:
            return bell(z.height, i - Int64(z.riseN), Int64(z.lengthN))
        case .drop:
            let q = i - Int64(z.edgeN)
            if q <= 0 { return 0 }
            let fall = q <= 6 ? tan35 * q * q / 24 : tan35 * (q - 3) / 2
            return -(fall < z.height ? fall : z.height)
        case .pit:
            let q = i - Int64(z.lipN)
            if q > -12 && q <= 0 { return z.kick * (q + 12) / 12 }
            if q > 0 && q < Int64(z.widthN) { return -pitDepth }
            if q >= Int64(z.widthN) {
                let r = q - Int64(z.widthN)
                return -(z.landDrop * (r < 16 ? r : 16) / 16)
            }
            return 0
        case .kicker:
            if i < Int64(z.rampN) { return 0 }
            if i <= Int64(z.lipN) {
                let q = i - Int64(z.rampN)
                return z.kick * q * q / 256
            }
            if i < Int64(z.landN) { return -deep }
            let r = Int64(z.shapeEndN) - i
            return (z.kick - z.landDrop) * r * r / 576
        case .bridge:
            let q = i - Int64(z.anchorN)
            if q <= 0 || q > Int64(z.spanN) { return 0 }
            return fallen ? -deep : 0
        case .rollers:
            let q = i - Int64(z.riseN)
            let l = Int64(z.lengthN)
            if q <= 0 || q >= Int64(z.count) * l { return 0 }
            let j = q / l
            let n = q - j * l
            return bell(j % 2 == 1 ? z.height * 85 / 100 : z.height, n, l)
        case .valley:
            let q = i - Int64(z.valleyN)
            let le = Int64(z.enterN)
            let b = Int64(z.floorN)
            let lx = Int64(z.exitN)
            func smoothStep(_ a: Int64, _ l: Int64) -> Int64 { z.depth * a * a * (3 * l - 2 * a) / (l * l * l) }
            if q <= 0 { return 0 }
            if q < le { return -smoothStep(q, le) }
            if q < le + b { return -z.depth }
            if q < le + b + lx { return -z.depth + smoothStep(q - le - b, lx) }
            let r = q - le - b - lx
            if r <= 8 { return z.lipHeight * r * r / 64 }
            return r <= 10 ? z.lipHeight * (10 - r) / 2 : 0
        case .loop:
            return 0
        }
    }

    /// 조각 밑 선(조각 시작 · 끝 마디의 맥 지형을 잇는다). 고리는 밑이 평평하고 꼬리 20 m 동안 부드럽게 잇는다.
    static func lineAt(_ z: HillStuntZone, _ i: Int64) -> Int64 {
        let i0 = Int64(z.startN)
        let i1 = Int64(z.endN)
        let y0 = z.lineY0
        let y1 = z.lineY1
        if z.piece == .loop {
            let e = Int64(z.shapeEndN)
            if i <= e { return y0 }
            let l = i1 - e
            let q = i - e
            return y0 + (y1 - y0) * q * q * (3 * l - 2 * q) / (l * l * l)
        }
        return y0 + (y1 - y0) * (i - i0) / (i1 - i0)
    }

    static func nodeHeight(_ z: HillStuntZone, _ i: Int64, fallen: Bool) -> Int64 {
        if z.piece == .loop { return lineAt(z, i) }
        let e = Int64(z.shapeEndN)
        let t = Int64(z.endN)
        let o = i <= e ? shape(z, i, fallen: fallen) : shape(z, e, fallen: fallen) * (t - i) / (t - e)
        return lineAt(z, i) + o
    }

    /// 커피 컵: 조각 위(앞뒤 3 m 안)에 떨어지면 가까운 조각 바깥으로 옮긴다.
    static func cupsAvoiding(_ zones: [HillStuntZone]) -> [Int] {
        HillGame.coffeeMeters.map { m in
            let n = x0N + 2 * m
            guard let z = zones.first(where: { n >= $0.startN - 6 && n <= $0.endN + 6 }) else { return m }
            let before = n - (z.startN - 8)
            let after = (z.endN + 8) - n
            return before <= after ? floorDivInt(z.startN - 8 - x0N, 2) : floorDivInt(z.endN + 8 - x0N + 1, 2)
        }
    }
}

/// 씨앗 하나의 묘기 코스(만든 뒤 바뀌지 않는다 — 다리 널 상태는 `HillTerrain.fallenPlanks`).
package final class HillStuntCourse: Equatable, Sendable {
    package let seed: UInt64
    package let zones: [HillStuntZone]
    package let cups: [Int]
    /// 마디 0…courseEndN 의 조각 번호(−1 = 없음).
    private let zoneOfNode: [Int32]
    /// 조각 마디의 높이(다리 널은 서 있을 때).
    private let staticHeight: [Int64]

    package static func == (lhs: HillStuntCourse, rhs: HillStuntCourse) -> Bool { lhs.seed == rhs.seed }

    package init(seed: UInt64) {
        self.seed = seed
        let base = HillTerrain(seed: seed)
        var zones = HillStunt.place(seed: seed)
        for i in zones.indices {
            zones[i].lineY0 = base.baseNodeHeight(Int64(zones[i].startN))
            zones[i].lineY1 = base.baseNodeHeight(Int64(zones[i].endN))
        }
        var of = [Int32](repeating: -1, count: HillStunt.courseEndN + 1)
        var heights = [Int64](repeating: 0, count: HillStunt.courseEndN + 1)
        for z in zones {
            for n in z.startN...z.endN {
                of[n] = Int32(z.index)
                heights[n] = HillStunt.nodeHeight(z, Int64(n), fallen: false)
            }
        }
        self.zones = zones
        self.zoneOfNode = of
        self.staticHeight = heights
        self.cups = HillStunt.cupsAvoiding(zones)
    }

    private static let shelf = HillStuntShelf()

    /// 씨앗 코스(최근 넷을 들고 있다 — [다시] · 1:1 이 같은 씨앗을 거듭 만든다).
    package static func course(seed: UInt64) -> HillStuntCourse { shelf.course(seed: seed) }

    package func zone(atNode n: Int64) -> HillStuntZone? {
        guard n >= 0, n <= Int64(HillStunt.courseEndN) else { return nil }
        let k = zoneOfNode[Int(n)]
        return k < 0 ? nil : zones[Int(k)]
    }

    package func zone(atX x: Int64) -> HillStuntZone? { zone(atNode: HillFixed.floorDiv(x, HillTerrain.node)) }

    /// 조각 밑 선(그리기용 — 골짜기 어둠 · 다리 널 높이).
    package func lineAt(_ z: HillStuntZone, node i: Int64) -> Int64 { HillStunt.lineAt(z, i) }

    func nodeHeight(_ i: Int64, terrain: HillTerrain) -> Int64 {
        guard i >= 0, i <= Int64(HillStunt.courseEndN) else { return terrain.baseNodeHeight(i) }
        let k = zoneOfNode[Int(i)]
        if k < 0 { return terrain.baseNodeHeight(i) }
        let h = staticHeight[Int(i)]
        let z = zones[Int(k)]
        if z.piece == .bridge && !terrain.fallenPlanks.isEmpty {
            let q = i - Int64(z.anchorN)
            if q > 0 && q <= Int64(z.spanN) && terrain.fallenPlanks.contains(z.index * 1_000 + Int((q - 1) / 2)) {
                return h - HillStunt.deep
            }
        }
        return h
    }

    // MARK: 판정 · 장치

    private func groundDir(_ t: HillTerrain, _ x: Int64) -> (Int64, Int64) {
        let one = HillFixed.one
        let dx = 2 * one
        let dy = t.ground(at: x + one) - t.ground(at: x - one)
        let len = HillFixed.intRoot(dx * dx + dy * dy)
        return (HillFixed.fdivq(dx, len), HillFixed.fdivq(dy, len))
    }

    /// 골짜기 · 다리 밑(−40 m) 마디는 재지 않는 땅 방향(착지대 끝에서 ±1 m 를 재면 골짜기 벽을 기울기로 읽는다).
    private func groundDirSafe(_ t: HillTerrain, _ x: Int64) -> (Int64, Int64) {
        let one = HillFixed.one
        let node = HillTerrain.node
        func gapOf(_ xx: Int64) -> (Int64, Int64)? {
            let n = HillFixed.floorDiv(xx, node)
            guard let z = zone(atNode: n) else { return nil }
            let g0: Int64
            let g1: Int64
            switch z.piece {
            case .kicker:
                g0 = Int64(z.lipN)
                g1 = Int64(z.landN)
            case .bridge:
                g0 = Int64(z.anchorN)
                g1 = Int64(z.anchorN + z.spanN + 1)
            default:
                return nil
            }
            return n >= g0 && n < g1 && t.nodeHeight(n + 1) < t.nodeHeight(g0) - HillStunt.fallBelow ? (g0, g1) : nil
        }
        var a = x - one
        var b = x + one
        if let ga = gapOf(a) { a = ga.1 * node }
        if let gb = gapOf(b) { b = gb.0 * node }
        if b - a < one / 4 { return (one, 0) }
        let dx = b - a
        let dy = t.ground(at: b) - t.ground(at: a)
        let len = HillFixed.intRoot(dx * dx + dy * dy)
        return (HillFixed.fdivq(dx, len), HillFixed.fdivq(dy, len))
    }

    private func wheelOnGround(_ t: HillTerrain, _ w: HillCar.Wheel) -> Bool {
        w.y - t.ground(at: w.x) <= HillCar.wheelRadius + HillStunt.cm(6)
    }

    private static func signedTurn(_ d: Int64) -> Int64 {
        var x = d & HillFixed.turnMask
        if x >= HillFixed.turn / 2 { x -= HillFixed.turn }
        return x
    }

    private func resetBridge(_ z: HillStuntZone, _ s: inout HillStuntState, _ t: inout HillTerrain) {
        let lo = z.index * 1_000
        let hi = lo + z.planks
        s.touched.removeAll { $0.key >= lo && $0.key < hi }
        t.fallenPlanks.removeAll { $0 >= lo && $0 < hi }
    }

    /// 1:1 에서 빠진 뒤 다시 출발할 x(웅덩이는 10 m 앞 · 점프대 · 다리 · 고리는 20 m 앞 — 속도를 붙일 길). 다리는 되살린다.
    func respawnX(_ s: inout HillStuntState, car: HillCar) -> Int64 {
        guard let k = s.pitHazard else { return car.cx }
        let z = zones[k]
        if z.piece == .bridge { s.bridgeReset = k }
        if z.piece == .pit { return Int64(z.lipN - 20) * HillTerrain.node }
        return Int64(z.startN - 40) * HillTerrain.node
    }

    /// 걸음마다 판정(JS `judge` 차례 그대로): 착지 각 · 세게 박음 · 웅덩이 · 골짜기 · 점프대 입술 · 가속 판 · 다리 널 · 고리 들어가기 · 한 바퀴.
    func judge(_ s: inout HillStuntState, car: inout HillCar, terrain: inout HillTerrain, tick: Int, respawnTicksLeft: Int,
               events: inout [HillGame.Event.Kind]) {
        let node = HillTerrain.node
        let one = HillFixed.one
        let iN = HillFixed.floorDiv(car.cx, node)
        let z = zone(atNode: iN)
        if let br = s.bridgeReset, respawnTicksLeft == 0 {
            resetBridge(zones[br], &s, &terrain)
            s.bridgeReset = nil
        }
        if let rt = s.loopReleaseTick, tick - rt > 240 {
            s.loopReleaseTick = nil
            s.loopReleaseZone = -1
        }
        // ① 착지 각 45°
        if s.landed && s.landAirTicks >= HillStunt.minAir {
            let (tx, ty) = groundDirSafe(terrain, car.cx)
            let dot = HillFixed.fmul(HillFixed.dirX(car.a), tx) + HillFixed.fmul(HillFixed.dirY(car.a), ty)
            if dot < HillStunt.cos45 {
                car.crashed = true
                s.crashCause = .landing
            }
        }
        if car.crashed && s.loopReleaseTick != nil {
            s.crashCause = .loop
            s.pitFall = true
            s.pitHazard = s.loopReleaseZone
        }
        if car.crashed && s.crashCause == nil, let z, z.piece == .pit, iN >= Int64(z.lipN - 2), iN <= Int64(z.lipN + z.widthN + 4) {
            s.crashCause = .short
        }
        // ② 낭떠러지 바닥 세게 박음
        if s.landed, let z, z.piece == .drop, iN >= Int64(z.bottomN - 2), iN <= Int64(z.bottomN + 32) {
            let (tx, ty) = groundDir(terrain, car.cx)
            let vn = -(HillFixed.fmul(s.preVx, -ty) + HillFixed.fmul(s.preVy, tx))
            if vn > HillStunt.hard {
                car.crashed = true
                s.crashCause = .hard
            }
        }
        // ③ 웅덩이 물 · ④ 웅덩이에 낌
        if let z, z.piece == .pit, car.cx > Int64(z.lipN - 2) * node, car.cx < Int64(z.lipN + z.widthN + 2) * node {
            let ir = HillFixed.floorDiv(car.cx + node / 2, node)
            if car.cy < HillStunt.lineAt(z, ir) - 2 * one {
                s.pitFall = true
                s.pitHazard = z.index
                s.crashCause = .pit
            }
        }
        if !s.pitFall, let z, z.piece == .pit, car.cx > Int64(z.lipN) * node, car.cx < Int64(z.lipN + z.widthN) * node,
           abs(car.cvx) < HillGame.stillSpeedPerStep {
            s.pitStill += 1
            if s.pitStill >= HillStunt.pitStillTicks {
                s.pitFall = true
                s.pitHazard = z.index
                s.crashCause = .short
                s.pitStill = 0
            }
        } else {
            s.pitStill = 0
        }
        // ⑤ 골짜기 · 다리 밑으로 떨어짐
        if let z, z.piece == .kicker || z.piece == .bridge {
            let isKicker = z.piece == .kicker
            let g0 = isKicker ? z.lipN : z.anchorN
            let g1 = isKicker ? z.landN : z.anchorN + z.spanN + 1
            if car.cx > Int64(g0 - 1) * node && car.cx < Int64(g1 + 1) * node
                && car.cy < HillStunt.lineAt(z, iN) + (isKicker ? z.kick - z.landDrop : 0) - HillStunt.fallBelow {
                s.pitFall = true
                s.pitHazard = z.index
                s.crashCause = .gap
            }
        }
        // ⑤-2 점프대 입술: 앞바퀴가 넘고 뒷바퀴가 아직 오르막인 동안 각속도를 입술에 닿던 때 값으로 둔다(코 처박힘 방지).
        if let z, z.piece == .kicker {
            let lipX = Int64(z.lipN) * node
            if car.front.x >= lipX && car.rear.x < lipX + one / 4 {
                if s.kickW == nil || s.kickZone != z.index {
                    s.kickW = car.w
                    s.kickZone = z.index
                }
                car.w = s.kickW ?? car.w
            } else if car.rear.x >= lipX + one / 4 || car.front.x < lipX {
                s.kickZone = nil
                s.kickW = nil
            }
        }
        // ⑥ 가속 판 · ⑦ 다리 널(뒤 → 앞 바퀴 차례)
        for side in 0..<2 {
            let w = side == 0 ? car.rear : car.front
            let wn = HillFixed.floorDiv(w.x, node)
            guard let zw = zone(atNode: wn) else { continue }
            if zw.hasBoost && wn >= Int64(zw.boostFrom) && wn < Int64(zw.boostTo) && car.cvx > 0 && car.cvx < HillStunt.boostCap
                && wheelOnGround(terrain, w) {
                let d = HillStunt.boostAcc / 2
                car.cvx += d
                car.rear.vx += d
                car.front.vx += d
                s.boostTick = tick
            }
            if zw.piece == .bridge && wn > Int64(zw.anchorN) && wn <= Int64(zw.anchorN + zw.spanN) && wheelOnGround(terrain, w) {
                let key = zw.index * 1_000 + HillStunt.floorDivInt(Int(wn) - zw.anchorN - 1, 2)
                if !s.touched.contains(where: { $0.key == key }) { s.touched.append(HillStuntTouch(key: key, tick: tick)) }
            }
        }
        for touch in s.touched where !terrain.fallenPlanks.contains(touch.key) && tick - touch.tick >= HillStunt.plankDelay {
            terrain.fallenPlanks.append(touch.key)
        }
        // ⑧ 고리 들어가기(땅에 붙어 오른쪽으로 · 들어가는 점을 지날 때)
        if s.loop == nil && !car.crashed, let z, z.piece == .loop {
            let xe = Int64(z.entryN) * node
            if s.loopDone == z.index && car.cx < xe - 2 * one { s.loopDone = nil }
            if s.loopDone != z.index && car.cvx > 0, let pre = s.preCx, pre < xe, car.cx >= xe, car.contacts > 0 {
                let need = 5 * HillFixed.fmul(HillStunt.gravity, HillStunt.loopRC)
                let v2 = HillFixed.fmul(car.cvx, car.cvx)
                if v2 * 1_000 >= need * HillStunt.loopMinPermille {
                    s.loop = HillStuntLoop(zone: z.index, cx0: xe, cy0: terrain.ground(at: xe) + HillStunt.loopR, phi: 0, vel: car.cvx)
                    events.append(.loopIn)
                } else {
                    car.cvx = -car.cvx / 3
                    car.rear.vx = car.cvx
                    car.front.vx = car.cvx
                    car.w = 0
                    s.loopBounceTick = tick
                    events.append(.loopSlow)
                }
            }
        }
        s.preCx = car.cx
        // ⑨ 공중 돌기 → 한 바퀴 보너스
        if car.airborne && s.loop == nil { s.airRot += Self.signedTurn(car.a - s.preA) }
        if s.landed {
            let rot = abs(s.airRot)
            let flips = Int((rot + HillFixed.turn / 8) / HillFixed.turn)
            if flips > 0 && !car.crashed && !s.pitFall {
                car.fuel = min(HillCar.fuelFull, car.fuel + HillStunt.flipCoffee * flips)
                let dv = HillStunt.flipSpeed * Int64(flips)
                if car.cvx > 0 {
                    car.cvx += dv
                    car.rear.vx += dv
                    car.front.vx += dv
                }
                events.append(.flip(turns: flips))
            }
            s.airRot = 0
        } else if !car.airborne {
            s.airRot = 0
        }
    }

    /// 고리 걸음: 물리 대신 원을 따라 옮긴다. 고리 안이 아니면 false(물리로).
    func loopStep(_ s: inout HillStuntState, car: inout HillCar, rearSpin: inout Int64, frontSpin: inout Int64,
                  gas: Bool, brake: Bool, live: Bool, tick: Int, events: inout [HillGame.Event.Kind]) -> Bool {
        guard var l = s.loop else { return false }
        let rc = HillStunt.loopRC
        let rw = HillStunt.loopRW
        let g = HillStunt.gravity
        s.preA = car.a
        s.preVx = car.cvx
        s.preVy = car.cvy
        s.landed = false
        // 접선 가속: 중력 −g sinφ · 가속 · 브레이크 · 작은 마찰
        l.vel += -HillFixed.fmul(g, HillFixed.dirY(l.phi)) + (gas ? HillStunt.loopGas : 0) - (brake ? HillStunt.loopGas : 0) - (l.vel >> 10)
        // 붙어 있기: v²/r + g cosφ ≥ 0
        let stick = HillFixed.fdivq(HillFixed.fmul(l.vel, l.vel), rc) + HillFixed.fmul(g, HillFixed.dirX(l.phi))
        l.phi += HillFixed.fmul(HillFixed.fdivq(l.vel, rc), HillStunt.rad2turn)
        if live && car.fuel > 0 { car.fuel -= 1 }
        let done = l.phi >= HillFixed.turn
        let back = l.phi <= 0 && l.vel < 0
        let phi: Int64 = done || back ? 0 : l.phi
        let sx = HillFixed.dirY(phi)
        let cy = HillFixed.dirX(phi)
        car.cx = l.cx0 + HillFixed.fmul(rc, sx)
        car.cy = l.cy0 - HillFixed.fmul(rc, cy)
        car.a = phi & HillFixed.turnMask
        car.cvx = HillFixed.fmul(l.vel, cy)
        car.cvy = HillFixed.fmul(l.vel, sx)
        car.w = HillFixed.fdivq(l.vel, rc)
        let d = HillFixed.fmul(HillFixed.fdivq(HillFixed.fmul(HillCar.frontAnchorX, HillFixed.one), rw), HillStunt.rad2turn)
        let rearAng = phi - d
        let frontAng = phi + d
        car.rear.x = l.cx0 + HillFixed.fmul(rw, HillFixed.dirY(rearAng))
        car.rear.y = l.cy0 - HillFixed.fmul(rw, HillFixed.dirX(rearAng))
        car.rear.vx = HillFixed.fmul(l.vel, HillFixed.dirX(rearAng))
        car.rear.vy = HillFixed.fmul(l.vel, HillFixed.dirY(rearAng))
        car.front.x = l.cx0 + HillFixed.fmul(rw, HillFixed.dirY(frontAng))
        car.front.y = l.cy0 - HillFixed.fmul(rw, HillFixed.dirX(frontAng))
        car.front.vx = HillFixed.fmul(l.vel, HillFixed.dirX(frontAng))
        car.front.vy = HillFixed.fmul(l.vel, HillFixed.dirY(frontAng))
        let spin = HillFixed.fmul(l.vel, HillGame.wheelSpinPerMeter)
        rearSpin = (rearSpin - spin) & HillFixed.turnMask
        frontSpin = (frontSpin - spin) & HillFixed.turnMask
        car.airborne = false
        car.contacts = 2
        s.airTicks = 0
        if done || back {
            // 다 돌았다(오른쪽으로) · 미끄러져 나왔다(왼쪽으로)
            s.loop = nil
            s.loopDone = l.zone
            car.w = 0
            car.a = 0
            if done { events.append(.loop) }
        } else if stick < 0 {
            // 떨어진다 — 물리로 넘기고, 2초 안에 넘어지면 '고리' 탓
            s.loop = nil
            s.loopReleaseTick = tick
            s.loopReleaseZone = l.zone
            car.airborne = true
            car.contacts = 0
        } else {
            s.loop = l
        }
        return true
    }
}

/// 최근 코스 넷(잠금 하나). 코스는 바뀌지 않는 값이라 나눠 써도 된다.
private final class HillStuntShelf: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [HillStuntCourse] = []

    func course(seed: UInt64) -> HillStuntCourse {
        lock.lock()
        defer { lock.unlock() }
        if let hit = items.first(where: { $0.seed == seed }) { return hit }
        let made = HillStuntCourse(seed: seed)
        items.append(made)
        if items.count > 4 { items.removeFirst(items.count - 4) }
        return made
    }
}
