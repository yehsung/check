import Foundation
import Observation

// 아잉 윷놀이 스토어(YUT/SPEC.md §4) — 로비 · 방 · 판(서버 권위) · 혼자 연습판(로컬 엔진 + YutBot).
// 규약(마작 · 큐브 스토어에서 빌린 것만):
//  ① 서버 권위 — 온라인 판은 서버 state 를 그대로 그린다(낙관적 그림 없음). 연습판은 YutGameState 가 권위다.
//  ② `match` 는 서버 방 · 판 전용, 연습판은 `practice` 칸에만 산다. 화면은 `table` 한 길로 그린다.
//  ③ 늦은 응답 버리기 — 같은 판의 낮은 seq · 판이 된 id 의 forming 응답은 버린다(`applyState`).
//  ④ 창이 보일 때만 폴링(판 2초 · 방 3초 · 로비 20초). 초인종('yut')은 조회 한 번(도는 중 온 신호는 끝난 뒤 한 번 더).
//  ⑤ 문구는 `YutNoticeText` 한 곳.
//  ⑥ 창 밖 표면(메뉴바 점 · 팝오버 배너 · 캐릭터 말풍선 · 사이드바 점)은 `visibleInvites` 하나만 읽는다. 만료(방 TTL 10분)는
//     스토어 타이머가 목록에서 걷는다 — 뷰 · 라벨은 시계를 읽지 않는다.

package typealias YutStoreHost = GomokuStoreHost

/// 화면 단계.
package nonisolated enum YutScreen: Equatable, Sendable { case lobby, room, playing, finished }

/// 판 화면 한 장(연습판 · 서버 판 공통) — 뷰는 이것만 그린다.
package nonisolated struct YutTable: Equatable, Sendable {
    package var matchID: String
    package var isPractice: Bool
    package var game: YutGameState
    package var seatNames: [String]
    package var seatCharacters: [String?]
    package var seatAway: [Bool]
    package var mySeat: Int?
    /// 내 차례 · 고르기 단계에서만 찬다.
    package var legal: [YutMove]
    /// 서버 판의 지금 결정 마감(서버 ms) — 연습판은 nil.
    package var dueAtMs: Double?
    package var isVoid: Bool
    /// 자리 → 등수(끝난 판).
    package var ranks: [Int: Int]

    package init(matchID: String, isPractice: Bool, game: YutGameState, seatNames: [String], seatCharacters: [String?] = [],
                 seatAway: [Bool] = [], mySeat: Int?, legal: [YutMove], dueAtMs: Double? = nil, isVoid: Bool = false,
                 ranks: [Int: Int] = [:]) {
        self.matchID = matchID
        self.isPractice = isPractice
        self.game = game
        self.seatNames = seatNames
        self.seatCharacters = seatCharacters
        self.seatAway = seatAway
        self.mySeat = mySeat
        self.legal = legal
        self.dueAtMs = dueAtMs
        self.isVoid = isVoid
        self.ranks = ranks
    }

    package var mySide: Int? { mySeat.map { game.setup.side(ofSeat: $0) } }
    package var isMyTurn: Bool { game.winnerSide == nil && !isVoid && mySeat != nil && mySeat == game.turnSeat }
    package var isFinished: Bool { game.winnerSide != nil || isVoid }
    package func seatName(_ seat: Int) -> String { seatNames.indices.contains(seat) ? seatNames[seat] : YutNoticeText.someone }
    package func isAway(_ seat: Int) -> Bool { seatAway.indices.contains(seat) && seatAway[seat] }

    /// 편 이름: 두 편이면 색 이름, 각자면 그 자리 사람 이름.
    package func sideName(_ side: Int) -> String {
        if game.setup.teams { return YutNoticeText.teamName(side) }
        return seatName(game.setup.seats(ofSide: side).first ?? side)
    }
}

/// 혼자 연습판(나 + 컴퓨터). 기록 · 서버 없음.
package nonisolated struct YutPracticeSession: Equatable, Sendable {
    package static let idPrefix = "ai-"
    package var matchID: String
    package var game: YutGameState
    package var mySeat: Int
    package var names: [String]
    /// 마지막 움직임(화면 강조 · 소리).
    package var lastOutcome: YutMoveOutcomeSummary?
}

/// 바깥(앱)에 알릴 일 — 판 시작 · 내 차례(알까기 `AlkkagiAttention` 의 형제). 창이 안 보이거나 가려졌을 때만 낸다.
package nonisolated struct YutAttention: Equatable, Sendable {
    package enum Kind: Equatable, Sendable { case matchStarted, myTurn }

    package let kind: Kind
    package let matchID: String
    /// 상대 이름(1:1 — 내 자리가 아닌 자리의 사람). 모르면 빈 글자(이름 없는 꼴).
    package let opponentName: String

    package init(kind: Kind, matchID: String, opponentName: String) {
        self.kind = kind
        self.matchID = matchID
        self.opponentName = opponentName
    }
}

/// 화면 강조용 마지막 움직임 요약.
package nonisolated struct YutMoveOutcomeSummary: Equatable, Sendable {
    package var side: Int
    package var from: Int
    package var to: Int
    package var captured: Int
    package var bonus: Bool
}

/// 자리 카드에 잠깐 뜨는 이모지 하나.
package struct YutReactionBubble: Equatable, Sendable {
    package let id: Int
    package let face: String
}

@MainActor
@Observable
package final class YutStore {
    @ObservationIgnored package weak var host: (any YutStoreHost)?

    package internal(set) var lobby: YutLobbyResponse?
    package private(set) var match: YutMatchState? { didSet { syncMatchPlayback() } }
    package internal(set) var practice: YutPracticeSession? { didSet { syncPracticePlayback() } }
    /// 화면이 보여 주는 판과 움직임(한 번에 하나씩 — `YutPlayback`). 화면은 `table` · `playing` 만 읽는다.
    package internal(set) var playback = YutPlayback()
    /// 재생기에 이미 넣은 서버 사건 번호.
    @ObservationIgnored private var playedSeq = 0
    package internal(set) var ranking: YutRankingResponse?
    /// 자리마다 지금 떠 있는 이모지(`reactionBubble(side:in:)` 로 읽는다). 새로 오면 갈아 끼우고 `reactionShowSeconds` 뒤 걷는다.
    private var reactionBubbles: [Int: YutReactionBubble] = [:]
    /// 이모지를 지금 보낼 수 있나 — 서버가 2초 안의 두 번째를 안 받으므로 그동안 단추를 흐리게 끈다.
    package private(set) var canReact = true
    package internal(set) var notice: String?
    /// 판 중 안내를 켠 때 — 판을 다시 받으면 읽을 새(`noticeHoldSeconds`)가 지난 안내를 끈다.
    @ObservationIgnored private var noticeAt = Date.distantPast
    private static let noticeHoldSeconds: TimeInterval = 1.5
    /// 〔GGL〕 그룹 게임 잠그기 거절 고리(앱 조립이 넣는다 — `GameBlockHook`). 없으면 `game_blocked` 글이 이름 없이 그대로 보인다.
    package var gameBlockHook: GameBlockHook?
    /// 〔게임 스위치 12-12〕 서버가 이 게임을 껐다(앱이 `GameSwitchStore` 값으로 넣는다 — 계약 CONTRACT-game-switch §5).
    /// 켜지면 밖에 보이는 받은 신청이 빈다(`isHiddenBySwitch`). 판 · 관전 · 순위는 막지 않는다.
    package var isSwitchedOff = false
    /// 답을 기다리는 요청이 있다. 켜짐/꺼짐 하나로 두면 겹친 요청 가운데 먼저 끝난 쪽이 꺼 버려서 수를 센다.
    package var isWorking: Bool { actsInFlight > 0 }
    private var actsInFlight = 0
    /// 로그아웃 · 로비로 나감마다 오른다 — 그 앞에 보낸 요청의 늦은 답은 수를 건드리지 않는다.
    @ObservationIgnored private var actsEpoch = 0
    package private(set) var updateRequired = false
    package private(set) var serverMissing = false
    package private(set) var isWindowVisible = false
    /// 열린 창이 다른 창에 다 가려졌다(창 컨트롤러의 가림 통지). 가린 창은 말하지 못하니 말풍선 문이 열린다.
    package private(set) var isWindowOccluded = false
    /// 서버 시계 − 기기 시계(ms).
    package private(set) var serverClockOffsetMs: Double = 0
    /// 차단해서 화면에서 걷어낸 사람(소문자 user id — 소유자 `blockHiddenPeerIDs` 의 거울). 서버도 다음 조회부터 빼지만 화면은 기다리지 않는다.
    package var hiddenPeerIDs: Set<String> = []

    // 앱이 잇는 문(CheckApp.wireYut).
    @ObservationIgnored package var presentWindow: (() -> Void)?
    @ObservationIgnored package var dismissWindow: (() -> Void)?
    @ObservationIgnored package var onMatchFinished: (() -> Void)?
    @ObservationIgnored package var onInviteArrived: ((YutRoom) -> Void)?
    /// 판 시작 · 내 차례 — 창이 안 보이거나 가려졌을 때만(`attentionDoorIsOpen`). 앱이 캐릭터 말풍선으로 잇는다.
    @ObservationIgnored package var onAttention: ((YutAttention) -> Void)?

    // 시험이 바꾸는 박자.
    @ObservationIgnored package var pollStepSeconds: Double = 2
    @ObservationIgnored package var lobbyPollSeconds: Double = 20
    /// 컴퓨터가 앞 움직임이 **다 끝난 뒤** 쉬는 짧은 사이(움직임 시간은 여기 없다 — 재생기가 잰다).
    @ObservationIgnored package var practiceDelaySeconds: Double = 0.35
    @ObservationIgnored package var practiceRoll: () -> Int = { Int.random(in: 0..<16) }
    @ObservationIgnored package var clock: () -> Date = { Date() }
    /// 움직임 재생 시계 — 뒤로 가지 않는 단조 시계(초). 벽시계로 재면 기기 시각이 뒤로 바뀌거나 멈춘 동안 움직임이 안 끝나 판이 선다
    /// (12-22 시뮬레이터 · 에뮬레이터 손가락 한 판에서 잡음 — 데모 · 계측 앱은 벽시계를 세워 둔다).
    @ObservationIgnored package var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    package var playNow: Date { Date(timeIntervalSinceReferenceDate: uptime()) }
    /// 이모지가 떠 있는 시간.
    @ObservationIgnored package var reactionShowSeconds: Double = 2.5
    /// 서버 쿨다운(2초)에 오가는 시간의 흔들림을 더한 값 — 딱 2초면 두 번째가 서버에서 버려질 수 있다.
    @ObservationIgnored package var reactionCooldownSeconds: Double = 2.3
    /// [돌아왔어요]가 `stale` 로 돌아왔을 때 한 번 더 보내기까지 쉬는 시간.
    @ObservationIgnored package var comeBackRetrySeconds: Double = 0.3
    /// 처음 볼 때 이보다 오래된 이모지는 안 띄운다(서버는 최근 10초를 싣는다 — 늦게 연 화면에 지난 것이 뜨지 않게).
    package nonisolated static let reactionStaleSeconds: Double = 6

    @ObservationIgnored var resetGeneration = 0
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored var botTask: Task<Void, Never>?
    @ObservationIgnored private var signalRunning = false
    @ObservationIgnored private var signalAgain = false
    @ObservationIgnored private var seenInviteIDs: Set<String> = []
    @ObservationIgnored private var finishedSeen: Set<String> = []
    @ObservationIgnored private var announcedMatchIDs: Set<String> = []
    @ObservationIgnored private var lastLobbyAt: Date?
    @ObservationIgnored private var inviteExpiryTask: Task<Void, Never>?
    @ObservationIgnored private var reactionMatchID: String?
    @ObservationIgnored private var seenReactions: Set<String> = []
    @ObservationIgnored private var reactionSerial = 0
    /// [돌아왔어요] · [나가기]를 누를 때마다 오른다 — 앞 누름의 다시 보내기를 거둔다.
    @ObservationIgnored private var comeBackSerial = 0

    package init() {}

    package func attach(host: any YutStoreHost) {
        self.host = host
    }

    // MARK: 파생

    package var isPractice: Bool { practice != nil }

    package var screen: YutScreen {
        if let practice { return practice.game.winnerSide == nil ? .playing : .finished }
        guard let match else { return .lobby }
        if match.isForming { return .room }
        if match.isActive { return .playing }
        if match.isFinished { return .finished }
        return .lobby
    }

    /// 지금 그릴 판 — 보이는 창이면 재생기가 보여 주는 판(움직임이 끝나야 다음 판으로 간다), 아니면 진짜 판.
    package var table: YutTable? {
        guard let actual = actualTable else { return nil }
        guard isWindowVisible, let shown = playback.shown, shown.matchID == actual.matchID else { return actual }
        return shown
    }

    /// 지금 보여 주는 움직임(없으면 nil).
    package var playing: YutPlaying? { isWindowVisible ? playback.playing : nil }

    /// 결과 덮개를 띄워도 되나 — 마지막 말이 다 나간 뒤.
    package var showsResult: Bool { table?.isFinished == true && (!isWindowVisible || playback.isIdle) }

    /// 지금 누를 수 있나(줄 선 걸음이 없고 움직임이 멈췄다).
    package var acceptsInput: Bool { !isWindowVisible || playback.acceptsInput(now: playNow) }

    /// 진짜 판(연습판이 있으면 연습판) — 규칙 · 서버의 지금 값.
    package var actualTable: YutTable? {
        if let practice { return Self.table(practice: practice) }
        guard let match, !match.isForming, !match.isClosedRoom, let game = match.gameState else { return nil }
        return Self.table(match: match, game: game)
    }

    /// 받은 초대(창 로비 · 메뉴바 점 · 팝오버 배너 · 말풍선 · 사이드바 점이 모두 이것 하나). 지금 앉은 방은 뺀다 — 방금 수락한
    /// 방이 다음 로비 조회 전까지 배너에 남지 않게. 만료는 `pruneExpiredInvites` 가 목록에서 걷는다(여기서 시계를 읽지 않는다).
    /// 〔게임 스위치〕 스위치가 이 게임을 숨기면 비어 있다(`isHiddenBySwitch`).
    package var visibleInvites: [YutRoom] {
        if isHiddenBySwitch { return [] }
        let seated = match?.id.lowercased()
        return (lobby?.invites ?? []).filter { room in
            if let seated, room.id.lowercased() == seated { return false }
            return !isHiddenHost(room)
        }
    }
    /// 들어갈 수 있는 공개 방(차단한 방장의 방은 뺀다).
    package var visiblePublicRooms: [YutRoom] { (lobby?.publicRooms ?? []).filter { !isHiddenHost($0) } }
    /// 부를 사람(차단한 사람은 뺀다). 〔GGL §6-1〕 이 게임을 못 하는 사람(`gameBlocked`)은 빼지 않고 **맨 뒤로** — 나머지 차례는 서버 그대로
    /// (안드로이드 판 14 `YutStore.visibleUsers` 와 같다).
    package var visibleUsers: [YutPerson] {
        let users = (lobby?.users ?? []).filter { person in !hiddenPeerIDs.contains((person.userId ?? "").lowercased()) }
        return users.filter { $0.gameBlocked != true } + users.filter { $0.gameBlocked == true }
    }
    private func isHiddenHost(_ room: YutRoom) -> Bool {
        guard !hiddenPeerIDs.isEmpty, let host = room.host?.userId?.lowercased() else { return false }
        return hiddenPeerIDs.contains(host)
    }
    package var hasIncomingInvite: Bool { !visibleInvites.isEmpty }
    /// 〔게임 스위치〕 스위치가 지금 이 게임을 숨기는가 — 꺼짐 ∧ 내 판이 흐르지 않음(앉은 방(모으는 중) · 판 · 연습판). 받은 초대(배너 · 메뉴바 점 · 말풍선 ·
    /// 사이드바 점 · 창 로비)가 이 값 하나로 빈다. 허브 칸 · 사이드바 문도 이 값으로 거르면 된다(하던 판은 끝까지 — 계약 §5).
    package var isHiddenBySwitch: Bool { isSwitchedOff && !(practice != nil || (match.map { $0.isForming || $0.isActive } ?? false)) }
    /// 서버 시계 추정(ms) — 배너 · 말풍선의 만료 판정이 같은 시계를 쓴다.
    package var estimatedServerNowMs: Double { clock().timeIntervalSince1970 * 1000 + serverClockOffsetMs }
    /// 확성기 배너를 미룰 판인가 — 내 자리가 있는 서버 판이 진행 중(결정마다 15초). 연습판은 미루지 않는다(마작 꼴).
    package var defersMegaphoneBanner: Bool {
        guard let match, match.isActive else { return false }
        return match.mySeat != nil
    }
    package var myUserID: String? { host?.session?.userID.lowercased() }

    /// 방 화면의 방(forming state 먼저, 없으면 로비 me.room).
    package var shownRoom: YutMatchState? {
        if let match, match.isForming { return match }
        return nil
    }

    package var isHostOfRoom: Bool {
        guard let room = shownRoom, let me = myUserID else { return false }
        return room.host?.userId?.lowercased() == me
    }

    /// 내 결정 마감까지 남은 초(서버 판 · 내 차례).
    package func secondsLeft(now: Date) -> Int? {
        guard let table, table.isMyTurn, let due = table.dueAtMs else { return nil }
        let local = due - serverClockOffsetMs
        return max(0, Int(((local - now.timeIntervalSince1970 * 1000) / 1000).rounded(.up)))
    }

    nonisolated static func table(practice: YutPracticeSession) -> YutTable {
        let g = practice.game
        let legal = g.winnerSide == nil && g.turnSeat == practice.mySeat ? g.legalMoves() : []
        var ranks: [Int: Int] = [:]
        if let w = g.winnerSide {
            let order = (0..<g.setup.sides).sorted { a, b in
                if (a == w) != (b == w) { return a == w }
                if g.outCount(side: a) != g.outCount(side: b) { return g.outCount(side: a) > g.outCount(side: b) }
                return g.progress(side: a) > g.progress(side: b)
            }
            for seat in 0..<g.setup.players {
                ranks[seat] = (order.firstIndex(of: g.setup.side(ofSeat: seat)) ?? 0) + 1
            }
        }
        return YutTable(matchID: practice.matchID, isPractice: true, game: g, seatNames: practice.names,
                        seatCharacters: Array(repeating: nil, count: g.setup.players),
                        seatAway: Array(repeating: false, count: g.setup.players), mySeat: practice.mySeat,
                        legal: legal, ranks: ranks)
    }

    nonisolated static func table(match: YutMatchState, game: YutGameState) -> YutTable {
        let players = game.setup.players
        var names: [String] = []
        var chars: [String?] = []
        var away: [Bool] = []
        var ranks: [Int: Int] = [:]
        for seat in 0..<players {
            let row = match.seat(seat)
            names.append(row?.user?.name ?? YutNoticeText.someone)
            chars.append(row?.user?.character)
            away.append(row?.away ?? false)
            if let r = row?.finalRank { ranks[seat] = r }
        }
        let legal: [YutMove] = match.isMyTurn ? (match.legal ?? []).compactMap { w in
            guard let t = w.throwValue else { return nil }
            return YutMove(result: t, piece: w.piece, to: w.to, toPrev: w.toPrev ?? -1, group: w.group ?? [w.piece],
                           captures: w.captures ?? [], stacksWith: w.stacks ?? [])
        } : []
        return YutTable(matchID: match.id, isPractice: false, game: game, seatNames: names, seatCharacters: chars,
                        seatAway: away, mySeat: match.mySeat, legal: legal, dueAtMs: match.isActive ? match.dueAtMs : nil,
                        isVoid: match.isVoid, ranks: ranks)
    }

    // MARK: 창

    package func openWindow() {
        presentWindow?()
        windowDidShow()
    }

    /// 말풍선 문 — 창이 안 보이거나 가려졌다(화면이 이미 말하고 있으면 닫힘).
    package var attentionDoorIsOpen: Bool { !(isWindowVisible && !isWindowOccluded) }

    /// 창 가림 통지(창 컨트롤러). 보이는 창에서만 뜻이 있다.
    package func windowOcclusionDidChange(visible: Bool) {
        let was = isWindowOccluded
        isWindowOccluded = isWindowVisible && !visible
        // 가려진 동안(폰: 앱을 나간 동안) 움직임은 멈춘다. 돌아오면 하던 것을 처음부터 — 못 본 채 지나가지 않게.
        if isWindowOccluded { stopPlayback() } else if was { resumePlayback() }
    }

    package func windowDidShow() {
        let wasPaused = !isWindowVisible || isWindowOccluded
        isWindowVisible = true
        isWindowOccluded = false
        startPolling()
        Task { await refreshAll() }
        if wasPaused { resumePlayback() } else { startPlaybackIfNeeded() }
    }

    /// 최소화 — 폴링 · 컴퓨터만 멈춘다(판은 그대로).
    package func windowDidHide() {
        isWindowVisible = false
        isWindowOccluded = false
        pollTask?.cancel()
        pollTask = nil
        botTask?.cancel()
        botTask = nil
    }

    /// 창 닫힘. 사용자가 닫았고 서버 판이 진행 중이면 자리 비움(Y-15 — 기권 아님). 연습판은 컴퓨터가 멈춘다.
    package func windowDidClose(byUser: Bool) {
        isWindowVisible = false
        isWindowOccluded = false
        pollTask?.cancel()
        pollTask = nil
        botTask?.cancel()
        botTask = nil
        if byUser, let match, match.isActive, match.mySeat != nil {
            Task { await leaveMatch() }
        }
    }

    // MARK: 공용 호출

    /// 세션 가드 → 세대 캡처 → withSessionRetry → 세대 대조. nil = 버린 결과.
    func perform<T: Sendable>(
        _ operation: @escaping @Sendable (SupabaseWorkService, String) async throws -> T
    ) async -> Result<T, any Error>? {
        guard let host, host.session != nil else { return nil }
        let sessionGeneration = host.sessionGeneration
        let generation = resetGeneration
        let service = host.service
        do {
            let value = try await host.withSessionRetry { session in
                try await operation(service, session.accessToken)
            }
            guard host.sessionGeneration == sessionGeneration, generation == resetGeneration else { return nil }
            return .success(value)
        } catch {
            guard host.sessionGeneration == sessionGeneration, generation == resetGeneration else { return nil }
            if error is CancellationError || (error as? URLError)?.code == .cancelled { return nil }
            if case .cancelled = host.classifyAuthError(error) { return nil }
            return .failure(error)
        }
    }

    private func noteFailure(_ error: any Error) {
        noticeAt = clock()
        if (error as? SupabaseWorkServiceError) == .databaseSchemaMissing {
            serverMissing = true
            notice = YutNoticeText.serverMissing
        } else {
            notice = YutNoticeText.checkConnection
        }
    }

    private func noteServerNow(_ ms: Double?) {
        guard let ms else { return }
        serverClockOffsetMs = ms - clock().timeIntervalSince1970 * 1000
    }

    /// 쓰기 응답 하나를 받는다: 상태 문구 · state 적용.
    @discardableResult
    private func handle(_ result: Result<YutActionResponse, any Error>?) -> YutActionResponse? {
        guard let result else { return nil }
        switch result {
        case .failure(let error):
            noteFailure(error)
            return nil
        case .success(let response):
            noteServerNow(response.serverNowMs)
            if response.status == .unsupportedClient || response.status == .outdated { updateRequired = true }
            if let line = YutNoticeText.status(response.status) {
                noticeAt = clock()
                notice = gameBlockHook.map { $0.resolve(line, game: GameBlockKey.yut) } ?? line
            } else if response.status == .ok { notice = nil }
            if let state = response.state { applyState(state) }
            return response
        }
    }

    // MARK: 로비

    package func refreshAll() async {
        await refreshLobby()
        if let id = match?.id ?? lobby?.me?.room?.id ?? lobby?.me?.activeMatchId {
            await refreshState(matchID: id)
        }
    }

    package func refreshLobby() async {
        guard let result = await perform({ service, token in try await service.yutLobby(accessToken: token) }) else { return }
        switch result {
        case .failure(let error):
            noteFailure(error)
        case .success(let response):
            lastLobbyAt = clock()
            noteServerNow(response.serverNowMs)
            if response.status == .unsupportedClient { updateRequired = true; return }
            guard response.status == .ok else { return }
            serverMissing = false
            lobby = response
            pruneExpiredInvites()
            // 처음 본 초대만 알린다(살아 있는 것만 — 만료 · 내가 앉은 방은 본 것으로만 적는다).
            for room in response.invites ?? [] where seenInviteIDs.insert(room.id).inserted {
                if visibleInvites.contains(where: { $0.id == room.id }) { onInviteArrived?(room) }
            }
            if match == nil, practice == nil, let active = response.me?.activeMatchId ?? response.me?.room?.id {
                await refreshState(matchID: active)
            }
        }
    }

    /// 만료된 받은 초대를 목록에서 걷고, 남은 것 가운데 가장 이른 만료에 다시 깨어난다(창이 닫혀 있어도 — 점 · 배너가 스스로 내려가게).
    package func pruneExpiredInvites() {
        inviteExpiryTask?.cancel()
        inviteExpiryTask = nil
        guard var current = lobby, let invites = current.invites, !invites.isEmpty else { return }
        let nowMs = estimatedServerNowMs
        let alive = invites.filter { ($0.expiresAtMs ?? .infinity) > nowMs }
        if alive != invites {
            current.invites = alive
            lobby = current
        }
        guard let next = alive.compactMap(\.expiresAtMs).min() else { return }
        let wait = max(0.05, (next - nowMs) / 1000 + 0.25)
        let generation = resetGeneration
        inviteExpiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self, self.resetGeneration == generation else { return }
            self.pruneExpiredInvites()
        }
    }

    package func refreshLobbyIfStale() {
        guard let last = lastLobbyAt else { Task { await refreshLobby() }; return }
        if clock().timeIntervalSince(last) > lobbyPollSeconds { Task { await refreshLobby() } }
    }

    package func loadRanking() async {
        guard let result = await perform({ service, token in try await service.yutRanking(accessToken: token) }) else { return }
        if case .success(let response) = result, response.status == .ok { ranking = response }
    }

    package func createRoom(isPublic: Bool) async {
        await act { service, token in try await service.yutCreate(accessToken: token, isPublic: isPublic) }
    }

    package func invite(userID: String) async {
        guard let id = shownRoom?.id else { return }
        await act { service, token in try await service.yutInvite(accessToken: token, matchID: id, userID: userID) }
    }

    package func join(roomID: String) async {
        practice = nil
        await act { service, token in try await service.yutJoin(accessToken: token, matchID: roomID) }
        await refreshLobby()
    }

    package func decline(roomID: String) async {
        await act { service, token in try await service.yutDecline(accessToken: token, matchID: roomID) }
        await refreshLobby()
    }

    /// 방에서 나가기(방장이면 방 닫기).
    package func leaveRoom() async {
        guard let id = shownRoom?.id else { return }
        await act { service, token in try await service.yutLeave(accessToken: token, matchID: id) }
        match = nil
        forgetActs()
        await refreshLobby()
    }

    package func start() async {
        guard let id = shownRoom?.id else { return }
        await act { service, token in try await service.yutStart(accessToken: token, matchID: id) }
    }

    /// 판 중 나가기 = 자리 비움(Y-15).
    package func leaveMatch() async {
        guard let id = match?.id, match?.isActive == true else { return }
        comeBackSerial += 1   // 나간 사람을 [돌아왔어요] 다시 보내기가 판으로 되돌리지 않게
        await act { service, token in try await service.yutLeave(accessToken: token, matchID: id) }
    }

    /// [돌아왔어요]. 서버는 다른 요청이 판을 잡고 있으면 기다리지 않고 `stale` 과 지금 판만 돌려준다(두 사람이 같은 순간에 누를 때).
    /// 그때 내 자리가 아직 비움이면 잠깐 뒤 **한 번만** 더 보낸다(세 기기 같은 규칙). 그래도 안 되면 단추가 남아 있다.
    /// 기다리는 사이는 `act` 밖이라 다른 단추가 잠기지 않는다. 그사이 [나가기] · 다시 누름 · 로그아웃이면 보내지 않는다.
    /// 다른 요청의 답을 기다리는 중(`isWorking`)이어도 안 보낸다 — 먼저 판을 잡으면 그 던지기가 `stale` 로 버려지고, 던지기가 가면 비움도 풀린다.
    package func comeBack() async {
        guard let id = match?.id, match?.isActive == true else { return }
        comeBackSerial += 1
        let serial = comeBackSerial
        let generation = resetGeneration
        let first = await act { service, token in try await service.yutBack(accessToken: token, matchID: id) }
        guard first?.status == .stale, isStillAway(matchID: id) else { return }
        guard (try? await Task.sleep(for: .seconds(comeBackRetrySeconds))) != nil else { return }
        guard serial == comeBackSerial, generation == resetGeneration, !isWorking, isStillAway(matchID: id) else { return }
        await act { service, token in try await service.yutBack(accessToken: token, matchID: id) }
    }

    /// 그 판이 아직 진행 중이고 내 자리가 비움인가.
    private func isStillAway(matchID: String) -> Bool {
        guard let match, match.id == matchID, match.isActive, let seat = match.mySeat else { return false }
        return match.seats?.first { $0.seatNo == seat }?.away == true
    }

    // MARK: 이모지 — 누른 사람 자리 카드에 잠깐 뜬다(내 것은 누르자마자, 상대 것은 초인종 · 폴링 조회로)

    /// `act` 로 보내지 않는다 — 이모지를 보내는 동안 [윷 던지기]가 꺼지면 안 된다.
    package func react(_ key: String) async {
        guard canReact, let match, match.isActive, let seat = match.mySeat, let face = YutWire.reactionFaces[key] else { return }
        let id = match.id
        let generation = resetGeneration
        canReact = false
        let cooldown = reactionCooldownSeconds
        let sincePress = Task { _ = try? await Task.sleep(for: .seconds(cooldown)) }
        adoptReactions(matchID: id)
        let shown = showReaction(face, seat: seat)
        let result = await perform { service, token in try await service.yutReact(accessToken: token, matchID: id, key: key) }
        // 누른 뒤 2.3초와 답을 받은 뒤 2초 가운데 늦은 쪽에 켠다 — 서버는 받은 때부터 2초를 재서, 늦게 닿은 첫 것 뒤의 두 번째를 버린다.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, cooldown - 0.3)))
            await sincePress.value
            guard let self, generation == self.resetGeneration else { return }
            self.canReact = true
        }
        handle(result)
        if case .success(let response)? = result, response.status == .ok { return }
        // 안 갔으면 내 화면에만 남겨 두지 않는다. 까닭은 안내 한 줄로 잠깐 — 차례 글을 계속 덮지 않게 걷는다.
        if reactionBubbles[seat]?.id == shown { reactionBubbles[seat] = nil }
        guard let failed = notice else { return }
        Task { [weak self, reactionShowSeconds] in
            try? await Task.sleep(for: .seconds(reactionShowSeconds))
            guard let self, generation == self.resetGeneration, self.notice == failed else { return }
            self.notice = nil
        }
    }

    /// 그 편 카드에 띄울 이모지(같은 편이 둘이면 나중 것). 연습판에는 없다.
    package func reactionBubble(side: Int, in table: YutTable) -> YutReactionBubble? {
        guard !table.isPractice, reactionMatchID == table.matchID else { return nil }
        return table.game.setup.seats(ofSide: side).compactMap { reactionBubbles[$0] }.max { $0.id < $1.id }
    }

    /// 서버 판에 실린 최근 이모지에서 처음 보는 상대 것만 띄운다(내 것은 누를 때 이미 띄웠다).
    private func noteReactions(in state: YutMatchState) {
        adoptReactions(matchID: state.id)
        for row in (state.reactions ?? []).sorted(by: { ($0.atMs ?? 0) < ($1.atMs ?? 0) }) {
            guard let seat = row.seatNo, seat != state.mySeat, let face = YutWire.reactionFaces[row.key],
                  seenReactions.insert("\(seat)#\(row.key)#\(Int64(row.atMs ?? 0))").inserted else { continue }
            if let at = row.atMs, estimatedServerNowMs - at > Self.reactionStaleSeconds * 1000 { continue }
            showReaction(face, seat: seat)
        }
    }

    private func adoptReactions(matchID: String) {
        guard reactionMatchID != matchID else { return }
        reactionMatchID = matchID
        seenReactions = []
        reactionBubbles = [:]
    }

    @discardableResult
    private func showReaction(_ face: String, seat: Int) -> Int {
        reactionSerial += 1
        let id = reactionSerial
        reactionBubbles[seat] = YutReactionBubble(id: id, face: face)
        Task { [weak self, reactionShowSeconds] in
            try? await Task.sleep(for: .seconds(reactionShowSeconds))
            guard let self, self.reactionBubbles[seat]?.id == id else { return }
            self.reactionBubbles[seat] = nil
        }
        return id
    }

    /// 끝난 판 화면에서 로비로.
    package func backToLobby() {
        botTask?.cancel()
        botTask = nil
        practice = nil
        if let match, !match.isForming { self.match = nil }
        forgetActs()
        Task { await refreshLobby() }
    }

    @discardableResult
    private func act(
        _ operation: @escaping @Sendable (SupabaseWorkService, String) async throws -> YutActionResponse
    ) async -> YutActionResponse? {
        let epoch = actsEpoch
        actsInFlight += 1
        defer { if epoch == actsEpoch { actsInFlight -= 1 } }
        return handle(await perform(operation))
    }

    /// 떠난 화면의 요청은 더 기다리지 않는다 — 늦은 답(길면 30초) 때문에 다음 화면의 단추가 잠겨 있지 않게.
    private func forgetActs() {
        actsEpoch += 1
        actsInFlight = 0
    }

    // MARK: 판

    package func refreshState(matchID: String? = nil) async {
        guard let id = matchID ?? match?.id, !id.hasPrefix(YutPracticeSession.idPrefix) else { return }
        let since = 0
        guard let result = await perform({ service, token in try await service.yutState(accessToken: token, matchID: id, sinceSeq: since) })
        else { return }
        switch result {
        case .failure(let error):
            noteFailure(error)
        case .success(let response):
            noteServerNow(response.serverNowMs)
            if response.status == .notFound, match?.id == id { match = nil; return }
            if let state = response.state { applyState(state) }
            // 판을 다시 받았으면 지난 안내(연결 확인 등)를 걷는다 — 폰은 이 줄이 차례 글을 덮는다. 새 판이 필요하다는 안내는 남긴다.
            if notice != nil, !updateRequired, match?.isActive == true, clock().timeIntervalSince(noticeAt) >= Self.noticeHoldSeconds { notice = nil }
        }
    }

    /// 윷 던지기(연습판이면 로컬).
    package func throwSticks() async {
        if practice != nil { practiceThrow(); return }
        guard acceptsInput, let match, match.isMyTurn, match.phase == "throw" else { return }
        let id = match.id, seq = match.seq
        await act { service, token in try await service.yutThrow(accessToken: token, matchID: id, seq: seq) }
    }

    /// 움직임 하나(연습판이면 로컬).
    package func choose(_ move: YutMove) async {
        if practice != nil { practiceMove(move); return }
        guard acceptsInput, let match, match.isMyTurn, match.phase == "move" else { return }
        let id = match.id, seq = match.seq
        await act { service, token in
            try await service.yutMove(accessToken: token, matchID: id, seq: seq, result: move.result.rawValue, piece: move.piece)
        }
    }

    package enum ApplyOutcome: Equatable, Sendable { case applied, ignored }

    /// 서버 state 적용(가드 ③). 연습판 id 는 받지 않는다.
    @discardableResult
    package func applyState(_ state: YutMatchState) -> ApplyOutcome {
        guard !state.id.hasPrefix(YutPracticeSession.idPrefix) else { return .ignored }
        if let current = match, current.id == state.id {
            if state.seq < current.seq { return .ignored }
            if !current.isForming, state.isForming { return .ignored }
        }
        let old = match?.id == state.id ? match : nil
        let wasFinished = old?.isFinished == true
        match = state
        noteReactions(in: state)
        noteAttention(old: old, next: state)
        if state.isClosedRoom {
            match = nil
            Task { await refreshLobby() }
        }
        if state.isFinished, !wasFinished, !finishedSeen.contains(state.id) {
            finishedSeen.insert(state.id)
            if !state.isVoid { onMatchFinished?() }
        }
        return .applied
    }

    /// 판 시작(판 id 마다 한 번) · 내 차례로 **들어설 때** 한 번. 문이 닫혀 있으면(창이 보이고 안 가려짐) 내지 않는다 —
    /// 화면이 이미 말한다. 윷 · 모의 덤 던지기처럼 내 차례가 이어지는 동안은 다시 내지 않는다.
    private func noteAttention(old: YutMatchState?, next: YutMatchState) {
        guard next.isActive, next.mySeat != nil else { return }
        let opponent = Self.opponentName(in: next)
        if announcedMatchIDs.insert(next.id).inserted {
            if attentionDoorIsOpen {
                onAttention?(YutAttention(kind: .matchStarted, matchID: next.id, opponentName: opponent))
            }
        } else if next.isMyTurn, old?.isMyTurn != true, attentionDoorIsOpen {
            onAttention?(YutAttention(kind: .myTurn, matchID: next.id, opponentName: opponent))
        }
    }

    /// 1:1 상대 이름(내 자리가 아닌 첫 자리). 모르면 빈 글자.
    package static func opponentName(in state: YutMatchState) -> String {
        let other = (state.seats ?? []).first { $0.seatNo != state.mySeat }
        return (other?.user?.displayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 알림이 아직 사실인가(순수 판정 — 말풍선을 띄우기 직전에 다시 본다). 같은 판이 진행 중이고 문이 열려 있어야 하며,
    /// 차례 알림은 아직 내 차례여야 한다.
    package func attentionIsCurrent(_ attention: YutAttention) -> Bool {
        guard attentionDoorIsOpen, let match, match.id == attention.matchID, match.isActive else { return false }
        switch attention.kind {
        case .matchStarted: return true
        case .myTurn: return match.isMyTurn
        }
    }

    // MARK: 재생 — 한 번에 한 움직임

    private func syncPracticePlayback() {
        guard practice != nil else {
            if playback.target?.isPractice == true { playback.reset(to: nil) }
            return
        }
        if let table = actualTable { feed([table]) }
    }

    private func syncMatchPlayback() {
        guard practice == nil else { return }
        guard let match, let table = actualTable else { playback.reset(to: nil); playedSeq = 0; return }
        if let base = playback.target, base.matchID == table.matchID {
            feed(YutPlayback.steps(from: base, to: table, events: match.events ?? [], after: playedSeq))
        } else {
            playback.reset(to: table)
        }
        playedSeq = match.seq
    }

    private func feed(_ tables: [YutTable]) {
        playback.push(tables, now: playNow)
        startPlaybackIfNeeded()
    }

    private func resumePlayback() {
        playback.restart(now: playNow)
        startPlaybackIfNeeded()
    }

    /// 화면이 알려 주는 '움직임 줄이기' 설정.
    package func setReducesMotion(_ on: Bool) {
        if playback.reducesMotion != on { playback.reducesMotion = on }
    }

    /// 화면에서 말을 골랐다 — 깔린 윷가락을 바로 걷는다.
    package func didPickPiece() { playback.finishReading(now: playNow) }

    func stopPlayback() {
        botTask?.cancel()
        botTask = nil
    }

    /// 재생 박자 하나 — 움직임이 끝날 때까지 기다렸다 다음 것을, 다 보여 줬으면 컴퓨터의 다음 걸음을 시작한다(이미 돌고 있으면 그대로).
    /// 안 보이는 창은 재생하지 않는다(`practiceDelaySeconds == 0` 은 시험의 빠른 판).
    func startPlaybackIfNeeded() {
        guard botTask == nil, (isWindowVisible && !isWindowOccluded) || practiceDelaySeconds == 0 else { return }
        guard !playback.isIdle || practiceBotShouldPlay else { return }
        let generation = resetGeneration
        botTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, generation == self.resetGeneration else { return }
                if self.isWindowVisible, let left = self.playback.secondsLeft(now: self.playNow) {
                    if left > 0 {
                        try? await Task.sleep(for: .seconds(max(left, 0.005)))
                        guard !Task.isCancelled else { return }
                    }
                    self.playback.advance(now: self.playNow)
                    continue
                }
                guard self.practiceBotShouldPlay else { break }
                try? await Task.sleep(for: .seconds(self.practiceDelaySeconds))
                guard !Task.isCancelled, generation == self.resetGeneration else { return }
                // 쉬는 사이 새 움직임이 들어왔으면 그것부터.
                if self.isWindowVisible, !self.playback.isIdle { continue }
                self.practiceBotStep()
            }
            guard !Task.isCancelled else { return }
            self?.botTask = nil
        }
    }

    // MARK: 초인종 · 폴링

    /// 실시간 'yut' 신호 — 조회 한 번(겹친 신호는 끝난 뒤 한 번 더).
    package func handleSignal() {
        if signalRunning { signalAgain = true; return }
        signalRunning = true
        Task {
            repeat {
                signalAgain = false
                if let match, match.isForming || match.isActive {
                    await refreshState()
                } else {
                    await refreshLobby()
                }
            } while signalAgain
            signalRunning = false
        }
    }

    /// 소켓이 다시 붙었다 · 맥이 깨어났다(전송자 없는 맥) — 끊긴 사이 온 초대와 넘어간 차례를 초인종과 같은 조회 한 번으로 따라잡는다.
    package func realtimeDidJoin() { handleSignal() }
    package func systemDidWake() { handleSignal() }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let step = self.match?.isActive == true ? self.pollStepSeconds : self.pollStepSeconds * 1.5
                try? await Task.sleep(for: .seconds(step))
                guard !Task.isCancelled, self.isWindowVisible else { return }
                if let match = self.match, match.isForming || match.isActive {
                    await self.refreshState()
                } else if self.practice == nil {
                    self.refreshLobbyIfStale()
                }
            }
        }
    }

    /// 로그아웃 · 계정 바꿈.
    package func reset() {
        resetGeneration += 1
        pollTask?.cancel()
        pollTask = nil
        inviteExpiryTask?.cancel()
        inviteExpiryTask = nil
        botTask?.cancel()
        botTask = nil
        lobby = nil
        match = nil
        practice = nil
        ranking = nil
        notice = nil
        forgetActs()
        updateRequired = false
        serverMissing = false
        playback.reset(to: nil)
        playedSeq = 0
        seenInviteIDs = []
        finishedSeen = []
        announcedMatchIDs = []
        lastLobbyAt = nil
        reactionMatchID = nil
        seenReactions = []
        reactionBubbles = [:]
        canReact = true
        isWindowOccluded = false
    }
}
