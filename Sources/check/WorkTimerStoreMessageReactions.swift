import CheckCore
import Foundation
import Observation

// 〔이모지 반응 · 맥 0.4.6 · 12-08〕 1:1 반응(대표 #d_3wiDGkXmO7pY 메모 "1대1 메세지에도 ㄱ"). 그룹 대화방은 `WorkTimerStoreGroupChatReactions.swift`.
// 정본 안드로이드 판 13(`android-reactions-done.md` '규칙') · 동작은 아이폰 1.0.25 `MessageReactionStore`(8c6ec234)를 옮긴 것 · 계약 REACTIONS-HIDE §3.
//
//  · 문: 그룹과 같은 `chat_reactions`(이번 실행 부트 · group 모드). 꺼져 있으면 `message_reactions` 를 **묻지도 않는다**(요청 0 · 칩 없음).
//    `not_enabled` · 함수 없음(404)이면 이번 로그인 동안 닫는다.
//  · 읽기(계약 §3-2 '24시간 머리 · 지난 쪽 · 막 받은 줄 셋 다'): 열린 대화의 이력이 올 때마다 화면 차례 최근 100개 · 지난 쪽을 받으면 그 쪽 id(100개씩) ·
//    실시간 `message_reaction` 이 오면 최근 100개. 최근 100개 읽기는 한 번에 하나 — 날아가는 동안 또 부르면 끝난 뒤 한 번 더. 돌려주지 않은 말은 칩을 지운다.
//  · 누르기: 지금 보낼 수 있는 사이만(집중 · 읽기만 · 탈퇴 · 차단이면 메뉴 없음 — 칩은 그린다). 바로 칠함 → 답의 칩 · 실패면 되돌리고 한 줄(`messageNotice`).
//    한 말에 왕복 하나. 날아가는 말 · 그 뒤에 손댄 말은 늦게 온 읽기가 덮지 않는다(반응 시계 — 답을 적을 때도 오른다: 아이폰 판은 누를 때만 올라
//    누르는 동안 띄운 읽기가 답보다 늦게 오면 답을 덮었다 — 인계에 적음).
//  · 대화를 닫거나 상대를 바꾸면 비운다 · 로그아웃이면 닫힘까지 걷는다. 1:1 은 누른 사람 목록이 없다(둘뿐).

@MainActor
@Observable
final class MessageReactionState {
    /// 말 id(소문자) → 칩. 칩이 없는 말은 키가 없다.
    var chips: [String: [ChatReactionChip]] = [:]
    /// 누르기 왕복이 날아가는 말.
    var inFlight: Set<String> = []
    /// 서버에 함수가 없다 · not_enabled — 이번 로그인 동안 닫는다.
    var closed = false
    /// 고르개를 띄운 말(소문자 id).
    var pickerID: String?

    @ObservationIgnored var generation = 0
    @ObservationIgnored var recentReading = false
    @ObservationIgnored var recentAgain = false
    @ObservationIgnored var clock = 0
    @ObservationIgnored var touched: [String: Int] = [:]

    init() {}

    nonisolated static func key(_ messageID: String) -> String { messageID.lowercased() }

    /// 대화를 닫거나 상대를 바꿨다 — 받아 둔 칩 · 날아가던 읽기를 버린다(닫힘은 둔다).
    func clear() {
        generation += 1
        if !chips.isEmpty { chips = [:] }
        if !inFlight.isEmpty { inFlight = [] }
        if pickerID != nil { pickerID = nil }
        recentReading = false
        recentAgain = false
        touched = [:]
    }

    /// 로그아웃.
    func reset() {
        clear()
        closed = false
    }
}

/// 읽기 한 번의 결과.
enum MessageReactionReadResult: Equatable, Sendable {
    case ok([String: [ChatReactionChip]])
    case closed
    case failed
}

extension WorkTimerStore {
    /// 1:1 반응 문 — 그룹과 같은 스위치 ∧ 이번 로그인에 닫히지 않음.
    var messageReactOpen: Bool {
        chatReactionsGateOpen && !messageReactions.closed
    }

    /// 그 말에 그릴 칩.
    func messageReactionChips(_ entry: MessageHistoryEntry) -> [ChatReactionChip] {
        messageReactions.chips[MessageReactionState.key(entry.id)] ?? []
    }

    /// 그 말에 반응을 달 수 있는가 — 문 ∧ 로그인 ∧ 열린 대화의 말 ∧ 날아가는 중 아님 ∧ 지금 보낼 수 있는 사이(집중 · 읽기만 · 탈퇴 · 차단 아님).
    func canReactToMessage(_ entry: MessageHistoryEntry) -> Bool {
        let key = MessageReactionState.key(entry.id)
        guard messageReactOpen, session != nil, !key.isEmpty, !messageReactions.inFlight.contains(key),
              let peer = selectedMessagePeerID, entry.peerUserID == peer else { return false }
        guard messageSendBlock(to: peer) == nil, !blockHiddenPeerIDs.contains(peer),
              !blockedPeople.contains(where: { $0.userID.lowercased() == peer.lowercased() }) else { return false }
        return true
    }

    /// 고르개를 띄운 말.
    var messageReactionPickerEntry: MessageHistoryEntry? {
        guard let id = messageReactions.pickerID else { return nil }
        return selectedConversationMessages.first { MessageReactionState.key($0.id) == id }
    }

    /// 말풍선 메뉴 [반응 달기].
    func openMessageReactionPicker(_ entry: MessageHistoryEntry) {
        guard canReactToMessage(entry) else { return }
        messageReactions.pickerID = MessageReactionState.key(entry.id)
    }

    func closeMessageReactionPicker() {
        if messageReactions.pickerID != nil { messageReactions.pickerID = nil }
    }

    /// 고르개 칸을 골랐다 — 닫고 누른다.
    @discardableResult
    func pickMessageReaction(_ kind: ChatReactionKind) -> Task<Bool, Never>? {
        guard let entry = messageReactionPickerEntry else {
            closeMessageReactionPicker()
            return nil
        }
        closeMessageReactionPicker()
        return Task { @MainActor in await reactToMessage(entry, kind: kind) }
    }

    /// 칩 누르기(내 칩 = 뗌).
    @discardableResult
    func tapMessageReactionChip(_ entry: MessageHistoryEntry, kind: ChatReactionKind) -> Task<Bool, Never>? {
        guard canReactToMessage(entry) else { return nil }
        return Task { @MainActor in await reactToMessage(entry, kind: kind) }
    }

    /// 누르기 · 떼기 한 왕복. 됐으면 true.
    @discardableResult
    func reactToMessage(_ entry: MessageHistoryEntry, kind: ChatReactionKind) async -> Bool {
        guard canReactToMessage(entry) else { return false }
        let state = messageReactions
        let key = MessageReactionState.key(entry.id)
        let generation = state.generation
        let sessionGen = sessionGeneration
        let before = state.chips[key] ?? []
        let tap = ChatReactionRules.tap(before, kind)
        setMessageReactionChips(key, tap.chips)
        state.inFlight.insert(key)
        touchMessageReaction(key)
        var answer: ChatReactResponse??
        do {
            answer = .some(try await withSessionRetry { activeSession in
                try await service.reactMessage(accessToken: activeSession.accessToken, messageID: entry.id, key: kind, on: tap.on)
            })
        } catch {
            answer = nil
        }
        guard sessionGen == sessionGeneration, generation == state.generation else { return false }
        state.inFlight.remove(key)
        let outcome: ChatReactionOutcome = answer.map { ChatReactionRules.outcome($0) } ?? .failed
        touchMessageReaction(key)
        if case .applied(let chips) = outcome {
            setMessageReactionChips(key, chips)
            return true
        }
        setMessageReactionChips(key, before)
        if outcome == .closed {
            state.closed = true
            closeMessageReactionPicker()
        }
        if let text = ChatReactionNotice.text(outcome, on: tap.on) { messageNotice = text }
        return false
    }

    // MARK: 읽기

    /// 열린 대화의 최근 100개(화면 차례 끝에서). 한 번에 하나 — 날아가는 동안 또 부르면 끝난 뒤 한 번 더.
    func refreshOpenMessageReactions() async {
        let state = messageReactions
        guard messageReactOpen, session != nil else { return }
        if state.recentReading {
            state.recentAgain = true
            return
        }
        state.recentReading = true
        let generation = state.generation
        repeat {
            state.recentAgain = false
            guard isMessagePanelVisible, let peer = selectedMessagePeerID, !peer.isEmpty else { break }
            let ids = Array(selectedConversationMessages.map(\.id).filter { !$0.isEmpty }.suffix(MessageReactionsResponse.maxIDs))
            guard !ids.isEmpty else { break }
            await loadMessageReactions(peerID: peer, ids: ids, generation: generation)
            guard generation == state.generation else { return }
        } while state.recentAgain && messageReactOpen
        state.recentReading = false
    }

    /// 지난 쪽으로 받은 말의 반응(100개씩).
    func refreshMessageReactions(peerID: String, ids: [String]) async {
        let state = messageReactions
        guard messageReactOpen, session != nil, !peerID.isEmpty else { return }
        let generation = state.generation
        var rest = ids.filter { !$0.isEmpty }
        while !rest.isEmpty {
            let chunk = Array(rest.prefix(MessageReactionsResponse.maxIDs))
            rest.removeFirst(chunk.count)
            await loadMessageReactions(peerID: peerID, ids: chunk, generation: generation)
            guard generation == state.generation, messageReactOpen else { return }
        }
    }

    /// 이력이 왔다 · 실시간 신호 — 떼어 낸 작업으로 최근 100개를 읽는다(문이 닫혀 있으면 요청 0).
    func scheduleOpenMessageReactionsRefresh() {
        guard messageReactOpen, session != nil, isMessagePanelVisible, selectedMessagePeerID != nil else { return }
        Task { @MainActor [weak self] in await self?.refreshOpenMessageReactions() }
    }

    /// 대화를 닫았다 · 상대를 바꿨다.
    func clearMessageReactions() {
        messageReactions.clear()
    }

    /// `message_reaction` 브로드캐스트인가(링은 이 이름을 몰라 `.drain` 을 낸다 — 아이폰 러너 `isMessageReaction` 과 같다).
    nonisolated static func isMessageReaction(_ event: RealtimeEvent) -> Bool {
        if case .transport(.broadcast(let name)) = event { return name == RealtimeLinkConstants.messageReactionBroadcastEvent }
        return false
    }

    // MARK: 안쪽

    private func loadMessageReactions(peerID: String, ids: [String], generation: Int) async {
        let state = messageReactions
        let startedAt = state.clock
        let sessionGen = sessionGeneration
        let result = await readMessageReactions(peerID: peerID, ids: ids)
        guard sessionGen == sessionGeneration, generation == state.generation else { return }
        switch result {
        case .ok(let byID):
            var next = state.chips
            for id in ids.map(MessageReactionState.key) where !state.inFlight.contains(id) && (state.touched[id] ?? 0) <= startedAt {
                let value = byID[id] ?? []
                next[id] = value.isEmpty ? nil : value
            }
            if next != state.chips { state.chips = next }
        case .closed:
            state.closed = true
            closeMessageReactionPicker()
        case .failed:
            break
        }
    }

    private func readMessageReactions(peerID: String, ids: [String]) async -> MessageReactionReadResult {
        guard session != nil, !ids.isEmpty else { return .failed }
        do {
            let response = try await withSessionRetry { activeSession in
                try await service.fetchMessageReactions(accessToken: activeSession.accessToken, peerID: peerID, ids: ids)
            }
            guard let response else { return .closed }
            switch response.status ?? .ok {
            case .ok: return .ok(response.chipsByID(asked: ids))
            case .notEnabled: return .closed
            default: return .failed
            }
        } catch {
            return .failed
        }
    }

    private func setMessageReactionChips(_ key: String, _ value: [ChatReactionChip]) {
        let stored: [ChatReactionChip]? = value.isEmpty ? nil : value
        if messageReactions.chips[key] != stored { messageReactions.chips[key] = stored }
    }

    private func touchMessageReaction(_ key: String) {
        messageReactions.clock += 1
        messageReactions.touched[key] = messageReactions.clock
    }
}
