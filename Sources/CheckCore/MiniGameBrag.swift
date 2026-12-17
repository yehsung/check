import Foundation

// 〔맥 0.4.9 · 12-18 기능 조사 16번 · 대표 #d_T8pL8z38PPG8 "앞지른 사람이 [자랑하기]로 한마디 보내기"〕 서버 그대로 · 세 기기 앱만 · 하루 한 번.
// 새 오늘 최고점을 올린 뒤 오늘 순위를 견줘 앞지른 사람이 있을 때만 결과 줄에 한 줄 + [자랑하기] → 정해 둔 한마디를 지금 있는 1:1 메시지로 보낸다.
// 글 · 규칙은 안드로이드(판 16 · MiniGameBrag.kt) · 아이폰과 같다 — .claude/feature-survey-1218/android/HANDOFF-android-13-16-17.md '16번'.

/// 결과 줄의 자랑하기 한 줄. `peerID` 는 소문자 사용자 id.
package struct MiniGameBrag: Equatable, Sendable {
    package enum State: Equatable, Sendable { case ready, sending, sent, failed }
    package let kind: MiniGameKind
    /// KST 날짜(yyyy-MM-dd) — 하루 한 번 열쇠의 날.
    package let day: String
    package let peerID: String
    package let peerName: String
    package var state: State
    /// 실패한 까닭(1:1 메시지와 같은 글). 실패일 때만.
    package var failure: String?

    package init(kind: MiniGameKind, day: String, peerID: String, peerName: String, state: State = .ready, failure: String? = nil) {
        self.kind = kind
        self.day = day
        self.peerID = peerID
        self.peerName = peerName
        self.state = state
        self.failure = failure
    }
}

package enum MiniGameBragText {
    /// 결과 줄 한 마디.
    package static func line(_ name: String) -> String { "오늘 순위에서 \(name)님을 앞질렀어요" }
    package static let button = "자랑하기"
    package static let sent = "보냈어요"
    package static let retry = "다시 보내기"
    /// 보내는 한마디.
    package static func message(_ kind: MiniGameKind, name: String) -> String { "[\(kind.title)] 오늘 순위에서 \(name)님을 앞질렀어요! 🏆" }
}

package enum MiniGameBragRules {
    /// 앞지른 사람 — 제출 뒤 오늘 순위에서 나보다 아래인 사람 가운데 제출 전에는 나보다 위였던 사람, 그중 지금 가장 높은 사람(= 앞지른 사람 중
    /// 가장 높던 사람). 나 · `isExcluded`(내가 차단한 사람)는 건너뛴다. 제출 전 순위가 없거나(못 읽음) 앞지른 사람이 없으면 nil.
    /// 제출 전에 순위표에 없었으면 맨 아래(모두의 아래)였던 것으로 본다.
    package static func overtaken(before: [MiniGameBoardEntry]?, after: [MiniGameBoardEntry], me: String,
                                  isExcluded: (String) -> Bool) -> MiniGameBoardEntry? {
        guard let before else { return nil }
        let me = me.lowercased()
        var beforeIndex: [String: Int] = [:]
        for (index, entry) in before.enumerated() where beforeIndex[entry.userID.lowercased()] == nil {
            beforeIndex[entry.userID.lowercased()] = index
        }
        let myBefore = beforeIndex[me] ?? before.count
        guard let myAfter = after.firstIndex(where: { $0.userID.lowercased() == me }) else { return nil }
        return after.dropFirst(myAfter + 1).first { entry in
            let id = entry.userID.lowercased()
            guard let was = beforeIndex[id] else { return false }
            return id != me && was < myBefore && !isExcluded(id)
        }
    }

    /// 하루 한 번 열쇠(내 id + 게임 + KST 날짜). 보내기에 성공했을 때만 쓴다.
    package static func sentKey(me: String, kind: MiniGameKind, day: String) -> String {
        "check.minigame.brag.\(me.lowercased()).\(kind.rawValue).\(day)"
    }

    /// KST 날짜(yyyy-MM-dd) — 오늘 순위의 하루와 같은 경계.
    package static func day(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? TimeZone(secondsFromGMT: 9 * 3600)!
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
