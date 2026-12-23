import CoreGraphics

/// 산타 보스전 판 상태(앱 `CheckPlaySanta` 가 숨은 칸 `santa-state` · 기록 파일에 내는 글). 키=값을 빈칸으로 이은 글이다.
/// 자리(bx · plx · py · start · again · exit · skill)는 판 상자(웹뷰) 안 pt — 왼쪽 위 원점.
struct SantaState {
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

    var isProbe: Bool { fields["phase"] != nil }
    var phase: String { fields["phase"] ?? "?" }
    func int(_ key: String) -> Int { Int(fields[key] ?? "") ?? -1 }
    func num(_ key: String) -> Double { Double(fields[key] ?? "") ?? -1 }
    var round: Int { int("round") }
    var paused: Bool { fields["paused"] == "1" }
    var isOpen: Bool { fields["open"] == "1" }
    var opens: Int { int("opens") }
    var hearts: Int { int("hearts") }
    var hp: Int { int("hp") }
    var shots: Int { int("shots") }
    var hits: Int { int("hits") }
    var clr: String { fields["clr"] ?? "" }
    var screen: String { fields["scr"] ?? "" }
    var bx: Double { num("bx") }
    var plx: Double { num("plx") }
    var py: Double { num("py") }
    var boardWidth: Double { num("bw") }
    var boardHeight: Double { num("bh") }

    func point(_ key: String) -> CGPoint? {
        let xy = (fields[key] ?? "").split(separator: ",").compactMap { Double($0) }
        return xy.count == 2 ? CGPoint(x: xy[0], y: xy[1]) : nil
    }

    var summary: String {
        "단계 \(phase) · 판 \(round) · 멈춤 \(paused ? 1 : 0) · 하트 \(hearts) · 산타 기운 \(hp)/\(int("max")) · 던짐 \(shots) · 맞힘 \(hits)"
            + " · 서버 \(clr.isEmpty ? "-" : clr) · 화면 \(screen.isEmpty ? "-" : screen) · 아잉이 \(Int(plx)) · 산타 \(Int(bx))"
    }
}
