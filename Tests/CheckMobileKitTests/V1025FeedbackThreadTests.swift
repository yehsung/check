@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · B15 제보 답장을 주고받는 이력 — 대표 #d_M2r92tNfmYOb · 운영 #d_Kt39EhArfGP3(이어 쓰기 스위치 꺼짐)〕 아이폰 몫(스토어 · 부르기).
/// 정본 `.claude/feature-survey-1206/android/android-v14-b15-done.md`(안드로이드 `B15FeedbackThreadStoreTest` 를 옮김) · 계약 앱 몫.
/// 와이어 · 판정 · 반영 표 · 글은 공용(`FeedbackThreadWireTests` — 맥 5688f0a3)이 잰다. 줄 · 칸 화면은 새 디자인 0단계 뒤.
@MainActor
@Suite("1.0.25 B15 — 제보 답장 주고받은 이력: 꺼짐이면 지금 그대로 · 되돌린 서버 · 이어 쓰기", .serialized)
struct V1025FeedbackThreadTests {
    nonisolated static let a = "0F8FAD5B-D9CB-469F-A165-70867728950E"
    nonisolated static let b = "7c9e6679-7425-40de-944b-e07fc1f90ae7"
    nonisolated static var aKey: String { a.lowercased() }

    nonisolated static let list = MobileStubResponse.json(#"""
    [{"id":"\#(a)","user_id":"\#(RankMeFixture.userID)","kind":"bug","body":"글","status":"done","admin_note":"고쳤어요","admin_note_at":"2026-09-17T02:00:00Z","created_at":"2026-09-17T01:00:00Z"},
     {"id":"\#(b)","user_id":"\#(RankMeFixture.userID)","kind":"idea","body":"생각","status":"open","created_at":"2026-09-16T01:00:00Z"},
     {"id":"99999999-0000-4000-8000-000000000000","user_id":"u-someone-else","kind":"bug","body":"남","status":"open","created_at":"2026-09-16T01:00:00Z"}]
    """#)

    nonisolated static func threads(on: Bool, canFollowUp: Bool = true, block: String? = nil, reopens: Bool = false,
                                    lines: [String] = [adminLine], bodyMax: Int = 1000) -> MobileStubResponse {
        let blockField = block.map { #""\#($0)""# } ?? "null"
        return .json(#"""
        {"status":"ok","followup_on":\#(on),"body_max":\#(bodyMax),"threads":[
         {"report_id":"\#(a)","report_status":"done","can_follow_up":\#(canFollowUp),"block":\#(blockField),"reopens":\#(reopens),"lines":[\#(lines.joined(separator: ","))]},
         {"report_id":"\#(b)","report_status":"open","can_follow_up":false,"block":"wait_reply","reopens":false,"lines":[]}]}
        """#)
    }
    nonisolated static let adminLine = #"{"line_id":1,"from":"admin","body":"고쳤어요","created_at":"2026-09-17T02:00:00Z"}"#
    nonisolated static let myLine = #"{"line_id":2,"from":"reporter","body":"아직 그래요","created_at":"2026-09-17T03:00:00Z"}"#

    /// 이름별 응답 상자(시험 도중 바꾼다).
    private static func harness(_ label: String, _ table: BaseLockedBox<[String: MobileStubResponse]>) async -> RankMeHarness {
        await RankMeHarness(label: label) { request in
            guard let name = request.rpcName else { return nil }
            return table.get()[name]
        }
    }

    private static func loaded(_ label: String, threads: MobileStubResponse?) async -> (RankMeHarness, BaseLockedBox<[String: MobileStubResponse]>) {
        var table: [String: MobileStubResponse] = ["feedback_list": list]
        if let threads { table["feedback_threads"] = threads }
        let box = BaseLockedBox(table)
        let h = await harness(label, box)
        await h.me.loadFeedback()
        await h.quiesceMe()
        return (h, box)
    }

    private static func body(_ request: MobileStubRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(request.bodyText.utf8))) as? [String: Any] ?? [:]
    }

    // MARK: 부르기 · 꺼짐

    @Test("목록 뒤 한 번 — 내 제보만 · 목록 차례 · 소문자 id / 목록이 비면 안 부름 / 다시 받으면 다시 한 번")
    func loadsOnceAfterList() async throws {
        let (h, box) = await Self.loaded("b15-once", threads: Self.threads(on: false))
        defer { h.tearDown() }
        #expect(h.requests(rpc: "feedback_threads").count == 1)
        let ids = Self.body(try #require(h.requests(rpc: "feedback_threads").first))["p_report_ids"] as? [String]
        #expect(ids == h.me.feedbackList.map { $0.id.lowercased() }, "목록(화면) 차례가 아니다: \(String(describing: ids))")
        #expect(ids == [Self.b, Self.aKey], "내 제보만 · 소문자가 아니다(미해결이 먼저인 화면 차례): \(String(describing: ids))")
        await h.me.loadFeedback()
        await h.quiesceMe()
        #expect(h.requests(rpc: "feedback_threads").count == 2, "목록을 다시 받았는데 이력을 다시 안 받았다")

        box.mutate { $0["feedback_list"] = .json("[]") }
        let before = h.requests(rpc: "feedback_threads").count
        await h.me.loadFeedback()
        await h.quiesceMe()
        #expect(h.requests(rpc: "feedback_threads").count == before, "빈 목록인데 이력을 불렀다")
    }

    @Test("꺼짐 — 이어 쓴 줄 없는 제보는 지금처럼(줄 목록 없음 · 칸 · 까닭 · 아래 자리 없음) / 켰다 끈 뒤 내 줄이 있는 제보는 줄 그대로(칸은 없음)")
    func switchedOffLooksLikeToday() async {
        let (h, _) = await Self.loaded("b15-off", threads: Self.threads(on: false, canFollowUp: false, block: "off"))
        defer { h.tearDown() }
        let me = h.me
        #expect(me.feedbackThreads != nil, "전제: 이력을 받았다")
        for id in [Self.a, Self.b] {
            #expect(me.shownFeedbackThread(id) == nil && !me.isFollowUpComposerShown(id) && me.followUpBlockLine(id) == nil && !me.hasFollowUpFooter(id),
                    "꺼짐인데 지금 화면과 다르다: \(id)")
            #expect(!me.canSendFollowUp(id))
        }
        // 서버가 꺼짐인데 '쓸 수 있음'을 실어 보내도(어긋난 답) 칸은 스위치가 막는다.
        let (odd, _) = await Self.loaded("b15-off-odd", threads: Self.threads(on: false, canFollowUp: true, block: nil))
        defer { odd.tearDown() }
        odd.me.setFollowUpDraft(Self.a, "글")
        #expect(!odd.me.isFollowUpComposerShown(Self.a) && !odd.me.hasFollowUpFooter(Self.a) && !odd.me.canSendFollowUp(Self.a),
                "스위치가 꺼졌는데 칸이 섰다")
        let (mine, _) = await Self.loaded("b15-off-mine", threads: Self.threads(on: false, canFollowUp: false, block: "off", lines: [Self.adminLine, Self.myLine]))
        defer { mine.tearDown() }
        #expect(mine.me.shownFeedbackThread(Self.a)?.lines.map(\.id) == [1, 2], "켰다 끈 뒤 내가 이어 쓴 줄이 사라졌다")
        #expect(!mine.me.isFollowUpComposerShown(Self.a) && mine.me.followUpBlockLine(Self.a) == nil)
    }

    @Test("되돌린 서버(404) → 이력 버림 · 지금처럼 / 받은 뒤 망 · 5xx 실패는 서 있던 이력 유지 / unauthorized 는 안 바꿈")
    func failures() async {
        let (h, box) = await Self.loaded("b15-fail", threads: Self.threads(on: true))
        defer { h.tearDown() }
        #expect(h.me.feedbackThreads != nil)
        for keep in [MobileStubResponse.json(#"{"message":"boom"}"#, status: 500), .networkFailure(), .json(#"{"status":"unauthorized"}"#)] {
            box.mutate { $0["feedback_threads"] = keep }
            await h.me.loadFeedback()
            await h.quiesceMe()
            #expect(h.me.feedbackThreads != nil && h.me.isFollowUpComposerShown(Self.a), "실패에 서 있던 이력을 버렸다")
        }
        box.mutate { $0["feedback_threads"] = .missingFunction("feedback_threads") }
        await h.me.loadFeedback()
        await h.quiesceMe()
        #expect(h.me.feedbackThreads == nil && h.me.shownFeedbackThread(Self.a) == nil, "되돌린 서버인데 이력이 남았다")
    }

    @Test("늦은 옛 이력 — 먼저 나간 받기가 나중에 와도 새 이력을 덮지 않는다")
    func lateOldThreadsDoNotOverwriteNewer() async {
        let (h, box) = await Self.loaded("b15-late", threads: Self.threads(on: false))
        defer { h.tearDown() }
        let reports = h.me.feedbackList
        let generation = h.model.context.generation
        box.mutate { $0["feedback_threads"] = .json(#"{"status":"ok","followup_on":false,"threads":[]}"#, delay: 0.5) }
        let old = Task { await h.me.loadFeedbackThreads(for: reports, generation: generation) }
        _ = await baseWaitUntil { h.requests(rpc: "feedback_threads").count == 2 }
        box.mutate { $0["feedback_threads"] = Self.threads(on: true) }
        await h.me.loadFeedbackThreads(for: reports, generation: generation)
        await old.value
        #expect(h.me.feedbackThreads?.followUpOn == true && h.me.isFollowUpComposerShown(Self.a), "늦게 온 옛 이력이 새 이력을 덮었다")
    }

    @Test("보내기 전에 떠난 이력 받기가 보낸 뒤에 와도 방금 붙인 내 줄을 지우지 않는다")
    func lateReadAfterSendKeepsMyLine() async {
        let (h, box) = await Self.loaded("b15-late-send", threads: Self.threads(on: true))
        defer { h.tearDown() }
        let reports = h.me.feedbackList
        let generation = h.model.context.generation
        box.mutate { $0["feedback_threads"] = Self.threads(on: true).withDelay(0.5) }
        let old = Task { await h.me.loadFeedbackThreads(for: reports, generation: generation) }
        _ = await baseWaitUntil { h.requests(rpc: "feedback_threads").count == 2 }
        box.mutate { $0["feedback_follow_up"] = .json(#"{"status":"ok","reopened":false,"line":\#(Self.myLine)}"#) }
        h.me.setFollowUpDraft(Self.a, "아직 그래요")
        await h.me.sendFeedbackFollowUp(Self.a)
        await old.value
        #expect(h.me.feedbackThreads?.thread(for: Self.a)?.lines.map(\.id) == [1, 2], "늦게 온 옛 이력이 방금 붙인 줄을 지웠다")
    }

    // MARK: 이어 쓰기

    @Test("켜짐 · 보내기 — 걷은 글 · 소문자 id 본문 · 줄 붙음 · 보낸 글만 비움 · 같은 line_id 는 안 붙임 · 다시 열림이면 목록 칩도 미해결 · 배지 그대로")
    func sendAppendsAndReopens() async throws {
        let (h, box) = await Self.loaded("b15-send", threads: Self.threads(on: true, reopens: true))
        defer { h.tearDown() }
        let me = h.me
        #expect(me.isFollowUpComposerShown(Self.a) && !me.canSendFollowUp(Self.a), "빈 칸인데 보낼 수 있다")
        me.setFollowUpDraft(Self.a, "  아직 그래요\n")
        #expect(me.canSendFollowUp(Self.a) && me.followUpDraft(Self.aKey) == "  아직 그래요\n", "초안 열쇠가 소문자 id 가 아니다")
        let latestBefore = me.feedbackReplyLatestAt
        box.mutate { $0["feedback_follow_up"] = .json(#"{"status":"ok","duplicate":false,"reopened":true,"report_status":"open","line":\#(Self.myLine)}"#) }
        await me.sendFeedbackFollowUp(Self.a)
        let body = Self.body(try #require(h.requests(rpc: "feedback_follow_up").first))
        #expect(body["p_report_id"] as? String == Self.aKey && body["p_body"] as? String == "아직 그래요", "\(body)")
        #expect(me.feedbackThreads?.thread(for: Self.a)?.lines.map(\.id) == [1, 2])
        #expect(me.followUpDraft(Self.a).isEmpty, "보낸 글을 비우지 않았다")
        #expect(me.feedbackList.first { $0.id == Self.a }?.status == .open, "다시 열렸는데 목록 칩이 그대로다")
        #expect(me.feedbackThreads?.thread(for: Self.a)?.reopens == false)
        #expect(me.feedbackReplyLatestAt == latestBefore && me.feedbackFollowUpSending == nil)

        box.mutate { $0["feedback_follow_up"] = .json(#"{"status":"ok","duplicate":true,"reopened":false,"line":\#(Self.myLine)}"#) }
        me.setFollowUpDraft(Self.a, "아직 그래요")
        await me.sendFeedbackFollowUp(Self.a)
        #expect(me.feedbackThreads?.thread(for: Self.a)?.lines.map(\.id) == [1, 2], "같은 line_id 를 또 붙였다")
    }

    @Test("보내는 동안 더 쓴 글은 남긴다 · 보내는 중엔 또 못 보냄 · 줄 없는 ok 면 목록 · 이력을 다시 받는다")
    func draftTypedWhileSendingStays() async {
        let (h, box) = await Self.loaded("b15-typing", threads: Self.threads(on: true))
        defer { h.tearDown() }
        let me = h.me
        me.setFollowUpDraft(Self.a, "첫 글")
        box.mutate { $0["feedback_follow_up"] = .json(#"{"status":"ok","reopened":false,"line":\#(Self.myLine)}"#, delay: 0.3) }
        let sending = Task { await me.sendFeedbackFollowUp(Self.a) }
        _ = await baseWaitUntil { me.feedbackFollowUpSending != nil }
        #expect(!me.canSendFollowUp(Self.a), "보내는 중인데 또 보낼 수 있다")
        me.setFollowUpDraft(Self.a, "첫 글 그리고 더")
        await sending.value
        #expect(me.followUpDraft(Self.a) == "첫 글 그리고 더", "보내는 동안 더 쓴 글을 지웠다")
        #expect(h.requests(rpc: "feedback_follow_up").count == 1)

        let lists = h.requests(rpc: "feedback_list").count
        box.mutate { $0["feedback_follow_up"] = .json(#"{"status":"ok","reopened":false}"#) }
        await me.sendFeedbackFollowUp(Self.a)
        await h.quiesceMe()
        #expect(h.requests(rpc: "feedback_list").count == lists + 1, "줄 없는 ok 인데 다시 받지 않았다")
    }

    @Test("거절 · 실패 — 글은 그대로 · too_long · empty · 실패 글 · off 면 칸이 숨음 · 막힘 낱말이면 까닭 한 줄 · 404 면 지금처럼")
    func refusalsKeepDraft() async {
        let (h, box) = await Self.loaded("b15-refuse", threads: Self.threads(on: true))
        defer { h.tearDown() }
        let me = h.me
        let cases: [(MobileStubResponse, String)] = [
            (.json(#"{"status":"invalid","reason":"too_long","max":800}"#), "800자까지 쓸 수 있어요."),
            (.json(#"{"status":"invalid","reason":"empty"}"#), "이어 쓸 말을 적어 주세요."),
            (.json(#"{"status":"invalid","reason":"weird"}"#), "이어 쓴 글을 보내지 못했어요. 잠시 뒤 다시 보내 주세요."),
            (.json(#"{"status":"unauthorized"}"#), "이어 쓴 글을 보내지 못했어요. 잠시 뒤 다시 보내 주세요."),
            (.networkFailure(), "이어 쓴 글을 보내지 못했어요. 잠시 뒤 다시 보내 주세요."),
            (.json(#"{"message":"boom"}"#, status: 500), "이어 쓴 글을 보내지 못했어요. 잠시 뒤 다시 보내 주세요."),
        ]
        for (response, text) in cases {
            box.mutate { $0["feedback_follow_up"] = response }
            me.setFollowUpDraft(Self.a, "남을 글")
            await me.sendFeedbackFollowUp(Self.a)
            #expect(me.followUpNotice(Self.a) == text, "\(text)")
            #expect(me.followUpDraft(Self.a) == "남을 글", "거절인데 글을 지웠다")
            #expect(me.isFollowUpComposerShown(Self.a))
        }
        me.setFollowUpDraft(Self.a, "남을 글 2")
        #expect(me.followUpNotice(Self.a) == nil, "글을 고쳤는데 안내가 남았다")

        box.mutate { $0["feedback_follow_up"] = .json(#"{"status":"wait_reply"}"#) }
        await me.sendFeedbackFollowUp(Self.a)
        #expect(!me.isFollowUpComposerShown(Self.a) && me.followUpBlockLine(Self.a) == "운영자 답을 기다리는 중이에요. 답이 오면 다시 쓸 수 있어요.")
        #expect(me.followUpDraft(Self.a) == "남을 글 2")

        let (off, offBox) = await Self.loaded("b15-off-reply", threads: Self.threads(on: true))
        defer { off.tearDown() }
        offBox.mutate { $0["feedback_follow_up"] = .json(#"{"status":"off"}"#) }
        off.me.setFollowUpDraft(Self.a, "글")
        await off.me.sendFeedbackFollowUp(Self.a)
        #expect(off.me.feedbackThreads?.followUpOn == false && !off.me.hasFollowUpFooter(Self.a) && off.me.shownFeedbackThread(Self.a) == nil,
                "off 인데 지금 화면으로 돌아가지 않았다")
        #expect(off.me.followUpDraft(Self.a) == "글")

        let (gone, goneBox) = await Self.loaded("b15-gone", threads: Self.threads(on: true))
        defer { gone.tearDown() }
        goneBox.mutate { $0["feedback_follow_up"] = .missingFunction("feedback_follow_up") }
        gone.me.setFollowUpDraft(Self.a, "글")
        await gone.me.sendFeedbackFollowUp(Self.a)
        #expect(gone.me.feedbackThreads == nil && gone.me.followUpDraft(Self.a) == "글")
    }

    @Test("글자 셈은 코드포인트 · 상한 넘으면 못 보냄 · 칸이 안 보이면 못 보냄(꺼짐 · 막힘)")
    func canSendRules() async {
        let (h, _) = await Self.loaded("b15-count", threads: Self.threads(on: true, bodyMax: 3))
        defer { h.tearDown() }
        let me = h.me
        me.setFollowUpDraft(Self.a, "👍👍👍")
        #expect(me.canSendFollowUp(Self.a) && me.followUpBodyMax == 3, "이모지 셋 = 3자인데 못 보낸다")
        me.setFollowUpDraft(Self.a, "👍👍👍👍")
        #expect(!me.canSendFollowUp(Self.a))
        me.setFollowUpDraft(Self.b, "글")
        #expect(!me.canSendFollowUp(Self.b) && me.followUpBlockLine(Self.b) != nil, "막힌 제보인데 보낼 수 있다")
    }

    @Test("로그아웃 — 이력 · 초안 · 안내 · 보내는 중을 비운다")
    func signOutClears() async {
        let (h, _) = await Self.loaded("b15-signout", threads: Self.threads(on: true))
        defer { h.tearDown() }
        h.me.setFollowUpDraft(Self.a, "글")
        await h.model.session.signOut()
        _ = await baseWaitUntil { h.me.feedbackThreads == nil }
        #expect(h.me.feedbackThreads == nil && h.me.feedbackFollowUpDrafts.isEmpty && h.me.feedbackFollowUpNotices.isEmpty
                && h.me.feedbackFollowUpSending == nil)
    }
}

private extension MobileStubResponse {
    func withDelay(_ seconds: TimeInterval) -> MobileStubResponse {
        var next = self
        next.delay = seconds
        return next
    }
}
