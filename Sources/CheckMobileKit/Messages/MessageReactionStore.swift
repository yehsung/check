import CheckCore
import Foundation
import Observation

/// 〔1.0.25 · 이모지 반응〕 1:1 대화 반응 — 안드로이드 판 13 `MessageReactionStore` 와 같은 규칙
/// (정본 `.claude/chat-asks-1206/android-reactions-done.md` · 계약 `chat-asks-1206/server/REACTIONS-HIDE-contract.md` §3 · 대표 #d_3wiDGkXmO7pY).
///
///  · 문: `features.chat_reactions`(이번 실행에 받은 부트 · group 모드 ∧ true — `GroupsSync` 가 `gateOpen` 에 넣는다).
///    꺼져 있으면 `message_reactions` 를 **묻지도 않는다**(요청 0) · 누르기도 없다.
///  · 읽기: 열린 대화의 이력이 올 때마다(열기 · 24시간 다시 읽기 · 새 말 · 다시 이음) · 실시간 `message_reaction` → 화면 차례 최근 100개 id.
///    한 번에 하나 — 날아가는 동안 또 부르면 끝난 뒤 한 번 더. 지난 쪽을 받으면 그 쪽 id(100개씩).
///    물은 말 가운데 돌려주지 않은 말 = 반응 없음(칩을 지운다). 누른 말이 날아가는 동안 · 읽기가 날아간 뒤 누른 말은 늦게 온 읽기가 덮지 않는다.
///    반응 시계는 누를 때와 **답을 적을 때** 둘 다 오른다 — 누르는 동안 떠난 읽기가 답보다 늦게 와도 답을 덮지 않는다(맥 0.4.6 `touchMessageReaction` 과 같다).
///  · 누르기: 누르는 즉시 칠하고(공용 `ChatReactionRules.tap`), 답이 `ok` 면 답의 칩 · 아니면 되돌리고 한 줄. 한 말에 왕복은 하나.
///  · 함수 없음 · `not_enabled` → 이번 로그인 동안 닫는다(읽기도 멈춤). 대화를 다 닫으면 칩을 비운다. 로그아웃이면 다 비운다.
///  · 1:1 은 누른 사람 목록이 없다(둘뿐 — 내 것은 `mine` 강조).
@MainActor
@Observable
package final class MessageReactionStore {
    package enum ReadResult: Equatable, Sendable {
        /// 물은 id(소문자) → 칩. 물었는데 안 온 말은 빈 칩이다(`MessageReactionsResponse.chipsByID`).
        case ok([String: [ChatReactionChip]])
        /// 함수 없음 · not_enabled — 닫는다.
        case closed
        case failed
    }

    package struct Notice: Equatable, Sendable {
        package var text: String
        package var serial: Int
    }

    package static let noticeSeconds: TimeInterval = 2.5

    /// 서버 읽기 · 쓰기(MessagesStore 가 잇는다 · 시험은 바꿔 끼운다).
    @ObservationIgnored package var read: (@MainActor (_ peerID: String, _ ids: [String]) async -> ReadResult)?
    @ObservationIgnored package var write: (@MainActor (_ messageID: String, _ kind: ChatReactionKind, _ on: Bool) async -> ChatReactionOutcome)?
    /// 지금 열린 대화(상대 · 화면 차례 말 id — 오래된 → 새). nil = 열린 대화가 없다.
    @ObservationIgnored package var openConversation: (@MainActor () -> (peerID: String, ids: [String])?)?
    @ObservationIgnored package var sleep: @Sendable (TimeInterval) async -> Void = { seconds in
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// 이번 실행 부트의 반응 문(`GroupGates.chatReactions`).
    package var gateOpen = false
    /// 서버가 반응을 모른다고 했다 — 이번 로그인 동안 닫는다.
    package private(set) var closed = false
    /// 말 id(소문자) → 칩. 반응이 없는 말은 칸이 없다.
    package private(set) var chips: [String: [ChatReactionChip]] = [:]
    /// 반응 왕복이 날아가는 말(그 말의 칩 · 고르개 잠금).
    package private(set) var inFlight: Set<String> = []
    /// 말풍선 아래 짧은 한 줄(실패 · 닫힘 등).
    package private(set) var notice: Notice?

    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var recentReading = false
    @ObservationIgnored private var recentAgain = false
    @ObservationIgnored private var clock = 0
    @ObservationIgnored private var touched: [String: Int] = [:]
    @ObservationIgnored private var serial = 0

    package init() {}

    /// 누르기 · 읽기를 할 수 있나(문 열림 ∧ 닫히지 않음).
    package var isOpen: Bool { gateOpen && !closed }

    package static func key(_ messageID: String) -> String { messageID.lowercased() }

    package func chips(for messageID: String) -> [ChatReactionChip] { chips[Self.key(messageID)] ?? [] }
    package func isBusy(_ messageID: String) -> Bool { inFlight.contains(Self.key(messageID)) }

    /// 열린 대화의 최근 100개를 읽는다. 한 번에 하나 — 날아가는 동안 또 부르면 끝난 뒤 한 번 더(그때의 열린 대화 · 최근 id 로).
    package func refreshRecent() async {
        guard isOpen, read != nil else { return }
        if recentReading {
            recentAgain = true
            return
        }
        recentReading = true
        let generation = generation
        repeat {
            recentAgain = false
            guard let open = openConversation?(), !open.peerID.isEmpty else { break }
            let ids = Array(open.ids.suffix(MessageReactionsResponse.maxIDs))
            guard !ids.isEmpty else { break }
            await load(peerID: open.peerID, ids: ids, generation: generation)
            guard generation == self.generation else { return }
        } while recentAgain && isOpen
        recentReading = false
    }

    /// 지난 쪽을 받았다 — 그 쪽 말 id 를 100개씩 읽는다.
    package func refreshPage(peerID: String, ids: [String]) async {
        guard isOpen, read != nil, !peerID.isEmpty else { return }
        let generation = generation
        var rest = ids.filter { !$0.isEmpty }
        while !rest.isEmpty {
            let chunk = Array(rest.prefix(MessageReactionsResponse.maxIDs))
            rest.removeFirst(chunk.count)
            await load(peerID: peerID, ids: chunk, generation: generation)
            guard generation == self.generation, isOpen else { return }
        }
    }

    /// 칩 · 고르개 누르기. 끝날 때까지 기다린다(화면은 `Task` 로 부른다). 됐으면 true.
    @discardableResult
    package func react(messageID: String, kind: ChatReactionKind) async -> Bool {
        let key = Self.key(messageID)
        guard isOpen, !key.isEmpty, !inFlight.contains(key), let write else { return false }
        let generation = generation
        let before = chips[key] ?? []
        let tap = ChatReactionRules.tap(before, kind)
        set(key, tap.chips)
        inFlight.insert(key)
        touch(key)
        let outcome = await write(messageID, kind, tap.on)
        guard generation == self.generation else { return false }
        inFlight.remove(key)
        // 답(성패 상관없이)을 적을 때도 시계를 올린다 — 누르는 동안 떠난 읽기가 답보다 늦게 와도 덮지 않는다(맥 1:1 과 같다).
        touch(key)
        if case .applied(let server) = outcome {
            set(key, server)
            return true
        }
        set(key, before)
        if outcome == .closed { closed = true }
        if let text = ChatReactionNotice.text(outcome, on: tap.on) { show(text) }
        return false
    }

    /// 대화를 다 닫았다 — 칩을 비운다(다시 열면 다시 묻는다). 날아가던 답은 버린다.
    package func clear() {
        generation += 1
        if !chips.isEmpty { chips = [:] }
        if !inFlight.isEmpty { inFlight = [] }
        if notice != nil { notice = nil }
        recentReading = false
        recentAgain = false
        touched = [:]
    }

    /// 로그아웃 · 계정 바꾸기 — 다음 사람의 값이 아니다(문도 다음 부트가 다시 연다).
    package func reset() {
        clear()
        closed = false
        gateOpen = false
    }

    // MARK: 안쪽

    private func load(peerID: String, ids: [String], generation: Int) async {
        guard let read else { return }
        let startedAt = clock
        let result = await read(peerID, ids)
        guard generation == self.generation else { return }
        switch result {
        case .ok(let byID):
            var next = chips
            for id in ids.map(Self.key) where !inFlight.contains(id) && (touched[id] ?? 0) <= startedAt {
                let value = byID[id] ?? []
                next[id] = value.isEmpty ? nil : value
            }
            if next != chips { chips = next }
        case .closed:
            closed = true
        case .failed:
            break
        }
    }

    /// 그 말의 칩에 손댔다(누름 · 답을 적음) — 그 앞에 떠난 읽기는 이 말의 칩을 덮지 않는다.
    private func touch(_ key: String) {
        clock += 1
        touched[key] = clock
    }

    private func set(_ key: String, _ value: [ChatReactionChip]) {
        let stored: [ChatReactionChip]? = value.isEmpty ? nil : value
        if chips[key] != stored { chips[key] = stored }
    }

    #if DEBUG
    /// 데모 장면 전용(`-AingCheckDemoReactions`) — 문을 열고 칩을 싣는다(서버 읽기 없이).
    package func demoSeed(_ seeded: [String: [ChatReactionChip]]) {
        // 데모 서버엔 반응 읽기가 없다 — 읽기를 떼어 실어 둔 칩이 지워지지 않게 한다.
        read = nil
        closed = false
        gateOpen = true
        for (id, value) in seeded { set(Self.key(id), value) }
    }
    #endif

    private func show(_ text: String) {
        serial += 1
        let mine = serial
        notice = Notice(text: text, serial: mine)
        let sleep = sleep
        let generation = generation
        Task { @MainActor [weak self] in
            await sleep(Self.noticeSeconds)
            guard let self, generation == self.generation, self.notice?.serial == mine else { return }
            self.notice = nil
        }
    }
}

/// 반응 실패 한 줄 — 그룹 대화방 · 1:1 같은 글(안드로이드 판 13). 정지 · 조용한 시간은 지금 쓰는 메시지 글 그대로.
/// 그룹을 벗어남(`not_member`)은 아이폰에 대화방 닫힘 글이 없어 실패 글로 접고, 그룹 목록을 다시 읽는다(스토어).
package enum ChatReactionNotice {
    package static func text(_ outcome: ChatReactionOutcome, on: Bool) -> String? {
        switch outcome {
        case .suspended: MessageNoticeText.suspended
        case .blackout: MessageNoticeText.blackout
        case .notMember: on ? ChatReactionText.addFailed : ChatReactionText.removeFailed
        case .applied, .closed, .notFound, .flood, .failed: ChatReactionText.failure(outcome, on: on)
        }
    }
}

extension MessagesStore {
    /// 〔1.0.25 · 반응〕 이 말에 반응을 달 수 있나 — 문이 열렸고 · 지금 보낼 수 있는 사이(같은 그룹 · 탈퇴 아님 · 차단 아님) ·
    /// 화면에 선 서버 말(보내는 중 · 실패 자리 · 찌르기 줄은 `conversationMessages` 에 없다). 칩은 이 판정과 상관없이 그린다.
    package func canReact(peerID: String, messageID: String) -> Bool {
        guard isSignedIn, reactions.isOpen, !peerID.isEmpty, !messageID.isEmpty, !isHiddenByBlock(peerID),
              readOnlyBlock(for: peerID) == nil else { return false }
        return conversationMessages(for: peerID).contains { $0.id == messageID }
    }

    /// 열린 대화(상대 · 화면 차례 말 id).
    func openReactionConversation() -> (peerID: String, ids: [String])? {
        guard isSignedIn, let peer = openConversationPeerID, !peer.isEmpty else { return nil }
        return (peer, conversationMessages(for: peer).map(\.id))
    }

    /// 열린 대화의 반응을 다시 읽는다(이력이 왔을 때 · 실시간 `message_reaction`).
    func refreshOpenReactions() {
        guard isSignedIn, reactions.isOpen, openConversationPeerID != nil else { return }
        Task { @MainActor [weak self] in await self?.reactions.refreshRecent() }
    }

    /// 지난 쪽 말의 반응을 읽는다.
    func refreshReactions(peerID: String, page: [MessageHistoryEntry]) {
        guard isSignedIn, reactions.isOpen, !page.isEmpty else { return }
        let ids = page.map(\.id)
        Task { @MainActor [weak self] in await self?.reactions.refreshPage(peerID: peerID, ids: ids) }
    }

    /// `message_reactions` 한 번 → 읽기 결과.
    func readMessageReactions(peerID: String, ids: [String]) async -> MessageReactionStore.ReadResult {
        guard isSignedIn, !ids.isEmpty else { return .failed }
        let service = context.service
        let generation = context.generation
        do {
            let response = try await context.withMobileSessionRetry { session in
                try await service.fetchMessageReactions(accessToken: session.accessToken, peerID: peerID, ids: ids)
            }
            guard generation == context.generation else { return .failed }
            guard let response else { return .closed }
            switch response.status {
            case .ok?: return .ok(response.chipsByID(asked: ids))
            case .notEnabled?: return .closed
            default: return .failed
            }
        } catch {
            return .failed
        }
    }

    /// `message_react` 한 번 → 결과(바깥 실패 = `.failed` · 함수 없음 = `.closed`).
    func writeMessageReaction(messageID: String, kind: ChatReactionKind, on: Bool) async -> ChatReactionOutcome {
        guard isSignedIn else { return .failed }
        let service = context.service
        let generation = context.generation
        do {
            let response = try await context.withMobileSessionRetry { session in
                try await service.reactMessage(accessToken: session.accessToken, messageID: messageID, key: kind, on: on)
            }
            guard generation == context.generation else { return .failed }
            return ChatReactionRules.outcome(response)
        } catch {
            return .failed
        }
    }
}
