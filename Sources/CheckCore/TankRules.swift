// MARK: - 아잉 탱크 — 정수 엔진(CheckCore, 맥 · 아이폰 공용 · 안드로이드 Kotlin 의 원본)
//
// 정본: `.claude/minigames-1206/tank/v2/SPEC-v0.2-DELTA.md`(이름 · 그림) > `tank/SPEC-v0.1.md` §3 규칙 · §4 적 · §5 판 ·
// §8 점수 · §9 엔진 산수. 이 파일은 한 틱(§9.5)과 단계 흐름(§3.1) · 점수(§8.1) · 지문(§9.7)이다.
// 적 생각 · 길찾기 · 시선 · 튕김 계산은 `TankAI.swift`, 각도 표 · 난수 · FNV 는 `TankMath.swift`, 지도는 `TankStages.swift`,
// 화면 쪽 틱 쌓기 · 입력 걸쇠는 `TankGame.swift`.
// 비트 대조 기준은 이 코드를 보지 않고 설계서에서 따로 쓴 파이썬 참조(`tank/scratch-engine-*/py/tankref.py`)다.
//
// ── 세 기기 같음의 뿌리 ─────────────────────────────────────────────────────────────────────
// · 1칸 = 1024u, 판 13 × 11칸, 1틱 = 1/60초. 규칙 값은 모두 `Int`(Swift 64비트 = Kotlin `Long`). 실수 · 각도 함수 · 제곱근 · 벽시계 없음.
// · 나눗셈은 `/`(0 쪽 버림)만. 거리는 제곱끼리 비교. 값은 ±2³¹ 안에 머문다(가장 큰 곱 = 판 대각선² ≈ 3억).
// · 처리 순서(§9.5 의 1~14)가 곧 결정성이다. 바꾸면 골든이 바로 갈린다.
// · 엔진은 '나'를 슬롯 0 으로만 안다(1:1 다음 단계에서 슬롯 1 도 사람 입력을 받게 — 전역 '나' 없음).
//
// ── 설계서가 비워 둔 자리 — engine 갈래가 정한 것(파이썬 참조와 같은 목록) ───────────────────────────
//  틱 입력 한 정수: 비트 0~3 이동(1 위 · 2 아래 · 4 왼 · 8 오른, 반대끼리는 그 축 0) · 4~11 겨눔 번호 · 12 겨눔 유효 · 13 발사 누름 · 14 지뢰 누름.
//  발사 기억: 누른 틱부터 6틱(그 틱 포함). 쉼은 발사 단계 첫머리에서 1씩 준다 → 쏜 뒤 12틱째에 다시 쏜다.
//   나가는 자리가 단단한 칸 · 판 밖이면 안 나감(쉼 안 씀, 누름은 버림). 깨지는 블록과 겹치면 겹친 블록을 모두 깨고 포탄은 없음(쉼 씀).
//  쏜 탱크 면제: 면제 틱 6(되받아침 10)을 부딪힘 단계 끝에서 1씩 준다 → 쏜 틱 포함 6틱 동안 쏜 탱크에 안 맞는다.
//  상자 겹침은 모두 '엄격히 작다'(|dx| < 반쪽 합). 원 거리는 '≤'(포탄–탱크 · 포탄끼리 · 지뢰 터짐 · 돌진–나).
//  포탄끼리는 주인이 다른 쌍만 지운다 — 세 갈래 탄 셋은 나가는 자리끼리 약 134u(< 300)라 같은 주인 쌍을 빼지 않으면
//   나가자마자 서로 지운다(설계서 §3.3 · §4.2 를 함께 지키는 자리).
//  놓는 중 칸(5): 탱크 · 포탄 · 시선을 막지 않고 적 길찾기만 막는다. 20틱 뒤 비었으면 깨지는 블록, 아니면 바닥.
//  지뢰 터짐은 깨지는 블록(4)만 깬다(놓는 중 칸은 그대로). 지뢰는 주인 칸을 갖는다(1:1 대비 — 혼자 판은 늘 0).
//  적 칸 차지: 살아 있는 적은 '떠난 칸'(cell)과 '가는 칸'(next)을 잡는다. 길찾기 이웃 순서 = 오른 · 아래 · 왼 · 위.
//  '생각 시점'에만 난수를 꺼낸다: 쏠 확률(100% 면 안 꺼냄) → 흔들림(0 이면 안 꺼냄), 걷기 목표, 큰 탱크 이웃 고르기,
//   돌진 탱크는 칸 가운데에 설 때마다(직진 25% · 나 쪽 60%). 모두 적 번호 순.
//  큰 탱크: 걷기는 생각 시점 · 칸 가운데에서 목표가 없거나 닿았을 때 — 체비셰프 < 3 이면 체비셰프가 가장 커지는 열린 이웃(같으면
//   오른 · 아래 · 왼 · 위 먼저), > 6 이면 BFS 로 나에게 다가가는 첫 칸, 그 밖(또는 다가갈 길 없음)은 열린 이웃 가운데 난수.
//   튕김 계산의 유령 포탄은 실제 포탄과 같은 빠르기(둘째 모습 94), 나가는 자리부터, 깨지는 블록도 벽으로 친다.
//  호출 탱크: 준비 · 모임 동안 걷기 목표를 고르지 않고 칸 가운데에 서 있는다. 모임이 시작되는 틱에 모일 동료를 정한다.
//  큰 탱크 부하: 둘째 모습이 된 뒤 480틱마다(살아 있는 부하 < 2) 지도 `s` 자리 가운데 첫 빈 자리. 부하는 멈춤 탱크.
//  단계: 소개 90 · 판 깸 60 · 맞음 75 · 다 깸 90 · 끝 60(틱). 목숨은 맞음이 시작되는 틱에 준다.
//  묶음 틱은 소개 · 놀이 · 판 깸 · 맞음 틱마다 +1, 묶음 첫 판(1 · 6 · 11 · 16)에 **새로** 들어설 때만 0.

/// 수치(설계서 §3 · §4 표). 바꾸면 골든 `tank/rules.json` 이 갈린다.
package enum TankConst {
    package static let cell = 1024
    package static let cols = 13
    package static let rows = 11
    package static let cellCount = cols * rows
    package static let width = cols * cell
    package static let height = rows * cell
    package static let ticksPerSecond = 60

    // 단계(틱)
    package static let introTicks = 90
    package static let clearTicks = 60
    package static let hitTicks = 75
    package static let allClearTicks = 90
    package static let overTicks = 60
    // 판 시간 상한 3분 · 경고 2분 30초. 초 × 틱으로 쓴다 — 값(10800 · 9000틱)이 자리 비움 서버 상수와 같은 숫자라
    // 맥 소스 계약(`awayThresholdsAreNeverHardcodedInClientSource`)이 그 리터럴을 금지한다. 값은 그대로다(골든 rules.json 이 잰다).
    package static let timeLimit = 180 * ticksPerSecond
    package static let timeWarnFrom = 150 * ticksPerSecond
    package static let lives = 3
    package static let lastStage = 20

    // 나
    package static let meRadius = 360
    package static let meSpeed = 41
    package static let meDiagonal = 29
    package static let meSlow = 20
    package static let meSlowDiagonal = 14
    package static let meShellSpeed = 85
    package static let meMaxShells = 4
    package static let meCool = 12
    package static let meBounces = 1
    package static let fireBuffer = 6
    package static let assistOffset = 300
    package static let assistStep = 20

    // 포탄
    package static let shellHalf = 150
    /// 나가는 자리 = 탱크 가운데 + 방향 × (탱크 반지름 + 이 값) — 150(포탄) + 40(틈).
    package static let muzzleGap = 190
    package static let shooterImmune = 6
    package static let reflectImmune = 10
    package static let shellLife = 600
    package static let shellPair = 300
    package static let aimTolerance = 2
    package static let tripleSpread = 10
    package static let shieldFront = 32

    // 지뢰
    package static let mineFuse = 240
    package static let mineHalf = 300
    package static let mineReach = 1_434
    /// 마지막 1초(그림 — 빨리 깜빡).
    package static let mineLastSecond = 60

    // 적 특수
    package static let stickyEvery = 240
    package static let stickyLife = 600
    package static let stickyMax = 4
    package static let buildEvery = 300
    package static let buildTicks = 20
    package static let buildMax = 6
    package static let buildNear = 5
    package static let callEvery = 420
    package static let callPrep = 60
    package static let callTicks = 300
    package static let callReach = 7
    package static let ramStraight = 25
    package static let ramToward = 60
    package static let ramPause = 18
    package static let bossInvuln = 90
    package static let bossBonus = 3
    package static let bossNear = 3
    package static let bossFar = 6
    package static let bossShellSpeed2 = 94
    package static let summonEvery = 480
    package static let summonMax = 2
    package static let ghostTicks = 120
    package static let ghostArm = 10
    package static let ghostNear = 600

    // 점수(§8.1 · §8.2)
    package static let stageScore = 100_000
    package static let timeCap = 99_999
    /// 서버 `minigame_score_cap('tank')` 와 글자까지 같게.
    package static let maxScore = 2_099_999

    @inline(__always) package static func centerX(_ c: Int) -> Int { (c % cols) * cell + 512 }
    @inline(__always) package static func centerY(_ c: Int) -> Int { (c / cols) * cell + 512 }
    /// 판 안 좌표(0 이상)의 칸 번호.
    @inline(__always) package static func cellOf(_ x: Int, _ y: Int) -> Int { (y / cell) * cols + x / cell }
    @inline(__always) package static func chebyshev(_ a: Int, _ b: Int) -> Int {
        max(abs(a % cols - b % cols), abs(a / cols - b / cols))
    }
    /// 이웃 순서 오른 · 아래 · 왼 · 위.
    package static let steps: [(dx: Int, dy: Int)] = [(1, 0), (0, 1), (-1, 0), (0, -1)]
    /// 칸 c 의 d 쪽 이웃(판 밖이면 −1).
    @inline(__always) package static func neighbor(_ c: Int, _ d: Int) -> Int {
        let x = c % cols + steps[d].dx
        let y = c / cols + steps[d].dy
        return x >= 0 && x < cols && y >= 0 && y < rows ? y * cols + x : -1
    }

    /// 점수 한 정수(§8.1): `깬 판 × 100000 + (99999 − min(묶음 0.1초, 99999))`, 깬 판 0 이면 0.
    package static func score(clearedStage: Int, groupTicks: Int) -> Int {
        guard clearedStage > 0 else { return 0 }
        return clearedStage * stageScore + (timeCap - min(groupTicks / 6, timeCap))
    }

    /// 점수 → (깬 판, 묶음 시간 0.1초). 화면 글자 '13번째 판 · 1:23.4' 의 재료.
    package static func decode(score: Int) -> (stage: Int, deciseconds: Int) {
        guard score > 0 else { return (0, 0) }
        return (score / stageScore, timeCap - score % stageScore)
    }
}

/// 탱크 종류. 원시값은 지문 · 골든에 들어간다. 내부 키는 v0.2 §1 의 영어 이름.
package enum TankKind: Int, CaseIterable, Sendable {
    case me = 0, stationary, sticky, rammer, patrol, builder, shield, caller, triple, boss

    package init?(letter: Character) {
        switch letter {
        case "z": self = .stationary
        case "c": self = .sticky
        case "r": self = .rammer
        case "w": self = .patrol
        case "n": self = .builder
        case "u": self = .shield
        case "h": self = .caller
        case "f": self = .triple
        case "X": self = .boss
        default: return nil
        }
    }

    package var letter: Character {
        switch self {
        case .me: return "@"
        case .stationary: return "z"
        case .sticky: return "c"
        case .rammer: return "r"
        case .patrol: return "w"
        case .builder: return "n"
        case .shield: return "u"
        case .caller: return "h"
        case .triple: return "f"
        case .boss: return "X"
        }
    }

    package var key: String {
        switch self {
        case .me: return "me"
        case .stationary: return "stationary"
        case .sticky: return "sticky"
        case .rammer: return "rammer"
        case .patrol: return "patrol"
        case .builder: return "builder"
        case .shield: return "shield"
        case .caller: return "caller"
        case .triple: return "triple"
        case .boss: return "boss"
        }
    }

    /// 설계서 §4.2 표 한 줄(나는 §3.2).
    package var spec: TankKindSpec { TankKindSpec.table[rawValue] }

    /// 목표 칸을 난수로 고르며 걷는 적(BFS 2~5칸).
    package var wanders: Bool { self == .sticky || self == .patrol || self == .builder || self == .shield || self == .caller }
    /// 호출 탱크가 불러 모으는 적.
    package var gathers: Bool { self == .sticky || self == .patrol || self == .builder || self == .shield }
}

/// 종류별 수치. 생각 주기 0 = 생각 시점 없음(돌진은 칸마다), 회전 0 = 포탑 없음.
package struct TankKindSpec: Equatable, Sendable {
    package let radius: Int
    package let speed: Int
    package let period: Int
    package let rotation: Int
    package let cool: Int
    package let maxShells: Int
    package let shellSpeed: Int
    package let bounces: Int
    package let jitter: Int
    /// 쏠 확률(%).
    package let fireChance: Int

    package static let table: [TankKindSpec] = [
        // 나(이동 · 쉼 · 탄 · 튕김은 TankConst me*)
        .init(radius: 360, speed: 0, period: 0, rotation: 0, cool: 12, maxShells: 4, shellSpeed: 85, bounces: 1, jitter: 0, fireChance: 100),
        .init(radius: 360, speed: 0, period: 30, rotation: 2, cool: 150, maxShells: 1, shellSpeed: 68, bounces: 1, jitter: 6, fireChance: 70),   // 멈춤
        .init(radius: 360, speed: 17, period: 30, rotation: 3, cool: 150, maxShells: 1, shellSpeed: 68, bounces: 1, jitter: 6, fireChance: 60),  // 끈끈이
        .init(radius: 360, speed: 51, period: 0, rotation: 0, cool: 0, maxShells: 0, shellSpeed: 0, bounces: 0, jitter: 0, fireChance: 0),       // 돌진
        .init(radius: 360, speed: 20, period: 30, rotation: 3, cool: 120, maxShells: 1, shellSpeed: 77, bounces: 1, jitter: 5, fireChance: 80),  // 순찰
        .init(radius: 360, speed: 14, period: 30, rotation: 2, cool: 240, maxShells: 1, shellSpeed: 68, bounces: 1, jitter: 8, fireChance: 50),  // 블록
        .init(radius: 360, speed: 15, period: 30, rotation: 2, cool: 180, maxShells: 1, shellSpeed: 68, bounces: 1, jitter: 6, fireChance: 60),  // 방패
        .init(radius: 360, speed: 12, period: 30, rotation: 2, cool: 240, maxShells: 1, shellSpeed: 68, bounces: 1, jitter: 8, fireChance: 50),  // 호출
        .init(radius: 360, speed: 0, period: 30, rotation: 2, cool: 200, maxShells: 3, shellSpeed: 60, bounces: 0, jitter: 0, fireChance: 100),  // 세 갈래
        .init(radius: 480, speed: 17, period: 15, rotation: 4, cool: 150, maxShells: 2, shellSpeed: 85, bounces: 2, jitter: 0, fireChance: 100), // 큰 탱크
    ]
}

/// 엔진 단계. 원시값은 지문에 들어간다.
package enum TankPhase: Int, Sendable, CaseIterable {
    /// 시작 카드(화면이 고름) — 틱이 흐르지 않는다.
    case ready = 0
    /// 판 시작 1.5초: 판이 보이되 멈춤.
    case intro
    case playing
    /// 판 깸 1초.
    case cleared
    /// 맞음 1.25초 — 끝나면 같은 판 처음부터 또는 끝.
    case hit
    /// 20번째를 깸 1.5초.
    case allClear
    /// 목숨을 다 씀 1초.
    case over
    case result
}

/// 한 틱 사건(그림 · 손떨림 · 읽어 주기용). 지문에는 안 들어가지만 파이썬 참조와 틱마다 대조한다.
package struct TankEvents: OptionSet, Hashable, Sendable {
    package let rawValue: UInt32
    package init(rawValue: UInt32) { self.rawValue = rawValue }

    package static let fire = TankEvents(rawValue: 1 << 0)
    /// 내 포탄이 단단한 칸 · 판 밖에서 안 나감('콕').
    package static let fizzle = TankEvents(rawValue: 1 << 1)
    package static let enemyFire = TankEvents(rawValue: 1 << 2)
    package static let bounce = TankEvents(rawValue: 1 << 3)
    package static let blockBroken = TankEvents(rawValue: 1 << 4)
    package static let shellsCollide = TankEvents(rawValue: 1 << 5)
    package static let mineArmed = TankEvents(rawValue: 1 << 6)
    package static let mineBoom = TankEvents(rawValue: 1 << 7)
    package static let enemyDown = TankEvents(rawValue: 1 << 8)
    package static let bossHit = TankEvents(rawValue: 1 << 9)
    /// 무적 중인 큰 탱크에 닿아 포탄만 사라짐.
    package static let bossShrug = TankEvents(rawValue: 1 << 10)
    package static let reflect = TankEvents(rawValue: 1 << 11)
    package static let meHit = TankEvents(rawValue: 1 << 12)
    package static let timeUp = TankEvents(rawValue: 1 << 13)
    package static let stageStart = TankEvents(rawValue: 1 << 14)
    package static let stageClear = TankEvents(rawValue: 1 << 15)
    package static let allClear = TankEvents(rawValue: 1 << 16)
    package static let gameOver = TankEvents(rawValue: 1 << 17)
    /// 6 · 11 · 16번째 판에 새로 들어섬 — 화면이 이어하기 자리를 저장한다.
    package static let checkpoint = TankEvents(rawValue: 1 << 18)
    package static let stickyDrop = TankEvents(rawValue: 1 << 19)
    package static let blockPlacing = TankEvents(rawValue: 1 << 20)
    package static let blockPlaced = TankEvents(rawValue: 1 << 21)
    /// 호출 탱크 머리 위 '!'(준비 시작).
    package static let callerRing = TankEvents(rawValue: 1 << 22)
    package static let meetingStart = TankEvents(rawValue: 1 << 23)
    package static let minionSummon = TankEvents(rawValue: 1 << 24)
    package static let rammerTurn = TankEvents(rawValue: 1 << 25)
    /// 포탄이 튕김을 다 쓰고 벽에 닿음 · 수명 끝('퐁').
    package static let shellFizzled = TankEvents(rawValue: 1 << 26)
    package static let result = TankEvents(rawValue: 1 << 27)
    package static let placingFailed = TankEvents(rawValue: 1 << 28)
}

/// 그림 효과 한 점(지문 밖). 틱마다 비우고 그 틱의 것만 담는다.
package struct TankFx: Equatable, Sendable {
    package enum Kind: Int, Sendable {
        case boom, blockBreak, enemyDown, meHit, reflect, bounce, fizzle, bossHit
    }

    package let kind: Kind
    package let x: Int
    package let y: Int
}

/// 탱크 한 대(나 · 적 · 부하 모두 같은 칸 모음 — 지문 순서 = 선언 순서, `TankEngine.unitFieldNames`).
package struct TankUnit: Equatable, Hashable, Sendable {
    package var kind: TankKind
    package var alive = true
    package var x: Int
    package var y: Int
    /// 포탑 방향 번호.
    package var aim = 0
    /// 쏘기 쉼(틱).
    package var cool = 0
    /// 나만: 발사 기억 남은 틱.
    package var fireBuffer = 0
    package var hp = 1
    /// 큰 탱크 무적 남은 틱.
    package var invuln = 0
    /// 큰 탱크가 맞을 때마다 +3 되는 이동 덤.
    package var bonus = 0
    /// 0 보통 · 1 도망 · 2 모이기.
    package var mode = 0
    package var gatherBy = -1
    /// 떠난 칸 · 가는 칸 · 목표 칸(나는 늘 −1).
    package var cell = -1
    package var next = -1
    package var target = -1
    /// 돌진 탱크 진행 방향(0 오른 · 1 아래 · 2 왼 · 3 위) · 방향 바꿈 멈춤.
    package var dir = 0
    package var pause = 0
    package var shieldDir = 0
    package var want = 0
    package var aiming = false
    /// 특수 타이머(끈끈이 240 · 블록 300 · 호출 420 · 큰 탱크 부하 480).
    package var timer = 0
    package var callPrep = 0
    package var callLeft = 0
    package var buildCell = -1
    package var buildLeft = 0
    package var placed = 0
    package var minion = false

    package init(kind: TankKind, x: Int, y: Int) {
        self.kind = kind
        self.x = x
        self.y = y
    }

    package var radius: Int { kind.spec.radius }

    /// 지문 순서 그대로의 값 27개.
    package var values: [Int] {
        [kind.rawValue, alive ? 1 : 0, x, y, aim, cool, fireBuffer, hp, invuln, bonus, mode, gatherBy,
         cell, next, target, dir, pause, shieldDir, want, aiming ? 1 : 0, timer, callPrep,
         callLeft, buildCell, buildLeft, placed, minion ? 1 : 0]
    }
}

package struct TankShell: Equatable, Hashable, Sendable {
    package var id: Int
    package var owner: Int
    package var x: Int
    package var y: Int
    package var vx: Int
    package var vy: Int
    package var bounces = 0
    package var maxBounces: Int
    package var age = 0
    package var immuneTank: Int
    package var immuneLeft: Int
    package var dead = false

    package init(id: Int, owner: Int, x: Int, y: Int, vx: Int, vy: Int, maxBounces: Int, immuneTank: Int, immuneLeft: Int) {
        self.id = id
        self.owner = owner
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.maxBounces = maxBounces
        self.immuneTank = immuneTank
        self.immuneLeft = immuneLeft
    }

    package var values: [Int] { [id, owner, x, y, vx, vy, bounces, maxBounces, age, immuneTank, immuneLeft] }
}

package struct TankMine: Equatable, Hashable, Sendable {
    package var id: Int
    package var owner: Int
    package var x: Int
    package var y: Int
    package var fuse: Int
    /// 포탄에 닿았거나 이웃 터짐 범위 — 다음 지뢰 단계에서 터진다.
    package var flagged = false
    package var dead = false

    package init(id: Int, owner: Int, x: Int, y: Int, fuse: Int) {
        self.id = id
        self.owner = owner
        self.x = x
        self.y = y
        self.fuse = fuse
    }

    package var values: [Int] { [id, owner, x, y, fuse, flagged ? 1 : 0] }
}

/// 끈끈이 바닥 한 칸(칸 번호 순으로 둔다).
package struct TankSticky: Equatable, Hashable, Sendable {
    package var cell: Int
    package var left: Int
    package var owner: Int
}

/// 틱 입력 한 정수(§9.8): 비트 0~3 이동 · 4~11 겨눔 · 12 겨눔 유효 · 13 발사 · 14 지뢰.
package enum TankInput {
    package static let up = 1
    package static let down = 2
    package static let left = 4
    package static let right = 8
    package static let aimValid = 1 << 12
    package static let fire = 1 << 13
    package static let mine = 1 << 14

    package static func make(move: Int = 0, aim: Int? = nil, fire: Bool = false, mine: Bool = false) -> Int {
        var v = move & 15
        if let aim { v |= (((aim % 256) + 256) % 256) << 4 | aimValid }
        if fire { v |= Self.fire }
        if mine { v |= Self.mine }
        return v
    }
}

/// 엔진 상태 전부. 값 타입이라 복사해 두면 그 순간이 그대로 남는다.
package struct TankEngine: Equatable, Sendable {
    package let runSeed: UInt64
    package let startStage: Int
    /// 시험 장면용 판 정의(번호 → 정의). 비면 20판 표.
    package let custom: [Int: TankStageDef]

    package var tickNo = 0
    package var phase: TankPhase = .ready
    package var phaseLeft = 0
    package var stage: Int
    package var attempt = 0
    package var lives = TankConst.lives
    /// 이번 놀이에서 마지막으로 깬 판 · 그때의 묶음 틱(점수 재료).
    package var cleared = 0
    package var clearGroupTicks = 0
    package var groupTicks = 0
    package var stageTick = 0
    package var rng = TankRandom(state: 0)
    package var nextShellId = 1
    package var nextMineId = 1
    package var cells = [Int](repeating: 0, count: TankConst.cellCount)
    package var sticky: [TankSticky] = []
    /// 슬롯 0 = 나, 1… = 지도 순서(위 → 아래, 왼 → 오른)의 적, 그 뒤 불려 온 부하.
    package var tanks: [TankUnit] = []
    package var shells: [TankShell] = []
    package var mines: [TankMine] = []
    /// 지금 판의 부하 자리 · 둘째 모습 여부.
    package var spawns: [Int] = []
    package var bossPhase2 = false

    package var events: TankEvents = []
    package var fx: [TankFx] = []
    /// 이번 틱에 내가 맞았나(틱 안에서만 쓰는 값 — 지문 밖).
    var meHitThisTick = false

    package init(seed: UInt64, startStage: Int = 1, custom: [Int: TankStageDef] = [:]) {
        precondition(startStage >= 1 && (startStage <= TankConst.lastStage || custom[startStage] != nil), "시작 판")
        runSeed = seed
        self.startStage = startStage
        self.custom = custom
        stage = startStage
    }

    package func stageDef(_ n: Int) -> TankStageDef { custom[n] ?? TankStages.stage(n) }

    // MARK: 단계

    /// 시작 카드 → 첫 판 소개.
    package mutating func start() {
        precondition(phase == .ready, "이미 시작했다")
        events = []
        fx = []
        enterStage(startStage, attempt: 0)
    }

    package var isPlaying: Bool { phase == .playing }
    package var isFinished: Bool { phase == .result }

    /// 지금 점수(§8.1).
    package var score: Int { TankConst.score(clearedStage: cleared, groupTicks: clearGroupTicks) }

    /// 그만두기 · 뒤로 · 5분 정지 상한 — 그때까지 깬 판으로 끝.
    package mutating func interrupt() {
        guard phase != .result else { return }
        phase = .result
        phaseLeft = 0
    }

    mutating func enterStage(_ s: Int, attempt a: Int) {
        stage = s
        attempt = a
        if a == 0 && (s - 1) % 5 == 0 { groupTicks = 0 }
        load(stageDef(s))
        rng = TankRandom(runSeed: runSeed, stage: s, attempt: a)
        phase = .intro
        phaseLeft = TankConst.introTicks
        stageTick = 0
        events.insert(.stageStart)
        if a == 0 && (s == 6 || s == 11 || s == 16) { events.insert(.checkpoint) }
    }

    mutating func load(_ def: TankStageDef) {
        guard let layout = def.parse() else { preconditionFailure("판 \(def.number) 지도를 못 읽었다") }
        cells = layout.cells
        sticky = []
        shells = []
        mines = []
        nextShellId = 1
        nextMineId = 1
        spawns = layout.spawns
        bossPhase2 = def.bossPhase2
        let mx = TankConst.centerX(layout.me)
        let my = TankConst.centerY(layout.me)
        var me = TankUnit(kind: .me, x: mx, y: my)
        me.aim = 192
        tanks = [me]
        for (kind, c) in layout.enemies {
            let ex = TankConst.centerX(c)
            let ey = TankConst.centerY(c)
            var t = TankUnit(kind: kind, x: ex, y: ey)
            t.cell = c
            t.aim = TankMath.index(mx - ex, my - ey, previous: 0)
            t.shieldDir = t.aim
            t.want = t.aim
            t.hp = kind == .boss ? def.bossHP : 1
            switch kind {
            case .sticky: t.timer = TankConst.stickyEvery
            case .builder: t.timer = TankConst.buildEvery
            case .caller: t.timer = TankConst.callEvery
            case .boss: t.timer = TankConst.summonEvery
            default: t.timer = 0
            }
            tanks.append(t)
        }
    }

    /// 한 틱(1/60초). 준비 · 결과 단계에서는 아무것도 안 한다.
    package mutating func tick(_ input: Int) {
        events = []
        fx = []
        if phase == .ready || phase == .result { return }
        tickNo += 1
        if phase == .intro || phase == .playing || phase == .cleared || phase == .hit { groupTicks += 1 }
        if phase == .playing {
            play(input)
            return
        }
        phaseLeft -= 1
        if phaseLeft > 0 { return }
        switch phase {
        case .intro:
            phase = .playing
            phaseLeft = 0
            stageTick = 0
        case .cleared:
            enterStage(stage + 1, attempt: 0)
        case .hit:
            if lives > 0 {
                enterStage(stage, attempt: attempt + 1)
            } else {
                phase = .over
                phaseLeft = TankConst.overTicks
                events.insert(.gameOver)
            }
        default:
            phase = .result
            phaseLeft = 0
            events.insert(.result)
        }
    }

    // MARK: 한 놀이 틱(§9.5)

    mutating func play(_ input: Int) {
        stageTick += 1
        meHitThisTick = false
        // 2. 입력
        let mv = input & 15
        let mx = (mv & TankInput.right != 0 ? 1 : 0) - (mv & TankInput.left != 0 ? 1 : 0)
        let my = (mv & TankInput.down != 0 ? 1 : 0) - (mv & TankInput.up != 0 ? 1 : 0)
        if input & TankInput.aimValid != 0 { tanks[0].aim = (input & 0xFF0) / 16 }
        if input & TankInput.fire != 0 { tanks[0].fireBuffer = TankConst.fireBuffer }
        let wantsMine = input & TankInput.mine != 0
        // 3. 적 생각(그 틱 처음의 적 수만 — 이 틱에 불려 온 부하는 다음 틱부터)
        let thinkers = tanks.count
        for i in 1..<max(thinkers, 1) { think(i) }
        // 4. 나 이동
        moveMe(mx, my)
        // 5. 적 이동
        for i in 1..<max(tanks.count, 1) { moveEnemy(i) }
        // 6. 포탑 · 방패 회전
        for i in 1..<max(tanks.count, 1) { rotate(i) }
        // 7. 발사(나 먼저)
        fireMe()
        for i in 1..<max(tanks.count, 1) { fireEnemy(i) }
        // 8. 지뢰 놓기
        if wantsMine && !mines.contains(where: { !$0.dead && $0.owner == 0 }) {
            mines.append(TankMine(id: nextMineId, owner: 0, x: tanks[0].x, y: tanks[0].y, fuse: TankConst.mineFuse))
            nextMineId += 1
            events.insert(.mineArmed)
        }
        // 9. 포탄 이동(id 순)
        for s in shells.indices where !shells[s].dead {
            shells[s].age += 1
            if shells[s].age > TankConst.shellLife {
                shells[s].dead = true
                events.insert(.shellFizzled)
                fx.append(TankFx(kind: .fizzle, x: shells[s].x, y: shells[s].y))
                continue
            }
            if moveShell(s, xAxis: true) { _ = moveShell(s, xAxis: false) }
        }
        // 10. 부딪힘
        collide()
        // 11. 지뢰
        tickMines()
        // 12. 끈끈이 · 놓는 중 블록
        for f in sticky.indices { sticky[f].left -= 1 }
        sticky.removeAll { $0.left <= 0 }
        for i in tanks.indices where tanks[i].buildLeft > 0 {
            tanks[i].buildLeft -= 1
            guard tanks[i].buildLeft == 0 else { continue }
            let c = tanks[i].buildCell
            guard cells[c] == 5 else { continue }
            if cellFreeForBlock(c) {
                cells[c] = 4
                events.insert(.blockPlaced)
            } else {
                cells[c] = 0
                events.insert(.placingFailed)
            }
        }
        // 13. 지움
        shells.removeAll { $0.dead }
        mines.removeAll { $0.dead }
        // 14. 판정 — 같은 틱에 마지막 적이 쓰러지고 나도 맞으면 깬 것으로 친다.
        if tanks.dropFirst().allSatisfy({ !$0.alive || $0.minion }) {
            for i in tanks.indices.dropFirst() where tanks[i].minion { tanks[i].alive = false }
            cleared = stage
            clearGroupTicks = groupTicks
            events.insert(.stageClear)
            if stage >= TankConst.lastStage {
                phase = .allClear
                phaseLeft = TankConst.allClearTicks
                events.insert(.allClear)
            } else {
                phase = .cleared
                phaseLeft = TankConst.clearTicks
            }
        } else if meHitThisTick {
            lives -= 1
            phase = .hit
            phaseLeft = TankConst.hitTicks
        } else if stageTick >= TankConst.timeLimit {
            lives -= 1
            phase = .hit
            phaseLeft = TankConst.hitTicks
            events.insert(.timeUp)
        }
    }

    // MARK: 칸 · 상자

    /// 반쪽 `half` 상자가 판 밖으로 나갔나 + 겹친 판 안 칸들.
    func boxCells(_ x: Int, _ y: Int, _ half: Int) -> (out: Bool, cells: [Int]) {
        let lx = x - half, hx = x + half, ly = y - half, hy = y + half
        let out = lx < 0 || hx > TankConst.width || ly < 0 || hy > TankConst.height
        let x0 = max(lx, 0) / TankConst.cell, x1 = (min(hx, TankConst.width) - 1) / TankConst.cell
        let y0 = max(ly, 0) / TankConst.cell, y1 = (min(hy, TankConst.height) - 1) / TankConst.cell
        var list: [Int] = []
        if x0 <= x1 && y0 <= y1 {
            for cy in y0...y1 { for cx in x0...x1 { list.append(cy * TankConst.cols + cx) } }
        }
        return (out, list)
    }

    @inline(__always) static func isSolid(_ code: Int) -> Bool { code >= 1 && code <= 3 }
    @inline(__always) static func isWall(_ code: Int) -> Bool { code >= 1 && code <= 4 }

    /// 내 탱크 상자가 판 밖 · 블록(깨지는 것 포함) · 살아 있는 적 상자와 겹치나.
    func meBlocked(_ x: Int, _ y: Int) -> Bool {
        let b = boxCells(x, y, TankConst.meRadius)
        if b.out { return true }
        if b.cells.contains(where: { Self.isWall(cells[$0]) }) { return true }
        for t in tanks.dropFirst() where t.alive {
            let r = t.radius + TankConst.meRadius
            if abs(x - t.x) < r && abs(y - t.y) < r { return true }
        }
        return false
    }

    func onSticky(_ x: Int, _ y: Int) -> Bool {
        let c = TankConst.cellOf(x, y)
        return sticky.contains { $0.cell == c }
    }

    func ownShells(_ slot: Int) -> Int { shells.reduce(0) { $0 + (!$1.dead && $1.owner == slot ? 1 : 0) } }

    /// 블록이 될 수 있는 칸: 살아 있는 탱크 상자 · 살아 있는 포탄 상자와 안 겹치고, 적이 잡지 않았고, 지뢰 가운데가 없다.
    func cellFreeForBlock(_ c: Int) -> Bool {
        let x0 = (c % TankConst.cols) * TankConst.cell
        let y0 = (c / TankConst.cols) * TankConst.cell
        let x1 = x0 + TankConst.cell, y1 = y0 + TankConst.cell
        for t in tanks where t.alive {
            let r = t.radius
            if t.x - r < x1 && t.x + r > x0 && t.y - r < y1 && t.y + r > y0 { return false }
        }
        for s in shells where !s.dead {
            let h = TankConst.shellHalf
            if s.x - h < x1 && s.x + h > x0 && s.y - h < y1 && s.y + h > y0 { return false }
        }
        for t in tanks.dropFirst() where t.alive && (t.cell == c || t.next == c) { return false }
        for m in mines where !m.dead && TankConst.cellOf(m.x, m.y) == c { return false }
        return true
    }

    // MARK: 나

    mutating func moveMe(_ mx: Int, _ my: Int) {
        if mx == 0 && my == 0 { return }
        let diagonal = mx != 0 && my != 0
        let slow = onSticky(tanks[0].x, tanks[0].y)
        let sp = slow ? (diagonal ? TankConst.meSlowDiagonal : TankConst.meSlow) : (diagonal ? TankConst.meDiagonal : TankConst.meSpeed)
        var blockedX = false, blockedY = false
        if mx != 0 {
            let nx = tanks[0].x + mx * sp
            if meBlocked(nx, tanks[0].y) { blockedX = true } else { tanks[0].x = nx }
        }
        if my != 0 {
            let ny = tanks[0].y + my * sp
            if meBlocked(tanks[0].x, ny) { blockedY = true } else { tanks[0].y = ny }
        }
        if diagonal { return }
        // 모서리 도움: 한 축으로 막혔는데 지금 줄(칸) 가운데와 어긋남이 300u 이하이고 그 줄 앞 칸이 비었으면 가운데 쪽으로 최대 20u.
        let x = tanks[0].x, y = tanks[0].y
        if mx != 0 && blockedX {
            let row = y / TankConst.cell
            let off = y - (row * TankConst.cell + 512)
            if off != 0 && abs(off) <= TankConst.assistOffset {
                let edge = mx > 0 ? x + TankConst.meRadius + sp - 1 : x - TankConst.meRadius - sp
                if edge >= 0 && edge < TankConst.width {
                    let code = cells[row * TankConst.cols + edge / TankConst.cell]
                    if code == 0 || code == 5 {
                        let st = min(TankConst.assistStep, abs(off))
                        let ny = off > 0 ? y - st : y + st
                        if !meBlocked(x, ny) { tanks[0].y = ny }
                    }
                }
            }
        }
        if my != 0 && blockedY {
            let col = x / TankConst.cell
            let off = x - (col * TankConst.cell + 512)
            if off != 0 && abs(off) <= TankConst.assistOffset {
                let edge = my > 0 ? y + TankConst.meRadius + sp - 1 : y - TankConst.meRadius - sp
                if edge >= 0 && edge < TankConst.height {
                    let code = cells[(edge / TankConst.cell) * TankConst.cols + col]
                    if code == 0 || code == 5 {
                        let st = min(TankConst.assistStep, abs(off))
                        let nx = off > 0 ? x - st : x + st
                        if !meBlocked(nx, y) { tanks[0].x = nx }
                    }
                }
            }
        }
    }

    mutating func fireMe() {
        if tanks[0].cool > 0 { tanks[0].cool -= 1 }
        guard tanks[0].fireBuffer > 0 else { return }
        if tanks[0].cool == 0 && ownShells(0) < TankConst.meMaxShells {
            if spawnShell(owner: 0, dir: tanks[0].aim, speed: TankConst.meShellSpeed, maxBounces: TankConst.meBounces) == 0 {
                events.insert(.fizzle)
            } else {
                tanks[0].cool = TankConst.meCool
                events.insert(.fire)
            }
            tanks[0].fireBuffer = 0
        } else {
            tanks[0].fireBuffer -= 1
        }
    }

    /// 0 = 안 나감(단단한 칸 · 판 밖) · 1 = 깨지는 블록을 깨고 사라짐 · 2 = 나감.
    mutating func spawnShell(owner: Int, dir k: Int, speed: Int, maxBounces: Int) -> Int {
        let t = tanks[owner]
        let d = TankMath.dir(k)
        let off = t.radius + TankConst.muzzleGap
        let sx = t.x + off * d.x / TankConst.cell
        let sy = t.y + off * d.y / TankConst.cell
        let b = boxCells(sx, sy, TankConst.shellHalf)
        let breakable = b.cells.filter { cells[$0] == 4 }
        if !breakable.isEmpty {
            for c in breakable {
                cells[c] = 0
                fx.append(TankFx(kind: .blockBreak, x: TankConst.centerX(c), y: TankConst.centerY(c)))
            }
            events.insert(.blockBroken)
            return 1
        }
        if b.out || b.cells.contains(where: { Self.isSolid(cells[$0]) }) { return 0 }
        shells.append(TankShell(id: nextShellId, owner: owner, x: sx, y: sy, vx: speed * d.x / TankConst.cell,
                                vy: speed * d.y / TankConst.cell, maxBounces: maxBounces,
                                immuneTank: owner, immuneLeft: TankConst.shooterImmune))
        nextShellId += 1
        return 2
    }

    /// 한 축 이동. false 면 포탄이 사라졌다.
    mutating func moveShell(_ s: Int, xAxis: Bool) -> Bool {
        let v = xAxis ? shells[s].vx : shells[s].vy
        if v == 0 { return true }
        let nx = xAxis ? shells[s].x + v : shells[s].x
        let ny = xAxis ? shells[s].y : shells[s].y + v
        let b = boxCells(nx, ny, TankConst.shellHalf)
        let breakable = b.cells.filter { cells[$0] == 4 }
        if !breakable.isEmpty {
            for c in breakable {
                cells[c] = 0
                fx.append(TankFx(kind: .blockBreak, x: TankConst.centerX(c), y: TankConst.centerY(c)))
            }
            shells[s].dead = true
            events.insert(.blockBroken)
            return false
        }
        if b.out || b.cells.contains(where: { Self.isSolid(cells[$0]) }) {
            if shells[s].bounces < shells[s].maxBounces {
                if xAxis { shells[s].vx = -shells[s].vx } else { shells[s].vy = -shells[s].vy }
                shells[s].bounces += 1
                events.insert(.bounce)
                fx.append(TankFx(kind: .bounce, x: shells[s].x, y: shells[s].y))
                return true
            }
            shells[s].dead = true
            events.insert(.shellFizzled)
            fx.append(TankFx(kind: .fizzle, x: shells[s].x, y: shells[s].y))
            return false
        }
        if xAxis { shells[s].x = nx } else { shells[s].y = ny }
        return true
    }

    /// 적이 포탄 · 터짐에 맞음(큰 탱크는 체력 · 무적).
    mutating func damage(_ slot: Int) {
        if tanks[slot].kind == .boss {
            if tanks[slot].invuln > 0 {
                events.insert(.bossShrug)
                return
            }
            tanks[slot].hp -= 1
            tanks[slot].invuln = TankConst.bossInvuln
            tanks[slot].bonus += TankConst.bossBonus
            events.insert(.bossHit)
            fx.append(TankFx(kind: .bossHit, x: tanks[slot].x, y: tanks[slot].y))
            if tanks[slot].hp <= 0 {
                tanks[slot].alive = false
                events.insert(.enemyDown)
                fx.append(TankFx(kind: .enemyDown, x: tanks[slot].x, y: tanks[slot].y))
            }
            return
        }
        tanks[slot].alive = false
        events.insert(.enemyDown)
        fx.append(TankFx(kind: .enemyDown, x: tanks[slot].x, y: tanks[slot].y))
    }

    mutating func markMeHit() {
        if !meHitThisTick {
            events.insert(.meHit)
            fx.append(TankFx(kind: .meHit, x: tanks[0].x, y: tanks[0].y))
        }
        meHitThisTick = true
    }

    mutating func collide() {
        // ① 포탄끼리(id 작은 쌍부터, 주인이 다른 쌍만)
        let pairR2 = TankConst.shellPair * TankConst.shellPair
        for a in shells.indices where !shells[a].dead {
            for b in shells.indices where b > a && !shells[b].dead && shells[b].owner != shells[a].owner {
                let dx = shells[a].x - shells[b].x, dy = shells[a].y - shells[b].y
                if dx * dx + dy * dy <= pairR2 {
                    shells[a].dead = true
                    shells[b].dead = true
                    events.insert(.shellsCollide)
                    break
                }
            }
        }
        // ② 포탄–지뢰
        let reach = TankConst.mineHalf + TankConst.shellHalf
        for s in shells.indices where !shells[s].dead {
            for m in mines.indices where !mines[m].dead {
                if abs(shells[s].x - mines[m].x) < reach && abs(shells[s].y - mines[m].y) < reach {
                    mines[m].flagged = true
                    shells[s].dead = true
                    break
                }
            }
        }
        // ③ 포탄–탱크(나 먼저, 슬롯 순 — 첫 맞음 하나만)
        for s in shells.indices where !shells[s].dead {
            for slot in tanks.indices where tanks[slot].alive {
                if shells[s].immuneTank == slot && shells[s].immuneLeft > 0 { continue }
                let r = TankConst.shellHalf + tanks[slot].radius
                let dx = shells[s].x - tanks[slot].x, dy = shells[s].y - tanks[slot].y
                if dx * dx + dy * dy > r * r { continue }
                if slot == 0 {
                    shells[s].dead = true
                    markMeHit()
                } else if tanks[slot].kind == .shield
                            && abs(TankMath.diff(TankMath.index(dx, dy, previous: tanks[slot].shieldDir), tanks[slot].shieldDir))
                            <= TankConst.shieldFront {
                    shells[s].vx = -shells[s].vx
                    shells[s].vy = -shells[s].vy
                    shells[s].owner = slot
                    shells[s].immuneTank = slot
                    shells[s].immuneLeft = TankConst.reflectImmune
                    events.insert(.reflect)
                    fx.append(TankFx(kind: .reflect, x: shells[s].x, y: shells[s].y))
                } else {
                    damage(slot)
                    shells[s].dead = true
                }
                break
            }
        }
        // ④ 돌진–나
        let ram2 = (2 * TankConst.meRadius) * (2 * TankConst.meRadius)
        for slot in tanks.indices.dropFirst() where tanks[slot].alive && tanks[slot].kind == .rammer {
            let dx = tanks[slot].x - tanks[0].x, dy = tanks[slot].y - tanks[0].y
            if dx * dx + dy * dy <= ram2 { markMeHit() }
        }
        for s in shells.indices where !shells[s].dead && shells[s].immuneLeft > 0 { shells[s].immuneLeft -= 1 }
    }

    mutating func tickMines() {
        for m in mines.indices where !mines[m].dead { mines[m].fuse -= 1 }
        let boom = mines.indices.filter { !mines[$0].dead && (mines[$0].fuse <= 0 || mines[$0].flagged) }
        let r2 = TankConst.mineReach * TankConst.mineReach
        for m in boom {
            mines[m].dead = true
            let mx = mines[m].x, my = mines[m].y
            events.insert(.mineBoom)
            fx.append(TankFx(kind: .boom, x: mx, y: my))
            let ex = tanks[0].x - mx, ey = tanks[0].y - my
            if ex * ex + ey * ey <= r2 { markMeHit() }
            for slot in tanks.indices.dropFirst() where tanks[slot].alive {
                let dx = tanks[slot].x - mx, dy = tanks[slot].y - my
                if dx * dx + dy * dy <= r2 { damage(slot) }
            }
            for s in shells.indices where !shells[s].dead {
                let dx = shells[s].x - mx, dy = shells[s].y - my
                if dx * dx + dy * dy <= r2 { shells[s].dead = true }
            }
            for o in mines.indices where !mines[o].dead && !boom.contains(o) {
                let dx = mines[o].x - mx, dy = mines[o].y - my
                if dx * dx + dy * dy <= r2 { mines[o].flagged = true }
            }
            let cx = mx / TankConst.cell, cy = my / TankConst.cell
            for yy in (cy - 1)...(cy + 1) where yy >= 0 && yy < TankConst.rows {
                for xx in (cx - 1)...(cx + 1) where xx >= 0 && xx < TankConst.cols {
                    let c = yy * TankConst.cols + xx
                    if cells[c] == 4 {
                        cells[c] = 0
                        events.insert(.blockBroken)
                        fx.append(TankFx(kind: .blockBreak, x: TankConst.centerX(c), y: TankConst.centerY(c)))
                    }
                }
            }
        }
    }

    // MARK: 지문(§9.7)

    /// 지문에 먹이는 값 전부(순서가 곧 계약 — 골든 `tank/rules.json` 의 `fingerprintOrder`).
    package func fingerprintValues() -> [Int] {
        var v: [Int] = [tickNo, phase.rawValue, phaseLeft, stage, attempt, lives, cleared, clearGroupTicks, groupTicks,
                        stageTick, Int(Int64(bitPattern: rng.state)), nextShellId, nextMineId, startStage]
        v += cells
        v.append(sticky.count)
        for f in sticky { v += [f.cell, f.left, f.owner] }
        v.append(tanks.count)
        for t in tanks { v += t.values }
        v.append(shells.count)
        for s in shells { v += s.values }
        v.append(mines.count)
        for m in mines { v += m.values }
        return v
    }

    package var fingerprint: UInt64 {
        var h = TankFNV()
        for x in fingerprintValues() { h.add(x) }
        return h.value
    }

    package static let headerFieldNames = ["tick", "phase", "phaseLeft", "stage", "attempt", "lives", "cleared", "clearGroupTicks",
                                           "groupTicks", "stageTick", "rng", "nextShellId", "nextMineId", "startStage"]
    package static let unitFieldNames = ["kind", "alive", "x", "y", "aim", "cool", "fireBuffer", "hp", "invuln", "bonus", "mode",
                                         "gatherBy", "cell", "next", "target", "dir", "pause", "shieldDir", "want", "aiming", "timer",
                                         "callPrep", "callLeft", "buildCell", "buildLeft", "placed", "minion"]
    package static let shellFieldNames = ["id", "owner", "x", "y", "vx", "vy", "bounces", "maxBounces", "age", "immuneTank", "immuneLeft"]
    package static let mineFieldNames = ["id", "owner", "x", "y", "fuse", "flagged"]
    package static let stickyFieldNames = ["cell", "left", "owner"]
}
