import AppKit
@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 폰 1.0.17 — 말풍선에서 바로 길게 눌러 글 일부를 골라 복사(대표 답 #d_M9wR9l9VLNvx "말풍선에서 바로 길게 눌러 고르기" — 되묻지 말 것).
//
// 글 말풍선 본문은 고를 수 있는(편집 불가) `UITextView` 가 되었다(`MessagesBubbleTextUIView`). 그 뷰는 `#if os(iOS)` 라 맥 `swift test` 가
// 컴파일하지 않는다(메모리 '폰 뷰는 맥 스위트가 못 본다' — build-sim 이 유일한 컴파일 그물). 그래서 셋으로 잰다:
//  ① **규칙 값**(UIKit·AppKit 양쪽 컴파일): 편집 메뉴 거르기 · 복사 글 · 고르는 중 링크 · 고르기 색.
//  ② **측정 일치**: 글 칸에 넘기는 엔진(`prepareForTextView`)이 재는 엔진과 같은 줄 · 같은 크기를 내고, 말풍선 크기가 1.0.16 의
//     "SwiftUI padding + 안쪽 글 칸 재기" 와 같다. 같은 TextKit 1 길(NSTextView 에 틀째 넘기기)의 AppKit 짝도 잰다 — UIKit 실물은 실기기 목록.
//  ③ **배선**: 주석을 걷은 소스 계약(메모리 source-contract-tests-need-comment-stripping).
// 기준선을 같이 둔다(메모리 comparison-baseline-must-differ): 거르지 않은 제안 · 보이는 글자 그대로의 복사 · 끊기 대리자를 뗀 배치 · 여백을 안 옮긴 판정.

// MARK: - 길잡이

@MainActor
private enum BS17 {
    static var fonts: MessagesBubbleMarkdown.Fonts { .system(sizes: [16, 22, 20, 17]) }
    static var colors: MessagesBubbleMarkdown.Colors {
        MessagesBubbleMarkdown.Colors(
            text: NSColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1),
            link: NSColor(srgbRed: 0, green: 0.3, blue: 0.9, alpha: 1),
            disclosure: NSColor(srgbRed: 0.9, green: 0.5, blue: 0, alpha: 1)
        )
    }

    static func drawn(_ shown: String) -> NSAttributedString {
        MessagesBubbleMarkdown.attributed(shown, fonts: fonts, colors: colors)
    }

    /// 재는 엔진(1.0.16 글 칸과 같은 것)과 글 칸에 넘기는 엔진에 같은 글을 넣는다.
    static func engines(_ shown: String) -> (measure: MessagesBubbleTextLayout.Engine, display: MessagesBubbleTextLayout.Engine) {
        let text = drawn(shown)
        let measure = MessagesBubbleTextLayout.Engine()
        measure.set(text)
        let display = MessagesBubbleTextLayout.Engine()
        display.prepareForTextView()
        display.set(text)
        return (measure, display)
    }

    /// 말풍선에 실제로 오는 모양들 — 한글 긴 줄 · 숫자와 한글 · 제목 · 굵게 · 링크 꼬리표 · 여러 줄 · 긴 주소 · 이모티콘 폴백 · 빈 글.
    static let corpus: [String] = [
        "오후에 디자인 리뷰 10분만 가능할까요?",
        "어제 공유해 주신 시안 잘 봤어요! 2번이 제일 좋았어요. 색 대비만 조금 올리면 모바일에서도 잘 보일 것 같아요.",
        "## 회의\n**굵게** 와 [자료](https://a.example/doc) 끝",
        "# 큰 제목\n### 작은 제목\n본문 한 줄",
        "보세요 https://github.com/yehsung/check/pull/1234/files#diff-abcdef 링크예요",
        "[자료실 문서 모음 바로가기 링크](https://a.example/docs) 뒤",
        "줄 하나\n\n줄 셋 **굵은 말** 끝",
        "가나다라마바사아자차카타파하가나다라마바사아자차카타파하가나다라마바사",
        AingStickerText.preview(for: AingSticker.allCases[0].token),
        "네",
        "",
    ]

    static let conversationPath = "Sources/CheckMobileKit/Messages/MessagesConversationView.swift"

    static func code(_ relative: String) throws -> String {
        try IntegrationContractTests.code(relative)
    }

    /// 선언 머리부터 **중괄호가 닫히는 곳까지**(V1017ChatMarkdownMobileTests 의 CM17.block 과 같은 방식).
    static func block(of marker: String, in source: String) throws -> String {
        let hit = try #require(source.range(of: marker), "대조: '\(marker)' 를 못 찾았다(이름이 바뀌었나)")
        var depth = 0
        var started = false
        var out = ""
        for character in source[hit.upperBound...] {
            if character == "{" {
                depth += 1
                started = true
            }
            if started { out.append(character) }
            if character == "}" {
                depth -= 1
                if depth == 0 { break }
            }
        }
        #expect(started, "대조: '\(marker)' 뒤에 블록이 없다")
        return out
    }

    static func count(_ needle: String, in source: String) -> Int {
        source.components(separatedBy: needle).count - 1
    }

    static func textView() throws -> String {
        try block(of: "final class MessagesBubbleTextUIView: UITextView, UITextViewDelegate", in: try code(conversationPath))
    }
}

// MARK: - ① 규칙 값

// 〔1.0.27 · A06〕 편집 메뉴 거르기 · 고른 구간 복사 · 고르기 색 규칙은 길게 누르기 덮개로 바뀌며 걷혔다(`V1027ChatPressTests` 가 잰다).
@MainActor
@Suite("V1017BubbleSelectionRules")
struct V1017BubbleSelectionRulesTests {
    /// 응답자 사슬의 길에서도 공유는 거절한다. 복사는 거절하지 않는다.
    @Test func 공유는_메뉴_밖에서도_거절한다() {
        #expect(MessagesBubbleSelection.refuses(actionNamed: "_share:"))
        for kept in ["copy:", "selectAll:", "_translate:"] {
            #expect(!MessagesBubbleSelection.refuses(actionNamed: kept), "\(kept) 를 거절한다")
        }
    }
}

// MARK: - ② 측정 일치

@MainActor
@Suite("V1017BubbleSelectionMeasure")
struct V1017BubbleSelectionMeasureTests {
    /// 글 칸에 넘기는 엔진(`prepareForTextView`)은 재는 엔진과 **같은 줄 · 같은 크기**다 — 같은 글 · 같은 폭 · 같은 끊기 대리자.
    /// 틀 설정도 잰다: 줄 조각 여백 0 · 끊기 대리자 = 그 엔진 · 줄 수 제한 없음 · 폭은 글 칸을 따라가고 높이는 따라가지 않는다.
    /// 기준선: 끊기 대리자를 뗀 배치는 같은 글에서 다른 줄이 나온다(대조가 대리자에 달려 있다).
    @Test func 글칸_엔진은_재는_엔진과_같은_줄과_크기다() {
        let widths: [CGFloat] = [1, 40, 96, 120, 150, 180, 214, 240, 274, 300, 520]
        for body in BS17.corpus {
            let (measure, display) = BS17.engines(body)
            for width in widths {
                #expect(display.lines(width: width) == measure.lines(width: width), "\(body.debugDescription) 폭 \(width) 줄")
                #expect(display.fittingSize(width: width) == measure.fittingSize(width: width), "\(body.debugDescription) 폭 \(width) 크기")
            }
            #expect(display.container.lineFragmentPadding == 0)
            #expect(display.layoutManager.delegate === display, "끊기 대리자가 빠졌다")
            #expect(display.container.widthTracksTextView && !display.container.heightTracksTextView)
            #expect(display.container.maximumNumberOfLines == 0)
            #expect(display.container.lineBreakMode == measure.container.lineBreakMode)
            #expect(display.storage.isEqual(to: measure.storage))
        }
        // 기준선: 대리자 없이는 "2 / 번이" 처럼 숫자와 한글 사이를 끊는다.
        let (measure, bare) = BS17.engines("어제 공유해 주신 시안 잘 봤어요! 2번이 제일")
        bare.layoutManager.delegate = nil
        #expect(bare.lines(width: 220) != measure.lines(width: 220), "기준선: 대리자를 떼도 같은 줄이다 — 대조가 아무것도 안 잰다")
    }

    /// 말풍선 한 장 크기 = 1.0.16 의 셈 그대로: 바깥 SwiftUI `.padding(.horizontal, 13).padding(.top, 8).padding(.bottom, 9)` 가 안쪽 글 칸에
    /// `max(제안 − 26, 0)`(nil 은 nil · 무한대는 무한대)을 넘기고, 글 칸은 `fittingSize(width: 제안 ?? greatestFiniteMagnitude)` 로 답했다.
    /// 기준선: 여백을 한 번 더 빼면(글 칸 안 여백 + 바깥 padding 이 겹치는 실수) 같은 제안에서 줄이 더 접혀 크기가 다르다.
    @Test func 말풍선_크기는_예전_padding_과_글칸_재기의_합과_같다() {
        #expect(MessagesBubbleTextLayout.bubbleInsets == MessagesBubbleTextLayout.BubbleInsets(top: 8, horizontal: 13, bottom: 9),
                "안쪽 여백이 시안 8/13/9 가 아니다")
        func legacy(_ engine: MessagesBubbleTextLayout.Engine, _ proposal: CGFloat?) -> CGSize {
            let inner: CGFloat? = proposal.map { $0.isFinite ? max($0 - 26, 0) : $0 }
            let text = engine.fittingSize(width: inner ?? .greatestFiniteMagnitude)
            return CGSize(width: text.width + 26, height: text.height + 17)
        }
        let proposals: [CGFloat?] = [nil, 0, 10, 26, 27, 60, 120, 200, 240, 266, 300, .infinity]
        for body in BS17.corpus {
            let (measure, _) = BS17.engines(body)
            for proposal in proposals {
                #expect(measure.bubbleFittingSize(proposedWidth: proposal) == legacy(measure, proposal),
                        "\(body.debugDescription) 제안 \(String(describing: proposal))")
            }
        }
        // 기준선: 여백을 두 번 빼면 긴 한글 줄이 다른 크기가 된다.
        let (long, _) = BS17.engines(BS17.corpus[1])
        let twice = long.fittingSize(width: 240 - 52)
        #expect(CGSize(width: twice.width + 26, height: twice.height + 17) != long.bubbleFittingSize(proposedWidth: 240))
    }

    /// 말풍선 좌표(안쪽 여백 포함)의 링크 판정은 여백만큼 옮겨 여백 뺀 폭으로 잰다 — 링크 글자 위는 그 주소, 여백 띠 · 링크 끝 너머는 아니다.
    /// 기준선: 같은 글 좌표를 옮기지 않고 그대로 말풍선 좌표로 쓰면 링크 끝 글자가 꼬리표 쪽으로 밀려 nil 이다.
    @Test func 말풍선_좌표의_링크_판정은_여백만큼_옮겨_잰다() throws {
        let (_, display) = BS17.engines("보세요 [자료](https://a.example/doc) 끝")
        let bubbleWidth: CGFloat = 300
        let textWidth = bubbleWidth - 26
        display.layout(width: textWidth)
        let range = (display.storage.string as NSString).range(of: "자료")
        try #require(range.location != NSNotFound)
        let lastGlyph = display.layoutManager.glyphRange(forCharacterRange: NSRange(location: range.location + 1, length: 1), actualCharacterRange: nil)
        let box = display.layoutManager.boundingRect(forGlyphRange: lastGlyph, in: display.container)
        let insets = MessagesBubbleTextLayout.bubbleInsets
        let inBubble = CGPoint(x: box.midX + insets.horizontal, y: box.midY + insets.top)
        #expect(display.link(atBubblePoint: inBubble, bubbleWidth: bubbleWidth)?.absoluteString == "https://a.example/doc")
        // 기준선: 글 좌표를 그대로 넘긴 판정(여백을 안 옮긴 판정)은 같은 손가락 자리에서 링크가 아니다.
        #expect(display.link(at: inBubble, width: textWidth) == nil, "기준선: 여백을 안 옮겨도 열린다 — 대조가 아무것도 안 잰다")
        // 여백 띠(링크 바로 위 · 왼쪽 위 모서리)는 링크가 아니다.
        #expect(display.link(atBubblePoint: CGPoint(x: inBubble.x, y: 1), bubbleWidth: bubbleWidth) == nil, "위 여백 띠가 링크로 열린다")
        #expect(display.link(atBubblePoint: CGPoint(x: 2, y: 2), bubbleWidth: bubbleWidth) == nil)
    }

    /// 같은 TextKit 1 길의 AppKit 짝: 엔진의 틀째 글 뷰(NSTextView(frame:textContainer:))에 넘겨도 끊기 대리자 · 줄 조각 여백이 그대로이고,
    /// 틀 폭은 글 뷰 폭 − 좌우 여백을 따라가 재는 엔진과 같은 줄이 나온다. (UIKit `UITextView` 실물은 맥이 못 띄운다 — 실기기 확인 목록.)
    @Test func 글뷰에_틀째_넘겨도_대리자와_폭이_그대로다_AppKit_짝() {
        let body = BS17.corpus[1]
        let (measure, display) = BS17.engines(body)
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 400), textContainer: display.container)
        view.textContainerInset = NSSize(width: MessagesBubbleTextLayout.bubbleInsets.horizontal, height: MessagesBubbleTextLayout.bubbleInsets.top)
        view.setFrameSize(NSSize(width: 266, height: 400))
        #expect(view.layoutManager === display.layoutManager, "글 뷰가 다른 배치 관리자를 쓴다(TextKit 2 로 갔다)")
        #expect(display.layoutManager.delegate === display, "글 뷰가 끊기 대리자를 가져갔다")
        #expect(display.container.lineFragmentPadding == 0)
        // 글 뷰가 내놓는 틀 폭은 부동소수 셈이라 240 에 아주 가까운 값이다(실측 240.0 으로 찍히되 == 는 거짓) — 반 pt 안이면 같은 폭이다.
        #expect(abs(display.container.size.width - (266 - 26)) < 0.5, "틀 폭이 글 뷰 폭을 안 따라간다: \(display.container.size.width)")
        #expect(display.lines(width: display.container.size.width) == measure.lines(width: 240))
    }
}

// MARK: - ③ 배선 (주석 걷은 소스 계약)

@MainActor
@Suite("V1017BubbleSelectionContract")
struct V1017BubbleSelectionContractTests {
    /// 글 말풍선 본문은 고르기 없는(편집 불가) TextKit 1 글 칸이고, 엔진의 틀째 짓는다. 크기는 재기 전용 엔진, 여백은 글 칸 안.
    /// 〔1.0.27 · A06〕 고르기 대신 길게 누르기(0.35초) 하나가 덮개를 연다 · 짧은 링크 누름은 길게 누르기가 실패한 뒤에만.
    @Test func 글_말풍선은_엔진_틀째_지은_고르기_없는_글칸이다() throws {
        let code = try BS17.code(BS17.conversationPath)
        let view = try BS17.textView()
        let made = try BS17.block(of: "init()", in: view)
        #expect(made.contains("engine.prepareForTextView()"))
        #expect(made.contains("super.init(frame: .zero, textContainer: engine.container)"), "엔진의 틀째 짓지 않는다 — 줄바꿈이 달라진다")
        #expect(!code.contains("usingTextLayoutManager") && !code.contains("textLayoutManager"), "TextKit 2 길이 들어왔다(어절 끊기 대리자가 없다)")
        for needle in [
            "isEditable = false", "isSelectable = false", "isScrollEnabled = false", "dataDetectorTypes = []",
            "textDragInteraction?.isEnabled = false", "delegate = self", "contentInsetAdjustmentBehavior = .never",
            "textContainerInset = UIEdgeInsets(top: insets.top, left: insets.horizontal, bottom: insets.bottom, right: insets.horizontal)",
            "isAccessibilityElement = false", "engine.container.lineFragmentPadding = 0",
            "scrollsToTop = false", "accessibilityElementsHidden = true",
            "longPress.minimumPressDuration = ChatPressTiming.minimumDuration", "tap.require(toFail: longPress)",
        ] {
            #expect(made.contains(needle), "글 칸 설정에 '\(needle)' 가 없다")
        }
        #expect(!made.contains("isEditable = true") && !made.contains("isSelectable = true"), "고르기가 돌아왔다 — 길게 누르기와 겹친다")
        #expect(!view.contains("editMenuForTextIn") && !view.contains("override func copy("), "편집 메뉴 · 고른 구간 복사 길이 남았다")

        let label = try BS17.block(of: "private struct MessagesBubbleLabel: UIViewRepresentable", in: code)
        let fits = try BS17.block(of: "func sizeThatFits(", in: label)
        #expect(fits.contains("view.measure.bubbleFittingSize(proposedWidth: proposal.width)"), "말풍선 크기를 재는 엔진이 아니다")
        let show = try BS17.block(of: "func show(_ next: Shown, drawn: () -> NSAttributedString)", in: view)
        #expect(show.contains("guard shown != next else { return }"))
        #expect(show.contains("engine.set(text)") && show.contains("measure.set(text)"), "그리는 글과 재는 글이 갈린다")

        let bubbleText = try BS17.block(of: "struct MessagesBubbleText: View", in: code)
        #expect(!bubbleText.contains(".padding("), "말풍선 여백이 글 칸 밖에도 있다")
        let update = try BS17.block(of: "func updateUIView(_ view: MessagesBubbleTextUIView, context: Context)", in: label)
        #expect(update.contains("view.onLongPress = onLongPress"), "글 칸이 길게 누르기를 못 받는다")
        let pressed = try BS17.block(of: "@objc private func pressed(", in: view)
        #expect(pressed.contains("guard recognizer.state == .began else { return }") && pressed.contains("onLongPress?()"))
        let link = try BS17.block(of: "func link(at point: CGPoint) -> URL?", in: view)
        #expect(link.contains("engine.link(atBubblePoint: point, bubbleWidth: bounds.width)"), "누름 판정이 여백을 안 옮긴다")

        let can = try BS17.block(of: "override func canPerformAction(", in: view)
        #expect(can.contains("MessagesBubbleSelection.refuses(actionNamed: NSStringFromSelector(action))"))
        let primary = try BS17.block(of: "primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction?", in: view)
        #expect(primary.contains("nil") && !primary.contains("defaultAction"), "링크 기본 동작(검사 없는 열기)을 돌려준다")
        let config = try BS17.block(of: "menuConfigurationFor textItem: UITextItem, defaultMenu: UIMenu)", in: view)
        #expect(config.contains("nil") && !config.contains("defaultMenu"), "링크 기본 메뉴(웹 미리보기)를 돌려준다")
        #expect(!code.contains("shouldInteractWith"), "옛 링크 대리자 길이 있다")
    }

    /// 〔1.0.27 · A06〕 시스템 길게 누름 메뉴(`.contextMenu` · 들어 올림 미리보기)는 대화 화면 어디에도 없다 — 글 · 이모티콘 · 사진이 같은 덮개다.
    @Test func 길게누름은_모든_말풍선이_같은_덮개다() throws {
        let code = try BS17.code(BS17.conversationPath)
        #expect(BS17.count(".contextMenu", in: code) == 0, "시스템 길게 누름 메뉴가 남았다")
        let content = try BS17.block(of: "private var bubbleContent: some View", in: code)
        #expect(content.contains("ChatUnsentPlaceholder()") && content.contains(".chatPressGesture(openPress)"))
        #expect(content.contains("MessagesStickerBubble(art: drawn.art)"))
        // 〔답장〕 글 칸 뒤에 원글 요약 · 원글 누름이 붙었다(V1027ReplyTests) — 길게 누르기는 그대로 덮개.
        #expect(content.contains("MessagesBubbleText(text: AingStickerText.preview(for: line.entry.body), isMine: line.entry.isMine, onLongPress: openPress,"))
        #expect(!code.contains(".textSelection("), "SwiftUI 고르기는 부분 선택이 안 되고 음절에서 끊는다")
    }

    /// 링크: 여는 문은 하나 · 시스템 `.link` 없음 · 누름 판정은 링크 먼저 그다음 칠한 이름(고르기가 없어 고른 길이는 늘 0).
    @Test func 링크_여는_문은_하나다() throws {
        let code = try BS17.code(BS17.conversationPath)
        let gate = try BS17.block(of: "final class MessagesBubbleLinkTapGate", in: code)
        #expect(gate.contains("bubble.tapTarget(at: gestureRecognizer.location(in: bubble)) != nil"))
        let view = try BS17.textView()
        let target = try BS17.block(of: "func tapTarget(at point: CGPoint)", in: view)
        #expect(target.contains("MessagesBubbleSelection.tapTarget(selectedLength: 0,"))
        let tapped = try BS17.block(of: "@objc private func tappedLink(", in: view)
        #expect(tapped.contains("let target = tapTarget(at: recognizer.location(in: self))"))
        #expect(tapped.contains("MessagesBubbleLinkDoor.open(url)"))
        #expect(BS17.count("UIApplication.shared.open", in: code) == 1, "여는 길이 문 밖에 또 있다")
        for system in ["NSAttributedString.Key.link", "[.link", ".link:", "linkTextAttributes"] {
            #expect(!code.contains(system), "시스템 링크 속성(\(system))이 들어왔다 — 검사 없는 열기 · 웹 미리보기")
        }
        #expect(!code.contains("dataDetectorTypes = .") && !code.contains("dataDetectorTypes = [."), "자료 감지가 켜졌다")
    }
}
