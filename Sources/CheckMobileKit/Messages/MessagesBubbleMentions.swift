#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
import CheckCore
import Foundation

// MARK: - 〔1.0.25 · '@이름'〕 그룹 대화방 말풍선의 부른 이름 칠하기 (대표 #d_KTgASmLvh9MM · 안드로이드 판 13 · 맥 0.4.5 와 같은 모양)
//
// 서버가 준 자리(본문 UTF-16)를 **그린 글**(서식 · 링크 꼬리표 · 이모티콘 폴백을 지난 글)에 옮겨 칠한다 — 옮기는 규칙은 공용
// `GroupChatMentionRules.drawnRanges`(맞지 않으면 버린다). 받은 말풍선 = 링크 색 · 반굵게, 내 말풍선 = 굵게(색은 말풍선 글자색 그대로).
// 링크와 겹친 자리는 칠하지 않는다(링크가 먼저). 칠한 글자에는 `mentionKey`(사람 id)를 싣고, 말풍선 뷰가 누름 · 보이스오버 동작에 쓴다.
// 이 파일은 UIKit · AppKit 양쪽에서 컴파일된다 — 맥 `swift test` 가 칠한 자리 · 글꼴 · 누름 판정을 잰다.
extension MessagesBubbleMarkdown {
    /// 부른 이름 글자의 사람 id(값: 소문자 String).
    package static let mentionKey = NSAttributedString.Key("check.bubble.mention")

    /// 그린 글 → 부른 이름을 칠한 글. `body` 는 서버 본문(자리의 기준), `mentions` 는 서버 자리(가린 글이면 빈 배열).
    package static func withMentions(_ drawn: NSAttributedString, body: String, mentions: [GroupChatMention], isMine: Bool,
                                     linkColor: PlatformColor) -> NSAttributedString {
        guard !mentions.isEmpty else { return drawn }
        let ranges = GroupChatMentionRules.drawnRanges(body: body, drawn: drawn.string, mentions: mentions)
        guard !ranges.isEmpty else { return drawn }
        let out = NSMutableAttributedString(attributedString: drawn)
        for mention in ranges {
            let range = mention.nsRange
            guard range.location >= 0, range.length > 0, NSMaxRange(range) <= out.length else { continue }
            var touchesLink = false
            out.enumerateAttribute(linkKey, in: range) { value, _, stop in
                if value != nil {
                    touchesLink = true
                    stop.pointee = true
                }
            }
            guard !touchesLink else { continue }
            out.addAttribute(mentionKey, value: mention.userID, range: range)
            if !isMine { out.addAttribute(.foregroundColor, value: linkColor, range: range) }
            out.enumerateAttributes(in: range) { attributes, part, _ in
                guard let font = attributes[.font] as? PlatformFont else { return }
                let strong = attributes[strongKey] as? Bool == true
                out.addAttribute(.font, value: mentionFont(font, isMine: isMine, strong: strong), range: part)
            }
        }
        return out
    }

    /// 부른 이름 글꼴 — 받은 글 반굵게 · 내 글 굵게. 이미 굵은 조각(`strong` — 제목 · `**`)은 그대로 둔다(가늘어지지 않게).
    package static func mentionFont(_ font: PlatformFont, isMine: Bool, strong: Bool) -> PlatformFont {
        guard let weight = mentionWeight(isMine: isMine, strong: strong) else { return font }
        return PlatformFont.systemFont(ofSize: font.pointSize, weight: weight)
    }

    /// 부른 이름 굵기 — 받은 글 반굵게 · 내 글 굵게 · 이미 굵은 조각은 nil(글꼴 그대로). 시험은 이 값을 잰다.
    package static func mentionWeight(isMine: Bool, strong: Bool) -> PlatformFont.Weight? {
        if strong { return nil }
        return isMine ? .bold : .semibold
    }

    /// 칠한 이름 하나의 보이스오버 동작 — "프로필 보기: @이름"(이름 = 그린 글자 그대로).
    package struct MentionAction: Hashable, Sendable {
        package let userID: String
        /// 그린 글자 그대로('@' 포함).
        package let drawnName: String
        package var title: String { GroupChatMentionText.openProfile(drawnName) }
        /// 프로필이 아직 이름을 모를 때 쓸 이름('@' 뺌).
        package var fallbackName: String { drawnName.hasPrefix("@") ? String(drawnName.dropFirst()) : drawnName }
    }

    /// 칠한 글 → 동작(보이는 차례 · 같은 사람의 같은 글자는 한 번).
    package static func mentionActions(_ painted: NSAttributedString) -> [MentionAction] {
        var out: [MentionAction] = []
        let text = painted.string as NSString
        painted.enumerateAttribute(mentionKey, in: NSRange(location: 0, length: painted.length)) { value, range, _ in
            guard let id = value as? String else { return }
            let action = MentionAction(userID: id, drawnName: text.substring(with: range))
            if !out.contains(action) { out.append(action) }
        }
        return out
    }

    /// 말풍선 글(보일 글 · 서버 본문 · 자리)만으로 동작을 잰다 — 글꼴 · 색과 상관없는 판정이라 기본 크기로 짓는다(보이스오버 동작용).
    package static func mentionActions(shown: String, body: String, mentions: [GroupChatMention], isMine: Bool,
                                       format: ChatMarkdownFormat) -> [MentionAction] {
        guard !mentions.isEmpty else { return [] }
        let plain = PlatformColor.black
        let drawn = attributed(shown, fonts: .system(sizes: [16, 20, 18, 17]),
                               colors: Colors(text: plain, link: plain, disclosure: plain), format: format)
        return mentionActions(withMentions(drawn, body: body, mentions: mentions, isMine: isMine, linkColor: plain))
    }
}

extension MessagesBubbleTextLayout.Engine {
    /// 폭 `width` 로 배치한 글에서 `point`(글 칸 좌표)를 누르면 열 프로필(칠한 이름의 사람 id). 판정은 링크와 같다(줄 조각 상자 + 손가락 오차).
    package func mention(at point: CGPoint, width: CGFloat) -> String? {
        nearest(MessagesBubbleMarkdown.mentionKey, at: point, width: width) as? String
    }

    /// 말풍선 좌표(안쪽 여백 포함) → 칠한 이름의 사람 id.
    package func mention(atBubblePoint point: CGPoint, bubbleWidth: CGFloat) -> String? {
        let insets = MessagesBubbleTextLayout.bubbleInsets
        return mention(at: CGPoint(x: point.x - insets.horizontal, y: point.y - insets.top),
                       width: max(bubbleWidth - 2 * insets.horizontal, 0))
    }
}

extension MessagesBubbleSelection {
    /// 한 번 누름이 열 것 — 링크가 먼저, 아니면 칠한 이름(프로필). 고른 글자가 있으면(고르는 중) 아무것도 열지 않는다.
    package enum TapTarget: Equatable, Sendable {
        case link(URL)
        case mention(String)
    }

    package static func tapTarget(selectedLength: Int, link: URL?, mention: String?) -> TapTarget? {
        guard selectedLength == 0 else { return nil }
        if let link { return .link(link) }
        if let mention { return .mention(mention) }
        return nil
    }
}
