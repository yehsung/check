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

    /// 팝오버가 닫힌 동안 화면을 연다(캐릭터 '메시지 도착' 말풍선 → 대화 · 콕 목록, `CheckApp` 의 `onOpenMessages`) — 그 화면이 지금
    /// 사람이 고른 곳이니 곧 이어지는 열기의 '5분 뒤 홈으로'가 닫지 않게 닫힌 시각을 지운다. 팝오버 안에서 연 화면엔 아무 일도 없다.
    /// (이것이 없으면 5분 넘게 닫혀 있던 — 근무 밖이면 거의 늘 — 팝오버에서 말풍선을 눌러도 대화 대신 홈이 떴다.)
    func keepPanelOpenedWhileMenuClosed() {
        if !isMenuPresented { menuClosedAt = nil }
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
        // 팝오버 안 선물 받는 화면(0.4.9)도 하위 화면이다 — 홈에서 열었어도 내린다(선물은 '다시 열기' 카드로 남는다).
        let hadGiftScreen = cakeGiftScreenSignature != nil
        if hadGiftScreen { closeCakeGiftWindow() }
        let wasOpen = isLeaderboardVisible || isTokenBoardVisible || isPokePanelVisible || isInsightsPanelVisible
            || isUltraPanelVisible || isMessagePanelVisible || isFeedbackPanelVisible || isCharacterPanelVisible
            || isShopPanelVisible || isMissionPanelVisible || isGroupPanelVisible
        guard wasOpen else { return hadGiftScreen }
        // 홈으로 돌려보내는 것은 사람이 '봤다'는 증거가 아니다 — 콕 목록의 마지막 메시지(`lastShownMessage`)는 소비하지 않는다.
        // `closePokePanel()` 은 그 글을 지우는데(take_pokes 는 서버 원자 소비라 되찾을 길이 없다), 여기선 콕 목록이 안 열려 있어도
        // 부르고(상점만 열어 둔 사이 온 메시지) · 닫힌 동안 새로 온 글도 지운다. 닫는 길은 그대로 타되 그 한 값만 되돌린다.
        let keptLastShownMessage = lastShownMessage
        closeLeaderboard()
        closeTokenBoard()
        closeMessagePanel()
        closePokePanel()
        lastShownMessage = keptLastShownMessage
        if isInsightsPanelVisible { isInsightsPanelVisible = false }
        // [뒤로]용 `closeUltraPanel()` 은 콕 목록에서 들어왔으면 그 목록을 되살린다(위에서 닫은 뒤라 홈이 아니게 된다) — 다른 화면으로
        // 건너갈 때의 닫기(되살림 없음)를 쓴다.
        closeUltraPanelForAnotherScreen()
        closeFeedbackPanel()
        closeCharacterPanel()
        closeShopPanel()
        closeMissionPanel()
        closeGroupPanel()
        return true
    }
}
