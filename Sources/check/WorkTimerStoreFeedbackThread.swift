import Foundation
import CheckCore

// MARK: - 제보 답장을 주고받는 이력(B15 12-08 · 맥 0.4.6)
//
// 정본: 서버 계약 `.claude/feature-survey-1206/server/B15-feedback-reply-thread-contract.md` · 안드로이드 판 14
// `android-v14-b15-done.md`. 판정 · 글은 공용 `FeedbackThreadRules` · `FeedbackThreadText`(CheckCore — 아이폰과 같은 표)다.
// 이 파일은 맥 스토어가 그 표를 부르는 자리뿐이다.
//
// ── 한 줄 ──
// 이어 쓰기 스위치가 꺼져 있는 동안 '내가 보낸 제보'는 **지금과 한 점도 다르지 않다**(답장 한 줄 · 펼침 없음).
// 켜지면 그 제보의 답장 자리에 주고받은 줄이 서고, 눌러 펼치면 모든 줄과 [이어 쓰기] 칸(또는 못 쓰는 까닭)이 선다.
//
// ── 지키는 것 ──
// ① 새 자동 호출은 **하나**: 목록(내 제보)이 비어 있지 않으면 `feedback_threads` 한 번(캡처 `feedback_shots` 바로 뒤).
// ② 늦게 온 옛 응답이 새 이력을 덮지 않는다(차례 번호 — 이어 쓰기 성공 직후에도 올린다).
// ③ 404 · PGRST202(되돌린 서버) → 이력을 버린다(지금 화면). 그 밖의 실패 → 서 있던 이력을 둔다(내 글이 잠깐 사라지지 않게).
// ④ 줄 · 초안은 사람이 쓴 글이다 — 어디에도 로그로 흘리지 마라.

extension WorkTimerStore {
    // MARK: 파생값(뷰가 읽는 것)

    /// 그 제보를 줄 목록으로 그리나(nil = 지금처럼 답장 한 줄).
    func feedbackThreadShown(forReport id: String) -> FeedbackThread? {
        FeedbackThreadRules.shownThread(feedbackThreadBook, reportID: id)
    }

    /// 펼친 줄 아래 [이어 쓰기] 칸을 세우나.
    func feedbackFollowUpComposerShown(forReport id: String) -> Bool {
        FeedbackThreadRules.composerShown(feedbackThreadBook, reportID: id)
    }

    /// 못 쓰는 까닭 한 줄(스위치 켜짐 · 못 쓸 때만).
    func feedbackFollowUpBlockLine(forReport id: String) -> String? {
        FeedbackThreadRules.blockLine(feedbackThreadBook, reportID: id)
    }

    /// 펼친 줄 아래 이어 쓰기 자리가 있나(꺼짐이면 없다 — 그래서 지금 화면과 같다).
    func feedbackFollowUpFooterShown(forReport id: String) -> Bool {
        FeedbackThreadRules.hasFollowUpFooter(feedbackThreadBook, reportID: id)
    }

    /// 그 제보의 이력을 펼쳤나. 줄 목록이 서 있지 않으면 펼친 것이 아니다.
    func isFeedbackThreadExpanded(_ id: String) -> Bool {
        feedbackThreadExpandedID == FeedbackThreadWire.reportKey(id) && feedbackThreadShown(forReport: id) != nil
    }

    func feedbackFollowUpDraft(forReport id: String) -> String {
        feedbackFollowUpDrafts[FeedbackThreadWire.reportKey(id)] ?? ""
    }

    func setFeedbackFollowUpDraft(_ text: String, forReport id: String) {
        let key = FeedbackThreadWire.reportKey(id)
        guard (feedbackFollowUpDrafts[key] ?? "") != text else { return }
        feedbackFollowUpDrafts[key] = text.isEmpty ? nil : text
    }

    func feedbackFollowUpNotice(forReport id: String) -> String? {
        feedbackFollowUpNotices[FeedbackThreadWire.reportKey(id)]
    }

    /// 그 제보에서 [이어 쓰기]를 지금 보내나(라벨이 "보내는 중…").
    func isSendingFeedbackFollowUp(forReport id: String) -> Bool {
        feedbackFollowUpSendingID == FeedbackThreadWire.reportKey(id)
    }

    /// [이어 쓰기]를 누를 수 있나 — 로그인 · 칸이 보임 · 걷은 글 1~`body_max` 코드포인트 · 다른 이어 쓰기가 떠 있지 않음.
    func canSendFeedbackFollowUp(forReport id: String) -> Bool {
        guard session != nil else { return false }
        return FeedbackThreadRules.canSend(
            feedbackThreadBook, reportID: id, draft: feedbackFollowUpDraft(forReport: id),
            sending: feedbackFollowUpSendingID != nil
        )
    }

    // MARK: 펼치기

    /// '내가 보낸 제보' 한 줄을 펼치거나 접는다(한 번에 하나). 줄 목록이 서지 않은 제보는 아무 일도 없다 — 꺼짐이면 지금처럼 펼침이 없다.
    func toggleFeedbackThreadExpansion(_ id: String) {
        guard feedbackThreadShown(forReport: id) != nil else { return }
        let key = FeedbackThreadWire.reportKey(id)
        feedbackThreadExpandedID = feedbackThreadExpandedID == key ? nil : key
    }

    // MARK: 받기

    /// 목록 뒤 한 번. 내 제보가 없으면 부르지 않는다(이력도 그대로).
    func performLoadFeedbackThreads(for reports: [FeedbackReport], generation: Int) async {
        guard session != nil, !reports.isEmpty else { return }
        feedbackThreadsSerial += 1
        let serial = feedbackThreadsSerial
        let ids = reports.map { FeedbackThreadWire.reportKey($0.id) }
        do {
            let fetch = try await withSessionRetry { activeSession in
                try await service.fetchFeedbackThreads(accessToken: activeSession.accessToken, reportIDs: ids)
            }
            guard generation == sessionGeneration, serial == feedbackThreadsSerial else { return }
            // unauthorized · invalid · 모르는 status 는 이력을 바꾸지 않는다.
            if case let .loaded(book) = fetch, feedbackThreadBook != book { feedbackThreadBook = book }
        } catch {
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration, serial == feedbackThreadsSerial else { return }
            if ServerCapability.isMissingFunction(error), feedbackThreadBook != nil { feedbackThreadBook = nil }
        }
    }

    // MARK: 이어 쓰기

    /// [이어 쓰기] 단추. 판정은 `canSendFeedbackFollowUp` 하나다.
    func sendFeedbackFollowUp(reportID: String) {
        guard canSendFeedbackFollowUp(forReport: reportID) else { return }
        Task { @MainActor in await performSendFeedbackFollowUp(reportID: reportID) }
    }

    func performSendFeedbackFollowUp(reportID: String) async {
        let key = FeedbackThreadWire.reportKey(reportID)
        guard session != nil, feedbackFollowUpSendingID == nil else { return }
        let draft = feedbackFollowUpDrafts[key] ?? ""
        guard FeedbackThreadRules.canSend(feedbackThreadBook, reportID: key, draft: draft, sending: false) else { return }
        let body = FeedbackThreadRules.trimmed(draft)
        let generation = sessionGeneration
        feedbackFollowUpSendingID = key
        feedbackFollowUpNotices[key] = nil
        // 보내기 전에 떠난 받기가 방금 붙일 줄을 지우지 않게(②).
        feedbackThreadsSerial += 1
        defer { if generation == sessionGeneration, feedbackFollowUpSendingID != nil { feedbackFollowUpSendingID = nil } }
        do {
            let outcome = try await withSessionRetry { activeSession in
                try await service.sendFeedbackFollowUp(accessToken: activeSession.accessToken, reportID: key, body: body)
            }
            guard generation == sessionGeneration else { return }
            feedbackThreadsSerial += 1
            let effect = FeedbackThreadRules.applying(
                outcome, to: feedbackThreadBook, reportID: key,
                sentBody: body, draftNow: feedbackFollowUpDrafts[key] ?? ""
            )
            if feedbackThreadBook != effect.book { feedbackThreadBook = effect.book }
            if effect.clearsDraft { feedbackFollowUpDrafts[key] = nil }
            if feedbackFollowUpNotices[key] != effect.notice { feedbackFollowUpNotices[key] = effect.notice }
            // 다시 열렸으면 목록 줄의 상태 칩도 그 값으로(차례도 다시 세운다 — 미해결이 위로).
            if let status = effect.reopenedStatus,
               let index = feedbackList.firstIndex(where: { FeedbackThreadWire.reportKey($0.id) == key }),
               feedbackList[index].status != status {
                var next = feedbackList
                next[index].status = status
                feedbackList = next.sortedForFeedbackList()
            }
            if effect.reloads { loadFeedback() }
        } catch {
            if case .cancelled = classifyAuthError(error) { return }
            guard generation == sessionGeneration else { return }
            if ServerCapability.isMissingFunction(error) {
                // 되돌린 서버 — 지금 화면으로(글은 남긴다).
                if feedbackThreadBook != nil { feedbackThreadBook = nil }
            } else {
                feedbackFollowUpNotices[key] = FeedbackThreadText.sendFailed
            }
        }
    }

    // MARK: 비우기

    /// 로그아웃 · 계정 전환. 이력 · 펼침 · 초안 · 보내는 중 · 안내를 모두 비운다(남기면 다음 사람이 앞 사람의 대화를 본다).
    func resetFeedbackThreadState() {
        feedbackThreadBook = nil
        feedbackThreadExpandedID = nil
        feedbackFollowUpDrafts = [:]
        feedbackFollowUpSendingID = nil
        feedbackFollowUpNotices = [:]
        feedbackThreadsSerial += 1
    }
}
