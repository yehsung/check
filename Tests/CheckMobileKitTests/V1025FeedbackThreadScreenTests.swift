@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · B15 화면〕 제보 줄의 주고받은 줄 · 이어 쓰기 자리(동작은 V1025FeedbackThreadTests — 여기는 자리 · 갈래 · 데모 픽스처).
/// 스위치 꺼짐 화면이 지금과 같음은 캡처 대조로도 쟀다(cap-1211/s7b15base ↔ s7b15 — 어두운 0픽셀 · 밝은 8 이하 흐림 잡음만).
@MainActor
@Suite("1.0.25 B15 제보 주고받은 줄 화면")
struct V1025FeedbackThreadScreenTests {
    private static func code(_ path: String) throws -> String {
        try IntegrationContractTests.code("Sources/CheckMobileKit/" + path)
    }

    @Test("줄: 이력이 없으면 지금 답장 한 줄 · 있으면 줄 목록(접으면 마지막 하나 + 개수) · '새 답장'은 마지막 운영자 줄")
    func row() throws {
        let view = try Self.code("Me/MeFeedbackView.swift")
        let row = try GamesChessSpectateTests.block(of: "struct MeFeedbackRow: View", in: view)
        let threadAt = try #require(row.range(of: "if let thread {")?.lowerBound)
        let replyAt = try #require(row.range(of: "} else if let reply = report.reply {")?.lowerBound)
        #expect(threadAt < replyAt)
        #expect(row.contains("ForEach(isExpanded ? thread.lines : collapsed.lines)"))
        #expect(row.contains("if !isExpanded, let count = collapsed.count"))
        #expect(row.contains("isUnseen: !mine && isUnseenReply && line.id == lastAdmin"))
        #expect(row.contains("rule: mine ? MobileTheme.label3 : MobileTheme.accentLine"))
    }

    @Test("이어 쓰기 자리: 펼친 줄 · 판정(hasFollowUpFooter)일 때만 · 눌러 접기 단추 밖")
    func footerPlacement() throws {
        let view = try Self.code("Me/MeFeedbackView.swift")
        #expect(view.contains("footer: expanded.contains(report.id) && store.hasFollowUpFooter(report.id)"))
        let row = try GamesChessSpectateTests.block(of: "struct MeFeedbackRow: View", in: view)
        let buttonEnd = try #require(row.range(of: ".accessibilityHint(Text(isExpanded ? \"눌러서 접기\" : \"눌러서 펼치기\"))")?.lowerBound)
        let footerAt = try #require(row.range(of: "if let footer {")?.lowerBound)
        #expect(buttonEnd < footerAt, "이어 쓰기 칸이 눌러 접기 영역 안에 들어갔다")
        // 바탕 · 테두리는 바깥 상자(꺼짐이면 지금 카드와 같은 모양).
        let backgroundAt = try #require(row.range(of: ".background(RoundedRectangle(cornerRadius: MobileTheme.groupRadius")?.lowerBound)
        #expect(footerAt < backgroundAt)
    }

    @Test("칸: 까닭 줄 · [이어 쓰기]는 canSendFollowUp · 글자 수가 넘치면 pending 색 · 다시 열림 안내")
    func composer() throws {
        let view = try Self.code("Me/MeFeedbackView.swift")
        let footer = try GamesChessSpectateTests.block(of: "struct MeFeedbackFollowUpFooter: View", in: view)
        #expect(footer.contains("if let block = store.followUpBlockLine(reportID)"))
        #expect(footer.contains("if store.isFollowUpComposerShown(reportID)"))
        #expect(footer.contains(".disabled(!store.canSendFollowUp(reportID))"))
        #expect(footer.contains("await store.sendFeedbackFollowUp(reportID)"))
        #expect(footer.contains("count > max ? MobileTheme.pending : MobileTheme.label2"))
        #expect(footer.contains("FeedbackThreadText.reopenNote"))
        #expect(!view.contains("colorScheme"), "두 모드가 다른 구성이 됐다(#r_HxsSbcUerv2o)")
    }

    @Test("데모 픽스처 = 운영 지금 모습(꺼짐 · 옮긴 운영자 줄) → 줄 목록 · 칸 없음 · 켠 모습은 디버그 깃발로만")
    func demoFixtureIsSwitchedOff() throws {
        let index = MobileDemoFixtures.load()
        let entry = try #require(index.entries.first { $0.relativePath == "me/rpc.feedback_threads.json" })
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let response = try decoder.decode(FeedbackThreadsResponse.self, from: entry.data)
        guard case .loaded(let book) = FeedbackThreadWire.fetch(response, parseDate: { ISO8601DateFormatter().date(from: $0) }) else {
            Issue.record("픽스처를 못 읽었다"); return
        }
        #expect(!book.followUpOn)
        for id in ["fb01", "fb02", "fb03"] {
            let report = "d0000000-0000-4000-8000-00000000\(id)"
            #expect(FeedbackThreadRules.shownThread(book, reportID: report) == nil)
            #expect(!FeedbackThreadRules.hasFollowUpFooter(book, reportID: report))
        }
        // 옮긴 운영자 줄은 목록의 답장 글과 같다(켠 모습에서 첫 줄이 지금 답장과 같게).
        #expect(book.thread(for: "d0000000-0000-4000-8000-00000000fb02")?.lines.first?.body == "알려 주셔서 고마워요! 원인을 찾았고 다음 버전에서 고칠게요.")
        let store = try Self.code("Me/MeStoreFeedbackThreads.swift")
        let load = try GamesChessSpectateTests.block(of: "func loadFeedbackThreads(for reports: [FeedbackReport], generation: Int) async", in: store)
        let debugAt = try #require(load.range(of: "#if DEBUG")?.lowerBound)
        let adjustAt = try #require(load.range(of: "if context.isDemo { book = MeDemoFeedbackThread.adjust(book) }")?.lowerBound)
        #expect(debugAt < adjustAt)
        let demo = try Self.code("Demo/MeDemoFeedbackThread.swift")
        #expect(demo.hasPrefix("#if DEBUG"))
    }
}
