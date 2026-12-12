import Foundation

// MARK: - 받은 확성기 배너 ··· — 신고 · 차단(맥 · 폰 같은 표)
//
// 근거: 결재 #d_UMZl7FceLmbN — '지난 확성기' 목록을 빼며, 그 줄 ··· 에만 있던 신고 · 차단을 **받은 배너**로 옮긴다.
// 대표 #d_XUlH4NKXHOvx "배너 ··· 는 신고 · 차단 두 줄만(세 기기 모두)" — '그룹에서 내리기' · 운영자 '내리기'는 배너에 두지 않는다.
// 명세: 모바일 디자인 megaphone-report-1212/SPEC.md §3-1 · §3-3 · §12-3. 지난 목록 규칙(폰 `MessagesMegaphoneFeedRules.actionTarget` ·
// 맥 `MegaphoneFeedSafetyRule`)을 배너 값(`MegaphoneBanner`)에 맞춘 것 — 순수 함수라 화면 없이 잰다.

/// 배너 ··· 메뉴 한 줄. 순서가 곧 메뉴 순서다(신고하기 → 차단하기).
package enum MegaphoneBannerAction: String, CaseIterable, Equatable, Sendable {
    case report
    case block
}

/// 배너에서 고른 동작의 대상 — **메뉴를 연 그 배너의 값**이다. 고르는 순간의 `current` 를 그대로 읽지 않는다
/// (그 사이 다음 장으로 바뀌었으면 다른 사람을 신고 · 차단하게 된다 — SPEC §12-3).
package struct MegaphoneBannerTarget: Equatable, Sendable, Identifiable {
    package let megaphoneID: String
    /// 보낸 사람(신고 · 차단 상대).
    package let peerID: String
    package let peerName: String
    /// 내 메시지함의 그 줄(`messages.id`). 푸시로 막 떠 inbox 로 맞추기 전이면 nil — 신고는 **사람 신고**로 접힌다(본문 안 실림).
    package let messageID: String?
    /// 보이는 본문(`📢 ` 접두를 뗀 것) — 메시지 신고일 때 시트가 인용한다.
    package let body: String

    package var id: String { megaphoneID }

    package init(megaphoneID: String, peerID: String, peerName: String, messageID: String?, body: String) {
        self.megaphoneID = megaphoneID
        self.peerID = peerID
        self.peerName = peerName
        self.messageID = messageID
        self.body = body
    }
}

package enum MegaphoneBannerActions {
    /// 보낸 직후 내 배너를 응답 id 없이 띄울 때의 자리값 접두(스토어와 같은 글자).
    package static let localIDPrefix = "local-"

    /// 이 배너의 ··· 메뉴 항목. **비면 ··· 를 그리지 않는다**(내 배너 · 보낸 사람 모름 · 자리값).
    package static func items(for banner: MegaphoneBanner, me: String?) -> [MegaphoneBannerAction] {
        target(for: banner, me: me) == nil ? [] : MegaphoneBannerAction.allCases
    }

    /// 신고 · 차단 대상. nil = 할 수 없음:
    /// - 내 배너(`isOwn`) · 보낸 사람이 나(대소문자 무시 — 서버가 대문자로 줘도 내 글이다)
    /// - 보낸 사람 모름(그룹 모드에서 보낸 사람 탈퇴 — inbox `sender_id` null · 모양이 틀린 푸시)
    /// - `local-` 자리값(내가 막 보낸 것)
    /// 메시지 id 가 없어도(푸시로 막 뜸) 대상은 선다 — 그때 신고는 사람 신고로 접힌다.
    package static func target(for banner: MegaphoneBanner, me: String?) -> MegaphoneBannerTarget? {
        guard !banner.isOwn, !banner.megaphoneID.hasPrefix(localIDPrefix) else { return nil }
        guard let sender = banner.senderID?.trimmingCharacters(in: .whitespacesAndNewlines), !sender.isEmpty else { return nil }
        if let me, !me.isEmpty, sender.lowercased() == me.lowercased() { return nil }
        let messageID = banner.messageID.flatMap { $0.isEmpty ? nil : $0 }
        return MegaphoneBannerTarget(megaphoneID: banner.megaphoneID, peerID: sender, peerName: banner.senderName,
                                     messageID: messageID, body: banner.body)
    }

    /// 고르는 순간의 대상 배너: 메뉴를 연 그 확성기가 아직 떠 있으면(같은 `megaphoneID`) 그 최신 값(refresh 로 채워진 메시지 id),
    /// 아니면 메뉴를 열 때 쥔 값(SPEC §3-3 1 · §12-3).
    package static func chosen(opened: MegaphoneBanner, current: MegaphoneBanner?) -> MegaphoneBanner {
        if let current, current.megaphoneID == opened.megaphoneID { return current }
        return opened
    }
}
