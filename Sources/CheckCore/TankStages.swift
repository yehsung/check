// MARK: - 아잉 탱크 — 20판 지도(글자 상수 · 맥 · 폰 · 안드로이드가 같은 글자)
//
// 설계서 SPEC-v0.1 §5(판 구성 · 지도 규칙) + v0.2 §1(이름 바꾸기 — 사무실 · 소품 컨셉을 걷어 냄).
// 1~5번째 지도는 설계서 §5.3 글자 그대로, 6~20번째는 engine 갈래가 같은 규칙으로 그렸다
// (`tank_tools.py maps` 와 시험 `TankStageTests` 가 ① 13×11 ② 깨지는 블록을 지나갈 수 있다고 칠 때 모든 바닥이 내 칸과 이어짐
//  ③ 모든 적이 내 시작 칸에서 체비셰프 5칸 이상 ④ 3번째부터 적 하나 이상은 시작 자리에서 바로 안 보임 을 잰다).
// 지도는 골든 `tank/stages.json` 으로 잠근다 — 글자 하나를 바꾸면 골든이 갈린다.
//
// 지도 글자(v0.1 글자를 그대로 쓰고 뜻만 v0.2 이름):
//   `.` 바닥   `B` 안 깨지는 블록(한 칸)   `K` 안 깨지는 막대(이어진 K 가 1~4칸 막대 하나)   `M` 안 깨지는 블록(한 칸 — B 와 같은 그림)
//   `P` 깨지는 블록   `@` 내 시작 칸   `s` 큰 탱크 부하가 나오는 자리(바닥)
//   `z` 멈춤 · `c` 끈끈이 · `r` 돌진 · `w` 순찰 · `n` 블록 · `u` 방패 · `h` 호출 · `f` 세 갈래 · `X` 큰 탱크
// 칸 번호 = y · 13 + x(위 → 아래, 왼 → 오른). 칸 값 = 바닥 0 · B 1 · K 2 · M 3 · 깨지는 블록 4 · 놓는 중 5.

/// 판 하나의 정의. 판 번호가 큰 탱크 체력(10번째 3 · 20번째 5)과 둘째 모습(20번째)을 정한다 — 장면 시험은 따로 줄 수 있다.
package struct TankStageDef: Equatable, Hashable, Sendable {
    package let number: Int
    /// 판 시작 화면의 할 일 한 줄.
    package let line: String
    /// 13글자 × 11줄.
    package let rows: [String]
    package let bossHP: Int
    /// 체력 2 이하에서 둘째 모습(포탄 94 · 480틱마다 부하).
    package let bossPhase2: Bool

    package init(number: Int, line: String, rows: [String], bossHP: Int? = nil, bossPhase2: Bool? = nil) {
        self.number = number
        self.line = line
        self.rows = rows
        self.bossHP = bossHP ?? (number == 20 ? 5 : 3)
        self.bossPhase2 = bossPhase2 ?? (number == 20)
    }

    /// 지도를 칸 값 · 내 시작 칸 · 적(종류, 칸) · 부하 자리로 푼다. 모르는 글자 · 크기 틀림이면 nil.
    package func parse() -> TankStageLayout? {
        guard rows.count == TankConst.rows else { return nil }
        var cells = [Int](repeating: 0, count: TankConst.cellCount)
        var me: Int?
        var enemies: [(kind: TankKind, cell: Int)] = []
        var spawns: [Int] = []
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
                    if me != nil { return nil }
                    me = c
                case "s": spawns.append(c)
                default:
                    guard let kind = TankKind(letter: ch) else { return nil }
                    enemies.append((kind, c))
                }
            }
        }
        guard let me else { return nil }
        return TankStageLayout(cells: cells, me: me, enemies: enemies, spawns: spawns)
    }
}

/// 풀어 놓은 지도.
package struct TankStageLayout: Sendable {
    package let cells: [Int]
    package let me: Int
    package let enemies: [(kind: TankKind, cell: Int)]
    package let spawns: [Int]
}

/// 20판 표(설계서 §5.1 의 적 구성 · v0.2 이름의 할 일 한 줄).
package enum TankStages {
    package static let count = 20
    /// 이어하기 자리(묶음 첫 판). 처음부터 = 1.
    package static let checkpoints = [1, 6, 11, 16]

    package static func stage(_ number: Int) -> TankStageDef {
        precondition(number >= 1 && number <= count, "판 번호는 1~20")
        return all[number - 1]
    }

    /// 판 번호가 든 이어하기 자리(1 · 6 · 11 · 16).
    package static func checkpoint(containing number: Int) -> Int {
        ((max(1, min(number, count)) - 1) / 5) * 5 + 1
    }

    package static let all: [TankStageDef] = [
        TankStageDef(number: 1, line: "자는 탱크 둘 깨우기", rows: [
            ".............",
            ".........PPP.",
            "...BB....P.z.",
            "...B.....P...",
            ".............",
            "......M......",
            ".............",
            "...KKK.......",
            "..........z..",
            ".@...........",
            ".............",
        ]),
        TankStageDef(number: 2, line: "끈끈이 바닥 조심", rows: [
            ".............",
            ".z...........",
            ".....KKKK....",
            ".............",
            "..B.......B..",
            "..B...c...B..",
            "..B.......B..",
            ".............",
            "....KKKK.....",
            "...........@.",
            ".............",
        ]),
        TankStageDef(number: 3, line: "돌진 탱크가 달려와요", rows: [
            "z............",
            ".BBB..P..BBB.",
            ".............",
            ".K.r.....r.K.",
            ".K.........K.",
            ".K..MM.MM..K.",
            ".............",
            ".BBB..P..BBB.",
            ".............",
            "......@......",
            ".............",
        ]),
        TankStageDef(number: 4, line: "블록 벽이 자라요", rows: [
            ".............",
            ".w.........w.",
            "...PP...PP...",
            "...P..B..P...",
            "......B......",
            ".MM...n...MM.",
            "......B......",
            "...P..B..P...",
            "...PP...PP...",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 5, line: "방패는 옆에서", rows: [
            ".............",
            ".....z.......",
            ".BB.......BB.",
            ".B..PPPPP..B.",
            "......u......",
            "..K.......K..",
            "..K...M...K..",
            "..K.......K..",
            ".w...........",
            ".............",
            "...........@.",
        ]),
        TankStageDef(number: 6, line: "호출 탱크가 불러 모아요", rows: [
            ".............",
            ".w....h....w.",
            ".............",
            "..KKK...KKK..",
            ".............",
            ".....B.B.....",
            ".B.........B.",
            ".B..P...P..B.",
            ".............",
            "......@......",
            ".............",
        ]),
        TankStageDef(number: 7, line: "포탄이 세 갈래로", rows: [
            ".............",
            "..z........f.",
            ".............",
            ".BB..KKK..BB.",
            ".............",
            "...P..c..P...",
            "...P.....P...",
            "...P.....P...",
            ".............",
            ".M.........M.",
            "......@......",
        ]),
        TankStageDef(number: 8, line: "바닥 조심, 길목 조심", rows: [
            ".............",
            ".c.........n.",
            ".............",
            ".KK..BBB..KK.",
            ".............",
            "r............",
            ".............",
            "..B..P.P..B..",
            "..B.......B..",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 9, line: "방패 뒤 세 갈래", rows: [
            "......f......",
            ".....BBB.....",
            "......u......",
            ".............",
            ".w..K...K..w.",
            "....K...K....",
            ".............",
            "..PP.....PP..",
            ".............",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 10, line: "큰 탱크 등장", rows: [
            ".............",
            "..z.......z..",
            ".............",
            "...KK...KK...",
            ".............",
            "......X......",
            ".............",
            ".B..PP.PP..B.",
            ".B.........B.",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 11, line: "다 같이 모여요", rows: [
            ".............",
            ".w...........",
            "...BB...BB...",
            ".....h.......",
            "...........w.",
            "..KKK...KKK..",
            ".............",
            "....P...P....",
            ".c...........",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 12, line: "돌진 탱크 셋", rows: [
            ".............",
            ".....f.......",
            ".BBB.....BBB.",
            ".............",
            ".r.........r.",
            ".....r.......",
            ".KK.......KK.",
            "....M...M....",
            ".............",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 13, line: "방패 둘", rows: [
            "......z......",
            "..u.......u..",
            ".............",
            "..PPP...PPP..",
            ".............",
            "......n......",
            ".B.........B.",
            ".B...KKK...B.",
            ".............",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 14, line: "모이는 곳을 노려요", rows: [
            "z...........z",
            ".............",
            "...BBB.BBB...",
            "......h......",
            ".............",
            "..u.......w..",
            ".............",
            "..KK.....KK..",
            ".............",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 15, line: "세 갈래 둘, 돌진 둘", rows: [
            ".............",
            ".f.........f.",
            ".............",
            "..BB.....BB..",
            ".....r.r.....",
            ".............",
            ".KKK.....KKK.",
            ".............",
            "....P...P....",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 16, line: "블록 미로", rows: [
            ".............",
            ".c.........c.",
            ".............",
            ".PP.P...P.PP.",
            ".....n.n.....",
            ".PP.......PP.",
            "...P.P.P.P...",
            ".............",
            "..B.......B..",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 17, line: "긴 호출", rows: [
            ".............",
            ".w....h....w.",
            ".............",
            "..BB.....BB..",
            ".....KKK.....",
            ".w.........u.",
            ".............",
            "...P.....P...",
            ".............",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 18, line: "정신없는 판", rows: [
            ".............",
            "..f.......c..",
            ".............",
            ".BB...u...BB.",
            ".............",
            "r...........r",
            ".............",
            "...KK...KK...",
            ".............",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 19, line: "마지막 고비", rows: [
            ".............",
            ".f....h....u.",
            ".............",
            "..KKK...KKK..",
            ".............",
            "r.....n......",
            ".............",
            "..B.......B..",
            "..B..P.P..B..",
            ".............",
            "......@......",
        ]),
        TankStageDef(number: 20, line: "큰 탱크, 마지막", rows: [
            ".............",
            "..s.......s..",
            ".............",
            "...B.....B...",
            "......X......",
            "...B.....B...",
            ".............",
            ".....KKK.....",
            ".............",
            ".............",
            "......@......",
        ]),
    ]
}
