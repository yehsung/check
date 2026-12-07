@testable import CheckCore
import Foundation
import Testing

/// 〔12-06 · 대표 #d_CJxxRfAyalfw〕 코어 `ChatMarkdown` '링크만' 모드 + 부트 스위치 `features.chat_group_format`(계약 MARKDOWN-SWITCH §0~§2).
/// 맥 · 아이폰 한 벌(CheckCore) — 맥 교체 판이 이 커밋을 그대로 가져간다. 기준선은 늘 `.full` 과 견준다(같은 입력에서 달라야 무언가를 잰다).
@Suite("코어 채팅 꾸밈 — 링크만 모드 · 그룹 대화방 스위치")
struct ChatMarkdownLinksOnlyTests {
    private static func text(_ body: String, _ format: ChatMarkdownFormat) -> String {
        ChatMarkdownPieces.pieces(body, format: format).map(\.text).joined()
    }

    @Test("링크만: `# 제목` · `**굵게**` 는 글자 그대로(굵지 않음 · 본문 줄) — 같은 글이 .full 에서는 제목 · 굵게(기준선)")
    func headingAndBoldStayLiteral() {
        let body = "# 공지\n오늘 **꼭** 와요"
        let full = ChatMarkdown.parse(body)
        #expect(full[0].kind == .heading(level: 1) && full[1].spans.contains { $0.isBold }, "기준선: .full 이 제목 · 굵게를 못 본다")
        let plain = ChatMarkdown.parse(body, format: .linksOnly)
        #expect(plain.map(\.kind) == [.paragraph, .paragraph])
        #expect(plain.allSatisfy { $0.spans.allSatisfy { !$0.isBold } })
        #expect(Self.text(body, .linksOnly) == body, "링크만 모드에서 글자가 빠지거나 바뀌었다")
        #expect(ChatMarkdownPieces.pieces(body, format: .linksOnly).allSatisfy { !$0.isBold && $0.headingStep == 0 })
    }

    @Test("링크만: 맨 주소 · [글](주소) 는 .full 과 같은 링크 · 호스트 꼬리표 — javascript: 는 글자, 굵게 기호 안 링크도 링크")
    func linksStillWork() throws {
        let body = "자료 [여기](https://docs.example.com/a) · https://aing.kr/x · [나쁜](javascript:alert(1)) **[굵은 링크](https://b.example.com)**"
        let pieces = ChatMarkdownPieces.pieces(body, format: .linksOnly)
        let links = pieces.compactMap(\.link).map(\.absoluteString)
        #expect(links == ["https://docs.example.com/a", "https://aing.kr/x", "https://b.example.com"])
        #expect(pieces.contains { $0.kind == .disclosure && $0.text == " (docs.example.com)" }, "꼬리표가 빠졌다 — 보이는 글과 여는 곳이 다른 링크")
        let shown = pieces.map(\.text).joined()
        #expect(shown.contains("[나쁜](javascript:alert(1))"), "열 수 없는 링크 모양은 통째로 글자여야 한다")
        #expect(shown.contains("**굵은 링크 (b.example.com)**"), "링크만 모드에서 `**` 가 사라졌다")

        // 안드로이드 판 13(5eea33ff)과 같은 답: `**맨주소**` 는 기호 둘이 글자, 주소는 꼬리 `**` 없이 링크.
        let wrapped = ChatMarkdownPieces.pieces("**https://a.example/x**", format: .linksOnly)
        #expect(wrapped.map(\.text).joined() == "**https://a.example/x**")
        #expect(wrapped.compactMap(\.link).map(\.absoluteString) == ["https://a.example/x"])
    }

    @Test("스위치: group 모드 ∧ chat_group_format=true 일 때만 .full — 없음 · false · null · 문자열 · legacy 는 링크만, 부트는 그래도 읽힌다")
    func switchReadsOnlyTrue() throws {
        func gates(_ features: String, mode: String = "group") throws -> GroupGates {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let json = #"{"status":"ok","mode":"\#(mode)","features":{"groups_ui":true\#(features)}}"#
            return GroupGates(bootstrap: try decoder.decode(AppBootstrap.self, from: Data(json.utf8)))
        }
        #expect(try gates(#","chat_group_format":true"#).groupChatFormat == .full)
        #expect(try gates("").groupChatFormat == .linksOnly)
        #expect(try gates(#","chat_group_format":false"#).groupChatFormat == .linksOnly)
        #expect(try gates(#","chat_group_format":null"#).groupChatFormat == .linksOnly)
        let odd = try gates(#","chat_group_format":"yes""#)
        #expect(odd.groupChatFormat == .linksOnly && odd.groupsUI, "boolean 아닌 값 하나로 부트 전체가 못 읽혔다")
        #expect(try gates(#","chat_group_format":true"#, mode: "legacy").groupChatFormat == .linksOnly)
        #expect(GroupGates.legacy.groupChatFormat == .linksOnly)
    }
}
