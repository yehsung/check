import CheckCore
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 이모지 반응 화면〕 말풍선 밑 알약 · 여섯 칸 고르개 · 누른 사람 시트 · 메뉴 [반응 달기] — 대표 #d_3wiDGkXmO7pY ·
/// 새 디자인 SCREENS §3 · C06 `.flat`. 아이폰 뷰는 맥 시험이 못 보니 소스를 읽고, 메뉴 차례(순수 함수)는 값으로 잰다.
@Suite("1.0.25 이모지 반응 화면")
@MainActor
struct V1025ChatReactionViewsTests {
    static let views = "Sources/CheckMobileKit/Messages/ChatReactionViews.swift"
    static let group = "Sources/CheckMobileKit/Groups/GroupChatViews.swift"
    static let direct = "Sources/CheckMobileKit/Messages/MessagesConversationView.swift"

    @Test("편집 메뉴: [반응 달기]는 맨 앞 — 없으면 예전 차례 그대로(복사 · 전체 선택 · 번역 · 신고 · 가리기 · 차단)")
    func reactLeadsEditMenu() {
        let suggested = [(name: "copy:", element: "복사"), (name: "selectAll:", element: "전체"), (name: "com.apple.translate", element: "번역")]
        #expect(MessagesBubbleSelection.menu(suggested: suggested, report: "신고", block: "차단", hide: "가리기", react: "반응")
                == ["반응", "복사", "전체", "번역", "신고", "가리기", "차단"])
        #expect(MessagesBubbleSelection.menu(suggested: suggested, report: "신고", block: "차단", hide: "가리기")
                == ["복사", "전체", "번역", "신고", "가리기", "차단"])
        #expect(MessagesBubbleSelection.menu(suggested: [], report: nil, react: "반응") == ["반응"])
    }

    @Test("알약: C06 .flat 24 — fill + stroke · 그림 14 · 수 type12 label2 / 내 것 accentTint + accentLine + accent · 줄 260 · 사이 4")
    func chipLook() throws {
        let code = try IntegrationContractTests.code(Self.views)
        let chip = try GamesChessSpectateTests.block(of: "struct ChatReactionChipView: View", in: code)
        #expect(chip.contains("static let height: CGFloat = 24") && chip.contains("static let touchHeight: CGFloat = 28"))
        #expect(chip.contains(".background(shape.fill(chip.mine ? MobileTheme.chatAccentTint : MobileTheme.fill))"))
        #expect(chip.contains(".overlay(shape.strokeBorder(chip.mine ? MobileTheme.chatAccentLine : MobileTheme.stroke, lineWidth: 1))"))
        #expect(chip.contains(".font(.system(size: 14))") && chip.contains(".font(MobileTheme.type12)")
                && chip.contains(".foregroundStyle(chip.mine ? MobileTheme.chatAccent : MobileTheme.label2)"))
        #expect(chip.contains(".accessibilityLabel(Text(ChatReactionText.chipLabel(chip)))")
                && chip.contains("Button(ChatReactionText.chipAction(chip), action: onTap)") && chip.contains("Button(ChatReactionText.showPeople, action: onShowPeople)"))
        let row = try GamesChessSpectateTests.block(of: "struct ChatReactionChipRow: View", in: code)
        #expect(row.contains("static let maxWidth: CGFloat = 260") && row.contains("static let spacing: CGFloat = 4"))
    }

    @Test("고르개: 여섯 칸 한 줄(표 차례) · 칸 44 · 그림 24 · 내 반응 칸 동그라미 · 말풍선 곁 팝오버(시트 아님)")
    func picker() throws {
        let code = try IntegrationContractTests.code(Self.views)
        let picker = try GamesChessSpectateTests.block(of: "struct ChatReactionPicker: View", in: code)
        #expect(picker.contains("ForEach(ChatReactionKind.allCases, id: \\.self)") && picker.contains("static let cell: CGFloat = 44")
                && picker.contains(".font(.system(size: 24))"))
        #expect(picker.contains("if kind == mine {") && picker.contains(".accessibilityLabel(Text(ChatReactionText.pickerLabel(kind, mine: kind == mine)))")
                && picker.contains(".accessibilityLabel(Text(ChatReactionText.pickerTitle))"))
        #expect(code.contains(".presentationCompactAdaptation(.popover)"))
        #expect(ChatReactionKind.allCases.map(\.emoji) == ["👍", "❤️", "😂", "😮", "😢", "✅"])
    }

    @Test("그룹 대화방: 칩은 늘 그린다 · 누르기는 달 수 있을 때만(왕복 중 잠금) · 길게 누르기 = 누른 사람 시트 · 메뉴 맨 위 [반응 달기]")
    func groupWiring() throws {
        let code = try IntegrationContractTests.code(Self.group)
        let react = try GamesChessSpectateTests.block(of: "private func reactAction(_ message: GroupChatMessageState)", in: code)
        #expect(react.contains("guard groups.canReact(message), !groups.reactingMessageIDs.contains(message.id) else { return nil }")
                && react.contains("await groups.react(groupID, messageID: message.id, kind: kind)"))
        let people = try GamesChessSpectateTests.block(of: "private func reactionPeopleAction(_ message: GroupChatMessageState)", in: code)
        #expect(people.contains("guard groups.reactOpen, message.id > 0, !message.isPending else { return nil }"))
        #expect(code.contains("await groups.reactionPeople(groupID, messageID: target.messageID, focus: target.kind)"))
        let row = try GamesChessSpectateTests.block(of: "@ViewBuilder private var reactionRow: some View", in: code)
        #expect(row.contains("if !message.reactions.isEmpty {") && !row.contains("reactOpen"), "문이 닫히면 실려 온 칩까지 숨긴다")
        #expect(code.contains("onReact: openPicker)") && code.contains("Button(ChatReactionText.react, systemImage: MessagesBubbleSelection.reactSymbol, action: openPicker)"))
        #expect(code.components(separatedBy: "if let openPicker { Button(ChatReactionText.react, action: openPicker) }").count - 1 == 3,
                "보이스오버 [반응 달기]가 글 · 이모티콘 · 사진 셋에 다 있지 않다")
    }

    @Test("1:1: 칩은 받은 대로 · 누르기는 지금 보낼 수 있는 사이의 서버 말만(왕복 중 잠금) · 누른 사람 없음 · 실패 한 줄")
    func directWiring() throws {
        let code = try IntegrationContractTests.code(Self.direct)
        let react = try GamesChessSpectateTests.block(of: "private func reactAction(_ entry: MessageHistoryEntry)", in: code)
        #expect(react.contains("guard store.canReact(peerID: peerID, messageID: entry.id), !store.reactions.isBusy(entry.id) else { return nil }")
                && react.contains("await store.reactions.react(messageID: id, kind: kind)"))
        #expect(code.contains("reactions: store.reactions.chips(for: line.entry.id), onPickReaction: reactAction(line.entry)"))
        #expect(code.contains("ChatReactionChipRow(chips: reactions, isMine: entry.isMine, onTap: onPickReaction)"), "1:1 에 누른 사람 길이 생겼다")
        #expect(code.contains("} else if let notice = store.reactions.notice {") && code.contains("ChatReactionNoticeLine(text: notice.text, serial: notice.serial)"))
        #expect(code.contains("wholeCopyRaw: MessagesBubbleSelection.wholeCopyRaw(body: line.entry.body), onReact: openPicker)"))
    }
}
