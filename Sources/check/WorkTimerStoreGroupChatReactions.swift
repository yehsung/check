import CheckCore
import Foundation

// 〔이모지 반응 · 맥 0.4.6 · 12-08〕 그룹 대화방 반응(대표 #d_3wiDGkXmO7pY "흔한 이모지 여섯으로 만들기" · 메모 "1대1 메세지에도 ㄱ").
// 글자 · 규칙 정본 = 안드로이드 판 13(`.claude/chat-asks-1206/android-reactions-done.md`) · 동작은 아이폰 1.0.25(8c6ec234)와 같은 갈래 ·
// 계약 REACTIONS-HIDE §2 · 공용 = CheckCore `ChatReactions.swift`(6f3a07ab → 이 가지 b44e701b). 1:1 은 `WorkTimerStoreMessageReactions.swift`.
//
//  · 문: `features.chat_reactions` 하나(이번 실행 부트 · group 모드 ∧ true — 저장 부트로는 안 켠다). 꺼져도 글에 실려 온 칩은 그린다(누르기만 없음).
//    `not_enabled` · 함수 없음(404)이면 이번 로그인 동안 닫는다.
//  · 달 수 있는 글: 서버 글(양수 id) · 가린 글 아님 · 사진 칸이면 그릴 수 있는 사진(이 방 경로). 한 글에 왕복은 하나(그 사이 칩 · 고르개 잠금).
//  · 누르면 바로 칠한다(`ChatReactionRules.tap`) — 칠한 칩은 날아가는 동안 `reactionPaint` 에 따로 두어 다시 읽기(첫 쪽 · `team_chat_items`)가
//    덮지 않는다. 답 `ok` 면 답의 칩을 그 글에 적고 칠을 걷는다. 실패면 칠만 걷고(그 사이 다시 읽은 서버 값이 보인다) 한 줄.
//    `not_found` 면 그 글을 다시 읽는다(지워졌거나 가려졌다). `not_member` 면 한 줄 + 그룹 목록 다시 확인(방은 목록을 따라간다 — 아이폰과 같음).
//  · 누른 사람(그룹만): 칩 우클릭 [누른 사람 보기]일 때만 `team_chat_reaction_people` — 누른 칩 묶음을 맨 위에. 실패면 [다시 불러오기].
//  · 실시간: 반응이 바뀌면 서버가 `team_chat_update` 를 보낸다 — A46 의 길(`handleTeamChatUpdateSignal`)이 받아 둔 글을 다시 읽는다.

/// 반응 실패 한 줄(그룹 · 1:1 같은 글 — 아이폰 `ChatReactionNotice` 와 같은 표). 정지 · 조용한 시간은 메시지와 같은 글이다.
enum ChatReactionNotice {
    static func text(_ outcome: ChatReactionOutcome, on: Bool) -> String? {
        switch outcome {
        case .suspended: MessageNoticeText.suspended
        case .blackout: MessageNoticeText.blackout
        case .notMember: on ? ChatReactionText.addFailed : ChatReactionText.removeFailed
        case .applied, .closed, .notFound, .flood, .failed: ChatReactionText.failure(outcome, on: on)
        }
    }
}

/// 칩 줄 판정(순수 — 시험이 직접 묻는다).
enum GroupChatReactionRules {
    /// 반응을 달 수 있는 글인가(문 · 칠하는 중은 부르는 쪽이 본다).
    static func canReact(_ message: GroupChatMessage, photoDrawable: Bool) -> Bool {
        guard message.messageId > 0, message.hidden != true else { return false }
        if message.photo != nil { return photoDrawable }
        return true
    }

    /// 칩 → 서버 줄(답의 칩을 그 글에 적을 때 — 다시 읽기가 오면 서버 값으로 바뀐다).
    static func rows(_ chips: [ChatReactionChip]) -> ChatLenientList<ChatReactionRow> {
        ChatLenientList(chips.map { ChatReactionRow(key: $0.kind.rawValue, count: $0.count, mine: $0.mine) })
    }
}

/// 누른 사람 카드 상태(그룹만).
struct GroupChatReactionPeopleSheet: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        case loading
        case failed
        case loaded([ChatReactionPeopleGroup])
    }

    let teamID: String
    let messageID: Int64
    let focus: ChatReactionKind?
    var phase: Phase = .loading
}

extension WorkTimerStore {
    /// 반응 문(그룹 · 1:1 하나) — **이번 실행이 받은** 부트의 `chat_reactions` ∧ group 모드.
    var chatReactionsGateOpen: Bool {
        GroupGates(bootstrap: appBootstrap).chatReactions
    }

    /// 그룹 대화방에서 누를 수 있는가(문 ∧ 이번 로그인에 닫히지 않음).
    var groupChatReactOpen: Bool {
        chatReactionsGateOpen && !groupChat.reactionsClosed
    }

    /// 그 글에 그릴 칩(날아가는 동안은 칠한 칩).
    func groupChatReactionChips(_ message: GroupChatMessage) -> [ChatReactionChip] {
        groupChat.reactionPaint[message.messageId] ?? message.reactionChips
    }

    /// 그 글에 반응을 달 수 있는가(메뉴 [반응 달기] · 칩 누르기 · 고르개).
    func canReactGroupChatMessage(_ message: GroupChatMessage) -> Bool {
        groupChatReactOpen && !groupChat.reactingIDs.contains(message.messageId)
            && GroupChatReactionRules.canReact(message, photoDrawable: groupChatPhoto(for: message) != nil)
    }

    /// 지금 고르개를 띄운 글.
    var groupChatReactionPickerMessage: GroupChatMessage? {
        guard let id = groupChat.reactionPickerID else { return nil }
        return groupChat.messages.first { $0.messageId == id }
    }

    /// 메뉴 [반응 달기] → 고르개.
    func openGroupChatReactionPicker(_ message: GroupChatMessage) {
        guard canReactGroupChatMessage(message) else { return }
        groupChat.reactionPeople = nil
        groupChat.reactionPickerID = message.messageId
    }

    func closeGroupChatReactionPicker() {
        if groupChat.reactionPickerID != nil { groupChat.reactionPickerID = nil }
    }

    /// 고르개 칸을 골랐다 — 고르개를 닫고 누른다. 반환 Task 는 시험이 기다리는 손잡이다.
    @discardableResult
    func pickGroupChatReaction(_ kind: ChatReactionKind) -> Task<Bool, Never>? {
        guard let id = groupChat.reactionPickerID, let teamID = groupChat.teamID else { return nil }
        groupChat.reactionPickerID = nil
        return Task { @MainActor in await reactGroupChatMessage(teamID: teamID, messageID: id, kind: kind) }
    }

    /// 칩을 눌렀다(내 반응 칩이면 뗌 · 남의 칩이면 그 키로 바꿈).
    @discardableResult
    func tapGroupChatReactionChip(_ message: GroupChatMessage, kind: ChatReactionKind) -> Task<Bool, Never>? {
        guard let teamID = groupChat.teamID, canReactGroupChatMessage(message) else { return nil }
        return Task { @MainActor in await reactGroupChatMessage(teamID: teamID, messageID: message.messageId, kind: kind) }
    }

    /// 누르기 · 떼기 한 왕복. 됐으면 true.
    @discardableResult
    func reactGroupChatMessage(teamID: String, messageID: Int64, kind: ChatReactionKind) async -> Bool {
        guard session != nil, groupChat.teamID == teamID, !groupChat.reactingIDs.contains(messageID),
              let message = groupChat.messages.first(where: { $0.messageId == messageID }),
              canReactGroupChatMessage(message) else { return false }
        let generation = sessionGeneration
        let roomGeneration = groupChat.generation
        let tap = ChatReactionRules.tap(groupChatReactionChips(message), kind)
        groupChat.reactingIDs.insert(messageID)
        groupChat.reactionPaint[messageID] = tap.chips
        touchGroupChatReaction(messageID)
        var answer: ChatReactResponse??
        do {
            answer = .some(try await withSessionRetry { activeSession in
                try await service.reactGroupChatMessage(accessToken: activeSession.accessToken, teamID: teamID, messageID: messageID,
                                                        key: kind, on: tap.on)
            })
        } catch {
            answer = nil
        }
        guard generation == sessionGeneration else { return false }
        groupChat.reactingIDs.remove(messageID)
        groupChat.reactionPaint[messageID] = nil
        // 바깥 nil = 못 닿음(실패) · 안쪽 nil = 함수 없음(닫힘 — `ChatReactionRules.outcome(nil)`).
        let outcome: ChatReactionOutcome = answer.map { ChatReactionRules.outcome($0) } ?? .failed
        let sameRoom = roomGeneration == groupChat.generation && groupChat.teamID == teamID
        if case .applied(let chips) = outcome {
            if sameRoom, let index = groupChat.messages.firstIndex(where: { $0.messageId == messageID }) {
                var updated = groupChat.messages[index]
                updated.reactions = GroupChatReactionRules.rows(chips)
                if groupChat.messages[index] != updated { groupChat.messages[index] = updated }
                touchGroupChatReaction(messageID)
            }
            return true
        }
        if let text = ChatReactionNotice.text(outcome, on: tap.on) { showGroupReportNoticeWhenSeen(text, isError: true) }
        switch outcome {
        case .closed:
            groupChat.reactionsClosed = true
            closeGroupChatReactionPicker()
            groupChat.reactionPeople = nil
        case .notFound:
            if sameRoom { await reloadGroupChatItems(teamID: teamID, ids: [messageID]) }
        case .notMember:
            // 이 그룹을 벗어났다 — 내 그룹 목록을 다시 확인해 방이 따라가게 한다(아이폰과 같음).
            await confirmGroupMembership()
        default:
            break
        }
        return false
    }

    /// 그 글의 반응에 손댔다(누르기 시작 · 답 적기) — 그 앞에 띄운 다시 읽기가 이 글의 반응을 덮지 않는다.
    private func touchGroupChatReaction(_ messageID: Int64) {
        groupChat.reactionClock += 1
        groupChat.reactionTouched[messageID] = groupChat.reactionClock
    }

    /// 다시 읽은 글 가운데 띄운 뒤(`startedAt`) 반응에 손댄 글은 지금 반응을 그대로 둔다(본문 · 가림 등 다른 칸은 서버 값).
    func keepingFreshGroupChatReactions(_ incoming: [GroupChatMessage], startedAt: Int) -> [GroupChatMessage] {
        guard !groupChat.reactionTouched.isEmpty else { return incoming }
        return incoming.map { message in
            guard (groupChat.reactionTouched[message.messageId] ?? 0) > startedAt,
                  let current = groupChat.messages.first(where: { $0.messageId == message.messageId }) else { return message }
            var kept = message
            kept.reactions = current.reactions
            return kept
        }
    }

    // MARK: 누른 사람(그룹만)

    /// 칩 우클릭 [누른 사람 보기] → 카드를 띄우고 읽는다.
    @discardableResult
    func openGroupChatReactionPeople(_ message: GroupChatMessage, focus: ChatReactionKind?) -> Task<Void, Never>? {
        guard groupChatReactOpen, let teamID = groupChat.teamID, message.messageId > 0, message.hidden != true else { return nil }
        closeGroupChatReactionPicker()
        groupChat.reactionPeople = GroupChatReactionPeopleSheet(teamID: teamID, messageID: message.messageId, focus: focus)
        return Task { @MainActor in await loadGroupChatReactionPeople() }
    }

    /// 카드의 [다시 불러오기].
    @discardableResult
    func retryGroupChatReactionPeople() -> Task<Void, Never>? {
        guard var sheet = groupChat.reactionPeople, sheet.phase == .failed else { return nil }
        sheet.phase = .loading
        groupChat.reactionPeople = sheet
        return Task { @MainActor in await loadGroupChatReactionPeople() }
    }

    func closeGroupChatReactionPeople() {
        if groupChat.reactionPeople != nil { groupChat.reactionPeople = nil }
    }

    func loadGroupChatReactionPeople() async {
        guard session != nil, let sheet = groupChat.reactionPeople else { return }
        let generation = sessionGeneration
        var groups: [GroupChatReactionPeopleGroup]?
        var closed = false
        do {
            let response = try await withSessionRetry { activeSession in
                try await service.fetchGroupChatReactionPeople(accessToken: activeSession.accessToken, teamID: sheet.teamID,
                                                               messageID: sheet.messageID)
            }
            if let response {
                if (response.status ?? .ok) == .ok {
                    groups = response.items?.items ?? []
                } else if response.status == .notEnabled {
                    closed = true
                }
            } else {
                closed = true
            }
        } catch {
            groups = nil
        }
        // 그 사이 카드를 닫았거나 다른 글의 카드로 바뀌었으면 버린다.
        guard generation == sessionGeneration, var current = groupChat.reactionPeople,
              current.teamID == sheet.teamID, current.messageID == sheet.messageID else { return }
        if closed {
            groupChat.reactionsClosed = true
            groupChat.reactionPeople = nil
            showGroupReportNoticeWhenSeen(ChatReactionText.unavailable, isError: true)
            return
        }
        current.phase = groups.map { .loaded(ChatReactionRules.peopleGroups($0, focus: sheet.focus)) } ?? .failed
        if groupChat.reactionPeople != current { groupChat.reactionPeople = current }
    }
}
