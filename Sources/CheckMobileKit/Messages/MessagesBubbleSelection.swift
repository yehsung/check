import CheckCore
import Foundation

// MARK: - 폰 말풍선 글 칸 규칙
//
// 1.0.17(대표 답 #d_M9wR9l9VLNvx)에는 글 말풍선을 길게 누르면 iOS 고르기 · 편집 메뉴(복사 · 전체 선택 · 번역 + 신고)가 떴다.
// 〔1.0.27 · A06 · 대표 #d_hSyK06x0Zqj9 '인스타처럼'〕 그 길은 걷혔다 — 길게 누르면 말풍선이 떠오르는 덮개(반응 막대 · 메뉴 카드 —
// `ChatPressRules.swift` · `ChatPressOverlay.swift`)이고 [복사]는 말풍선 글 전체다. 편집 메뉴 거르기 · 고른 구간 복사 · 고르기 색 규칙도 함께 걷었다.
// 이 파일에는 글 칸(`MessagesBubbleTextUIView` — 고르기 없는 `UITextView`)이 여전히 따르는 규칙과 메뉴 그림 이름만 남는다.
// UIKit · AppKit 양쪽에서 컴파일되어 맥 `swift test` 가 잰다.
package enum MessagesBubbleSelection {
    /// 응답자 사슬(키보드 단축키 등)에서 글 칸이 거절할 동작 — 공유(보이는 글자를 꼬리표째 다른 앱으로 넘긴다).
    package static func refuses(actionNamed name: String) -> Bool {
        name.lowercased().contains("share")
    }

    /// [신고] 그림(이모티콘 말풍선 메뉴 · 글 말풍선 편집 메뉴가 같이 쓴다).
    package static let reportSymbol = "exclamationmark.bubble"
    /// 〔1.0.25 · 이모지 반응〕 [반응 달기] 기호.
    package static let reactSymbol = "face.smiling"
    /// [차단] 그림(그룹 대화방 편집 메뉴 · 사람 시트와 같은 그림).
    package static let blockSymbol = "nosign"
    /// 〔1.0.24 · A46〕 [가리기] · [다시 보이기] 그림(그룹 대화방 — 그룹장 · 부그룹장).
    package static let hideSymbol = "eye.slash"
    package static let unhideSymbol = "eye"
}
