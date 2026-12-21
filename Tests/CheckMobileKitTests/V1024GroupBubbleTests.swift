import AppKit
@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 · 대화방 묶음 ①〕 그룹 대화방 말풍선을 1:1 글 칸으로(안드로이드 판 13 ead00a34 · 정리 `.claude/chat-asks-1206/ios/group-bubble-1024-align-1206.md`)
/// + 굵게 · 제목 서버 스위치 읽기(대표 #d_CJxxRfAyalfw · 계약 MARKDOWN-SWITCH · 안드로이드 5eea33ff 와 같은 표).
/// 글 칸 자체는 `#if os(iOS)` 라 맥 `swift test` 가 못 그린다 — 값(그릴 글 한 장 · 메뉴 규칙 · 스위치)과 배선(주석 걷은 소스 계약)으로 잰다.
@MainActor
@Suite("1.0.24 — 그룹 대화방 말풍선 · 굵게 스위치", .serialized)
struct V1024GroupBubbleTests {
    private static let fonts = MessagesBubbleMarkdown.Fonts.system(sizes: [16, 22, 20, 17])
    private static let colors = MessagesBubbleMarkdown.Colors(
        text: NSColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1),
        link: NSColor(srgbRed: 0, green: 0.3, blue: 0.9, alpha: 1),
        disclosure: NSColor(srgbRed: 0.9, green: 0.5, blue: 0, alpha: 1)
    )
    private static func isBold(_ font: NSFont?) -> Bool { font?.fontDescriptor.symbolicTraits.contains(.bold) ?? false }

    private static func message(mine: Bool = false, sender: String? = "u-dana", kind: GroupChatMessageState.Kind = .text("안녕")) -> GroupChatMessageState {
        GroupChatMessageState(id: 7, isMine: mine, senderName: "다나", kind: kind, sentAt: Date(timeIntervalSince1970: 0), senderID: sender)
    }

    // MARK: 그릴 글 — 링크만 / 서식

    @Test("링크만: `# 공지` · `**꼭**` 은 글자째 · 굵지 않고 크기도 본문 — 같은 글을 .full 로 그리면 제목 · 굵게(기준선) · 링크는 두 폭 모두 링크")
    func linksOnlyDrawing() {
        let body = "# 공지\n오늘 **꼭** https://aing.kr/x"
        let plain = MessagesBubbleMarkdown.attributed(body, fonts: Self.fonts, colors: Self.colors, format: .linksOnly)
        #expect(plain.string == body, "링크만 폭에서 글자가 바뀌었다")
        var anyBold = false
        plain.enumerateAttribute(.font, in: NSRange(location: 0, length: plain.length)) { value, _, _ in
            if Self.isBold(value as? NSFont) { anyBold = true }
            #expect((value as? NSFont)?.pointSize == 16)
        }
        #expect(!anyBold, "스위치가 꺼졌는데 굵게 그렸다")
        let full = MessagesBubbleMarkdown.attributed(body, fonts: Self.fonts, colors: Self.colors)
        #expect(full.string != body && Self.isBold(full.attribute(.font, at: 0, effectiveRange: nil) as? NSFont), "기준선: .full 이 제목을 안 그린다")
        let link = (plain.string as NSString).range(of: "https://aing.kr/x")
        #expect((plain.attribute(MessagesBubbleMarkdown.linkKey, at: link.location, effectiveRange: nil) as? URL)?.absoluteString == "https://aing.kr/x",
                "링크만 폭에서 링크가 사라졌다")
        #expect(MessagesBubbleMarkdown.linkActions(body, format: .linksOnly).map(\.url.absoluteString) == ["https://aing.kr/x"])
        #expect(MessagesBubbleMarkdown.linkActions("[나쁜](javascript:alert(1))", format: .linksOnly).isEmpty, "javascript: 가 링크가 됐다")
    }

    // MARK: 편집 메뉴 · [차단]

    @Test("덮개 카드(1.0.27 A06): [복사] · [번역] → [신고] → [차단] 순 · 차단이 없으면(1:1 · 내 글) 그 줄만 빠진다")
    func menuAddsBlockAfterReport() {
        let theirs = ChatPressSubject(kind: .text, isMine: false)
        #expect(ChatPressMenu.rows(theirs, translationAvailable: true, canReport: true, canHide: false, canBlock: true, canUnsend: false)
                == [.copy, .translate, .report, .block])
        #expect(ChatPressMenu.rows(theirs, translationAvailable: true, canReport: true, canHide: false, canBlock: false, canUnsend: false)
                == [.copy, .translate, .report])
        #expect(ChatPressMenu.rows(ChatPressSubject(kind: .text, isMine: true), translationAvailable: true, canReport: true, canHide: false,
                                   canBlock: true, canUnsend: false) == [.copy, .translate], "내 글에 신고 · 차단이 붙었다")
    }

    @Test("[차단]은 남의 글 · 보낸 사람을 알고 · 가린 글 아님 · 차단 문 있음 · 이미 숨긴 사람 아님일 때만")
    func blockOnlyOnOthersMessages() {
        #expect(GroupsRules.canBlockSender(Self.message(), blockAvailable: true, alreadyBlocked: []))
        #expect(!GroupsRules.canBlockSender(Self.message(mine: true), blockAvailable: true, alreadyBlocked: []), "내 글에 [차단]")
        #expect(!GroupsRules.canBlockSender(Self.message(sender: nil), blockAvailable: true, alreadyBlocked: []), "탈퇴한 사람에 [차단]")
        #expect(!GroupsRules.canBlockSender(Self.message(kind: .hiddenByOperator), blockAvailable: true, alreadyBlocked: []))
        #expect(!GroupsRules.canBlockSender(Self.message(), blockAvailable: false, alreadyBlocked: []))
        #expect(!GroupsRules.canBlockSender(Self.message(), blockAvailable: true, alreadyBlocked: ["u-dana"]))
    }

    // MARK: 스위치 — 이번 실행 app_bootstrap 만

    @Test("스위치: 처음은 링크만 → 부트 true 면 서식 → 다음 부트 500 이면 서식 유지 → false 면 링크만 → true 뒤 로그아웃이면 링크만")
    func switchFollowsThisRunsBootstrap() async throws {
        let harness = PushHarness(label: "v1024-format-switch")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        defer { harness.tearDown() }
        let m = harness.model
        func boot(_ format: String) -> String {
            #"{"status":"ok","mode":"group","features":{"groups_ui":true,"team_chat":true\#(format)}}"#
        }
        harness.rpc.mutate { $0["app_bootstrap"] = .json(boot("")) }
        await m.session.recheckServerGate(.appConfig)?.value
        #expect(m.groups.chatFormat == .linksOnly, "키가 없는데 서식을 켰다")

        harness.rpc.mutate { $0["app_bootstrap"] = .json(boot(#","chat_group_format":true"#)) }
        await m.session.recheckServerGate(.appConfig)?.value
        #expect(m.groups.chatFormat == .full, "켬을 받았는데 서식이 안 켜졌다")

        harness.rpc.mutate { $0["app_bootstrap"] = .json(#"{"message":"boom"}"#, status: 500) }
        await m.session.recheckServerGate(.appConfig)?.value
        #expect(m.groups.chatFormat == .full, "읽기 실패에 화면이 깜빡였다(켬 유지가 계약)")

        harness.rpc.mutate { $0["app_bootstrap"] = .json(boot(#","chat_group_format":false"#)) }
        await m.session.recheckServerGate(.appConfig)?.value
        #expect(m.groups.chatFormat == .linksOnly, "서버가 껐는데 열린 방이 그대로 서식")

        harness.rpc.mutate { $0["app_bootstrap"] = .json(boot(#","chat_group_format":true"#)) }
        await m.session.recheckServerGate(.appConfig)?.value
        #expect(m.groups.chatFormat == .full)
        await m.session.signOut()
        #expect(m.groups.chatFormat == .linksOnly, "로그아웃 뒤에도 앞사람의 켬이 남았다")
    }

    // MARK: 배선

    @Test("배선: 그룹 글 · 사진 설명이 1:1 글 칸(꾸밈 폭 · [차단] · '이 글 신고하기')을 쓰고 바깥 .contextMenu 복사가 없다 · 말풍선 보이스오버 · 차단 시트 · 열쇠에 폭")
    func wiring() throws {
        let chat = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift").filter { !$0.isWhitespace }
        // 〔1.0.25 · '@이름'〕 끝에 부른 자리의 기준 본문(`mentionBody`)과 자리 · 이름 누름 · 테두리가 붙었다(V1025GroupChatMentionTests).
        // 〔1.0.27 · A06〕 글 칸은 길게 누르기(`onLongPress`) 하나만 받는다 — 줄들은 덮개 카드가 든다.
        #expect(chat.contains("case.text(letraw):bubbleText(AingStickerText.preview(for:raw),raw:raw,isPending:message.isPending,mentionBody:raw,onLongPress:open)"))
        #expect(chat.contains("iflet caption{bubbleText(caption,raw:caption,isPending:false,mentionBody:caption,onLongPress:open)}".filter { !$0.isWhitespace }))
        #expect(chat.contains("MessagesBubbleText(text:shown,isMine:message.isMine,isPending:isPending,format:format,"))
        #expect(!chat.contains("UIPasteboard.general.string=raw}"), "글 말풍선에 옛 길게 누르기 [복사] 메뉴가 남았다")
        // 〔답장〕 답장이면 원글 머리('○○님에게 답장, 원글')를 먼저 읽는다(V1027ReplyTests).
        #expect(chat.contains(".accessibilityLabel(Text([quote.map(ChatReplyText.spoken),ChatMarkdown.plainPreview(raw)].compactMap{$0}.joined(separator:\",\")))"))
        // 〔1.0.24 · A46〕 [가리기] · [다시 보이기]가 뒤에 붙었다(V1024ChatHideTests).
        #expect(chat.contains("onReport:reportAction(message),onOpenSender:openSenderAction(message),format:groups.chatFormat,onBlock:blockAction(message),onHide:hideAction(message),onUnhide:unhideAction(message),"))
        #expect(chat.contains("guardGroupsRules.canBlockSender(message,blockAvailable:messageStore!=nil,alreadyBlocked:blocked)elsereturnnil}"
                    .replacingOccurrences(of: "elsereturnnil", with: "else{returnnil")))
        #expect(chat.contains("MessagesBlockConfirmSheet(peerName:target.name,onConfirm:{blockTarget=nilmessageStore?.blockPeer(target.userID)}"))
        let bubble = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift").filter { !$0.isWhitespace }
        #expect(bubble.contains("Shown(text:text,isMine:isMine,dynamicTypeSize:context.environment.dynamicTypeSize,format:format,"),
                "꾸밈 폭이 열쇠에 없다 — 서버가 스위치를 꺼도 열린 방이 그대로 서식")
        #expect(chat.contains("canBlock:onBlock!=nil") && chat.contains("case.block:returnonBlock??{}"), "덮개 카드에 [차단]이 없다")
        let sync = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupsSync.swift").filter { !$0.isWhitespace }
        #expect(sync.contains("groups.chatFormat=gates.groupChatFormat"))
    }
}
