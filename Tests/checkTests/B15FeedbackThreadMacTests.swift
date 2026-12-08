import AppKit
import Foundation
import SwiftUI
import Testing
import CheckRenderTestSupport
@testable import check
@testable import CheckCore

// B15 제보 답장 이력 — 맥 몫(스토어 · '내가 보낸 제보' 행). 공용 판정은 `B15FeedbackThreadCoreTests` 가 잰다.
// 정본: 안드로이드 판 14 `android-v14-b15-done.md` 1~4절. 이 스위트가 지키는 것:
//  ① 꺼짐: 목록 뒤 `feedback_threads` 가 **한 번**(내 제보만 · 소문자) · 행은 지금과 **같은 그림** · 펼침 없음.
//  ② 켜짐: 줄이 서고 펼치면 칸 · 보내면 한 번 · 걷은 글 · 줄 붙음 · 칸 비움 · 다시 열림이면 목록 상태 칩.
//  ③ 거절이면 글 남음 · off 면 칸이 숨음 · 되돌린 서버(404)면 지금 화면.
//  ④ 늦게 온 옛 이력이 새 이력을 덮지 않는다 · 로그아웃은 전부 비운다.
// 네트워크는 `ServerThreeStub`(시험마다 고유 호스트). 그림은 ImageRenderer(창을 띄우지 않는다).

private let b15Me = "00000000-0000-0000-0000-0000000000b1"
private let b15Now = Date(timeIntervalSince1970: 1_796_000_000)
private let b15A = "AAAAAAAA-0000-0000-0000-00000000000A"
private let b15B = "BBBBBBBB-0000-0000-0000-00000000000B"
private let b15ListPath = "/rest/v1/rpc/feedback_list"

/// 내 제보 둘(A: 답장 있음 · 완료, B: 답장 있음 · 미해결). **실제 제보 본문을 옮기지 마라.**
private let b15List = """
[{"id":"\(b15A)","user_id":"\(b15Me)","kind":"bug","body":"샘플 제보 가","status":"done","admin_note":"확인했어요. 다음 판에서 고칠게요.",
  "admin_note_at":"2026-12-08T01:00:00+00:00","app_version":"0.4.6 (150)","os_version":"15.6","created_at":"2026-12-07T10:00:00+00:00",
  "updated_at":"2026-12-08T01:00:00+00:00","display_name":"나야","avatar_url":null},
 {"id":"\(b15B)","user_id":"\(b15Me)","kind":"request","body":"샘플 제보 나","status":"open","admin_note":"좋은 생각이에요.",
  "admin_note_at":"2026-12-08T02:00:00+00:00","app_version":"0.4.6 (150)","os_version":"15.6","created_at":"2026-12-07T11:00:00+00:00",
  "updated_at":"2026-12-08T02:00:00+00:00","display_name":"나야","avatar_url":null}]
"""

/// 이력 응답. A 는 운영자 줄 하나(옮긴 답장), B 는 운영자 + 내 줄.
private func b15Threads(on: Bool, aCanFollowUp: Bool = true, aBlock: String? = nil) -> String {
    let block = aBlock.map { "\"\($0)\"" } ?? "null"
    return """
    {"status":"ok","followup_on":\(on),"body_max":1000,"threads":[
     {"report_id":"\(b15A.lowercased())","report_status":"done","can_follow_up":\(aCanFollowUp),"block":\(block),"reopens":true,"lines":[
      {"line_id":1,"from":"admin","body":"확인했어요. 다음 판에서 고칠게요.","created_at":"2026-12-08T01:00:00+00:00"}]},
     {"report_id":"\(b15B.lowercased())","report_status":"open","can_follow_up":false,"block":"wait_reply","reopens":false,"lines":[
      {"line_id":2,"from":"admin","body":"좋은 생각이에요.","created_at":"2026-12-08T02:00:00+00:00"},
      {"line_id":3,"from":"reporter","body":"고마워요!","created_at":"2026-12-08T03:00:00+00:00"}]}]}
    """
}

@MainActor
private func b15Store(_ host: String, function: String = #function) -> WorkTimerStore {
    ServerThreeStub.reset(host)
    let store = WorkTimerStore(
        service: ServerThreeStub.service(host),
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: CheckTestScratch.defaults(host, function: function)
    )
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: b15Me)
    store.appVersionProvider = { AppVersionReport(build: 150, version: "0.4.6") }
    store.osVersionProvider = { "15.6" }
    ServerThreeStub.reply(host, b15ListPath, b15List)
    return store
}

@MainActor
private func b15Bitmap(_ store: WorkTimerStore) throws -> NSBitmapImageRep {
    store.isMenuPresented = true
    store.displayNow = b15Now
    store.currentTeamID = "11111111-0000-0000-0000-000000000001"
    store.teamName = "아잉팀"
    store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 3_600)
    store.startedAt = b15Now.addingTimeInterval(-3_600)
    store.isFeedbackPanelVisible = true
    let view = CheckMenuView(store: store, previewClipsOverflowList: true, previewPlainTextEditors: true)
    return try #require(CheckRenderSettle.bitmap(view, scale: 2), "팝오버를 못 그렸다")
}

/// 눈에 같은 그림(크기 같고 채널 차 ≤2 — 호출 사이 디더 Δ1 은 넘긴다 · `CheckRenderDiff`).
private func b15LooksSame(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
    guard let left = a.cgImage, let right = b.cgImage else { return false }
    return CheckRenderDiff(left, right)?.looksSame == true
}

/// 눈에 다른 그림(크기가 다르거나 Δ>8 픽셀이 40 이상).
private func b15LooksDifferent(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
    guard let left = a.cgImage, let right = b.cgImage else { return false }
    return CheckRenderDiff(left, right)?.looksDifferent == true
}

private func b15ThreadRequests(_ host: String) -> [ServerThreeStub.Sent] {
    ServerThreeStub.log(host).filter { $0.path == FeedbackThreadWire.threadsPath }
}

@Suite("B15 맥 — 제보 답장 이력", .serialized)
@MainActor
struct B15FeedbackThreadMacTests {
    @Test("꺼짐: 목록 뒤 이력 한 번(내 제보 · 소문자) · 운영자 줄만인 제보는 지금 행 · 펼침 없음 · 그림이 같다")
    func switchedOffLooksLikeToday() async throws {
        let host = "b15-mac-off.test"
        let store = b15Store(host)
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, b15Threads(on: false))
        await store.performLoadFeedback()

        let requests = b15ThreadRequests(host)
        #expect(requests.count == 1, "목록 한 번에 이력 한 번")
        #expect(Set(requests.first?.json?["p_report_ids"] as? [String] ?? []) == [b15A.lowercased(), b15B.lowercased()])
        #expect(store.feedbackThreadBook?.followUpOn == false)
        #expect(store.feedbackThreadShown(forReport: b15A) == nil, "꺼짐 · 운영자 줄만 → 지금 행")
        store.toggleFeedbackThreadExpansion(b15A)
        #expect(!store.isFeedbackThreadExpanded(b15A), "꺼짐이면 펼침이 없다")
        #expect(store.feedbackThreadExpandedID == nil)
        // B 는 내가 이어 쓴 줄이 있어 줄 그대로(켰다 끈 뒤) — 칸 · 까닭은 없다.
        #expect(store.feedbackThreadShown(forReport: b15B)?.lines.count == 2)
        store.toggleFeedbackThreadExpansion(b15B)
        #expect(store.isFeedbackThreadExpanded(b15B))
        #expect(!store.feedbackFollowUpFooterShown(forReport: b15B))
        store.toggleFeedbackThreadExpansion(b15B)

        // 그림: B 의 내 줄을 걷은 이력(= 운영 지금 모습) vs 이력 없음(= B15 전) — 한 점도 다르지 않다.
        var today = try #require(store.feedbackThreadBook)
        today.threads[b15B.lowercased()]?.lines.removeAll { $0.from == .reporter }
        store.feedbackThreadBook = today
        _ = try b15Bitmap(store)   // 첫 두 장 다름(메모 imagerenderer-first-two-renders-differ) — 버림
        let withBook = try b15Bitmap(store)
        store.feedbackThreadBook = nil
        let withoutBook = try b15Bitmap(store)
        #expect(b15LooksSame(withBook, withoutBook), "스위치가 꺼졌는데 '내가 보낸 제보' 그림이 지금과 다르다")
    }

    @Test("켜짐: 줄이 서고 펼치면 칸 · 빈 칸이면 잠김 · 보내면 한 번 · 걷은 글 · 줄 붙음 · 칸 비움 · 다시 열림이면 상태 칩")
    func switchedOnSendsFollowUp() async throws {
        let host = "b15-mac-on.test"
        let store = b15Store(host)
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, b15Threads(on: true))
        ServerThreeStub.reply(host, FeedbackThreadWire.followUpPath, """
        {"status":"ok","duplicate":false,"reopened":true,"report_status":"open","line":{"line_id":9,"from":"reporter","body":"아직 그대로예요","created_at":"2026-12-08T04:00:00+00:00"}}
        """)
        await store.performLoadFeedback()
        let collapsed = try b15Bitmap(store)

        #expect(store.feedbackThreadShown(forReport: b15A) != nil)
        #expect(store.feedbackFollowUpBlockLine(forReport: b15B) == "운영자 답을 기다리는 중이에요. 답이 오면 다시 쓸 수 있어요.")
        store.toggleFeedbackThreadExpansion(b15A)
        #expect(store.isFeedbackThreadExpanded(b15A))
        #expect(store.feedbackFollowUpComposerShown(forReport: b15A))
        #expect(!store.canSendFeedbackFollowUp(forReport: b15A), "빈 칸이면 잠김")
        let expanded = try b15Bitmap(store)
        #expect(b15LooksDifferent(collapsed, expanded), "펼쳤는데 그림이 그대로다(칸이 안 섰다)")
        #expect(Double(expanded.pixelsHigh) / 2 <= 700, "펼친 칸이 팝오버 상한 700pt 를 넘었다")

        store.setFeedbackFollowUpDraft("\n  아직 그대로예요 \t", forReport: b15A)
        #expect(store.canSendFeedbackFollowUp(forReport: b15A))
        await store.performSendFeedbackFollowUp(reportID: b15A)

        let sent = ServerThreeStub.log(host).filter { $0.path == FeedbackThreadWire.followUpPath }
        #expect(sent.count == 1)
        #expect(sent.first?.keys == ["p_body", "p_report_id"])
        #expect(sent.first?.json?["p_body"] as? String == "아직 그대로예요")
        #expect(sent.first?.json?["p_report_id"] as? String == b15A.lowercased())
        #expect(store.feedbackThreadShown(forReport: b15A)?.lines.map(\.id) == [1, 9])
        #expect(store.feedbackFollowUpDraft(forReport: b15A).isEmpty, "보낸 글은 칸에서 비운다")
        #expect(store.feedbackList.first { $0.id == b15A }?.status == .open, "다시 열렸으면 목록 상태 칩도 미해결")
        #expect(store.feedbackFollowUpSendingID == nil)
        #expect(b15ThreadRequests(host).count == 1, "줄이 왔으면 다시 받지 않는다")
    }

    @Test("거절이면 글 남음 · off 면 칸이 숨음(글 남음) · 못 씀이면 까닭 · 되돌린 서버(404)면 지금 화면")
    func refusalsKeepTheDraft() async throws {
        let host = "b15-mac-refuse.test"
        let store = b15Store(host)
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, b15Threads(on: true))
        ServerThreeStub.reply(host, FeedbackThreadWire.followUpPath, #"{"status":"invalid","reason":"too_long","max":1000}"#)
        ServerThreeStub.reply(host, FeedbackThreadWire.followUpPath, #"{"status":"rate_limited","max":20}"#)
        ServerThreeStub.reply(host, FeedbackThreadWire.followUpPath, #"{"status":"off"}"#)
        await store.performLoadFeedback()
        store.toggleFeedbackThreadExpansion(b15A)
        store.setFeedbackFollowUpDraft("더 있어요", forReport: b15A)

        await store.performSendFeedbackFollowUp(reportID: b15A)
        #expect(store.feedbackFollowUpNotice(forReport: b15A) == "1000자까지 쓸 수 있어요.")
        #expect(store.feedbackFollowUpDraft(forReport: b15A) == "더 있어요")

        await store.performSendFeedbackFollowUp(reportID: b15A)
        #expect(store.feedbackFollowUpBlockLine(forReport: b15A) == "오늘은 더 이어 쓸 수 없어요. 내일 다시 써 주세요.")
        #expect(!store.feedbackFollowUpComposerShown(forReport: b15A))
        #expect(store.feedbackFollowUpDraft(forReport: b15A) == "더 있어요")

        // 다시 켜진 이력으로 → off 응답이면 스위치 꺼짐 · 칸이 숨는다(글 남김).
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, b15Threads(on: true))
        await store.performLoadFeedback()
        #expect(store.feedbackFollowUpComposerShown(forReport: b15A))
        await store.performSendFeedbackFollowUp(reportID: b15A)
        #expect(store.feedbackThreadBook?.followUpOn == false)
        #expect(!store.feedbackFollowUpFooterShown(forReport: b15A))
        #expect(store.feedbackThreadShown(forReport: b15A) == nil, "꺼지면 운영자 줄만인 제보는 지금 행으로")
        #expect(store.feedbackFollowUpDraft(forReport: b15A) == "더 있어요")

        // 되돌린 서버(404) — 이력을 버린다(지금 화면). 막이는 마지막 답을 되풀이하므로 새로 심는다.
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, b15ListPath, b15List)
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, status: 404, ServerThreeStub.missingFunction)
        await store.performLoadFeedback()
        #expect(store.feedbackThreadBook == nil)
        #expect(store.feedbackThreadShown(forReport: b15B) == nil)
    }

    @Test("망 실패는 서 있던 이력을 둔다 · 늦게 온 옛 이력이 새 이력을 덮지 않는다 · 로그아웃은 전부 비운다")
    func staleAndResetRules() async throws {
        let host = "b15-mac-stale.test"
        let store = b15Store(host)
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, b15Threads(on: true))
        await store.performLoadFeedback()
        #expect(store.feedbackThreadBook?.followUpOn == true)
        // 500 — 서 있던 이력을 둔다(막이는 마지막 답을 되풀이하므로 새로 심는다).
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, b15ListPath, b15List)
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, status: 500, #"{"message":"boom"}"#)
        await store.performLoadFeedback()
        #expect(b15ThreadRequests(host).count == 1, "500 을 실제로 받았다")
        #expect(store.feedbackThreadBook?.followUpOn == true, "일시 실패에 내 줄이 사라지면 안 된다")

        // 늦게 온 옛 이력: 먼저 나간 받기(꺼짐 · 0.4초 늦음)가 나중 받기(켜짐)보다 늦게 와도 덮지 않는다.
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, delay: 0.4, b15Threads(on: false))
        ServerThreeStub.reply(host, FeedbackThreadWire.threadsPath, b15Threads(on: true, aCanFollowUp: false, aBlock: "closed"))
        let generation = store.sessionGeneration
        let mine = store.myFeedback
        let old = Task { @MainActor in await store.performLoadFeedbackThreads(for: mine, generation: generation) }
        for _ in 0..<200 where b15ThreadRequests(host).isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        await store.performLoadFeedbackThreads(for: mine, generation: generation)
        await old.value
        #expect(store.feedbackThreadBook?.followUpOn == true, "늦게 온 옛 이력(꺼짐)이 새 이력을 덮었다")
        #expect(store.feedbackFollowUpBlockLine(forReport: b15A) == "처리가 끝난 제보예요. 새 제보로 보내 주세요.")

        store.toggleFeedbackThreadExpansion(b15B)
        store.setFeedbackFollowUpDraft("남은 글", forReport: b15A)
        store.feedbackFollowUpNotices[b15A.lowercased()] = "안내"
        store.clearPersistedSession()
        #expect(store.feedbackThreadBook == nil)
        #expect(store.feedbackThreadExpandedID == nil)
        #expect(store.feedbackFollowUpDrafts.isEmpty)
        #expect(store.feedbackFollowUpNotices.isEmpty)
        #expect(store.feedbackFollowUpSendingID == nil)
    }

    @Test("내 제보가 없으면 부르지 않는다 · 높이 추정은 이력이 없으면 지금과 같다")
    func noCallWithoutMineAndHeightUnchanged() async throws {
        let host = "b15-mac-empty.test"
        let store = b15Store(host)
        ServerThreeStub.reset(host)
        ServerThreeStub.reply(host, b15ListPath, "[]")
        await store.performLoadFeedback()
        #expect(b15ThreadRequests(host).isEmpty)

        let report = FeedbackReport(
            id: b15A, userID: b15Me, kind: .bug, body: "샘플", status: .open, adminNote: "답장", adminNoteAt: nil,
            appVersion: nil, osVersion: nil, createdAt: b15Now, updatedAt: b15Now, authorName: "나야", authorAvatarURL: nil
        )
        #expect(FeedbackPanelLayout.threadRowExtra(reply: report.reply, thread: nil, expanded: true, footerHeight: 140) == 0)
        let thread = FeedbackThread(reportID: b15A, reportStatus: .open, canFollowUp: true, block: nil, reopens: false, lines: [
            FeedbackLine(id: 1, from: .admin, body: "답장", createdAt: nil)
        ])
        #expect(FeedbackPanelLayout.threadRowExtra(reply: report.reply, thread: thread, expanded: false, footerHeight: 0) == 0,
                "운영자 줄 하나만 접힌 행은 지금 답장 판과 같은 높이")
        #expect(FeedbackPanelLayout.threadRowExtra(reply: report.reply, thread: thread, expanded: true,
                                                   footerHeight: FeedbackPanelLayout.followUpComposerHeight) > 100)
    }

    @Test("소스 계약: 이력 받기는 목록 받기 한 곳에서만 · 줄 · 초안을 로그로 흘리지 않는다")
    func sourceContract() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let feedback = try String(contentsOf: root.appendingPathComponent("Sources/check/WorkTimerStoreFeedback.swift"), encoding: .utf8)
        #expect(feedback.components(separatedBy: "performLoadFeedbackThreads(").count - 1 == 1)
        let thread = try String(contentsOf: root.appendingPathComponent("Sources/check/WorkTimerStoreFeedbackThread.swift"), encoding: .utf8)
        for banned in ["print(", "Logger(", "NSLog(", "os_log("] {
            #expect(!thread.contains(banned), "이어 쓴 글이 \(banned) 로 샐 수 있다")
        }
    }
}
