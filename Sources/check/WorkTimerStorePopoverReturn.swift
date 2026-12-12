import Foundation

// MARK: - 닫고 5분 지나 열면 홈으로(맥 셋째 판 §3 · 둘째 판 h2 pop-3)
//
// 상점 · 미션 같은 하위 화면을 연 채 닫으면 다음 날 열어도 그 화면이 떠 있어서, 그룹 카드 · AI 카드가 사라진 것처럼 보였다.
// 닫고 5분(300초)이 지나 다시 열면 하위 화면을 닫고 홈으로 돌아간다. 쓰다 만 1:1 · 대화방 · 제보 글이 있으면 그 화면 그대로 둔다
// (글을 잃지 않게 — 초안은 원래 닫아도 남지만, 쓰던 자리를 다시 찾아가게 하지 않는다). 보이는 정보는 하나도 늘지 않는다.

extension WorkTimerStore {
    /// 이만큼 닫혀 있었으면 다음에 열 때 홈(초).
    static let popoverHomeReturnSeconds: TimeInterval = 300

    /// 팝오버가 닫혔다 — 시각을 적는다(`setMenuPresented(false)`).
    func noteMenuClosedForHomeReturn() {
        menuClosedAt = clock()
    }

    /// 팝오버가 열린다 — 5분 넘게 닫혀 있었고 쓰다 만 글이 없으면 하위 화면을 모두 닫는다. 닫은 게 있으면 참.
    @discardableResult
    func returnHomeIfClosedLong() -> Bool {
        guard let closedAt = menuClosedAt else { return false }
        menuClosedAt = nil
        guard clock().timeIntervalSince(closedAt) >= Self.popoverHomeReturnSeconds else { return false }
        guard !hasUnsentDraftOnOpenScreen else { return false }
        return closeSubPanelsForHomeReturn()
    }

    /// 지금 열린 화면에 쓰다 만 글이 있는가(1:1 메시지 · 그룹 대화방 · 제보).
    var hasUnsentDraftOnOpenScreen: Bool {
        if isMessagePanelVisible, !messageDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if isFeedbackPanelVisible, !feedbackDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if isGroupPanelVisible, !groupChat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        return false
    }

    /// 하위 화면을 저마다의 닫는 길로 닫는다(닫는 길이 지우는 안내 · 상태를 함께 지우게). 닫은 게 있으면 참.
    @discardableResult
    func closeSubPanelsForHomeReturn() -> Bool {
        let wasOpen = isLeaderboardVisible || isTokenBoardVisible || isPokePanelVisible || isInsightsPanelVisible
            || isUltraPanelVisible || isMessagePanelVisible || isFeedbackPanelVisible || isCharacterPanelVisible
            || isShopPanelVisible || isMissionPanelVisible || isGroupPanelVisible
        guard wasOpen else { return false }
        closeLeaderboard()
        closeTokenBoard()
        closeMessagePanel()
        closePokePanel()
        if isInsightsPanelVisible { isInsightsPanelVisible = false }
        closeUltraPanel()
        closeFeedbackPanel()
        closeCharacterPanel()
        closeShopPanel()
        closeMissionPanel()
        closeGroupPanel()
        return true
    }
}
