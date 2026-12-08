import CheckCore
import Foundation

// 〔A46 · 맥 0.4.6 · 12-08〕 그룹장 · 부그룹장 대화방 글 가리기 · 다시 보이기(결재 #d_aDSiSAsxaOJj — 세 기기 가운데 아이폰 1.0.24 가 처음).
// 글자 · 규칙은 아이폰 그대로(인계 `.claude/phone-1024/HANDOFF-A46-ios-1206.md` · 계약 REACTIONS-HIDE §2-1 · §2-4 ~ §2-6).
//
//  · 메뉴가 서는 사람: 문(`features.team_chat_hide` — **이번 실행이 받은 부트**) ∧ 그 방 그룹의 그룹장 · 부그룹장 ∧ 운영자 관리 그룹 아님.
//  · [가리기]: 서버에 닿은 글 · 안 가린 글(글 · 이모티콘 · 사진). 내 글도 가릴 수 있다. 부그룹장은 그룹장 글을 못 가린다(받아 둔 현황으로
//    아는 때만 거른다 — 모르면 세우고 서버 `forbidden` 한 줄).
//  · [다시 보이기]: 그룹장 · 부그룹장이 가린 자리표(`hidden_kind:'leader'`)에만. 운영자 가림 자리표에는 메뉴 없음.
//  · 확인 카드를 거친 뒤 보낸다. 가렸으면 그 자리를 곧바로 자리표로, 다시 보이게 했으면 그 글을 `team_chat_items` 로 다시 받는다(본문은 서버만 안다).
//  · 실시간 `team_chat_update`(가림 · 반응이 바뀜): 링은 이 이름을 몰라 `.drain` 으로 떨어뜨린다 — 링은 아이폰과 한 벌이라 그대로 두고
//    `realtimeApply` 가 그 drain 만 빼고 여기로 넘긴다(아이폰 러너와 같은 자리). 0.5초 묶어 한 번: 안 읽은 수 · 마지막 글 + 열린 방의
//    받아 둔 글(서로 다른 · 큰 것부터 100개) `team_chat_items`. 돌려주지 않은 id 는 뺀다. 함수가 없는 서버(404)면 첫 쪽을 다시 받는다.

enum GroupChatHideCopy {
    /// 그룹장 · 부그룹장이 가린 자리표(부그룹장이 가려도 이 글 — 누가 가렸는지는 보이지 않는다).
    static let hiddenByLeader = "그룹장이 가린 글이에요"
    static let hideAction = "가리기"
    static let unhideAction = "다시 보이기"
    static let hideConfirmTitle = "이 글을 가릴까요?"
    static let hideConfirmBody = "그룹원 모두에게 ‘그룹장이 가린 글이에요’로 보여요. 그룹장 · 부그룹장은 다시 보이게 할 수 있어요."
    static let unhideConfirmTitle = "이 글을 다시 보이게 할까요?"
    static let unhideConfirmBody = "그룹원 모두에게 원래 글이 다시 보여요."
    static let cancel = "취소"
    static let hidden = "글을 가렸어요"
    static let unhidden = "글을 다시 보이게 했어요"
    static let hideForbidden = "이 글은 가릴 수 없어요"
    static let unhideForbidden = "이 글은 다시 보이게 할 수 없어요"
    static let adminDecided = "운영자가 확인한 글이라 가릴 수 없어요"
    static let adminHidden = "운영자가 가린 글이라 다시 보이게 할 수 없어요"
    static let notFound = "찾을 수 없는 글이에요"
    /// 정지(아이폰 `GroupsText.suspendedAction` 과 같은 글).
    static let suspended = "이용이 정지된 계정이라 할 수 없어요"
    static let unavailable = "지금은 글을 가릴 수 없어요"
    static let hideFailed = "가리지 못했어요 · 잠시 뒤 다시 해 주세요"
    static let unhideFailed = "다시 보이게 하지 못했어요 · 잠시 뒤 다시 해 주세요"
}

/// 가리기 · 다시 보이기 답(`team_chat_hide` 상태값을 화면 말로).
enum GroupChatHideOutcome: Equatable, Sendable {
    /// 됐다(이미 그 상태였어도) — 지금 가려졌나 · 가린 이(가려졌을 때).
    case done(hidden: Bool, kind: GroupChatHiddenKind?)
    case forbidden
    case adminDecided
    case adminHidden
    case notFound
    case suspended
    /// 서버에 함수가 없다(되돌림) · 그룹 모드가 아니다 — 이번 로그인 동안 메뉴를 닫는다.
    case unavailable
    case failed
}

/// 확인 카드에 올린 글(어느 글 · 가리기인가).
struct GroupChatHideConfirm: Equatable, Sendable {
    let teamID: String
    let messageID: Int64
    let hiding: Bool

    var title: String { hiding ? GroupChatHideCopy.hideConfirmTitle : GroupChatHideCopy.unhideConfirmTitle }
    var body: String { hiding ? GroupChatHideCopy.hideConfirmBody : GroupChatHideCopy.unhideConfirmBody }
    var confirmTitle: String { hiding ? GroupChatHideCopy.hideAction : GroupChatHideCopy.unhideAction }
}

/// 순수 판정(시험이 직접 묻는다) — 아이폰 `GroupsRules.canHideMessage` · `GroupsServerMapping.hideOutcome` 과 같은 식.
enum GroupChatHideRules {
    /// `team_chat_update` 묶기(아이폰 1.0.24 와 같은 0.5초 — 계약 §2-4 '0.3~1초').
    static let updateCoalesce: TimeInterval = 0.5

    /// 가린 글 자리표 글. 그룹장 · 부그룹장이 가린 글만 '그룹장이 가린 글' — 칸이 없거나(옛 서버) 모르는 값이면 운영자 가림.
    static func placeholder(_ message: GroupChatMessage) -> String {
        message.hiddenKind == .leader ? GroupChatHideCopy.hiddenByLeader : GroupChatCopy.hidden
    }

    /// 이 그룹을 다룰 수 있나(확성기 내리기와 같은 판정 — 그룹장 · 부그룹장 · 운영자 관리 그룹 아님).
    static func canManage(role: GroupRole?, adminManaged: Bool) -> Bool {
        !adminManaged && role?.canManageRequests == true
    }

    /// [가리기]를 다는가.
    static func canHide(_ message: GroupChatMessage, hideOpen: Bool, role: GroupRole?, adminManaged: Bool,
                        isMine: Bool, senderRole: GroupRole?) -> Bool {
        guard hideOpen, canManage(role: role, adminManaged: adminManaged), message.messageId > 0, message.hidden != true else { return false }
        return !deputyFacesOwner(role: role, isMine: isMine, senderRole: senderRole)
    }

    /// [다시 보이기]를 다는가 — 그룹장 · 부그룹장이 가린 자리표에만.
    static func canUnhide(_ message: GroupChatMessage, hideOpen: Bool, role: GroupRole?, adminManaged: Bool,
                          isMine: Bool, senderRole: GroupRole?) -> Bool {
        guard hideOpen, canManage(role: role, adminManaged: adminManaged), message.messageId > 0,
              message.hidden == true, message.hiddenKind == .leader else { return false }
        return !deputyFacesOwner(role: role, isMine: isMine, senderRole: senderRole)
    }

    /// 부그룹장이 그룹장 글을 마주했나(서버 `forbidden` 과 같은 판정 — 내 글이면 아니다).
    private static func deputyFacesOwner(role: GroupRole?, isMine: Bool, senderRole: GroupRole?) -> Bool {
        role == .deputy && !isMine && senderRole == .owner
    }

    /// `team_chat_hide` 답 → 갈래. 바깥 nil = 못 닿음 · 안쪽 nil = 서버에 함수가 없음(되돌림). `not_enabled` 도 메뉴를 닫는 쪽.
    static func outcome(_ answer: GroupChatHideResponse??, hiding: Bool) -> GroupChatHideOutcome {
        guard let reached = answer else { return .failed }
        guard let response = reached else { return .unavailable }
        switch response.status ?? .ok {
        case .ok: return .done(hidden: response.hidden ?? hiding, kind: response.hiddenKind)
        case .forbidden: return .forbidden
        case .adminDecided: return .adminDecided
        case .adminHidden: return .adminHidden
        case .notFound: return .notFound
        case .suspended: return .suspended
        case .notEnabled: return .unavailable
        default: return .failed
        }
    }

    /// 답 → 안내 한 줄.
    static func text(_ outcome: GroupChatHideOutcome, hiding: Bool) -> String {
        switch outcome {
        case .done(let hidden, _): return hidden ? GroupChatHideCopy.hidden : GroupChatHideCopy.unhidden
        case .forbidden: return hiding ? GroupChatHideCopy.hideForbidden : GroupChatHideCopy.unhideForbidden
        case .adminDecided: return GroupChatHideCopy.adminDecided
        case .adminHidden: return GroupChatHideCopy.adminHidden
        case .notFound: return GroupChatHideCopy.notFound
        case .suspended: return GroupChatHideCopy.suspended
        case .unavailable: return GroupChatHideCopy.unavailable
        case .failed: return hiding ? GroupChatHideCopy.hideFailed : GroupChatHideCopy.unhideFailed
        }
    }

    /// 서버에 물을 id — 서버 글(양수)만 · 겹침 없이 · 가장 새 것부터 100개.
    static func itemIDs(_ ids: [Int64]) -> [Int64] {
        Array(Set(ids.filter { $0 > 0 }).sorted(by: >).prefix(GroupChatItemsResponse.maxIDs))
    }

    /// 다시 읽은 글을 제자리에 넣는다(차례는 그대로). 물은 id 가운데 돌아오지 않은 것은 더는 보이지 않는 글이라 뺀다.
    static func applyingItems(_ list: [GroupChatMessage], items: [GroupChatMessage], requested: [Int64]) -> [GroupChatMessage] {
        let fresh = Dictionary(items.map { ($0.messageId, $0) }, uniquingKeysWith: { first, _ in first })
        let asked = Set(requested)
        return list.compactMap { message in
            guard message.messageId > 0, asked.contains(message.messageId) else { return message }
            return fresh[message.messageId]
        }
    }
}

extension WorkTimerStore {
    /// [가리기] 문 — 이번 실행이 받은 부트(`appBootstrap` — 저장해 둔 부트로는 켜지 않는다) ∧ 이번 로그인에 닫히지 않았다.
    var groupChatHideOpen: Bool {
        GroupGates(bootstrap: appBootstrap).teamChatHide && !groupChat.hideClosed
    }

    /// 열린 방 그룹(내 그룹 목록에서).
    private var groupChatRoomGroup: GroupSummary? {
        guard let teamID = groupChat.teamID else { return nil }
        return myGroups.first { $0.teamId == teamID }
    }

    /// 보낸 사람의 이 방 그룹 역할(받아 둔 현황에서 — 모르면 nil).
    func groupChatSenderRole(_ message: GroupChatMessage) -> GroupRole? {
        guard let teamID = groupChat.teamID, let board = groupState.board, (board.team?.teamId ?? currentTeamID) == teamID,
              let sender = message.from?.userId.lowercased() else { return nil }
        return board.members?.first { $0.userId.lowercased() == sender }?.role
    }

    func canHideGroupChatMessage(_ message: GroupChatMessage) -> Bool {
        let group = groupChatRoomGroup
        return GroupChatHideRules.canHide(message, hideOpen: groupChatHideOpen, role: group?.role,
                                          adminManaged: group?.adminManaged == true, isMine: isMyGroupChatMessage(message),
                                          senderRole: groupChatSenderRole(message))
            && !groupChat.hidingIDs.contains(message.messageId)
    }

    func canUnhideGroupChatMessage(_ message: GroupChatMessage) -> Bool {
        let group = groupChatRoomGroup
        return GroupChatHideRules.canUnhide(message, hideOpen: groupChatHideOpen, role: group?.role,
                                            adminManaged: group?.adminManaged == true, isMine: isMyGroupChatMessage(message),
                                            senderRole: groupChatSenderRole(message))
            && !groupChat.hidingIDs.contains(message.messageId)
    }

    /// 메뉴 [가리기] · [다시 보이기] → 확인 카드.
    func askGroupChatHide(_ message: GroupChatMessage, hiding: Bool) {
        guard let teamID = groupChat.teamID,
              hiding ? canHideGroupChatMessage(message) : canUnhideGroupChatMessage(message) else { return }
        groupChat.hideConfirm = GroupChatHideConfirm(teamID: teamID, messageID: message.messageId, hiding: hiding)
    }

    func cancelGroupChatHide() {
        if groupChat.hideConfirm != nil { groupChat.hideConfirm = nil }
    }

    /// 확인 카드의 [가리기] · [다시 보이기]. 반환 Task 는 시험이 기다리는 손잡이다.
    @discardableResult
    func confirmGroupChatHide() -> Task<Bool, Never>? {
        guard let confirm = groupChat.hideConfirm else { return nil }
        groupChat.hideConfirm = nil
        guard confirm.teamID == groupChat.teamID else { return nil }
        return Task { @MainActor in
            await setGroupChatMessageHidden(teamID: confirm.teamID, messageID: confirm.messageID, hidden: confirm.hiding)
        }
    }

    /// 가리기(`hidden` true) · 다시 보이기(false). 됐으면 true.
    @discardableResult
    func setGroupChatMessageHidden(teamID: String, messageID: Int64, hidden: Bool) async -> Bool {
        guard session != nil, messageID > 0, !groupChat.hidingIDs.contains(messageID) else { return false }
        let generation = sessionGeneration
        groupChat.hidingIDs.insert(messageID)
        defer { if generation == sessionGeneration { groupChat.hidingIDs.remove(messageID) } }
        var answer: GroupChatHideResponse?? = nil
        do {
            answer = .some(try await withSessionRetry { activeSession in
                try await service.hideGroupChatMessage(accessToken: activeSession.accessToken, teamID: teamID,
                                                       messageID: messageID, hidden: hidden)
            })
        } catch {
            if case .cancelled = classifyAuthError(error) { return false }
            answer = nil
        }
        guard generation == sessionGeneration else { return false }
        let outcome = GroupChatHideRules.outcome(answer, hiding: hidden)
        let failed: Bool
        switch outcome {
        case .done: failed = false
        default: failed = true
        }
        showGroupReportNoticeWhenSeen(GroupChatHideRules.text(outcome, hiding: hidden), isError: failed)
        switch outcome {
        case .done(let nowHidden, let kind):
            if nowHidden {
                markGroupChatMessageHidden(teamID: teamID, messageID: messageID, kind: kind ?? .admin)
            } else {
                await reloadGroupChatItems(teamID: teamID, ids: [messageID])
            }
            return true
        case .adminHidden:
            markGroupChatMessageHidden(teamID: teamID, messageID: messageID, kind: .admin)
        case .unavailable:
            groupChat.hideClosed = true
            cancelGroupChatHide()
        default:
            break
        }
        return false
    }

    /// 그 자리를 곧바로 자리표로(서버가 말한 가린 이대로 — 모르면 운영자 가림).
    private func markGroupChatMessageHidden(teamID: String, messageID: Int64, kind: GroupChatHiddenKind) {
        guard groupChat.teamID == teamID, let index = groupChat.messages.firstIndex(where: { $0.messageId == messageID }) else { return }
        var message = groupChat.messages[index]
        message.hidden = true
        message.hiddenKind = kind
        if groupChat.messages[index] != message { groupChat.messages[index] = message }
    }

    /// 받아 둔 글을 다시 읽어 그 자리를 서버 값으로 바꾼다(다시 보이기 뒤 · 실시간 `team_chat_update`). 돌려주지 않은 id 는 뺀다.
    /// 함수가 없는 서버(404)면 첫 쪽을 다시 받는다. 실패면 그대로 둔다.
    func reloadGroupChatItems(teamID: String, ids: [Int64]) async {
        let asked = GroupChatHideRules.itemIDs(ids)
        guard session != nil, !asked.isEmpty, groupChat.teamID == teamID else { return }
        let roomGeneration = groupChat.generation
        let sessionGen = sessionGeneration
        let reactionStartedAt = groupChat.reactionClock
        do {
            let response = try await withSessionRetry { activeSession in
                try await service.fetchGroupChatItems(accessToken: activeSession.accessToken, teamID: teamID, ids: asked)
            }
            guard sessionGen == sessionGeneration, roomGeneration == groupChat.generation, groupChat.teamID == teamID else { return }
            guard let response else {
                await loadGroupChat()
                return
            }
            guard (response.status ?? .ok) == .ok else { return }
            let items = keepingFreshGroupChatReactions(response.items ?? [], startedAt: reactionStartedAt)
            let next = GroupChatHideRules.applyingItems(groupChat.messages, items: items, requested: asked)
            if next != groupChat.messages { groupChat.messages = next }
        } catch {
            return
        }
    }

    /// 열린 방의 받아 둔 서버 글 가운데 가장 새 100개를 다시 읽는다(계약 §2-4).
    func reloadLoadedGroupChatItems() async {
        guard let teamID = groupChat.teamID, groupChat.loaded else { return }
        await reloadGroupChatItems(teamID: teamID, ids: groupChat.messages.map(\.messageId))
    }

    /// 실시간 `team_chat_update`(`realtimeApply` 가 링의 drain 대신 넘긴다). 팝오버가 닫혀 있으면 표시만 해 두고(열 때 한 번 읽음 —
    /// 가림은 새 글이 아니라 말풍선을 세울 일이 없다), 열려 있으면 0.5초 묶어 한 번: 안 읽은 수 · 마지막 글 + 열린 방의 받아 둔 글.
    func handleTeamChatUpdateSignal() {
        guard showsGroupChat else { return }
        guard isMenuPresented else {
            groupChat.unreadDirty = true
            if groupChat.teamID != nil { groupChat.roomStaleWhileClosed = true }
            return
        }
        guard groupChat.updateSignalTask == nil else { return }
        let generation = sessionGeneration
        let delay = groupChat.updateCoalesceSeconds
        groupChat.updateSignalTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled else { return }
            self.groupChat.updateSignalTask = nil
            guard generation == self.sessionGeneration, self.showsGroupChat else { return }
            await self.refreshGroupChatUnreadIfDue(force: true)
            if self.isMenuPresented, self.isGroupChatOpen {
                await self.reloadLoadedGroupChatItems()
            }
        }
    }

    /// `team_chat_update` 브로드캐스트인가(링은 이 이름을 몰라 `.drain` 을 낸다 — 아이폰 `MobileRealtimeRunner.isTeamChatUpdate` 와 같다).
    nonisolated static func isTeamChatUpdate(_ event: RealtimeEvent) -> Bool {
        if case .transport(.broadcast(let name)) = event { return name == RealtimeLinkConstants.teamChatUpdateBroadcastEvent }
        return false
    }
}
