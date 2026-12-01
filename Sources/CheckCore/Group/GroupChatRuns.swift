import Foundation

// 그룹 대화방 — 보내는 사람 사진 · 별명 · 시각을 어느 말풍선에 붙이는가(12-01 대표 "채팅칠때 보내는 사람 프로필 사진도 좀 뜨게해줘
// 카톡방 참고해봐"). 맥 · 아이폰이 **이 한 벌**을 쓴다(안드로이드는 같은 규칙을 옮겨 쓴다 — 아래 규칙 넷이 정본).
//
//  ① 남의 말: 같은 사람이 **사이에 다른 사람 말 없이** 이어 보낸 묶음의 첫 말에만 사진 · 별명(`showsSender`). 나머지 말풍선은
//     사진 자리만큼 들여 줄을 맞춘다(그리기 몫). 분이 바뀌어도 묶음은 이어진다 — 사진 · 별명은 다시 나오지 않는다.
//  ② 시각: 같은 사람 · **같은 분**으로 이어진 말들 가운데 마지막 말풍선에만(`showsTime`). 내 말도 같은 규칙이다.
//     분은 epoch 초 ÷ 60 의 내림으로 가른다 — 한국(KST)을 포함해 분 단위 시차인 모든 시간대에서 화면의 '시:분'과 같은 경계다.
//     시각을 모르는 말(아직 서버에 안 간 내 말 · 시각 칸이 빈 줄)은 이어 붙이지 않는다 = 늘 따로 시각 자리를 갖는다.
//  ③ 내 말: 오른쪽 · 사진 없음 → `showsSender` 는 늘 거짓. 내 말끼리는 보낸 사람 id 를 몰라도(보내는 중) 같은 사람이다.
//  ④ 보낸 사람을 모르는 말(탈퇴 = `from` null · 별명 칸만 있는 줄)은 앞뒤와 이어지지 않는다 — 말마다 기본 그림 · 별명 · 시각.
//     차단한 사람의 말은 서버가 애초에 주지 않는다(`team_chat_page` · 계약 §3-6).
//
// 가린 글(hidden) · 사진 글도 보통 말과 똑같이 센다. 무엇을 그릴지(사진 크기 · 기본 그림 · 간격)는 각 기기 화면 몫이다.

/// 말 한 줄을 묶음 판정에 넣을 최소 재료. 기기마다 화면 상태가 달라(맥 = `GroupChatMessage` · 아이폰 = 보내는 중인 줄까지 든 화면 상태)
/// 서버 모양 대신 이 셋만 받는다.
package struct GroupChatRunInput: Equatable, Sendable {
    /// 보낸 사람 id. 모르면 nil(탈퇴 · 칸 없음) — 앞뒤와 이어지지 않는다(④). 비교는 대소문자를 가리지 않는다.
    package var senderID: String?
    /// 내 말인가(③).
    package var isMine: Bool
    /// 보낸 시각. nil 이면 같은 분으로 이어 붙이지 않는다(②).
    package var sentAt: Date?

    package init(senderID: String?, isMine: Bool, sentAt: Date?) {
        self.senderID = senderID
        self.isMine = isMine
        self.sentAt = sentAt
    }

    /// 서버 글 한 줄 → 재료. `myUserID` 는 지금 로그인한 사람(없으면 아무 말도 내 말이 아니다).
    /// 탈퇴한 사람(`fromDeleted`)은 id 가 남아 있어도 모르는 사람으로 센다(④ — 화면도 '탈퇴한 사용자'로 따로 그린다).
    package init(message: GroupChatMessage, myUserID: String?) {
        let sender = message.fromDeleted == true ? nil : GroupChatRuns.normalized(message.from?.userId)
        let me = GroupChatRuns.normalized(myUserID)
        self.init(senderID: sender,
                  isMine: sender != nil && sender == me,
                  sentAt: GroupChatRuns.sentAt(message))
    }
}

/// 말 한 줄의 판정.
package struct GroupChatRunMark: Equatable, Sendable {
    /// 같은 사람 묶음의 첫 말인가(위 간격을 넓게 — 묶음 안은 좁게).
    package var startsRun: Bool
    /// 사진 · 별명을 그리는가(①③ — 남의 말 묶음의 첫 말만). 거짓인 남의 말은 사진 자리만큼 들인다.
    package var showsSender: Bool
    /// 시각을 그리는가(②).
    package var showsTime: Bool

    package init(startsRun: Bool, showsSender: Bool, showsTime: Bool) {
        self.startsRun = startsRun
        self.showsSender = showsSender
        self.showsTime = showsTime
    }
}

package enum GroupChatRuns {
    /// 오래된 것 → 새 것 순서의 말들에 판정을 붙인다(결과는 입력과 같은 길이 · 같은 순서).
    package static func marks(_ inputs: [GroupChatRunInput]) -> [GroupChatRunMark] {
        inputs.indices.map { index in
            let current = inputs[index]
            let startsRun = index == 0 || !sameSender(inputs[index - 1], current)
            let next = index + 1 < inputs.count ? inputs[index + 1] : nil
            let showsTime = next.map { !(sameSender(current, $0) && sameMinute(current, $0)) } ?? true
            return GroupChatRunMark(startsRun: startsRun, showsSender: startsRun && !current.isMine, showsTime: showsTime)
        }
    }

    /// 서버 글 목록 그대로(맥) — 위 `marks` 와 같다.
    package static func marks(_ messages: [GroupChatMessage], myUserID: String?) -> [GroupChatRunMark] {
        marks(messages.map { GroupChatRunInput(message: $0, myUserID: myUserID) })
    }

    /// 같은 사람인가 — 내 말끼리는 늘 같다(③) · 내 말과 남의 말은 늘 다르다 · 남의 말은 id 가 둘 다 있고 같을 때만(④).
    package static func sameSender(_ lhs: GroupChatRunInput, _ rhs: GroupChatRunInput) -> Bool {
        if lhs.isMine || rhs.isMine { return lhs.isMine && rhs.isMine }
        guard let a = normalized(lhs.senderID), let b = normalized(rhs.senderID) else { return false }
        return a == b
    }

    /// 같은 분인가(② — epoch 분 내림). 어느 쪽이든 시각을 모르면 거짓.
    package static func sameMinute(_ lhs: GroupChatRunInput, _ rhs: GroupChatRunInput) -> Bool {
        guard let a = lhs.sentAt, let b = rhs.sentAt else { return false }
        return minute(a) == minute(b)
    }

    package static func minute(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 / 60).rounded(.down))
    }

    /// 글의 시각 — 화면이 '시:분'으로 그리는 칸(`created_at`)과 같은 값을 먼저 본다(그린 시각과 묶음 경계가 어긋나지 않게).
    /// 그 칸이 없을 때만 epoch 칸(계약에 없는 제안 칸).
    package static func sentAt(_ message: GroupChatMessage) -> Date? {
        if let date = message.createdAt?.date { return date }
        return message.createdEpochMs.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
    }

    static func normalized(_ id: String?) -> String? {
        guard let id = id?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty else { return nil }
        return id.lowercased()
    }
}
