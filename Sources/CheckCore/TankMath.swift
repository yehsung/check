// MARK: - 아잉 탱크 — 정수 산수(각도 표 · 방향 번호 · 난수 · 지문)
//
// 설계서 `.claude/minigames-1206/tank/SPEC-v0.1.md` §9.1 · §9.3 · §9.6 · §9.7(이름은 `v2/SPEC-v0.2-DELTA.md`).
// 표 Q · T 는 설계 도우미 `tank_tools.py tables` 가 찍은 글자 그대로다 — 앱은 각도 함수를 부르지 않는다.
// 맥 · 폰(Swift `Int` = 64비트)과 안드로이드(Kotlin `Long`)가 같은 값을 내야 하므로:
// · 나눗셈은 `/`(0 쪽 버림) 하나뿐. 음수에 `>>` 를 쓰지 않는다. 실수를 쓰지 않는다.
// · 감기 산술(`&+` · `&*`)은 난수 · 지문 두 곳에만.

/// 256방향 각도 표와 방향 함수. 방향 번호 0 = 오른쪽, 64 = 아래, 128 = 왼쪽, 192 = 위(화면 y 아래로 → 시계 방향).
package enum TankMath {
    /// `Q[r] = round(1024 · sin(r · π/128))`, r = 0…64(사분면 65칸).
    package static let q: [Int] = [
        0, 25, 50, 75, 100, 125, 150, 175, 200, 224, 249, 273, 297, 321, 345, 369,
        392, 415, 438, 460, 483, 505, 526, 548, 569, 590, 610, 630, 650, 669, 688, 706,
        724, 742, 759, 775, 792, 807, 822, 837, 851, 865, 878, 891, 903, 915, 926, 936,
        946, 955, 964, 972, 980, 987, 993, 999, 1004, 1009, 1013, 1016, 1019, 1021, 1023, 1024, 1024,
    ]
    /// `T[j] = round(65536 · tan((j + 0.5) · π/128))`, j = 0…31(반 걸음 경계의 기울기).
    package static let t: [Int] = [
        804, 2414, 4026, 5644, 7268, 8901, 10545, 12202, 13874, 15564, 17273, 19005,
        20762, 22546, 24360, 26208, 28093, 30018, 31986, 34002, 36071, 38196, 40382,
        42636, 44963, 47369, 49863, 52451, 55144, 57950, 60880, 63947,
    ]

    /// 방향 번호 → 단위 벡터 × 1024. 번호는 먼저 0…255 로 맞춘다.
    package static func dir(_ k: Int) -> (x: Int, y: Int) {
        let k = ((k % 256) + 256) % 256
        let quadrant = k / 64
        let r = k % 64
        switch quadrant {
        case 0: return (q[64 - r], q[r])
        case 1: return (-q[r], q[64 - r])
        case 2: return (-q[64 - r], -q[r])
        default: return (q[r], -q[64 - r])
        }
    }

    /// 벡터 → 가장 가까운 방향 번호(정수만). 0 벡터면 `previous`.
    package static func index(_ dx: Int, _ dy: Int, previous: Int) -> Int {
        if dx == 0 && dy == 0 { return previous }
        let ax = abs(dx)
        let ay = abs(dy)
        let kq = ax >= ay ? count(ax, ay) : 64 - count(ay, ax)
        if dx >= 0 && dy >= 0 { return kq % 256 }
        if dx < 0 && dy >= 0 { return 128 - kq }
        if dx < 0 && dy < 0 { return 128 + kq }
        return (256 - kq) % 256
    }

    /// `#{ j : b·65536 > a·T[j] }` (a ≥ b ≥ 0).
    private static func count(_ a: Int, _ b: Int) -> Int {
        var n = 0
        for j in 0..<32 where b * 65_536 > a * t[j] { n += 1 }
        return n
    }

    /// 짧은 쪽 차이(−128…127): `((원함 − 지금 + 384) % 256) − 128`. 두 값은 0…255.
    @inline(__always) package static func diff(_ want: Int, _ current: Int) -> Int {
        ((want - current + 384) % 256) - 128
    }
}

/// SplitMix64(`MiniGameRandom` 과 같은 식). 상태는 지문에 들어간다.
package struct TankRandom: Equatable, Hashable, Sendable {
    package var state: UInt64

    package init(state: UInt64) { self.state = state }

    /// 판 시도마다 새 상태: `runSeed &+ 판 &* φ64 &+ 시도 &* 0xD1B5…`.
    package init(runSeed: UInt64, stage: Int, attempt: Int) {
        state = runSeed &+ UInt64(stage) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(attempt) &* 0xD1B5_4A32_D192_ED03
    }

    package mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// `난수(n)` = 위 31비트를 n 으로 나눈 나머지(n ≥ 1). Kotlin: `((next() ushr 33) % n).toInt()`.
    package mutating func roll(_ n: Int) -> Int {
        Int((next() >> 33) % UInt64(n))
    }
}

/// FNV-1a 64 — 정수를 8바이트 리틀엔디언으로 먹인다(음수는 2의 보수 비트 그대로).
package struct TankFNV: Equatable, Sendable {
    package static let offset: UInt64 = 0xcbf2_9ce4_8422_2325
    package static let prime: UInt64 = 0x0000_0100_0000_01b3
    package private(set) var value: UInt64 = TankFNV.offset

    package init() {}

    package mutating func add(_ v: Int) { add(UInt64(bitPattern: Int64(v))) }

    package mutating func add(_ v: UInt64) {
        var u = v
        for _ in 0..<8 {
            value ^= u & 0xFF
            value = value &* Self.prime
            u >>= 8
        }
    }
}
