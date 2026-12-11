import CheckCore
import Foundation

// 〔1.0.25 · B15 · 대표 #d_M2r92tNfmYOb '지금 하기' · 운영 #d_Kt39EhArfGP3(12-08 07:39 — 이어 쓰기 스위치 꺼짐)〕 제보 답장을 주고받는 이력.
// 정본: 안드로이드 판 14 `MeStoreFeedbackThreads.kt`(85237107 · 61fe91b2 — `.claude/feature-survey-1206/android/android-v14-b15-done.md` 1~4절),
// 계약 `server/B15-feedback-reply-thread-contract.md`. 와이어 · 판정 · 반영 표 · 글은 공용(`FeedbackThreadWire` · `FeedbackThreadRules` · `FeedbackThreadText` — 맥 5688f0a3).
//  ① 새 자동 호출은 하나: `feedback_list` 가 비어 있지 않을 때 `feedback_threads` 한 번(캡처 `feedback_shots` 와 같은 자리 · 같은 꼴).
//  ② 이어 쓰기 스위치가 꺼져 있으면 화면은 지금과 같다 — 이어 쓴 글이 없는 제보는 답장 한 줄(`admin_note`) · 입력 칸 없음.
//  ③ 되돌린 서버(404 · PGRST202)면 이력을 버린다 → 지금처럼. 다른 실패는 서 있던 이력을 둔다(내 글이 잠깐 사라지지 않게).
//  ④ 보내기 실패면 글을 그대로 둔다. 성공이면 서버가 준 줄을 붙이고(같은 line_id 면 안 붙임) **보낸 글만** 비운다.
//  ⑤ 다시 열림(reopened)이면 목록의 상태 칩도 '미해결'로. 이어 쓰기는 푸시 · 답장 배지 · '새 답장' 점을 움직이지 않는다.
// 이어 쓴 글은 사용자가 쓴 글이다 — 로그 · print 금지. 화면(줄 · 칸 · 까닭 줄)은 새 디자인 0단계 뒤에 붙인다.

extension MeStore {
    // MARK: 파생값

    /// 이 제보를 줄 목록으로 그릴 이력(nil 이면 지금처럼 답장 한 줄).
    package func shownFeedbackThread(_ reportID: String) -> FeedbackThread? {
        FeedbackThreadRules.shownThread(feedbackThreads, reportID: reportID)
    }

    /// 이 제보에 이어 쓰기 칸을 보이는가.
    package func isFollowUpComposerShown(_ reportID: String) -> Bool {
        FeedbackThreadRules.composerShown(feedbackThreads, reportID: reportID)
    }

    /// 칸 대신 보일 한 줄(스위치가 켜졌는데 못 쓸 때).
    package func followUpBlockLine(_ reportID: String) -> String? {
        FeedbackThreadRules.blockLine(feedbackThreads, reportID: reportID)
    }

    /// 펼친 줄 아래 이어 쓰기 자리가 있나(꺼짐이면 없다 — 지금 화면과 같은 틈).
    package func hasFollowUpFooter(_ reportID: String) -> Bool {
        FeedbackThreadRules.hasFollowUpFooter(feedbackThreads, reportID: reportID)
    }

    package func followUpDraft(_ reportID: String) -> String { feedbackFollowUpDrafts[FeedbackThreadWire.reportKey(reportID)] ?? "" }

    package func followUpNotice(_ reportID: String) -> String? { feedbackFollowUpNotices[FeedbackThreadWire.reportKey(reportID)] }

    /// 이어 쓰기 글자 상한(서버 `body_max`).
    package var followUpBodyMax: Int { feedbackThreads?.bodyMax ?? FeedbackThreadWire.defaultBodyMax }

    /// 지금 [이어 쓰기]를 누를 수 있는가.
    package func canSendFollowUp(_ reportID: String) -> Bool {
        context.session.isSignedIn && FeedbackThreadRules.canSend(feedbackThreads, reportID: reportID, draft: followUpDraft(reportID),
                                                                  sending: feedbackFollowUpSending != nil)
    }

    package func setFollowUpDraft(_ reportID: String, _ text: String) {
        let key = FeedbackThreadWire.reportKey(reportID)
        if text.isEmpty { feedbackFollowUpDrafts[key] = nil } else { feedbackFollowUpDrafts[key] = text }
        if feedbackFollowUpNotices[key] != nil { feedbackFollowUpNotices[key] = nil }
    }

    // MARK: 읽기

    /// 목록이 비어 있지 않으면 **한 번에** 이력을 받는다(①). 되돌린 서버면 버리고(③) 다른 실패는 조용히 둔다.
    func loadFeedbackThreads(for reports: [FeedbackReport], generation: Int) async {
        guard context.session.isSignedIn, !reports.isEmpty else { return }
        let ids = reports.map { FeedbackThreadWire.reportKey($0.id) }
        let service = context.service
        // 목록을 잇달아 다시 받을 때 늦게 온 옛 응답이 새 이력을 덮지 않게.
        let serial = nextSerial("feedbackThreads")
        do {
            let fetched = try await context.withMobileSessionRetry { session in
                try await service.fetchFeedbackThreads(accessToken: session.accessToken, reportIDs: ids)
            }
            guard generation == context.generation, isCurrent("feedbackThreads", serial) else { return }
            if case .loaded(var book) = fetched {
                #if DEBUG
                if context.isDemo { book = MeDemoFeedbackThread.adjust(book) }
                #endif
                if feedbackThreads != book { feedbackThreads = book }
            }
        } catch {
            guard generation == context.generation, isCurrent("feedbackThreads", serial) else { return }
            if AuthErrorRules.classify(error) == .cancelled { return }
            if MobileDeviceRPC.isMissingFunction(error) { feedbackThreads = nil }
        }
    }

    // MARK: 이어 쓰기

    package func sendFeedbackFollowUp(_ reportID: String) async {
        guard canSendFollowUp(reportID) else { return }
        let key = FeedbackThreadWire.reportKey(reportID)
        let draft = followUpDraft(key)
        let body = FeedbackThreadRules.trimmed(draft)
        let generation = context.generation
        let service = context.service
        feedbackFollowUpSending = key
        feedbackFollowUpNotices[key] = nil
        defer { if generation == context.generation { feedbackFollowUpSending = nil } }
        let outcome: FeedbackFollowUpOutcome
        do {
            outcome = try await context.withMobileSessionRetry { session in
                try await service.sendFeedbackFollowUp(accessToken: session.accessToken, reportID: key, body: body)
            }
        } catch {
            guard generation == context.generation else { return }
            if AuthErrorRules.classify(error) == .cancelled { return }
            if MobileDeviceRPC.isMissingFunction(error) {
                // 되돌린 서버 — 칸을 숨기고 지금처럼(글은 남긴다).
                feedbackThreads = nil
            } else {
                feedbackFollowUpNotices[key] = FeedbackThreadText.sendFailed
            }
            return
        }
        guard generation == context.generation else { return }
        let effect = FeedbackThreadRules.applying(outcome, to: feedbackThreads, reportID: key, sentBody: body, draftNow: followUpDraft(key))
        if case .sent = outcome {
            // 보내기 전에 떠난 이력 받기가 늦게 와 방금 붙인 줄을 지우지 않게 — 그 응답을 낡은 것으로 만든다.
            _ = nextSerial("feedbackThreads")
        }
        if feedbackThreads != effect.book { feedbackThreads = effect.book }
        // 보낸 글만 비운다 — 보내는 동안 더 쓴 글은 남긴다.
        if effect.clearsDraft { feedbackFollowUpDrafts[key] = nil }
        if let notice = effect.notice { feedbackFollowUpNotices[key] = notice }
        if let reopened = effect.reopenedStatus {
            feedbackList = feedbackList.map { report in
                guard FeedbackThreadWire.reportKey(report.id) == key else { return report }
                var next = report
                next.status = reopened
                return next
            }
        }
        // 줄을 못 읽었다(앞으로를 위한 방어) — 목록 · 이력을 다시 받는다.
        if effect.reloads { launch { [weak self] in await self?.loadFeedback() } }
    }
}
