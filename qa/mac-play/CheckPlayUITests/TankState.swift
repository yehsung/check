import CoreGraphics

/// 판 칸의 손쉬운 사용 값(앱 `CheckPlayProbe.tankState`)을 갈라 읽은 것. 키=값을 빈칸으로 이은 글이다.
/// 자리(`me` · `foes`)는 판 상자 안 pt(왼쪽 위 원점), `meU` 는 엔진 단위.
struct TankState {
    let raw: String
    let fields: [String: String]

    init(_ raw: String) {
        self.raw = raw
        var f: [String: String] = [:]
        for part in raw.split(separator: " ") {
            guard let eq = part.firstIndex(of: "=") else { continue }
            f[String(part[..<eq])] = String(part[part.index(after: eq)...])
        }
        fields = f
    }

    var phase: String { fields["phase"] ?? "?" }
    var isProbe: Bool { fields["phase"] != nil }
    func int(_ key: String) -> Int { Int(fields[key] ?? "") ?? -1 }
    var nextShell: Int { int("nextShell") }
    var myShells: Int { int("myShells") }
    var myMines: Int { int("myMines") }
    var lives: Int { int("lives") }
    var score: Int { int("score") }
    var stage: Int { int("stage") }
    var attempt: Int { int("attempt") }
    var aim: Int { int("aim") }

    static func pair(_ text: String?) -> (Int, Int)? {
        guard let text else { return nil }
        let xy = text.split(separator: ",").compactMap { Int($0) }
        return xy.count == 2 ? (xy[0], xy[1]) : nil
    }

    var meU: (x: Int, y: Int)? { Self.pair(fields["meU"]).map { (x: $0.0, y: $0.1) } }
    var me: CGPoint? { Self.pair(fields["me"]).map { CGPoint(x: $0.0, y: $0.1) } }
    var foes: [CGPoint] {
        (fields["foes"] ?? "").split(separator: ";").compactMap { Self.pair(String($0)) }.map { CGPoint(x: $0.0, y: $0.1) }
    }

    /// 내 탱크에서 가장 가까운 적(판 상자 pt).
    var nearestFoe: CGPoint? {
        guard let me else { return foes.first }
        return foes.min { hypot($0.x - me.x, $0.y - me.y) < hypot($1.x - me.x, $1.y - me.y) }
    }

    /// 같은 판 같은 시도 안에서 (dx, dy) 쪽으로 간 거리(엔진 단위). 판이 바뀌었으면 nil(맞아서 처음 자리로 돌아간 경우).
    func progress(from before: TankState, dx: Int, dy: Int) -> Int? {
        guard stage == before.stage, attempt == before.attempt, let a = before.meU, let b = meU else { return nil }
        return (b.x - a.x) * dx + (b.y - a.y) * dy
    }

    var summary: String {
        "단계 \(phase) · 판 \(stage) · 목숨 \(lives) · 점수 \(score) · 내 자리 \(fields["meU"] ?? "?") · 겨눔 \(aim) · 적 \(foes.count) · 내 포탄 \(myShells) · 지뢰 \(myMines)"
    }
}
