import CoreGraphics
import Foundation

/// 말판 숨은 칸의 상태 글(앱 `CheckPlayYut.state`)을 갈라 읽은 것. 자리는 말판 왼쪽 위에서 잰 pt.
struct YutState {
    let fields: [String: String]
    let raw: String
    init(_ raw: String) {
        self.raw = raw
        var f: [String: String] = [:]
        for part in raw.split(separator: " ") {
            guard let eq = part.firstIndex(of: "=") else { continue }
            f[String(part[..<eq])] = String(part[part.index(after: eq)...])
        }
        fields = f
    }
    subscript(_ key: String) -> String { fields[key] ?? "" }
    var isProbe: Bool { fields["phase"] != nil }
    var mayThrow: Bool { self["turn"] == "me" && self["phase"] == "throwing" && self["ready"] == "1" }
    var mayMove: Bool { self["turn"] == "me" && self["phase"] == "moving" && self["ready"] == "1" && !self["legal"].isEmpty }
    var over: Bool { self["win"] != "-" && isProbe }
    var pick: Int? { Int(self["pick"]) }
    var pending: [Int] {
        self["pending"].split(separator: ",").compactMap { ["빽도": -1, "도": 1, "개": 2, "걸": 3, "윷": 4, "모": 5][String($0)] }
    }
    /// `열쇠:x,y;…` → 열쇠별 말판 안 자리.
    func points(_ key: String) -> [String: CGPoint] {
        var out: [String: CGPoint] = [:]
        for part in self[key].split(separator: ";") {
            let kv = part.split(separator: ":"), xy = (kv.last ?? "").split(separator: ",").compactMap { Double($0) }
            if kv.count == 2, xy.count == 2 { out[String(kv[0])] = CGPoint(x: xy[0], y: xy[1]) }
        }
        return out
    }
}
