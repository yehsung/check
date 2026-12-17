import Foundation

/// 〔1.0.27 · A15 · 대표 #d_OMdWyn3EUDJx〕 이용 정지 이의 신청 — **세 기기 같은 글**(아이폰이 먼저 정함 · 맥 · 안드로이드가 따른다).
///
/// 대표 답: "막힐 때 뜨는 한 줄 옆과 제보 화면 맨 위에만 단추(새 띠 없음 · 이의는 제보 주고받기로) · 세 기기 · 서버 그대로".
/// - 정지로 막혔다는 한 줄(`blockedLines`) 옆에 [이의 신청]. 누르면 제보 화면이 열리고 종류는 '요청', 글 머리에 `draftPrefix` 가 채워진다.
/// - 제보 화면 맨 위에도, **정지 중일 때만** `feedbackLine` + [이의 신청] 한 줄.
/// - 서버는 그대로다 — 이의는 평범한 제보로 가고, 관리 화면이 '정지 중 · 이의일 수 있음'을 이미 단다.
package nonisolated enum SuspensionAppeal {
    /// 단추 글.
    package static let action = "이의 신청"
    /// 제보 화면 맨 위 한 줄(정지 중일 때만).
    package static let feedbackLine = "이용이 정지된 계정이에요 · 잘못 막혔다면 알려 주세요"
    /// 제보 글 머리. 관리 화면에서 이의를 한눈에 가르는 표식이다.
    package static let draftPrefix = "이용 정지 이의: "
    /// 이의는 '요청' 제보로 간다(버그가 아니다).
    package static let feedbackKind: FeedbackKind = .request

    /// 코어가 아는 '정지로 막혔다' 한 줄(메시지 · 대결 8종). 기기 쪽 글(그룹 화면 등)은 기기가 더한다.
    @MainActor package static let coreBlockedLines: Set<String> = [MessageNoticeText.suspended, DuelGroupText.suspended]

    /// 이의 글을 채운다. 이미 머리가 있으면 그대로(두 번 눌러도 한 번), 쓰던 글이 있으면 머리 뒤에 이어 붙인다(지우지 않는다).
    package static func prefilled(_ draft: String) -> String {
        let head = draftPrefix.trimmingCharacters(in: .whitespaces)
        if draft.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(head) { return draft }
        let rest = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return rest.isEmpty ? draftPrefix : draftPrefix + rest
    }
}
