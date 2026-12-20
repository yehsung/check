import CheckCore
import CoreGraphics
import Foundation

// MARK: - 〔1.0.27 · A06 · 대표 #d_hSyK06x0Zqj9 '인스타처럼'〕 말풍선 꾹 누르기 — 규칙 · 글 · 위치(플랫폼 무관 · 맥 swift test 가 잰다)
//
// 1:1 대화 · 그룹 대화방의 모든 말풍선(글 · 이모티콘 · 사진)이 같은 덮개를 쓴다(`ChatPressOverlay` — iOS 화면).
// - 글 고르기(파란 선택 · 손잡이 · 시스템 편집 메뉴)는 쓰지 않는다. [복사]는 말풍선 글 전체(1:1 서버 본문 그대로 · 이모티콘은 토큰째).
// - 위 반응 막대(여섯 칸 — 달 수 없는 글이면 없음) · 아래 메뉴 카드(보낸 때 + 줄들). 줄 차례는 지금 편집 메뉴 차례에서 반응만 뺀 것.
// - 맨 위 [답장](〔답장 · 대표 #d_dOJcVk1DWG3P〕) — 문(`features.chat_reply`) ∧ 답할 수 있는 글일 때만(`canReply` — 부르는 화면이 판정).

/// 메뉴 카드 한 줄의 종류(차례 = 선언 순서).
package enum ChatPressRow: Int, CaseIterable, Sendable {
    /// 〔답장〕 [답장] — 맨 위. 문 · 답할 수 있는 글일 때만(`canReply`).
    case reply
    case copy
    case translate
    case report
    case hide
    /// 그룹장 · 부그룹장이 가린 글의 [다시 보이기](가린 글 자리표에서만).
    case unhide
    case block
    case unsend

    package var symbol: String {
        switch self {
        case .reply: ChatReplyText.symbol
        case .copy: "doc.on.doc"
        case .translate: "translate"
        case .report: MessagesBubbleSelection.reportSymbol
        case .hide: MessagesBubbleSelection.hideSymbol
        case .unhide: MessagesBubbleSelection.unhideSymbol
        case .block: MessagesBubbleSelection.blockSymbol
        case .unsend: ChatUnsendText.symbol
        }
    }

    /// 빨간 줄(신고 · 가리기 · 차단 · 지우기).
    package var isDestructive: Bool {
        switch self {
        case .report, .hide, .block, .unsend: true
        case .reply, .copy, .translate, .unhide: false
        }
    }

    /// 줄 글. 신고는 1:1 '이 메시지 신고하기' · 그룹 '이 글 신고하기'.
    package func title(group: Bool) -> String {
        switch self {
        case .reply: ChatPressText.reply
        case .copy: MessagesBubbleCopyText.title
        case .translate: ChatPressText.translate
        case .report: group ? GroupsText.reportMessageAction : BlockReportText.reportMessageAction
        case .hide: GroupsText.hideAction
        case .unhide: GroupsText.unhideAction
        case .block: GroupsText.block
        case .unsend: ChatUnsendText.action
        }
    }
}

/// 누른 말풍선이 무엇인가(메뉴 줄을 가른다).
package struct ChatPressSubject: Equatable, Sendable {
    package enum Kind: Equatable, Sendable {
        /// 글 말풍선(서식 · 링크 · 그림을 못 읽은 이모티콘 폴백 포함).
        case text
        /// 이모티콘 그림.
        case sticker
        /// 사진(설명이 있으면 `hasCaption`).
        case photo(hasCaption: Bool)
        /// 지운 글 자리표('지운 글이에요').
        case unsent
        /// 가린 글 자리표(운영자 · 그룹장 가림 — 그룹만).
        case hidden
    }

    package var kind: Kind
    package var isMine: Bool

    package init(kind: Kind, isMine: Bool) {
        self.kind = kind
        self.isMine = isMine
    }
}

package enum ChatPressMenu {
    /// 카드 줄(차례: [답장] · 복사 · 번역 · 신고 · 가리기 · 차단 · 지우기).
    /// - 답장: `canReply`(문 `features.chat_reply` ∧ 서버에 닿은 글 ∧ 지운 · 가린 글 아님 — `ChatReplyRules.canReply`) — **맨 위**.
    /// - 복사: 글 · 이모티콘 · 사진 설명(설명 없는 사진은 없음).
    /// - 번역: 글 말풍선만(이모티콘 · 사진 제외) · 기기 번역이 되는 곳만(`translationAvailable`).
    /// - 신고 · 가리기 · 차단: 부르는 화면이 판정한 문(`canReport` · `canHide` · `canBlock` — 지금 규칙 그대로).
    /// - 지우기: `canUnsend`(내 글 · 10분 안 · 스위치) — **맨 아래**. 그룹장 · 부그룹장의 내 글은 10분 안이면 [지우기]만(가리기 대신).
    /// - 지운 글 자리표: 받은 사람만 [신고] 하나(계약 §3 — 신고하면 서버가 원문을 떠 둔다). 내 쪽은 아무 줄도 없다(덮개를 열지 않는다).
    /// - 가린 글 자리표: 그룹장 · 부그룹장만 [다시 보이기] 하나(1.0.24 A46 길게 누름 메뉴 그대로 · 운영자 가림은 없음).
    package static func rows(_ subject: ChatPressSubject, translationAvailable: Bool, canReport: Bool, canHide: Bool,
                             canBlock: Bool, canUnsend: Bool, canUnhide: Bool = false, canReply: Bool = false) -> [ChatPressRow] {
        if subject.kind == .unsent {
            return !subject.isMine && canReport ? [.report] : []
        }
        if subject.kind == .hidden {
            return canUnhide ? [.unhide] : []
        }
        var rows: [ChatPressRow] = []
        if canReply { rows.append(.reply) }
        switch subject.kind {
        case .text, .sticker: rows.append(.copy)
        case .photo(let hasCaption): if hasCaption { rows.append(.copy) }
        case .unsent, .hidden: break
        }
        if subject.kind == .text, translationAvailable { rows.append(.translate) }
        if canReport, !subject.isMine { rows.append(.report) }
        if canHide, !canUnsend { rows.append(.hide) }
        if canBlock, !subject.isMine { rows.append(.block) }
        if canUnsend, subject.isMine { rows.append(.unsend) }
        return rows
    }

    /// 덮개를 열 만한가 — 줄도 막대도 없으면(내 자리표 등) 길게 눌러도 아무것도 열지 않는다.
    package static func opens(rows: [ChatPressRow], showsReactionBar: Bool) -> Bool {
        !rows.isEmpty || showsReactionBar
    }
}

/// 덮개 글.
package enum ChatPressText {
    package static let translate = "번역"
    /// 흐린 바탕 화면 읽기(빈 곳을 누르면 닫힌다).
    package static let close = "닫기"
    /// 〔답장〕 메뉴 줄 · 보이스오버 동작(공용 `ChatReplyText.action`).
    package static let reply = ChatReplyText.action
    /// 보이스오버 동작 — 길게 누르기 덮개를 연다(반응 막대 · 메뉴 카드).
    package static let openMenu = "메뉴 열기"

    /// 카드 맨 위 보낸 때 '오늘 13:52' · '어제 18:24' · '9월 15일 09:10' — 날짜 줄과 같은 말 + 말풍선 옆과 같은 24시간 시각.
    package static func sentLine(_ date: Date, now: Date) -> String {
        "\(MessageThreadBuilder.dayLabel(date, now: now, calendar: NowFormat.kst)) \(MessageThreadBuilder.clockText(date, calendar: NowFormat.kst))"
    }
}

/// 복사 줄 글(iOS 쪽 `MessagesBubbleCopy.title` 과 같은 값 — 맥 시험이 볼 수 있게 여기 둔다).
package enum MessagesBubbleCopyText {
    package static let title = "복사"
}

/// 덮개 위치(순수 기하 — 인계 A06 6).
package enum ChatPressLayout {
    /// 막대 · 카드와 말풍선 사이.
    package static let gap: CGFloat = 8
    /// 화면 좌우 · 위아래 여백(안전 영역 안).
    package static let margin: CGFloat = 12
    package static let cardWidth: CGFloat = 228
    package static let rowHeight: CGFloat = 46
    package static let timeHeight: CGFloat = 34
    package static let cardBottomPadding: CGFloat = 6
    package static let liftScale: CGFloat = 1.04
    /// 반응 막대 — 칸 44 × 여섯 + 사이 2 + 안쪽 6씩.
    package static let barCell: CGFloat = 44
    package static var barWidth: CGFloat { CGFloat(ChatReactionKind.allCases.count) * barCell + CGFloat(ChatReactionKind.allCases.count - 1) * 2 + 12 }
    package static var barHeight: CGFloat { barCell + 8 }

    package static func cardHeight(rows: Int) -> CGFloat {
        timeHeight + CGFloat(rows) * rowHeight + cardBottomPadding
    }

    /// 막대 · 카드의 가운데 x — 말풍선 쪽 끝에 맞추고(내 글 = 오른쪽 끝, 받은 글 = 왼쪽 끝) 화면 여백 안으로 자른다.
    package static func alignedCenter(width: CGFloat, bubble: CGRect, isMine: Bool, screenWidth: CGFloat) -> CGFloat {
        let leading = isMine ? bubble.maxX - width : bubble.minX
        let clamped = min(max(leading, margin), max(margin, screenWidth - margin - width))
        return clamped + width / 2
    }

    /// 막대 위 끝 · 카드 아래 끝이 보이는 칸(`top` ~ `bottom` — 안전 영역 안)을 넘으면 셋을 함께 미는 양(음수 = 위로).
    /// 아래가 넘치면 위로, 그래도 위가 넘치면 위를 맞춘다(맨 아래 마지막 말풍선이 흔한 경우).
    package static func shift(barTop: CGFloat, cardBottom: CGFloat, top: CGFloat, bottom: CGFloat) -> CGFloat {
        var shift: CGFloat = 0
        if cardBottom > bottom - margin { shift = bottom - margin - cardBottom }
        if barTop + shift < top + margin { shift = top + margin - barTop }
        return shift
    }
}
