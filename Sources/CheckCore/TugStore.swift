import Foundation
import Observation
import OSLog

// 아잉 줄다리기 스토어(tug/SPEC.md §3) — 로비 · 신청 · 창 밖 표면 · 서버 판(보고 · 방송) · 연습판(TugBot).
// 규약(1:1 대결 스토어 다섯 규칙 · 윷 스토어에서 빌린 것):
//  ① 서버 권위 — 승패 · 루비는 서버 state 만. 판 중 내 줄 힘은 내 누름 장부로 곧바로, 상대 힘은 방송(표시 전용) · 보고 응답 중 긴 쪽.
//  ② 판 시계는 **단조 시계**(`uptime`). 시작 시각은 서버 `start_at_ms` 를 처음 안 순간 한 번 단조 시각으로 굳힌다(판 중 시계 보정이 박자를 흔들지 않게).
//  ③ 늦은 응답 버리기 — 같은 판의 낮은 seq · 끝난 판의 진행 중 응답은 버린다(`applyState`).
//  ④ 창이 보이고 안 가려졌을 때만 판 밖 폴링(로비 20초 · 보낸 신청 3초). 판 중 조회는 보고 응답이 대신한다. 초인종('tug')은 조회 한 번.
//  ⑤ 창 밖 표면(메뉴바 점 · 팝오버 배너 · 캐릭터 말풍선 · 사이드바 점)은 `visibleInvites` 하나만 읽는다. 만료는 스토어 타이머가 걷는다.
//  ⑥ 문구는 `TugNoticeText` 한 곳.

package typealias TugStoreHost = GomokuStoreHost

/// 화면 단계.
package nonisolated enum TugScreen: Equatable, Sendable { case lobby, waiting, countdown, playing, finished }

package nonisolated enum TugOutcome: Equatable, Sendable { case win, loss, draw }

/// 판 하나(서버 판 · 연습판 공통) — 화면은 `snapshot(at:)` 으로 읽는다.
package nonisolated struct TugMatch: Equatable, Sendable {
    package static let practicePrefix = "ai-"

    package var id: String
    package var isPractice: Bool
    package var practiceLevel: TugBotLevel?
    package var stake: Int
    package var opponentID: String
    package var opponentName: String
    package var opponentCharacter: String?
    /// 서버 시각(ms). 시작 전 nil.
    package var startAtServerMs: Double?
    package var readyDeadlineServerMs: Double?
    package var meReady: Bool
    package var opponentReady: Bool
    /// 서버가 아는 내 seq · 박자(앞부분 고정 — 보고는 이 앞부분 위에 붙인다. 앱을 다시 켜도 판이 이어지게).
    package var mySeq: Int
    package var myServerHits: [Int?]
    package var myServerExtras: [Int]
    /// 상대 박자(보고 응답 · 방송 중 앞부분이 맞는 긴 쪽).
    package var opponentHits: [Int?]
    package var opponentExtras: [Int]
    package var isFinished: Bool
    package var outcome: TugOutcome?
    package var endReason: TugEndReason?
    /// 끝난 판 줄 자리(내 쪽 +).
    package var finalPos: Int?
    package var decidedBeat: Int?
    package var rubyDelta: Int?
    package var otherDevice: Bool
    /// 방송 토픽(서버가 켰을 때만).
    package var frameTopic: String?
    /// 세 판 두 판 — 판 수(옛 판 1) · 지금 판(1 부터) · 끝난 판들(내 쪽) · 그 판들의 줄 자리(내 쪽 +).
    package var rounds: Int = 1
    package var roundNo: Int = 1
    package var roundResults: [TugOutcome] = []
    package var roundPos: [Int] = []

    /// 이긴 판 · 진 판 수(점수 '1 : 0').
    package var myRoundWins: Int { roundResults.filter { $0 == .win }.count }
    package var opponentRoundWins: Int { roundResults.filter { $0 == .loss }.count }

    package init(id: String, isPractice: Bool = false, practiceLevel: TugBotLevel? = nil, stake: Int = 0, opponentID: String,
                 opponentName: String, opponentCharacter: String? = nil, startAtServerMs: Double? = nil,
                 readyDeadlineServerMs: Double? = nil, meReady: Bool = false, opponentReady: Bool = false, mySeq: Int = 0,
                 myServerHits: [Int?] = [], myServerExtras: [Int] = [], opponentHits: [Int?] = [], opponentExtras: [Int] = [], isFinished: Bool = false,
                 outcome: TugOutcome? = nil, endReason: TugEndReason? = nil, finalPos: Int? = nil, decidedBeat: Int? = nil,
                 rubyDelta: Int? = nil, otherDevice: Bool = false, frameTopic: String? = nil) {
        self.id = id
        self.isPractice = isPractice
        self.practiceLevel = practiceLevel
        self.stake = stake
        self.opponentID = opponentID
        self.opponentName = opponentName
        self.opponentCharacter = opponentCharacter
        self.startAtServerMs = startAtServerMs
        self.readyDeadlineServerMs = readyDeadlineServerMs
        self.meReady = meReady
        self.opponentReady = opponentReady
        self.mySeq = mySeq
        self.myServerHits = myServerHits
        self.myServerExtras = myServerExtras
        self.opponentHits = opponentHits
        self.opponentExtras = opponentExtras
        self.isFinished = isFinished
        self.outcome = outcome
        self.endReason = endReason
        self.finalPos = finalPos
        self.decidedBeat = decidedBeat
        self.rubyDelta = rubyDelta
        self.otherDevice = otherDevice
        self.frameTopic = frameTopic
    }
}

/// 화면 한 장(TimelineView 틱마다).
package nonisolated struct TugSnapshot: Equatable, Sendable {
    package var screen: TugScreen
    /// 카운트다운 남은 초(카운트다운 아니면 nil).
    package var countdown: Double?
    /// 판 시작 뒤 ms(시작 전 음수 · 모르면 nil).
    package var elapsedMs: Int?
    /// 남은 초(판 중).
    package var remainingSeconds: Int?
    /// 지금 박자 번호와 그 박자까지의 가까움(0 = 먼 곳 · 1 = 박자 정각) — '영차' 원.
    package var beatIndex: Int?
    package var beatCloseness: Double
    /// 줄 자리(내 쪽 +, −15 … 15).
    package var position: Int
    /// 내가 마지막으로 끝낸 박자의 이름표.
    package var lastGrade: TugRules.Grade?
    package var lastGradeBeat: Int?
    /// 판 중 힘(영차 셈) — 내 것 · 상대 것.
    package var myPower: Int
    package var opponentPower: Int
    /// 시간이 끝났거나 결판이 보여 서버 결과를 기다린다.
    package var waitingForResult: Bool
    /// 세 판 두 판 — 판 수 · 지금 판 · 점수(내 쪽 · 상대 쪽) · 판 사이 쉼인가 · 방금 끝난 판(쉼 동안 '1 : 0' 과 함께 보인다).
    package var rounds: Int = 1
    package var roundNo: Int = 1
    package var myRoundWins: Int = 0
    package var opponentRoundWins: Int = 0
    package var isRoundBreak: Bool = false
    package var lastRoundOutcome: TugOutcome?
    /// 새 화면(디자인 확정 #d_GyLV4nDDYMBE ⑦) — 끝난 박자들의 내 이름표(박자 점 줄) · 마지막 박자의 힘 글(아잉이 머리 위).
    package var beatGrades: [TugRules.Grade] = []
    package var myLastLabel: String?
    package var opponentLastLabel: String?
    package var opponentLastGrade: TugRules.Grade?
}

@MainActor
@Observable
package final class TugStore {
    package nonisolated static let logger = Logger(subsystem: "kingcheck", category: "tug")

    @ObservationIgnored package weak var host: (any TugStoreHost)?

    package internal(set) var lobby: TugLobbyResponse?
    package internal(set) var match: TugMatch?
    package internal(set) var ranking: TugRankingResponse?
    package internal(set) var notice: String?
    /// 〔GGL〕 그룹 게임 잠그기 거절 고리(앱 조립이 넣는다 — `GameBlockHook`). 없으면 `game_blocked` 글이 이름 없이 그대로 보인다.
    package var gameBlockHook: GameBlockHook?
    /// 〔게임 스위치 12-12〕 서버가 이 게임을 껐다(앱이 `GameSwitchStore` 값으로 넣는다 — 계약 CONTRACT-game-switch §5).
    /// 켜지면 밖에 보이는 받은 신청이 빈다(`isHiddenBySwitch`). 판 · 관전 · 순위는 막지 않는다.
    package var isSwitchedOff = false
    /// 〔게임 스위치〕 수락했는데 서버가 `game_off` 로 거절한 받은 신청 id(소문자) — 서버는 신청을 지우지 않으므로(만료로 사라짐) 다음 로비가
    /// 되살리지 않게 숨긴다(같은 거절을 되풀이하지 않게). 계정을 바꾸면(`reset`) 지운다.
    package internal(set) var switchedOffInviteIDs: Set<String> = []
    package internal(set) var isWorking = false
    package internal(set) var updateRequired = false
    package internal(set) var serverMissing = false
    package internal(set) var isWindowVisible = false
    package internal(set) var isWindowOccluded = false
    package internal(set) var connectionTrouble = false
    /// 서버 시계 − 기기 시계(ms).
    package internal(set) var serverClockOffsetMs: Double = 0
    /// 차단해서 걷어낸 사람(소문자 id — 소유자 `blockHiddenPeerIDs` 의 거울).
    package var hiddenPeerIDs: Set<String> = []
    package var selectedStake: Int = 3
    package var practiceLevel: TugBotLevel = .normal

    // 앱이 잇는 문(CheckApp.wireTug).
    @ObservationIgnored package var presentWindow: (() -> Void)?
    @ObservationIgnored package var dismissWindow: (() -> Void)?
    @ObservationIgnored package var onMatchFinished: (() -> Void)?
    @ObservationIgnored package var onInviteArrived: ((TugInviteRow) -> Void)?
    @ObservationIgnored package var onMatchStarted: ((TugMatch) -> Void)?

    // 시험이 바꾸는 박자 · 시계.
    @ObservationIgnored package var clock: () -> Date = { Date() }
    @ObservationIgnored package var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    @ObservationIgnored package var lobbyPollSeconds: Double = 20
    @ObservationIgnored package var outgoingPollSeconds: Double = 3
    @ObservationIgnored package var loopStepSeconds: Double = 0.05
    /// 연습판 컴퓨터 씨앗(시험이 고정한다).
    @ObservationIgnored package var practiceSeed: () -> UInt64 = { UInt64.random(in: 1...UInt64.max) }
    /// 방송 소켓 문(시험이 스텁을 끼운다 · 기본은 리얼타임 스위치를 따른다).
    @ObservationIgnored package var makeFrameChannel: @MainActor () -> (any TugFrameChannel)? = {
        RealtimeFeature.isEnabled(defaults: .standard) ? LiveTugFrameChannel() : nil
    }

    // 판 장부(관찰 대상 아님 — 화면은 snapshot 으로 읽는다).
    @ObservationIgnored package internal(set) var pressLog = TugPressLog()
    /// 판 시작의 단조 시각(초). 처음 안 순간 굳힌다.
    @ObservationIgnored package internal(set) var startUptime: TimeInterval?
    @ObservationIgnored package internal(set) var practicePresses: [Int] = []
    @ObservationIgnored var loopTask: Task<Void, Never>?
    @ObservationIgnored var reportInFlight = false
    @ObservationIgnored var readySent = false
    @ObservationIgnored package internal(set) var lastReportUptime: TimeInterval = -.infinity
    @ObservationIgnored package internal(set) var lastReportedBeats = -1
    @ObservationIgnored var reportFailures = 0
    @ObservationIgnored var lastFinalPollUptime: TimeInterval = -.infinity
    @ObservationIgnored var lastFrameBeats = -1
    /// 연습판 판 결과(신청자 = 나 쪽 · 서버 판정 꼴) — 세 판 승부를 앱이 혼자 센다.
    @ObservationIgnored var practiceRoundResults: [TugRules.Result] = []
    @ObservationIgnored var practiceBaseSeed: UInt64 = 0
    @ObservationIgnored var frameChannel: (any TugFrameChannel)?
    @ObservationIgnored var frameTopicOpen: String?
    @ObservationIgnored var frameRetries = 0

    @ObservationIgnored package internal(set) var resetGeneration = 0
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var signalRunning = false
    @ObservationIgnored private var signalAgain = false
    @ObservationIgnored private var seenInviteIDs: Set<String> = []
    @ObservationIgnored private var finishedSeen: Set<String> = []
    @ObservationIgnored private var startedSeen: Set<String> = []
    @ObservationIgnored private var dismissedMatchIDs: Set<String> = []
    @ObservationIgnored private var lastLobbyAt: Date?
    @ObservationIgnored private var lastOutgoingPollAt: Date?
    @ObservationIgnored private var inviteExpiryTask: Task<Void, Never>?
    @ObservationIgnored private var hasClockOffset = false

    package init() {}

    package func attach(host: any TugStoreHost) {
        self.host = host
    }

    // MARK: 파생

    package var myUserID: String? { host?.session?.userID.lowercased() }

    /// 받은 신청(창 로비 · 메뉴바 점 · 팝오버 배너 · 말풍선 · 사이드바 점이 모두 이것 하나). 지금 내 판은 뺀다.
    /// 〔게임 스위치〕 스위치가 이 게임을 숨기면 비어 있다(`isHiddenBySwitch`) · `game_off` 로 거절된 신청(`switchedOffInviteIDs`)은 뺀다.
    package var visibleInvites: [TugInviteRow] {
        if isHiddenBySwitch { return [] }
        let current = match?.id.lowercased()
        return (lobby?.me?.incoming ?? []).filter { row in
            if let current, row.matchId.lowercased() == current { return false }
            if switchedOffInviteIDs.contains(row.matchId.lowercased()) { return false }
            return !hiddenPeerIDs.contains((row.from?.id ?? "").lowercased())
        }
    }
    /// 〔게임 스위치〕 스위치가 지금 이 게임을 숨기는가 — 꺼짐 ∧ 내 판이 흐르지 않음(서버 판 · 연습판). 받은 신청(배너 · 메뉴바 점 · 말풍선 ·
    /// 사이드바 점 · 창 로비)이 이 값 하나로 빈다. 허브 칸 · 사이드바 문도 이 값으로 거르면 된다(하던 판은 끝까지 — 계약 §5).
    package var isHiddenBySwitch: Bool { isSwitchedOff && !(match.map { !$0.isFinished } ?? false) }
    package var hasIncomingInvite: Bool { !visibleInvites.isEmpty }
    package var outgoing: TugInviteRow? { lobby?.me?.outgoing }
    /// 신청할 사람(차단한 사람은 뺀다). 〔GGL §6-1〕 이 게임을 못 하는 사람(`gameBlocked`)은 빼지 않고 **맨 뒤로** — 나머지 차례는 서버 그대로
    /// (안드로이드 판 14 `TugStore.visibleUsers` 와 같다 · 다른 대결 로비의 '못 하는 사람은 맨 뒤'와 같은 자리).
    package var visibleUsers: [TugUserRow] {
        let users = (lobby?.users ?? []).filter { !hiddenPeerIDs.contains($0.id.lowercased()) }
        return users.filter { $0.gameBlocked != true } + users.filter { $0.gameBlocked == true }
    }
    package var stakes: [Int] { lobby?.stakes ?? [3, 5, 10] }
    package var estimatedServerNowMs: Double { clock().timeIntervalSince1970 * 1000 + serverClockOffsetMs }
    /// 확성기 배너를 미룬다(카운트다운 · 판 중 — 연습판도 박자를 놓치지 않게).
    package var defersMegaphoneBanner: Bool {
        let screen = self.screen
        return screen == .countdown || screen == .playing
    }

    package var screen: TugScreen { snapshot(at: uptime()).screen }

    // MARK: 창

    package func openWindow() {
        presentWindow?()
        windowDidShow()
    }

    package func windowDidShow() {
        let reshownWhileOccluded = isWindowVisible && isWindowOccluded
        isWindowVisible = true
        if !reshownWhileOccluded { isWindowOccluded = false }
        startPolling()
        Task { await refreshAll() }
        ensureLoop()
    }

    package func windowDidHide() {
        isWindowVisible = false
        isWindowOccluded = false
        stopPolling()
    }

    /// 창을 닫았다 — **닫기는 기권이 아니다**(판은 계속 흐르고 보고도 간다). 끝난 판 · 연습판은 접는다.
    package func windowDidClose() {
        isWindowVisible = false
        isWindowOccluded = false
        stopPolling()
        if let match, match.isFinished || match.isPractice { backToLobby() }
    }

    package func windowOcclusionDidChange(visible: Bool) {
        isWindowOccluded = !visible
        if visible { startPolling() } else { stopPolling() }
    }

    // MARK: 공용 호출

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

    func noteFailure(_ error: any Error) {
        if (error as? SupabaseWorkServiceError) == .databaseSchemaMissing {
            serverMissing = true
            notice = TugNoticeText.serverMissing
        } else {
            notice = TugNoticeText.checkConnection
        }
    }

    /// 서버 시계 보정 — 판 시작을 굳힌 뒤에는 250ms 넘게 어긋날 때만 다시 잰다(박자를 흔들지 않게).
    func noteServerNow(_ ms: Double?) {
        guard let ms else { return }
        let fresh = ms - clock().timeIntervalSince1970 * 1000
        if !hasClockOffset || abs(fresh - serverClockOffsetMs) > 250 || startUptime == nil {
            serverClockOffsetMs = fresh
            hasClockOffset = true
        }
    }

    @discardableResult
    func handle(_ result: Result<TugActionResponse, any Error>?) -> TugActionResponse? {
        guard let result else { return nil }
        switch result {
        case .failure(let error):
            noteFailure(error)
            return nil
        case .success(let response):
            noteServerNow(response.serverNowMs ?? response.state?.serverNowMs)
            if response.status == .unsupportedClient { updateRequired = true }
            if let line = TugNoticeText.status(response.status) {
                notice = gameBlockHook.map { $0.resolve(line, game: GameBlockKey.tug) } ?? line
            } else if response.status == .ok { notice = nil }
            if let state = response.state { applyState(state) }
            if let ruby = response.state?.rubyBalance, let host, host.rubyBalance != ruby { host.rubyBalance = ruby }
            return response
        }
    }

    func act(_ operation: @escaping @Sendable (SupabaseWorkService, String) async throws -> TugActionResponse) async
        -> TugActionResponse?
    {
        isWorking = true
        defer { isWorking = false }
        return handle(await perform(operation))
    }

    // MARK: 로비

    package func refreshAll() async {
        await refreshLobby()
        if let match, !match.isPractice, !match.isFinished {
            await refreshState(matchID: match.id)
        }
    }

    package func refreshLobby(users: Bool = true) async {
        guard let result = await perform({ service, token in try await service.tugLobby(accessToken: token, users: users) })
        else { return }
        switch result {
        case .failure(let error):
            noteFailure(error)
        case .success(let response):
            lastLobbyAt = clock()
            noteServerNow(response.serverNowMs)
            if response.status == .unsupportedClient { updateRequired = true; return }
            guard response.status == .ok else { return }
            serverMissing = false
            if !response.rulesMatchApp { updateRequired = true }
            var next = response
            // 가벼운 로비는 사람 목록 · 전적을 덮지 않는다.
            if !users, let previous = lobby {
                next.users = previous.users
                next.me?.wins = previous.me?.wins
                next.me?.losses = previous.me?.losses
                next.me?.draws = previous.me?.draws
            }
            lobby = next
            if let stakes = next.stakes, !stakes.contains(selectedStake) { selectedStake = stakes.first(where: { $0 > 0 }) ?? 3 }
            if let ruby = next.me?.rubyBalance, let host, host.rubyBalance != ruby { host.rubyBalance = ruby }
            pruneExpiredInvites()
            for row in next.me?.incoming ?? [] where seenInviteIDs.insert(row.matchId.lowercased()).inserted {
                if visibleInvites.contains(where: { $0.matchId == row.matchId }) { onInviteArrived?(row) }
            }
            if match == nil || match?.isFinished == true, let active = next.me?.activeMatchId,
               !dismissedMatchIDs.contains(active.lowercased()) {
                await refreshState(matchID: active)
            }
        }
    }

    /// 만료된 받은 신청을 목록에서 걷고, 남은 것 가운데 가장 이른 만료에 다시 깨어난다(창이 닫혀 있어도).
    package func pruneExpiredInvites() {
        inviteExpiryTask?.cancel()
        inviteExpiryTask = nil
        guard var current = lobby, var me = current.me else { return }
        let nowMs = estimatedServerNowMs
        let incoming = me.incoming ?? []
        let alive = incoming.filter { ($0.expiresAtMs ?? .infinity) > nowMs }
        var changed = alive != incoming
        me.incoming = alive
        if let out = me.outgoing, (out.expiresAtMs ?? .infinity) <= nowMs {
            me.outgoing = nil
            changed = true
        }
        if changed {
            current.me = me
            lobby = current
        }
        let deadlines = alive.compactMap(\.expiresAtMs) + [me.outgoing?.expiresAtMs].compactMap { $0 }
        guard let next = deadlines.min() else { return }
        let wait = max(0.05, (next - nowMs) / 1000 + 0.25)
        let generation = resetGeneration
        inviteExpiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self, self.resetGeneration == generation else { return }
            self.pruneExpiredInvites()
        }
    }

    /// 팝오버가 열릴 때(20초 스로틀) — 가벼운 로비로 받은 신청만 따라잡는다.
    package func refreshLobbyIfStale() {
        guard host?.session != nil else { return }
        if let last = lastLobbyAt, clock().timeIntervalSince(last) <= lobbyPollSeconds { return }
        lastLobbyAt = clock()
        Task { await refreshLobby(users: false) }
    }

    package func loadRanking(scope: String? = nil) async {
        guard let result = await perform({ service, token in try await service.tugRanking(accessToken: token, scope: scope) })
        else { return }
        if case .success(let response) = result, response.status == .ok { ranking = response }
    }

    // MARK: 신청

    package func challenge(userID: String) async {
        guard match == nil || match?.isFinished == true || match?.isPractice == true else { return }
        let stake = selectedStake
        let response = await act { service, token in try await service.tugChallenge(accessToken: token, opponentID: userID, stake: stake) }
        if response?.status == .ok { await refreshLobby(users: false) }
    }

    package func cancelChallenge() async {
        guard let id = outgoing?.matchId else { return }
        _ = await act { service, token in try await service.tugCancel(accessToken: token, matchID: id) }
        await refreshLobby(users: false)
    }

    /// 받은 신청 수락 · 거절. 수락이면 창을 연다(배너 · 말풍선 경로도 이것 하나).
    package func respond(matchID: String, accept: Bool) async {
        if accept {
            practicePresses = []
            if match?.isPractice == true { clearMatch() }
        }
        let response = await act { service, token in try await service.tugRespond(accessToken: token, matchID: matchID, accept: accept) }
        if accept, response?.status == .ok { openWindow() }
        // 〔게임 스위치〕 꺼진 게임이라 수락이 거절됐다 — 그 카드를 숨긴다(서버는 신청을 지우지 않는다 · 다시 읽기는 안내줄 고리).
        if accept, response?.status == .gameOff { switchedOffInviteIDs.insert(matchID.lowercased()) }
        await refreshLobby(users: false)
    }

    // MARK: 판

    package func refreshState(matchID: String? = nil) async {
        guard let id = matchID ?? match?.id, !id.hasPrefix(TugMatch.practicePrefix) else { return }
        guard let result = await perform({ service, token in try await service.tugState(accessToken: token, matchID: id) })
        else { return }
        switch result {
        case .failure(let error):
            noteFailure(error)
        case .success(let response):
            noteServerNow(response.state?.serverNowMs)
            if response.status == .notFound, match?.id == id { clearMatch(); return }
            if let state = response.state { applyState(state) }
        }
    }

    package enum ApplyOutcome: Equatable, Sendable { case applied, ignored }

    /// 서버 state 적용(가드 ③). 연습판 · 닫힌 신청은 판으로 받지 않는다.
    @discardableResult
    package func applyState(_ state: TugStatePayload) -> ApplyOutcome {
        let id = state.matchId.lowercased()
        guard !id.hasPrefix(TugMatch.practicePrefix), !dismissedMatchIDs.contains(id) else { return .ignored }
        if state.isPending || state.isClosedInvite {
            if match?.id == id, state.isClosedInvite { clearMatch() }
            return .ignored
        }
        let myID = myUserID
        if let current = match, current.id == id {
            if current.isFinished, !state.isFinished { return .ignored }
            if (state.me?.seq ?? 0) < current.mySeq, !state.isFinished { return .ignored }
            // 세 판 두 판: 앞 판의 늦은 응답은 버린다(판 번호는 줄지 않는다).
            if state.currentRound < current.roundNo, !state.isFinished { return .ignored }
        } else if let current = match, !current.isFinished, !current.isPractice, !state.isFinished {
            // 다른 진행 중 판이 이미 있다 — 늦게 온 옛 판 응답은 받지 않는다.
            if current.id != id, state.isActive == false { return .ignored }
        }
        let previous = match?.id == id ? match : nil
        if previous == nil {
            pressLog = TugPressLog()
            startUptime = nil
            readySent = false
            lastReportedBeats = -1
            lastReportUptime = -.infinity
            lastFrameBeats = -1
            reportFailures = 0
            connectionTrouble = false
            closeFrames()
        } else if let previous, state.currentRound > previous.roundNo, !state.isFinished {
            // 다음 판 — 누름 장부 · 시작 시각 · 보고 셈을 새로(방송 소켓은 같은 토픽이라 그대로 둔다). 준비는 첫 판만.
            pressLog = TugPressLog()
            startUptime = nil
            lastReportedBeats = -1
            lastReportUptime = -.infinity
            lastFrameBeats = -1
            lastFinalPollUptime = -.infinity
        }
        let sameRound = previous.map { $0.roundNo == state.currentRound } ?? false
        var next = TugMatch(
            id: id, stake: state.stake ?? 0, opponentID: (state.opponent?.id ?? "").lowercased(),
            opponentName: state.opponent?.name ?? TugNoticeText.someone, opponentCharacter: state.opponent?.character,
            startAtServerMs: state.startAtMs, readyDeadlineServerMs: state.readyDeadlineMs,
            meReady: state.me?.ready ?? false, opponentReady: state.opponent?.ready ?? false, mySeq: state.me?.seq ?? 0,
            myServerHits: state.me?.hits ?? [], myServerExtras: state.me?.extras ?? [], isFinished: state.isFinished, otherDevice: state.isOtherDevice,
            frameTopic: state.frames?.activeTopic)
        next.rounds = max(1, state.rounds ?? 1)
        next.roundNo = state.currentRound
        next.roundResults = state.roundOutcomes
        next.roundPos = state.roundPos ?? []
        // 상대 박자: 응답 값과 이미 가진 값(방송) 가운데 앞부분이 맞는 긴 쪽 — 같은 판일 때만(다음 판은 응답 값부터).
        let serverHits = state.opponent?.hits ?? []
        let serverExtras = state.opponent?.extras ?? []
        let held = sameRound ? (previous?.opponentHits ?? [], previous?.opponentExtras ?? []) : ([], [])
        if held.0.count > serverHits.count, Array(held.0.prefix(serverHits.count)) == serverHits {
            next.opponentHits = held.0
            next.opponentExtras = held.1
        } else {
            next.opponentHits = serverHits
            next.opponentExtras = serverExtras
        }
        if state.isFinished {
            next.outcome = Self.outcome(result: state.result, winner: state.winner, myID: myID)
            next.endReason = state.endReason
            next.finalPos = state.final?.pos
            next.decidedBeat = state.final?.decidedBeat
            if let outcome = next.outcome, state.endReason != .noShow, state.endReason != .void {
                next.rubyDelta = outcome == .win ? (state.stake ?? 0) : (outcome == .loss ? -(state.stake ?? 0) : 0)
            } else {
                next.rubyDelta = 0
            }
        }
        match = next
        if let start = state.startAtMs, startUptime == nil {
            let localStartMs = start - serverClockOffsetMs
            startUptime = uptime() + (localStartMs - clock().timeIntervalSince1970 * 1000) / 1000
        }
        if state.isActive, !startedSeen.contains(id) {
            startedSeen.insert(id)
            onMatchStarted?(next)
        }
        if state.isFinished {
            closeFrames()
            if previous?.isFinished != true, finishedSeen.insert(id).inserted, state.endReason != .void { onMatchFinished?() }
        } else {
            openFramesIfNeeded()
            ensureLoop()
        }
        return .applied
    }

    nonisolated static func outcome(result: String?, winner: String?, myID: String?) -> TugOutcome? {
        guard let result else { return nil }
        if result == "draw" { return .draw }
        guard let winner, let myID else { return nil }
        return winner.lowercased() == myID ? .win : .loss
    }

    package func resign() async {
        guard let match, !match.isFinished else { return }
        if match.isPractice {
            finishPractice(outcome: .loss, reason: .resign, pos: currentPracticePosition())
            return
        }
        let id = match.id
        _ = await act { service, token in try await service.tugResign(accessToken: token, matchID: id) }
    }

    /// 끝난 판 화면 → 로비.
    package func backToLobby() {
        if let match { dismissedMatchIDs.insert(match.id) }
        clearMatch()
        Task { await refreshLobby() }
    }

    func clearMatch() {
        loopTask?.cancel()
        loopTask = nil
        closeFrames()
        match = nil
        pressLog = TugPressLog()
        startUptime = nil
        practicePresses = []
        practiceRoundResults = []
        readySent = false
        connectionTrouble = false
    }

    // MARK: 초인종 · 폴링

    /// 실시간 'tug' 신호 — 조회 한 번(겹친 신호는 끝난 뒤 한 번 더).
    package func handleSignal() {
        guard host?.session != nil else { return }
        if signalRunning { signalAgain = true; return }
        signalRunning = true
        Task {
            repeat {
                signalAgain = false
                if let match, !match.isPractice, !match.isFinished {
                    await refreshState()
                }
                await refreshLobby(users: isWindowVisible)
                if let id = lobby?.me?.outgoing?.matchId, match == nil || match?.isFinished == true {
                    await refreshState(matchID: id)
                }
            } while signalAgain
            signalRunning = false
        }
    }

    /// 소켓이 다시 붙었다 · 맥이 깨어났다 — 끊긴 사이 온 신청과 시작된 판을 초인종과 같은 조회로 따라잡는다.
    package func realtimeDidJoin() { handleSignal() }
    package func systemDidWake() { handleSignal() }

    private func startPolling() {
        pollTask?.cancel()
        let generation = resetGeneration
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.resetGeneration == generation,
                      self.isWindowVisible, !self.isWindowOccluded else { return }
                await self.pollTick()
            }
        }
    }

    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// 판 밖 폴링 한 걸음 — 보낸 신청이 있으면 3초마다 그 판, 아니면 20초마다 로비.
    package func pollTick() async {
        if let match, !match.isPractice, !match.isFinished { return }   // 판 중은 보고 루프가 읽는다
        let now = clock()
        if let out = outgoing {
            if lastOutgoingPollAt.map({ now.timeIntervalSince($0) >= outgoingPollSeconds }) ?? true {
                lastOutgoingPollAt = now
                await refreshState(matchID: out.matchId)
                if match?.id == out.matchId.lowercased() { await refreshLobby(users: false) }
            }
        } else if lastLobbyAt.map({ now.timeIntervalSince($0) >= lobbyPollSeconds }) ?? true {
            await refreshLobby()
        }
    }

    /// 로그아웃 · 계정 바꿈.
    package func reset() {
        resetGeneration += 1
        stopPolling()
        inviteExpiryTask?.cancel()
        inviteExpiryTask = nil
        clearMatch()
        lobby = nil
        ranking = nil
        notice = nil
        isWorking = false
        updateRequired = false
        serverMissing = false
        seenInviteIDs = []
        switchedOffInviteIDs = []
        finishedSeen = []
        startedSeen = []
        dismissedMatchIDs = []
        lastLobbyAt = nil
        lastOutgoingPollAt = nil
        hasClockOffset = false
    }
}
