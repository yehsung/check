import CheckCore
import Foundation

// 〔1.0.27 · A06 · 대표 #d_x50CopV21vH0 · 서버 계약 A06-chat-unsend-contract〕 1:1 보낸 글 10분 안 지우기.
// - [지우기]는 문(`features.chat_unsend`)이 열렸고 · 내 글 · 자리표 아님 · 보낸 지 10분 안일 때만(`ChatUnsendRules.canUnsend`).
// - 확인 시트 뒤 `message_unsend(p_message_id)` → ok 면 그 말풍선을 곧바로 '지운 글이에요'로(이력을 다시 받는다 — 서버 본문도 같은 자리표).
// - 실시간 `message_update{what:"unsent"}` 는 링이 몰라 `.drain`(이력 다시 읽기)으로 떨어진다 — 계약 §4 대로 페이로드를 믿지 않고 다시 읽는다.
// - 서버가 지운 글은 스위치와 상관없이 자리표로 그린다(본문이 정확히 '지운 글이에요' ∧ 사진 없음 — 계약 §3).

/// 지우기 실패 한 줄.
package struct MessagesUnsendNotice: Equatable, Sendable {
    package let text: String
    package let serial: Int
}

extension MessagesStore {
    /// [지우기]를 세울 수 있는 문(로그인 · 부트 문 · 닫히지 않음).
    package var unsendOpen: Bool { isSignedIn && unsendGateOpen && !unsendClosed }

    /// 자리표로 그릴 말 — 방금 지웠거나(이력 전) 서버 본문이 자리표다.
    package func isUnsentPlaceholder(_ entry: MessageHistoryEntry) -> Bool {
        unsentIDs.contains(entry.id) || ChatUnsendRules.isPlaceholder(body: entry.body, hasPhoto: entry.photo != nil)
    }

    /// 이 말에 [지우기]를 세울까.
    package func canUnsend(_ entry: MessageHistoryEntry, now: Date) -> Bool {
        guard !unsendingIDs.contains(entry.id) else { return false }
        return ChatUnsendRules.canUnsend(gateOpen: unsendOpen, isMine: entry.isMine, delivered: !entry.id.isEmpty,
                                         isPlaceholder: isUnsentPlaceholder(entry), sentAt: entry.createdAt, now: now)
    }

    /// 지우기(확인 시트 뒤). 결과 갈래는 `ChatUnsendRules.outcome` — 세 기기 같다.
    @discardableResult
    package func unsend(_ entry: MessageHistoryEntry) async -> ChatUnsendOutcome {
        guard unsendOpen, entry.isMine, !entry.id.isEmpty, !unsendingIDs.contains(entry.id) else { return .failed }
        let id = entry.id
        let generation = context.generation
        let service = context.service
        unsendingIDs.insert(id)
        let answer: ChatUnsendResponse??
        do {
            answer = .some(try await context.withMobileSessionRetry { session in
                try await service.unsendMessage(accessToken: session.accessToken, messageID: id)
            })
        } catch {
            guard generation == context.generation else { return .failed }
            unsendingIDs.remove(id)
            if case .cancelled = AuthErrorRules.classify(error) { return .failed }
            showUnsendNotice(ChatUnsendText.failed)
            return .failed
        }
        guard generation == context.generation else { return .failed }
        unsendingIDs.remove(id)
        let outcome = ChatUnsendRules.outcome(answer)
        switch outcome {
        case .done:
            unsentIDs.insert(id)
            _ = requestActivityRefresh(includeHistory: true)
        case .gone:
            // 내 글이 아니거나 이미 사라진 글 — 메뉴를 거두고(덮개는 이미 닫혔다) 다시 읽는다.
            _ = requestActivityRefresh(includeHistory: true)
        case .closed:
            unsendClosed = true
        case .tooLate, .failed:
            break
        }
        if let text = ChatUnsendText.notice(outcome) { showUnsendNotice(text) }
        return outcome
    }

    private func showUnsendNotice(_ text: String) {
        unsendNoticeSerial += 1
        let mine = unsendNoticeSerial
        unsendNotice = MessagesUnsendNotice(text: text, serial: mine)
        let generation = context.generation
        let sleep = reactions.sleep
        Task { @MainActor [weak self] in
            await sleep(MessageReactionStore.noticeSeconds)
            guard let self, generation == self.context.generation, self.unsendNotice?.serial == mine else { return }
            self.unsendNotice = nil
        }
    }
}
