// MARK: - 아잉 탱크 1:1 — 수치 · 판 행 규칙 · 입력 · 사건 · 결과 · 결투 지도 6장(12-18)
//
// 대표 결정 #d_ykh6WskGW6Vy: "한 판에서 서로 쏘는 1:1로, 경쟁만 두기" — 먼저 5점 · 본 시간 90초 · 같으면 30초 연장(먼저 맞히면 이김)
// · 연장도 0점이면 비김 · 제품에 컴퓨터 연습 모드는 없다. 설계 `.claude/games-fb-1212/tank-duel/DESIGN-notes-1212.md` §2 안 A.
// 엔진은 `TankDuelEngine.swift`, 이동은 `TankDrive.swift`. 혼자 판의 각도 표 · 난수 · 지문(`TankMath.swift`) · 포탄 · 지뢰 값 타입
// (`TankShell` · `TankMine`) · 칸 값(바닥 0 · 블록 1~3 · 깨지는 블록 4)을 그대로 쓴다. 정수만 — 세 기기가 같은 값을 낸다.

/// 1:1 수치(혼자 판 '나'와 같은 몸 · 포탄). 바꾸면 1:1 지문이 갈린다.
package enum TankDuelConst {
    package static let players = 2
    package static let radius = TankConst.meRadius
    package static let speed = TankConst.meSpeed
    package static let diagonal = TankConst.meDiagonal
    package static let shellSpeed = TankConst.meShellSpeed
    // 튕김 수 · 쏘는 간격 · 동시 포탄 수는 12-18 대표 메모(#d_QVMdmxxNberz "총알은 3번까지 튀기고 1초에 1발씩")로
    // 판 행 규칙(`TankDuelRules.shellBounces` · `fireCool` · `maxShells`)으로 옮겼다 — 서버 값으로 다듬는다.
    /// 포탄–탱크 맞음 거리(포탄 반쪽 150 + 탱크 360).
    package static let hitReach = TankConst.shellHalf + TankConst.meRadius
    /// 발사 기억(틱). 포탑이 겨눈 쪽에 닿으면(차이 ≤ 2) 그때 나가고, 끝 틱이면 닿지 않았어도 나간다(반 바퀴 = 22틱 안).
    package static let fireBuffer = 30
}

/// 판 행에 굳히는 규칙 값(축구 `rules.*` 와 같은 자리 — 시험 놀이 뒤 서버 값으로 다듬는다). 지문에 들어간다.
package struct TankDuelRules: Equatable, Hashable, Sendable {
    /// 먼저 이 점수면 그 자리에서 이긴다.
    package var targetScore: Int
    /// 본 시간(놀이 틱만 — 점수 뒤 멈춤 · 시작 세기는 안 센다).
    package var regulationTicks: Int
    /// 연장(골든 — 먼저 맞히면 이김).
    package var overtimeTicks: Int
    /// 첫 시작 세기 '3 · 2 · 1'.
    package var startIntroTicks: Int
    /// 맞은 모습을 보여 주는 멈춤.
    package var pointTicks: Int
    /// 판을 처음 모습으로 놓은 뒤 보여 주는 멈춤(맞음 멈춤과 합쳐 1.5초).
    package var respawnTicks: Int
    /// 연장 알림 멈춤.
    package var overtimeIntroTicks: Int
    /// 포탑 회전 상한(틱당 방향 번호 — 6 ≈ 8.4°, 한 바퀴 약 0.7초). 맥 마우스와 폰 막대의 공평 손잡이.
    package var turretStep: Int
    /// 포탄이 벽에 튕기는 횟수(12-18 대표 메모: 3번까지). 그다음 벽에서 사라진다.
    package var shellBounces: Int
    /// 쏜 뒤 다음 발까지 틱(12-18 대표 메모: 1초에 1발 = 60).
    package var fireCool: Int
    /// 한 사람이 판에 둘 수 있는 포탄 수(살아 있는 내 포탄).
    package var maxShells: Int

    package init(targetScore: Int = 5, regulationTicks: Int = 90 * TankConst.ticksPerSecond,
                 overtimeTicks: Int = 30 * TankConst.ticksPerSecond, startIntroTicks: Int = 3 * TankConst.ticksPerSecond,
                 pointTicks: Int = 45, respawnTicks: Int = 45, overtimeIntroTicks: Int = 90, turretStep: Int = 6,
                 shellBounces: Int = 3, fireCool: Int = 60, maxShells: Int = 5) {
        self.targetScore = targetScore
        self.regulationTicks = regulationTicks
        self.overtimeTicks = overtimeTicks
        self.startIntroTicks = startIntroTicks
        self.pointTicks = pointTicks
        self.respawnTicks = respawnTicks
        self.overtimeIntroTicks = overtimeIntroTicks
        self.turretStep = turretStep
        self.shellBounces = shellBounces
        self.fireCool = fireCool
        self.maxShells = maxShells
    }

    /// 대표가 고른 값(5점 · 90초 · 연장 30초 · 12-18 튕김 3 · 1초에 1발).
    package static let standard = TankDuelRules()

    /// 지문 순서 그대로.
    package var values: [Int] {
        [targetScore, regulationTicks, overtimeTicks, startIntroTicks, pointTicks, respawnTicks, overtimeIntroTicks, turretStep,
         shellBounces, fireCool, maxShells]
    }
}

/// 한 사람 한 틱 입력. 정수 꼴은 혼자 판 `TankInput` 과 같은 비트(0~3 이동 · 4~11 겨눔 · 12 겨눔 유효 · 13 발사 · 14 지뢰) —
/// 되감기 장 v2 는 갈래 0 = `packed % 8192`(이동 + 겨눔), 갈래 1 = `packed / 8192`(발사 1 · 지뢰 2)로 나눈다.
package struct TankDuelInput: Equatable, Hashable, Sendable {
    /// 누르고 있는 이동 비트(1 위 · 2 아래 · 4 왼 · 8 오른).
    package var move: Int
    /// 포탑이 갈 쪽(0…255). nil = 지난번 그대로.
    package var aim: Int?
    package var fire: Bool
    package var mine: Bool

    package init(move: Int = 0, aim: Int? = nil, fire: Bool = false, mine: Bool = false) {
        self.move = move & 15
        self.aim = aim.map { (($0 % 256) + 256) % 256 }
        self.fire = fire
        self.mine = mine
    }

    package init(packed v: Int) {
        move = v & 15
        aim = v & TankInput.aimValid != 0 ? (v & 0xFF0) / 16 : nil
        fire = v & TankInput.fire != 0
        mine = v & TankInput.mine != 0
    }

    package var packed: Int { TankInput.make(move: move, aim: aim, fire: fire, mine: mine) }

    package static let none = TankDuelInput()
}

/// 단계. 원시값은 지문에 들어간다.
package enum TankDuelPhase: Int, Sendable, CaseIterable {
    /// 멈춤(시작 세기 · 다시 놓은 판 보여 주기 · 연장 알림) — 입력을 안 받는다.
    case intro = 0
    case playing
    /// 맞음 멈춤.
    case point
    case finished
}

/// 멈춤의 종류(그림 글자). 원시값은 지문에 들어간다.
package enum TankDuelIntro: Int, Sendable {
    case start = 0, respawn, overtime
}

/// 끝난 까닭. 원시값은 지문 · 최종 보고에 들어간다.
package enum TankDuelEnd: Int, Sendable, CaseIterable {
    /// 먼저 목표 점수.
    case target = 1
    /// 본 시간 끝 — 점수가 많은 쪽.
    case time
    /// 연장에서 먼저 맞힘.
    case golden
    /// 연장도 0점.
    case draw
    /// 기권(시험판 ESC · 서버 기권).
    case resign
}

package struct TankDuelResult: Equatable, Hashable, Sendable {
    /// 이긴 자리. nil = 비김.
    package var winner: Int?
    package var end: TankDuelEnd
    package var scores: [Int]
    /// 끝난 틱.
    package var tick: Int
}

/// 마지막 맞음(점수 멈춤 동안 글자).
package struct TankDuelPoint: Equatable, Hashable, Sendable {
    /// 점수를 얻은 자리. nil = 같은 틱에 둘 다 맞음(점수 없음).
    package var scorer: Int?
    /// 맞은 자리마다 '제 탄 · 제 지뢰'였나.
    package var hit: [Bool]
    package var selfInflicted: [Bool]
    /// 맞은 자리마다 '제 지뢰'였나(글자 '내 지뢰에 맞았어요' — 탄과 가른다). 지문 밖.
    package var selfMine: [Bool] = [false, false]
}

/// 한 틱 사건(소리 · 손떨림 · 글자). 지문 밖.
package struct TankDuelEvents: OptionSet, Hashable, Sendable {
    package let rawValue: UInt32
    package init(rawValue: UInt32) { self.rawValue = rawValue }

    package static let fire0 = TankDuelEvents(rawValue: 1 << 0)
    package static let fire1 = TankDuelEvents(rawValue: 1 << 1)
    /// 포탄이 단단한 칸 · 판 밖에서 안 나감('콕').
    package static let fizzle = TankDuelEvents(rawValue: 1 << 2)
    package static let bounce = TankDuelEvents(rawValue: 1 << 3)
    package static let blockBroken = TankDuelEvents(rawValue: 1 << 4)
    package static let shellsCollide = TankDuelEvents(rawValue: 1 << 5)
    package static let mineArmed = TankDuelEvents(rawValue: 1 << 6)
    package static let mineBoom = TankDuelEvents(rawValue: 1 << 7)
    package static let shellFizzled = TankDuelEvents(rawValue: 1 << 8)
    package static let hit0 = TankDuelEvents(rawValue: 1 << 9)
    package static let hit1 = TankDuelEvents(rawValue: 1 << 10)
    /// 한 사람이 1점.
    package static let point = TankDuelEvents(rawValue: 1 << 11)
    /// 같은 틱에 둘 다 맞음 — 점수 없이 다시.
    package static let trade = TankDuelEvents(rawValue: 1 << 12)
    /// 판을 처음 모습으로 다시 놓음.
    package static let roundStart = TankDuelEvents(rawValue: 1 << 13)
    /// 멈춤이 끝나고 움직이기 시작.
    package static let playStart = TankDuelEvents(rawValue: 1 << 14)
    /// 본 시간이 같은 점수로 끝나 연장에 들어감.
    package static let overtime = TankDuelEvents(rawValue: 1 << 15)
    package static let finished = TankDuelEvents(rawValue: 1 << 16)

    package static func fire(_ slot: Int) -> TankDuelEvents { slot == 0 ? .fire0 : .fire1 }
    package static func hit(_ slot: Int) -> TankDuelEvents { slot == 0 ? .hit0 : .hit1 }
}

/// 결투 지도 한 장(13 × 11 · 180° 점대칭 · 블록과 깨지는 블록만 · 적 없음). `@` = 자리 0 의 시작 칸, 자리 1 은 그 점대칭 칸.
package struct TankDuelMap: Equatable, Hashable, Sendable {
    package let name: String
    package let rows: [String]

    /// 칸 값 · 시작 칸 둘. 모르는 글자 · 크기 틀림 · '@' 가 하나가 아니면 nil.
    package func parse() -> (cells: [Int], spawns: [Int])? {
        guard rows.count == TankConst.rows else { return nil }
        var cells = [Int](repeating: 0, count: TankConst.cellCount)
        var start: Int?
        for (y, row) in rows.enumerated() {
            let chars = Array(row)
            guard chars.count == TankConst.cols else { return nil }
            for (x, ch) in chars.enumerated() {
                let c = y * TankConst.cols + x
                switch ch {
                case ".": cells[c] = 0
                case "B": cells[c] = 1
                case "K": cells[c] = 2
                case "M": cells[c] = 3
                case "P": cells[c] = 4
                case "@":
                    if start != nil { return nil }
                    start = c
                default: return nil
                }
            }
        }
        guard let start else { return nil }
        return (cells, [start, TankConst.cellCount - 1 - start])
    }
}

/// 결투 지도 6장. 판 행의 씨앗이 고른다(`index(seed:)` — 두 기기 같은 장). 바꾸면 1:1 지문 · 골든이 갈린다.
/// 만든 법 · 검사: `.claude/games-fb-1212/tank-duel/core-1218/scripts/duel_maps.py`(위 반쪽만 적고 아래는 180° 돌림) —
/// 시험 `TankDuelMapTests` 가 ① 점대칭 ② 가운데 칸이 단단한 블록(시작 자리끼리 바로 안 보임) ③ 모든 바닥이 이어짐
/// ④ 깨지 않고도 두 시작 칸이 이어짐 을 다시 잰다.
package enum TankDuelMaps {
    package static let all: [TankDuelMap] = [
        TankDuelMap(name: "마당", rows: [
            ".............",
            ".............",
            "..BB.....P...",
            "..B......P...",
            ".....KKK.....",
            "..P...M...P..",
            ".....KKK.....",
            "...P......B..",
            "...P.....BB..",
            ".@...........",
            ".............",
        ]),
        TankDuelMap(name: "기둥", rows: [
            ".............",
            ".............",
            "..B...B...B..",
            ".............",
            "..P..B...P...",
            "......B......",
            "...P...B..P..",
            ".............",
            "..B...B...B..",
            ".@...........",
            ".............",
        ]),
        TankDuelMap(name: "깨지는 벽", rows: [
            ".............",
            "......P......",
            "..KK..P...B..",
            "......P......",
            "..P.......P..",
            "PPP...M...PPP",
            "..P.......P..",
            "......P......",
            "..B...P..KK..",
            ".@....P......",
            ".............",
        ]),
        TankDuelMap(name: "두 길", rows: [
            ".............",
            ".............",
            ".KKKK...KKKK.",
            ".............",
            ".....P.P.....",
            "...B..M..B...",
            ".....P.P.....",
            ".............",
            ".KKKK...KKKK.",
            ".@...........",
            ".............",
        ]),
        TankDuelMap(name: "모서리 방", rows: [
            ".............",
            ".......B.....",
            ".......B.....",
            ".......BBB.P.",
            "....P........",
            "....P.M.P....",
            "........P....",
            ".P.BBB.......",
            ".....B.......",
            ".@...B.......",
            ".............",
        ]),
        TankDuelMap(name: "십자", rows: [
            ".............",
            ".............",
            "......K......",
            "...P..K..P...",
            "......K......",
            ".KKK..M..KKK.",
            "......K......",
            "...P..K..P...",
            "......K......",
            ".@...........",
            ".............",
        ]),
    ]

    /// 씨앗 → 지도 번호(씨앗을 6으로 나눈 나머지 — Kotlin `(seed % 6uL).toInt()`).
    package static func index(seed: UInt64) -> Int { Int(seed % UInt64(all.count)) }
}
